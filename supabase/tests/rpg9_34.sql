-- Ensaio reversível, usando a identidade do convidado e a ficha existentes.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare s public.salas; f rpg9.fichas; outro rpg9.fichas;
 moeda uuid:=gen_random_uuid(); m uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); mal uuid:=gen_random_uuid();
 esc uuid:=gen_random_uuid(); req jsonb; proposta uuid:=gen_random_uuid(); h uuid:=gen_random_uuid(); r jsonb; base_xp int;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict outro from rpg9.fichas where sala_id=s.id and nome='Allan2';
 select xp into base_xp from rpg9.xp_saldos where ficha_id=f.id;
 insert into rpg9.cartas(id,sala_id,nome,tipo,texto,uso) values
 (c,s.id,'Ensaio 34 · Medalhão','Item','Teste de comércio','{"nivel_minimo":99}'),
 (mal,s.id,'Ensaio 34 · Maldição','Item','Vínculo ao receber','{"vinculo_obrigatorio":"receber"}'),
 (esc,s.id,'Ensaio 34 · Escudo','Proteção','Estrutura 5','{"estrutura":5}');
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 perform public.rpg9_alterar_comercio(s.id,'moeda',jsonb_build_object('id',moeda,'nome','Ensaio 34','ativa',true,'revisao',0));
 perform public.rpg9_alterar_comercio(s.id,'mercador',jsonb_build_object('id',m,'nome','Ensaio 34','visivel',false,'aprovar',false,'revisao',0));
 foreach esc in array array[c,mal,esc] loop
  perform public.rpg9_alterar_comercio(s.id,'produto',jsonb_build_object('id',esc,'mercador_id',m,'moeda_id',moeda,
    'quantidade',1,'compra',5,'venda',3,'ativo',true,'revisao',0));
 end loop;
 perform public.rpg9_alterar_comercio(s.id,'ajuste',jsonb_build_object('id',h,'ficha_id',f.id,'moeda_id',moeda,'delta',10,'motivo','Crédito experimental'));
 reset role;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 r:=public.rpg9_comercio(s.id,f.id);
 assert not exists(select from jsonb_array_elements(r->'mercadores') x where x->>'id'=m::text);
 begin perform public.rpg9_alterar_comercio(s.id,'moeda',jsonb_build_object('id',moeda)); raise assert_failure;
 exception when insufficient_privilege then null; end;
 begin perform public.rpg9_comercio(s.id,outro.id); raise assert_failure; exception when raise_exception then assert sqlerrm like '%indisponível%'; end;
 assert not has_table_privilege('authenticated','rpg9.comercio_saldos','SELECT');
 assert not has_function_privilege('authenticated','rpg9.comercio_finalizar(uuid,uuid)','EXECUTE');
 req:=jsonb_build_object('id',gen_random_uuid(),'ficha_id',f.id,'mercador_id',m,'carta_id',c,'revisao',1,'revisao_mercador',2);
 begin perform public.rpg9_alterar_comercio(s.id,'comprar',req); raise assert_failure; exception when raise_exception then assert sqlerrm like '%Mercador%'; end;
 reset role;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 perform public.rpg9_alterar_comercio(s.id,'mercador',jsonb_build_object('id',m,'nome','Ensaio 34','visivel',true,'aprovar',false,'revisao',1));
 reset role;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 assert public.rpg9_alterar_comercio(s.id,'comprar',req)->>'estado'='concluida';
 assert public.rpg9_alterar_comercio(s.id,'comprar',req)->>'estado'='concluida';
 begin perform public.rpg9_alterar_comercio(s.id,'comprar',req||jsonb_build_object('id',gen_random_uuid(),'revisao',2)); raise assert_failure;
 exception when raise_exception then assert sqlerrm like '%Estoque%'; end;
 reset role;
 assert (select saldo=5 from rpg9.comercio_saldos where ficha_id=f.id and moeda_id=moeda);
 assert (select quantidade=1 and no_monte and not descartada from rpg9.vinculos where ficha_id=f.id and carta_id=c);
 assert (select quantidade=0 from rpg9.comercio_estoques where mercador_id=m and carta_id=c);
 set local role authenticated;
 assert public.rpg9_alterar_comercio(s.id,'vender',req||jsonb_build_object('id',gen_random_uuid(),'revisao',2))->>'estado'='concluida';
 begin perform public.rpg9_alterar_comercio(s.id,'vender',req||jsonb_build_object('id',gen_random_uuid(),'revisao',3)); raise assert_failure;
 exception when raise_exception then assert sqlerrm like '%Venda indevida%'; end;
 req:=req||jsonb_build_object('id',proposta,'revisao',3,'tipo','compra','preco',2,'motivo','Oferta experimental');
 assert public.rpg9_alterar_comercio(s.id,'negociar',req)->>'estado'='pendente';
 begin perform public.rpg9_alterar_comercio(s.id,'aprovar',jsonb_build_object('id',proposta)); raise assert_failure;
 exception when insufficient_privilege then null; end;
 reset role;
 assert (select saldo=8 from rpg9.comercio_saldos where ficha_id=f.id and moeda_id=moeda);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 assert public.rpg9_alterar_comercio(s.id,'aprovar',jsonb_build_object('id',proposta))->>'estado'='concluida';
 assert public.rpg9_alterar_comercio(s.id,'aprovar',jsonb_build_object('id',proposta))->>'estado'='concluida';
 reset role;
 assert (select saldo=6 from rpg9.comercio_saldos where ficha_id=f.id and moeda_id=moeda);
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 perform public.rpg9_alterar_comercio(s.id,'comprar',req||jsonb_build_object('id',gen_random_uuid(),'carta_id',mal,'revisao',1));
 begin perform public.rpg9_alterar_comercio(s.id,'vender',req||jsonb_build_object('id',gen_random_uuid(),'carta_id',mal,'revisao',2)); raise assert_failure;
 exception when raise_exception then assert sqlerrm like '%Venda indevida%'; end;
 begin perform public.rpg9_alterar_comercio(s.id,'comprar',req||jsonb_build_object('id',gen_random_uuid(),'carta_id',esc,'revisao',1)); raise assert_failure;
 exception when raise_exception then assert sqlerrm like '%Saldo insuficiente%'; end;
 r:=public.rpg9_comercio(s.id,f.id);
 assert exists(select from jsonb_array_elements(r->'fichas'->0->'saldos') x where x->>'id'=moeda::text and x->>'saldo'='1');
 assert exists(select from jsonb_array_elements(public.estado_da_mesa(s.id)->'fichas') j where j->>'id'=f.id::text and j->'comercio_saldos' @> jsonb_build_array(jsonb_build_object('id',moeda,'saldo',1)));
 assert exists(select from jsonb_array_elements(public.mesa_exportar_campanha(s.id)->'comercio'->'historico') x where x->>'id'=proposta::text);
 reset role;
 assert (select vinculo_obrigatorio='receber' from rpg9.vinculos where ficha_id=f.id and carta_id=mal);
 assert (select quantidade=1 from rpg9.comercio_estoques where mercador_id=m and carta_id=esc);
 assert (select nivel=f.nivel and pontos_evolucao=f.pontos_evolucao and pa=f.pa from rpg9.fichas where id=f.id);
 assert (select xp is not distinct from base_xp from rpg9.xp_saldos where ficha_id=f.id);
end $teste$;
rollback;
