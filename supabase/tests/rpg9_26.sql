-- Laboratório, Fortaleza do Vale e Estrada da Guarda. Nenhum resultado do ensaio permanece.
begin;
set local plpgsql.check_asserts=on;

do $teste$
declare
    s public.salas;
    c rpg9.cenas;
    jogador rpg9.fichas;
    pos rpg9.posicoes_mundi;
    rota rpg9.rotas_mundi;
    riacho uuid;
    fixa rpg9.cenas;
    m rpg9.mesas;
    novo uuid;
    oculto uuid;
    sentinela uuid;
    evento uuid:=gen_random_uuid();
    tabela uuid:=gen_random_uuid();
    vazio uuid:=gen_random_uuid();
    pedido uuid:=gen_random_uuid();
    descarte uuid:=gen_random_uuid();
    viagem uuid:=gen_random_uuid();
    entrada_tabela jsonb;
    dados_evento jsonb;
    dados_viagem jsonb;
    avanco jsonb;
    visao jsonb;
    original bigint;
    quantidade integer;
    relatorio text:='Um vulto atravessa o salão de teste.';
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
    select * into strict jogador from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
    select * into strict m from rpg9.mesas where sala_id=s.id;
    select * into strict pos from rpg9.posicoes_mundi where sala_id=s.id;
    select * into strict rota from rpg9.rotas_mundi where sala_id=s.id and nome='Estrada da Guarda';
    select id into strict riacho from rpg9.rotas_mundi where sala_id=s.id and nome='Caminho do Riacho';
    select * into strict fixa from rpg9.cenas where id=rota.encontro_id and sala_id=s.id;
    assert jogador.dono_id<>s.mestre_id and c.estado='aberta';
    assert pos.local_id=rota.destino_id;
    assert not has_table_privilege('authenticated','rpg9.eventos_preparados','SELECT');
    assert not has_table_privilege('authenticated','rpg9.tabelas_encontros','SELECT');
    assert not has_table_privilege('authenticated','rpg9.propostas_encontros','SELECT');
    assert not has_function_privilege('authenticated','rpg9.avancar_relogio_sem_encontros(uuid,jsonb)','EXECUTE');
    original:=m.minuto_narrativo;
    -- Qualquer piloto persistente da mesma etapa fica fora da verificação desta suíte.
    update rpg9.tabelas_encontros set ativa=false where sala_id=s.id;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform set_config('rpg9.cena','',true);
    novo:=(public.rpg9_operar(s.id,'ficha','{"tipo":"npc","nome":"Vulto autorizado 26","nivel":1,
        "atributos":{"F":2,"A":2,"V":2,"I":2,"P":2,"D":2,"E":2,"C":2,"S":2}}')->>'id')::uuid;
    oculto:=(public.rpg9_operar(s.id,'ficha','{"tipo":"npc","nome":"Observador secreto 26","nivel":1,
        "atributos":{"F":2,"A":2,"V":2,"I":2,"P":2,"D":2,"E":2,"C":2,"S":2}}')->>'id')::uuid;
    sentinela:=(public.rpg9_operar(s.id,'ficha','{"tipo":"npc","nome":"Sentinela do portão 26","nivel":1,
        "atributos":{"F":2,"A":2,"V":2,"I":2,"P":2,"D":2,"E":2,"C":2,"S":2}}')->>'id')::uuid;
    insert into rpg9.elenco(sala_id,cena_id,ficha_id,x,y,visivel)
    values(s.id,fixa.id,sentinela,5000,5000,true);
    set local role authenticated;
    dados_evento:=jsonb_build_object('id',evento,'nome','Escolta reservada 26','notas','Anotação secreta 26','relato',relatorio,
        'elenco',jsonb_build_array(jsonb_build_object('ficha_id',novo,'visivel',true),jsonb_build_object('ficha_id',oculto)));
    perform public.rpg9_encontros(s.id,c.id,'salvar_evento',dados_evento);
    begin
        perform public.rpg9_encontros(s.id,c.id,'salvar_evento',dados_evento||jsonb_build_object('id',gen_random_uuid(),
            'elenco',jsonb_build_array(jsonb_build_object('ficha_id',jogador.id))));
        raise assert_failure;
    exception when raise_exception then
        assert sqlerrm like 'Escolha até 30%';
    end;
    -- d7 exercita o dado não convencional sem alterar a configuração persistente.
    perform public.rpg9_operar(s.id,'regras_dado','{"faces_dado":7}');
    visao:=public.rpg9_encontros(s.id,c.id);
    assert (visao->>'faces')::int=7, visao->>'faces';
    entrada_tabela:=jsonb_build_object('id',tabela,'nome','Tabela privada 26','local_id',pos.local_id,
        'entradas',jsonb_build_array(jsonb_build_object('de',1,'ate',7,'evento_id',evento)));
    perform public.rpg9_encontros(s.id,c.id,'salvar_tabela',entrada_tabela);
    begin
        perform public.rpg9_encontros(s.id,c.id,'salvar_tabela',entrada_tabela||
            '{"entradas":[{"de":1,"ate":4},{"de":4,"ate":7}]}'::jsonb);
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'Os intervalos%'; end;
    begin
        perform public.rpg9_encontros(s.id,c.id,'salvar_tabela',entrada_tabela||'{"entradas":[{"de":1,"ate":8}]}'::jsonb);
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'Use intervalos entre 1 e 7%'; end;
    begin
        perform public.rpg9_encontros(s.id,c.id,'salvar_tabela',entrada_tabela||'{"inicio":60}'::jsonb);
        raise assert_failure;
    exception when check_violation then null; end;

    begin
        perform public.rpg9_encontros(s.id,fixa.id,'sortear',jsonb_build_object('id',gen_random_uuid(),'tabela_id',tabela));
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'A cena selecionada não está aberta%'; end;
    perform public.rpg9_encontros(s.id,c.id,'sortear',jsonb_build_object('id',pedido,'tabela_id',tabela));
    perform public.rpg9_encontros(s.id,c.id,'sortear',jsonb_build_object('id',pedido,'tabela_id',tabela));
    visao:=public.rpg9_encontros(s.id,c.id);
    assert (select count(*)=1 from jsonb_array_elements(visao->'propostas') p
        where p->>'id'=pedido::text and (p->>'faces')::int=7 and (p->>'rolagem')::int between 1 and 7
        and p->>'sorteado'='Escolta reservada 26' and p->>'origem'='sorteio');
    begin
        perform public.rpg9_encontros(s.id,c.id,'confirmar',jsonb_build_object('id',pedido,'relato',repeat('x',1001)));
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'O relato público deve ter até%'; end;
    perform set_config('request.jwt.claim.sub',jogador.dono_id::text,true);
    begin
        perform public.rpg9_encontros(s.id,c.id);
        raise assert_failure;
    exception when insufficient_privilege then null; end;
    begin
        perform public.rpg9_encontros(s.id,c.id,'confirmar',jsonb_build_object('id',pedido));
        raise assert_failure;
    exception when insufficient_privilege then null; end;
    visao:=public.rpg9_na_cena(s.id,c.id,'rpg9_cena','{}');
    assert visao::text not like '%Vulto autorizado 26%' and visao::text not like '%Observador secreto 26%';
    visao:=public.mesa_historico_chat(s.id,c.id,false);
    assert visao::text not like '%'||relatorio||'%' and visao::text not like '%Escolta reservada 26%';

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform public.rpg9_encontros(s.id,c.id,'confirmar',jsonb_build_object('id',pedido));
    perform public.rpg9_encontros(s.id,c.id,'confirmar',jsonb_build_object('id',pedido));
    perform set_config('request.jwt.claim.sub',jogador.dono_id::text,true);
    visao:=public.rpg9_na_cena(s.id,c.id,'rpg9_cena','{}');
    assert visao::text like '%Vulto autorizado 26%' and visao::text not like '%Observador secreto 26%';
    visao:=public.mesa_historico_chat(s.id,c.id,false);
    assert (select count(*)=1 from jsonb_array_elements(visao->'eventos') e where e->>'conteudo'=relatorio);
    assert visao::text not like '%Escolta reservada 26%' and visao::text not like '%Anotação secreta 26%';

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    entrada_tabela:=jsonb_build_object('id',vazio,'nome','Sem encontro 26','local_id',pos.local_id,'relogio',true,'intervalo',5,
        'entradas',jsonb_build_array(jsonb_build_object('de',1,'ate',7,'evento_id',null)));
    perform public.rpg9_encontros(s.id,c.id,'salvar_tabela',entrada_tabela);
    perform public.rpg9_encontros(s.id,c.id,'sortear',jsonb_build_object('id',descarte,'tabela_id',vazio));
    assert exists(select from jsonb_array_elements(public.rpg9_encontros(s.id,c.id)->'propostas') p
        where p->>'id'=descarte::text and p->>'sorteado'='Sem encontro' and p->'evento'='null');
    perform public.rpg9_encontros(s.id,c.id,'ignorar',jsonb_build_object('id',descarte));
    perform public.rpg9_encontros(s.id,c.id,'confirmar',jsonb_build_object('id',descarte));
    assert exists(select from jsonb_array_elements(public.rpg9_encontros(s.id,c.id)->'historico') p
        where p->>'id'=descarte::text and p->>'estado'='ignorado');
    descarte:=gen_random_uuid();
    perform public.rpg9_encontros(s.id,c.id,'sortear',jsonb_build_object('id',descarte,'tabela_id',vazio));
    perform public.rpg9_encontros(s.id,c.id,'substituir',jsonb_build_object('id',descarte,'evento_id',evento));
    perform public.rpg9_encontros(s.id,c.id,'confirmar',jsonb_build_object('id',descarte,'relato',''));
    assert exists(select from jsonb_array_elements(public.rpg9_encontros(s.id,c.id)->'historico') p
        where p->>'id'=descarte::text and p->>'sorteado'='Sem encontro' and p#>>'{evento,nome}'='Escolta reservada 26'
            and p->>'estado'='confirmado' and p->>'mensagem_id' is null);
    perform public.rpg9_encontros(s.id,c.id,'escolher',jsonb_build_object('id',gen_random_uuid(),'evento_id',evento));

    avanco:=jsonb_build_object('p_acao','avancar_relogio','p_dados',jsonb_build_object('cena_id',c.id,
        'sessao_id',m.sessao_ativa_id,'minuto',original,'quantidade',2,'unidade','minutos'));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',avanco);
    assert not exists(select from jsonb_array_elements(public.rpg9_encontros(s.id,c.id)->'propostas') p
        where p->>'origem'='relogio' and p->>'tabela_id'=vazio::text);
    avanco:=jsonb_set(jsonb_set(avanco,'{p_dados,minuto}',to_jsonb(original+2)),'{p_dados,quantidade}','3');
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',avanco);
    begin
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',avanco);
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'O relógio já mudou%'; end;
    select count(*) into quantidade from jsonb_array_elements(public.rpg9_encontros(s.id,c.id)->'propostas') p
        where p->>'origem'='relogio' and p->>'tabela_id'=vazio::text and p->>'sorteado'='Sem encontro';
    assert quantidade=1;
    perform public.rpg9_encontros(s.id,c.id,'salvar_tabela',entrada_tabela||
        jsonb_build_object('inicio',((original+60)%1440)::int,'fim',((original+120)%1440)::int));
    begin
        perform public.rpg9_encontros(s.id,c.id,'sortear',jsonb_build_object('id',gen_random_uuid(),'tabela_id',vazio));
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'Tabela indisponível%'; end;

    dados_viagem:=jsonb_build_object('id',viagem,'rota_id',rota.id,'cena_id',c.id,'revisao',pos.revisao,
        'sessao_id',m.sessao_ativa_id,'minuto',original+5);
    perform public.rpg9_confirmar_viagem(s.id,dados_viagem);
    perform public.rpg9_confirmar_viagem(s.id,dados_viagem);
    begin
        perform public.rpg9_encontros(s.id,c.id,'sortear',jsonb_build_object('id',gen_random_uuid(),'tabela_id',tabela));
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'Tabela indisponível%'; end;
    select count(*) into quantidade from jsonb_array_elements(public.rpg9_encontros(s.id,c.id)->'propostas') p
        where p->>'origem'='fixo' and p->>'viagem_id'=viagem::text and p->>'cena_id'=c.id::text and p->>'fonte_cena_id'=rota.encontro_id::text;
    assert quantidade=1;
    select (p->>'id')::uuid into strict pedido from jsonb_array_elements(public.rpg9_encontros(s.id,c.id)->'propostas') p
        where p->>'viagem_id'=viagem::text;
    perform public.rpg9_encontros(s.id,c.id,'confirmar',jsonb_build_object('id',pedido,'relato','A guarda da rota cumprimenta o grupo.'));
    perform public.rpg9_encontros(s.id,c.id,'salvar_tabela',entrada_tabela||'{"intervalo":0,"viagem":true}');
    viagem:=gen_random_uuid();
    visao:=public.rpg9_mapa_mundi(s.id,riacho);
    perform public.rpg9_confirmar_viagem(s.id,jsonb_build_object('id',viagem,'rota_id',riacho,'cena_id',c.id,
        'revisao',visao->'revisao','minuto',visao->'minuto','sessao_id',m.sessao_ativa_id));
    assert (select count(*)=1 from jsonb_array_elements(public.rpg9_encontros(s.id,c.id)->'propostas') p
        where p->>'viagem_id'=viagem::text and p->>'origem'='viagem' and p->>'sorteado'='Sem encontro');
    assert not exists(select from jsonb_array_elements(public.rpg9_encontros(s.id,c.id)->'propostas') p
        where (p->>'minuto')::bigint=(visao->>'minuto')::bigint+45 and p->>'origem'='relogio');
    reset role;
    assert (select estado='preparada' from rpg9.cenas where id=rota.encontro_id);
    assert (select count(*)=1 from rpg9.elenco where cena_id=c.id and ficha_id=novo and visivel and participa);
    assert (select count(*)=1 from rpg9.elenco where cena_id=c.id and ficha_id=oculto and not visivel and participa);
    assert (select count(*)=1 from rpg9.elenco where cena_id=c.id and ficha_id=sentinela and visivel and participa);
end $teste$;
rollback;
