-- Autoria e exportação pelo mestre. Origem preparada e editável. Não muda a cena do convidado.
do $piloto$
declare
 s public.salas; c uuid:=gen_random_uuid(); farol uuid:=gen_random_uuid(); npc uuid; obj uuid:=gen_random_uuid();
 porto uuid:=gen_random_uuid(); ilha uuid:=gen_random_uuid(); rota uuid:=gen_random_uuid(); fala uuid:=gen_random_uuid();
 missao uuid:=gen_random_uuid(); pista uuid:=gen_random_uuid(); sala uuid:=gen_random_uuid(); opc uuid:=gen_random_uuid();
 escolha uuid:=gen_random_uuid(); fac uuid:=gen_random_uuid(); rel uuid:=gen_random_uuid();
 fluxo rpg9.fluxos; g jsonb; modelo jsonb; dados jsonb; evento uuid:=gen_random_uuid(); item uuid; sessao uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 if exists(select from rpg9.aventuras where autor=s.mestre_id and nome='A luz das marés · 40') then return; end if;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 assert exists(select from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11' and dono_id is not null);
 sessao:=rpg9.sessao_ativa(s.id);
 select * into strict fluxo from rpg9.fluxos where sala_id=s.id and nome='Baú das marés · 39';
 select id into strict item from rpg9.cartas where sala_id=s.id and nome='Pérola do farol · 39';
 insert into rpg9.sessoes(id,sala_id,titulo) values(c,s.id,'Cais das marés · 40'),(farol,s.id,'Farol apagado · 40');
 insert into rpg9.cenas(id,sala_id,sessao_id,nome) select id,s.id,sessao,titulo from rpg9.sessoes where id in (c,farol);
 insert into rpg9.ambientacoes(cena_id,modo,descricao,descricao_visivel) values
 (c,'mapa','Uma sentinela guarda o último barco.',true),(farol,'ilustracao','A lente aguarda a pérola.',true);
 insert into rpg9.ambientes(cena_id,id,nome,descricao,fundo) values(c,sala,'Ancoradouro','A maré está subindo.','arco');
 insert into rpg9.exploracoes(cena_id,entrada,atual) values(c,sala,sala);
 insert into rpg9.segredos(cena_id,id,tipo,ambiente_id,nome,descricao,metodo,publico)
 values(c,pista,'informacao',sala,'A inscrição da lente','A pérola acende o farol.','manual','individual');
 insert into rpg9.localidades(sala_id,id,nome,x,y,cena_id) values
 (s.id,porto,'Porto da Névoa · 40',20,40,c),(s.id,ilha,'Ilha da Lente · 40',75,65,farol);
 insert into rpg9.rotas_mundi(sala_id,id,nome,origem_id,destino_id,duracao,unidade)
 values(s.id,rota,'Canal das marés · 40',porto,ilha,15,'minutos');
 insert into rpg9.fichas(sala_id,tipo,modelo_tipo,nome,nivel,atributos,forcas,pa,pa_turno,formacao_confirmada)
 select s.id,'npc','criatura','Sentinela de sal · 40',nivel,atributos,forcas,pa_turno,pa_turno,true from rpg9.fichas
 where sala_id=s.id and nome='Modelo · Guardião de Bronze' returning id into strict npc;
 insert into rpg9.elenco(sala_id,cena_id,ficha_id,x,y) values(s.id,c,npc,4000,4000);
 insert into rpg9.espolios(sala_id,ficha_id,itens) values(s.id,npc,jsonb_build_array(jsonb_build_object('carta_id',item,'quantidade',1)));
 insert into rpg9.eventos_preparados(sala_id,id,nome,notas,relato,elenco) values
 (s.id,evento,'Sino da ilha · 40','A maré virou.','O sino toca duas vezes.','[]');
 insert into rpg9.tabelas_encontros(sala_id,id,local_id,nome,intervalo,relogio,viagem,ativa,criada_minuto,entradas)
 values(s.id,gen_random_uuid(),porto,'Maré cheia · 40',0,false,false,true,0,
 jsonb_build_array(jsonb_build_object('de',1,'ate',rpg9.dado_faces(s.id),'evento_id',evento)));
 insert into rpg9.dialogos(id,cena_id,npc_id,interlocutor,enunciado,opcoes) values
 (fala,c,npc,'Sentinela de sal','Vai reacender a luz?',jsonb_build_array(jsonb_build_object('id',opc,'nome','Levar a pérola',
 'pa',0,'visivel',true,'nd_reservada',false,'sucesso','{"publico":true,"narrativa":"O barco aguarda."}'::jsonb,'falha','{"publico":false}'::jsonb)));
 insert into rpg9.diario(sala_id,id,tipo,titulo,descricao,meta,fonte_tipo,fonte_id,opcao_id,desfecho,avanco)
 values(s.id,missao,'principal','Reacender a luz · 40','Convença a sentinela a liberar o barco.',1,'dialogo',fala,opc,true,1);
 insert into rpg9.reputacao_entidades(sala_id,id,tipo,nome,minimo,maximo,inicial) values(s.id,fac,'faccao','Faroleiros · 40',-5,5,0);
 insert into rpg9.reputacao_relacoes(sala_id,id,entidade_id,valor,visibilidade) values(s.id,rel,fac,0,'oculta');
 perform public.rpg9_alterar_mundo(s.id,'salvar',jsonb_build_object('id',escolha,'nome','Sinal no horizonte · 40','ativa',true,'revisao',0,
 'opcoes',jsonb_build_array(jsonb_build_object('nome','Acender','aviso','A luz atravessa a bruma.','fonte','dialogo:'||fala||':'||opc||':true',
 'efeitos',jsonb_build_array(jsonb_build_object('alvo','relacao:'||rel,'valor','2'),jsonb_build_object('alvo','mapa:'||ilha,'valor','true'))))));
 insert into rpg9.objetos_cena(id,sala_id,cena_id,sessao_id,nome,tipo,x,y,raio,solucoes,sucesso,falha,itens)
 select obj,s.id,c,sessao,'Nicho do cais · 40',tipo,x,y,raio,solucoes,sucesso,falha,itens from rpg9.objetos_cena where id=split_part(fluxo.fonte,':',2)::uuid;
 -- Reutiliza o grafo real. A entrega também revela a pista individual e a missão.
 g:=jsonb_set(fluxo.grafo,'{blocos,0,fonte}',to_jsonb('objeto:'||obj||'::true'));
 assert g#>>'{blocos,5,tipo}'='premio';
 g:=jsonb_set(g,'{blocos,5,sim}','"pista"');
 g:=jsonb_set(g,'{blocos}',(g->'blocos')||jsonb_build_array(
   jsonb_build_object('tipo','revelar','alvo',pista,'id','pista','sim','rumo'),
   jsonb_build_object('tipo','mundo','alvo','missao:'||missao,'valor','true','id','rumo','sim','aberto')));
 perform rpg9.fluxo_validar(s.id,c,g);
 insert into rpg9.fluxos(id,sala_id,cena_id,sessao_id,nome,grafo,fonte,ativo)
 values(gen_random_uuid(),s.id,c,sessao,'Baú das marés · 40',g,g#>>'{blocos,0,fonte}',true);
 dados:=jsonb_build_object('nome','A luz das marés · 40','pasta','Laboratório','selecao',jsonb_build_array(rota,escolha));
 modelo:=public.rpg9_biblioteca(s.id,'capturar',dados||public.rpg9_biblioteca(s.id,'arquivos',dados));
 assert modelo#>>'{resumo,cenas}'='2' and modelo#>>'{resumo,fluxos}'='1';
end $piloto$;
