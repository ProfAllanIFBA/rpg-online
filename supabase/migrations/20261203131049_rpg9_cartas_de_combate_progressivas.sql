-- Opt in per defensive card. The ordinary roll and legacy defenses keep their current cost.
do $migracao$
declare
    item record;
    definicao text;
begin
    for item in select * from (values
        ('rpg9.validar_uso(jsonb)'::regprocedure,
            $old$or coalesce((defesa->'pa')::text,'0') !~ '^[0-9]{1,4}$')$old$,
            $new$or coalesce((defesa->'pa')::text,'0') !~ '^[0-9]{1,4}$'
        or (defesa ? 'progressivo' and jsonb_typeof(defesa->'progressivo') is distinct from 'boolean'))$new$),
        ('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)'::regprocedure,
            $old$v_carta.categoria_id:='defesa'; v_carta.limite_uso:='livre';$old$,
            $new$v_carta.categoria_id:='defesa';
            v_carta.limite_uso:=case when v_carta.uso->'aparar'->'progressivo'='true'::jsonb then 'repetir' else 'livre' end;$new$),
        ('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)'::regprocedure,
            $old$v_custo_carta := greatest(1, v_carta.pa)::bigint * (1::bigint << least(v_usos_categoria, 31)::integer);$old$,
            $new$-- A selected 0 PA defense gets one free use, then pays 1, 2, 4...
                v_custo_carta := greatest(1, v_carta.pa)::bigint *
                    (1::bigint << (least(v_usos_categoria, 31)::integer - case when v_aparar and v_carta.pa=0 then 1 else 0 end));$new$)
    ) as alteracoes(funcao,antes,depois)
    loop
        definicao:=pg_get_functiondef(item.funcao);
        if (length(definicao)-length(replace(definicao,item.antes,''))) <> length(item.antes) then
            raise exception 'Confira a função % antes de aplicar a progressão de defesa.',item.funcao;
        end if;
        execute replace(definicao,item.antes,item.depois);
    end loop;
end;
$migracao$;

-- The existing iron shields and patrol swords share the defense counter.
update rpg9.cartas
set uso=jsonb_set(uso,'{aparar,progressivo}','true'::jsonb),
    texto=replace(texto,'com F a 0 PA.','com F.'),
    revisao=revisao+1
where codigo in (
    'c-9d45998e-82f7-44e6-9635-37acf9c4e40f','c-c8c36627-836d-4962-8c93-9744750b5aa9','c-b8140549-5643-43d1-baf8-8d52d0b667d6',
    'c-b5db2eb9-0126-4b7a-9f9c-929e1184e493','c-16fb3acc-e501-4fcb-a240-22a7a510423e','c-a07ad175-abf3-44bb-a0ed-9ddb73510f7e'
) and uso ? 'aparar' and uso#>'{aparar,progressivo}' is distinct from 'true'::jsonb;

update rpg9.cartas
set limite_uso='repetir', revisao=revisao+1,
    texto=replace(texto,'Ao usar, gaste 1 PA e role 1dX + F para acerto.',
        'Role 1dX + F para acerto. Ataques da mesma categoria custam 1, 2, 4… PA no turno.')
where codigo in (
    'rpg9-lab01b-espada-receber','rpg9-lab01b-espada-equipar','rpg9-lab01b-espada-usar',
    'rpg9-lab01b-espada-mestre','rpg9-lab01b-espada-comum'
) and limite_uso='livre';
