-- O código identifica o mesmo modelo em todas as mesas. A ficha local é independente.
create table rpg9.banco_cartas (
    codigo text primary key,
    dono_id uuid references auth.users(id) on delete set null,
    dados jsonb,
    compartilhar boolean not null default false
);
alter table rpg9.banco_cartas enable row level security;
create index banco_cartas_dono_idx on rpg9.banco_cartas(dono_id) where dados is not null;
revoke all on rpg9.banco_cartas from public,anon,authenticated;
insert into rpg9.banco_cartas(codigo,dono_id) select c.codigo,s.mestre_id
    from rpg9.cartas c join public.salas s on s.id=c.sala_id;
alter table rpg9.cartas drop constraint cartas_codigo_unico,
    add unique(sala_id,codigo), add foreign key(codigo) references rpg9.banco_cartas(codigo);

-- O cadastro normal reserva um novo ID. A adoção de um modelo usa um ID já reservado.
create function rpg9.reservar_codigo() returns trigger language plpgsql set search_path = '' as $$
begin
    insert into rpg9.banco_cartas(codigo,dono_id)
    select new.codigo,mestre_id from public.salas where id=new.sala_id on conflict do nothing;
    return new;
end;
$$;
create trigger reservar_codigo before insert on rpg9.cartas for each row execute function rpg9.reservar_codigo();

create table rpg9.destinos_carta (
    sala_id uuid not null,
    carta_id uuid not null,
    ficha_id uuid not null,
    primary key(sala_id,carta_id,ficha_id),
    foreign key(sala_id,carta_id) references rpg9.cartas(sala_id,id) on delete cascade,
    foreign key(sala_id,ficha_id) references rpg9.fichas(sala_id,id) on delete cascade
);
create index destinos_ficha_idx on rpg9.destinos_carta(sala_id,ficha_id);
alter table rpg9.destinos_carta enable row level security;
revoke all on rpg9.destinos_carta from public,anon,authenticated;

create function rpg9.entregue(p_sala uuid,p_carta uuid) returns boolean language sql stable set search_path = '' as $$
    select exists(select from rpg9.destinos_carta d join rpg9.fichas f on f.sala_id=d.sala_id and f.id=d.ficha_id
        where d.sala_id=p_sala and d.carta_id=p_carta and f.dono_id=auth.uid());
$$;

create function rpg9.entregar(p_sala uuid,p_carta uuid,p_dados jsonb) returns void language plpgsql set search_path = '' as $$
declare
    ficha uuid;
begin
    for ficha in select distinct value::uuid from jsonb_array_elements_text(p_dados->'fichas_adicionar') loop
        if not exists(select from rpg9.fichas where id=ficha and sala_id=p_sala and tipo in ('jogador','npc'))
            then raise exception 'Escolha uma ficha desta campanha.'; end if;
        insert into rpg9.destinos_carta values(p_sala,p_carta,ficha) on conflict do nothing;
        insert into rpg9.vinculos values(p_sala,ficha,p_carta) on conflict do nothing;
        if found then update rpg9.fichas set revisao=revisao+1 where sala_id=p_sala and id=ficha; end if;
    end loop;
    for ficha in select distinct value::uuid from jsonb_array_elements_text(p_dados->'fichas_remover') loop
        delete from rpg9.destinos_carta where sala_id=p_sala and ficha_id=ficha and carta_id=p_carta;
        if found then
            delete from rpg9.vinculos where sala_id=p_sala and ficha_id=ficha and carta_id=p_carta;
            if found then update rpg9.fichas set revisao=revisao+1 where sala_id=p_sala and id=ficha; end if;
        end if;
    end loop;
end;
$$;

create function rpg9.banco(p_sala uuid,p_acao text,p_dados jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    s public.salas := rpg9.acesso(p_sala,p_acao<>'listar');
    c rpg9.cartas;
    b rpg9.banco_cartas;
    linhas jsonb;
    pagina integer := greatest(0,coalesce((p_dados->>'pagina')::integer,0));
begin
    if s.modo<>'rpg9' or s.mestre_id<>auth.uid() then raise exception 'O banco de cartas é reservado ao mestre da mesa RPG 9.'; end if;
    if p_acao='listar' then
        select coalesce(jsonb_agg(to_jsonb(p)),'[]'::jsonb) into linhas from (
            select modelo.codigo,modelo.dados->>'nome' nome,modelo.dados->>'tipo' tipo,modelo.dono_id=auth.uid() minha,modelo.compartilhar,
                exists(select from rpg9.cartas local where local.sala_id=p_sala and local.codigo=modelo.codigo) na_sala
            from rpg9.banco_cartas modelo where modelo.dados is not null and (modelo.dono_id=auth.uid() or modelo.compartilhar)
                and (p_dados->>'busca' is null or strpos(lower(modelo.codigo || ' ' || (modelo.dados->>'nome')), left(lower(p_dados->>'busca'),80))>0)
            order by lower(modelo.dados->>'nome'),modelo.codigo limit 31 offset (pagina::bigint*30)
        ) p;
        return linhas;
    elsif p_acao='guardar' then
        select * into strict c from rpg9.cartas where sala_id=p_sala and id=(p_dados->>'id')::uuid;
        update rpg9.banco_cartas set dados=jsonb_build_object('nome',c.nome,'tipo',c.tipo,'texto',c.texto,'pa',c.pa,
                'faixas',c.faixas,'atributo',c.atributo,'imagem',c.imagem), compartilhar=coalesce((p_dados->>'compartilhar')::boolean,false)
        where codigo=c.codigo and dono_id=auth.uid();
        if not found then raise exception 'Somente o autor pode atualizar este modelo.'; end if;
    elsif p_acao='usar' then
        select * into b from rpg9.banco_cartas where codigo=p_dados->>'codigo' and dados is not null and (dono_id=auth.uid() or compartilhar);
        if not found then raise exception 'Modelo indisponível.'; end if;
        insert into rpg9.cartas(sala_id,codigo,nome,tipo,texto,pa,faixas,atributo,imagem)
        values(p_sala,b.codigo,b.dados->>'nome',b.dados->>'tipo',b.dados->>'texto',(b.dados->>'pa')::int,
            case when jsonb_typeof(b.dados->'faixas')='array' then array(select value::int from jsonb_array_elements_text(b.dados->'faixas')) end,
            b.dados->>'atributo',b.dados->>'imagem')
        on conflict(sala_id,codigo) do nothing;
        if found then perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||p_sala::text,true); end if;
    else raise exception 'Operação de banco desconhecida.';
    end if;
    return null;
end;
$$;

create function public.rpg9_banco(p_sala uuid,p_acao text,p_dados jsonb) returns jsonb language sql set search_path = ''
as $$ select rpg9.banco(p_sala,p_acao,p_dados); $$;
revoke execute on function rpg9.entregar(uuid,uuid,jsonb),rpg9.entregue(uuid,uuid),rpg9.reservar_codigo(),
    rpg9.banco(uuid,text,jsonb),public.rpg9_banco(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function rpg9.banco(uuid,text,jsonb),public.rpg9_banco(uuid,text,jsonb) to authenticated;

-- Seis pontos no nível inicial. Até quatro pontos de limitações podem financiar atributos positivos.
create function rpg9.pontos_gastos(p_atributos jsonb) returns integer language sql immutable set search_path = '' as $$
    select coalesce(sum(greatest(0,valor)),0)::int - least(4,coalesce(sum(greatest(0,-valor)),0))::int
    from (select value::integer valor from jsonb_each_text(p_atributos)) x;
$$;
revoke execute on function rpg9.pontos_gastos(jsonb) from public,anon,authenticated;


create or replace function rpg9.estado(p_sala uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_turno integer;
    v_sessao uuid;
begin
    if v_sala.modo <> 'rpg9' then
        return jsonb_build_object('modo', v_sala.modo);
    end if;
    select turno, sessao_ativa_id into strict v_turno, v_sessao from rpg9.mesas where sala_id = p_sala;
    return jsonb_build_object(
        'modo', 'rpg9', 'administrador', rpg9.eh_administrador(), 'mestre', v_mestre, 'eu', auth.uid(), 'turno', v_turno,
        'vez', v_sala.turno_usuario, 'dado_modo', v_sala.dado_modo,
        'dado_livre', v_mestre or v_sala.dado_modo = 'livre' or (
            v_sala.dado_modo = 'individual' and exists (
                select 1 from public.participantes p
                where p.sala_id = p_sala and p.usuario_id = auth.uid() and p.dado_autorizado
            )
        ),
        'campanha', v_sala.nome, 'sessao_ativa_id', v_sessao,
        'sessoes', coalesce((
            select jsonb_agg(jsonb_build_object('id', id, 'titulo', titulo) order by created_at desc, id)
            from rpg9.sessoes where sala_id = p_sala
        ), '[]'::jsonb),
        'tarefas', case when v_mestre then coalesce((
            select jsonb_agg(to_jsonb(t) - 'sala_id' order by lower(t.titulo), t.id)
            from rpg9.tarefas t where t.sala_id = p_sala
        ), '[]'::jsonb) else '[]'::jsonb end,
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
            where c.sala_id = p_sala and (v_mestre or c.publica or auth.uid() = any(c.disponivel_para) or rpg9.entregue(c.sala_id,c.id))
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
                where sala_id = p_sala and sessao_id is not distinct from v_sessao
                  and (v_mestre or auth.uid() = any(jogadores) or auth.uid() = defensor_id)
                order by (situacao = 'aberto') desc, created_at desc
                limit 30
            ) t left join rpg9.fichas f on f.sala_id = p_sala and f.id = t.npc_id
        ), '[]'::jsonb)
    );
end;
$$;

create or replace function rpg9.cartas_da_ficha(p_sala uuid, p_ficha uuid, p_mestre boolean)
returns jsonb language sql stable set search_path = '' as $$
    select coalesce(jsonb_agg(c.id order by lower(c.nome)), '[]'::jsonb)
    from rpg9.vinculos v join rpg9.cartas c on c.sala_id = v.sala_id and c.id = v.carta_id
    where v.sala_id = p_sala and v.ficha_id = p_ficha
      and (p_mestre or c.publica or auth.uid() = any(c.disponivel_para) or rpg9.entregue(c.sala_id,c.id));
$$;

create or replace function rpg9.ler_carta(p_sala uuid, p_carta uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_carta jsonb;
begin
    select to_jsonb(c) - 'sala_id' into v_carta
    from rpg9.cartas c
    where c.sala_id = p_sala and c.id = p_carta
      and (v_mestre or c.publica or auth.uid() = any(c.disponivel_para) or rpg9.entregue(c.sala_id,c.id));
    if not found then
        raise exception 'Esta carta não está disponível para você.';
    end if;
    if v_mestre then
        select v_carta || jsonb_build_object('fichas',coalesce((select jsonb_agg(ficha_id) from rpg9.destinos_carta
            where sala_id=p_sala and carta_id=p_carta),'[]'::jsonb),'autor',b.dono_id=auth.uid(),'guardada',b.dados is not null,
            'compartilhada',b.compartilhar) into v_carta from rpg9.banco_cartas b where b.codigo=v_carta->>'codigo';
    else
        v_carta := v_carta - 'disponivel_para';
    end if;
    return v_carta;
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
    v_pa_turno := coalesce(v_pa_turno,2+(v_nivel-1)/2);
    v_pa := coalesce(v_pa,v_pa_turno);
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

    if not v_mestre and rpg9.pontos_gastos(v_atributos)-(5+v_nivel) > coalesce((
        select greatest(0,rpg9.pontos_gastos(f.atributos)-(5+f.nivel)) from rpg9.fichas f
        where f.sala_id=p_sala.id and f.id=v_id and f.dono_id=auth.uid()
    ),0) then
        raise exception 'Os atributos superam o orçamento deste nível. O mestre pode conceder uma exceção.';
    end if;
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
              and (v_mestre or c.publica or auth.uid() = any(c.disponivel_para) or rpg9.entregue(c.sala_id,c.id));
            if not found then raise exception 'Carta % inexistente ou indisponível nesta sala.', v_codigo; end if;
            if v_carta = any(v_vinculos) then raise exception 'ID repetido na ficha: %.', v_codigo; end if;
            v_vinculos := array_append(v_vinculos, v_carta);
        end loop;
        delete from rpg9.vinculos v using rpg9.cartas c
        where v.ficha_id = v_id and v.sala_id = p_sala.id and c.id = v.carta_id
          and not (c.id = any(v_vinculos)) and (v_mestre or c.publica or auth.uid() = any(c.disponivel_para) or rpg9.entregue(c.sala_id,c.id));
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
            and (v_mestre or c.publica or auth.uid() = any(c.disponivel_para) or rpg9.entregue(c.sala_id,c.id))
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

create or replace function rpg9.rolar_avulso(p_sala public.salas, p_dados jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_dado integer := floor(random() * 10)::integer + 1;
    v_bonus integer := coalesce((p_dados->>'bonus')::integer, 0);
    v_ficha uuid := (p_dados->>'ficha_id')::uuid;
    v_carta_id uuid := (p_dados->>'carta_id')::uuid;
    v_carta rpg9.cartas;
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_faixa integer;
    v_texto text;
begin
    if not v_mestre and (p_sala.dado_modo = 'bloqueado' or
        (p_sala.dado_modo = 'individual' and not exists (
            select 1 from public.participantes where sala_id = p_sala.id
            and usuario_id = auth.uid() and dado_autorizado
        )) or (p_sala.turno_usuario is not null and p_sala.turno_usuario <> auth.uid())
    ) then
        raise exception 'Aguarde o mestre liberar o d10 para você.';
    end if;
    if v_carta_id is not null then
        select c.* into v_carta
        from rpg9.cartas c join rpg9.vinculos v on v.sala_id = c.sala_id and v.carta_id = c.id
        join rpg9.fichas f on f.sala_id = v.sala_id and f.id = v.ficha_id
        where c.sala_id = p_sala.id and c.id = v_carta_id and f.id = v_ficha
          and (v_mestre or f.dono_id = auth.uid())
          and (v_mestre or c.publica or auth.uid() = any(c.disponivel_para) or rpg9.entregue(c.sala_id,c.id)) and c.faixas is not null;
        if not found then
            raise exception 'Anexe à ficha uma carta disponível com faixas de dano.';
        end if;
        v_faixa := case when v_dado <= 3 then 1 when v_dado <= 7 then 2 else 3 end;
        v_texto := format('🎲 %s · 1d10 → %s / %s%s', v_carta.nome, v_dado, v_carta.faixas[v_faixa],
            case when v_carta.atributo is not null then ' + ' || v_carta.atributo else '' end);
    else
        if v_bonus not between -9999 and 9999 then
            raise exception 'Bônus fora do intervalo.';
        end if;
        v_texto := format('🎲 1d10 → %s%s = %s', v_dado, rpg9.notacao_bonus(v_bonus), v_dado + v_bonus);
    end if;
    return rpg9.publicar_dado(p_sala.id, v_texto);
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
        v_codigo := coalesce(v_codigo,'c-' || gen_random_uuid()::text);
        insert into rpg9.banco_cartas(codigo,dono_id) values(v_codigo,auth.uid()) on conflict do nothing;
        if not found then raise exception 'Já existe uma carta com o ID %. Use o banco para reutilizá-la.',v_codigo; end if;
        insert into rpg9.cartas (sala_id, codigo, nome, tipo, texto, pa, faixas, atributo, imagem, publica, disponivel_para)
        values (p_sala, coalesce(v_codigo, 'c-' || gen_random_uuid()::text), v_nome, v_tipo, v_texto, v_pa, v_faixas, v_atributo, v_imagem, v_publica, v_disponivel)
        on conflict (sala_id,codigo) do nothing returning id into v_id;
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
    perform rpg9.entregar(p_sala,v_id,p_dados);
    return v_id;
end;
$$;
