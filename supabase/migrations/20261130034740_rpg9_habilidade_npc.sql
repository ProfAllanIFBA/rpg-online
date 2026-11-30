-- Registra o nome da carta escolhida na rolagem da defesa do NPC.
create or replace function rpg9.rolar_teste(p_sala public.salas, p_acao text, p_dados jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_teste rpg9.testes := rpg9.teste_aberto(p_sala.id, p_dados);
    v_lado text := rpg9.papel_no_teste(v_teste);
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_dado integer := floor(random() * 10)::integer + 1;
    v_jogada rpg9.jogadas;
    v_nome_npc text;
    v_carta_id uuid := (p_dados->>'carta_id')::uuid;
    v_habilidade text;
begin
    if p_acao = 'rolar_npc' then
        if not v_mestre or v_teste.npc_id is null then
            raise exception 'Somente o mestre pode rolar a defesa do NPC.';
        end if;
        select nome into strict v_nome_npc from rpg9.fichas where id = v_teste.npc_id;
        if v_carta_id is not null then
            select c.nome into v_habilidade
            from rpg9.vinculos v join rpg9.cartas c on c.sala_id = v.sala_id and c.id = v.carta_id
            where v.sala_id = p_sala.id and v.ficha_id = v_teste.npc_id and v.carta_id = v_carta_id;
            if not found then
                raise exception 'Escolha uma carta anexada ao NPC.';
            end if;
        end if;
        insert into rpg9.jogadas (teste_id, etapa, usuario_id, lado, nome, atributo, bonus, descricao, estado, dado)
        values (v_teste.id, v_teste.etapa, auth.uid(), 'passivo', v_nome_npc, p_dados->>'atributo',
            (p_dados->>'bonus')::integer, coalesce(v_habilidade, ''), 'rolada', v_dado)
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
    return rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s (%s)%s · etapa %s · 1d10 → %s%s = %s',
        v_teste.titulo, v_jogada.nome, v_jogada.atributo,
        coalesce(' · ' || v_habilidade, ''), v_teste.etapa,
        v_dado, rpg9.notacao_bonus(v_jogada.bonus), v_dado + v_jogada.bonus));
end;
$$;
