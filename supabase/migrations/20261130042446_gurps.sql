alter table public.salas drop constraint salas_modo_check;
alter table public.salas add constraint salas_modo_check check (modo in ('generico', 'rpg9', 'gurps'));

create schema gurps;
revoke all on schema gurps from public, anon, authenticated;

create table gurps.fichas (
    id uuid primary key,
    sala_id uuid not null references public.salas(id) on delete cascade,
    dono_id uuid references auth.users(id) on delete cascade,
    dados jsonb not null,
    revisao integer not null default 1 check (revisao >= 1)
);
create index gurps_fichas_sala_idx on gurps.fichas (sala_id);
create index gurps_fichas_dono_idx on gurps.fichas (dono_id) where dono_id is not null;
alter table gurps.fichas enable row level security;
revoke all on gurps.fichas from public, anon, authenticated;

create function gurps.criar_sala(p_nome_sala text, p_nome_jogador text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala jsonb := public.criar_sala(p_nome_sala, p_nome_jogador);
begin
    update public.salas set modo = 'gurps' where id = (v_sala->>'id')::uuid;
    return v_sala || jsonb_build_object('modo','gurps','papel','mestre');
end;
$$;

create function gurps.estado_da_mesa(p_sala uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
begin
    if v_sala.modo <> 'gurps' then
        return rpg9.estado(p_sala);
    end if;
    return jsonb_build_object(
        'modo', 'gurps', 'mestre', v_mestre, 'eu', auth.uid(),
        'jogadores', coalesce((
            select jsonb_agg(jsonb_build_object('id', p.usuario_id, 'nome', p.nome) order by lower(p.nome))
            from public.participantes p where p.sala_id = p_sala
            and (v_mestre or p.usuario_id = auth.uid())
        ), '[]'::jsonb),
        'fichas', coalesce((
            select jsonb_agg(to_jsonb(f) - 'sala_id' order by lower(f.dados->>'nome'), f.id)
            from gurps.fichas f where f.sala_id = p_sala and (v_mestre or f.dono_id = auth.uid())
        ), '[]'::jsonb)
    );
end;
$$;

create function gurps.textos(p_obj jsonb, p_campos text[], p_tamanho int)
returns boolean language sql immutable set search_path = '' as $$
    select not exists (
        select from unnest(p_campos) c(key)
        where jsonb_typeof(p_obj->c.key) is distinct from 'string'
            or char_length(p_obj->>c.key) > p_tamanho
    );
$$;

create function gurps.numero(p_valor jsonb, p_min numeric, p_max numeric, p_passo numeric default 1)
returns boolean language sql immutable set search_path = '' as $$
    select case when jsonb_typeof(p_valor) = 'number'
        then p_valor::numeric between p_min and p_max and mod(p_valor::numeric, p_passo) = 0
        else false end;
$$;

create function gurps.validar_ficha(p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    v_chave text;
    v_linha jsonb;
    v_aparar int := 0;
    v_bloqueio int := 0;
begin
    if jsonb_typeof(p_dados) is distinct from 'object' or octet_length(p_dados::text) > 450000 then
        raise exception 'A ficha ultrapassa o tamanho aceito ou tem um formato inválido.';
    end if;
    if not gurps.textos(p_dados, array['nome','jogador','raca','profissao','idade','altura','peso','genero'], 160)
       or char_length(trim(p_dados->>'nome')) not between 1 and 80
       or not gurps.textos(p_dados, array['notas'], 12000) then
        raise exception 'Preencha o nome e revise os textos da ficha.';
    end if;

    foreach v_chave in array array['st','dx','iq','ht'] loop
        if not gurps.numero(p_dados->v_chave, 0, 1000) then
            raise exception 'ST, DX, IQ e HT precisam ser inteiros entre 0 e 1000.';
        end if;
    end loop;
    foreach v_chave in array array['pv_extra','pf_extra','vont_extra','per_extra','mov_extra','st_carga','st_golpe',
            'custo_extra','mod_esquiva','mod_aparar','mod_bloqueio'] loop
        if not gurps.numero(p_dados->v_chave, -100000, 100000) then
            raise exception 'Valor fora da faixa no ajuste %.', v_chave;
        end if;
    end loop;
    foreach v_chave in array array['pv_perdidos','pf_perdidos','bd','rd','pontos'] loop
        if not gurps.numero(p_dados->v_chave, 0, 1000000) then
            raise exception 'Informe um inteiro não negativo em %.', v_chave;
        end if;
    end loop;
    if not gurps.numero(p_dados->'dinheiro', -1000000000, 1000000000, .01)
        or not gurps.numero(p_dados->'vel_extra', -1000, 1000, .25)
        or coalesce(p_dados->>'unidade','') not in ('kg','lb') then
        raise exception 'Revise dinheiro, ajuste de Velocidade Básica e unidade de carga.';
    end if;

    if jsonb_typeof(p_dados->'pericias') is distinct from 'array' or
       jsonb_typeof(p_dados->'tracos') is distinct from 'array' or
       jsonb_typeof(p_dados->'itens') is distinct from 'array' then
        raise exception 'Listas de perícias, traços ou equipamento inválidas.';
    end if;
    if jsonb_array_length(p_dados->'pericias') > 250 or jsonb_array_length(p_dados->'tracos') > 100
       or jsonb_array_length(p_dados->'itens') > 150 then
        raise exception 'Limites por ficha: 250 perícias, 100 traços e 150 itens.';
    end if;

    for v_linha in select value from jsonb_array_elements(p_dados->'pericias') loop
        if not gurps.textos(v_linha,array['nome','tipo','atributo','dificuldade'], 160)
           or trim(v_linha->>'nome') = '' or v_linha->>'tipo' not in ('Perícia','Magia')
           or v_linha->>'atributo' not in ('ST','DX','IQ','HT','Vont','Per')
           or v_linha->>'dificuldade' not in ('F','M','D','MD')
           or not gurps.numero(v_linha->'pontos',0,1000000) or not gurps.numero(v_linha->'mod',-10000,10000)
           or (v_linha->'padrao' is distinct from 'null'::jsonb and not gurps.numero(v_linha->'padrao',-10000,10000))
           or jsonb_typeof(v_linha->'aparar') is distinct from 'boolean'
           or jsonb_typeof(v_linha->'bloqueio') is distinct from 'boolean' then
            raise exception 'Revise o nome, atributo, dificuldade e valores de cada perícia ou magia.';
        end if;
        v_aparar := v_aparar + ((v_linha->>'aparar')::boolean)::integer;
        v_bloqueio := v_bloqueio + ((v_linha->>'bloqueio')::boolean)::integer;
    end loop;
    if v_aparar > 1 or v_bloqueio > 1 then
        raise exception 'Escolha uma perícia de referência para cada defesa.';
    end if;

    for v_linha in select value from jsonb_array_elements(p_dados->'tracos') loop
        if not gurps.textos(v_linha,array['nome','tipo'], 160) or trim(v_linha->>'nome') = ''
           or v_linha->>'tipo' not in ('Vantagem','Qualidade','Desvantagem','Peculiaridade','Outro')
           or not gurps.numero(v_linha->'pontos',-1000000,1000000)
           or not gurps.textos(v_linha,array['notas'], 2000) then
            raise exception 'Revise os nomes, custos em pontos e anotações dos traços.';
        end if;
    end loop;

    for v_linha in select value from jsonb_array_elements(p_dados->'itens') loop
        if not gurps.textos(v_linha,array['nome','tipo','dano','alcance'], 160)
           or trim(v_linha->>'nome') = '' or v_linha->>'tipo' not in ('Corpo a corpo','À distância','Escudo','Armadura','Outro')
           or not gurps.textos(v_linha,array['notas'],2000)
           or not gurps.numero(v_linha->'quantidade',1,1000000)
           or not gurps.numero(v_linha->'peso',0,1000000,.001) or not gurps.numero(v_linha->'custo',0,1000000000,.01)
           or not gurps.numero(v_linha->'rd',0,100000)
           or jsonb_typeof(v_linha->'usar_rd') is distinct from 'boolean'
           or jsonb_typeof(v_linha->'carregado') is distinct from 'boolean' then
            raise exception 'Revise nome, quantidade, peso, custo e RD do equipamento.';
        end if;
    end loop;
end;
$$;

create function gurps.salvar_ficha(p_sala uuid, p_id uuid, p_dono uuid, p_revisao integer, p_dados jsonb)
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
    perform realtime.send('{}'::jsonb, 'gurps_fichas_alteradas', 'mesa-' || p_sala::text, true);
    return v_revisao;
end;
$$;

create function public.criar_sala_gurps(p_nome_sala text, p_nome_jogador text)
returns jsonb language sql set search_path = '' as $$
    select gurps.criar_sala(p_nome_sala, p_nome_jogador);
$$;

create function public.estado_da_mesa(p_sala uuid)
returns jsonb language sql stable set search_path = '' as $$
    select gurps.estado_da_mesa(p_sala);
$$;

create function public.gurps_salvar_ficha(p_sala uuid, p_id uuid, p_dono uuid, p_revisao integer, p_dados jsonb)
returns integer language sql set search_path = '' as $$
    select gurps.salvar_ficha(p_sala, p_id, p_dono, p_revisao, p_dados);
$$;

revoke execute on all functions in schema gurps from public, anon, authenticated;
grant usage on schema gurps to authenticated;
grant execute on function gurps.criar_sala(text,text), gurps.estado_da_mesa(uuid),
    gurps.salvar_ficha(uuid,uuid,uuid,integer,jsonb) to authenticated;
revoke execute on function public.criar_sala_gurps(text,text), public.estado_da_mesa(uuid),
    public.gurps_salvar_ficha(uuid,uuid,uuid,integer,jsonb) from public, anon, authenticated;
grant execute on function public.criar_sala_gurps(text,text), public.estado_da_mesa(uuid),
    public.gurps_salvar_ficha(uuid,uuid,uuid,integer,jsonb) to authenticated;
