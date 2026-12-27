-- A mesma escolha encerra uma missão e inicia dois fluxos distintos na cena do autor.
begin;
set local plpgsql.check_asserts=on;
do $gatilhos$
declare
 s public.salas; c rpg9.cenas; f rpg9.fichas; npc uuid; d uuid:=gen_random_uuid(); o uuid:=gen_random_uuid();
 carta uuid; face int; pid uuid:=gen_random_uuid();
 m uuid:=gen_random_uuid(); fonte text; ctx jsonb; g jsonb; modelo uuid; ids uuid[]:='{}'; op jsonb; modo_ text; r jsonb;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select id into strict npc from rpg9.fichas where sala_id=s.id and nome='Guardião de Bronze · Etapa 31';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 ctx:=jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id,'id',d);
 op:=jsonb_build_object('id',o,'nome','Entregar o sinal','pa',0,'visivel',true,'nd_reservada',false,
   'sucesso','{"publico":true,"narrativa":"Sinal entregue."}'::jsonb,'falha','{"publico":false}'::jsonb);
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','salvar_dialogo','p_dados',ctx||
  jsonb_build_object('npc_id',npc,'enunciado','O sinal do farol','opcoes',jsonb_build_array(op))));
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','liberar_dialogo','p_dados',ctx||'{"revisao":1}'));
 perform public.rpg9_alterar_diario(s.id,'salvar',jsonb_build_object('id',m,'tipo','principal','meta',1,'titulo','Acender o farol',
  'fonte_tipo','dialogo','fonte_id',d,'opcao_id',o,'desfecho',true));
 foreach fonte in array array['dialogo:'||d||':'||o||':true','missao:'||m||'::true'] loop
  modelo:=gen_random_uuid(); ids:=array_append(ids,modelo);
  g:=jsonb_build_object('formato',1,'blocos',jsonb_build_array(
   jsonb_build_object('id','a','tipo','inicio','fonte',fonte,'sim','b'),
   '{"id":"b","tipo":"mensagem","texto":"Sinal recebido.","sim":"c"}'::jsonb,'{"id":"c","tipo":"fim"}'::jsonb));
  perform public.rpg9_fluxos(s.id,c.id,'salvar',jsonb_build_object('id',modelo,'revisao',0,'nome','Teste do sinal','grafo',g));
  perform public.rpg9_fluxos(s.id,c.id,'ativar',jsonb_build_object('id',modelo,'revisao',1));
 end loop;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','escolher_dialogo','p_dados',
   ctx||jsonb_build_object('revisao',2,'ficha_id',f.id,'opcao_id',o)));
 r:=public.rpg9_fluxos(s.id,c.id,'consultar','{}');
 assert (select count(*)=2 from jsonb_array_elements(r->'execucoes') e where e#>>'{pedido,texto}'='Sinal recebido.');
 reset role;
 assert (select count(distinct modelo_id)=2 from (select x.modelo modelo_id from rpg9.fluxo_execucoes x where x.modelo=any(ids) and x.ficha=f.id) w);
 assert exists(select from rpg9.diario where sala_id=s.id and id=m and concluido_em is not null);
 -- Simula repetição da mesma confirmação, com a mesma revisão de origem.
 perform rpg9.validar_contexto(s.id,c.id,auth.uid());
 perform rpg9.fluxo_evento(s.id,'dialogo',d,o,true,f.id);
 perform rpg9.fluxo_evento(s.id,'missao',m,null,true,f.id);
 assert (select count(*)=2 from rpg9.fluxo_execucoes x where x.modelo=any(ids));
 -- Gatilho da Etapa 03, efeito único originado na rolagem de uma execução.
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 perform setseed(0.31);
 face:=rpg9.rolar_dx(rpg9.dado_faces(s.id));
 insert into rpg9.cartas(sala_id,nome,tipo,texto,uso) values(s.id,'Escuta do sinal','Item','Ensaio',
   jsonb_build_object('gatilhos',jsonb_build_array(jsonb_build_object('evento','natural','natural',face,'alvo','portador',
   'efeito','{"titulo":"Sinal natural 39","ajustes":{"modificador":{"D":1}}}'::jsonb)))) returning id into carta;
 assert (select rpg9.receber_no_inventario(f.id,ca,1) from rpg9.cartas ca where ca.id=carta);
 update rpg9.vinculos set no_monte=false where ficha_id=f.id and carta_id=carta;
 modelo:=gen_random_uuid();
 g:='{"formato":1,"blocos":[{"id":"a","tipo":"inicio","fonte":"manual","sim":"b"},
  {"id":"b","tipo":"teste","texto":"Sinal","atributo":"A","nd":12,"pa":0,"sim":"c","nao":"c"},{"id":"c","tipo":"fim"}]}';
 perform public.rpg9_fluxos(s.id,c.id,'salvar',jsonb_build_object('id',modelo,'revisao',0,'nome','Teste do natural','grafo',g));
 perform public.rpg9_fluxos(s.id,c.id,'ativar',jsonb_build_object('id',modelo,'revisao',1));
 perform public.rpg9_fluxos(s.id,c.id,'iniciar',jsonb_build_object('id',modelo,'revisao',2,'ficha',f.id,'pedido',pid));
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 perform setseed(0.31);
 perform public.rpg9_fluxos(s.id,c.id,'responder',jsonb_build_object('id',pid,'revisao',2,'resposta','rolar'));
 begin
  perform public.rpg9_fluxos(s.id,c.id,'responder',jsonb_build_object('id',pid,'revisao',2,'resposta','rolar'));
  assert false;
 exception when raise_exception then null; end;
 assert (select count(*)=1 from rpg9.efeitos where sala_id=s.id and titulo='Sinal natural 39');
 -- Troca de modo apenas dentro da transação revertida.
 foreach modo_ in array array['generico','gurps'] loop
  update public.salas set modo=modo_ where id=s.id;
  begin perform public.rpg9_fluxos(s.id,c.id,'consultar','{}'); assert false;
  exception when raise_exception then assert sqlerrm='Ação não autorizada.'; end;
 end loop;
end $gatilhos$;
rollback;
