-- Cenário reversível de integração. Conecte as saídas com os alvos reais da Etapa 38.
begin;
set local plpgsql.check_asserts=on;
do $integracao$
declare s public.salas; f rpg9.fichas; c rpg9.cenas; dia uuid; mis uuid; porta uuid; seg uuid; destino uuid;
 idm uuid:=gen_random_uuid(); pid uuid:=gen_random_uuid(); g jsonb; r jsonb; v jsonb; outro uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 select id into strict mis from rpg9.diario where sala_id=s.id and titulo='Evacuar o refúgio · 38';
 select id into strict porta from rpg9.saidas where cena_id=c.id and nome='Passagem dos rebeldes · 38';
 select id into strict dia from rpg9.dialogos where cena_id=c.id and estado in ('aberto','rascunho') limit 1;
 select id into strict seg from rpg9.segredos where cena_id=c.id limit 1;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 destino:=(public.rpg9_operar(s.id,'criar_cena','{"nome":"Local do ensaio","estado":"preparada","fichas":[]}')->>'id')::uuid;
 update rpg9.dialogos set estado='rascunho' where id=dia;
 g:=jsonb_build_object('formato',1,'blocos',jsonb_build_array(
  '{"id":"a","tipo":"inicio","fonte":"manual","sim":"b"}'::jsonb,
  '{"id":"b","tipo":"reserva","alvo":"FV","valor":1,"sim":"c","nao":"fim"}'::jsonb,
  '{"id":"c","tipo":"condicao","texto":"Pés presos","alvo":"movimento","turnos":2,"sim":"d"}'::jsonb,
  jsonb_build_object('id','d','tipo','mundo','alvo','missao:'||mis,'valor','true','sim','e'),
  jsonb_build_object('id','e','tipo','estado','alvo','missao:'||mis,'valor','true','sim','f','nao','fim'),
  jsonb_build_object('id','f','tipo','mundo','alvo','saida:'||porta||':'||c.id,'valor','true','sim','g'),
  jsonb_build_object('id','g','tipo','mundo','alvo','dialogo:'||dia,'valor','true','sim','h'),
  jsonb_build_object('id','h','tipo','revelar','alvo',seg,'sim','i'),
  jsonb_build_object('id','i','tipo','cena','alvo',destino,'sim','j'),
  '{"id":"j","tipo":"mensagem","texto":"Verifique o caminho.","sim":"k"}'::jsonb,
  '{"id":"k","tipo":"remover","texto":"Pés presos","sim":"fim"}'::jsonb,
  '{"id":"fim","tipo":"fim"}'::jsonb));
 perform public.rpg9_fluxos(s.id,c.id,'salvar',jsonb_build_object('nome','Ensaio','grafo',g,'id',idm,'revisao',0));
 perform public.rpg9_fluxos(s.id,c.id,'ativar',jsonb_build_object('id',idm,'revisao',1));
 perform public.rpg9_fluxos(s.id,c.id,'iniciar',jsonb_build_object('pedido',pid,'id',idm,'revisao',2,'ficha',f.id));
 assert exists(select from rpg9.efeitos_ativos_da_ficha(s.id,f.id) where titulo='Pés presos');
 assert exists(select from rpg9.descobertas where cena_id=c.id and segredo_id=seg);
 assert exists(select from rpg9.cenas where id=destino and estado='aberta');
 assert exists(select from rpg9.dialogos where id=dia and estado='aberto');
 assert exists(select from rpg9.saidas where id=porta and visivel and not mundo_bloqueado);
 assert exists(select from rpg9.diario where id=mis and visivel and not mundo_bloqueado);
 assert exists(select from rpg9.fluxo_execucoes where id=pid and atual='j');
 assert public.rpg9_fluxos(s.id,destino,'consultar','{}')->'execucoes'='[]';
 begin
  perform public.rpg9_fluxos(s.id,destino,'cancelar',jsonb_build_object('id',pid,'revisao',2)); assert false;
 exception when raise_exception then null; end;
 assert (public.mesa_exportar_campanha(s.id)->'eventos_visuais'->'modelos') @> jsonb_build_array(jsonb_build_object('id',idm));
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 assert not (public.mesa_exportar_campanha(s.id)::text like '%"fluxo_premios"%' or public.mesa_exportar_campanha(s.id)::text like '%"grafo"%');
 perform public.rpg9_fluxos(s.id,c.id,'responder',jsonb_build_object('id',pid,'revisao',2,'resposta','continuar'));
 reset role;
 assert not exists(select from rpg9.efeitos_ativos_da_ficha(s.id,f.id) where titulo='Pés presos');
 assert exists(select from rpg9.fluxo_execucoes where id=pid and situacao='concluida');
end $integracao$;
rollback;
