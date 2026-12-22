-- Execute após a migração ou na mesma transação de validação, com o piloto disponível.
begin;
set local plpgsql.check_asserts=on;

create function pg_temp.pedido(sala uuid, ficha uuid, carta uuid) returns jsonb
language sql as $$
    select jsonb_build_object('ficha_id',f.id,'revisao',f.revisao,'turno',m.turno,'sessao_id',m.sessao_ativa_id,
        'acoes',jsonb_build_array(jsonb_build_object('id',c.id,'revisao',c.revisao,'rolar',false)))
    from rpg9.fichas f join rpg9.cartas c on c.sala_id=f.sala_id
    cross join rpg9.mesa_da_cena(sala) m where f.id=ficha and c.id=carta
$$;

create function pg_temp.recusar(sala uuid, operacao text, dados jsonb, motivo text) returns void
language plpgsql as $$
begin
    perform public.rpg9_operar(sala,operacao,dados);
    raise exception 'O servidor aceitou a operação restrita %.',operacao;
exception when raise_exception then
    if position(motivo in sqlerrm)=0 then raise; end if;
end $$;

do $teste$
declare
    sala public.salas;
    mestre uuid;
    jogador uuid:=gen_random_uuid();
    npc uuid;
    ficha_jogador uuid;
    magia uuid;
    tecnica uuid;
    arquetipo uuid;
    silencio uuid:=gen_random_uuid();
    paralisia uuid:=gen_random_uuid();
    bonus_pa uuid:=gen_random_uuid();
    atraso uuid;
    espadachim uuid;
    espada uuid;
    ataque uuid;
    pedido jsonb;
    mover jsonb;
    descanso jsonb;
    estado jsonb;
    turno_inicial integer;
    pa integer;
    fv integer;
begin
    select * into strict sala from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    mestre:=sala.mestre_id;
    perform set_config('request.jwt.claim.sub',mestre::text,true);
    select id,arquetipo_id into strict npc,arquetipo from rpg9.fichas where sala_id=sala.id and nome='Personagem Etapa 04';
    select id into strict magia from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab04-centelha';
    select id into strict tecnica from rpg9.cartas where sala_id=sala.id and origem_estrutural=arquetipo;
    select m.turno into turno_inicial from rpg9.mesas m where m.sala_id=sala.id;
    update rpg9.mesas set turnos_ativos=true where sala_id=sala.id;
    update rpg9.fichas set pa=2,pa_turno=2,forcas=jsonb_set(forcas,'{FV,atual}','4') where id=npc;
    assert not has_table_privilege('authenticated','rpg9.excecoes_condicao','insert');
    assert not has_function_privilege('anon','rpg9.autorizar_excecao(public.salas,jsonb)','execute');
    assert not has_function_privilege('authenticated','rpg9.conferir_condicao(uuid,uuid,text,rpg9.cartas,boolean)','execute');
    perform pg_temp.recusar(sala.id,'efeito',jsonb_build_object('titulo','Inválido','alvos',jsonb_build_array(npc),
        'restricoes','{"acoes":["inexistente"]}'::jsonb),'Selecione cartas, categorias ou ações válidas');

    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',silencio,'titulo','Silêncio SQL','alvos',jsonb_build_array(npc),
        'restricoes','{"categorias":["magia"]}'::jsonb));
    perform pg_temp.recusar(sala.id,'usar_cartas',pg_temp.pedido(sala.id,npc,magia),'Bloqueado por Silêncio SQL');
    perform public.rpg9_operar(sala.id,'usar_cartas',pg_temp.pedido(sala.id,npc,tecnica));
    assert (select f.pa=1 and f.arquetipo_id=arquetipo from rpg9.fichas f where id=npc);
    estado:=public.rpg9_estado(sala.id);
    assert exists(select from jsonb_array_elements(estado->'fichas') f where f->>'id'=npc::text
        and f->'restricoes_ativas' @> '[{"titulo":"Silêncio SQL","regra":{"categorias":["magia"]}}]');

    pedido:=jsonb_build_object('ficha_id',npc,'acao','usar','carta_id',magia,'turno',turno_inicial,'sessao_id',rpg9.sessao_ativa(sala.id));
    insert into auth.users(id) values(jogador);
    insert into public.participantes(sala_id,usuario_id,nome) values(sala.id,jogador,'Jogador SQL Etapa 04');
    perform set_config('request.jwt.claim.sub',jogador::text,true);
    perform pg_temp.recusar(sala.id,'autorizar_excecao',pedido,'reservada ao mestre');
    ficha_jogador:=(public.rpg9_operar(sala.id,'ficha',jsonb_build_object('tipo','jogador','nome','Jogador SQL Etapa 04','nivel',1,
        'atributos','{"F":0,"A":0,"V":0,"I":0,"P":0,"D":0,"E":0,"C":0,"S":0}'::jsonb))->>'id')::uuid;
    update rpg9.fichas set formacao_confirmada=true,forcas=jsonb_set(forcas,'{FV,atual}','1') where id=ficha_jogador;
    estado:=public.rpg9_estado(sala.id);
    assert not exists(select from jsonb_array_elements(estado->'fichas') f where f->>'id'=npc::text);
    perform set_config('request.jwt.claim.sub',mestre::text,true);
    perform public.rpg9_operar(sala.id,'autorizar_excecao',pedido);
    perform public.rpg9_operar(sala.id,'usar_cartas',pg_temp.pedido(sala.id,npc,magia));
    assert (select f.pa=0 from rpg9.fichas f where id=npc);
    perform pg_temp.recusar(sala.id,'usar_cartas',pg_temp.pedido(sala.id,npc,magia),'Bloqueado por Silêncio SQL');
    perform public.rpg9_operar(sala.id,'encerrar_efeito',jsonb_build_object('id',silencio));

    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',paralisia,'titulo','Paralisia SQL','duracao',1,
        'alvos',jsonb_build_array(npc,ficha_jogador),'restricoes','{"movimento":true,"recuperacao":true,"acoes":["defender"],"pa":-1}'::jsonb
            || jsonb_build_object('cartas',jsonb_build_array(tecnica))));
    mover:=jsonb_build_object('id',npc,'x',3400,'y',5200);
    begin
        perform public.rpg9_alterar_cena(sala.id,'mover',mover);
        raise exception 'Movimento restrito permitido.';
    exception when raise_exception then if sqlerrm not like '%Paralisia SQL%' then raise; end if; end;
    assert exists(select from jsonb_array_elements(public.rpg9_cena(sala.id)->'pinos') p
        where p->>'id'=npc::text and p->'movel'='false' and p->>'motivo_movimento' like '%Paralisia SQL%');
    perform public.rpg9_operar(sala.id,'autorizar_excecao',jsonb_build_object('ficha_id',npc,'acao','movimento',
        'turno',turno_inicial,'sessao_id',rpg9.sessao_ativa(sala.id)));
    perform public.rpg9_alterar_cena(sala.id,'mover',mover);
    assert exists(select from rpg9.pinos where ficha_id=npc and x=3400 and y=5200);
    assert not exists(select from rpg9.excecoes_ativas(sala.id,npc) where acao='movimento');

    perform pg_temp.recusar(sala.id,'usar_cartas',pg_temp.pedido(sala.id,npc,tecnica),'Bloqueado por Paralisia SQL');
    assert (select f.arquetipo_id=arquetipo from rpg9.fichas f where id=npc);
    update rpg9.fichas set pa=1 where id=npc;
    perform pg_temp.recusar(sala.id,'usar_cartas',pg_temp.pedido(sala.id,npc,magia),'PA');
    pedido:=jsonb_build_object('ficha_id',npc,'acao','usar','carta_id',tecnica,'turno',turno_inicial,'sessao_id',rpg9.sessao_ativa(sala.id));
    perform public.rpg9_operar(sala.id,'autorizar_excecao',pedido);
    perform pg_temp.recusar(sala.id,'usar_cartas',pg_temp.pedido(sala.id,npc,tecnica),'PA');
    assert exists(select from rpg9.excecoes_ativas(sala.id,npc) where acao='usar' and carta_id=tecnica);
    assert public.rpg9_operar(sala.id,'rolar',jsonb_build_object('ficha_id',npc))->'evento' is not null;

    select id into strict espadachim from rpg9.fichas where sala_id=sala.id and nome='Espadachim';
    select id into strict espada from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab02-espada';
    update rpg9.fichas set pa=20 where id=espadachim;
    pedido:=jsonb_set(pg_temp.pedido(sala.id,espadachim,espada),'{acoes,0}',
        pg_temp.pedido(sala.id,espadachim,espada)#>'{acoes,0}'
            ||jsonb_build_object('rolar',true,'alvo_id',npc,'atributo_defesa','A'));
    perform public.rpg9_operar(sala.id,'usar_cartas',pedido);
    select id into strict ataque from rpg9.acoes_cartas a where a.ficha_id=espadachim and a.alvejado_id=npc and a.situacao='pendente';
    pedido:=jsonb_build_object('id',ataque,'sessao_id',rpg9.sessao_ativa(sala.id),'resposta','rolar');
    perform pg_temp.recusar(sala.id,'responder_ataque',pedido,'Bloqueado por Paralisia SQL');
    perform public.rpg9_operar(sala.id,'responder_ataque',pedido||'{"resposta":"assumir"}'::jsonb);
    perform public.rpg9_operar(sala.id,'resolver_acao',jsonb_build_object('id',ataque,'decisao','dispensar'));

    fv:=(select (forcas->'FV'->>'atual')::int from rpg9.fichas where id=npc);
    descanso:=jsonb_build_object('id',gen_random_uuid(),'ficha_id',npc,'reserva','FV','pontos',2);
    perform pg_temp.recusar(sala.id,'descanso',descanso,'Bloqueado por Paralisia SQL');
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('titulo','Cura SQL','alvos',jsonb_build_array(npc),'ajustes','{"imediato":{"FV":2}}'::jsonb));
    assert (select (forcas->'FV'->>'atual')::int=fv from rpg9.fichas where id=npc);
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('titulo','Dano SQL','alvos',jsonb_build_array(npc),'ajustes','{"imediato":{"FV":-2}}'::jsonb));
    assert (select (forcas->'FV'->>'atual')::int=fv-2 from rpg9.fichas where id=npc);
    perform set_config('request.jwt.claim.sub',jogador::text,true);
    select jsonb_build_object('id',f.id,'tipo',f.tipo,'nome',f.nome,'nivel',f.nivel,
        'revisao',f.revisao,'atributos',f.atributos,'atuais',f.atuais)||'{"forcas":{"FV":{"atual":2},"FM":{"atual":2},"FE":{"atual":2}}}' into estado from rpg9.fichas f where id=ficha_jogador;
    perform pg_temp.recusar(sala.id,'ficha',estado,'Recuperação bloqueada');
    perform set_config('request.jwt.claim.sub',mestre::text,true);
    perform public.rpg9_operar(sala.id,'autorizar_excecao',jsonb_build_object('ficha_id',npc,'acao','recuperacao',
        'turno',turno_inicial,'sessao_id',rpg9.sessao_ativa(sala.id)));
    perform public.rpg9_operar(sala.id,'descanso',descanso);
    assert (select (forcas->'FV'->>'atual')::int=fv from rpg9.fichas where id=npc);

    perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',turno_inicial));
    assert not exists(select from rpg9.efeitos_ativos_da_ficha(sala.id,npc) where id=paralisia);
    assert not exists(select from rpg9.excecoes_ativas(sala.id,npc));
    perform public.rpg9_operar(sala.id,'usar_cartas',pg_temp.pedido(sala.id,npc,tecnica));
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',bonus_pa,'titulo','Aceleração SQL','alvos',jsonb_build_array(npc),
        'restricoes','{"pa":2}'::jsonb));
    for pa in 1..3 loop
        perform public.rpg9_operar(sala.id,'usar_cartas',pg_temp.pedido(sala.id,npc,magia));
    end loop;
    assert (select f.pa=-2 from rpg9.fichas f where id=npc);
    perform pg_temp.recusar(sala.id,'usar_cartas',pg_temp.pedido(sala.id,npc,magia),'PA');
    perform public.rpg9_operar(sala.id,'encerrar_efeito',jsonb_build_object('id',bonus_pa));

    -- O gatilho usa o mesmo ciclo de vida e pode restringir a jogada seguinte.
    update rpg9.cartas set uso=rpg9.validar_uso('{"gatilhos":[{"evento":"usar","alvo":"portador",
        "efeito":{"titulo":"Selado SQL","duracao":1,"restricoes":{"categorias":["magia"]}}}]}') where id=magia;
    perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',turno_inicial+1));
    perform public.rpg9_operar(sala.id,'usar_cartas',pg_temp.pedido(sala.id,npc,magia));
    perform pg_temp.recusar(sala.id,'usar_cartas',pg_temp.pedido(sala.id,npc,magia),'Bloqueado por Selado SQL');
    update rpg9.cartas set uso=rpg9.validar_uso('{"consequencia":{"independentes":[{"alvo":"usuario",
        "efeito":{"titulo":"Sem cura SQL","duracao":2,"restricoes":{"recuperacao":true}}}]}}') where id=magia;
    perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',turno_inicial+2));
    perform public.rpg9_operar(sala.id,'usar_cartas',pg_temp.pedido(sala.id,npc,magia));
    select a.id into strict atraso from rpg9.acoes_cartas a where a.ficha_id=npc and a.carta_id=magia and a.turno=turno_inicial+3 and a.situacao='pendente';
    perform public.rpg9_operar(sala.id,'resolver_acao',jsonb_build_object('id',atraso,'decisao','aplicar','alvos','[]'::jsonb));
    assert exists(select from rpg9.efeitos_ativos_da_ficha(sala.id,npc) where titulo='Sem cura SQL');

    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('titulo','Regeneração SQL','alvos',jsonb_build_array(npc),'ajustes','{"por_turno":{"FV":2}}'::jsonb));
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('titulo','Veneno SQL','alvos',jsonb_build_array(npc),'ajustes','{"por_turno":{"FV":-1}}'::jsonb));
    perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',turno_inicial+3));
    assert (select (forcas->'FV'->>'atual')::int=fv-1 from rpg9.fichas where id=npc);
    perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',turno_inicial+4));
    assert (select (forcas->'FV'->>'atual')::int=fv from rpg9.fichas where id=npc);
end $teste$;
select 'Etapa 04 validada' as resultado;
rollback;
