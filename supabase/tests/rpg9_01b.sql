-- Run after provisioning the 01-B lab. Every fixture and gameplay action below rolls back.
begin;

create function pg_temp.recusar(sala uuid, acao text, dados jsonb, mensagem text)
returns void language plpgsql as $$
begin
    begin
        perform public.rpg9_operar(sala, acao, dados);
    exception when raise_exception then
        if position(mensagem in sqlerrm)>0 then return; end if;
        raise;
    end;
    raise exception 'Era esperada a recusa de %: %',acao,mensagem;
end $$;

do $teste$
declare
    sala public.salas;
    jogador uuid := gen_random_uuid();
    ficha uuid;
    reserva uuid;
    carta rpg9.cartas;
    item jsonb;
    dados_uso jsonb;
    estado jsonb;
    estoque jsonb;
    casos integer := 0;
    gatilho text;
    movimento text;
    pa_antes int;
    turno int;
    sessao uuid;
    anel rpg9.cartas;
    atributos jsonb := '{"F":2,"A":0,"V":2,"I":0,"P":0,"D":0,"E":0,"C":0,"S":0}';
begin
    select * into strict sala from public.salas where nome='Laboratório 01-B · Maldições' and modo='rpg9';
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    reserva := (public.rpg9_operar(sala.id,'ficha',jsonb_build_object('tipo','npc','nome','Reserva SQL 01-B',
        'nivel',1,'atributos',atributos))->>'id')::uuid;
    select m.turno,m.sessao_ativa_id into strict turno,sessao from rpg9.mesa_da_cena(sala.id) m;
    -- Isolate the test from changes to the lab turn/swap configuration.
    update rpg9.mesas m set modo_monte='escolha',turnos_ativos=true,inicio_turnos_cartas=null where m.sala_id=sala.id;
    update public.salas s set turno_usuario=null,dado_modo='livre' where s.id=sala.id;
    assert not has_table_privilege('authenticated','rpg9.vinculos','UPDATE');
    insert into auth.users(id) values (jogador);
    insert into public.participantes(sala_id,usuario_id,nome) values(sala.id,jogador,'Validação 01-B');
    perform set_config('request.jwt.claim.sub',jogador::text,true);
    ficha := (public.rpg9_operar(sala.id,'ficha',jsonb_build_object('tipo','jogador','nome','Teste 01-B','nivel',1,'atributos',atributos))->>'id')::uuid;
    perform public.rpg9_operar(sala.id,'confirmar_formacao',
        jsonb_build_object('id',ficha,'revisao',(select f.revisao from rpg9.fichas f where f.id=ficha)));

    -- A sala também contém a Espada do torpor, cujo ataque pertence à suíte 02.
    for carta in select c.* from rpg9.cartas c where c.sala_id=sala.id and c.codigo in (
        'rpg9-lab01b-espada-comum','rpg9-lab01b-espada-equipar','rpg9-lab01b-espada-mestre',
        'rpg9-lab01b-espada-receber','rpg9-lab01b-espada-usar') order by c.codigo loop
        casos := casos+1;
        gatilho := carta.uso->>'vinculo_obrigatorio';
        item := jsonb_build_object('ficha_id',ficha,'carta_id',carta.id);
        perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
        if gatilho='usar' then
            -- Test the use-triggered curse on the first attack of a new turn.
            perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',turno));
            turno := turno+1;
            -- Exercise automatic discard and charge cost together with first-use activation.
            update rpg9.cartas c set uso=c.uso||'{"destino":"consumir","custo":{"FM":1}}' where c.id=carta.id;
        end if;
        insert into rpg9.destinos_carta (sala_id,carta_id,ficha_id) values(sala.id,carta.id,ficha);
        perform set_config('request.jwt.claim.sub',jogador::text,true);
        perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"receber"}');
        assert (select v.vinculo_obrigatorio is not distinct from case when gatilho='receber' then gatilho end
            from rpg9.vinculos v where v.ficha_id=ficha and v.carta_id=carta.id);
        if gatilho='mestre' then
            item := item||jsonb_build_object('revisao',(select f.revisao from rpg9.fichas f where f.id=ficha));
            perform pg_temp.recusar(sala.id,'vinculo',item||'{"movimento":"vincular_obrigatorio"}','reservada ao mestre');
            perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
            perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"vincular_obrigatorio"}');
            perform set_config('request.jwt.claim.sub',jogador::text,true);
        end if;
        perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"preparar"}');
        perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"empunhar"}');

        if gatilho='usar' or gatilho is null then
            select f.pa into pa_antes from rpg9.fichas f where f.id=ficha;
            dados_uso := jsonb_build_object('ficha_id',ficha,'revisao',(select f.revisao from rpg9.fichas f where f.id=ficha),
                'turno',turno,'sessao_id',sessao,
                'acoes',jsonb_build_array(jsonb_build_object('id',carta.id,'revisao',carta.revisao,'rolar',true)));
            if gatilho='usar' then
                perform pg_temp.recusar(sala.id,'usar_cartas',jsonb_set(dados_uso,'{acoes,0,revisao}',to_jsonb(carta.revisao-1)),'carta selecionada mudou');
                assert (select v.vinculo_obrigatorio is null from rpg9.vinculos v where v.ficha_id=ficha and v.carta_id=carta.id);
            end if;
            perform public.rpg9_operar(sala.id,'usar_cartas',dados_uso);
            perform pg_temp.recusar(sala.id,'usar_cartas',dados_uso,'ficha mudou');
            assert (select f.pa=pa_antes-1 from rpg9.fichas f where f.id=ficha);
            if gatilho='usar' then
                assert (select (f.forcas#>>'{FM,atual}')::int=1 from rpg9.fichas f where f.id=ficha);
                assert (select v.quantidade=0 and not v.no_monte and not v.descartada and v.empunhada
                    from rpg9.vinculos v where v.ficha_id=ficha and v.carta_id=carta.id);
            end if;
        end if;
        estado := public.estado_da_mesa(sala.id);
        estoque := estado#>array['fichas','0','estoque',carta.id::text];
        assert estoque->>'vinculo_obrigatorio' is not distinct from gatilho;
        assert (estado#>>'{fichas,0,custo_mao}')::int=1;
        if gatilho is not null then
            foreach movimento in array array['desequipar','guardar','descartar','transferir'] loop
                perform pg_temp.recusar(sala.id,'vinculo',item||jsonb_build_object('movimento',movimento,'destino',reserva),'Vínculo obrigatório ativo');
            end loop;
            item := item||jsonb_build_object('revisao',(select f.revisao from rpg9.fichas f where f.id=ficha));
            perform pg_temp.recusar(sala.id,'vinculo',item||'{"movimento":"liberar_vinculo"}','reservada ao mestre');
            perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
            perform pg_temp.recusar(sala.id,'vinculo',item||jsonb_build_object('movimento','transferir','destino',reserva),'Vínculo obrigatório ativo');
            perform pg_temp.recusar(sala.id,'ficha',jsonb_build_object('id',ficha,'revisao',item->'revisao',
                'nome','Teste 01-B','nivel',1,'atributos',atributos,'codigos_cartas',jsonb_build_array(carta.codigo),
                'posicoes_cartas',jsonb_build_object(carta.codigo,'{"zona":"monte"}'::jsonb)),'Vínculo obrigatório ativo');
            perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"liberar_vinculo"}');
            perform pg_temp.recusar(sala.id,'vinculo',item||'{"movimento":"liberar_vinculo"}','ficha mudou');
        end if;
        perform set_config('request.jwt.claim.sub',jogador::text,true);
        assert not (public.estado_da_mesa(sala.id)#>array['fichas','0','estoque',carta.id::text]) ? 'vinculo_obrigatorio';
        perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"desequipar"}');
        if gatilho='equipar' then
            perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"empunhar"}');
            perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"desequipar"}');
        end if;
        perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"guardar"}');
        if gatilho='usar' then
            perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
            perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"quantidade","quantidade":1}');
            perform set_config('request.jwt.claim.sub',jogador::text,true);
        end if;
        perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"preparar"}');
        perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"descartar"}');
        perform pg_temp.recusar(sala.id,'vinculo',item||jsonb_build_object('movimento','transferir','destino',reserva),'Somente o mestre');
        perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
        perform public.rpg9_operar(sala.id,'vinculo',item||jsonb_build_object('movimento','transferir','destino',reserva));
        assert (select v.no_monte and not v.descartada and v.vinculo_obrigatorio is not distinct from case when gatilho='receber' then 'receber' end
            from rpg9.vinculos v where v.ficha_id=reserva and v.carta_id=carta.id);
    end loop;

    assert casos=5;

    -- The canonical ring example retains the equipped stat penalty and protects each exemplar independently.
    select c.* into strict anel from rpg9.cartas c where c.sala_id=sala.id and c.codigo='rpg9-lab01b-anel';
    insert into rpg9.destinos_carta(sala_id,carta_id,ficha_id) values(sala.id,anel.id,ficha);
    item := jsonb_build_object('ficha_id',ficha,'carta_id',anel.id);
    perform set_config('request.jwt.claim.sub',jogador::text,true);
    assert (select delta=0 from rpg9.ajuste_por_efeitos(sala.id,ficha,'C'));
    perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"preparar"}');
    assert (select delta=0 from rpg9.ajuste_por_efeitos(sala.id,ficha,'C'));
    perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"empunhar"}');
    assert (select delta=-1 from rpg9.ajuste_por_efeitos(sala.id,ficha,'C'));
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',reserva,'carta_id',anel.id,'movimento','preparar'));
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',reserva,'carta_id',anel.id,'movimento','empunhar'));
    perform pg_temp.recusar(sala.id,'carta',jsonb_build_object('id',anel.id,'revisao',anel.revisao,'nome',anel.nome,
        'tipo',anel.tipo,'texto',anel.texto,'pa',anel.pa,'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',ficha,'estado','bloqueada'))),
        'Vínculo obrigatório ativo');
    perform public.rpg9_operar(sala.id,'vinculo',item||jsonb_build_object('movimento','liberar_vinculo','revisao',
        (select f.revisao from rpg9.fichas f where f.id=ficha)));
    assert (select v.vinculo_obrigatorio='equipar' from rpg9.vinculos v where v.ficha_id=reserva and v.carta_id=anel.id);
    assert (select delta=-1 from rpg9.ajuste_por_efeitos(sala.id,ficha,'C'));
    perform public.rpg9_operar(sala.id,'vinculo',item||'{"movimento":"desequipar"}');
    assert (select delta=0 from rpg9.ajuste_por_efeitos(sala.id,ficha,'C'));
end;
$teste$;

rollback;
