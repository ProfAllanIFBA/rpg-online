-- Teste de integração pelo fluxo de mesa, com reversão de fichas, efeitos e chat.
begin;
set local plpgsql.check_asserts = on;

create function pg_temp.g(evento text, titulo text, extras jsonb default '{}') returns jsonb
language sql as $$ select jsonb_build_object('evento',evento,'alvo','portador','efeito',
    jsonb_build_object('titulo',titulo,'ajustes','{"modificador":{"D":1}}'::jsonb)) || extras $$;

create function pg_temp.n(sala uuid, titulo text) returns int language sql as $$
    select count(*)::int from rpg9.efeitos e where e.sala_id=$1 and e.titulo=$2
$$;

create function pg_temp.usar(sala uuid, ficha uuid, carta uuid, alvo uuid default null) returns uuid
language plpgsql as $$
declare mesa rpg9.mesas := rpg9.mesa_da_cena(sala); id_acao uuid;
begin
    perform public.rpg9_operar(sala,'usar_cartas',jsonb_build_object('ficha_id',ficha,
        'revisao',(select revisao from rpg9.fichas where id=ficha),'turno',mesa.turno,'sessao_id',mesa.sessao_ativa_id,
        'acoes',jsonb_build_array(jsonb_build_object('id',carta,'revisao',(select revisao from rpg9.cartas where id=carta),
            'rolar',alvo is not null,'alvo_id',alvo,'atributo_defesa','A'))));
    select id into strict id_acao from rpg9.acoes_cartas where ficha_id=ficha and carta_id=carta
        and alvejado_id is not distinct from alvo and turno=mesa.turno and defesa is null
        order by criada_em desc limit 1;
    return id_acao;
end $$;

do $teste$
declare
    sala public.salas;
    mesa rpg9.mesas;
    npc uuid;
    atacante uuid;
    escudo uuid;
    espada uuid;
    modelo uuid;
    habilidade uuid;
    cena uuid;
    teste uuid;
    lote_direcionado uuid := gen_random_uuid();
    acao uuid;
    observador uuid := gen_random_uuid();
    resposta jsonb;
    confirmar jsonb;
    vincular jsonb;
    regras jsonb;
    pa_antes integer;
    fv integer;
    vezes integer;
    face integer;
    etapa integer;
begin
    select s.* into strict sala from public.salas s join rpg9.cartas c on c.sala_id=s.id
        where c.codigo='rpg9-lab03-escudo' and s.modo='rpg9';
    -- Esta suíte usa a mesa principal. O isolamento termina no ROLLBACK.
    update rpg9.cenas aberta set estado='encerrada' where aberta.sala_id=sala.id and aberta.estado='aberta';
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    select id into strict npc from rpg9.fichas where sala_id=sala.id and nome='Personagem Etapa 03';
    select id into strict atacante from rpg9.fichas where sala_id=sala.id and nome='Espadachim';
    select id into strict escudo from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab03-escudo';
    select id into strict espada from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab02-espada';
    insert into auth.users(id) values(observador);
    insert into public.participantes(sala_id,usuario_id,nome) values(sala.id,observador,'Observador SQL 03');
    assert not has_function_privilege('authenticated','rpg9.disparar_gatilhos(uuid,text,text,uuid,uuid,uuid,integer,integer)','execute');
    assert not has_function_privilege('anon','rpg9.disparar_gatilhos(uuid,text,text,uuid,uuid,uuid,integer,integer)','execute');
    begin
        perform rpg9.validar_uso(jsonb_build_object('gatilhos',jsonb_build_array(pg_temp.g('natural','inválido','{"natural":0}'))));
        raise exception 'Face inválida aceita.';
    exception when raise_exception then if sqlerrm not like 'Revise evento%' then raise; end if; end;
    update rpg9.mesas set turnos_ativos=true,inicio_turnos_cartas=null where sala_id=sala.id;
    update rpg9.fichas set pa_turno=32 where id in (atacante,npc);
    update rpg9.vinculos set empunhada=true where (ficha_id,carta_id) in ((atacante,espada),(npc,escudo));

    -- Os ajustes de teste e os valores extremos não saem desta transação.
    update rpg9.cartas set uso=(uso #- '{consequencia,independentes}') || jsonb_build_object('gatilhos',
        jsonb_build_array(pg_temp.g('usar','Uso 03'),pg_temp.g('acertar','Acerto 03'),pg_temp.g('errar','Erro 03')))
        where id=espada;
    update rpg9.cartas set uso=jsonb_set(uso,'{gatilhos}',(uso->'gatilhos')||jsonb_build_array(
        pg_temp.g('equipar','Equipado 03'),pg_temp.g('desequipar','Retirado 03'),
        pg_temp.g('avancar_turno','Turno 03'),pg_temp.g('receber_dano','Ferido 03',
            '{"efeito":{"titulo":"Ferido 03","ajustes":{"imediato":{"FV":-1}}}}'))) where id=escudo;
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',npc,'carta_id',escudo,'movimento','desequipar'));
    for etapa in 1..2 loop
        perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',npc,'carta_id',escudo,'movimento','empunhar'));
    end loop;
    assert pg_temp.n(sala.id,'Equipado 03')=1 and pg_temp.n(sala.id,'Retirado 03')=1;
    assert (select count(*)=1 from rpg9.efeitos_ativos_da_ficha(sala.id,npc) where titulo='Equipado 03');

    -- Duas defesas bem-sucedidas no mesmo turno renovam o efeito. Uma falha,
    -- uma esquiva com A e um ataque dispensado nunca ativam o escudo.
    mesa:=rpg9.mesa_da_cena(sala.id);
    perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',mesa.turno));
    assert pg_temp.n(sala.id,'Turno 03')=1;
    mesa:=rpg9.mesa_da_cena(sala.id);
    vezes:=pg_temp.n(sala.id,'Desequilibrado');
    for etapa in 1..5 loop
        update rpg9.fichas set atuais=atuais||jsonb_build_object('F',case when etapa=3 then -99 else 99 end,'A',99) where id=npc;
        acao:=pg_temp.usar(sala.id,atacante,espada,npc);
        assert pg_temp.n(sala.id,'Uso 03')=etapa;
        resposta:=jsonb_build_object('id',acao,'sessao_id',mesa.sessao_ativa_id,
            'resposta',case when etapa=4 then 'rolar' else 'aparar' end,'carta_id',escudo);
        confirmar:=jsonb_build_object('id',acao,'decisao','aplicar','alvos',jsonb_build_array(npc));
        if etapa=5 then
            perform public.rpg9_operar(sala.id,'resolver_acao',confirmar||'{"decisao":"dispensar"}');
            exit;
        end if;
        if etapa=1 then
            perform set_config('request.jwt.claim.sub',observador::text,true);
            begin
                perform public.rpg9_operar(sala.id,'responder_ataque',resposta);
                raise exception 'Observador defendeu NPC.';
            exception when raise_exception then if sqlerrm not like 'A resposta cabe%' then raise; end if; end;
            perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
        end if;
        select f.pa,(f.forcas#>>'{FV,atual}')::int into pa_antes,fv from rpg9.fichas f where f.id=npc;
        perform public.rpg9_operar(sala.id,'responder_ataque',resposta);
        perform public.rpg9_operar(sala.id,'responder_ataque',resposta);
        assert (select f.pa=pa_antes-(case etapa when 2 then 1 when 3 then 2 else 0 end) from rpg9.fichas f where id=npc);
        assert pg_temp.n(sala.id,'Desequilibrado')=vezes+least(etapa,2);
        if etapa<=2 then
            assert exists(select from public.eventos where eventos.sala=sala.id::text and conteudo like '%Defendeu · Desequilibrado (E%');
            assert (select count(*)=1 from rpg9.efeitos_ativos_da_ficha(sala.id,atacante)
                where titulo='Desequilibrado' and ajustes#>>'{modificador,A}'='-1');
            assert not exists(select from rpg9.efeitos_ativos_da_ficha(sala.id,npc) where titulo='Desequilibrado');
        end if;
        if etapa=3 then
            assert pg_temp.n(sala.id,'Acerto 03')=0 and pg_temp.n(sala.id,'Ferido 03')=0;
            perform public.rpg9_operar(sala.id,'resolver_acao',confirmar);
            perform public.rpg9_operar(sala.id,'resolver_acao',confirmar);
            assert pg_temp.n(sala.id,'Ferido 03')=1 and pg_temp.n(sala.id,'Acerto 03')=1;
            assert (select (f.forcas#>>'{FV,atual}')::int=fv-(a.dados->>'potencia')::int-1
                from rpg9.fichas f join rpg9.acoes_cartas a on a.id=acao where f.id=npc);
        end if;
    end loop;
    assert pg_temp.n(sala.id,'Erro 03')=3 and pg_temp.n(sala.id,'Acerto 03')=1;
    -- Proteção integral deixa o dano efetivo em zero.
    perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',mesa.turno));
    update rpg9.cartas set uso=uso||'{"estrutura":100}' where id=escudo;
    acao:=pg_temp.usar(sala.id,atacante,espada,npc);
    perform public.rpg9_operar(sala.id,'responder_ataque',jsonb_build_object('id',acao,'resposta','receber','sessao_id',mesa.sessao_ativa_id));
    perform public.rpg9_operar(sala.id,'resolver_acao',confirmar||jsonb_build_object('id',acao,'protecao',escudo));
    assert (select dados->>'dano_recebido'='0' from rpg9.acoes_cartas where id=acao);
    assert pg_temp.n(sala.id,'Ferido 03')=1;
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',npc,'carta_id',escudo,'movimento','desequipar'));
    assert not exists(select from rpg9.efeitos_ativos_da_ficha(sala.id,npc) where titulo='Equipado 03');

    -- Uma habilidade vinculada e a carta comum passam pelo mesmo motor.
    perform setseed(0.31); face:=rpg9.rolar_dx(rpg9.dado_faces());
    regras:=jsonb_build_array(pg_temp.g('vincular','Vínculo 03'),pg_temp.g('desvincular','Desvínculo 03'),
        pg_temp.g('natural','Natural 03',jsonb_build_object('natural',face)));
    modelo:=(public.rpg9_operar(sala.id,'estrutura',jsonb_build_object('estrutural','arquetipo','nome','Modelo SQL 03',
        'texto','Modelo temporário.','uso',jsonb_build_object('gatilhos',regras)))->>'id')::uuid;
    habilidade:=(public.rpg9_operar(sala.id,'estrutura',jsonb_build_object('estrutural','habilidade','origem_estrutural',modelo,
        'tipo','Técnica','nome','Habilidade SQL 03','texto','Habilidade temporária.','pa',1,'uso',
        jsonb_build_object('gatilhos',jsonb_build_array(pg_temp.g('usar','Habilidade usada 03')))))->>'id')::uuid;
    vincular:=jsonb_build_object('ficha_id',npc,'raca_id',null,'arquetipo_id',modelo);
    for etapa in 1..2 loop
        perform public.rpg9_operar(sala.id,'vinculo_estrutural',vincular||jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=npc)));
    end loop;
    assert pg_temp.n(sala.id,'Vínculo 03')=1;
    select f.pa into pa_antes from rpg9.fichas f where id=npc;
    perform pg_temp.usar(sala.id,npc,habilidade);
    assert pg_temp.n(sala.id,'Habilidade usada 03')=1 and (select f.pa=pa_antes-1 from rpg9.fichas f where id=npc);
    perform setseed(0.31);
    perform public.rpg9_operar(sala.id,'rolar',jsonb_build_object('ficha_id',npc,'bonus',81));
    assert pg_temp.n(sala.id,'Natural 03')=1;
    perform setseed(0.31); perform public.rpg9_operar(sala.id,'rolar','{}');
    assert pg_temp.n(sala.id,'Natural 03')=1;
    perform public.rpg9_operar(sala.id,'liberar_teste_direcionado',jsonb_build_object('lote',lote_direcionado,'fichas',jsonb_build_array(npc),
        'teste','{"titulo":"Resistência SQL 03","nd":1,"atributo":"V"}'::jsonb,'sessao_id',mesa.sessao_ativa_id));
    select id into strict teste from rpg9.testes_direcionados t where t.sala_id=sala.id and t.lote=lote_direcionado;
    perform setseed(0.31);
    for etapa in 1..2 loop
        perform public.rpg9_operar(sala.id,'rolar_teste_direcionado',jsonb_build_object('id',teste,'sessao_id',mesa.sessao_ativa_id));
    end loop;
    assert pg_temp.n(sala.id,'Natural 03')=2;
    teste:=(public.rpg9_operar(sala.id,'criar_teste',jsonb_build_object('modo','disputa','jogadores',jsonb_build_array(observador),
        'npc_id',npc,'atributo_npc','F','bonus_npc',0))->>'id')::uuid;
    perform setseed(0.31);
    perform public.rpg9_operar(sala.id,'rolar_npc',jsonb_build_object('teste_id',teste,'etapa',(select t.etapa from rpg9.testes t where t.id=teste),
        'atributo','F','bonus',0));
    assert pg_temp.n(sala.id,'Natural 03')=3;
    perform public.rpg9_operar(sala.id,'vinculo_estrutural',vincular||jsonb_build_object('arquetipo_id',null,'revisao',(select revisao from rpg9.fichas where id=npc)));
    assert pg_temp.n(sala.id,'Desvínculo 03')=1 and not exists(select from rpg9.efeitos_ativos_da_ficha(sala.id,npc) where titulo='Vínculo 03');
    perform setseed(0.31);
    perform public.rpg9_operar(sala.id,'rolar',jsonb_build_object('ficha_id',npc));
    assert pg_temp.n(sala.id,'Natural 03')=3;
    -- O turno principal não alcança quem está em outra cena aberta.
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',npc,'carta_id',escudo,'movimento','empunhar'));
    cena:=(public.rpg9_operar(sala.id,'criar_cena',jsonb_build_object('nome','Cena SQL 03','estado','aberta','fichas',jsonb_build_array(npc)))->>'id')::uuid;
    vezes:=pg_temp.n(sala.id,'Turno 03');
    mesa:=rpg9.mesa_da_cena(sala.id);
    perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',mesa.turno));
    assert pg_temp.n(sala.id,'Turno 03')=vezes;
    perform rpg9.pedido_na_cena(sala.id,cena,'rpg9_operar',jsonb_build_object('p_acao','avancar','p_dados',
        jsonb_build_object('turno',(select turno from rpg9.cenas where id=cena))));
    assert pg_temp.n(sala.id,'Turno 03')=vezes+1 and exists(
        select from rpg9.efeitos where sala_id=sala.id and cena_id=cena and titulo='Turno 03');
end $teste$;
rollback;
