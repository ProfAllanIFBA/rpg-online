-- Piloto persistente, uma instalação; não altera saldo, ficha ou estoque das etapas anteriores.
do $piloto$
declare s public.salas; f rpg9.fichas; c rpg9.cenas; npc uuid; fac uuid:=gen_random_uuid(); r uuid:=gen_random_uuid(); secret uuid:=gen_random_uuid(); sr uuid:=gen_random_uuid();
 d1 uuid:=gen_random_uuid(); d2 uuid:=gen_random_uuid(); d3 uuid:=gen_random_uuid(); o1 uuid:=gen_random_uuid(); o2 uuid:=gen_random_uuid(); o3 uuid:=gen_random_uuid();
 missao uuid:=gen_random_uuid(); m uuid:=gen_random_uuid(); moeda uuid; carta uuid; ctx jsonb; x record;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 if exists(select from rpg9.reputacao_entidades where sala_id=s.id and nome='Vigília do Portão · Etapa 37') then return; end if;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 select id into strict npc from rpg9.fichas where sala_id=s.id and nome='Guardião de Bronze · Etapa 31';
 select id into strict moeda from rpg9.comercio_moedas where sala_id=s.id and nome='Fichas de bronze · 34';
 insert into rpg9.cartas(sala_id,nome,tipo,texto,uso) values(s.id,'Insígnia de cobre · Etapa 37','Item','Exemplar experimental da Vigília, sem efeito de jogo.','{}') returning id into carta;
 ctx:=jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 perform public.rpg9_alterar_reputacao(s.id,'entidade',jsonb_build_object('id',fac,'tipo','faccao','nome','Vigília do Portão · Etapa 37','minimo',-10,'maximo',10,'inicial',0,'visivel',true,
 'categorias','[{"nome":"Oposição","min":-10,"max":-1,"disposicao":"hostil"},{"nome":"Desconhecido","min":0,"max":2,"disposicao":"neutra"},{"nome":"Aliado da Vigília","min":3,"max":10,"disposicao":"aliada"}]'::jsonb));
 perform public.rpg9_alterar_reputacao(s.id,'relacao',jsonb_build_object('id',r,'entidade_id',fac,'ficha_id',f.id,'visibilidade','valor'));
 perform public.rpg9_alterar_reputacao(s.id,'entidade',jsonb_build_object('id',secret,'tipo','faccao','nome','Facção reservada · Etapa 37','minimo',-10,'maximo',10,'inicial',0,'visivel',false,'categorias','[]'::jsonb));
 perform public.rpg9_alterar_reputacao(s.id,'relacao',jsonb_build_object('id',sr,'entidade_id',secret,'visibilidade','oculta'));
 perform public.rpg9_alterar_comercio(s.id,'mercador',jsonb_build_object('id',m,'nome','Mercador da Vigília · Etapa 37','visivel',true,'aprovar',false,'condicoes','Preços experimentais por unidade.','revisao',0));
 perform public.rpg9_alterar_comercio(s.id,'produto',jsonb_build_object('id',carta,'mercador_id',m,'moeda_id',moeda,'quantidade',2,'compra',4,'venda',2,'ativo',true,'revisao',0));
 for x in select * from (values
  (d1,o1,'Pedido da Vigília · Etapa 37','Apoiar a Vigília','Sua ajuda foi reconhecida pela Vigília.'),
  (d2,o2,'Acesso reservado · Etapa 37','Pedir a credencial de aliado','O guardião reconhece a sua boa reputação.'),
  (d3,o3,'Compromisso da Vigília · Etapa 37','Romper o compromisso','A Vigília considera a promessa rompida.')) q(d,o,enunciado,opcao,narrativa)
 loop
  perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','salvar_dialogo','p_dados',ctx||jsonb_build_object('id',x.d,'npc_id',npc,'enunciado',x.enunciado,
   'opcoes',jsonb_build_array(jsonb_build_object('id',x.o,'nome',x.opcao,'pa',0,'visivel',true,'nd_reservada',false,'sucesso',jsonb_build_object('publico',true,'narrativa',x.narrativa),'falha','{"publico":false}'::jsonb)))));
  perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','liberar_dialogo','p_dados',ctx||jsonb_build_object('id',x.d,'revisao',1)));
 end loop;
 perform public.rpg9_alterar_diario(s.id,'salvar',jsonb_build_object('id',missao,'tipo','principal','titulo','Missão da Vigília · Etapa 37','descricao','O guardião oferece uma missão aos aliados da Vigília.','meta',1));
 perform public.rpg9_alterar_diario(s.id,'visibilidade',jsonb_build_object('id',missao,'revisao',1,'visivel',true));
 perform public.rpg9_alterar_reputacao(s.id,'regra',jsonb_build_object('id',gen_random_uuid(),'entidade_id',fac,'tipo','evento_dialogo','alvo_id',d1,'opcao_id',o1,'delta',5));
 perform public.rpg9_alterar_reputacao(s.id,'regra',jsonb_build_object('id',gen_random_uuid(),'entidade_id',fac,'tipo','evento_dialogo','alvo_id',d3,'opcao_id',o3,'delta',-10));
 perform public.rpg9_alterar_reputacao(s.id,'regra',jsonb_build_object('id',gen_random_uuid(),'entidade_id',fac,'tipo','dialogo','alvo_id',d2,'opcao_id',o2,'minimo',3));
 perform public.rpg9_alterar_reputacao(s.id,'regra',jsonb_build_object('id',gen_random_uuid(),'entidade_id',fac,'tipo','missao','alvo_id',missao,'minimo',3));
 perform public.rpg9_alterar_reputacao(s.id,'regra',jsonb_build_object('id',gen_random_uuid(),'entidade_id',fac,'tipo','preco','alvo_id',m,'minimo',3,'compra_pct',50,'venda_pct',150,'prioridade',10));
 perform public.rpg9_alterar_reputacao(s.id,'regra',jsonb_build_object('id',gen_random_uuid(),'entidade_id',fac,'tipo','preco','alvo_id',m,'maximo',-1,'compra_pct',150,'venda_pct',50,'prioridade',10));
end $piloto$;
