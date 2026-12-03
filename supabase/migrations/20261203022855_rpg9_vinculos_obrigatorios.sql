-- The card defines the trigger. Each inventory entry remembers its own activation or release.
alter table rpg9.vinculos
    add column vinculo_obrigatorio text check (vinculo_obrigatorio in ('receber','equipar','usar','mestre','liberado'));

alter table rpg9.cartas add constraint maldicao_em_carta_comum check (
    not (uso ? 'vinculo_obrigatorio') or (not basica and estrutural is null)
);

create function rpg9.proteger_vinculo_obrigatorio() returns trigger
language plpgsql set search_path = '' as $$
declare
    gatilho text;
begin
    if tg_op='DELETE' then
        -- Campaign/character deletion still cascades. Removing a card or revoking access does not bypass release.
        if old.vinculo_obrigatorio <> 'liberado'
            and exists(select from rpg9.mesas m where m.sala_id=old.sala_id)
            and exists(select from rpg9.fichas f where f.id=old.ficha_id) then
            raise exception 'Vínculo obrigatório ativo. O mestre precisa liberar esta carta.';
        end if;
        return old;
    end if;

    if tg_op='UPDATE' then
        if old.vinculo_obrigatorio <> 'liberado'
            and ((new.sala_id,new.ficha_id,new.carta_id) is distinct from (old.sala_id,old.ficha_id,old.carta_id)
                or (old.empunhada and not new.empunhada)
                or (not old.no_monte and new.no_monte)
                or (not old.descartada and new.descartada)) then
            raise exception 'Vínculo obrigatório ativo. O mestre precisa liberar esta carta.';
        end if;
        if new.vinculo_obrigatorio is not null or new.quantidade=0 or new.descartada
            or not new.empunhada or old.empunhada then
            return new;
        end if;
        gatilho:='equipar';
    else
        if new.vinculo_obrigatorio is not null or new.quantidade=0 or new.descartada then return new; end if;
        gatilho:='receber';
    end if;

    if exists(select from rpg9.cartas c join rpg9.fichas f on f.sala_id=c.sala_id and f.id=new.ficha_id
        where c.sala_id=new.sala_id and c.id=new.carta_id and c.uso->>'vinculo_obrigatorio'=gatilho
            and not c.basica and c.estrutural is null and f.tipo<>'modelo') then
        new.vinculo_obrigatorio:=gatilho;
    end if;
    return new;
end;
$$;

create trigger vinculo_obrigatorio before insert or update or delete on rpg9.vinculos
for each row execute function rpg9.proteger_vinculo_obrigatorio();

revoke all on function rpg9.proteger_vinculo_obrigatorio() from public,anon,authenticated;

-- Patch the existing routines in place to preserve their grants and the other gameplay rules.
do $migracao$
declare
    item record;
    definicao text;
begin
    for item in select * from (values
        ('rpg9.validar_uso(jsonb)'::regprocedure,
            $old$'desgaste','nivel_minimo']$old$,
            $new$'desgaste','nivel_minimo','vinculo_obrigatorio']$new$),
        ('rpg9.validar_uso(jsonb)'::regprocedure,
            $old$    if p?'nivel_minimo'$old$,
            $new$    if p ? 'vinculo_obrigatorio' and (
        coalesce(p->>'vinculo_obrigatorio','') not in ('receber','equipar','usar','mestre')
        or (p->>'vinculo_obrigatorio'='equipar' and p->'empunhar' is distinct from 'true'::jsonb)
    ) then raise exception 'Escolha um gatilho válido. Ao equipar, marque Exigir equipar.'; end if;
    if p?'nivel_minimo'$new$),
        ('rpg9.vincular(public.salas,jsonb)'::regprocedure,
            $old$    select * into ficha from rpg9.fichas f$old$,
            $new$    if mestre and acao='transferir' then
        perform from rpg9.fichas f where f.sala_id=p_sala.id
            and f.id in ((p_dados->>'ficha_id')::uuid,(p_dados->>'destino')::uuid)
            order by f.id for no key update;
    end if;
    select * into ficha from rpg9.fichas f$new$),
        ('rpg9.vincular(public.salas,jsonb)'::regprocedure,
            $old$and (mestre or f.dono_id=auth.uid());$old$,
            $new$and (mestre or f.dono_id=auth.uid()) for no key update;$new$),
        ('rpg9.vincular(public.salas,jsonb)'::regprocedure,
            $old$    if acao='reparar' then$old$,
            $new$    if acao in ('vincular_obrigatorio','liberar_vinculo') then
        if not mestre then raise exception 'Esta ação é reservada ao mestre.'; end if;
        if ficha.revisao is distinct from (p_dados->>'revisao')::int then
            raise exception 'A ficha mudou. Reabra a ficha antes de alterar o vínculo.';
        end if;
        if acao='liberar_vinculo' then
            update rpg9.vinculos set vinculo_obrigatorio='liberado'
                where ficha_id=ficha.id and carta_id=carta.id and vinculo_obrigatorio<>'liberado';
            if not found then raise exception 'Escolha uma carta com vínculo obrigatório ativo.'; end if;
        else
            if ficha.tipo='modelo' or not (carta.uso ? 'vinculo_obrigatorio') then
                raise exception 'Escolha uma carta com maldição em uma ficha de personagem.';
            end if;
            update rpg9.vinculos set vinculo_obrigatorio='mestre'
                where ficha_id=ficha.id and carta_id=carta.id and quantidade>0 and not descartada
                    and (vinculo_obrigatorio is null or vinculo_obrigatorio='liberado');
            if not found then raise exception 'Escolha uma carta possuída sem vínculo obrigatório ativo.'; end if;
        end if;
        update rpg9.fichas set revisao=revisao+1 where id=ficha.id;
        return;
    end if;
    if vinculo.vinculo_obrigatorio <> 'liberado' and acao in ('desequipar','guardar','descartar','transferir','retirar') then
        raise exception 'Vínculo obrigatório ativo. O mestre precisa liberar esta carta.';
    end if;

    if acao='reparar' then$new$),
        ('rpg9.vincular(public.salas,jsonb)'::regprocedure,
            $old$quantidade=excluded.quantidade,estrutura_atual=excluded.estrutura_atual,desgaste=excluded.desgaste;$old$,
            $new$quantidade=excluded.quantidade,estrutura_atual=excluded.estrutura_atual,desgaste=excluded.desgaste,
            vinculo_obrigatorio=excluded.vinculo_obrigatorio;$new$),
        ('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)'::regprocedure,
            $old$and (v_mestre or dono_id = auth.uid());$old$,
            $new$and (v_mestre or dono_id = auth.uid()) for no key update;$new$),
        ('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)'::regprocedure,
            $old$        if not v_carta.basica then
            if destino='consumir'$old$,
            $new$        if not v_carta.basica then
            if v_carta.uso->>'vinculo_obrigatorio'='usar' and equipamento.vinculo_obrigatorio is null then
                update rpg9.vinculos set vinculo_obrigatorio='usar' where ficha_id=v_ficha.id and carta_id=v_carta.id
                    and vinculo_obrigatorio is null returning vinculo_obrigatorio into equipamento.vinculo_obrigatorio;
            end if;
            if destino='consumir'$new$),
        ('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)'::regprocedure,
            $old$            if destino in ('monte','descarte') then$old$,
            $new$            -- Spending charges is still part of use. A bound item stays in the Hand even when empty.
            if destino in ('monte','descarte') and coalesce(equipamento.vinculo_obrigatorio,'liberado')='liberado' then$new$),
        ('rpg9.estado(uuid)'::regprocedure,
            $old$'desgaste',v.desgaste)) from rpg9.vinculos v$old$,
            $new$'desgaste',v.desgaste) ||
                    case when v.vinculo_obrigatorio<>'liberado'
                        then jsonb_build_object('vinculo_obrigatorio',v.vinculo_obrigatorio) else '{}'::jsonb end)
                    from rpg9.vinculos v$new$)
    ) as alteracoes(funcao,antes,depois)
    loop
        definicao:=pg_get_functiondef(item.funcao);
        if (length(definicao)-length(replace(definicao,item.antes,''))) <> length(item.antes) then
            raise exception 'A função % mudou. Confira a migração de vínculos obrigatórios.',item.funcao;
        end if;
        execute replace(definicao,item.antes,item.depois);
    end loop;
end;
$migracao$;
