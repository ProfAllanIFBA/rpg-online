-- IDs de intercâmbio independentes dos UUIDs internos das cartas.
alter table rpg9.cartas add column codigo text not null default ('c-' || gen_random_uuid()::text);
alter table rpg9.cartas
    add constraint cartas_codigo_formato check (codigo ~ '^[a-z0-9][a-z0-9_-]{0,39}$'),
    add constraint cartas_codigo_unico unique (codigo);

create table rpg9.administracao (
    unica boolean primary key default true check (unica),
    dono uuid references auth.users(id) on delete set null,
    ativacao_hash bytea
);
alter table rpg9.administracao enable row level security;
revoke all on rpg9.administracao from public, anon, authenticated;

create function rpg9.eh_administrador() returns boolean
language sql stable set search_path = '' as $$
    select exists(select 1 from rpg9.administracao where dono = auth.uid());
$$;

create function rpg9.ativar_administracao(p_codigo text) returns void
language plpgsql security definer set search_path = '' as $$
begin
    if auth.uid() is null or coalesce(p_codigo,'') !~ '^[0-9a-f]{48}$' then
        raise exception 'Chave de ativação inválida.';
    end if;
    update rpg9.administracao set dono = auth.uid(), ativacao_hash = null
    where unica and dono is null and ativacao_hash = sha256(convert_to(p_codigo,'UTF8'));
    if not found then raise exception 'Chave de ativação inválida ou já utilizada.'; end if;
end;
$$;

create function rpg9.importar_cartas(p_sala uuid, p_cartas jsonb) returns integer
language plpgsql security definer set search_path = '' as $$
declare
    v_sala public.salas;
    v_carta jsonb;
    v_indice integer := 0;
begin
    if not rpg9.eh_administrador() then raise exception 'Importação reservada ao administrador da plataforma.'; end if;
    v_sala := rpg9.acesso(p_sala,true);
    if v_sala.modo <> 'rpg9' or v_sala.mestre_id <> auth.uid() then
        raise exception 'Importe cartas em uma sala RPG 9 que você mestra.';
    end if;
    if jsonb_typeof(p_cartas) is distinct from 'array' or octet_length(p_cartas::text) > 140000 then
        raise exception 'Arquivo de cartas inválido ou grande demais.';
    end if;
    if jsonb_array_length(p_cartas) not between 1 and 100 then raise exception 'Envie de 1 a 100 cartas.'; end if;
    for v_carta in select value from jsonb_array_elements(p_cartas) loop
        v_indice := v_indice + 1;
        if jsonb_typeof(v_carta) is distinct from 'object' then raise exception 'Carta % inválida.', v_indice; end if;
        if v_carta - array['codigo','nome','tipo','texto','pa','faixas','atributo','publica'] <> '{}'::jsonb
           or jsonb_typeof(v_carta->'codigo') is distinct from 'string'
           or jsonb_typeof(v_carta->'nome') is distinct from 'string'
           or jsonb_typeof(v_carta->'tipo') is distinct from 'string'
           or jsonb_typeof(v_carta->'texto') is distinct from 'string'
           or (v_carta ? 'publica' and jsonb_typeof(v_carta->'publica') <> 'boolean')
           or (v_carta ? 'faixas' and jsonb_typeof(v_carta->'faixas') not in ('array','null')) then
            raise exception 'Campos inválidos na carta %.', v_indice;
        end if;
        perform rpg9.salvar_carta(p_sala,v_carta);
    end loop;
    perform realtime.send('{}'::jsonb, 'rpg9_alterado', 'mesa-' || p_sala::text, true);
    return v_indice;
end;
$$;

create function public.rpg9_ativar_administracao(p_codigo text) returns void
language sql set search_path = '' as $$ select rpg9.ativar_administracao(p_codigo); $$;
create function public.rpg9_importar_cartas(p_sala uuid,p_cartas jsonb) returns integer
language sql set search_path = '' as $$ select rpg9.importar_cartas(p_sala,p_cartas); $$;
revoke execute on function rpg9.eh_administrador(), rpg9.ativar_administracao(text), rpg9.importar_cartas(uuid,jsonb),
    public.rpg9_ativar_administracao(text), public.rpg9_importar_cartas(uuid,jsonb) from public, anon, authenticated;
grant execute on function rpg9.ativar_administracao(text), rpg9.importar_cartas(uuid,jsonb),
    public.rpg9_ativar_administracao(text), public.rpg9_importar_cartas(uuid,jsonb) to authenticated;

create or replace function rpg9.estado(p_sala uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_turno integer;
begin
    if v_sala.modo = 'generico' then
        return jsonb_build_object('modo', 'generico');
    end if;
    select turno into strict v_turno from rpg9.mesas where sala_id = p_sala;
    return jsonb_build_object(
        'modo', 'rpg9', 'administrador', rpg9.eh_administrador(), 'mestre', v_mestre, 'eu', auth.uid(), 'turno', v_turno,
        'vez', v_sala.turno_usuario, 'dado_modo', v_sala.dado_modo,
        'dado_livre', v_mestre or v_sala.dado_modo = 'livre' or (
            v_sala.dado_modo = 'individual' and exists (
                select 1 from public.participantes p
                where p.sala_id = p_sala and p.usuario_id = auth.uid() and p.dado_autorizado
            )
        ),
        'jogadores', coalesce((
            select jsonb_agg(jsonb_build_object('id', p.usuario_id, 'nome', p.nome, 'mestre', p.usuario_id = v_sala.mestre_id) order by lower(p.nome))
            from public.participantes p where p.sala_id = p_sala
        ), '[]'::jsonb),
        'fichas', coalesce((
            select jsonb_agg((to_jsonb(f) - 'sala_id') || jsonb_build_object(
                'cartas', rpg9.cartas_da_ficha(p_sala, f.id, v_mestre)
            ) order by lower(f.nome))
            from rpg9.fichas f
            where f.sala_id = p_sala and (v_mestre or f.dono_id = auth.uid() or f.tipo = 'modelo')
        ), '[]'::jsonb),
        'cartas', coalesce((
            select jsonb_agg(jsonb_build_object('id', c.id, 'codigo', c.codigo, 'nome', c.nome, 'tipo', c.tipo, 'pa', c.pa,
                'faixas', c.faixas, 'atributo', c.atributo, 'publica', c.publica) order by lower(c.nome))
            from rpg9.cartas c
            where c.sala_id = p_sala and (v_mestre or c.publica or auth.uid() = any(c.disponivel_para))
        ), '[]'::jsonb),
        'efeitos', coalesce((
            select jsonb_agg((to_jsonb(e) - 'sala_id') || jsonb_build_object(
                'restam', case when e.fim_manual then 0 else greatest(0, e.duracao - (v_turno - e.inicio)) end
            ) order by e.created_at desc)
            from (
                select * from rpg9.efeitos where sala_id = p_sala
                order by (not fim_manual and duracao > v_turno - inicio) desc, created_at desc
                limit 100
            ) e
        ), '[]'::jsonb),
        'testes', coalesce((
            select jsonb_agg((to_jsonb(t) - case when v_mestre then array['sala_id']
                else array['sala_id', 'atributo_npc', 'bonus_npc'] end) || jsonb_build_object(
                'npc', f.nome, 'jogadas', coalesce((
                    select jsonb_agg(to_jsonb(j) - 'teste_id' order by j.lado, j.nome)
                    from rpg9.jogadas j where j.teste_id = t.id and j.etapa = t.etapa
                      and (v_mestre or j.usuario_id = auth.uid() or j.estado = 'rolada')
                ), '[]'::jsonb)
            ) order by (t.situacao = 'aberto') desc, t.created_at desc)
            from (
                select * from rpg9.testes
                where sala_id = p_sala and (v_mestre or auth.uid() = any(jogadores) or auth.uid() = defensor_id)
                order by (situacao = 'aberto') desc, created_at desc
                limit 30
            ) t left join rpg9.fichas f on f.sala_id = p_sala and f.id = t.npc_id
        ), '[]'::jsonb)
    );
end;
$$;

create or replace function rpg9.salvar_carta(p_sala uuid, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_id uuid := (p_dados->>'id')::uuid;
    v_codigo text := lower(trim(p_dados->>'codigo'));
    v_nome text := trim(p_dados->>'nome');
    v_tipo text := p_dados->>'tipo';
    v_texto text := trim(p_dados->>'texto');
    v_pa integer := (p_dados->>'pa')::integer;
    v_faixas integer[];
    v_atributo text := nullif(p_dados->>'atributo', '');
    v_imagem text := p_dados->>'imagem';
    v_publica boolean := coalesce((p_dados->>'publica')::boolean, false);
    v_disponivel uuid[] := array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'disponivel_para'));
begin
    if jsonb_typeof(p_dados->'faixas') = 'array' then
        v_faixas := array(select value::integer from jsonb_array_elements_text(p_dados->'faixas'));
    end if;
    if exists (
        select 1 from unnest(v_disponivel) j(id)
        where not exists (select 1 from public.participantes p where p.sala_id = p_sala and p.usuario_id = j.id)
    ) then
        raise exception 'Um dos jogadores selecionados saiu da sala.';
    end if;
    if v_id is null then
        if v_codigo is not null and v_codigo !~ '^[a-z0-9][a-z0-9_-]{0,39}$' then
            raise exception 'Use de 1 a 40 letras sem acento, números, hífens ou sublinhados no ID.';
        end if;
        insert into rpg9.cartas (sala_id, codigo, nome, tipo, texto, pa, faixas, atributo, imagem, publica, disponivel_para)
        values (p_sala, coalesce(v_codigo, 'c-' || gen_random_uuid()::text), v_nome, v_tipo, v_texto, v_pa, v_faixas, v_atributo, v_imagem, v_publica, v_disponivel)
        on conflict (codigo) do nothing returning id into v_id;
        if not found then raise exception 'Já existe uma carta com o ID %.', v_codigo; end if;
    else
        update rpg9.cartas
        set nome = v_nome, tipo = v_tipo, texto = v_texto, pa = v_pa, faixas = v_faixas, atributo = v_atributo,
            imagem = case when p_dados ? 'imagem' then v_imagem else imagem end,
            publica = v_publica, disponivel_para = v_disponivel, revisao = revisao + 1
        where sala_id = p_sala and id = v_id and revisao = (p_dados->>'revisao')::integer;
        if not found then
            raise exception 'A carta foi atualizada. Reabra a carta antes de salvar.';
        end if;
    end if;
    return v_id;
end;
$$;

create or replace function rpg9.salvar_ficha(p_sala public.salas, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_id uuid := (p_dados->>'id')::uuid;
    v_modelo uuid := (p_dados->>'modelo_id')::uuid;
    v_tipo text := coalesce(p_dados->>'tipo', 'jogador');
    v_nivel integer := (p_dados->>'nivel')::integer;
    v_atributos jsonb := '{}';
    v_atuais jsonb := '{}';
    v_forcas jsonb := '{}';
    v_atributo text;
    v_base integer;
    v_atual integer;
    v_forca text;
    v_maximo integer;
    v_limite integer;
    v_pa integer := (p_dados->>'pa')::integer;
    v_pa_turno integer := (p_dados->>'pa_turno')::integer;
    v_nome text := trim(p_dados->>'nome');
    v_codigo text;
    v_vinculos uuid[] := array[]::uuid[];
    v_carta uuid;
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_notas text := coalesce(p_dados->>'notas', '');
begin
    if v_nivel is null or v_nivel not between 1 and 999 or v_pa is null or v_pa_turno is null then
        raise exception 'Preencha nível, PA atual e PA por turno.';
    end if;

    foreach v_atributo in array array['F','A','V','I','P','D','E','C','S'] loop
        v_base := (p_dados->'atributos'->>v_atributo)::integer;
        v_atual := (p_dados->'atuais'->>v_atributo)::integer;
        if not coalesce(v_base between -9999 and 9999, true) or
           not coalesce(v_atual between -9999 and 9999, true) then
            raise exception 'Valor de atributo fora do intervalo.';
        end if;
        v_atributos := v_atributos || jsonb_build_object(v_atributo, v_base);
        v_atuais := v_atuais || jsonb_build_object(v_atributo, v_atual);
    end loop;

    for v_forca, v_maximo in
        select f, case when count(valor) = 3 then greatest(1, 2 * (sum(valor)::integer + v_nivel)) end
        from (values ('FV', 'F'), ('FV', 'A'), ('FV', 'V'),
                     ('FM', 'I'), ('FM', 'P'), ('FM', 'D'),
                     ('FE', 'E'), ('FE', 'C'), ('FE', 'S')) as grupo(f, a)
        cross join lateral (select (v_atributos->>a)::integer as valor) x
        group by f
    loop
        v_limite := (p_dados->'forcas'->v_forca->>'limite')::integer;
        v_maximo := coalesce(v_limite, v_maximo);
        if v_maximo < 1 then
            raise exception 'Uma Força existente tem máximo de pelo menos 1.';
        end if;
        v_atual := coalesce((p_dados->'forcas'->v_forca->>'atual')::integer, v_maximo);
        v_forcas := v_forcas || jsonb_build_object(v_forca,
            jsonb_build_object('maximo', v_maximo, 'atual', v_atual, 'limite', v_limite));
    end loop;

    if v_id is null then
        if v_tipo not in ('jogador', 'npc') or (v_tipo = 'npc' and p_sala.mestre_id <> auth.uid()) then
            raise exception 'Somente o mestre pode cadastrar NPCs.';
        end if;
        insert into rpg9.fichas (sala_id, dono_id, tipo, nome, nivel, atributos, atuais, forcas, pa, pa_turno, notas)
        values (p_sala.id, case when v_tipo = 'jogador' then auth.uid() end,
            v_tipo, v_nome, v_nivel, v_atributos, v_atuais, v_forcas, v_pa, v_pa_turno, v_notas)
        on conflict (sala_id, dono_id) do nothing
        returning id into v_id;
        if not found then
            raise exception 'Você já tem uma ficha nesta sala. Abra a ficha existente para editá-la.';
        end if;
        if v_tipo = 'jogador' and v_modelo is not null then
            insert into rpg9.vinculos (sala_id, ficha_id, carta_id)
            select p_sala.id, v_id, carta_id::uuid
            from jsonb_array_elements_text(rpg9.cartas_da_ficha(p_sala.id, v_modelo, p_sala.mestre_id = auth.uid())) c(carta_id)
            where exists (select 1 from rpg9.fichas where sala_id = p_sala.id and id = v_modelo and tipo = 'modelo');
        end if;
    else
        update rpg9.fichas
        set nome = v_nome, nivel = v_nivel, atributos = v_atributos, atuais = v_atuais, forcas = v_forcas,
            pa = v_pa, pa_turno = v_pa_turno, notas = v_notas, revisao = revisao + 1
        where sala_id = p_sala.id and id = v_id and revisao = (p_dados->>'revisao')::integer
          and (p_sala.mestre_id = auth.uid() or dono_id = auth.uid());
        if not found then
            raise exception 'A ficha foi atualizada ou está indisponível. Reabra a ficha antes de salvar.';
        end if;
    end if;
    if p_dados ? 'codigos_cartas' then
        if jsonb_typeof(p_dados->'codigos_cartas') is distinct from 'array' then
            raise exception 'Lista de IDs inválida.';
        end if;
        if jsonb_array_length(p_dados->'codigos_cartas') > 100 then
            raise exception 'A ficha aceita até 100 IDs de cartas.';
        end if;
        for v_codigo in select lower(trim(value)) from jsonb_array_elements_text(p_dados->'codigos_cartas') loop
            select c.id into v_carta from rpg9.cartas c where c.sala_id = p_sala.id and c.codigo = v_codigo
              and (v_mestre or c.publica or auth.uid() = any(c.disponivel_para));
            if not found then raise exception 'Carta % inexistente ou indisponível nesta sala.', v_codigo; end if;
            if v_carta = any(v_vinculos) then raise exception 'ID repetido na ficha: %.', v_codigo; end if;
            v_vinculos := array_append(v_vinculos, v_carta);
        end loop;
        delete from rpg9.vinculos v using rpg9.cartas c
        where v.ficha_id = v_id and v.sala_id = p_sala.id and c.id = v.carta_id
          and not (c.id = any(v_vinculos)) and (v_mestre or c.publica or auth.uid() = any(c.disponivel_para));
        insert into rpg9.vinculos (sala_id, ficha_id, carta_id)
        select p_sala.id, v_id, id from unnest(v_vinculos) id on conflict do nothing;
    end if;
    return v_id;
end;
$$;

create or replace function rpg9.vincular(p_sala public.salas, p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    v_ficha uuid := (p_dados->>'ficha_id')::uuid;
    v_carta uuid := (p_dados->>'carta_id')::uuid;
    v_mestre boolean := p_sala.mestre_id = auth.uid();
begin
    if not exists (
        select 1 from rpg9.fichas f where f.sala_id = p_sala.id and f.id = v_ficha
        and (v_mestre or f.dono_id = auth.uid())
    ) then
        raise exception 'Você não pode editar esta ficha.';
    end if;
    if (p_dados->>'anexar')::boolean is true then
        if not exists (
            select 1 from rpg9.cartas c where c.sala_id = p_sala.id and c.id = v_carta
            and (v_mestre or c.publica or auth.uid() = any(c.disponivel_para))
        ) then
            raise exception 'Esta carta não foi disponibilizada para você.';
        end if;
        insert into rpg9.vinculos values (p_sala.id, v_ficha, v_carta) on conflict do nothing;
    else
        delete from rpg9.vinculos where sala_id = p_sala.id and ficha_id = v_ficha and carta_id = v_carta;
    end if;
    if found then
        update rpg9.fichas set revisao = revisao + 1 where sala_id = p_sala.id and id = v_ficha;
    end if;
end;
$$;

create or replace function gurps.salvar_ficha(p_sala uuid, p_id uuid, p_dono uuid, p_revisao integer, p_dados jsonb)
returns integer language plpgsql security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala, true);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_revisao integer;
begin
    if v_sala.modo <> 'gurps' then
        raise exception 'Esta sala não está no modo GURPS.';
    end if;
    perform gurps.validar_ficha(p_dados);

    if p_revisao is null then
        if not v_mestre and p_dono is distinct from auth.uid() then
            raise exception 'Você só pode criar fichas para si.';
        end if;
        if p_dono is not null and not exists (
            select 1 from public.participantes where sala_id = p_sala and usuario_id = p_dono
        ) then
            raise exception 'O jogador escolhido não está nesta sala.';
        end if;
        insert into gurps.fichas (id, sala_id, dono_id, dados)
        values (p_id, p_sala, p_dono, p_dados)
        on conflict (id) do nothing
        returning revisao into v_revisao;
        if not found then
            select revisao into v_revisao from gurps.fichas
            where id = p_id and sala_id = p_sala and dono_id is not distinct from p_dono and dados = p_dados;
        end if;
    else
        update gurps.fichas
        set dados = p_dados, revisao = revisao + 1
        where id = p_id and sala_id = p_sala and revisao = p_revisao and (v_mestre or dono_id = auth.uid())
        returning revisao into v_revisao;
    end if;
    if v_revisao is null then
        raise exception 'A ficha mudou ou está indisponível. Reabra a versão atual antes de salvar.';
    end if;
    return v_revisao;
end;
$$;
