create or replace function rpg9.criar_teste(p_sala uuid, p_dados jsonb)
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
    values (p_sala, coalesce(nullif(btrim(p_dados->>'titulo', E' \t\r\n'), ''),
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

create or replace function rpg9.propor_jogada(p_sala uuid, p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    v_teste rpg9.testes := rpg9.teste_aberto(p_sala, p_dados);
    v_lado text := rpg9.papel_no_teste(v_teste);
    v_descricao text := btrim(coalesce(p_dados->>'descricao', ''), E' \t\r\n');
    v_nome text;
begin
    if v_lado is null then
        raise exception 'O mestre precisa selecionar você para este teste.';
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
