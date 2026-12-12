set local lock_timeout = '3s';

alter table rpg9.fichas
    add column nome_mapa text,
    add constraint fichas_nome_mapa_valido check (
        nome_mapa is null or (
            tipo = 'npc' and char_length(nome_mapa) between 1 and 18
            and nome_mapa = btrim(nome_mapa) and nome_mapa !~ '[[:cntrl:]]'
        )
    );

comment on column rpg9.fichas.nome_mapa is
    'Rótulo opcional do NPC ou criatura na vista compacta. Visível quando o pino estiver visível.';

-- A edição acompanha a mesma transação, autorização e revisão da ficha.
do $migration$
declare
    definicao text := pg_get_functiondef('rpg9.salvar_ficha(public.salas,jsonb)'::regprocedure);
    trecho record;
begin
    for trecho in select * from (values
        ($antes$    v_nome text := trim(p_dados->>'nome');$antes$, $depois$    v_nome text := trim(p_dados->>'nome');
    v_nome_mapa text;$depois$),
        ($antes$    if p_dados->>'modelo_id' is not null then$antes$, $depois$    v_nome_mapa := v_ficha.nome_mapa;
    if p_dados ? 'nome_mapa' then
        if not v_mestre or coalesce(v_ficha.tipo,v_tipo) <> 'npc' then
            raise exception 'Somente o mestre pode editar o nome curto de NPCs e criaturas.';
        end if;
        if jsonb_typeof(p_dados->'nome_mapa') not in ('string','null') then
            raise exception 'Informe o nome curto como texto.';
        end if;
        v_nome_mapa := nullif(btrim(p_dados->>'nome_mapa'),'');
        if char_length(v_nome_mapa) > 18 or v_nome_mapa ~ '[[:cntrl:]]' then
            raise exception 'Use até 18 caracteres em uma linha no nome curto.';
        end if;
    end if;
    if p_dados->>'modelo_id' is not null then$depois$),
        ($antes$insert into rpg9.fichas (sala_id, dono_id, tipo, nome, nivel,$antes$,
            $depois$insert into rpg9.fichas (sala_id, dono_id, tipo, nome, nome_mapa, nivel,$depois$),
        ($antes$v_tipo, v_nome, v_nivel, v_atributos,$antes$,
            $depois$v_tipo, v_nome, v_nome_mapa, v_nivel, v_atributos,$depois$),
        ($antes$set nome = v_nome, nivel = v_nivel,$antes$,
            $depois$set nome = v_nome, nome_mapa = v_nome_mapa, nivel = v_nivel,$depois$)
    ) as alteracao(antes,depois)
    loop
        if length(definicao) - length(replace(definicao,trecho.antes,'')) <> length(trecho.antes) then
            raise exception 'Confira a versão de rpg9.salvar_ficha antes de aplicar o nome curto.';
        end if;
        definicao := replace(definicao,trecho.antes,trecho.depois);
    end loop;
    execute definicao;
end $migration$;

-- O rótulo segue exatamente a projeção autorizada do pino.
do $migration$
declare
    definicao text := pg_get_functiondef('rpg9.estado_cena(uuid)'::regprocedure);
    antes text := $antes$                'da_vez', coalesce(v_vez=f.dono_id,false),$antes$;
begin
    if length(definicao) - length(replace(definicao,antes,'')) <> length(antes) then
        raise exception 'Confira a versão de rpg9.estado_cena antes de projetar o nome curto.';
    end if;
    execute replace(definicao,antes,$depois$                'nome_mapa', j.nome_mapa,
                'da_vez', coalesce(v_vez=f.dono_id,false),$depois$);
end $migration$;
