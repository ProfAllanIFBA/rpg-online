-- Rodar com rollback. Para preparar o NPC uma única vez, SET LOCAL rpg9.piloto17='sim'
-- após BEGIN e COMMIT no final. O piloto não avança o turno nem resolve pendências antigas.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.jogar17(s uuid,c uuid,a text,d jsonb) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;
create function pg_temp.negar17(s uuid,c uuid,a text,d jsonb,motivo text) returns void language plpgsql as $$
begin
    begin perform pg_temp.jogar17(s,c,a,d);
    exception when raise_exception then
        if position(lower(motivo) in lower(sqlerrm))=0 then raise; end if;
        return;
    end;
    raise exception 'Aceitou % indevidamente',a;
end $$;

do $teste$
declare
    s public.salas; c rpg9.cenas; f rpg9.fichas; convidado rpg9.fichas; rival rpg9.fichas;
    h rpg9.cartas; item jsonb; elenco jsonb; pinos jsonb; dados jsonb; local_cena jsonb; resposta jsonb;
    ataque rpg9.acoes_cartas; outra uuid; magia uuid; escudo uuid; golpe uuid; sinal uuid; id_carta uuid;
    teste rpg9.testes_direcionados; estado jsonb; saldo int; tentativa jsonb; original int;
    piloto boolean:=coalesce(current_setting('rpg9.piloto17',true)='sim',false);
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    perform pg_advisory_xact_lock(hashtextextended(s.id::text,704));
    select * into strict c from rpg9.cenas cn where sala_id=s.id and nome='Etapa 12 · Pátio de treino' and cn.estado='aberta';
    select * into strict convidado from rpg9.fichas where sala_id=s.id and nome='Allan1' and tipo='jogador';
    select * into strict rival from rpg9.fichas where sala_id=s.id and nome='Guardião do pátio · Etapa 12';
    select * into strict h from rpg9.cartas where sala_id=s.id and codigo='rpg9-lab04-postura';
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    if piloto and exists(select from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 17') then
        raise exception 'Demonstração já instalada.';
    end if;
    f.id:=(public.rpg9_operar(s.id,'ficha','{"tipo":"npc","nome":"Personagem Etapa 17","nivel":1,"pa_turno":12,
        "atributos":{"F":2,"A":2,"V":2,"I":2,"P":2,"D":2,"E":2,"C":2,"S":2}}')->>'id')::uuid;
    perform public.rpg9_operar(s.id,'vinculo_estrutural',jsonb_build_object('ficha_id',f.id,'raca_id',null,'arquetipo_id',h.origem_estrutural,
        'revisao',(select revisao from rpg9.fichas where id=f.id)));
    for item in select value from jsonb_array_elements('[
        {"nome":"Golpe de treino · 17","tipo":"Técnica","pa":1,"limite_uso":"livre","rolar_acerto":true,"atributo_acerto":"F",
         "texto":"Defesa com A, aparo ou bloqueio. Se atingir, resistir ao desequilíbrio com V contra ND 12.",
         "uso":{"defesa_alvo":"A","aparar":{"atributo":"F","pa":1},"consequencia":{"independentes":[
         {"alvo":"atingidos","resistencia":{"atributo":"V","nd":12},"falha":{"titulo":"Desequilíbrio · 17","duracao":1,"ajustes":{"modificador":{"A":-1}},"publico":true}}]}}},
        {"nome":"Eco arcano · 17","tipo":"Magia","pa":1,"rolar_acerto":true,"atributo_acerto":"I",
         "texto":"Defesa com V, sem aparo ou bloqueio. Confirmada a exposição, resistir com I contra ND 11. Recarga em uma hora.",
         "uso":{"defesa_alvo":"V","respostas":"atributo","recarga":"hora","consequencia":{"resistencia":{"atributo":"I","nd":11,"bonus":0},"texto":"O eco distrai o alvo por um instante."}}},
        {"nome":"Guarda do pátio · 17","tipo":"Proteção","pa":0,"texto":"Bloqueia com F. Primeiro bloqueio gratuito, depois 1, 2, 4 PA.",
         "uso":{"aparar":{"atributo":"F","pa":0,"progressivo":true,"bloqueio":true}}},
        {"nome":"Sinal livre · 17","tipo":"Item","pa":0,"limite_uso":"livre","texto":"Sinalizar sem custo de PA."}
    ]'::jsonb) loop
        id_carta:=(public.rpg9_operar(s.id,'carta',item||jsonb_build_object('fichas_acesso',
            jsonb_build_array(jsonb_build_object('ficha',f.id,'estado','disponivel')) ||
            case when not piloto and item->>'tipo' in ('Magia','Técnica') then
                jsonb_build_array(jsonb_build_object('ficha',rival.id,'estado','disponivel')) else '[]'::jsonb end))->>'id')::uuid;
        perform public.rpg9_operar(s.id,'vinculo',jsonb_build_object('ficha_id',f.id,'carta_id',id_carta,'movimento','preparar'));
        if not piloto and item->>'tipo' in ('Magia','Técnica') then
            perform public.rpg9_operar(s.id,'vinculo',jsonb_build_object('ficha_id',rival.id,'carta_id',id_carta,'movimento','preparar'));
        end if;
        case item->>'tipo' when 'Técnica' then golpe:=id_carta; when 'Magia' then magia:=id_carta;
            when 'Proteção' then escudo:=id_carta; else sinal:=id_carta; end case;
    end loop;
    select jsonb_agg(ficha_id) filter(where participa),jsonb_agg(ficha_id) filter(where visivel)
        into elenco,pinos from rpg9.elenco where cena_id=c.id;
    perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',c.id,'nome',c.nome,'estado','aberta',
        'revisao',c.revisao,'fichas',elenco||jsonb_build_array(f.id)));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_alterar_cena',jsonb_build_object('p_acao','pinos',
        'p_dados',jsonb_build_object('fichas',pinos||jsonb_build_array(f.id))));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover',
        'p_dados',jsonb_build_object('id',f.id,'x',5100,'y',4000)));
    if piloto then return; end if;
    local_cena:=jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id);
    select * into strict f from rpg9.fichas where id=f.id;
    saldo:=f.pa;
    estado:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
    assert (select pa=saldo from rpg9.fichas where id=f.id);
    dados:=local_cena||jsonb_build_object('ficha_id',f.id,'turno',c.turno,'revisao',f.revisao,'acoes',
        jsonb_build_array(jsonb_build_object('id',golpe,'revisao',(select revisao from rpg9.cartas where id=golpe),
        'rolar',true,'atributo_defesa','A','alvo_id',convidado.id)));
    perform pg_temp.negar17(s.id,c.id,'usar_cartas',jsonb_set(dados,'{acoes,0,atributo_defesa}','"V"'),'atributo');
    perform pg_temp.negar17(s.id,c.id,'usar_cartas',jsonb_set(dados,'{acoes,0,alvo_id}',to_jsonb(f.id)),'outro');
    perform pg_temp.jogar17(s.id,c.id,'usar_cartas',dados);
    perform pg_temp.negar17(s.id,c.id,'usar_cartas',dados,'ficha mudou');
    select * into strict ataque from rpg9.acoes_cartas where ficha_id=f.id and carta_id=golpe;
    original:=rpg9.faces_da_acao(ataque);
    dados:=jsonb_set(jsonb_set(dados,'{revisao}',to_jsonb((select revisao from rpg9.fichas where id=f.id))),
        '{acoes,0,alvo_id}',to_jsonb(rival.id));
    perform pg_temp.jogar17(s.id,c.id,'usar_cartas',dados);
    select id into strict outra from rpg9.acoes_cartas where ficha_id=f.id and carta_id=golpe and alvejado_id=rival.id;
    assert outra<>ataque.id and (select pa=saldo-2 from rpg9.fichas where id=f.id);
    resposta:=local_cena||jsonb_build_object('id',ataque.id,'origem','defesa','atributo','V','descricao','Firmo os pés','proposta',1);
    perform public.rpg9_operar(s.id,'regras_dado',jsonb_build_object('faces_dado',case when original=7 then 20 else 7 end));
    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    set local role authenticated;
    perform pg_temp.negar17(s.id,c.id,'avancar',jsonb_build_object('turno',c.turno),'mestre');
    perform pg_temp.negar17(s.id,c.id,'rolar_avulsa',resposta||jsonb_build_object('id',outra),'controla');
    estado:=pg_temp.jogar17(s.id,c.id,'rolar_avulsa',resposta);
    assert (estado#>>'{evento,rolagem}')::boolean is true;
    assert (estado#>>'{evento,conteudo}' like '🎲 %') is true;
    perform pg_temp.negar17(s.id,c.id,'rolar_avulsa',resposta,'mudou');
    perform pg_temp.negar17(s.id,c.id,'responder_ataque',resposta||'{"resposta":"receber"}','aguarda');
    reset role;
    select avulsa into tentativa from rpg9.acoes_cartas where id=ataque.id;
    assert tentativa->>'descricao'='Firmo os pés' and (tentativa->>'faces_dado')::int=original;
    resposta:=resposta||jsonb_build_object('versao',tentativa->'versao','ajuste',-50);
    perform pg_temp.negar17(s.id,c.id,'validar_avulsa',resposta,'mestre');
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    estado:=pg_temp.jogar17(s.id,c.id,'validar_avulsa',resposta);
    assert (estado#>>'{evento,rolagem}')::boolean is false;
    assert (estado#>>'{evento,conteudo}' like '🎲 %') is false;
    perform pg_temp.negar17(s.id,c.id,'validar_avulsa',resposta,'encerrada');
    perform pg_temp.jogar17(s.id,c.id,'resolver_acao',resposta||jsonb_build_object('decisao','aplicar','alvos',jsonb_build_array(convidado.id)));
    select * into strict teste from rpg9.testes_direcionados where regra->>'acao_origem'=ataque.id::text;
    assert teste.faces_dado=original;
    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    perform pg_temp.jogar17(s.id,c.id,'rolar_teste_direcionado',local_cena||jsonb_build_object('id',teste.id));
    assert (select resolvido_em is not null from rpg9.testes_direcionados where id=teste.id);
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    resposta:=local_cena||jsonb_build_object('id',outra,'origem','defesa','atributo','A','carta_id',h.id);
    perform pg_temp.negar17(s.id,c.id,'rolar_avulsa',resposta,'disponíveis');
    update rpg9.fichas set pa=0 where id=f.id;
    dados:=jsonb_set(dados,'{revisao}',to_jsonb((select revisao from rpg9.fichas where id=f.id)));
    perform pg_temp.negar17(s.id,c.id,'usar_cartas',dados,'PA insuficiente');
    dados:=jsonb_set(dados,'{acoes}',jsonb_build_array(jsonb_build_object('id',sinal,'revisao',(select revisao from rpg9.cartas where id=sinal))));
    perform pg_temp.jogar17(s.id,c.id,'usar_cartas',dados);
    assert (select pa=0 from rpg9.fichas where id=f.id);
    -- Na transação de teste o Guardião também conhece as duas ações.
    update rpg9.fichas set pa=12,usos_categorias_turno='{}' where id=rival.id;
    foreach id_carta in array array[magia,golpe,golpe,golpe] loop
        select * into strict rival from rpg9.fichas where id=rival.id;
        dados:=local_cena||jsonb_build_object('ficha_id',rival.id,'turno',c.turno,'revisao',rival.revisao,'acoes',
            jsonb_build_array(jsonb_build_object('id',id_carta,'revisao',(select revisao from rpg9.cartas where id=id_carta),
            'rolar',true,'atributo_defesa',case when id_carta=magia then 'V' else 'A' end,'alvo_id',f.id)));
        perform pg_temp.jogar17(s.id,c.id,'usar_cartas',dados);
        select * into strict ataque from rpg9.acoes_cartas where ficha_id=rival.id and carta_id=id_carta and defesa is null;
        resposta:=local_cena||jsonb_build_object('id',ataque.id,'resposta','aparar','carta_id',escudo);
        if id_carta=magia then
            perform pg_temp.negar17(s.id,c.id,'responder_ataque',resposta,'incompatível');
            dados:=jsonb_set(dados,'{revisao}',to_jsonb((select revisao from rpg9.fichas where id=rival.id)));
            perform pg_temp.negar17(s.id,c.id,'usar_cartas',dados,'recarga');
            estado:=pg_temp.jogar17(s.id,c.id,'responder_ataque',resposta||'{"resposta":"receber"}');
            assert (estado#>>'{evento,rolagem}')::boolean is false;
            assert (estado#>>'{evento,conteudo}' like '🎲 %') is false;
            perform pg_temp.jogar17(s.id,c.id,'resolver_acao',resposta||jsonb_build_object('decisao','aplicar','alvos',jsonb_build_array(f.id)));
            select * into strict teste from rpg9.testes_direcionados where lote=ataque.id;
            assert teste.regra->>'atributo'='I';
            perform pg_temp.jogar17(s.id,c.id,'rolar_teste_direcionado',local_cena||jsonb_build_object('id',teste.id));
        elsif not exists(select from rpg9.acoes_cartas where ficha_id=f.id and carta_id=escudo) then
            estado:=pg_temp.jogar17(s.id,c.id,'responder_ataque',resposta);
            assert (estado#>>'{evento,rolagem}')::boolean is true;
            assert (estado#>>'{evento,conteudo}' like '🎲 %') is true;
            perform pg_temp.jogar17(s.id,c.id,'responder_ataque',resposta);
            assert (select count(*)=1 from rpg9.acoes_cartas where ficha_id=f.id and carta_id=escudo);
            assert (select pa=0 from rpg9.fichas where id=f.id);
        elsif (select pa=0 from rpg9.fichas where id=f.id) then
            perform pg_temp.negar17(s.id,c.id,'responder_ataque',resposta,'PA insuficiente');
            estado:=pg_temp.jogar17(s.id,c.id,'responder_ataque',resposta||'{"resposta":"rolar"}');
            assert (estado#>>'{evento,rolagem}')::boolean is true;
            assert (estado#>>'{evento,conteudo}' like '🎲 %') is true;
            assert (select defesa->>'atributo'='A' from rpg9.acoes_cartas where id=ataque.id);
            update rpg9.fichas set pa=4 where id=f.id;
        else
            resposta:=resposta||jsonb_build_object('origem','defesa','atributo','F','carta_id',h.id);
            perform pg_temp.jogar17(s.id,c.id,'rolar_avulsa',resposta);
            select avulsa into tentativa from rpg9.acoes_cartas where id=ataque.id;
            assert tentativa->>'carta_id'=h.id::text;
            perform pg_temp.jogar17(s.id,c.id,'refazer_avulsa',resposta||jsonb_build_object('versao',tentativa->'versao','atributo','V'));
            select avulsa into tentativa from rpg9.acoes_cartas where id=ataque.id;
            perform pg_temp.jogar17(s.id,c.id,'rolar_avulsa',resposta||jsonb_build_object('versao',tentativa->'versao'));
            assert (select count(*)=1 from rpg9.acoes_cartas where ficha_id=f.id and carta_id=h.id);
            assert (select avulsa->>'atributo'='V' from rpg9.acoes_cartas where id=ataque.id);
        end if;
    end loop;
    perform pg_temp.jogar17(s.id,c.id,'avancar',jsonb_build_object('turno',c.turno));
    assert (select pa=pa_turno and usos_cartas_turno='{}' from rpg9.fichas where id=f.id);
end $teste$;
rollback;
