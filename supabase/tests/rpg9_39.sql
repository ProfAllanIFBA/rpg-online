-- Após a instalação do piloto. Reverta inclusive testes com os perfis reais.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare
 s public.salas; f rpg9.fichas; c rpg9.cenas; m rpg9.fluxos; x rpg9.fluxo_execucoes;
 g jsonb; v jsonb; p jsonb; i int; z uuid; novo uuid; o uuid; chave uuid; premio uuid; pedido uuid;
 qtd int; motivo text; outra uuid; original jsonb; antes int; ok boolean; ctx jsonb;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 select * into strict m from rpg9.fluxos where sala_id=s.id and nome='Baú das marés · 39';
 select id into strict chave from rpg9.cartas where sala_id=s.id and nome='Chave das marés · 39';
 select id into strict premio from rpg9.cartas where sala_id=s.id and nome='Pérola do farol · 39';
 select id into strict o from rpg9.objetos_cena where sala_id=s.id and nome='Nicho das marés · 39';
 select coalesce(sum(quantidade),0) into qtd from rpg9.vinculos where ficha_id=f.id and carta_id=premio;
 assert (select bool_and(relrowsecurity) from pg_class where oid in ('rpg9.fluxos'::regclass,'rpg9.fluxo_premios'::regclass,'rpg9.fluxo_execucoes'::regclass));
 assert not has_table_privilege('authenticated','rpg9.fluxos','SELECT') and not has_table_privilege('authenticated','rpg9.fluxo_execucoes','INSERT')
  and not has_table_privilege('authenticated','rpg9.fluxo_premios','DELETE');
 assert not has_function_privilege('anon','public.rpg9_fluxos(uuid,uuid,text,jsonb)','EXECUTE');
 assert not has_function_privilege('authenticated','rpg9.fluxo_painel(uuid,uuid,boolean)','EXECUTE');
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 for i in 1..4 loop
  g:=case i when 1 then jsonb_set(m.grafo,'{blocos,4,sim}','"chave"')
    when 2 then m.grafo#-'{blocos,1,sim}' when 3 then jsonb_set(m.grafo,'{blocos,2,alvo}',to_jsonb(gen_random_uuid()))
    when 4 then jsonb_set(m.grafo,'{blocos,1,sim}','"fim"') end;
  begin
   perform public.rpg9_fluxos(s.id,c.id,'validar',jsonb_build_object('grafo',g));
   assert false,'Deveria recusar o grafo';
  exception when raise_exception then
   motivo:=sqlerrm;
   assert motivo like (array['Ciclo%','Saída%','Referência%','Bloco desconectado%'])[i],motivo;
  end;
 end loop;
 -- Recria apenas a disponibilidade do nicho nesta transação.
 update rpg9.objetos_cena set resolvido=false,revisao=revisao+1 where id=o returning revisao into antes;
 update rpg9.vinculos set quantidade=0 where ficha_id=f.id and carta_id=chave;
 ctx:=jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id,'id',o,'ficha_id',f.id,'solucao',0,'revisao',antes);
 select id into outra from public.salas where id<>s.id and not exists(select from public.participantes where sala_id=salas.id and usuario_id=f.dono_id) limit 1;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 begin perform public.rpg9_fluxos(s.id,c.id,'salvar','{}'); assert false; exception when raise_exception then null; end;
 begin perform public.rpg9_fluxos(s.id,null,'consultar','{}'); assert false; exception when raise_exception then null; end;
 begin perform public.rpg9_fluxos(s.id,gen_random_uuid(),'consultar','{}'); assert false; exception when no_data_found then null; end;
 if outra is not null then
  begin perform public.rpg9_fluxos(outra,null,'consultar','{}'); assert false; exception when raise_exception then null; end;
 end if;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','interagir_objeto','p_dados',ctx));
 v:=public.rpg9_fluxos(s.id,c.id,'consultar','{}');
 assert not v?'modelos' and v::text not like '%Pérola%' and v::text not like '%grafo%' and v::text not like '%passos%';
 assert v#>>'{execucoes,0,pedido,tipo}'='mensagem',v::text;
 z:=(v#>>'{execucoes,0,id}')::uuid;
 p:=jsonb_build_object('id',z,'revisao',2,'resposta','continuar');
 begin perform public.rpg9_fluxos(s.id,c.id,'arbitrar',p); assert false; exception when raise_exception then null; end;
 v:=public.rpg9_fluxos(s.id,c.id,'responder',p);
 assert v#>>'{execucoes,0,pedido,tipo}'='escolha' and v::text not like '%agulha%';
 begin perform public.rpg9_fluxos(s.id,c.id,'responder',p); assert false; exception when raise_exception then null; end;
 reset role;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 perform public.rpg9_fluxos(s.id,c.id,'pausar',jsonb_build_object('id',z,'revisao',3));
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 begin perform public.rpg9_fluxos(s.id,c.id,'responder',jsonb_build_object('id',z,'revisao',4,'resposta','sim')); assert false; exception when raise_exception then null; end;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 perform public.rpg9_fluxos(s.id,c.id,'retomar',jsonb_build_object('id',z,'revisao',4));
 perform public.rpg9_fluxos(s.id,c.id,'arbitrar',jsonb_build_object('id',z,'revisao',5,'resposta','nao'));
 assert (select situacao='concluida' and passos @> '[{"manual":true}]' from rpg9.fluxo_execucoes where id=z);
 -- Copia o modelo. Dados extremos tornam determinísticos os dois ramos da rolagem.
 novo:=gen_random_uuid();
 update rpg9.mesas set faces_dado=7 where sala_id=s.id;
 for i in 1..4 loop
  g:=jsonb_set(jsonb_set(m.grafo,'{blocos,4,nd}',to_jsonb(case when i=1 then 9999 else 1 end)),'{blocos,4,pa}','1');
  g:=jsonb_set(g,'{blocos,0,fonte}','"manual"');
  if i<=2 then
   perform public.rpg9_fluxos(s.id,c.id,'salvar',jsonb_build_object('id',novo,'revisao',(i-1)*2,'grafo',g,'nome','Cópia'));
   perform public.rpg9_fluxos(s.id,c.id,'ativar',jsonb_build_object('id',novo,'revisao',2*i-1));
  end if;
  if i=3 then
   select rpg9.receber_no_inventario(f.id,ca,1) into ok from rpg9.cartas ca where id=chave;
   assert ok;
  end if;
  pedido:=gen_random_uuid();
  p:=jsonb_build_object('id',novo,'revisao',least(i*2,4),'pedido',pedido,'ficha',f.id,'passo',i=4);
  perform public.rpg9_fluxos(s.id,c.id,'iniciar',p);
  perform public.rpg9_fluxos(s.id,c.id,'iniciar',p);
  assert (select count(*)=i from rpg9.fluxo_execucoes where modelo=novo);
  if i=4 then
   assert (select situacao='pausada' from rpg9.fluxo_execucoes where id=pedido);
   perform public.rpg9_fluxos(s.id,c.id,'cancelar',jsonb_build_object('id',pedido,'revisao',2));
   assert (select situacao='cancelada' from rpg9.fluxo_execucoes where id=pedido);
   exit;
  end if;
  perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
  perform public.rpg9_fluxos(s.id,c.id,'responder',jsonb_build_object('id',pedido,'revisao',2,'resposta','continuar'));
  if i<3 then
   v:=public.rpg9_fluxos(s.id,c.id,'responder',jsonb_build_object('id',pedido,'revisao',3,'resposta','sim'));
   assert v#>>'{execucoes,0,pedido,tipo}'='teste';
   p:=jsonb_build_object('id',pedido,'revisao',4,'resposta','rolar');
   update rpg9.mesas set faces_dado=20 where sala_id=s.id;
   update public.salas set dado_modo='bloqueado' where id=s.id;
   begin perform public.rpg9_fluxos(s.id,c.id,'responder',p); assert false; exception when raise_exception then null; end;
   update public.salas set dado_modo='livre' where id=s.id;
   if i=2 then
    insert into rpg9.bloqueios_cartas(sala_id,ficha_id,carta_id) values(s.id,f.id,premio);
    begin perform public.rpg9_fluxos(s.id,c.id,'responder',p); assert false; exception when raise_exception then null; end;
    assert (select pa=f.pa-1 from rpg9.fichas where id=f.id);
    assert not exists(select from rpg9.fluxo_premios where modelo=novo);
    delete from rpg9.bloqueios_cartas where ficha_id=f.id and carta_id=premio;
   end if;
   v:=public.rpg9_fluxos(s.id,c.id,'responder',p);
   assert v#>>'{execucoes,0,retorno,teste,faces}'='7';
   begin perform public.rpg9_fluxos(s.id,c.id,'responder',p); assert false; exception when raise_exception then null; end;
   update rpg9.mesas set faces_dado=7 where sala_id=s.id;
  end if;
  perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
  select * into strict x from rpg9.fluxo_execucoes where id=pedido;
  assert x.atual=case when i=1 then 'ferida' else 'aberto' end;
  assert (select pa=f.pa-least(i,2) and (forcas#>>'{FV,atual}')::int=(f.forcas#>>'{FV,atual}')::int-1 from rpg9.fichas where id=f.id);
  if i=3 then assert x.passos @> '[{"entregue":false}]' and not x.passos @> '[{"tipo":"teste"}]'; end if;
 end loop;
 assert (select quantidade=qtd+1 from rpg9.vinculos where ficha_id=f.id and carta_id=premio);
 assert (select count(*)=1 from rpg9.fluxo_premios where modelo=novo);
 assert exists(select from rpg9.fluxo_execucoes where modelo=novo and grafo#>>'{blocos,4,nd}'='9999' and versao=2);
 perform public.rpg9_fluxos(s.id,c.id,'desativar',jsonb_build_object('id',novo,'revisao',4));
 assert not (select ativo from rpg9.fluxos where id=novo);
end $teste$;
rollback;
