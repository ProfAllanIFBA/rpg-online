-- The migration must be applied and the 01-B lab must exist. All gameplay rolls back.
begin;

do $teste$
declare
    sala public.salas;
    jogador uuid := gen_random_uuid();
    atacante uuid;
    defensor uuid;
    escudo uuid;
    espada uuid;
    armas uuid[];
    ataque uuid;
    arma uuid;
    turno_atual integer;
    sessao uuid;
    tentativa integer;
    custo integer;
    pa_antes integer;
    defesa jsonb;
    resposta jsonb;
    atributos jsonb := '{"F":2,"A":0,"V":2,"I":0,"P":0,"D":0,"E":0,"C":0,"S":0}';
begin
    select * into strict sala from public.salas where nome='Laboratório 01-B · Maldições' and modo='rpg9';
    update rpg9.mesas m set modo_monte='escolha',turnos_ativos=true,inicio_turnos_cartas=null,
        max_cartas_mao=null,max_equipadas=null where m.sala_id=sala.id;
    update public.salas s set turno_usuario=null,dado_modo='livre' where s.id=sala.id;
    select m.turno,m.sessao_ativa_id into turno_atual,sessao from rpg9.mesa_da_cena(sala.id) m;
    select c.id into strict escudo from rpg9.cartas c where c.sala_id=sala.id and c.nome='Escudo de ferro' and c.uso#>'{aparar,progressivo}'='true';
    select c.id into strict espada from rpg9.cartas c where c.sala_id=sala.id and c.nome='Espada de ronda' and c.uso#>'{aparar,progressivo}'='true';
    select array_agg(c.id order by c.codigo) into armas from rpg9.cartas c where c.sala_id=sala.id
        and c.codigo in ('rpg9-lab01b-espada-comum','rpg9-lab01b-espada-equipar') and c.limite_uso='repetir';
    assert cardinality(armas)=2;

    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    atacante := (public.rpg9_operar(sala.id,'ficha',jsonb_build_object('tipo','npc','nome','Ataque SQL','nivel',1,'atributos',atributos,
        'pa_turno',100))->>'id')::uuid;
    foreach arma in array armas loop
        perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',atacante,'carta_id',arma,'movimento','preparar'));
        perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',atacante,'carta_id',arma,'movimento','empunhar'));
    end loop;

    insert into auth.users(id) values (jogador);
    insert into public.participantes(sala_id,usuario_id,nome) values(sala.id,jogador,'Defesa SQL');
    perform set_config('request.jwt.claim.sub',jogador::text,true);
    defensor := (public.rpg9_operar(sala.id,'ficha',jsonb_build_object('tipo','jogador','nome','Defesa SQL','nivel',1,'atributos',atributos))->>'id')::uuid;
    perform public.rpg9_operar(sala.id,'confirmar_formacao',jsonb_build_object('id',defensor,
        'revisao',(select f.revisao from rpg9.fichas f where f.id=defensor)));
    update rpg9.fichas f set pa=7,pa_turno=7 where f.id=defensor;
    foreach arma in array array[escudo,espada] loop
        insert into rpg9.destinos_carta(sala_id,carta_id,ficha_id) values(sala.id,arma,defensor);
        perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',defensor,'carta_id',arma,'movimento','preparar'));
        if (select coalesce(c.uso->'empunhar','false')='true' from rpg9.cartas c where c.id=arma) then
            perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',defensor,'carta_id',arma,'movimento','empunhar'));
        end if;
    end loop;

    for tentativa in 0..6 loop
        perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
        if tentativa=6 then
            perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',turno_atual));
            turno_atual := turno_atual+1;
        end if;
        arma := armas[1+(tentativa%2)];
        select f.pa into pa_antes from rpg9.fichas f where f.id=atacante;
        perform public.rpg9_operar(sala.id,'usar_cartas',jsonb_build_object(
            'ficha_id',atacante,'revisao',(select f.revisao from rpg9.fichas f where f.id=atacante),'turno',turno_atual,'sessao_id',sessao,
            'acoes',jsonb_build_array(jsonb_build_object('id',arma,'revisao',(select c.revisao from rpg9.cartas c where c.id=arma),
                'rolar',true,'alvo_id',defensor,'atributo_defesa','A'))));
        assert (select f.pa = pa_antes - (1 << (case when tentativa=6 then 0 else tentativa end)) from rpg9.fichas f where f.id=atacante);
        select a.id into strict ataque from rpg9.acoes_cartas a where a.alvejado_id=defensor and a.defesa is null and a.turno=turno_atual
            and a.ficha_id=atacante and a.carta_id=arma and a.situacao='pendente';
        perform set_config('request.jwt.claim.sub',jogador::text,true);
        select f.pa into pa_antes from rpg9.fichas f where f.id=defensor;
        resposta := jsonb_build_object('id',ataque,'sessao_id',sessao,'resposta',case when tentativa=0 then 'rolar' else 'aparar' end,
            'carta_id',case when tentativa%2=0 and tentativa<>6 then espada else escudo end);
        if tentativa=5 then
            begin
                perform public.rpg9_operar(sala.id,'responder_ataque',resposta);
                raise exception 'Era esperado bloquear a defesa de 8 PA.';
            exception when raise_exception then
                if position('PA insuficiente' in sqlerrm)=0 or position('8 PA' in sqlerrm)=0 then raise; end if;
            end;
            assert (select a.defesa is null from rpg9.acoes_cartas a where a.id=ataque);
            assert (select f.pa=pa_antes and (f.usos_categorias_turno->>'defesa')::int=4 from rpg9.fichas f where f.id=defensor);
            perform public.rpg9_operar(sala.id,'responder_ataque',resposta||'{"resposta":"rolar"}'::jsonb);
            assert (select a.defesa->>'modo'='rolar' from rpg9.acoes_cartas a where a.id=ataque);
            assert (select f.pa=pa_antes and (f.usos_categorias_turno->>'defesa')::int=4 from rpg9.fichas f where f.id=defensor);
            continue;
        end if;
        perform public.rpg9_operar(sala.id,'responder_ataque',resposta);
        custo := case when tentativa between 2 and 4 then 1 << (tentativa-2) else 0 end;
        assert (select f.pa=pa_antes-custo from rpg9.fichas f where f.id=defensor);
        select a.defesa into strict defesa from rpg9.acoes_cartas a where a.id=ataque;
        if tentativa=0 then
            assert defesa->>'atributo'='A' and defesa->>'modo'='rolar' and not defesa ? 'carta_id';
            assert (select not f.usos_categorias_turno ? 'defesa' from rpg9.fichas f where f.id=defensor);
        else
            assert defesa->>'carta_id'=resposta->>'carta_id' and defesa->>'modo'='aparar'
                and (defesa->>'d10_acerto')::int between 1 and rpg9.dado_faces();
            assert (select (f.usos_categorias_turno->>'defesa')::int=case when tentativa=6 then 1 else tentativa end
                from rpg9.fichas f where f.id=defensor);
        end if;
    end loop;
end;
$teste$;

rollback;
