-- O saldo gravado desconta ações. A reserva vem das proteções atualmente equipadas.
create function rpg9.pa_de_protecao(p_sala uuid, p_ficha uuid)
returns bigint language sql stable set search_path = '' as $$
    select coalesce(sum(c.pa), 0)
    from rpg9.vinculos v
    join rpg9.cartas c on c.sala_id = v.sala_id and c.id = v.carta_id
    where v.sala_id = p_sala and v.ficha_id = p_ficha
        and c.tipo = 'Proteção';
$$;

revoke all on function rpg9.pa_de_protecao(uuid, uuid) from public, anon, authenticated;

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
                'cartas', rpg9.cartas_da_ficha(p_sala, f.id, v_mestre),
                'pa_reservado', case when f.tipo <> 'modelo' then rpg9.pa_de_protecao(p_sala, f.id) else 0 end,
                'cartas_disponiveis',coalesce((select jsonb_agg(d.carta_id order by d.carta_id)
                   from rpg9.destinos_carta d where d.sala_id=p_sala and d.ficha_id=f.id),'[]'::jsonb)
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
                'faixas', c.faixas, 'atributo', c.atributo, 'revisao', c.revisao, 'publica', c.publica) order by lower(c.nome))
            from rpg9.cartas c
            where c.sala_id = p_sala and (v_mestre or rpg9.entregue(c.sala_id,c.id))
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
        raise exception 'Selecione de 1 a 100 cartas equipadas.';
    end if;

    v_reservado := rpg9.pa_de_protecao(p_sala.id, v_ficha.id);
    v_disponivel := greatest(0, v_ficha.pa - v_reservado);
    v_usos_por_carta := v_ficha.usos_cartas_turno;
    for v_acao in select value from jsonb_array_elements(p_dados->'acoes') loop
        select c.* into v_carta from rpg9.cartas c
        join rpg9.vinculos v on v.sala_id = c.sala_id and v.carta_id = c.id
        where c.sala_id = p_sala.id and c.id = (v_acao->>'id')::uuid and v.ficha_id = v_ficha.id
            and (v_mestre or rpg9.ficha_tem_carta(p_sala.id, v_ficha.id, c.id));
        if not found or v_carta.pa is null or v_carta.id = any(v_usadas) then
            raise exception 'Use cartas equipadas, com custo em PA definido e sem repetição.';
        end if;
        if v_carta.revisao is distinct from (v_acao->>'revisao')::integer then
            raise exception 'Uma carta selecionada mudou. Abra o seletor novamente.';
        end if;
        if v_carta.tipo = 'Proteção' and v_carta.pa > 0 then
            raise exception '% já está equipada e reserva % PA por turno.', v_carta.nome, v_carta.pa;
        end if;
        v_usadas := array_append(v_usadas, v_carta.id);
        v_usos := coalesce((v_usos_por_carta->>v_carta.id::text)::integer, 0);
        -- Com 31 repetições, qualquer custo positivo já excede o saldo máximo inteiro.
        v_custo_carta := v_carta.pa::bigint * (1::bigint << least(v_usos, 31));
        v_custo := v_custo + v_custo_carta;
        if v_custo > v_disponivel then
            raise exception 'PA insuficiente para as ações selecionadas. % custa % PA no %º uso deste turno.',
                v_carta.nome, v_custo_carta, v_usos + 1;
        end if;
        v_usos_por_carta := jsonb_set(v_usos_por_carta, array[v_carta.id::text], to_jsonb(v_usos + 1));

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
    set pa = pa - v_custo, usos_cartas_turno = v_usos_por_carta, revisao = revisao + 1
    where sala_id = p_sala.id and id = v_ficha.id;
    return rpg9.publicar_dado(p_sala.id, format(
        E'%s · Turno %s\n%s\nNesta ação: %s PA · Restam %s/%s PA%s',
        v_ficha.nome, v_mesa.turno, array_to_string(v_linhas, E'\n'),
        v_custo, v_disponivel - v_custo, v_ficha.pa_turno,
        case when v_reservado > 0 then format(' · Proteções: %s PA reservados', v_reservado) else '' end));
end;
$$;
