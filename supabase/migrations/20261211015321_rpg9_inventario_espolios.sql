-- Etapa 09. Anatomia ausente usa o padrão humano; cartas antigas mantêm o modo de equipamento cadastrado.
alter table rpg9.fichas
    add column anatomia jsonb not null default '{}',
    add column modelo_tipo text not null default 'jogador' check (modelo_tipo in ('jogador','npc','criatura'));
alter table rpg9.vinculos add column excecao_equipamento boolean not null default false;
alter table rpg9.cartas add constraint equipamento_corporal_comum
    check (not (uso ?| array['local_equipamento','atributos_minimos']) or (not basica and estrutural is null));

create table rpg9.espolios (
    ficha_id uuid primary key references rpg9.fichas(id) on delete cascade,
    sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
    itens jsonb not null,
    liberado_em timestamptz,
    entregue_em timestamptz,
    destinatario_id uuid references rpg9.fichas(id) on delete set null
);
alter table rpg9.espolios enable row level security;
revoke all on rpg9.espolios from public, anon, authenticated;

create function rpg9.anatomia_humana() returns jsonb
language sql immutable set search_path='' as $$
    select '{"maos":{"partes":2,"capacidade":2},"aneis":{"partes":10,"capacidade":10},
        "pescoco":{"partes":1,"capacidade":1},"pes":{"partes":2,"capacidade":1},
        "pulsos":{"partes":2,"capacidade":1},"cabeca":{"partes":1,"capacidade":1},
        "face":{"partes":1,"capacidade":1}}'::jsonb;
$$;

create function rpg9.validar_anatomia(p jsonb) returns jsonb
language plpgsql immutable set search_path='' as $$
declare parte record;
begin
    if jsonb_typeof(p) is distinct from 'object' then
        raise exception 'Informe a anatomia por espaço.';
    end if;
    for parte in select * from jsonb_each(p) loop
        if not rpg9.anatomia_humana() ? parte.key
            or jsonb_typeof(parte.value) is distinct from 'object'
            or parte.value - array['partes','capacidade'] <> '{}'
            or coalesce((parte.value->'partes')::text,'') !~ '^([0-9]|[1-9][0-9])$'
            or coalesce((parte.value->'capacidade')::text,'') !~ '^([0-9]|[1-9][0-9])$'
            or (parte.value->>'partes'='0' and parte.value->>'capacidade'<>'0') then
            raise exception 'Confira as partes e a capacidade da anatomia. Uma parte ausente tem capacidade zero.';
        end if;
    end loop;
    return p;
end $$;

create function rpg9.validar_requisitos_equipamento(p jsonb) returns void
language plpgsql immutable set search_path='' as $$
declare
    local jsonb := p->'local_equipamento';
    requisito record;
begin
    if local is not null and (jsonb_typeof(local) is distinct from 'object'
        or local - array['espaco','ocupa'] <> '{}'
        or not rpg9.anatomia_humana() ? coalesce(local->>'espaco','')
        or coalesce((local->'ocupa')::text,'') !~ '^[1-9][0-9]?$'
        or p->'empunhar' is distinct from 'true'::jsonb) then
        raise exception 'Escolha o local de uso, informe de 1 a 99 espaços e exija equipar a carta.';
    end if;
    if p ? 'atributos_minimos' then
        if jsonb_typeof(p->'atributos_minimos') is distinct from 'object' then
            raise exception 'Informe os requisitos de atributo por sigla.';
        end if;
        for requisito in select * from jsonb_each(p->'atributos_minimos') loop
            if requisito.key not in ('F','A','V','I','P','D','E','C','S')
                or requisito.value::text !~ '^-?[0-9]{1,4}$' then
                raise exception 'Informe um valor Base inteiro entre −9999 e 9999 para cada requisito.';
            end if;
        end loop;
    end if;
end $$;

create function rpg9.conferir_atributos_item(f rpg9.fichas, c rpg9.cartas, excecao boolean) returns void
language plpgsql stable set search_path='' as $$
declare requisito record;
begin
    if excecao or not c.uso ? 'atributos_minimos' then return; end if;
    for requisito in select * from jsonb_each_text(c.uso->'atributos_minimos') loop
        if not coalesce((f.atributos->>requisito.key)::int >= requisito.value::int,false) then
            raise exception '% exige % Base de pelo menos %.',c.nome,requisito.key,requisito.value;
        end if;
    end loop;
end $$;

create function rpg9.rotulo_espaco(espaco text) returns text
language sql immutable set search_path='' as $$
    select case espaco when 'maos' then 'Mãos' when 'aneis' then 'Anéis' when 'pescoco' then 'Pescoço'
        when 'pes' then 'Pés' when 'pulsos' then 'Pulsos' when 'cabeca' then 'Cabeça' when 'face' then 'Face' end;
$$;

create function rpg9.conferir_equipamento_novo() returns trigger
language plpgsql set search_path='' as $$
declare
    f rpg9.fichas;
    c rpg9.cartas;
    local jsonb;
    espaco text;
    capacidade int;
    ocupado bigint;
begin
    if not new.empunhada or new.no_monte or new.descartada or new.quantidade=0 or new.excecao_equipamento then
        return new;
    end if;
    if tg_op='UPDATE' and old.empunhada and not old.no_monte and not old.descartada and old.quantidade>0
        and not old.excecao_equipamento and (old.ficha_id,old.carta_id)=(new.ficha_id,new.carta_id) then
        return new;
    end if;
    select * into strict f from rpg9.fichas where id=new.ficha_id and sala_id=new.sala_id for no key update;
    select * into strict c from rpg9.cartas where id=new.carta_id and sala_id=new.sala_id;
    perform rpg9.conferir_atributos_item(f,c,false);
    local:=c.uso->'local_equipamento';
    if local is null then return new; end if;
    espaco:=local->>'espaco';
    capacidade:=((rpg9.anatomia_humana()||f.anatomia)->espaco->>'capacidade')::int;
    select coalesce(sum((carta.uso->'local_equipamento'->>'ocupa')::int),0) into ocupado
    from rpg9.vinculos v join rpg9.cartas carta on carta.sala_id=v.sala_id and carta.id=v.carta_id
    where v.sala_id=f.sala_id and v.ficha_id=f.id and v.carta_id<>new.carta_id
        and v.empunhada and not v.no_monte and not v.descartada and v.quantidade>0
        and carta.uso->'local_equipamento'->>'espaco'=espaco;
    if ocupado+(local->>'ocupa')::int>capacidade then
        raise exception '% · sem espaço para % (%/% ocupado).',rpg9.rotulo_espaco(espaco),c.nome,ocupado,capacidade;
    end if;
    return new;
end $$;

create trigger conferir_equipamento_novo before insert or update of empunhada,no_monte,descartada,quantidade,
    excecao_equipamento,ficha_id,carta_id on rpg9.vinculos for each row execute function rpg9.conferir_equipamento_novo();

-- Ao editar a anatomia ou a carta, equipamentos normais ainda precisam caber.
-- Exceções permanecem ligadas ao exemplar e não liberam espaço para novos itens normais.
create function rpg9.conferir_equipamentos(f rpg9.fichas) returns void
language plpgsql stable set search_path='' as $$
declare
    equipamento rpg9.cartas;
    lotado text;
begin
    select ocupacao.espaco into lotado from (
        select c.uso->'local_equipamento'->>'espaco' espaco, sum((c.uso->'local_equipamento'->>'ocupa')::int) total
        from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
        where v.sala_id=f.sala_id and v.ficha_id=f.id and v.empunhada and not v.no_monte
            and not v.descartada and v.quantidade>0 and not v.excecao_equipamento and c.uso?'local_equipamento'
        group by 1
    ) ocupacao
    where ocupacao.total>((rpg9.anatomia_humana()||f.anatomia)->ocupacao.espaco->>'capacidade')::int
    order by ocupacao.espaco limit 1;
    if lotado is not null then
        raise exception '% · libere espaço ou autorize uma exceção para o equipamento em uso.',rpg9.rotulo_espaco(lotado);
    end if;
    for equipamento in select carta.* from rpg9.vinculos v join rpg9.cartas carta on carta.sala_id=v.sala_id and carta.id=v.carta_id
        where v.sala_id=f.sala_id and v.ficha_id=f.id and v.empunhada and not v.no_monte
            and not v.descartada and v.quantidade>0 and not v.excecao_equipamento and carta.uso?'atributos_minimos'
    loop
        perform rpg9.conferir_atributos_item(f,equipamento,false);
    end loop;
end $$;

create function rpg9.conferir_uso_inventario(f rpg9.fichas, c rpg9.cartas) returns void
language plpgsql stable set search_path='' as $$
declare excecao boolean;
begin
    if not (c.uso ?| array['local_equipamento','atributos_minimos']) then return; end if;
    select v.excecao_equipamento into strict excecao from rpg9.vinculos v
        where v.sala_id=f.sala_id and v.ficha_id=f.id and v.carta_id=c.id;
    perform rpg9.conferir_atributos_item(f,c,excecao);
    if c.uso?'local_equipamento' and not excecao then
        perform rpg9.conferir_equipamentos(f);
    end if;
end $$;

create function rpg9.proteger_equipamento_vinculado() returns trigger
language plpgsql set search_path='' as $$
begin
    if old.uso->'empunhar'='true'::jsonb and new.uso->'empunhar' is distinct from 'true'::jsonb
        and exists(select from rpg9.vinculos v where v.sala_id=old.sala_id and v.carta_id=old.id
            and v.empunhada and v.vinculo_obrigatorio<>'liberado') then
        raise exception 'Libere o vínculo obrigatório antes de retirar a exigência de equipar.';
    end if;
    return new;
end $$;
create trigger proteger_equipamento_vinculado before update of uso on rpg9.cartas
    for each row execute function rpg9.proteger_equipamento_vinculado();

-- Mantém o estoque compartilhado pela Oficina e pelas recompensas. Equipamentos com Estrutura
-- têm estado por exemplar; doses e unidades sem Estrutura podem ser somadas.
create function rpg9.receber_no_inventario(ficha uuid, carta rpg9.cartas, unidades integer) returns boolean
language plpgsql set search_path='' as $$
begin
    if carta.basica or carta.estrutural is not null or not coalesce(unidades between 1 and 9999,false)
        or (carta.uso?'estrutura' and unidades<>1)
        or exists(select from rpg9.bloqueios_cartas b where b.ficha_id=ficha and b.carta_id=carta.id)
        or exists(select from rpg9.vinculos v where v.ficha_id=ficha and v.carta_id=carta.id
            and (v.quantidade+unidades>9999 or (carta.uso?'estrutura' and v.quantidade>0))) then
        return false;
    end if;
    insert into rpg9.destinos_carta(sala_id,ficha_id,carta_id)
    values(carta.sala_id,ficha,carta.id) on conflict do nothing;
    insert into rpg9.vinculos as v (sala_id,ficha_id,carta_id,no_monte,quantidade)
    values(carta.sala_id,ficha,carta.id,true,unidades)
    on conflict(ficha_id,carta_id) do update set
        quantidade=v.quantidade+excluded.quantidade,
        descartada=false,
        vinculo_obrigatorio=case when v.quantidade=0 and v.descartada then excluded.vinculo_obrigatorio
            else v.vinculo_obrigatorio end,
        estrutura_atual=case when v.quantidade>0 then v.estrutura_atual end,
        desgaste=case when v.quantidade>0 then v.desgaste else 0 end;
    return true;
end $$;

create function rpg9.validar_lista_recompensas(sala uuid, itens jsonb) returns void
language plpgsql stable set search_path='' as $$
declare
    item jsonb;
    carta rpg9.cartas;
    vistas uuid[] := '{}';
begin
    if jsonb_typeof(itens) is distinct from 'array' or jsonb_array_length(itens)>20 then
        raise exception 'Informe até 20 cartas para a recompensa.';
    end if;
    for item in select value from jsonb_array_elements(itens) loop
        if jsonb_typeof(item) is distinct from 'object' or item-array['carta_id','quantidade']<>'{}'
            or coalesce((item->'quantidade')::text,'') !~ '^[1-9][0-9]{0,3}$' then
            raise exception 'Informe a carta e uma quantidade inteira de 1 a 9999.';
        end if;
        select * into carta from rpg9.cartas c
            where c.sala_id=sala and c.id=(item->>'carta_id')::uuid and not c.basica and c.estrutural is null;
        if not found or carta.id=any(vistas) or (carta.uso?'estrutura' and item->>'quantidade'<>'1') then
            raise exception 'Escolha cartas comuns distintas desta mesa. Equipamento com Estrutura é entregue individualmente.';
        end if;
        vistas:=array_append(vistas,carta.id);
    end loop;
end $$;

create function rpg9.salvar_espolios(sala uuid, dados jsonb) returns uuid
language plpgsql set search_path='' as $$
declare
    f rpg9.fichas;
    itens jsonb:=dados->'itens';
begin
    select * into f from rpg9.fichas where sala_id=sala and id=(dados->>'ficha_id')::uuid
        and (tipo='npc' or (tipo='modelo' and modelo_tipo in ('npc','criatura'))) for no key update;
    if not found or f.revisao is distinct from (dados->>'revisao')::int then
        raise exception 'Reabra a ficha do NPC ou modelo antes de configurar os espólios.';
    end if;
    perform rpg9.validar_lista_recompensas(sala,itens);
    if exists(select from rpg9.espolios e where e.ficha_id=f.id and e.liberado_em is not null) then
        raise exception 'Os espólios desta ficha já foram liberados.';
    end if;
    if itens='[]'::jsonb then
        delete from rpg9.espolios where ficha_id=f.id;
    else
        insert into rpg9.espolios(ficha_id,sala_id,itens) values(f.id,sala,itens)
        on conflict(ficha_id) do update set itens=excluded.itens;
    end if;
    update rpg9.fichas set revisao=revisao+1 where id=f.id;
    return f.id;
end $$;

create function rpg9.liberar_espolios_por_derrota() returns trigger
language plpgsql set search_path='' as $$
begin
    update rpg9.espolios set liberado_em=clock_timestamp()
    where sala_id=new.sala_id and ficha_id=new.id and liberado_em is null;
    if found and rpg9.ficha_na_cena(new.sala_id,new.id) then
        -- O acervo e as quantidades ficam no painel do mestre até a entrega.
        perform rpg9.publicar_tempo(new.sala_id,coalesce(rpg9.cena_atual(),rpg9.sessao_ativa(new.sala_id)),
            'Espólios liberados. O mestre pode entregá-los pela ficha da criatura.');
    end if;
    return new;
end $$;

create trigger liberar_espolios_por_derrota after update of forcas on rpg9.fichas for each row
    when (new.tipo='npc' and (old.forcas->'FV'->>'atual')::int>0 and (new.forcas->'FV'->>'atual')::int<=0)
    execute function rpg9.liberar_espolios_por_derrota();

create function rpg9.entregar_recompensa(sala uuid, acao text, dados jsonb) returns uuid
language plpgsql set search_path='' as $$
declare
    fonte uuid := case when acao='entregar_espolios' then (dados->>'ficha_id')::uuid end;
    f rpg9.fichas;
    espolio rpg9.espolios;
    itens jsonb:=dados->'itens';
    carta rpg9.cartas;
    item jsonb;
    unidades integer;
    marco timestamptz:=clock_timestamp();
begin
    if acao='entregar_espolios' then
        select e.* into espolio from rpg9.espolios e join rpg9.fichas o on o.id=e.ficha_id and o.sala_id=e.sala_id
            where e.sala_id=sala and e.ficha_id=fonte and o.tipo='npc' for update of e;
        if not found or espolio.entregue_em is not null then
            raise exception 'Esta criatura não tem espólios pendentes de entrega.';
        end if;
        itens:=espolio.itens;
    end if;
    select * into f from rpg9.fichas where sala_id=sala and id=(dados->>'destino')::uuid
        and (tipo='npc' or (tipo='jogador' and formacao_confirmada)) for no key update;
    if not found or f.id=fonte or f.revisao is distinct from (dados->>'revisao')::int then
        raise exception 'Escolha outra ficha formada desta mesa e confira seu inventário atualizado.';
    end if;
    perform rpg9.validar_lista_recompensas(sala,itens);
    if itens='[]'::jsonb then raise exception 'Escolha a carta de recompensa.'; end if;
    for item in select value from jsonb_array_elements(itens) loop
        select * into strict carta from rpg9.cartas where sala_id=sala and id=(item->>'carta_id')::uuid;
        unidades:=(item->>'quantidade')::int;
        if not rpg9.receber_no_inventario(f.id,carta,unidades) then
            raise exception 'A ficha de % não pode receber % com essa quantidade ou permissão.',f.nome,carta.nome;
        end if;
    end loop;
    if fonte is not null then
        update rpg9.espolios set liberado_em=coalesce(liberado_em,marco),entregue_em=marco,destinatario_id=f.id
        where ficha_id=fonte;
    end if;
    update rpg9.fichas set revisao=revisao+1 where id=f.id;
    -- A entrega é visível no chat; cartas privadas continuam privadas.
    perform rpg9.publicar_tempo(sala,coalesce(rpg9.cena_atual(),rpg9.sessao_ativa(sala)),
        format('%s · %s recebeu cartas no inventário.',
            case when fonte is null then 'Recompensa' else 'Espólios' end,f.nome));
    return f.id;
end $$;

revoke all on function rpg9.anatomia_humana(),rpg9.validar_anatomia(jsonb),rpg9.validar_requisitos_equipamento(jsonb),
    rpg9.conferir_atributos_item(rpg9.fichas,rpg9.cartas,boolean),rpg9.rotulo_espaco(text),
    rpg9.conferir_equipamento_novo(),rpg9.conferir_equipamentos(rpg9.fichas),
    rpg9.conferir_uso_inventario(rpg9.fichas,rpg9.cartas),rpg9.proteger_equipamento_vinculado(),
    rpg9.receber_no_inventario(uuid,rpg9.cartas,integer),rpg9.validar_lista_recompensas(uuid,jsonb),
    rpg9.salvar_espolios(uuid,jsonb),rpg9.liberar_espolios_por_derrota(),rpg9.entregar_recompensa(uuid,text,jsonb)
    from public,anon,authenticated;

-- Estende as funções em produção, preservando as verificações de turno, uso, montagem e acesso.
do $migration$
declare
    alteracao record;
    definicao text;
begin
    for alteracao in select * from (values
        ('rpg9.validar_uso(jsonb)'::regprocedure,
            $old$'consumo','destino_esgotado']$old$,
            $new$'consumo','destino_esgotado','local_equipamento','atributos_minimos']$new$),
        ('rpg9.validar_uso(jsonb)'::regprocedure,
            $old$    return p;$old$,
            $new$    perform rpg9.validar_requisitos_equipamento(p);
    return p;$new$),
        ('rpg9.conferir_cartas(uuid,uuid)'::regprocedure,
            $old$select * into ficha from rpg9.fichas where sala_id=p_sala and id=p_ficha and tipo='jogador';
    if not found then return; end if;$old$,
            $new$select * into ficha from rpg9.fichas where sala_id=p_sala and id=p_ficha;
    if not found then return; end if;
    perform rpg9.conferir_equipamentos(ficha);
    if ficha.tipo<>'jogador' then return; end if;$new$),
        ('rpg9.puxar_do_monte(uuid,uuid,integer,integer)'::regprocedure,
            $old$and not v.descartada and v.quantidade>0 and not c.basica$old$,
            $new$and not v.descartada and v.quantidade>0 and not c.basica and c.estrutural is null$new$),
        ('rpg9.salvar_ficha(public.salas,jsonb)'::regprocedure,
            $old$    v_evoluir boolean :=$old$,
            $new$    v_modelo rpg9.fichas;
    v_anatomia jsonb;
    v_modelo_tipo text;
    v_evoluir boolean :=$new$),
        ('rpg9.salvar_ficha(public.salas,jsonb)'::regprocedure,
            $old$    if p_dados?'afinidades' then$old$,
            $new$    if p_dados->>'modelo_id' is not null then
        if v_id is not null then raise exception 'Escolha o modelo ao criar a ficha.'; end if;
        select * into v_modelo from rpg9.fichas m where m.sala_id=p_sala.id and m.id=(p_dados->>'modelo_id')::uuid
            and ((v_tipo='jogador' and m.tipo='modelo' and m.modelo_tipo='jogador')
                or (v_mestre and v_tipo='npc' and (m.tipo='npc' or (m.tipo='modelo' and m.modelo_tipo in ('npc','criatura')))));
        if not found then raise exception 'Modelo de ficha indisponível.'; end if;
    end if;
    v_anatomia:=coalesce(p_dados->'anatomia',v_ficha.anatomia,v_modelo.anatomia,'{}');
    perform rpg9.validar_anatomia(v_anatomia);
    v_modelo_tipo:=coalesce(p_dados->>'modelo_tipo',v_ficha.modelo_tipo,v_modelo.modelo_tipo,'jogador');
    if not v_mestre and (v_anatomia is distinct from coalesce(v_ficha.anatomia,v_modelo.anatomia,'{}')
        or v_modelo_tipo is distinct from coalesce(v_ficha.modelo_tipo,v_modelo.modelo_tipo,'jogador')) then
        raise exception 'Somente o mestre pode editar a anatomia ou o tipo de modelo.';
    end if;
    if v_modelo_tipo not in ('jogador','npc','criatura') or (coalesce(v_ficha.tipo,v_tipo)<>'modelo'
        and v_modelo_tipo is distinct from coalesce(v_ficha.modelo_tipo,v_modelo.modelo_tipo,'jogador')) then
        raise exception 'Escolha o tipo no cadastro do modelo.';
    end if;
    if p_dados?'afinidades' then$new$),
        ('rpg9.salvar_ficha(public.salas,jsonb)'::regprocedure,
            $old$if v_tipo not in ('jogador', 'npc') or (v_tipo = 'npc' and p_sala.mestre_id <> auth.uid()) then
            raise exception 'Somente o mestre pode cadastrar NPCs.';$old$,
            $new$if v_tipo not in ('jogador','npc','modelo') or (v_tipo<>'jogador' and not v_mestre) then
            raise exception 'Somente o mestre pode cadastrar NPCs e modelos.';$new$),
        ('rpg9.salvar_ficha(public.salas,jsonb)'::regprocedure,
            $old$pa, pa_turno, notas, itens_livres, pa_turno_manual, formacao_confirmada)
        values$old$,
            $new$pa, pa_turno, notas, itens_livres, pa_turno_manual, formacao_confirmada, anatomia, modelo_tipo)
        values$new$),
        ('rpg9.salvar_ficha(public.salas,jsonb)'::regprocedure,
            $old$v_manual, v_tipo <> 'jogador')$old$,
            $new$v_manual, v_tipo <> 'jogador', v_anatomia, v_modelo_tipo)$new$),
        ('rpg9.salvar_ficha(public.salas,jsonb)'::regprocedure,
            $old$            afinidades=coalesce$old$,
            $new$            anatomia=v_anatomia, modelo_tipo=v_modelo_tipo,
            afinidades=coalesce$new$),
        ('rpg9.salvar_ficha(public.salas,jsonb)'::regprocedure,
            $old$and c.codigo = v_codigo and not c.basica$old$,
            $new$and c.codigo = v_codigo and not c.basica and c.estrutural is null$new$),
        ('rpg9.salvar_ficha(public.salas,jsonb)'::regprocedure,
            $old$    perform rpg9.conferir_cartas(p_sala.id,v_id);$old$,
            $new$    if v_modelo.tipo='modelo' and v_tipo='npc' then
        insert into rpg9.espolios(ficha_id,sala_id,itens)
        select v_id,e.sala_id,e.itens from rpg9.espolios e where e.sala_id=p_sala.id and e.ficha_id=v_modelo.id;
    end if;
    perform rpg9.conferir_cartas(p_sala.id,v_id);$new$),
        ('rpg9.vincular(public.salas,jsonb)'::regprocedure,
            $old$    if acao='reparar' then$old$,
            $new$    if acao='excecao_equipamento' then
        if not mestre or ficha.tipo='modelo' or vinculo.carta_id is null or vinculo.descartada
            or not carta.uso ?| array['local_equipamento','atributos_minimos']
            or jsonb_typeof(p_dados->'autorizar') is distinct from 'boolean'
            or ficha.revisao is distinct from (p_dados->>'revisao')::int then
            raise exception 'O mestre pode ajustar a exceção de um item possuído. Reabra a ficha.';
        end if;
        update rpg9.vinculos set excecao_equipamento=(p_dados->>'autorizar')::boolean
            where ficha_id=ficha.id and carta_id=carta.id;
    elsif acao='reparar' then$new$),
        ('rpg9.vincular(public.salas,jsonb)'::regprocedure,
            $old$vinculo_obrigatorio=excluded.vinculo_obrigatorio;$old$,
            $new$vinculo_obrigatorio=excluded.vinculo_obrigatorio,excecao_equipamento=false;$new$),
        ('rpg9.vincular(public.salas,jsonb)'::regprocedure,
            $old$quantidade=0,empunhada=false,pronta_turno=0$old$,
            $new$quantidade=0,empunhada=false,pronta_turno=0,excecao_equipamento=false$new$),
        ('rpg9.vincular(public.salas,jsonb)'::regprocedure,
            $old$        update rpg9.vinculos set empunhada=(acao='empunhar')$old$,
            $new$        if acao='empunhar' and (vinculo.quantidade=0 or vinculo.descartada) then
            raise exception 'Escolha um exemplar disponível.';
        end if;
        if acao='empunhar' and p_dados->>'trocar_carta_id' is not null then
            if vinculo.empunhada or not exists(select from rpg9.vinculos v
                where v.sala_id=p_sala.id and v.ficha_id=ficha.id
                    and v.carta_id=(p_dados->>'trocar_carta_id')::uuid and v.empunhada and not v.no_monte) then
                raise exception 'Escolha o equipamento em uso que será retirado.';
            end if;
            perform rpg9.vincular(p_sala,jsonb_build_object('ficha_id',ficha.id,
                'carta_id',p_dados->>'trocar_carta_id','movimento','desequipar'));
        end if;
        update rpg9.vinculos set empunhada=(acao='empunhar')$new$),
        ('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer)'::regprocedure,
            $old$        if v_ficha.tipo='jogador' and not v_carta.basica and v_ficha.nivel<rpg9.nivel_carta(v_carta.uso) then$old$,
            $new$        perform rpg9.conferir_uso_inventario(v_ficha,v_carta);
        if v_ficha.tipo='jogador' and not v_carta.basica and v_ficha.nivel<rpg9.nivel_carta(v_carta.uso) then$new$),
        ('rpg9.pa_de_protecao(uuid,uuid)'::regprocedure,
            $old$and c.tipo = 'Proteção'$old$,
            $new$and c.tipo = 'Proteção'
        and (not c.uso?'local_equipamento' or v.quantidade>0)$new$),
        ('rpg9.efeitos_ativos_da_ficha(uuid,uuid)'::regprocedure,
            $old$and not v.no_monte and v.pronta_turno<=f.passo$old$,
            $new$and not v.no_monte and (not c.uso?'local_equipamento' or v.quantidade>0) and v.pronta_turno<=f.passo$new$),
        ('rpg9.estado(uuid)'::regprocedure,
            $old$'estoque',coalesce((select jsonb_object_agg(v.carta_id,jsonb_build_object('quantidade',v.quantidade,$old$,
            $new$'espolios',case when v_mestre then (select to_jsonb(e)-array['sala_id','ficha_id']
                    from rpg9.espolios e where e.sala_id=p_sala and e.ficha_id=f.id) end,
                'estoque',coalesce((select jsonb_object_agg(v.carta_id,jsonb_build_object('excecao_equipamento',v.excecao_equipamento,'quantidade',v.quantidade,$new$),
        ('rpg9.estado(uuid)'::regprocedure,
            $old$        'modelo_ficha',case$old$,
            $new$        'modelos_personagem',case when not v_mestre and not exists(
            select from rpg9.fichas where sala_id=p_sala and dono_id=auth.uid()
        ) then coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'tipo',f.tipo,'nome',f.nome,'nivel',f.nivel,
            'atributos',f.atributos,'atuais',f.atuais,'forcas',f.forcas,'anatomia',f.anatomia) order by lower(f.nome),f.id)
            from rpg9.fichas f where f.sala_id=p_sala and f.tipo='modelo' and f.modelo_tipo='jogador'),'[]') end,
        'modelo_ficha',case$new$),
        ('rpg9.estado(uuid)'::regprocedure,
            $old$and f.tipo='modelo' order by f.id limit 1$old$,
            $new$and f.tipo='modelo' and f.modelo_tipo='jogador' order by f.id limit 1$new$),
        ('rpg9.operar(uuid,text,jsonb)'::regprocedure,
            $old$not v_mestre and p_acao in ('salvar_receita'$old$,
            $new$not v_mestre and p_acao in ('salvar_espolios','entregar_espolios','entregar_recompensa','salvar_receita'$new$),
        ('rpg9.operar(uuid,text,jsonb)'::regprocedure,
            $old$        when 'liberar_saque' then$old$,
            $new$        when 'salvar_espolios' then v_id:=rpg9.salvar_espolios(p_sala,p_dados);
        when 'entregar_espolios','entregar_recompensa' then v_id:=rpg9.entregar_recompensa(p_sala,p_acao,p_dados);
        when 'liberar_saque' then$new$)
    ) mudanca(funcao,antigo,novo) loop
        definicao:=pg_get_functiondef(alteracao.funcao);
        if strpos(definicao,alteracao.antigo)=0 then
            raise exception 'Definição inesperada: %',alteracao.funcao;
        end if;
        execute replace(definicao,alteracao.antigo,alteracao.novo);
    end loop;

    definicao:=pg_get_functiondef('rpg9.entregar_trabalho(rpg9.trabalhos)'::regprocedure);
    declare
        inicio text := '        if exists (select from rpg9.bloqueios_cartas b';
        fim text := '            desgaste=case when v.quantidade>0 then v.desgaste else 0 end;';
        de integer:=strpos(definicao,inicio);
        ate integer:=strpos(definicao,fim);
    begin
        if de=0 or ate<=de then raise exception 'Definição inesperada: entregar_trabalho'; end if;
        execute overlay(definicao placing $novo$        if not rpg9.receber_no_inventario(trabalho.ficha_id,carta,unidades_entregues) then
            return null;
        end if;$novo$ from de for ate-de+length(fim));
    end;
end
$migration$;
