alter table rpg9.cartas
    add column basica boolean not null default false,
    add column limite_uso text not null default 'repetir'
        check (limite_uso in ('repetir','turno','cena','livre')),
    add check (not basica or (tipo <> 'Proteção' and pa is not null));

-- As cartas gratuitas já cadastradas mantêm a repetição gratuita.
update rpg9.cartas set limite_uso = 'livre' where pa = 0;

alter table rpg9.mesas add column cena_acoes integer not null default 1;
alter table rpg9.fichas add column usos_cartas_cena jsonb not null default '{}'::jsonb;

create table rpg9.bloqueios_basicas (
    sala_id uuid not null,
    carta_id uuid not null,
    ficha_id uuid not null,
    primary key (sala_id, carta_id, ficha_id),
    foreign key (sala_id, carta_id) references rpg9.cartas(sala_id,id) on delete cascade,
    foreign key (sala_id, ficha_id) references rpg9.fichas(sala_id,id) on delete cascade
);
create index bloqueios_basicas_ficha_idx on rpg9.bloqueios_basicas(sala_id, ficha_id);
alter table rpg9.bloqueios_basicas enable row level security;
revoke all on rpg9.bloqueios_basicas from public, anon, authenticated;

create function rpg9.pode_usar_basica(p_sala uuid, p_ficha uuid, p_carta uuid)
returns boolean language sql stable set search_path = '' as $$
    select not exists (
        select from rpg9.bloqueios_basicas
        where sala_id = p_sala and ficha_id = p_ficha and carta_id = p_carta
    );
$$;

create function rpg9.incluir_golpe_desarmado(p_sala uuid)
returns void language sql set search_path = '' as $$
    insert into rpg9.cartas(sala_id,nome,tipo,texto,pa,faixas,basica)
    values (p_sala,'Golpe desarmado (soco ou chute)','Arma',
        'Faça um ataque desarmado. Soco e chute compartilham os usos no turno. Se acertar, o golpe atinge a FV.',
        1,array[1,1,2],true);
$$;

revoke all on function rpg9.pode_usar_basica(uuid,uuid,uuid), rpg9.incluir_golpe_desarmado(uuid)
    from public, anon, authenticated;

select rpg9.incluir_golpe_desarmado(m.sala_id)
from rpg9.mesas m join public.salas s on s.id = m.sala_id where s.modo = 'rpg9';

create or replace function rpg9.estado(p_sala uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_turno integer;
    v_cena integer;
    v_sessao uuid;
begin
    if v_sala.modo <> 'rpg9' then
        return jsonb_build_object('modo', v_sala.modo);
    end if;
    select turno, cena_acoes, sessao_ativa_id into strict v_turno, v_cena, v_sessao from rpg9.mesas where sala_id = p_sala;
    return jsonb_build_object(
        'modo', 'rpg9', 'administrador', rpg9.eh_administrador(), 'mestre', v_mestre, 'eu', auth.uid(), 'turno', v_turno,
        'cena_acoes', v_cena, 'vez', v_sala.turno_usuario, 'dado_modo', v_sala.dado_modo,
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
                'cartas', rpg9.cartas_da_ficha(p_sala, f.id, v_mestre),
                'pa_reservado', case when f.tipo <> 'modelo' then rpg9.pa_de_protecao(p_sala, f.id) else 0 end,
                'acoes_basicas', coalesce((select jsonb_agg(c.id order by lower(c.nome))
                    from rpg9.cartas c where c.sala_id = p_sala and c.basica and f.tipo <> 'modelo'
                        and rpg9.pode_usar_basica(p_sala, f.id, c.id)), '[]'::jsonb),
                'cartas_disponiveis',coalesce((select jsonb_agg(d.carta_id order by d.carta_id)
                   from rpg9.destinos_carta d join rpg9.cartas c on c.id = d.carta_id
                   where d.sala_id=p_sala and d.ficha_id=f.id and not c.basica),'[]'::jsonb)
            ) order by lower(f.nome))
            from rpg9.fichas f
            where f.sala_id = p_sala and (v_mestre or f.dono_id = auth.uid())
        ), '[]'::jsonb),
        'modelo_ficha',case when not v_mestre and not exists(
            select from rpg9.fichas where sala_id=p_sala and dono_id=auth.uid()
        ) then (
            select (to_jsonb(f)-array['sala_id','notas']) || jsonb_build_object('cartas','[]'::jsonb)
            from rpg9.fichas f where f.sala_id=p_sala and f.tipo='modelo' order by f.id limit 1
        ) end,
        'cartas', coalesce((
            select jsonb_agg(jsonb_build_object('id', c.id, 'codigo', c.codigo, 'nome', c.nome, 'tipo', c.tipo, 'pa', c.pa,
                'basica', c.basica, 'limite_uso', c.limite_uso, 'faixas', c.faixas, 'atributo', c.atributo, 'revisao', c.revisao, 'publica', c.publica) order by lower(c.nome))
            from rpg9.cartas c
            where c.sala_id = p_sala and (v_mestre or (not c.basica and rpg9.entregue(p_sala,c.id)) or (c.basica and exists (
            select from rpg9.fichas f where f.sala_id = p_sala and f.dono_id = auth.uid()
                and rpg9.pode_usar_basica(p_sala, f.id, c.id)
        )))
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
      and (v_mestre or (not c.basica and rpg9.entregue(p_sala,c.id)) or (c.basica and exists (
            select from rpg9.fichas f where f.sala_id = p_sala and f.dono_id = auth.uid()
                and rpg9.pode_usar_basica(p_sala, f.id, c.id)
        )));
    if not found then
        raise exception 'Esta carta não está disponível para você.';
    end if;
    if v_mestre then
        select v_carta || jsonb_build_object('fichas',coalesce((select jsonb_agg(ficha_id) from rpg9.destinos_carta
            where sala_id=p_sala and carta_id=p_carta),'[]'::jsonb),
            'bloqueios_basicas', coalesce((select jsonb_agg(ficha_id) from rpg9.bloqueios_basicas
                where sala_id=p_sala and carta_id=p_carta),'[]'::jsonb),
            'equipadas',coalesce((select jsonb_agg(ficha_id) from rpg9.vinculos
                where sala_id=p_sala and carta_id=p_carta),'[]'::jsonb),'autor',b.dono_id=auth.uid(),'guardada',b.dados is not null,
            'compartilhada',b.compartilhar) into v_carta from rpg9.banco_cartas b where b.codigo=v_carta->>'codigo';
    else
        v_carta := v_carta - 'disponivel_para';
    end if;
    return v_carta;
end;
$$;

create or replace function rpg9.cartas_da_ficha(p_sala uuid, p_ficha uuid, p_mestre boolean)
returns jsonb language sql stable set search_path = '' as $$
    select coalesce(jsonb_agg(c.id order by lower(c.nome)), '[]'::jsonb)
    from rpg9.vinculos v join rpg9.cartas c on c.sala_id = v.sala_id and c.id = v.carta_id
    where v.sala_id = p_sala and v.ficha_id = p_ficha and not c.basica
      and (p_mestre or rpg9.ficha_tem_carta(p_sala,p_ficha,c.id));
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
            select 1 from rpg9.cartas c where c.sala_id = p_sala.id and c.id = v_carta and not c.basica
            and (v_mestre or rpg9.ficha_tem_carta(p_sala.id,v_ficha,c.id))
        ) then
            raise exception 'Esta carta não foi disponibilizada para você.';
        end if;
        if v_mestre and exists(select from rpg9.fichas where sala_id=p_sala.id and id=v_ficha and tipo in ('jogador','npc')) then
            insert into rpg9.destinos_carta values(p_sala.id,v_carta,v_ficha) on conflict do nothing;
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

create or replace function rpg9.salvar_ficha(p_sala public.salas, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_id uuid := (p_dados->>'id')::uuid;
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
            select c.id into v_carta from rpg9.cartas c where c.sala_id = p_sala.id and c.codigo = v_codigo and not c.basica
              and (v_mestre or rpg9.ficha_tem_carta(p_sala.id,v_id,c.id));
            if not found then raise exception 'Carta % inexistente ou indisponível nesta sala.', v_codigo; end if;
            if v_carta = any(v_vinculos) then raise exception 'ID repetido na ficha: %.', v_codigo; end if;
            v_vinculos := array_append(v_vinculos, v_carta);
        end loop;
        delete from rpg9.vinculos v using rpg9.cartas c
        where v.ficha_id = v_id and v.sala_id = p_sala.id and c.id = v.carta_id
          and not (c.id = any(v_vinculos)) and (v_mestre or rpg9.ficha_tem_carta(p_sala.id,v_id,c.id));
        if v_mestre then
            insert into rpg9.destinos_carta (sala_id,ficha_id,carta_id)
            select p_sala.id,v_id,id from unnest(v_vinculos) id
            where exists(select from rpg9.fichas where sala_id=p_sala.id and id=v_id and tipo in ('jogador','npc'))
            on conflict do nothing;
        end if;
        insert into rpg9.vinculos (sala_id, ficha_id, carta_id)
        select p_sala.id, v_id, id from unnest(v_vinculos) id on conflict do nothing;
    end if;
    return v_id;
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
    v_basica boolean := (p_dados->>'basica')::boolean;
    v_limite text := p_dados->>'limite_uso';
    v_bloqueios jsonb := p_dados->'bloqueios_basicas';
    v_atributo text := nullif(p_dados->>'atributo', '');
    v_imagem text := p_dados->>'imagem';
begin
    if v_limite is not null and v_limite not in ('repetir','turno','cena','livre') then
        raise exception 'Escolha um limite de uso válido.';
    end if;
    if jsonb_typeof(p_dados->'faixas') = 'array' then
        v_faixas := array(select value::integer from jsonb_array_elements_text(p_dados->'faixas'));
    end if;
    if v_id is null then
        if v_codigo is not null and v_codigo !~ '^[a-z0-9][a-z0-9_-]{0,39}$' then
            raise exception 'Use de 1 a 40 letras sem acento, números, hífens ou sublinhados no ID.';
        end if;
        v_codigo := coalesce(v_codigo,'c-' || gen_random_uuid()::text);
        insert into rpg9.banco_cartas(codigo,dono_id) values(v_codigo,auth.uid()) on conflict do nothing;
        if not found then raise exception 'Já existe uma carta com o ID %. Use o banco para reutilizá-la.',v_codigo; end if;
        insert into rpg9.cartas (sala_id, codigo, nome, tipo, texto, pa, faixas, atributo, imagem, publica, disponivel_para, basica, limite_uso)
        values (p_sala, coalesce(v_codigo, 'c-' || gen_random_uuid()::text), v_nome, v_tipo, v_texto, v_pa, v_faixas, v_atributo, v_imagem, false, ARRAY[]::uuid[],
            coalesce(v_basica,false), coalesce(v_limite,case when v_pa=0 then 'turno' else 'repetir' end))
        on conflict (sala_id,codigo) do nothing returning id, basica into v_id, v_basica;
        if not found then raise exception 'Já existe uma carta com o ID %.', v_codigo; end if;
    else
        update rpg9.cartas
        set nome = v_nome, tipo = v_tipo, texto = v_texto, pa = v_pa, faixas = v_faixas, atributo = v_atributo,
            imagem = case when p_dados ? 'imagem' then v_imagem else imagem end,
            basica = coalesce(v_basica,basica), limite_uso = coalesce(v_limite,limite_uso),
            publica = false, disponivel_para = ARRAY[]::uuid[], revisao = revisao + 1
        where sala_id = p_sala and id = v_id and revisao = (p_dados->>'revisao')::integer
        returning basica into v_basica;
        if not found then
            raise exception 'A carta foi atualizada. Reabra a carta antes de salvar.';
        end if;
    end if;
    if v_basica then
        if p_dados ? 'bloqueios_basicas' then
            if jsonb_typeof(v_bloqueios) is distinct from 'array' or exists (
                select from jsonb_array_elements_text(v_bloqueios) item(id)
                where not exists (select from rpg9.fichas f where f.sala_id = p_sala
                    and f.id = item.id::uuid and f.tipo in ('jogador','npc'))
            ) then raise exception 'Selecione fichas desta campanha.'; end if;
            delete from rpg9.bloqueios_basicas where sala_id = p_sala and carta_id = v_id;
            insert into rpg9.bloqueios_basicas(sala_id,carta_id,ficha_id)
            select distinct p_sala, v_id, item.id::uuid from jsonb_array_elements_text(v_bloqueios) item(id);
        end if;
    elsif p_dados ? 'fichas_acesso' then
        perform rpg9.definir_acesso_carta(p_sala,v_id,p_dados->'fichas_acesso');
    else
        perform rpg9.entregar(p_sala,v_id,p_dados);
    end if;
    return v_id;
end;
$$;

create or replace function rpg9.criar_sala(p_nome_sala text, p_nome_jogador text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala jsonb := public.criar_sala(p_nome_sala, p_nome_jogador);
    v_id uuid := (v_sala->>'id')::uuid;
begin
    update public.salas set modo = 'rpg9' where id = v_id;
    insert into rpg9.mesas (sala_id) values (v_id) on conflict do nothing;

    insert into rpg9.cartas (sala_id, nome, tipo, texto, pa, faixas, atributo, publica)
    values
        (v_id, 'Espada de ronda', 'Arma', 'Ataque com A. Um acerto atinge a FV. Pode aparar um golpe físico compatível com F a 0 PA. Se igualar ou superar o ataque, detém o golpe. Num 1 natural ao aparar, reduza cada faixa em 1, até 0. A lâmina fica inutilizada se a faixa média chegar a 0.', 2, array[2,4,6], 'F', false),
        (v_id, 'Arco de caça', 'Arma', 'Dispare com A contra a defesa pertinente. Um acerto atinge a FV. O disparo exige um alvo ao alcance e gasta uma flecha.', 1, array[2,3,5], 'F', false),
        (v_id, 'Escudo de ferro', 'Proteção', 'Defenda com F + 2 contra um golpe físico que alcance o escudo. Se bloquear, o dano atinge a estrutura, que começa em 15. Ao chegar a 0, o escudo quebra e o excedente atinge a FV. Num 1 natural na defesa, reduza o bônus em 1, até 0.', 0, null, null, false),
        (v_id, 'Gazuas ressonantes', 'Item', 'Encoste as hastes num mecanismo que produza vibrações e use P + 1 para identificar os encaixes. Se decifrar a trava e ela for o único obstáculo, abra-a. É preciso alcançar o mecanismo e distinguir seu sinal.', 1, null, null, false),
        (v_id, 'Último clique', 'Técnica', 'Uma vez por cena, depois de rolar com gazuas e antes de aplicar o efeito, some +1 ao total se puder ficar em silêncio por um instante.', null, null, null, false),
        (v_id, 'Chave da corrente', 'Item', 'No cadeado da balsa, a chave solta a corrente sem teste. É preciso chegar ao cadeado e ter uma mão livre. Em turnos, girá-la custa 1 PA.', 1, null, null, false),
        (v_id, 'Dreno mágico', 'Magia', 'Toque uma criatura com FE e dispute E contra sua resposta. Um acerto atinge a FE. Se houver perda, uma marca retém os pontos drenados. Em lugar seguro, alguém com E pode gastar 1 PA para apagar a marca. Uma noite de repouso recupera os pontos retidos, até o máximo.', 2, array[1,2,4], 'E', false),
        (v_id, 'Atar', 'Magia', 'Use E contra uma defesa que possa impedir o laço. Após acertar, role a potência. Se superar a FV atual do alvo, prenda seus pés até o fim do seu próximo turno. Um aliado ao alcance pode soltá-lo por 1 PA. A FV fica intacta.', 2, array[1,3,5], 'A', false),
        (v_id, 'Porta da casa de medição', 'Outro', 'F contra ND 7 força a porta, faz barulho e racha a travessa. A trava vibrante pode ser aberta em silêncio com ND 9. O mestre anuncia o custo de insistir antes de uma nova tentativa.', null, null, null, false),
        (v_id, 'Juramento de vigia', 'Técnica', 'Quando pedirem a chave sob risco para a população, defenda com D. Na cena da balsa, o mestre pede +4 de margem acumulada. Empatar ou perder encerra a tentativa de quem tomou a iniciativa.', null, null, null, false),
        (v_id, 'Remo ferrado', 'Arma', 'Em alcance próximo, ataque com A. Um acerto atinge a FV. Um escudo pode interceptar o golpe.', 1, array[2,3,4], 'F', false),
        (v_id, 'Sopro de brasa', 'Técnica', 'Escolha um alvo visível ao alcance do sopro e ataque com E. Um acerto atinge a FV e acende material seco que o sopro atingir.', 2, array[4,6,8], null, false);

    insert into rpg9.fichas (sala_id, tipo, nome, nivel, atributos, forcas, pa, pa_turno, notas)
    select v_id, s.tipo, s.nome, s.nivel, s.atributos::jsonb, jsonb_build_object(
        'FV', jsonb_build_object('maximo', s.fv, 'atual', s.fv, 'limite', null),
        'FM', jsonb_build_object('maximo', s.fm, 'atual', s.fm, 'limite', null),
        'FE', jsonb_build_object('maximo', s.fe, 'atual', s.fe, 'limite', null)
    ), s.pa, s.pa, s.notas
    from (values
        ('modelo', 'Sophia', 1, '{"F":0,"A":3,"V":0,"I":1,"P":2,"D":-1,"E":-1,"C":1,"S":1}', 8, 6, 4, 2,
            'Ladra. Procura uma passagem seca para os vizinhos.'),
        ('npc', 'Ivo', 1, '{"F":1,"A":1,"V":1,"I":0,"P":1,"D":2,"E":0,"C":0,"S":0}', 8, 8, 2, 2,
            'Vigia. Guarda a chave da corrente da balsa.'),
        ('npc', 'Ogro do vau', 2, '{"F":3,"A":1,"V":2,"I":-1,"P":1,"D":0,"E":0,"C":-1,"S":0}', 16, 4, 2, 2,
            'Barqueiro. Segura a balsa com uma mão e o remo com a outra.'),
        ('npc', 'Dragão das telhas', 8, '{"F":7,"A":3,"V":5,"I":5,"P":4,"D":4,"E":6,"C":-2,"S":2}', 46, 42, 28, 5,
            'Coleciona os sinos de bronze das aldeias que o desafiaram.')
    ) as s(tipo, nome, nivel, atributos, fv, fm, fe, pa, notas);

    insert into rpg9.vinculos (sala_id, ficha_id, carta_id)
    select v_id, f.id, c.id
    from (values
        ('Sophia', 'Gazuas ressonantes'), ('Sophia', 'Último clique'),
        ('Ivo', 'Juramento de vigia'), ('Ivo', 'Chave da corrente'),
        ('Ogro do vau', 'Remo ferrado'), ('Dragão das telhas', 'Sopro de brasa')
    ) as kit(personagem, carta)
    join rpg9.fichas f on f.sala_id = v_id and f.nome = kit.personagem
    join rpg9.cartas c on c.sala_id = v_id and c.nome = kit.carta;

    update rpg9.cartas set limite_uso = 'livre' where sala_id = v_id and pa = 0;
    perform rpg9.incluir_golpe_desarmado(v_id);
    return v_sala || jsonb_build_object('modo', 'rpg9', 'papel', 'mestre');
end;
$$;

create or replace function rpg9.usar_cartas(p_sala public.salas, p_dados jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_ficha rpg9.fichas;
    v_mesa rpg9.mesas;
    v_carta rpg9.cartas;
    v_acao jsonb;
    v_usadas uuid[] := '{}';
    v_custo bigint := 0;
    v_reservado bigint;
    v_disponivel bigint;
    v_custo_carta bigint;
    v_usos integer;
    v_usos_por_carta jsonb;
    v_usos_na_cena jsonb;
    v_linhas text[] := '{}';
    v_linha text;
    v_resumo text;
    v_dado integer;
    v_base integer;
    v_atributo integer;
    v_bonus integer;
begin
    if not v_mestre and (p_sala.dado_modo = 'bloqueado' or
        (p_sala.dado_modo = 'individual' and not exists (
            select 1 from public.participantes where sala_id = p_sala.id
                and usuario_id = auth.uid() and dado_autorizado
        )) or (p_sala.turno_usuario is not null and p_sala.turno_usuario <> auth.uid())) then
        raise exception 'Aguarde o mestre liberar a ação para você.';
    end if;
    select * into strict v_mesa from rpg9.mesas where sala_id = p_sala.id;
    if v_mesa.turno is distinct from (p_dados->>'turno')::integer
        or v_mesa.sessao_ativa_id is distinct from (p_dados->>'sessao_id')::uuid then
        raise exception 'O turno ou a sessão mudou. Abra o seletor novamente.';
    end if;
    if p_dados ? 'cena_acoes' and v_mesa.cena_acoes is distinct from (p_dados->>'cena_acoes')::integer then
        raise exception 'O mestre iniciou outra cena. Abra o seletor novamente.';
    end if;
    select * into v_ficha from rpg9.fichas
    where sala_id = p_sala.id and id = (p_dados->>'ficha_id')::uuid and tipo <> 'modelo'
        and (v_mestre or dono_id = auth.uid());
    if not found then
        raise exception 'Ficha indisponível para esta ação.';
    end if;
    if v_ficha.revisao is distinct from (p_dados->>'revisao')::integer then
        raise exception 'A ficha mudou. Confira o saldo de PA antes de enviar novamente.';
    end if;
    if jsonb_typeof(p_dados->'acoes') is distinct from 'array' then
        raise exception 'Selecione as cartas que quer usar.';
    end if;
    if jsonb_array_length(p_dados->'acoes') not between 1 and 100 then
        raise exception 'Selecione de 1 a 100 ações.';
    end if;

    v_reservado := rpg9.pa_de_protecao(p_sala.id, v_ficha.id);
    v_disponivel := greatest(0, v_ficha.pa - v_reservado);
    v_usos_por_carta := v_ficha.usos_cartas_turno;
    v_usos_na_cena := v_ficha.usos_cartas_cena;
    for v_acao in select value from jsonb_array_elements(p_dados->'acoes') loop
        select c.* into v_carta from rpg9.cartas c
        where c.sala_id = p_sala.id and c.id = (v_acao->>'id')::uuid and (
            (c.basica and rpg9.pode_usar_basica(p_sala.id, v_ficha.id, c.id))
            or (not c.basica and exists (select from rpg9.vinculos v where v.sala_id = c.sala_id
                and v.carta_id = c.id and v.ficha_id = v_ficha.id)
                and (v_mestre or rpg9.ficha_tem_carta(p_sala.id, v_ficha.id, c.id)))
        );
        if not found or v_carta.pa is null or v_carta.id = any(v_usadas) then
            raise exception 'Selecione ações disponíveis com custo em PA definido, uma vez por envio.';
        end if;
        if v_carta.revisao is distinct from (v_acao->>'revisao')::integer then
            raise exception 'Uma carta selecionada mudou. Abra o seletor novamente.';
        end if;
        if v_carta.tipo = 'Proteção' and v_carta.pa > 0 then
            raise exception '% já está equipada e reserva % PA por turno.', v_carta.nome, v_carta.pa;
        end if;
        v_usadas := array_append(v_usadas, v_carta.id);
        v_usos := coalesce((v_usos_por_carta->>v_carta.id::text)::integer, 0);
        if v_carta.limite_uso = 'turno' and v_usos > 0 then
            raise exception '% já foi usada neste turno.', v_carta.nome;
        end if;
        if v_carta.limite_uso = 'cena' and v_usos_na_cena ? v_carta.id::text then
            raise exception '% já foi usada nesta cena.', v_carta.nome;
        end if;
        v_custo_carta := v_carta.pa;
        if v_carta.limite_uso = 'repetir' and v_usos > 0 then
            -- O menor custo inicial para calcular a repetição é 1 PA.
            v_custo_carta := greatest(1, v_carta.pa)::bigint * (1::bigint << least(v_usos, 31));
        end if;
        v_custo := v_custo + v_custo_carta;
        if v_custo > v_disponivel then
            raise exception 'PA insuficiente para as ações selecionadas. % custa % PA no %º uso deste turno.',
                v_carta.nome, v_custo_carta, v_usos + 1;
        end if;
        v_usos_por_carta := jsonb_set(v_usos_por_carta, array[v_carta.id::text], to_jsonb(v_usos + 1));
        v_usos_na_cena := v_usos_na_cena || jsonb_build_object(v_carta.id::text, true);

        v_resumo := regexp_replace(trim(v_carta.texto), '[[:space:]]+', ' ', 'g');
        if char_length(v_resumo) > 160 then
            v_resumo := left(v_resumo, 157) || '…';
        end if;
        v_linha := format('• %s (%s PA%s) · %s', v_carta.nome, v_custo_carta,
            case when v_usos > 0 then format(' · %sº uso', v_usos + 1) else '' end, v_resumo);
        if coalesce((v_acao->>'rolar')::boolean, false) then
            v_bonus := coalesce((v_acao->>'bonus')::integer, 0);
            if v_carta.faixas is null or v_bonus not between -9999 and 9999 then
                raise exception 'Rolagem ou ajuste inválido para esta carta.';
            end if;
            v_dado := floor(random() * 10)::integer + 1;
            v_base := v_carta.faixas[case when v_dado <= 3 then 1 when v_dado <= 7 then 2 else 3 end];
            v_atributo := coalesce((v_ficha.atuais->>v_carta.atributo)::integer,
                (v_ficha.atributos->>v_carta.atributo)::integer, 0);
            v_linha := v_linha || format(' · d10: %s · %s: %s%s%s = %s',
                v_dado, case when v_carta.tipo = 'Arma' then 'Dano' else 'Potência' end, v_base,
                case when v_carta.atributo is null then '' else
                    format(' %s (%s atual)', ltrim(rpg9.notacao_bonus(v_atributo)), v_carta.atributo) end,
                case when v_bonus = 0 then '' else ' ' || ltrim(rpg9.notacao_bonus(v_bonus)) || ' (ajuste)' end,
                v_base::bigint + v_atributo + v_bonus);
        end if;
        v_linhas := array_append(v_linhas, v_linha);
    end loop;

    update rpg9.fichas
    set pa = pa - v_custo, usos_cartas_turno = v_usos_por_carta, usos_cartas_cena = v_usos_na_cena, revisao = revisao + 1
    where sala_id = p_sala.id and id = v_ficha.id;
    return rpg9.publicar_dado(p_sala.id, format(
        E'%s · Turno %s\n%s\nNesta ação: %s PA · Restam %s/%s PA%s',
        v_ficha.nome, v_mesa.turno, array_to_string(v_linhas, E'\n'),
        v_custo, v_disponivel - v_custo, v_ficha.pa_turno,
        case when v_reservado > 0 then format(' · Proteções: %s PA reservados', v_reservado) else '' end));
end;
$$;

create or replace function rpg9.operar(p_sala uuid, p_acao text, p_dados jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala, true);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_id uuid;
    v_evento jsonb;
begin
    if v_sala.modo <> 'rpg9' or jsonb_typeof(p_dados) is distinct from 'object' then
        raise exception 'Operação indisponível nesta sala.';
    end if;
    if not v_mestre and p_acao in ('carta', 'vez', 'avancar', 'efeito', 'encerrar_efeito',
        'criar_teste', 'liberar', 'rolar_npc', 'fechar_etapa',
        'criar_sessao', 'ativar_sessao', 'preparar_tarefa', 'nova_cena_acoes') then
        raise exception 'Esta ação é reservada ao mestre.';
    end if;
    if p_acao in ('criar_teste', 'rolar') and (p_dados ? 'sessao_id')
        and (p_dados->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(p_sala) then
        raise exception 'O mestre mudou a sessão. Abra o formulário novamente.';
    end if;
    case p_acao
        when 'ficha' then v_id := rpg9.salvar_ficha(v_sala, p_dados);
        when 'carta' then v_id := rpg9.salvar_carta(p_sala, p_dados);
        when 'vinculo' then perform rpg9.vincular(v_sala, p_dados);
        when 'vez' then perform rpg9.controlar_turno(p_sala, p_acao, p_dados);
        when 'avancar' then
            perform rpg9.controlar_turno(p_sala, p_acao, p_dados);
            update rpg9.fichas
            set pa = pa_turno, usos_cartas_turno = '{}'::jsonb, revisao = revisao + 1
            where sala_id = p_sala and tipo <> 'modelo'
                and (pa <> pa_turno or usos_cartas_turno <> '{}'::jsonb);
        when 'nova_cena_acoes' then
            update rpg9.mesas set cena_acoes = cena_acoes + 1
            where sala_id = p_sala and cena_acoes = (p_dados->>'cena_acoes')::integer;
            if not found then raise exception 'O mestre já iniciou outra cena.'; end if;
            update rpg9.fichas set usos_cartas_cena = '{}'::jsonb, revisao = revisao + 1
            where sala_id = p_sala and usos_cartas_cena <> '{}'::jsonb;
        when 'efeito', 'encerrar_efeito' then perform rpg9.controlar_efeito(p_sala, p_acao, p_dados);
        when 'criar_sessao', 'ativar_sessao' then v_id := rpg9.ativar_sessao(p_sala, p_acao, p_dados);
        when 'preparar_tarefa' then v_id := rpg9.preparar_tarefa(p_sala, p_dados);
        when 'criar_teste' then v_id := rpg9.criar_teste(p_sala, p_dados);
        when 'propor' then perform rpg9.propor_jogada(p_sala, p_dados);
        when 'liberar' then perform rpg9.liberar_jogada(p_sala, p_dados);
        when 'rolar_teste', 'rolar_npc' then v_evento := rpg9.rolar_teste(v_sala, p_acao, p_dados);
        when 'fechar_etapa' then perform rpg9.fechar_etapa(p_sala, p_dados);
        when 'usar_cartas' then v_evento := rpg9.usar_cartas(v_sala, p_dados);
        when 'rolar' then return jsonb_build_object('evento', rpg9.rolar_avulso(v_sala, p_dados));
        else raise exception 'Operação RPG 9 desconhecida.';
    end case;
    perform realtime.send('{}'::jsonb, 'rpg9_alterado', 'mesa-' || p_sala::text, true);
    return jsonb_build_object('id', v_id, 'evento', v_evento);
end;
$$;

create or replace function rpg9.banco(p_sala uuid,p_acao text,p_dados jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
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
                'faixas',c.faixas,'atributo',c.atributo,'imagem',c.imagem,'basica',c.basica,'limite_uso',c.limite_uso), compartilhar=coalesce((p_dados->>'compartilhar')::boolean,false)
        where codigo=c.codigo and dono_id=auth.uid();
        if not found then raise exception 'Somente o autor pode atualizar este modelo.'; end if;
    elsif p_acao='retirar' then
        update rpg9.banco_cartas set dados=null,compartilhar=false
            where codigo=p_dados->>'codigo' and dono_id=auth.uid();
        if not found then raise exception 'Somente o autor pode retirar este modelo do banco.'; end if;
        delete from rpg9.banco_cartas modelo where modelo.codigo=p_dados->>'codigo' and modelo.dados is null
            and not exists(select from rpg9.cartas existente where existente.codigo=modelo.codigo);
    elsif p_acao='usar' then
        select * into b from rpg9.banco_cartas where codigo=p_dados->>'codigo' and dados is not null and (dono_id=auth.uid() or compartilhar);
        if not found then raise exception 'Modelo indisponível.'; end if;
        insert into rpg9.cartas(sala_id,codigo,nome,tipo,texto,pa,faixas,atributo,imagem,basica,limite_uso)
        values(p_sala,b.codigo,b.dados->>'nome',b.dados->>'tipo',b.dados->>'texto',(b.dados->>'pa')::int,
            case when jsonb_typeof(b.dados->'faixas')='array' then array(select value::int from jsonb_array_elements_text(b.dados->'faixas')) end,
            b.dados->>'atributo',b.dados->>'imagem',coalesce((b.dados->>'basica')::boolean,false),
            coalesce(b.dados->>'limite_uso',case when (b.dados->>'pa')::integer=0 then 'livre' else 'repetir' end))
        on conflict(sala_id,codigo) do nothing;
        if found then perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||p_sala::text,true); end if;
    else raise exception 'Operação de banco desconhecida.';
    end if;
    return null;
end;
$$;
