begin;
set local plpgsql.check_asserts=on;
create function pg_temp.c49(s uuid,c uuid,a text,d jsonb) returns jsonb language sql as $$
 select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;
do $teste$
<<teste>>
declare s public.salas; c rpg9.cenas; b rpg9.cenas; f rpg9.fichas; ctx jsonb; p jsonb; d jsonb; r jsonb; lote uuid:=gen_random_uuid(); t uuid; n int; sess uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Maré A · Cais das marés · 40';
 select * into strict b from rpg9.cenas where sala_id=s.id and nome='Maré B · Cais das marés · 40';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 assert not has_table_privilege('authenticated','rpg9.rolagens_fisicas','select') and
 not has_function_privilege('authenticated','rpg9.registrar_dado_fisico(public.salas,jsonb)','execute') and
 (select relrowsecurity from pg_class where oid='rpg9.rolagens_fisicas'::regclass);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 update rpg9.elenco set participa=false,visivel=false where ficha_id=f.id;
 perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',c.id,'revisao',c.revisao,'nome',c.nome,'estado','aberta','fichas',jsonb_build_array(f.id)));
 perform public.rpg9_operar(s.id,'regras_dado','{"faces_dado":7}');
 sess:=rpg9.sessao_ativa(s.id);ctx:=jsonb_build_object('sessao_id',sess,'cena_id',c.id);
 d:=jsonb_build_object('sessao_id',sess,'faces_esperadas',7,'dado_fisico',7,'bonus',2);
 p:=ctx||jsonb_build_object('pedido',gen_random_uuid(),'operacao','rolar','dados',d);
 set local role authenticated;
 r:=pg_temp.c49(s.id,c.id,'fisico_rolar',p);
 assert r::text like '%Dado físico%' and r::text like '%9%',r::text;
 assert pg_temp.c49(s.id,c.id,'fisico_rolar',p)=r;
 begin perform pg_temp.c49(s.id,c.id,'fisico_rolar',p||jsonb_build_object('dados',d||'{"bonus":3}')); raise assert_failure; exception when raise_exception then null; end;
 begin perform pg_temp.c49(s.id,c.id,'fisico_rolar',p||jsonb_build_object('pedido',gen_random_uuid(),'dados',d||'{"dado_fisico":8}')); raise assert_failure; exception when raise_exception then null; end;
 begin perform pg_temp.c49(s.id,c.id,'fisico_rolar',p||jsonb_build_object('pedido',gen_random_uuid(),'dados',d||'{"dado_fisico":1.5}')); raise assert_failure; exception when raise_exception then null; end;
 begin perform pg_temp.c49(s.id,c.id,'fisico_rolar',p||jsonb_build_object('pedido',gen_random_uuid(),'dados',d||'{"faces_esperadas":20}')); raise assert_failure; exception when sqlstate 'P9001' then null; end;
 begin perform pg_temp.c49(s.id,c.id,'fisico_rolar',p||jsonb_build_object('pedido',gen_random_uuid(),'cena_id',b.id)); raise assert_failure; exception when raise_exception then null; end;
 begin perform pg_temp.c49(s.id,c.id,'rolar',d); raise assert_failure; exception when raise_exception then null; end;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 begin perform pg_temp.c49(s.id,c.id,'fisico_rolar',p||jsonb_build_object('pedido',gen_random_uuid())); raise assert_failure; exception when insufficient_privilege or raise_exception then null; end;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 perform pg_temp.c49(s.id,c.id,'liberar_teste_direcionado',ctx||jsonb_build_object('lote',lote,'fichas',jsonb_build_array(f.id),
  'teste','{"titulo":"Teste físico 49","atributo":"P","nd":2,"bonus":0}'::jsonb));
 reset role;
 select id into strict t from rpg9.testes_direcionados where testes_direcionados.lote=teste.lote and ficha_id=f.id;
 -- O d7 do teste permanece mesmo depois de alterar o dado da mesa.
 perform public.rpg9_operar(s.id,'regras_dado','{"faces_dado":20}');
 p:=ctx||jsonb_build_object('pedido',gen_random_uuid(),'operacao','rolar_teste_direcionado','dados',ctx||jsonb_build_object('id',t,'faces_esperadas',7,'dado_fisico',7));
 set local role authenticated;
 r:=pg_temp.c49(s.id,c.id,'fisico_rolar',p);
 assert r::text like '%Dado físico%',r::text;
 assert pg_temp.c49(s.id,c.id,'fisico_rolar',p)=r;
 begin perform pg_temp.c49(s.id,c.id,'fisico_rolar',p||jsonb_build_object('pedido',gen_random_uuid())); raise assert_failure; exception when raise_exception then null; end;
 reset role;
 assert (select resultado->>'dado'='7' and resultado->>'faces_dado'='7' and resultado->>'origem_dado'='fisico' from rpg9.testes_direcionados where id=t);
 assert (select count(*)=2 from rpg9.rolagens_fisicas where sala_id=s.id and pedido in ((p->>'pedido')::uuid,(select pedido from rpg9.rolagens_fisicas where sala_id=s.id and operacao='rolar' order by criado_em desc limit 1)));
 assert pg_temp.c49(s.id,c.id,'rolar',jsonb_build_object('sessao_id',sess,'faces_esperadas',20,'bonus',0))::text not like '%Dado físico%';
end $teste$;
rollback;
