-- Provision only the 01-B lab. Safe to rerun once the lab exists.
do $laboratorio$
declare
    dono uuid;
    sala uuid;
    titular uuid;
    reserva uuid;
    carta uuid;
    exemplo record;
    atributos jsonb := '{"F":2,"A":0,"V":2,"I":0,"P":0,"D":0,"E":0,"C":0,"S":0}';
begin
    if exists(select from public.salas where nome='Laboratório 01-B · Maldições' and modo='rpg9') then return; end if;
    select a.dono into strict dono from rpg9.administracao a where a.dono is not null;
    perform set_config('request.jwt.claim.sub',dono::text,true);
    perform set_config('request.jwt.claims',jsonb_build_object('sub',dono,'role','authenticated','is_anonymous',false)::text,true);
    sala := (public.mesa_criar_sala('rpg9','Laboratório 01-B · Maldições','Mestre',null,gen_random_uuid())->>'id')::uuid;
    titular := (public.rpg9_operar(sala,'ficha',jsonb_build_object('tipo','npc','nome','Portador de teste','nivel',1,'atributos',atributos))->>'id')::uuid;
    reserva := (public.rpg9_operar(sala,'ficha',jsonb_build_object('tipo','npc','nome','Reserva de teste','nivel',1,'atributos',atributos))->>'id')::uuid;

    for exemplo in select * from (values
        ('rpg9-lab01b-espada-receber','Espada amaldiçoada · Ao receber','Arma','receber'),
        ('rpg9-lab01b-espada-equipar','Espada amaldiçoada · Ao equipar','Arma','equipar'),
        ('rpg9-lab01b-espada-usar','Espada amaldiçoada · Ao usar','Arma','usar'),
        ('rpg9-lab01b-espada-mestre','Espada amaldiçoada · Ordem do mestre','Arma','mestre'),
        ('rpg9-lab01b-anel','Anel da Desconfiança','Item','equipar'),
        ('rpg9-lab01b-espada-comum','Espada comum de treino','Arma',null)
    ) as cartas(codigo,nome,tipo,gatilho)
    loop
        carta := (public.rpg9_operar(sala,'carta',jsonb_build_object(
            'codigo',exemplo.codigo,'nome',exemplo.nome,'tipo',exemplo.tipo,'pa',case when exemplo.tipo='Arma' then 1 else 0 end,
            'limite_uso',case when exemplo.tipo='Arma' then 'repetir' else 'livre' end,'texto',case when exemplo.tipo='Arma'
                then 'Equipar na Mão. Role 1dX + F para acerto. Ataques da mesma categoria custam 1, 2, 4… PA no turno. O dano é 1, 2 ou 3 FV, respectivamente nas faixas I, II ou III do dX de dano, quando o mestre confirmar o acerto.'
                else 'Equipar na Mão aplica −1 C enquanto o anel estiver equipado.' end,
            'rolar_acerto',exemplo.tipo='Arma','atributo_acerto',case when exemplo.tipo='Arma' then 'F' end,
            'faixas',case when exemplo.tipo='Arma' then array[1,2,3] end,
            'uso',jsonb_strip_nulls(jsonb_build_object('empunhar',true,'vinculo_obrigatorio',exemplo.gatilho,
                'consequencia',case when exemplo.tipo='Arma' then '{"reserva_dano":"FV"}'::jsonb end)),
            'efeito_equipado',case when exemplo.tipo='Item' then '{"C":-1}'::jsonb else '{}'::jsonb end,
            'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',titular,'estado','disponivel'),
                jsonb_build_object('ficha',reserva,'estado','disponivel'))))->>'id')::uuid;
        if exemplo.tipo='Item' then
            perform public.rpg9_operar(sala,'vinculo',jsonb_build_object('ficha_id',reserva,'carta_id',carta,'movimento','preparar'));
            perform public.rpg9_operar(sala,'vinculo',jsonb_build_object('ficha_id',reserva,'carta_id',carta,'movimento','empunhar'));
        end if;
    end loop;
end;
$laboratorio$;
