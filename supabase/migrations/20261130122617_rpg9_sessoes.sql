create table rpg9.sessoes (
    id uuid primary key default gen_random_uuid(),
    sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
    titulo text not null check (char_length(titulo) between 1 and 120),
    created_at timestamptz not null default now(),
    unique (sala_id, id)
);

alter table rpg9.mesas
    add column sessao_ativa_id uuid,
    add foreign key (sala_id, sessao_ativa_id) references rpg9.sessoes(sala_id, id);

alter table rpg9.testes
    add column sessao_id uuid,
    add foreign key (sala_id, sessao_id) references rpg9.sessoes(sala_id, id) on delete cascade;

alter table public.eventos
    add column sessao_rpg9_id uuid references rpg9.sessoes(id) on delete cascade;

create index rpg9_testes_sessao_idx on rpg9.testes (sala_id, sessao_id, created_at desc);
create index eventos_campanha_sessao_idx on public.eventos (sala, sessao_rpg9_id, created_at desc, id desc);
create index eventos_sessao_rpg9_idx on public.eventos (sessao_rpg9_id) where sessao_rpg9_id is not null;

create table rpg9.tarefas (
    id uuid primary key default gen_random_uuid(),
    sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
    titulo text not null check (char_length(titulo) between 1 and 200),
    modo text not null check (modo in ('nd', 'nd_acumulado', 'disputa', 'disputa_acumulada')),
    nd integer,
    meta integer check (meta > 0),
    check ((modo in ('nd', 'nd_acumulado')) = (nd is not null)),
    check ((modo in ('nd_acumulado', 'disputa_acumulada')) = (meta is not null))
);

create index rpg9_tarefas_sala_idx on rpg9.tarefas (sala_id, lower(titulo));

alter table rpg9.sessoes enable row level security;
alter table rpg9.tarefas enable row level security;
revoke all on rpg9.sessoes, rpg9.tarefas from public, anon, authenticated;

-- NULL representa a sessão inicial e mantém o histórico das salas existentes.
create function rpg9.sessao_ativa(p_sala uuid)
returns uuid language sql stable set search_path = '' as $$
    select sessao_ativa_id from rpg9.mesas where sala_id = p_sala;
$$;

create function rpg9.ativar_sessao(p_sala uuid, p_acao text, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_sessao uuid := (p_dados->>'sessao_id')::uuid;
    v_titulo text := btrim(coalesce(p_dados->>'titulo', ''), E' \t\r\n');
begin
    if p_acao = 'criar_sessao' then
        if char_length(v_titulo) not between 1 and 120 then
            raise exception 'Digite um título para a sessão de até 120 caracteres.';
        end if;
        insert into rpg9.sessoes (sala_id, titulo) values (p_sala, v_titulo)
        returning id into v_sessao;
    elsif not (p_dados ? 'sessao_id') or (v_sessao is not null and not exists (
        select 1 from rpg9.sessoes where sala_id = p_sala and id = v_sessao
    )) then
        raise exception 'Selecione uma sessão desta campanha.';
    end if;

    update rpg9.mesas set sessao_ativa_id = v_sessao where sala_id = p_sala;
    return v_sessao;
end;
$$;

create function rpg9.preparar_tarefa(p_sala uuid, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_id uuid;
    v_titulo text := btrim(coalesce(p_dados->>'titulo', ''), E' \t\r\n');
begin
    if char_length(v_titulo) not between 1 and 200 then
        raise exception 'Digite um título para a tarefa de até 200 caracteres.';
    end if;
    insert into rpg9.tarefas (sala_id, titulo, modo, nd, meta)
    values (p_sala, v_titulo, p_dados->>'modo', (p_dados->>'nd')::integer, (p_dados->>'meta')::integer)
    returning id into v_id;
    return v_id;
end;
$$;

create or replace function rpg9.estado(p_sala uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_turno integer;
    v_sessao uuid;
begin
    if v_sala.modo = 'generico' then
        return jsonb_build_object('modo', 'generico');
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
                where sala_id = p_sala and sessao_id is not distinct from v_sessao
                  and (v_mestre or auth.uid() = any(jogadores) or auth.uid() = defensor_id)
                order by (situacao = 'aberto') desc, created_at desc
                limit 30
            ) t left join rpg9.fichas f on f.sala_id = p_sala and f.id = t.npc_id
        ), '[]'::jsonb)
    );
end;
$$;

create or replace function rpg9.criar_teste(p_sala uuid, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_id uuid;
    v_sessao uuid := rpg9.sessao_ativa(p_sala);
    v_jogadores uuid[] := array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'jogadores'));
    v_npc uuid := (p_dados->>'npc_id')::uuid;
    v_defensor uuid := (p_dados->>'defensor_id')::uuid;
    v_bonus_npc integer := (p_dados->>'bonus_npc')::integer;
begin
    if cardinality(v_jogadores) = 0 or array_position(v_jogadores, null) is not null or exists (
        select 1 from unnest(v_jogadores) j(id)
        where not exists (select 1 from public.participantes p where p.sala_id = p_sala and p.usuario_id = j.id)
    ) or (v_defensor is not null and not exists (
        select 1 from public.participantes where sala_id = p_sala and usuario_id = v_defensor
    )
    ) then
        raise exception 'Selecione quem vai agir entre os participantes da sala.';
    end if;
    if v_npc is not null and not exists (
        select 1 from rpg9.fichas where id = v_npc and sala_id = p_sala and tipo = 'npc'
    ) then
        raise exception 'Selecione um NPC desta sala.';
    end if;
    if v_defensor is not null and v_defensor = any(v_jogadores) then
        raise exception 'Escolha um defensor diferente de quem toma a iniciativa.';
    end if;
    if not coalesce(v_bonus_npc between -9999 and 9999, true) then
        raise exception 'Bônus do NPC fora do intervalo.';
    end if;
    insert into rpg9.testes (sala_id, sessao_id, titulo, modo, nd, meta, jogadores, npc_id, defensor_id, atributo_npc, bonus_npc)
    values (p_sala, v_sessao, coalesce(nullif(btrim(p_dados->>'titulo', E' \t\r\n'), ''),
        case p_dados->>'modo'
            when 'nd' then 'Teste contra ND'
            when 'nd_acumulado' then 'ND prolongado'
            when 'disputa' then 'Disputa simples'
            when 'disputa_acumulada' then 'Disputa cumulativa'
        end), p_dados->>'modo', (p_dados->>'nd')::integer,
        (p_dados->>'meta')::integer, v_jogadores, v_npc, v_defensor, p_dados->>'atributo_npc', v_bonus_npc)
    returning id into v_id;
    return v_id;
end;
$$;

create or replace function rpg9.teste_aberto(p_sala uuid, p_dados jsonb)
returns rpg9.testes language plpgsql set search_path = '' as $$
declare
    v_teste rpg9.testes;
begin
    select * into v_teste from rpg9.testes
    where sala_id = p_sala and id = (p_dados->>'teste_id')::uuid
      and sessao_id is not distinct from rpg9.sessao_ativa(p_sala)
      and situacao = 'aberto' and etapa = (p_dados->>'etapa')::integer;
    if not found then
        raise exception 'Essa etapa já mudou ou é de outra sessão. Confira o estado do teste.';
    end if;
    return v_teste;
end;
$$;

create or replace function rpg9.publicar_dado(p_sala uuid, p_conteudo text)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_evento public.eventos;
begin
    insert into public.eventos (sala, jogador, tipo, conteudo, usuario_id, sessao_rpg9_id)
    select p_sala::text, p.nome, 'dado', p_conteudo, auth.uid(), rpg9.sessao_ativa(p_sala)
    from public.participantes p where p.sala_id = p_sala and p.usuario_id = auth.uid()
    returning * into strict v_evento;
    return to_jsonb(v_evento);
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
        'criar_sessao', 'ativar_sessao', 'preparar_tarefa') then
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
        when 'vez', 'avancar' then perform rpg9.controlar_turno(p_sala, p_acao, p_dados);
        when 'efeito', 'encerrar_efeito' then perform rpg9.controlar_efeito(p_sala, p_acao, p_dados);
        when 'criar_sessao', 'ativar_sessao' then v_id := rpg9.ativar_sessao(p_sala, p_acao, p_dados);
        when 'preparar_tarefa' then v_id := rpg9.preparar_tarefa(p_sala, p_dados);
        when 'criar_teste' then v_id := rpg9.criar_teste(p_sala, p_dados);
        when 'propor' then perform rpg9.propor_jogada(p_sala, p_dados);
        when 'liberar' then perform rpg9.liberar_jogada(p_sala, p_dados);
        when 'rolar_teste', 'rolar_npc' then v_evento := rpg9.rolar_teste(v_sala, p_acao, p_dados);
        when 'fechar_etapa' then perform rpg9.fechar_etapa(p_sala, p_dados);
        when 'rolar' then return jsonb_build_object('evento', rpg9.rolar_avulso(v_sala, p_dados));
        else raise exception 'Operação RPG 9 desconhecida.';
    end case;
    perform realtime.send('{}'::jsonb, 'rpg9_alterado', 'mesa-' || p_sala::text, true);
    return jsonb_build_object('id', v_id, 'evento', v_evento);
end;
$$;

create or replace function public.enviar_evento(p_sala uuid, p_tipo text, p_conteudo text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_usuario uuid := auth.uid();
    v_sala public.salas;
    v_p public.participantes;
    v_evento uuid;
    v_sessao uuid;
    v_modo text;
    v_autorizado boolean;
begin
    if v_usuario is null then raise exception 'Usuario nao identificado'; end if;
    if p_tipo is null or p_tipo not in ('chat','dado') then raise exception 'Tipo de evento invalido'; end if;
    if p_conteudo is null or char_length(trim(p_conteudo)) not between 1 and 1000 then
        raise exception 'Conteudo invalido';
    end if;
    select * into v_sala from public.salas where id = p_sala for share;
    if not found then raise exception 'Sala inexistente ou acesso nao autorizado'; end if;
    select * into v_p from public.participantes where sala_id = p_sala and usuario_id = v_usuario;
    if not found then raise exception 'Usuario nao pertence a esta sala'; end if;
    if p_tipo = 'dado' and v_sala.modo = 'rpg9' then
        raise exception 'Use o d10 da mesa RPG 9.';
    end if;
    if v_usuario <> v_sala.mestre_id then
        v_modo := case p_tipo when 'chat' then v_sala.chat_modo else v_sala.dado_modo end;
        v_autorizado := case p_tipo when 'chat' then v_p.chat_autorizado else v_p.dado_autorizado end;
        if v_modo = 'bloqueado' or (v_modo = 'individual' and not v_autorizado) then
            raise exception 'Acao bloqueada pelo mestre';
        end if;
    end if;
    if v_sala.modo = 'rpg9' then
        v_sessao := rpg9.sessao_ativa(p_sala);
    end if;
    insert into public.eventos (sala, jogador, tipo, conteudo, usuario_id, sessao_rpg9_id)
    values (p_sala::text, v_p.nome, p_tipo, trim(p_conteudo), v_usuario, v_sessao)
    returning id into v_evento;
    return v_evento;
end;
$$;

create function rpg9.enviar_chat(p_sala uuid, p_conteudo text, p_sessao uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_evento uuid := public.enviar_evento(p_sala, 'chat', p_conteudo);
begin
    -- enviar_evento valida o participante e mantém FOR SHARE na sala até o fim da transação.
    if not exists (
        select 1 from rpg9.mesas where sala_id = p_sala and sessao_ativa_id is not distinct from p_sessao
    ) then
        raise exception 'A sessão ativa mudou. Confira o chat antes de enviar.';
    end if;
    return v_evento;
end;
$$;

create function public.rpg9_enviar_chat(p_sala uuid, p_conteudo text, p_sessao uuid)
returns uuid language sql set search_path = '' as $$
    select rpg9.enviar_chat(p_sala, p_conteudo, p_sessao);
$$;

revoke execute on function rpg9.sessao_ativa(uuid), rpg9.ativar_sessao(uuid,text,jsonb),
    rpg9.preparar_tarefa(uuid,jsonb), rpg9.enviar_chat(uuid,text,uuid),
    public.rpg9_enviar_chat(uuid,text,uuid) from public, anon, authenticated;
grant execute on function rpg9.enviar_chat(uuid,text,uuid), public.rpg9_enviar_chat(uuid,text,uuid)
    to authenticated;
