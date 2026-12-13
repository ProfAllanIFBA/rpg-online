-- Uma carta da campanha também pode fornecer as consequências e a área da
-- técnica. É uma referência de regras do mestre, não um terceiro uso.
alter table rpg9.tecnicas add column desfecho_id uuid;
do $configurar$
declare
    alvo regprocedure; antes text; depois text; corpo text;
begin
    for alvo,antes,depois in values
    ('rpg9.salvar_tecnica(public.salas,jsonb)'::regprocedure,
        $a$    if (d->>'revisao')::int=0 then$a$,
        $b$    if d->>'desfecho_id' is not null and not exists(select from rpg9.cartas k
            where k.id=(d->>'desfecho_id')::uuid and k.sala_id=s.id and (k.estrutural is null or k.estrutural='habilidade')
                and coalesce(k.uso->'consequencia','{}')<>'{}') then
            raise exception 'Escolha uma carta da campanha com consequência configurada.'; end if;
        if (d->>'revisao')::int=0 then$b$),
    ('rpg9.salvar_tecnica(public.salas,jsonb)'::regprocedure,
        $a$    end if;
end$a$,
        $b$    end if;
        if d?'desfecho_id' then update rpg9.tecnicas set desfecho_id=(d->>'desfecho_id')::uuid
            where id=id_ and sala_id=s.id; end if;
end$b$),
    ('rpg9.mira_dupla(public.salas,rpg9.duplas,rpg9.tecnicas)'::regprocedure,
        $a$    for i in 1..2 loop$a$,
        $b$    for i in 1..case when t.desfecho_id is null or t.desfecho_id=t.cartas[1] then 2 else 3 end loop$b$),
    ('rpg9.mira_dupla(public.salas,rpg9.duplas,rpg9.tecnicas)'::regprocedure,
        $a$k.id=t.cartas[i]$a$,$b$k.id=coalesce(t.cartas[i],t.desfecho_id)$b$),
    ('rpg9.mira_dupla(public.salas,rpg9.duplas,rpg9.tecnicas)'::regprocedure,
        $a$'ficha_id',p.fichas[i],'acoes',jsonb_build_array(jsonb_build_object('id',t.cartas[i]))$a$,
        $b$'ficha_id',coalesce(p.fichas[i],p.fichas[1]),'acoes',jsonb_build_array(jsonb_build_object('id',coalesce(t.cartas[i],t.desfecho_id)))$b$),
    ('rpg9.contribuir(public.salas,rpg9.duplas,rpg9.tecnicas,int,jsonb,boolean,boolean)'::regprocedure,
        $a$    f rpg9.fichas; k rpg9.cartas;$a$,$b$    f rpg9.fichas; k rpg9.cartas; efeito jsonb;$b$),
    ('rpg9.contribuir(public.salas,rpg9.duplas,rpg9.tecnicas,int,jsonb,boolean,boolean)'::regprocedure,
        $a$    if (i=1 or k.defesa_estrutural is not null)$a$,
        $b$    if i=1 and t.desfecho_id is not null then
            select modelo.uso->'consequencia' into efeito from rpg9.cartas modelo
                where modelo.id=t.desfecho_id and modelo.sala_id=s.id for share;
            if coalesce(efeito,'{}')='{}' then raise exception 'Reconfigure o desfecho da técnica.'; end if;
            k.uso:=jsonb_set(k.uso,'{consequencia}',efeito);
        end if;
        if (i=1 or k.defesa_estrutural is not null)$b$),
    ('rpg9.contribuir(public.salas,rpg9.duplas,rpg9.tecnicas,int,jsonb,boolean,boolean)'::regprocedure,
        $a$'reservas',custo-'PA'));$a$,$b$'reservas',custo-'PA')||jsonb_strip_nulls(jsonb_build_object('consequencia',efeito)));$b$),
    ('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,int,boolean,uuid,uuid,uuid[],jsonb)'::regprocedure,
        $a$        perform rpg9.conferir_uso_inventario(v_ficha,v_carta);$a$,
        $b$        if dupla?'consequencia' then
            v_carta.uso:=jsonb_set(v_carta.uso,'{consequencia}',dupla->'consequencia');
        end if;
        perform rpg9.conferir_uso_inventario(v_ficha,v_carta);$b$),
    ('rpg9.operar_dupla(public.salas,uuid,jsonb)'::regprocedure,
        $a$'cartas',array(select k.revisao$a$,
        $b$'desfecho',(select k.revisao from rpg9.cartas k where k.id=t.desfecho_id and k.sala_id=s.id),
                'cartas',array(select k.revisao$b$),
    ('rpg9.operar_dupla(public.salas,uuid,jsonb)'::regprocedure,
        $a$'participantes',array(select f.nome$a$,
        $b$'opcoes',case when mestre then (select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome) order by f.nome,f.id)
                    from rpg9.fichas f where f.id=any(todos)) end,
                'participantes',array(select f.nome$b$)
    loop
        corpo:=pg_get_functiondef(alvo);
        if strpos(corpo,antes)=0 then raise exception 'Confira desfecho em %',alvo; end if;
        execute replace(corpo,antes,depois);
    end loop;
end $configurar$;
