-- Executar no Laboratório provisionado. Por padrão, tudo é revertido.
-- Para instalar o piloto uma vez, trocar rollback por commit e definir
-- set local rpg9.registrar_10='sim' logo após begin.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.npc10(s uuid, cena uuid, acao text, dados jsonb) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,cena,'rpg9_operar',jsonb_build_object('p_acao',acao,'p_dados',dados))
$$;
create function pg_temp.recusa10(s uuid, cena uuid, acao text, dados jsonb, motivo text) returns void language plpgsql as $$
begin
    begin perform pg_temp.npc10(s,cena,acao,dados);
    exception when raise_exception then
        if strpos(lower(sqlerrm),lower(motivo))=0 then raise; end if;
        return;
    end;
    raise exception 'Não houve a recusa esperada: % (%)',acao,motivo;
end $$;
create function pg_temp.escolha10(sug jsonb, carta uuid, alvo uuid default null) returns jsonb language sql as $$
    select (sug->'contexto') || jsonb_build_object('contexto',sug->'contexto','carta_id',carta,'pa',o->'pa',
        'revisao_carta',o->'revisao','alvo_id',alvo,'revisao_alvo',(select a->'revisao' from jsonb_array_elements(o->'alvos') a
            where a->>'id'=alvo::text))
    from jsonb_array_elements(sug->'opcoes') o where o->>'carta_id'=carta::text
$$;

do $teste$
declare
    s public.salas;
    convidado rpg9.fichas;
    npc uuid; rival uuid; cena uuid;
    postura rpg9.cartas; golpe rpg9.cartas; item uuid;
    ficha jsonb:='{"tipo":"npc","nivel":1,"pa_turno":6,"atributos":{"F":2,"A":2,"V":2,"I":2,"P":2,"D":2,"E":2,"C":2,"S":2}}';
    regras jsonb; perfil jsonb; dados jsonb; sug jsonb; inicial jsonb; pedido jsonb;
    defesa jsonb; acao rpg9.acoes_cartas; limiar int; saldo int;
    faces int; e record; bloqueio uuid:=gen_random_uuid();
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    perform pg_advisory_xact_lock(hashtextextended(s.id::text,704));
    if current_setting('rpg9.registrar_10',true)='sim' and exists(select from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 10') then
        raise exception 'O piloto já existe.';
    end if;
    select * into strict convidado from rpg9.fichas where sala_id=s.id and nome='Allan1' and tipo='jogador';
    -- Somente a regressão reversível retira o convidado de outra cena aberta.
    if current_setting('rpg9.registrar_10',true) is distinct from 'sim' then
        update rpg9.elenco membro set participa=false,visivel=false from rpg9.cenas aberta
        where aberta.id=membro.cena_id and aberta.sala_id=s.id and aberta.estado='aberta'
            and membro.ficha_id=convidado.id and membro.participa;
    end if;
    select * into strict postura from rpg9.cartas where sala_id=s.id and codigo='rpg9-lab04-postura';
    select * into strict golpe from rpg9.cartas where sala_id=s.id and basica and nome='Golpe desarmado (soco ou chute)';
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    npc:=(public.rpg9_operar(s.id,'ficha',ficha||'{"nome":"Personagem Etapa 10"}')->>'id')::uuid;
    rival:=(public.rpg9_operar(s.id,'ficha',ficha||'{"nome":"Adversário de treino · Etapa 10"}')->>'id')::uuid;
    perform public.rpg9_operar(s.id,'vinculo_estrutural',jsonb_build_object('ficha_id',npc,'revisao',(select revisao from rpg9.fichas where id=npc),
        'raca_id',null,'arquetipo_id',postura.origem_estrutural));
    item:=(public.rpg9_operar(s.id,'carta',jsonb_build_object('nome','Sinal de retirada · Etapa 10','tipo','Item','pa',1,
        'texto','Acene com a bandeira equipada para sinalizar a retirada. Custa 1 PA.',
        'uso','{"nivel_minimo":9,"empunhar":true,"local_equipamento":{"espaco":"maos","ocupa":1}}'::jsonb,
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',npc,'estado','disponivel'))))->>'id')::uuid;
    perform public.rpg9_operar(s.id,'vinculo',jsonb_build_object('ficha_id',npc,'carta_id',item,'movimento','preparar'));
    cena:=(public.rpg9_operar(s.id,'criar_cena',jsonb_build_object('nome','Etapa 10 · Sugestões de NPCs','estado','aberta',
        'fichas',jsonb_build_array(npc,rival,convidado.id)))->>'id')::uuid;
    dados:=jsonb_build_object('cena_id',cena,'sessao_id',rpg9.sessao_ativa(s.id),'ficha_id',npc);
    select (forcas#>>'{FV,atual}')::int, f.pa into strict limiar,saldo from rpg9.fichas f where id=npc;
    regras:=jsonb_build_array(jsonb_build_object('carta_id',postura.id,'reserva','FV','comparacao','abaixo','limiar',limiar),
        jsonb_build_object('carta_id',golpe.id),jsonb_build_object('carta_id',item));
    perfil:=dados||jsonb_build_object('ativo',true,'defesa',true,'regras',regras);
    perform pg_temp.npc10(s.id,cena,'configurar_npc',perfil||jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=npc)));
    inicial:=pg_temp.npc10(s.id,cena,'sugerir_npc',dados);
    assert jsonb_array_length(inicial->'opcoes')=1 and inicial#>>'{opcoes,0,carta_id}'=golpe.id::text, inicial::text;
    pedido:=pg_temp.escolha10(inicial,golpe.id,rival);
    perform rpg9.alterar_atuais(s.id,npc,'{"FV":-1}');
    perform pg_temp.recusa10(s.id,cena,'confirmar_npc',pedido,'sugestão mudou');
    perform pg_temp.npc10(s.id,cena,'vinculo',jsonb_build_object('ficha_id',npc,'carta_id',item,'movimento','empunhar'));
    sug:=pg_temp.npc10(s.id,cena,'sugerir_npc',dados);
    assert sug#>>'{opcoes,0,carta_id}'=postura.id::text and jsonb_array_length(sug->'opcoes')=3,sug::text;
    assert not exists(select from rpg9.acoes_cartas where ficha_id=npc);
    assert (select f.pa=saldo from rpg9.fichas f where f.id=npc);
    perform rpg9.publicar_tempo(s.id,cena,format('Personagem Etapa 10 · FV caiu de %s para %s. Regra: FV abaixo de %s. Sugestão: Postura de treino (habilidade do Iniciado de treino), 1 PA. Aguardando o mestre.',limiar,limiar-1,limiar));
    pedido:=pg_temp.escolha10(sug,postura.id);
    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    set local role authenticated;
    perform pg_temp.recusa10(s.id,cena,'sugerir_npc',dados,'mestre');
    perform pg_temp.recusa10(s.id,cena,'confirmar_npc',pedido,'mestre');
    perform pg_temp.recusa10(s.id,cena,'configurar_npc',perfil,'mestre');
    assert not has_table_privilege('authenticated','rpg9.comportamentos_npc','SELECT');
    reset role;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    -- A autorização vale por um uso. Consultar a mesma opção duas vezes não a gasta.
    perform pg_temp.npc10(s.id,cena,'efeito',jsonb_build_object('id',bloqueio,'titulo','Restrição de treino','duracao',1,
        'alvos',jsonb_build_array(npc),'restricoes',jsonb_build_object('cartas',jsonb_build_array(postura.id))));
    sug:=pg_temp.npc10(s.id,cena,'sugerir_npc',dados);
    assert not exists(select from jsonb_array_elements(sug->'opcoes') o where o->>'carta_id'=postura.id::text);
    perform pg_temp.npc10(s.id,cena,'autorizar_excecao',dados||jsonb_build_object('acao','usar','carta_id',postura.id,'turno',sug#>'{contexto,turno}'));
    sug:=pg_temp.npc10(s.id,cena,'sugerir_npc',dados);
    assert sug#>>'{opcoes,0,carta_id}'=postura.id::text;
    sug:=pg_temp.npc10(s.id,cena,'sugerir_npc',dados);
    pedido:=pg_temp.escolha10(sug,postura.id);
    assert pedido is not null;
    perform pg_temp.npc10(s.id,cena,'confirmar_npc',pedido);
    perform pg_temp.recusa10(s.id,cena,'confirmar_npc',pedido,'sugestão mudou');
    assert (select count(*)=1 from rpg9.acoes_cartas where ficha_id=npc);
    assert (select f.pa=saldo-1 from rpg9.fichas f where f.id=npc);
    perform pg_temp.npc10(s.id,cena,'encerrar_efeito',jsonb_build_object('id',bloqueio));
    -- Troca por uma carta comum com nível mínimo 9, embora o NPC esteja no nível 1.
    sug:=pg_temp.npc10(s.id,cena,'sugerir_npc',dados);
    perform pg_temp.npc10(s.id,cena,'confirmar_npc',pg_temp.escolha10(sug,item));

    sug:=pg_temp.npc10(s.id,cena,'sugerir_npc',dados);
    pedido:=pg_temp.escolha10(sug,golpe.id,rival);
    assert (select jsonb_array_length(o->'alvos')=2 and exists(select from jsonb_array_elements(o->'alvos') a where a->>'id'=convidado.id::text)
        from jsonb_array_elements(sug->'opcoes') o where o->>'carta_id'=golpe.id::text);
    perform pg_temp.recusa10(s.id,cena,'confirmar_npc',pedido||jsonb_build_object('alvo_id',npc),'alvo');
    select f.pa into saldo from rpg9.fichas f where f.id=npc;
    update rpg9.fichas set pa=0 where id=npc;
    perform pg_temp.recusa10(s.id,cena,'confirmar_npc',pedido,'PA insuficiente');
    assert (select f.pa=0 from rpg9.fichas f where id=npc) and (select count(*)=2 from rpg9.acoes_cartas where ficha_id=npc);
    update rpg9.fichas set pa=saldo where id=npc;
    -- A mesa usa d7 durante a prova. O valor original é reposto na mesma transação.
    faces:=rpg9.dado_faces(s.id);
    perform public.rpg9_operar(s.id,'regras_dado','{"faces_dado":7}');
    if faces<>7 then perform pg_temp.recusa10(s.id,cena,'confirmar_npc',pedido,'sugestão mudou'); end if;
    sug:=pg_temp.npc10(s.id,cena,'sugerir_npc',dados);
    perform pg_temp.npc10(s.id,cena,'confirmar_npc',pg_temp.escolha10(sug,golpe.id,rival));
    select * into strict acao from rpg9.acoes_cartas where ficha_id=npc and carta_id=golpe.id;
    assert acao.alvejado_id=rival and (acao.dados->>'faces_dado')::int=7;
    sug:=pg_temp.npc10(s.id,cena,'sugerir_npc',dados);
    assert (pg_temp.escolha10(sug,golpe.id,convidado.id)->>'pa')::int=2;
    perform pg_temp.npc10(s.id,cena,'resolver_acao',jsonb_build_object('id',acao.id,'decisao','dispensar'));
    -- O adversário age manualmente. A sugestão de defesa usa o dado registrado no ataque.
    perform pg_temp.npc10(s.id,cena,'usar_cartas',(sug->'contexto')||jsonb_build_object('ficha_id',rival,
        'revisao',(select revisao from rpg9.fichas where id=rival),'acoes',jsonb_build_array(rpg9.acao_do_npc(golpe,npc))));
    select * into strict acao from rpg9.acoes_cartas where ficha_id=rival and carta_id=golpe.id;
    perform public.rpg9_operar(s.id,'regras_dado',jsonb_build_object('faces_dado',faces));
    defesa:=dados||jsonb_build_object('id',acao.id,'turno',sug#>'{contexto,turno}','revisao',(select revisao from rpg9.fichas where id=npc));
    perform pg_temp.npc10(s.id,cena,'configurar_npc',perfil||'{"defesa":false}'||jsonb_build_object('revisao',defesa->'revisao'));
    defesa:=defesa||jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=npc));
    perform pg_temp.recusa10(s.id,cena,'defesa_npc',defesa,'defesa mudou');
    assert (select a.defesa is null from rpg9.acoes_cartas a where id=acao.id);
    perform pg_temp.npc10(s.id,cena,'configurar_npc',perfil||jsonb_build_object('revisao',defesa->'revisao'));
    defesa:=defesa||jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=npc));
    perform pg_temp.npc10(s.id,cena,'defesa_npc',defesa);
    perform pg_temp.recusa10(s.id,cena,'defesa_npc',defesa,'defesa mudou');
    assert (select a.defesa->>'modo'='rolar' and (a.defesa->>'faces_dado')::int=7 from rpg9.acoes_cartas a where id=acao.id);
    if (select situacao='pendente' from rpg9.acoes_cartas where id=acao.id) then
        perform pg_temp.npc10(s.id,cena,'resolver_acao',jsonb_build_object('id',acao.id,'decisao','dispensar'));
    end if;
    for e in select unnest(array['FM','FE']) reserva loop
            perform pg_temp.npc10(s.id,cena,'configurar_npc',perfil||jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=npc),
                'regras',jsonb_build_array(jsonb_build_object('carta_id',postura.id,'reserva',e.reserva,'comparacao','acima','limiar',0))));
            assert jsonb_array_length(pg_temp.npc10(s.id,cena,'sugerir_npc',dados)->'opcoes')=1;
    end loop;
    perform pg_temp.npc10(s.id,cena,'configurar_npc',perfil||'{"ativo":false}'||jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=npc)));
    perform pg_temp.recusa10(s.id,cena,'sugerir_npc',dados,'desativado');
    perform pg_temp.recusa10(s.id,cena,'confirmar_npc',pedido,'desativado');
    assert pg_temp.npc10(s.id,cena,'rolar',jsonb_build_object('ficha_id',npc))->'evento' is not null;
    -- Mesmo desativado, o mestre usa a habilidade pelo caminho manual.
    perform pg_temp.npc10(s.id,cena,'usar_cartas',(sug->'contexto')||jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=npc),
        'acoes',jsonb_build_array(rpg9.acao_do_npc(postura,null))));
    perform pg_temp.npc10(s.id,cena,'configurar_npc',perfil||jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=npc)));
    -- Um vínculo removido depois do cadastro não impede desativar o comportamento.
    perform pg_temp.npc10(s.id,cena,'vinculo_estrutural',dados||jsonb_build_object('raca_id',null,'arquetipo_id',null,
        'revisao',(select revisao from rpg9.fichas where id=npc)));
    assert pg_temp.escolha10(pg_temp.npc10(s.id,cena,'sugerir_npc',dados),postura.id) is null;
    perform pg_temp.npc10(s.id,cena,'configurar_npc',perfil||'{"ativo":false}'||jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=npc)));
    perform pg_temp.npc10(s.id,cena,'vinculo_estrutural',dados||jsonb_build_object('raca_id',null,'arquetipo_id',postura.origem_estrutural,
        'revisao',(select revisao from rpg9.fichas where id=npc)));
    perform pg_temp.npc10(s.id,cena,'configurar_npc',perfil||jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=npc)));
    perform rpg9.publicar_tempo(s.id,cena,'Etapa 10 · Mestre confirmou Postura de treino e substituiu sugestões por Sinal de retirada e Golpe desarmado. O golpe aceitou o adversário como alvo. A reação opcional conservou o d7 original. Sem PA, com sugestão antiga e no reenvio, o servidor preservou o saldo e a contagem de ações. A conta convidada não pôde comandar o NPC.');
    perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',cena,'nome','Etapa 10 · Sugestões de NPCs','estado','encerrada',
        'revisao',(select revisao from rpg9.cenas where id=cena),'fichas',jsonb_build_array(npc,rival,convidado.id)));
    perform rpg9.publicar_tempo(s.id,rpg9.sessao_ativa(s.id),format('Etapa 10 · Personagem Etapa 10: FV %s → %s, abaixo de %s. Postura de treino sugerida e confirmada por 1 PA. Na aba Cena, escolha o NPC em Comportamento de NPCs. Histórico completo na cena “Etapa 10 · Sugestões de NPCs”.',limiar,limiar-1,limiar));
end $teste$;
rollback;
