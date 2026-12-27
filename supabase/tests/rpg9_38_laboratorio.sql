-- Uma instalação. Piloto isolado das relações, missões e estoques anteriores.
do $piloto$
declare s public.salas; f rpg9.fichas; c rpg9.cenas; npc uuid; fac uuid:=gen_random_uuid(); r uuid:=gen_random_uuid();
 d uuid:=gen_random_uuid(); reb uuid:=gen_random_uuid(); gov uuid:=gen_random_uuid(); dec uuid:=gen_random_uuid();
 m uuid:=gen_random_uuid(); moeda uuid; carta uuid; ctx jsonb; origem uuid; sala uuid:=gen_random_uuid(); porta uuid:=gen_random_uuid();
 res uuid:=gen_random_uuid(); lei uuid:=gen_random_uuid(); opcoes jsonb:='[]'; escolhas jsonb:='[]'; x record;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 if exists(select from rpg9.mundo_decisoes where sala_id=s.id and nome='O destino do vale · Etapa 38') then return; end if;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11' and dono_id is not null;
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza' and estado='aberta';
 select id into strict npc from rpg9.fichas where sala_id=s.id and nome='Guardião de Bronze · Etapa 31';
 select id into strict moeda from rpg9.comercio_moedas where sala_id=s.id and nome='Fichas de bronze · 34';
 select id into strict origem from rpg9.ambientes where cena_id=c.id and nome='Átrio das tochas';
 insert into rpg9.ambientes(cena_id,id,nome,descricao,fundo) values(c.id,sala,'Refúgio do vale · 38','Um lampião ilumina o mapa dos túneis.','galeria');
 insert into rpg9.saidas(cena_id,id,origem,destino,nome,visivel,mundo_bloqueado) values
 (c.id,porta,origem,sala,'Passagem dos rebeldes · 38',false,true),(c.id,gen_random_uuid(),sala,origem,'Voltar ao átrio',true,false);
 update rpg9.exploracoes set revisao=revisao+1 where cena_id=c.id;
 insert into rpg9.cartas(sala_id,nome,tipo,texto,uso) values(s.id,'Broche do vale · 38','Item','Insígnia experimental.','{}') returning id into carta;
 ctx:=jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 perform public.rpg9_alterar_reputacao(s.id,'entidade',jsonb_build_object('id',fac,'tipo','faccao','nome','Guarda do Vale · 38','minimo',-10,'maximo',10,'inicial',0,'visivel',true,
 'categorias','[{"nome":"Inimigo","min":-10,"max":-1,"disposicao":"hostil"},{"nome":"Neutro","min":0,"max":0,"disposicao":"neutra"},{"nome":"Aliado","min":1,"max":10,"disposicao":"aliada"}]'::jsonb));
 perform public.rpg9_alterar_reputacao(s.id,'relacao',jsonb_build_object('id',r,'entidade_id',fac,'ficha_id',f.id,'visibilidade','valor'));
 perform public.rpg9_alterar_comercio(s.id,'mercador',jsonb_build_object('id',m,'nome','Armazém da Guarda · 38','visivel',true,'aprovar',false,'condicoes','Preço unitário em fichas de bronze.','revisao',0));
 perform public.rpg9_alterar_comercio(s.id,'produto',jsonb_build_object('id',carta,'mercador_id',m,'moeda_id',moeda,'quantidade',2,'compra',4,'venda',2,'ativo',true,'revisao',0));
 perform public.rpg9_alterar_reputacao(s.id,'regra',jsonb_build_object('id',gen_random_uuid(),'entidade_id',fac,'tipo','preco','alvo_id',m,'minimo',1,'compra_pct',50,'venda_pct',150,'prioridade',10));
 perform public.rpg9_alterar_reputacao(s.id,'regra',jsonb_build_object('id',gen_random_uuid(),'entidade_id',fac,'tipo','preco','alvo_id',m,'maximo',-1,'compra_pct',150,'venda_pct',50,'prioridade',10));
 for x in select * from (values
  (reb,'Apoiar os rebeldes',res,'Evacuar o refúgio · 38','A resistência abriu o caminho pelo átrio.',-5),
  (gov,'Permanecer leal ao governo',lei,'Proteger a muralha · 38','A Guarda retomou o controle da muralha.',5)
 ) z(o,n,missao,titulo,relato,valor) loop
  perform public.rpg9_alterar_diario(s.id,'salvar',jsonb_build_object('id',x.missao,'tipo','principal','titulo',x.titulo,'descricao',x.relato,'meta',1));
  opcoes:=opcoes||jsonb_build_array(jsonb_build_object('id',x.o,'nome',x.n,'pa',0,'visivel',true,'nd_reservada',false,'sucesso',jsonb_build_object('publico',true,'narrativa',x.relato),'falha','{"publico":false}'::jsonb));
  escolhas:=escolhas||jsonb_build_array(jsonb_build_object('nome',x.n,'aviso',x.relato,'fonte','dialogo:'||d||':'||x.o||':true','efeitos',jsonb_build_array(
   jsonb_build_object('alvo','relacao:'||r,'valor',x.valor::text),jsonb_build_object('alvo','missao:'||res,'valor',(x.o=reb)::text),
   jsonb_build_object('alvo','missao:'||lei,'valor',(x.o=gov)::text),jsonb_build_object('alvo','saida:'||porta||':'||c.id,'valor',(x.o=reb)::text))));
 end loop;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','salvar_dialogo','p_dados',ctx||jsonb_build_object('id',d,'npc_id',npc,'enunciado','O destino do vale · Etapa 38','opcoes',opcoes)));
 perform public.rpg9_alterar_mundo(s.id,'salvar',jsonb_build_object('id',dec,'nome','O destino do vale · Etapa 38','ativa',true,'opcoes',escolhas,'revisao',0));
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','liberar_dialogo','p_dados',ctx||jsonb_build_object('id',d,'revisao',1)));
end $piloto$;
