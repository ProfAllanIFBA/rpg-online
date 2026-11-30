alter table public.salas
    add column modo text not null default 'generico'
    check (modo in ('generico', 'rpg9'));

create schema rpg9;
revoke all on schema rpg9 from public, anon, authenticated;

create table rpg9.mesas (
    sala_id uuid primary key references public.salas(id) on delete cascade,
    turno integer not null default 1 check (turno > 0)
);

create table rpg9.fichas (
    id uuid primary key default gen_random_uuid(),
    sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
    dono_id uuid references auth.users(id) on delete cascade,
    tipo text not null check (tipo in ('jogador', 'npc', 'modelo')),
    nome text not null check (char_length(trim(nome)) between 1 and 80),
    nivel integer not null check (nivel between 1 and 999),
    atributos jsonb not null,
    atuais jsonb not null default '{}',
    forcas jsonb not null,
    pa integer not null,
    pa_turno integer not null check (pa_turno >= 0),
    notas text not null default '' check (char_length(notas) <= 4000),
    revisao integer not null default 1,
    check ((tipo = 'jogador') = (dono_id is not null)),
    unique (sala_id, id),
    unique (sala_id, dono_id)
);

create table rpg9.cartas (
    id uuid primary key default gen_random_uuid(),
    sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
    nome text not null check (char_length(trim(nome)) between 1 and 80),
    tipo text not null check (tipo in ('Arma', 'Proteção', 'Magia', 'Armadilha', 'Item', 'Técnica', 'Outro')),
    texto text not null check (char_length(trim(texto)) between 1 and 4000),
    pa integer check (pa >= 0),
    faixas integer[] check (
        faixas is null or (cardinality(faixas) = 3 and array_position(faixas, null) is null and 0 <= all(faixas))
    ),
    atributo text check (atributo in ('F','A','V','I','P','D','E','C','S')),
    imagem text check (octet_length(imagem) <= 240000 and imagem ~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}$'),
    publica boolean not null default false,
    disponivel_para uuid[] not null default '{}',
    revisao integer not null default 1,
    check (faixas is not null or atributo is null),
    unique (sala_id, id)
);

create table rpg9.vinculos (
    sala_id uuid not null,
    ficha_id uuid not null,
    carta_id uuid not null,
    primary key (ficha_id, carta_id),
    foreign key (sala_id, ficha_id) references rpg9.fichas(sala_id, id) on delete cascade,
    foreign key (sala_id, carta_id) references rpg9.cartas(sala_id, id) on delete cascade
);

create table rpg9.efeitos (
    id uuid primary key default gen_random_uuid(),
    sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
    texto text not null check (char_length(trim(texto)) between 1 and 2000),
    inicio integer not null,
    duracao integer not null check (duracao between 1 and 9999),
    fim_manual boolean not null default false,
    created_at timestamptz not null default now()
);

create table rpg9.testes (
    id uuid primary key default gen_random_uuid(),
    sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
    titulo text not null check (char_length(trim(titulo)) between 1 and 200),
    modo text not null check (modo in ('nd', 'nd_acumulado', 'disputa', 'disputa_acumulada')),
    nd integer,
    meta integer check (meta > 0),
    jogadores uuid[] not null check (cardinality(jogadores) > 0),
    npc_id uuid,
    defensor_id uuid,
    atributo_npc text check (atributo_npc in ('F','A','V','I','P','D','E','C','S')),
    bonus_npc integer,
    acumulado integer not null default 0 check (acumulado >= 0),
    etapa integer not null default 1 check (etapa > 0),
    situacao text not null default 'aberto' check (situacao in ('aberto', 'concluido', 'encerrado')),
    registros jsonb not null default '[]',
    created_at timestamptz not null default now(),
    foreign key (sala_id, npc_id) references rpg9.fichas (sala_id, id) on delete cascade,
    check ((modo in ('nd', 'nd_acumulado')) = (nd is not null)),
    check ((modo in ('nd_acumulado', 'disputa_acumulada')) = (meta is not null)),
    check ((npc_id is not null)::integer + (defensor_id is not null)::integer =
        case when modo in ('disputa', 'disputa_acumulada') then 1 else 0 end),
    check ((npc_id is not null) = (atributo_npc is not null and bonus_npc is not null)),
    check (defensor_id is null or not (defensor_id = any(jogadores)))
);

create table rpg9.jogadas (
    id uuid primary key default gen_random_uuid(),
    teste_id uuid not null references rpg9.testes(id) on delete cascade,
    etapa integer not null,
    usuario_id uuid not null,
    lado text not null check (lado in ('ativo','passivo')),
    nome text not null,
    atributo text not null check (atributo in ('F','A','V','I','P','D','E','C','S')),
    bonus integer not null check (bonus between -9999 and 9999),
    descricao text not null check (char_length(descricao) <= 800),
    estado text not null default 'proposta' check (estado in ('proposta','liberada','rolada')),
    dado integer check (dado between 1 and 10),
    unique (teste_id, etapa, usuario_id, lado),
    check ((estado = 'rolada') = (dado is not null))
);

create index rpg9_vinculos_carta_idx on rpg9.vinculos (sala_id, carta_id);
create index rpg9_efeitos_sala_idx on rpg9.efeitos (sala_id, created_at desc);
create index rpg9_testes_sala_idx on rpg9.testes (sala_id, created_at desc);

-- As tabelas do RPG 9 ficam fora da API. As funções públicas usam a sessão
-- existente e encaminham as operações para o esquema privado.
alter table rpg9.mesas enable row level security;
alter table rpg9.fichas enable row level security;
alter table rpg9.cartas enable row level security;
alter table rpg9.vinculos enable row level security;
alter table rpg9.efeitos enable row level security;
alter table rpg9.testes enable row level security;
alter table rpg9.jogadas enable row level security;

create function rpg9.acesso(p_sala uuid, p_escrita boolean default false)
returns public.salas language plpgsql set search_path = '' as $$
declare
    v_sala public.salas;
begin
    if auth.uid() is null then
        raise exception 'Sessão não identificada.';
    end if;
    if p_escrita then
        -- Compartilha o bloqueio usado pela remoção de membros e salas.
        select * into v_sala from public.salas where id = p_sala for update;
    else
        select * into v_sala from public.salas where id = p_sala;
    end if;
    if v_sala.id is null or not exists (
        select 1 from public.participantes where sala_id = p_sala and usuario_id = auth.uid()
    ) then
        raise exception 'Você não pertence a esta sala.';
    end if;
    return v_sala;
end;
$$;

create function rpg9.cartas_da_ficha(p_sala uuid, p_ficha uuid, p_mestre boolean)
returns jsonb language sql stable set search_path = '' as $$
    select coalesce(jsonb_agg(c.id order by lower(c.nome)), '[]'::jsonb)
    from rpg9.vinculos v join rpg9.cartas c on c.sala_id = v.sala_id and c.id = v.carta_id
    where v.sala_id = p_sala and v.ficha_id = p_ficha
      and (p_mestre or c.publica or auth.uid() = any(c.disponivel_para));
$$;

create function rpg9.estado(p_sala uuid)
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
        'modo', 'rpg9', 'mestre', v_mestre, 'eu', auth.uid(), 'turno', v_turno,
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
            select jsonb_agg(jsonb_build_object('id', c.id, 'nome', c.nome, 'tipo', c.tipo, 'pa', c.pa,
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

create function rpg9.ler_carta(p_sala uuid, p_carta uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_carta jsonb;
begin
    select to_jsonb(c) - 'sala_id' into v_carta
    from rpg9.cartas c
    where c.sala_id = p_sala and c.id = p_carta
      and (v_mestre or c.publica or auth.uid() = any(c.disponivel_para));
    if not found then
        raise exception 'Esta carta não está disponível para você.';
    end if;
    if not v_mestre then
        v_carta := v_carta - 'disponivel_para';
    end if;
    return v_carta;
end;
$$;

create function rpg9.salvar_ficha(p_sala public.salas, p_dados jsonb)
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
    return v_id;
end;
$$;

create function rpg9.salvar_carta(p_sala uuid, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_id uuid := (p_dados->>'id')::uuid;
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
        insert into rpg9.cartas (sala_id, nome, tipo, texto, pa, faixas, atributo, imagem, publica, disponivel_para)
        values (p_sala, v_nome, v_tipo, v_texto, v_pa, v_faixas, v_atributo, v_imagem, v_publica, v_disponivel)
        returning id into v_id;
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

create function rpg9.vincular(p_sala public.salas, p_dados jsonb)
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
end;
$$;

create function rpg9.controlar_turno(p_sala uuid, p_acao text, p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    v_vez uuid := (p_dados->>'vez')::uuid;
begin
    if v_vez is not null and not exists (
        select 1 from public.participantes where sala_id = p_sala and usuario_id = v_vez
    ) then
        raise exception 'O jogador selecionado saiu da sala.';
    end if;
    if p_acao = 'avancar' then
        update rpg9.mesas set turno = turno + 1
        where sala_id = p_sala and turno = (p_dados->>'turno')::integer;
        if not found then
            raise exception 'O turno já mudou. Verifique a contagem atual.';
        end if;
    end if;
    update public.salas set turno_usuario = v_vez where id = p_sala;
end;
$$;

create function rpg9.controlar_efeito(p_sala uuid, p_acao text, p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
begin
    if p_acao = 'efeito' then
        insert into rpg9.efeitos (sala_id, texto, inicio, duracao)
        select p_sala, trim(p_dados->>'texto'), m.turno, (p_dados->>'duracao')::integer
        from rpg9.mesas m where m.sala_id = p_sala;
    else
        update rpg9.efeitos set fim_manual = true
        where sala_id = p_sala and id = (p_dados->>'id')::uuid;
    end if;
end;
$$;

create function rpg9.criar_teste(p_sala uuid, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_id uuid;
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
    insert into rpg9.testes (sala_id, titulo, modo, nd, meta, jogadores, npc_id, defensor_id, atributo_npc, bonus_npc)
    values (p_sala, trim(p_dados->>'titulo'), p_dados->>'modo', (p_dados->>'nd')::integer,
        (p_dados->>'meta')::integer, v_jogadores, v_npc, v_defensor, p_dados->>'atributo_npc', v_bonus_npc)
    returning id into v_id;
    return v_id;
end;
$$;

create function rpg9.papel_no_teste(p_teste rpg9.testes)
returns text language sql stable set search_path = '' as $$
    select case when auth.uid() = p_teste.defensor_id then 'passivo'
        when auth.uid() = any(p_teste.jogadores) then 'ativo' end;
$$;

create function rpg9.teste_aberto(p_sala uuid, p_dados jsonb)
returns rpg9.testes language plpgsql set search_path = '' as $$
declare
    v_teste rpg9.testes;
begin
    select * into v_teste from rpg9.testes
    where sala_id = p_sala and id = (p_dados->>'teste_id')::uuid
      and situacao = 'aberto' and etapa = (p_dados->>'etapa')::integer;
    if not found then
        raise exception 'Essa etapa já mudou. Confira o estado do teste.';
    end if;
    return v_teste;
end;
$$;

create function rpg9.propor_jogada(p_sala uuid, p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    v_teste rpg9.testes := rpg9.teste_aberto(p_sala, p_dados);
    v_lado text := rpg9.papel_no_teste(v_teste);
    v_descricao text := trim(p_dados->>'descricao');
    v_nome text;
begin
    if v_lado is null then
        raise exception 'O mestre precisa selecionar você para este teste.';
    end if;
    if coalesce(char_length(v_descricao), 0) = 0 then
        raise exception 'Descreva sua contribuição à jogada.';
    end if;
    select coalesce(f.nome, p.nome) into v_nome
    from public.participantes p left join rpg9.fichas f on f.sala_id = p.sala_id and f.dono_id = p.usuario_id
    where p.sala_id = p_sala and p.usuario_id = auth.uid();
    insert into rpg9.jogadas as j (teste_id, etapa, usuario_id, lado, nome, atributo, bonus, descricao)
    values (v_teste.id, v_teste.etapa, auth.uid(), v_lado, v_nome,
        p_dados->>'atributo', (p_dados->>'bonus')::integer, v_descricao)
    on conflict (teste_id, etapa, usuario_id, lado) do update
    set atributo = excluded.atributo, bonus = excluded.bonus, descricao = excluded.descricao
    where j.estado = 'proposta';
    if not found then
        raise exception 'O mestre já liberou esta proposta.';
    end if;
end;
$$;

create function rpg9.liberar_jogada(p_sala uuid, p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    v_teste rpg9.testes := rpg9.teste_aberto(p_sala, p_dados);
begin
    update rpg9.jogadas j
    set bonus = (p_dados->>'bonus')::integer, estado = 'liberada'
    where teste_id = v_teste.id and etapa = v_teste.etapa and id = (p_dados->>'id')::uuid
      and estado = 'proposta' and bonus = (p_dados->>'bonus_anterior')::integer
      and atributo = p_dados->>'atributo' and descricao = p_dados->>'descricao'
      and exists (select 1 from public.participantes p where p.sala_id = p_sala and p.usuario_id = j.usuario_id);
    if not found then
        raise exception 'A proposta mudou ou o participante saiu da sala. Revise a proposta.';
    end if;
end;
$$;

create function rpg9.notacao_bonus(p_valor integer)
returns text language sql immutable set search_path = '' as $$
    select case when p_valor >= 0 then ' + ' || p_valor else ' − ' || abs(p_valor) end;
$$;

create function rpg9.publicar_dado(p_sala uuid, p_conteudo text)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_evento public.eventos;
begin
    insert into public.eventos (sala, jogador, tipo, conteudo, usuario_id)
    select p_sala::text, p.nome, 'dado', p_conteudo, auth.uid()
    from public.participantes p where p.sala_id = p_sala and p.usuario_id = auth.uid()
    returning * into strict v_evento;
    return to_jsonb(v_evento);
end;
$$;

create function rpg9.rolar_teste(p_sala public.salas, p_acao text, p_dados jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_teste rpg9.testes := rpg9.teste_aberto(p_sala.id, p_dados);
    v_lado text := rpg9.papel_no_teste(v_teste);
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_dado integer := floor(random() * 10)::integer + 1;
    v_jogada rpg9.jogadas;
    v_nome_npc text;
begin
    if p_acao = 'rolar_npc' then
        if not v_mestre or v_teste.npc_id is null then
            raise exception 'Somente o mestre pode rolar a defesa do NPC.';
        end if;
        select nome into strict v_nome_npc from rpg9.fichas where id = v_teste.npc_id;
        insert into rpg9.jogadas (teste_id, etapa, usuario_id, lado, nome, atributo, bonus, descricao, estado, dado)
        values (v_teste.id, v_teste.etapa, auth.uid(), 'passivo', v_nome_npc, p_dados->>'atributo',
            (p_dados->>'bonus')::integer, '', 'rolada', v_dado)
        on conflict (teste_id, etapa, usuario_id, lado) do nothing
        returning * into v_jogada;
    else
        if v_lado = 'ativo' and not v_mestre and p_sala.turno_usuario is not null
           and p_sala.turno_usuario <> auth.uid() then
            raise exception 'Aguarde o mestre liberar a sua vez.';
        end if;
        update rpg9.jogadas set estado = 'rolada', dado = v_dado
        where teste_id = v_teste.id and etapa = v_teste.etapa and usuario_id = auth.uid()
          and lado = v_lado and estado = 'liberada'
        returning * into v_jogada;
    end if;
    if v_jogada.id is null then
        raise exception 'A jogada precisa ser liberada e pode ser rolada uma vez por etapa.';
    end if;
    return rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s (%s) · etapa %s · 1d10 → %s%s = %s',
        v_teste.titulo, v_jogada.nome, v_jogada.atributo, v_teste.etapa,
        v_dado, rpg9.notacao_bonus(v_jogada.bonus), v_dado + v_jogada.bonus));
end;
$$;

create function rpg9.fechar_etapa(p_sala uuid, p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    v_teste rpg9.testes := rpg9.teste_aberto(p_sala, p_dados);
    v_decisao text := p_dados->>'decisao';
    v_margem integer := coalesce((p_dados->>'margem')::integer, 0);
    v_nota text := coalesce(trim(p_dados->>'nota'), '');
    v_totais jsonb;
begin
    if v_decisao is null or v_decisao not in ('continuar', 'concluido', 'encerrado')
       or v_margem not between 0 and 2000000 or char_length(v_nota) > 1000 then
        raise exception 'Revise a decisão, a margem e o registro do teste.';
    end if;
    if v_decisao = 'continuar' and v_teste.meta is null then
        raise exception 'Este teste tem só uma etapa.';
    end if;
    if v_decisao <> 'encerrado' then
        if not exists (select 1 from rpg9.jogadas where teste_id = v_teste.id and etapa = v_teste.etapa
                       and lado = 'ativo' and estado = 'rolada')
           or (v_teste.modo in ('disputa','disputa_acumulada') and not exists (
               select 1 from rpg9.jogadas where teste_id = v_teste.id and etapa = v_teste.etapa
               and lado = 'passivo' and estado = 'rolada'
           )) then
            raise exception 'Registre os dados de quem age e, na disputa, de quem defende.';
        end if;
        if v_teste.modo = 'disputa_acumulada' and v_margem < 1 then
            raise exception 'Informe a margem positiva ou encerre a tentativa.';
        end if;
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('nome', nome, 'lado', lado, 'total', dado + bonus)
        order by lado, nome), '[]'::jsonb) into v_totais
    from rpg9.jogadas where teste_id = v_teste.id and etapa = v_teste.etapa and estado = 'rolada';
    update rpg9.testes set
        acumulado = case when v_decisao = 'encerrado' then 0
                         when meta is not null then acumulado + v_margem else 0 end,
        etapa = etapa + case when v_decisao = 'continuar' then 1 else 0 end,
        situacao = case when v_decisao = 'continuar' then 'aberto' else v_decisao end,
        registros = registros || jsonb_build_array(jsonb_build_object(
            'etapa', etapa, 'decisao', v_decisao,
            'margem', case when meta is not null and v_decisao <> 'encerrado' then v_margem end,
            'nota', v_nota, 'totais', v_totais))
    where id = v_teste.id;
end;
$$;

create function rpg9.rolar_avulso(p_sala public.salas, p_dados jsonb)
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
          and (v_mestre or c.publica or auth.uid() = any(c.disponivel_para)) and c.faixas is not null;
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

create function rpg9.operar(p_sala uuid, p_acao text, p_dados jsonb)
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
        'criar_teste', 'liberar', 'rolar_npc', 'fechar_etapa') then
        raise exception 'Esta ação é reservada ao mestre.';
    end if;
    case p_acao
        when 'ficha' then v_id := rpg9.salvar_ficha(v_sala, p_dados);
        when 'carta' then v_id := rpg9.salvar_carta(p_sala, p_dados);
        when 'vinculo' then perform rpg9.vincular(v_sala, p_dados);
        when 'vez', 'avancar' then perform rpg9.controlar_turno(p_sala, p_acao, p_dados);
        when 'efeito', 'encerrar_efeito' then perform rpg9.controlar_efeito(p_sala, p_acao, p_dados);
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

create function rpg9.criar_sala(p_nome_sala text, p_nome_jogador text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala jsonb := public.criar_sala(p_nome_sala, p_nome_jogador);
    v_id uuid := (v_sala->>'id')::uuid;
begin
    update public.salas set modo = 'rpg9' where id = v_id;
    insert into rpg9.mesas (sala_id) values (v_id);

    insert into rpg9.cartas (sala_id, nome, tipo, texto, pa, faixas, atributo, publica)
    values
        (v_id, 'Espada de ronda', 'Arma', 'Ataque com A. Um acerto atinge a FV. Pode aparar um golpe físico compatível com F a 0 PA. Se igualar ou superar o ataque, detém o golpe. Num 1 natural ao aparar, reduza cada faixa em 1, até 0. A lâmina fica inutilizada se a faixa média chegar a 0.', 2, array[2,4,6], 'F', true),
        (v_id, 'Arco de caça', 'Arma', 'Dispare com A contra a defesa pertinente. Um acerto atinge a FV. O disparo exige um alvo ao alcance e gasta uma flecha.', 1, array[2,3,5], 'F', true),
        (v_id, 'Escudo de ferro', 'Proteção', 'Defenda com F + 2 contra um golpe físico que alcance o escudo. Se bloquear, o dano atinge a estrutura, que começa em 15. Ao chegar a 0, o escudo quebra e o excedente atinge a FV. Num 1 natural na defesa, reduza o bônus em 1, até 0.', 0, null, null, true),
        (v_id, 'Gazuas ressonantes', 'Item', 'Encoste as hastes num mecanismo que produza vibrações e use P + 1 para identificar os encaixes. Se decifrar a trava e ela for o único obstáculo, abra-a. É preciso alcançar o mecanismo e distinguir seu sinal.', 1, null, null, true),
        (v_id, 'Último clique', 'Técnica', 'Uma vez por cena, depois de rolar com gazuas e antes de aplicar o efeito, some +1 ao total se puder ficar em silêncio por um instante.', null, null, null, true),
        (v_id, 'Chave da corrente', 'Item', 'No cadeado da balsa, a chave solta a corrente sem teste. É preciso chegar ao cadeado e ter uma mão livre. Em turnos, girá-la custa 1 PA.', 1, null, null, true),
        (v_id, 'Dreno mágico', 'Magia', 'Toque uma criatura com FE e dispute E contra sua resposta. Um acerto atinge a FE. Se houver perda, uma marca retém os pontos drenados. Em lugar seguro, alguém com E pode gastar 1 PA para apagar a marca. Uma noite de repouso recupera os pontos retidos, até o máximo.', 2, array[1,2,4], 'E', true),
        (v_id, 'Atar', 'Magia', 'Use E contra uma defesa que possa impedir o laço. Após acertar, role a potência. Se superar a FV atual do alvo, prenda seus pés até o fim do seu próximo turno. Um aliado ao alcance pode soltá-lo por 1 PA. A FV fica intacta.', 2, array[1,3,5], 'A', true),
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

    return v_sala || jsonb_build_object('modo', 'rpg9', 'papel', 'mestre');
end;
$$;

create function rpg9.minhas_salas()
returns table (id uuid, nome text, nome_jogador text, papel text, codigo_convite text,
               created_at timestamptz, modo text)
language sql stable security definer set search_path = '' as $$
    select m.id, m.nome, m.nome_jogador, m.papel, m.codigo_convite, m.created_at, s.modo
    from public.minhas_salas() m join public.salas s using (id)
    order by m.created_at desc;
$$;

-- Preserva a RPC de chat e dados genéricos. Em RPG 9, o dado é sempre
-- lançado pelo servidor para registrar a face e o bônus aprovado juntos.
create or replace function public.enviar_evento(p_sala uuid, p_tipo text, p_conteudo text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_usuario uuid := auth.uid();
    v_sala public.salas;
    v_p public.participantes;
    v_evento uuid;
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
    insert into public.eventos (sala, jogador, tipo, conteudo, usuario_id)
    values (p_sala::text, v_p.nome, p_tipo, trim(p_conteudo), v_usuario) returning id into v_evento;
    return v_evento;
end;
$$;

create function public.criar_sala_rpg9(p_nome_sala text, p_nome_jogador text)
returns jsonb language sql set search_path = '' as $$
    select rpg9.criar_sala(p_nome_sala, p_nome_jogador);
$$;

create function public.minhas_salas_com_modo()
returns table (id uuid, nome text, nome_jogador text, papel text, codigo_convite text,
               created_at timestamptz, modo text)
language sql stable set search_path = '' as $$
    select * from rpg9.minhas_salas();
$$;

create function public.rpg9_estado(p_sala uuid)
returns jsonb language sql stable set search_path = '' as $$
    select rpg9.estado(p_sala);
$$;

create function public.rpg9_carta(p_sala uuid, p_carta uuid)
returns jsonb language sql stable set search_path = '' as $$
    select rpg9.ler_carta(p_sala, p_carta);
$$;

create function public.rpg9_operar(p_sala uuid, p_acao text, p_dados jsonb)
returns jsonb language sql set search_path = '' as $$
    select rpg9.operar(p_sala, p_acao, p_dados);
$$;

revoke all on all tables in schema rpg9 from public, anon, authenticated;
revoke execute on all functions in schema rpg9 from public, anon, authenticated;
grant usage on schema rpg9 to authenticated;
grant execute on function rpg9.criar_sala(text,text), rpg9.minhas_salas(), rpg9.estado(uuid),
    rpg9.ler_carta(uuid,uuid), rpg9.operar(uuid,text,jsonb) to authenticated;

revoke execute on function public.criar_sala_rpg9(text,text), public.minhas_salas_com_modo(), public.rpg9_estado(uuid),
    public.rpg9_carta(uuid,uuid), public.rpg9_operar(uuid,text,jsonb) from public, anon, authenticated;
grant execute on function public.criar_sala_rpg9(text,text), public.minhas_salas_com_modo(), public.rpg9_estado(uuid),
    public.rpg9_carta(uuid,uuid), public.rpg9_operar(uuid,text,jsonb) to authenticated;
