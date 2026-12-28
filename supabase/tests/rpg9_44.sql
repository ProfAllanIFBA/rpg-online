-- Somente no Laboratório. Cenário e histórico sintético são revertidos juntos.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.cmd44(s uuid,c uuid,d jsonb,a text default 'historico') returns jsonb language sql as $$
 select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;
do $teste$
declare
 s public.salas; c rpg9.cenas; b rpg9.cenas; f rpg9.fichas; npc rpg9.fichas; novo rpg9.fichas;
 golpe rpg9.cartas; carta uuid; ctx jsonb; v jsonb; p jsonb; q jsonb; w jsonb; z jsonb;
 a rpg9.acoes_cartas; modo44 text; antes int; dano int; rev int; ref bigint; h bigint; outro bigint; efeito uuid; concorrente jsonb; fora uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Maré A · Cais das marés · 40';
 select * into strict b from rpg9.cenas where sala_id=s.id and nome='Maré B · Cais das marés · 40';
 select * into strict npc from rpg9.fichas where sala_id=s.id and nome='Maré A · Sentinela de sal · 40';
 select * into strict novo from rpg9.fichas where sala_id=s.id and nome='Maré B · Sentinela de sal · 40';
 select * into strict golpe from rpg9.cartas where sala_id=s.id and basica and nome='Golpe desarmado (soco ou chute)';
 select id into strict carta from rpg9.cartas where sala_id=s.id and nome='Maré A · Chave das marés · 39';
 assert (select bool_and(relrowsecurity) from pg_class where oid in ('rpg9.operacoes'::regclass,'rpg9.previas'::regclass));
 assert not has_table_privilege('authenticated','rpg9.operacoes','select') and not has_table_privilege('anon','rpg9.previas','insert')
  and not has_function_privilege('authenticated','rpg9.motor_43(uuid,text,jsonb)','execute');
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 update rpg9.elenco set participa=false,visivel=false where ficha_id in (f.id,novo.id);
 perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',c.id,'revisao',c.revisao,'nome',c.nome,
    'estado','aberta','fichas',jsonb_build_array(f.id,npc.id,novo.id)));
 ctx:=jsonb_build_object('cena_id',c.id,'sessao_id',rpg9.sessao_ativa(s.id),'cena_acoes',(select cena_acoes from rpg9.mesas where sala_id=s.id),'turno',c.turno);
 perform public.rpg9_operar(s.id,'regras_dado','{"faces_dado":7}');
 antes:=(f.forcas#>>'{FV,atual}')::int;
 foreach modo44 in array array['manual','hibrido','maximo'] loop
 begin
  update rpg9.cartas set uso=jsonb_build_object('consequencia',case when modo44='manual' then '{"reserva_dano":"FV"}'::jsonb
   else '{"reserva_dano":"FV","titulo":"Abalo 44","duracao":3,"restricoes":{"movimento":true}}'::jsonb end),max_usos_turno=1 where id=golpe.id;
  perform pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('escopo','mesa','mecanismo','todos','nivel',modo44,'revisao',rpg9.auto_revisao(s.id)),'automacao_configurar');
  select revisao into rev from rpg9.fichas where id=npc.id;
  perform pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('ficha_id',npc.id,'revisao',rev,'acoes',jsonb_build_array(
    jsonb_build_object('id',golpe.id,'revisao',golpe.revisao,'rolar',true,'alvo_id',f.id,'atributo_defesa','A'))),'usar_cartas');
  select * into strict a from rpg9.acoes_cartas where cena_id=c.id and ficha_id=npc.id and situacao='pendente';
  assert a.dados->>'faces_dado'='7' and a.custo->>'PA'='1';
  z:=rpg9.intervencao_estado(s.id,npc.id,null);
  assert (z->>'pa')::int=npc.pa-1;
  select revisao into rev from rpg9.fichas where id=f.id;
  v:=ctx||jsonb_build_object('pedido',gen_random_uuid(),'ficha_id',f.id,'revisao',rev,'operacao','valores','dados',
   jsonb_build_object('forcas',jsonb_build_object('FV',antes-2)));
  set local role authenticated;
  perform pg_temp.cmd44(s.id,c.id,v,'intervencao_rapida');
  w:=pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('acao','listar','tipo','intervencao','origem','manual','ficha',f.id,'inicio',now()-interval '1 hour'));
  ref:=(w#>>'{itens,0,id}')::bigint; assert ref is not null;
  v:=ctx||jsonb_build_object('id',ref,'acao','prever','modo','desfazer');
  p:=pg_temp.cmd44(s.id,c.id,v);
  assert (p#>>'{mudancas,0,depois}')::int=antes;
  concorrente:=pg_temp.cmd44(s.id,c.id,v);
  q:=ctx||jsonb_build_object('id',ref,'acao','confirmar','pedido',p->'pedido','motivo','Teste de FV');
  perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
  begin perform pg_temp.cmd44(s.id,c.id,ctx||'{"acao":"listar"}'); raise assert_failure; exception when insufficient_privilege then null; end;
  begin perform pg_temp.cmd44(s.id,c.id,q); raise assert_failure; exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
  begin perform pg_temp.cmd44(s.id,b.id,v); raise assert_failure; exception when insufficient_privilege or raise_exception then null; end;
  begin perform pg_temp.cmd44(s.id,c.id,v||jsonb_build_object('sessao_id',gen_random_uuid())); raise assert_failure; exception when insufficient_privilege then null; end;
  begin perform pg_temp.cmd44(s.id,c.id,q||'{"motivo":"  "}'); raise assert_failure; exception when raise_exception then null; end;
  begin perform pg_temp.cmd44(s.id,c.id,q||'{"delta":8}'); raise assert_failure; exception when raise_exception then null; end;
  perform pg_temp.cmd44(s.id,c.id,q);
  begin perform pg_temp.cmd44(s.id,c.id,q||jsonb_build_object('pedido',concorrente->'pedido')); raise assert_failure; exception when raise_exception then null; end;
  assert pg_temp.cmd44(s.id,c.id,q)->>'reenvio'='true';
  begin perform pg_temp.cmd44(s.id,c.id,q||'{"motivo":"Divergente"}'); raise assert_failure; exception when raise_exception then null; end;
  begin perform pg_temp.cmd44(s.id,c.id,v); raise assert_failure; exception when raise_exception then null; end;
  reset role;
  assert (select (forcas#>>'{FV,atual}')::int=antes from rpg9.fichas where id=f.id);
  assert (select to_jsonb(x)=to_jsonb(a) from rpg9.acoes_cartas x where id=a.id) and rpg9.auto_origem(s.id,'acoes_cartas',a.id)=1;
  assert rpg9.intervencao_estado(s.id,npc.id,null)=z;
  perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
  perform pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('id',a.id,'resposta','receber'),'responder_ataque');
  perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
  if modo44<>'maximo' then
   perform pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('id',a.id,'alvos',jsonb_build_array(f.id),'decisao','aplicar'),'resolver_acao');
  end if;
  select * into strict a from rpg9.acoes_cartas where id=a.id and situacao='aplicada';
  dano:=(a.dados->>'dano_recebido')::int; assert dano>0;
  select id into strict h from rpg9.operacoes where sala_id=s.id and recurso=a.id and tipo='acoes_cartas' and depois->>'situacao'='aplicada';
  assert (select (origem='automática')=(modo44='maximo') from rpg9.operacoes where id=h);
  v:=ctx||jsonb_build_object('id',h,'acao','prever','modo','redirecionar','destino',novo.id);
  select id into fora from rpg9.fichas where sala_id<>s.id and tipo='jogador' limit 1;
  if fora is not null then
   begin perform pg_temp.cmd44(s.id,c.id,v||jsonb_build_object('destino',fora)); raise assert_failure; exception when raise_exception then null; end;
  end if;
  begin perform pg_temp.cmd44(s.id,c.id,v||jsonb_build_object('destino',f.id)); raise assert_failure; exception when raise_exception then null; end;
  -- Uma cura posterior não autoriza ultrapassar o máximo nem cobrar novamente o atacante.
  begin
   update rpg9.fichas set forcas=jsonb_set(forcas,'{FV,atual}',forcas#>'{FV,maximo}'),revisao=revisao+1 where id=f.id;
   p:=pg_temp.cmd44(s.id,c.id,v);
   assert p#>>'{mudancas,0,depois}'=f.forcas#>>'{FV,maximo}' and p#>>'{mudancas,0,antes}'=p#>>'{mudancas,0,depois}';
   raise sqlstate 'X4402';
  exception when sqlstate 'X4402' then null; end;
  p:=pg_temp.cmd44(s.id,c.id,v);
  assert (p#>>'{mudancas,0,depois}')::int=antes and (p#>>'{mudancas,1,depois}')::int=(novo.forcas#>>'{FV,atual}')::int-dano;
  q:=ctx||jsonb_build_object('id',h,'acao','confirmar','pedido',p->'pedido','motivo','Alvo errado');
  if modo44<>'manual' then
   -- Perda independente. A prévia antiga deve falhar e a nova preserva essa perda.
   select revisao into rev from rpg9.fichas where id=f.id;
   perform pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('pedido',gen_random_uuid(),'ficha_id',f.id,'revisao',rev,
    'operacao','valores','dados',jsonb_build_object('forcas',jsonb_build_object('FV',antes-dano-1))),'intervencao_rapida');
   begin perform pg_temp.cmd44(s.id,c.id,q); raise assert_failure; exception when raise_exception then assert sqlerrm like '%prévia%'; end;
   p:=pg_temp.cmd44(s.id,c.id,v);
   assert (p#>>'{mudancas,0,depois}')::int=antes-1 and p#>>'{efeito,titulo}'='Abalo 44';
   q:=q||jsonb_build_object('pedido',p->'pedido');
  end if;
  outro:=(pg_temp.cmd44(s.id,c.id,q)->>'id')::bigint;
  assert pg_temp.cmd44(s.id,c.id,q)->>'reenvio'='true';
  begin perform pg_temp.cmd44(s.id,c.id,v); raise assert_failure; exception when raise_exception then null; end;
  assert (select (forcas#>>'{FV,atual}')::int=antes-(modo44<>'manual')::int from rpg9.fichas where id=f.id);
  assert (select (forcas#>>'{FV,atual}')::int=(novo.forcas#>>'{FV,atual}')::int-dano from rpg9.fichas where id=novo.id);
  assert (select to_jsonb(x)=to_jsonb(a) from rpg9.acoes_cartas x where id=a.id) and rpg9.intervencao_estado(s.id,npc.id,null)=z;
  if modo44<>'manual' then assert exists(select from rpg9.efeitos_alvos where efeito_id=a.efeito_id and ficha_id=novo.id and not encerrado); end if;
  perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
  w:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
  assert not (w?'historico') and not(w?'automacao') and exists(select from jsonb_array_elements(w->'fichas') j
   where j->>'id'=f.id::text and (j#>>'{forcas,FV,atual}')::int=antes-(modo44<>'manual')::int);
  perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
  -- Compensação sucessiva ligada à anterior, condição avulsa e inventário.
  v:=ctx||jsonb_build_object('id',outro,'acao','prever','modo','ajustar','ficha',f.id,'campo','PA','delta',1);
  p:=pg_temp.cmd44(s.id,c.id,v);
  perform pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('id',outro,'acao','confirmar','pedido',p->'pedido','motivo','PA arbitrado'));
  assert (select pa=f.pa+1 and usos_cartas_turno=f.usos_cartas_turno from rpg9.fichas where id=f.id);
  w:=pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('id',outro,'acao','detalhe'));
  assert w#>>'{registro,referencia}'=h::text and jsonb_array_length(w->'vinculos')>=2;
  efeito:=gen_random_uuid();
  select revisao into rev from rpg9.fichas where id=f.id;
  perform pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('pedido',efeito,'ficha_id',f.id,'revisao',rev,'operacao','aplicar',
    'dados','{"titulo":"Cegueira 44","duracao":3,"ajustes":{"modificador":{"P":-1}}}'::jsonb),'intervencao_rapida');
  select id into strict ref from rpg9.operacoes where recurso=efeito and tipo='intervencao';
  p:=pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('id',ref,'acao','prever','modo','encerrar','ficha',f.id));
  perform pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('id',ref,'acao','confirmar','pedido',p->'pedido','motivo','Retirar condição'));
  assert (select encerrado from rpg9.efeitos_alvos where efeito_id=efeito and ficha_id=f.id);
  select revisao into rev from rpg9.fichas where id=f.id;
  perform pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('pedido',gen_random_uuid(),'ficha_id',f.id,'revisao',rev,'operacao','conceder',
    'dados',jsonb_build_object('carta_id',carta)),'intervencao_rapida');
  select max(id) into ref from rpg9.operacoes where recurso=carta and tipo='vinculos' and sala_id=s.id;
  assert ref is not null;
  begin perform pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('id',ref,'acao','prever','modo','desfazer')); raise assert_failure; exception when raise_exception then null; end;
  assert (select count(*)=1 from rpg9.operacoes where referencia=h) and (select count(*)=1 from rpg9.operacoes where referencia=outro);
  z:=rpg9.intervencao_estado(s.id,f.id,null);
  p:=pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('id',ref,'acao','prever','modo','anotar'));
  perform pg_temp.cmd44(s.id,c.id,ctx||jsonb_build_object('id',ref,'acao','confirmar','pedido',p->'pedido','motivo','Arbitragem sem retirar item'));
  assert rpg9.intervencao_estado(s.id,f.id,null)=z and exists(select from rpg9.operacoes where tipo='anotar' and referencia=ref);
  raise sqlstate 'X4401';
 exception when sqlstate 'X4401' then null; end;
 end loop;
end $teste$;
select '44 · três níveis, ataque, compensação, contexto, sigilo e idempotência' resultado;
rollback;
