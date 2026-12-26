-- Ensaio reversível da identificação, com as identidades reais de mestre/convidado.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare s public.salas; f rpg9.fichas; outro rpg9.fichas; k uuid; rar uuid:=gen_random_uuid();
 moeda uuid:=gen_random_uuid(); m uuid:=gen_random_uuid(); p uuid:=gen_random_uuid(); ef int; r jsonb; v jsonb; config jsonb; mov jsonb; req jsonb; delta bigint; antes bigint;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict outro from rpg9.fichas where sala_id=s.id and nome='Allan2';
 -- Apenas no ensaio: evitar interferência dos turnos e do dado de outros pilotos.
 update rpg9.mesas set turnos_ativos=false,modo_monte='escolha',faces_dado=7 where sala_id=s.id;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 k:=(public.rpg9_operar(s.id,'carta',jsonb_build_object('codigo','e35-'||left(gen_random_uuid()::text,15),
   'nome','Anel opaco · ensaio 35','texto','Anel de metal escuro. Equipar em um espaço de anel.','tipo','Item','pa',0,'limite_uso','livre',
   'uso','{"empunhar":true,"local_equipamento":{"espaco":"aneis","ocupa":1},"vinculo_obrigatorio":"equipar"}'::jsonb,
   'efeito_equipado','{"C":-1}'::jsonb))->>'id')::uuid;
 perform public.rpg9_alterar_identificacao(s.id,'raridade',jsonb_build_object('id',rar,'nome','Raridade temporária 35','ordem',1,'revisao',0));
 config:=jsonb_build_object('carta_id',k,'raridade_id',rar,'nome_real','IDENTIDADE-OCULTA-35','parcial','PISTA-PARCIAL-35','completo','SEGREDO-COMPLETO-35',
  'atributo','I','nd_parcial',99999,'nd_completo',-99999,'ocultar_vinculo',true,'ocultar_passivo',true,'revisao',0);
 perform public.rpg9_alterar_identificacao(s.id,'configurar',config);
 perform public.rpg9_alterar_comercio(s.id,'moeda',jsonb_build_object('id',moeda,'nome','Ensaio 35','ativa',true,'revisao',0));
 perform public.rpg9_alterar_comercio(s.id,'mercador',jsonb_build_object('id',m,'nome','Ensaio 35','visivel',true,'aprovar',false,'revisao',0));
 perform public.rpg9_alterar_comercio(s.id,'produto',jsonb_build_object('id',k,'mercador_id',m,'moeda_id',moeda,'quantidade',1,'compra',1,'venda',1,'ativo',true,'revisao',0));
 perform public.rpg9_alterar_comercio(s.id,'ajuste',jsonb_build_object('id',gen_random_uuid(),'ficha_id',f.id,'moeda_id',moeda,'delta',2,'motivo','Crédito experimental'));
 reset role;
 update rpg9.cartas set imagem='data:image/jpeg;base64,AA==',miniatura='data:image/jpeg;base64,AA==' where id=k;
 select numero into strict ef from rpg9.efeitos where sala_id=s.id and carta_id=k and not fim_manual;
 select a.delta into antes from rpg9.ajuste_por_efeitos(s.id,f.id,'C') a;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 assert not has_table_privilege('authenticated','rpg9.identificacao_itens','select');
 assert not has_table_privilege('authenticated','rpg9.identificacao_conhecimentos','select');
 assert not has_function_privilege('authenticated','rpg9.projetar_item(uuid,uuid,jsonb,boolean,uuid)','execute');
 begin perform public.rpg9_identificacao(s.id,outro.id); raise assert_failure; exception when raise_exception then null; end;
 begin perform public.rpg9_alterar_identificacao(s.id,'revelar',jsonb_build_object('carta_id',k,'ficha_id',f.id,'nivel',2)); raise assert_failure; exception when insufficient_privilege then null; end;
 r:=public.rpg9_comercio(s.id,f.id);
 assert r::text not like '%IDENTIDADE-OCULTA-35%' and r::text not like '%PISTA-PARCIAL-35%' and r::text not like '%SEGREDO-COMPLETO-35%';
 req:=jsonb_build_object('id',gen_random_uuid(),'ficha_id',f.id,'mercador_id',m,'carta_id',k,'revisao',1,'revisao_mercador',1);
 assert public.rpg9_alterar_comercio(s.id,'comprar',req)->>'estado'='concluida';
 assert public.rpg9_alterar_comercio(s.id,'vender',req||jsonb_build_object('id',gen_random_uuid(),'revisao',2))->>'estado'='concluida';
 assert public.rpg9_alterar_comercio(s.id,'comprar',req||jsonb_build_object('id',gen_random_uuid(),'revisao',3))->>'estado'='concluida';
 assert public.rpg9_miniaturas_cena(s.id,array[k])='{}'::jsonb;
 r:=public.rpg9_carta(s.id,k);
 assert r->>'nome'='Anel opaco · ensaio 35' and not (r->'uso'?'vinculo_obrigatorio') and not (r?'efeito_equipado');
 assert r->'uso'?'local_equipamento';
 assert r::text not like '%SEGREDO-COMPLETO-35%' and not (r?'imagem');
 select j into v from jsonb_array_elements(public.estado_da_mesa(s.id)->'cartas') j where j->>'id'=k::text;
 assert v->'identificacao'->>'nivel'='0' and not (v->'uso'?'vinculo_obrigatorio');
 r:=public.mesa_exportar_campanha(s.id);
 assert r::text not like '%SEGREDO-COMPLETO-35%' and r::text not like '%IDENTIDADE-OCULTA-35%' and r::text not like '%PISTA-PARCIAL-35%';
 begin perform public.rpg9_consultar_efeito(s.id,ef); raise assert_failure; exception when raise_exception then null; end;
 r:=public.rpg9_identificacao(s.id,f.id);
 assert r->'itens'->0->>'nivel_conhecido'='0';
 assert r::text not like '%SEGREDO-COMPLETO-35%';
 -- O convidado realiza teste impossível e reenvio idempotente.
 req:=jsonb_build_object('id',p,'carta_id',k,'ficha_id',f.id,'nivel',1,'revisao',1);
 r:=public.rpg9_alterar_identificacao(s.id,'testar',req);
 assert r->>'sucesso'='false' and r->>'faces'='7' and (r->>'dado')::int between 1 and 7;
 assert public.rpg9_alterar_identificacao(s.id,'testar',req)=r;
 begin perform public.rpg9_alterar_identificacao(s.id,'testar',req||jsonb_build_object('id',gen_random_uuid())); raise assert_failure; exception when raise_exception then assert sqlerrm like '%tentativa%'; end;
 -- Equipar antes de conhecer: jogador executa operação existente; mestre poderá arbitrar.
 reset role;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 mov:=jsonb_build_object('ficha_id',f.id,'carta_id',k);
 perform public.rpg9_operar(s.id,'vinculo',mov||'{"movimento":"preparar"}');
 perform public.rpg9_operar(s.id,'vinculo',mov||'{"movimento":"empunhar"}');
 reset role;
 assert (select vinculo_obrigatorio='equipar' and empunhada from rpg9.vinculos where ficha_id=f.id and carta_id=k);
 select a.delta into delta from rpg9.ajuste_por_efeitos(s.id,f.id,'C') a;
 assert delta=antes-1;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 r:=public.estado_da_mesa(s.id);
 assert not exists(select from jsonb_array_elements(r->'efeitos') e where e->>'numero'=ef::text);
 assert public.rpg9_carta(s.id,k)->'identificacao'->>'nivel'='0';
 begin perform public.rpg9_operar(s.id,'vinculo',mov||'{"movimento":"desequipar"}'); raise assert_failure; exception when raise_exception then null; end;
 reset role;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 -- Transferência é recusada enquanto o vínculo permanece ativo.
 begin perform public.rpg9_operar(s.id,'vinculo',mov||jsonb_build_object('movimento','transferir','destino',outro.id)); raise assert_failure; exception when raise_exception then null; end;
 perform public.rpg9_alterar_identificacao(s.id,'configurar',config||'{"revisao":1,"nd_parcial":-99999}');
 reset role;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 req:=req||jsonb_build_object('id',gen_random_uuid(),'revisao',2);
 r:=public.rpg9_alterar_identificacao(s.id,'testar',req);
 assert r->>'sucesso'='true' and r->>'nivel'='1';
 begin perform public.rpg9_alterar_identificacao(s.id,'testar',req||jsonb_build_object('id',gen_random_uuid())); raise assert_failure; exception when raise_exception then assert sqlerrm like '%estágio%'; end;
 r:=public.rpg9_carta(s.id,k);
 assert r->>'nome'='Anel opaco · ensaio 35' and r->>'texto' like '%PISTA-PARCIAL-35%' and r::text not like '%SEGREDO-COMPLETO-35%' and not (r->'uso'?'vinculo_obrigatorio');
 r:=public.rpg9_alterar_identificacao(s.id,'testar',req||jsonb_build_object('id',gen_random_uuid(),'nivel',2));
 assert r->>'sucesso'='true' and r->>'nivel'='2';
 r:=public.rpg9_carta(s.id,k);
 assert r->>'nome'='IDENTIDADE-OCULTA-35' and r->>'texto' like '%SEGREDO-COMPLETO-35%' and r->'uso'->>'vinculo_obrigatorio'='equipar' and r->'efeito_equipado'->>'C'='-1';
 assert public.rpg9_miniaturas_cena(s.id,array[k])->>k::text='data:image/jpeg;base64,AA==';
 assert public.rpg9_identificacao(s.id,f.id)::text like '%SEGREDO-COMPLETO-35%';
 assert public.mesa_exportar_campanha(s.id)::text like '%SEGREDO-COMPLETO-35%';
 assert public.mesa_historico_chat(s.id,null,false)::text not like '%SEGREDO-COMPLETO-35%';
 reset role;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 perform public.rpg9_operar(s.id,'vinculo',mov||jsonb_build_object('movimento','liberar_vinculo','revisao',(select (j->>'revisao')::int from jsonb_array_elements(public.estado_da_mesa(s.id)->'fichas') j where j->>'id'=f.id::text)));
 perform public.rpg9_operar(s.id,'vinculo',mov||'{"movimento":"desequipar"}');
 perform public.rpg9_operar(s.id,'vinculo',mov||jsonb_build_object('movimento','transferir','destino',outro.id));
 reset role;
 assert (select nivel=2 from rpg9.identificacao_conhecimentos where sala_id=s.id and carta_id=k and ficha_id=f.id);
 assert not exists(select from rpg9.identificacao_conhecimentos where sala_id=s.id and carta_id=k and ficha_id=outro.id);
 assert (select quantidade=1 from rpg9.vinculos where ficha_id=outro.id and carta_id=k);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 perform public.rpg9_alterar_identificacao(s.id,'revelar',jsonb_build_object('carta_id',k,'ficha_id',outro.id,'nivel',1));
 reset role;
 assert (select nivel=1 from rpg9.identificacao_conhecimentos where sala_id=s.id and carta_id=k and ficha_id=outro.id);
end $teste$;
rollback;
