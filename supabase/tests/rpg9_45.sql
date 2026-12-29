-- Etapa 45: laboratório, dados e histórico revertidos.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.cmd45(s uuid,c uuid,d jsonb) returns jsonb language sql as $$
 select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao','improvisacao','p_dados',d))
$$;
do $teste$
declare s public.salas; c rpg9.cenas; f rpg9.fichas; npc rpg9.fichas; golpe rpg9.cartas; a rpg9.acoes_cartas;
 pid uuid; id2 uuid; obj uuid:=gen_random_uuid(); ctx jsonb; proposta jsonb; regra jsonb; x jsonb; y jsonb;
 saldo int; fv int; fm int; minuto bigint; rev int; modo45 text; carta uuid; h bigint;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Maré A · Cais das marés · 40';
 select * into strict npc from rpg9.fichas where sala_id=s.id and nome='Maré A · Sentinela de sal · 40';
 select * into strict golpe from rpg9.cartas where sala_id=s.id and basica and nome='Golpe desarmado (soco ou chute)';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 update rpg9.elenco set participa=false,visivel=false where ficha_id=f.id;
 perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',c.id,'revisao',c.revisao,'nome',c.nome,'estado','aberta','fichas',jsonb_build_array(f.id,npc.id)));
 ctx:=jsonb_build_object('cena_id',c.id,'sessao_id',rpg9.sessao_ativa(s.id),'turno',c.turno,'cena_acoes',(select cena_acoes from rpg9.mesas where sala_id=s.id));
 perform public.rpg9_operar(s.id,'regras_dado','{"faces_dado":7}');
 assert not has_table_privilege('authenticated','rpg9.improvisos','select');
 assert not has_function_privilege('authenticated','rpg9.improviso_executar(public.salas,rpg9.improvisos)','execute');
 regra:=jsonb_build_object('modo','teste','atributo','F','nd',1,'bonus',9999,'pa',1,'custos','{"FM":1}'::jsonb,'minutos',0,'esforco','Forçar suporte',
 'alvos',jsonb_build_array(npc.id),'sucesso','{"texto":"Lustre cai","reserva":"FV","delta":-2,"condicao":"movimento","turnos":2}'::jsonb,
 'falha','{"texto":"Lustre permanece","reserva":"FV","delta":-1,"condicao":"","turnos":1}'::jsonb);
 pid:=gen_random_uuid();
 proposta:=ctx||jsonb_build_object('acao','propor','id',pid,'ficha_id',f.id,'titulo','Derrubar lustre 45','descricao','Forçar o suporte do lustre.');
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 perform pg_temp.cmd45(s.id,c.id,proposta);
 assert pg_temp.cmd45(s.id,c.id,proposta)->>'reenvio'='true';
 begin perform pg_temp.cmd45(s.id,c.id,proposta||jsonb_build_object('id',gen_random_uuid(),'ficha_id',npc.id)); raise assert_failure; exception when raise_exception or insufficient_privilege then null; end;
 begin perform pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','preparar','id',pid,'revisao',1,'regra',regra)); raise assert_failure; exception when insufficient_privilege then null; end;
 x:=pg_temp.cmd45(s.id,c.id,ctx||'{"acao":"listar"}');
 assert not (x#>'{itens,0}'?'regra');
 reset role;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 select pa,(forcas#>>'{FM,atual}')::int into saldo,fm from rpg9.fichas where id=f.id;
 select (forcas#>>'{FV,atual}')::int into fv from rpg9.fichas where id=npc.id;
 perform pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','preparar','id',pid,'revisao',1,'regra',regra));
 assert (select pa=saldo and (forcas#>>'{FM,atual}')::int=fm from rpg9.fichas where id=f.id);
 x:=pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','executar','id',pid,'revisao',2));
 assert x->>'sucesso'='true' and x#>>'{teste,faces}'='7';
 assert (select (forcas#>>'{FV,atual}')::int=fv-2 from rpg9.fichas where id=npc.id);
 assert (select pa=saldo-(x->>'pa')::int and (forcas#>>'{FM,atual}')::int=fm-1 from rpg9.fichas where id=f.id);
 assert pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','executar','id',pid,'revisao',2))->>'reenvio'='true';
 assert (select (forcas#>>'{FV,atual}')::int=fv-2 from rpg9.fichas where id=npc.id);
 assert exists(select from rpg9.operacoes where sala_id=s.id and recurso=pid and tipo='improvisos' and depois->>'estado'='executada');
 perform pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','carta','id',pid,'revisao',3));
 select carta_id into strict carta from rpg9.improvisos where sala_id=s.id and id=pid; -- qualified below
 assert carta is not null;
 -- Reutilização de carta em nova proposta, com nova decisão de alvo e custo.
 id2:=gen_random_uuid();
 perform pg_temp.cmd45(s.id,c.id,proposta||jsonb_build_object('id',id2,'modelo',pid));
 regra:=regra||jsonb_build_object('nd',9999,'bonus',-9999,'pa',0,'custos','{}'::jsonb);
 perform pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','preparar','id',id2,'revisao',1,'regra',regra));
 x:=pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','executar','id',id2,'revisao',2));
 assert x->>'sucesso'='false' and (select (forcas#>>'{FV,atual}')::int=fv-3 from rpg9.fichas where id=npc.id);
 -- Porta sem gazuas: motor nativo de objeto, tempo e esforço.
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','salvar_objeto','p_dados',ctx||jsonb_build_object(
  'id',obj,'tipo','porta','nome','Porta improvisada 45','x',2000,'y',2000,'raio',0,'solucoes','[{"nome":"Abrir","atributo":"F","nd":10}]'::jsonb,
  'sucesso','{"narrativa":"Abriu"}'::jsonb,'falha','{"narrativa":"Não abriu"}'::jsonb,'itens','[]'::jsonb)));
 select minuto_narrativo into minuto from rpg9.mesas where sala_id=s.id;
 id2:=gen_random_uuid();
 perform pg_temp.cmd45(s.id,c.id,proposta||jsonb_build_object('id',id2,'titulo','Arrombar porta'));
 regra:=regra||jsonb_build_object('nd',1,'bonus',9999,'objeto',obj,'minutos',5,'esforco','Forçar madeira','alvos',jsonb_build_array(f.id),
  'sucesso','{"texto":"Cedeu","reserva":"","delta":0,"condicao":"","turnos":1}'::jsonb);
 perform pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','preparar','id',id2,'revisao',1,'regra',regra));
 x:=pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','executar','id',id2,'revisao',2));
 assert x->>'sucesso'='true' and (select resolvido from rpg9.objetos_cena where id=obj);
 assert (select minuto_narrativo=minuto+5 from rpg9.mesas where sala_id=s.id);
 -- Três níveis: preparação nunca cobra, máximo pode confirmar em uma chamada.
 foreach modo45 in array array['manual','hibrido','maximo'] loop
  perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','automacao_configurar','p_dados',ctx||
   jsonb_build_object('escopo','mesa','mecanismo','todos','nivel',modo45,'revisao',rpg9.auto_revisao(s.id))));
  id2:=gen_random_uuid();
  perform pg_temp.cmd45(s.id,c.id,proposta||jsonb_build_object('id',id2,'titulo','Arbitragem narrativa'));
  regra:=regra||jsonb_build_object('modo','narrativa','narrativa_sucesso',true,'objeto',null,'minutos',0,'esforco','');
  x:=pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','preparar','id',id2,'revisao',1,'regra',regra,'executar_agora',true));
  if modo45<>'maximo' then
   assert (select estado='preparada' from rpg9.improvisos where id=id2);
   x:=pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','executar','id',id2,'revisao',2));
  end if;
  assert x->>'sucesso'='true' and x->>'narrativa'='true' and x->'teste'='null'::jsonb;
 end loop;
 -- Evento simples convertido e validado pelo editor 39.
 id2:=gen_random_uuid();
 perform pg_temp.cmd45(s.id,c.id,proposta||jsonb_build_object('id',id2,'titulo','Teste de evento'));
 regra:=regra||jsonb_build_object('modo','teste','nd',1,'bonus',0,'pa',0,'custos','{}'::jsonb,'esforco','');
 perform pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','preparar','id',id2,'revisao',1,'regra',regra));
 perform pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','executar','id',id2,'revisao',2));
 perform pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','evento','id',id2,'revisao',3));
 assert exists(select from rpg9.fluxos where id=(select evento_id from rpg9.improvisos where id=id2) and ativo);
 -- Defesa improvisada contra ataque real; somente uma resolução da mesma pendência.
 update rpg9.cartas set uso='{"consequencia":{"reserva_dano":"FV"}}',max_usos_turno=1 where id=golpe.id;
 select revisao into rev from rpg9.fichas where id=npc.id;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas','p_dados',ctx||jsonb_build_object(
  'ficha_id',npc.id,'revisao',rev,'acoes',jsonb_build_array(jsonb_build_object('id',golpe.id,'revisao',golpe.revisao,'rolar',true,'alvo_id',f.id,'atributo_defesa','A')))));
 select * into strict a from rpg9.acoes_cartas where cena_id=c.id and ficha_id=npc.id and situacao='pendente' and alvejado_id=f.id;
 id2:=gen_random_uuid(); 
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 perform pg_temp.cmd45(s.id,c.id,proposta||jsonb_build_object('id',id2,'origem','defesa','pendencia',a.id,'titulo','Reação com lustre'));
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 regra:=regra||jsonb_build_object('bonus',9999,'pa',0,'atributo','A');
 perform pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','preparar','id',id2,'revisao',1,'regra',regra));
 x:=pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','executar','id',id2,'revisao',2));
 assert x->>'sucesso'='true' and x#>>'{teste,faces}'='7';
 assert (select situacao='dispensada' and defesa->>'modo'='avulsa' from rpg9.acoes_cartas where id=a.id);
 assert pg_temp.cmd45(s.id,c.id,ctx||jsonb_build_object('acao','executar','id',id2,'revisao',2))->>'reenvio'='true';
 -- O histórico preserva a jogada original e permite compensação, não replay.
 select id into h from rpg9.operacoes where sala_id=s.id and recurso=id2 and tipo='improvisos' and depois->>'estado'='executada' order by id desc limit 1;
 assert h is not null;
 x:=public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','historico','p_dados',ctx||jsonb_build_object('acao','detalhe','id',h)));
 assert x->'registro'->>'tipo'='improvisos';
end $teste$;
rollback;
