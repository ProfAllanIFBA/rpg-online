CREATE OR REPLACE FUNCTION rpg9.rolar_avulso(p_sala public.salas, p_dados jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    v_dado integer := floor(random() * 10)::integer + 1;
    v_bonus integer := coalesce((p_dados->>'bonus')::integer, 0);
    v_ficha uuid := (p_dados->>'ficha_id')::uuid;
    v_carta_id uuid := (p_dados->>'carta_id')::uuid;
    v_carta rpg9.cartas;
    v_personagem rpg9.fichas;
    v_atributo text := nullif(p_dados->>'atributo', '');
    v_valor_atual integer;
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
          and (v_mestre or rpg9.ficha_tem_carta(p_sala.id,v_ficha,c.id)) and c.faixas is not null;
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
        if v_atributo is not null and v_atributo not in ('F','A','V','I','P','D','E','C','S') then
            raise exception 'Escolha um atributo válido.';
        end if;
        if v_ficha is not null or v_atributo is not null then
            select * into v_personagem from rpg9.fichas
            where id = v_ficha and sala_id = p_sala.id and tipo <> 'modelo'
                and (v_mestre or dono_id = auth.uid());
            if not found then
                raise exception 'Ficha indisponível para esta rolagem.';
            end if;
        end if;
        if v_atributo is null then
            v_texto := format('🎲 %s1d10 → %s%s = %s',
                coalesce(v_personagem.nome || ' · ', ''),
                v_dado, rpg9.notacao_bonus(v_bonus), v_dado + v_bonus);
        else
            v_valor_atual := coalesce((v_personagem.atuais->>v_atributo)::integer,
                (v_personagem.atributos->>v_atributo)::integer);
            if v_valor_atual is null then
                raise exception 'O atributo escolhido está ausente na ficha.';
            end if;
            v_texto := format('🎲 %s · d10: %s%s (%s atual)%s = %s',
                v_personagem.nome, v_dado, rpg9.notacao_bonus(v_valor_atual), v_atributo,
                case when v_bonus = 0 then '' else rpg9.notacao_bonus(v_bonus) || ' (ajuste)' end,
                v_dado::bigint + v_valor_atual + v_bonus);
        end if;
    end if;
    return rpg9.publicar_dado(p_sala.id, v_texto);
end;
$function$;
