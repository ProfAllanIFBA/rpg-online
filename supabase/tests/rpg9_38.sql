-- Após o piloto 38. Cada ramo é ensaiado e revertido, inclusive se o piloto já foi jogado.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare s public.salas; f rpg9.fichas; c rpg9.cenas; d rpg9.dialogos; m rpg9.mundo_decisoes; p jsonb; v jsonb; q jsonb;
 idx int; porta uuid; a uuid; dep uuid:=gen_random_uuid(); anterior jsonb; b boolean; escolhido text; form jsonb; mov jsonb; resposta jsonb;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 select * into strict d from rpg9.dialogos where cena_id=c.id and enunciado='O destino do vale · Etapa 38';
 select * into strict m from rpg9.mundo_decisoes where sala_id=s.id and nome=d.enunciado;
 select id,origem into strict porta,a from rpg9.saidas where cena_id=c.id and nome='Passagem dos rebeldes · 38';
 update rpg9.exploracoes set atual=a where cena_id=c.id;
 update rpg9.dialogos set estado='aberto',ficha_id=null,decisao=null,resultado=null where id=d.id;
 update rpg9.mundo_decisoes set resultado=null where sala_id=s.id and id=m.id;
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 form:=jsonb_build_object('id',dep,'nome','RAMO RESERVADO','ativa',true,'anterior',m.id,'exige',m.opcoes->0->>'nome','revisao',0,
 'opcoes','[{"nome":"Continuação","efeitos":[]}]'::jsonb);
 perform public.rpg9_alterar_mundo(s.id,'salvar',form);
 begin perform public.rpg9_alterar_mundo(s.id,'salvar',to_jsonb(m)||jsonb_build_object('anterior',dep,'exige','Continuação')); raise assert_failure;
 exception when raise_exception then assert sqlerrm='Dependência circular.'; end;
 begin perform public.rpg9_alterar_mundo(s.id,'aplicar',jsonb_build_object('id',dep,'pedido',gen_random_uuid(),'revisao',1,'resultado','Continuação')); raise assert_failure;
 exception when raise_exception then assert sqlerrm like 'Decisão anterior%'; end;
 begin perform public.rpg9_alterar_mundo(s.id,'ajuste',jsonb_build_object('pedido',gen_random_uuid(),'motivo','Inválido','efeitos',
  jsonb_build_array(m.opcoes#>'{0,efeitos,0}',jsonb_build_object('alvo','missao:'||gen_random_uuid(),'valor','true')))); raise assert_failure;
 exception when raise_exception then assert sqlerrm like 'Alvo indisponível%'; end;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 assert not has_table_privilege('authenticated','rpg9.mundo_decisoes','select');
 assert not has_table_privilege('anon','rpg9.mundo_historico','select');
 assert not has_function_privilege('authenticated','rpg9.mundo_evento(uuid,text,uuid,uuid,boolean,uuid)','execute');
 begin perform public.rpg9_alterar_mundo(s.id,'salvar',form); raise assert_failure; exception when insufficient_privilege then null; end;
 begin perform public.rpg9_mundo(gen_random_uuid()); raise assert_failure; exception when raise_exception then assert sqlerrm like 'Você não pertence%'; end;
 for idx in 0..1 loop
  begin
   b:=idx=0; escolhido:=m.opcoes->idx->>'nome';
   resposta:=jsonb_build_object('p_acao','escolher_dialogo','p_dados',jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id,'id',d.id,'revisao',d.revisao,'ficha_id',f.id,'opcao_id',d.opcoes->idx->>'id'));
   perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',resposta);
   begin perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',resposta); raise assert_failure;
   exception when raise_exception then null; end;
   v:=public.rpg9_mundo(s.id);
   assert v->'avisos' @> jsonb_build_array(m.opcoes->idx->>'aviso'), 'Aviso';
   assert not v?'decisoes' and not v?'historico' and not v?'alvos' and v::text not like '%RAMO RESERVADO%';
   assert public.mesa_exportar_campanha(s.id)->'mundo'=v;
   assert exists(select from jsonb_array_elements(public.rpg9_reputacao(s.id)->'relacoes') x where x->>'nome'='Guarda do Vale · 38' and x->>'disposicao'=(case when b then 'hostil' else 'aliada' end)), 'Disposição';
   select x->'produtos'->0 into strict q from jsonb_array_elements(public.rpg9_comercio(s.id,f.id)->'mercadores') x where x->>'nome'='Armazém da Guarda · 38';
   assert (q->>'compra',q->>'venda')=(case when b then '6' else '2' end,case when b then '1' else '3' end),'Preço';
   v:=public.rpg9_diario(s.id);
   assert (v::text like '%Evacuar o refúgio%')=b and (v::text like '%Proteger a muralha%')<>b,'Missão';
   v:=public.rpg9_na_cena(s.id,c.id,'rpg9_cena','{}')->'exploracao';
   assert (v::text like '%Passagem dos rebeldes%')=b,'Saída';
   mov:=jsonb_build_object('acao','seguir','id',porta,'origem',a,'revisao',v->'revisao');
   begin perform public.rpg9_na_cena(s.id,c.id,'rpg9_explorar',mov); assert b;
   exception when raise_exception then assert not b and sqlerrm='Caminho indisponível.'; end;
   perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
   v:=public.rpg9_mundo(s.id);
   assert v#>>'{historico,0,resultado}'=escolhido and jsonb_array_length(v#>'{historico,0,efeitos}')=4;
   assert not (v#>'{historico,0}')?'autor' and v#>>'{historico,0,responsavel}' is not null;
   p:=jsonb_build_object('pedido',gen_random_uuid(),'id',m.id,'revisao',m.revisao+1,'resultado',m.opcoes->0->>'nome','motivo','Correção');
   perform public.rpg9_alterar_mundo(s.id,'aplicar',p);
   perform public.rpg9_alterar_mundo(s.id,'aplicar',p);
   begin perform public.rpg9_alterar_mundo(s.id,'aplicar',p||'{"motivo":"conflito"}'); raise assert_failure; exception when raise_exception then assert sqlerrm='Pedido reutilizado.'; end;
   assert jsonb_array_length(public.rpg9_mundo(s.id)->'historico')=jsonb_array_length(v->'historico')+1;
   assert public.rpg9_mundo(s.id)#>>'{historico,0,anterior}'=escolhido;
   perform public.rpg9_alterar_mundo(s.id,'aplicar',jsonb_build_object('id',dep,'pedido',gen_random_uuid(),'revisao',1,'resultado','Continuação'));
   reset role;
   perform rpg9.mundo_evento(s.id,'dialogo',d.id,(d.opcoes->idx->>'id')::uuid,true,f.id);
   assert (select revisao from rpg9.mundo_decisoes where sala_id=s.id and id=m.id)=m.revisao+2;
   raise sqlstate 'Z0038';
  exception when sqlstate 'Z0038' then null; end;
 end loop;
end $teste$;
rollback;
