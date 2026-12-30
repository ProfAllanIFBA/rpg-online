-- Ensaio transacional. Nenhuma identidade ou sala nova.
begin;
set local plpgsql.check_asserts=on;
set local lock_timeout='3s';
create function pg_temp.u08(s uuid,c uuid,d jsonb,a text default 'improvisacao') returns jsonb language sql as $$
 select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;
do $teste$
declare s public.salas; c rpg9.cenas; f rpg9.fichas; n rpg9.fichas; ctx jsonb; d jsonb; x jsonb; p jsonb;
 pid uuid:=gen_random_uuid(); t uuid; h bigint; eid uuid; r jsonb; ev uuid; corr jsonb;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 12 · Pátio de treino' and estado='aberta';
 select j.* into f from rpg9.fichas j join rpg9.elenco l on l.ficha_id=j.id where l.cena_id=c.id
   and l.participa and j.dono_id<>s.mestre_id and j.tipo='jogador' and j.formacao_confirmada order by j.id limit 1;
 assert f.id is not null;
 select * into strict n from rpg9.fichas where sala_id=s.id and nome='Espadachim';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 insert into rpg9.elenco(sala_id,cena_id,ficha_id,x,y) values(s.id,c.id,n.id,3400,5800)
   on conflict(cena_id,ficha_id) do update set participa=true,visivel=true;
 update rpg9.cenas set vez=null,turnos_ativos=true where id=c.id;
 update rpg9.fichas set pa=8 where id=f.id returning * into f;
 ctx:=jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id,'turno',c.turno,'cena_acoes',(select cena_acoes from rpg9.mesas where sala_id=s.id));
 perform pg_temp.u08(s.id,c.id,ctx||jsonb_build_object('escopo','mesa','mecanismo','todos','nivel','maximo','revisao',rpg9.auto_revisao(s.id)),'automacao_configurar');
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 d:=ctx||jsonb_build_object('acao','propor','id',pid,'ficha_id',f.id,'titulo','Barricada U08','descricao','Bloquear a porta com uma mesa.',
    'sugestao',jsonb_build_object('alvos',jsonb_build_array(n.id)));
 perform pg_temp.u08(s.id,c.id,d);
 assert pg_temp.u08(s.id,c.id,d)->>'reenvio'='true';
 begin perform pg_temp.u08(s.id,c.id,ctx,'intervencao_rapida');raise assert_failure;exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 x:=pg_temp.u08(s.id,c.id,ctx||'{"acao":"listar"}');
 assert exists(select from jsonb_array_elements(x->'itens') z where z->>'id'=pid::text and z#>>'{sugestao,alvos,0}'=n.id::text);
 d:=ctx||jsonb_build_object('acao','solicitar','id',pid,'revisao',1,'revisao_ficha',f.revisao,'atributo','F','bonus',99,'nd',1);
 perform pg_temp.u08(s.id,c.id,d);
 begin perform pg_temp.u08(s.id,c.id,d);raise assert_failure;exception when raise_exception then null;end;
 reset role;
 select teste_u08 into strict t from rpg9.improvisos where id=pid;
 assert t is not null;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 perform pg_temp.u08(s.id,c.id,ctx||jsonb_build_object('id',t),'rolar_teste_direcionado');
 reset role;
 assert (select resolvido_por=f.dono_id from rpg9.testes_direcionados where id=t);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 x:=pg_temp.u08(s.id,c.id,ctx||'{"acao":"listar"}');
 assert exists(select from jsonb_array_elements(x->'itens') z where z->>'id'=pid::text
   and z#>>'{dirigido,sucesso}'='true' and z#>>'{dirigido,total}' is not null),'Reconstrução do teste pela lista';
 r:=jsonb_build_object('modo','narrativa','narrativa_sucesso',true,'atributo','F','nd',1,'bonus',0,'pa',1,'custos','{}'::jsonb,'minutos',0,
 'alvos',jsonb_build_array(n.id),'sucesso','{"texto":"Porta bloqueada","delta":0,"condicao":"movimento","turnos":2}'::jsonb,
 'falha','{"delta":0,"condicao":"","turnos":1}'::jsonb);
 d:=ctx||jsonb_build_object('acao','preparar','id',pid,'revisao',2,'regra',r,'executar_agora',true);
 begin perform pg_temp.u08(s.id,c.id,jsonb_set(d,'{regra,modo}','"teste"'));raise assert_failure;exception when raise_exception then null;end;
 x:=pg_temp.u08(s.id,c.id,d);
 ev:=(x#>>'{evento,id}')::uuid;
 assert ev is not null and x->>'sucesso'='true','Execução máxima';
 assert (select pa=8-(x->>'pa')::int from rpg9.fichas where id=f.id);
 select id into strict eid from rpg9.efeitos where sala_id=s.id and dados_ativacao->>'evento_origem'=pid::text;
 x:=pg_temp.u08(s.id,c.id,ctx||jsonb_build_object('acao','listar','evento',ev),'historico');
 select (z->>'id')::bigint into strict h from jsonb_array_elements(x->'itens') z where z->>'tipo'='efeitos_alvos' and z->>'recurso'=eid::text;
 d:=ctx||jsonb_build_object('id',h,'acao','prever','modo','transferir','ficha',n.id,'destino',f.id);
 p:=pg_temp.u08(s.id,c.id,d,'historico');
 assert p#>>'{efeito,para}'=f.id::text and p#>>'{efeito,passos}'='2';
 corr:=ctx||jsonb_build_object('id',h,'acao','confirmar','pedido',p->'pedido','motivo','Alvo errado na barricada');
 begin
  update rpg9.fichas set revisao=revisao+1 where id=f.id;
  perform pg_temp.u08(s.id,c.id,corr,'historico');raise assert_failure;
 exception when raise_exception then assert sqlerrm ilike '%mudou%';end;
 perform pg_temp.u08(s.id,c.id,corr,'historico');
 assert pg_temp.u08(s.id,c.id,corr,'historico')->>'reenvio'='true';
 assert (select count(*)=1 and bool_and(ficha_id=f.id and not encerrado) from rpg9.efeitos_alvos where efeito_id=eid);
 assert (select count(*)=1 from rpg9.operacoes where referencia=h and autor=s.mestre_id and tipo='transferir');
 x:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
 assert exists(select from jsonb_array_elements(x->'efeitos') z where z->>'id'=eid::text and z#>>'{alvos,0,id}'=f.id::text);
 -- Ajustes absolutos e condição direta do mestre. Outra ficha, mesmo contexto.
 select * into n from rpg9.fichas where id=n.id;
 d:=ctx||jsonb_build_object('pedido',gen_random_uuid(),'operacao','valores','ficha_id',n.id,'revisao',n.revisao,
   'dados',jsonb_build_object('pa',3,'forcas','{"FV":4,"FM":5,"FE":6}'::jsonb));
 perform pg_temp.u08(s.id,c.id,d,'intervencao_rapida');
 assert pg_temp.u08(s.id,c.id,d,'intervencao_rapida')->>'reenvio'='true';
 select * into n from rpg9.fichas where id=n.id;
 assert n.pa=3 and n.forcas#>>'{FV,atual}'='4' and n.forcas#>>'{FM,atual}'='5' and n.forcas#>>'{FE,atual}'='6';
 eid:=gen_random_uuid();
 d:=ctx||jsonb_build_object('pedido',eid,'operacao','aplicar','ficha_id',n.id,'revisao',n.revisao,
   'dados','{"titulo":"Barricada direta","duracao":3,"restricoes":{"movimento":true}}'::jsonb);
 perform pg_temp.u08(s.id,c.id,d,'intervencao_rapida');
 x:=pg_temp.u08(s.id,c.id,ctx||jsonb_build_object('acao','listar','recurso',eid,'tipo','efeitos_alvos','ficha',n.id),'historico');
 h:=(x#>>'{itens,0,id}')::bigint;
 assert h is not null;
 d:=ctx||jsonb_build_object('id',h,'acao','prever','modo','transferir','ficha',n.id,'destino',f.id);
 p:=pg_temp.u08(s.id,c.id,d,'historico');
 assert p#>>'{efeito,passos}'='3';
 p:=pg_temp.u08(s.id,c.id,d-'destino'||'{"modo":"encerrar"}','historico');
 perform pg_temp.u08(s.id,c.id,ctx||jsonb_build_object('id',h,'acao','confirmar','pedido',p->'pedido','motivo','Retirar restrição direta'),'historico');
 assert not exists(select from rpg9.efeitos_alvos where efeito_id=eid and not encerrado);
 assert (select pa=3 from rpg9.fichas where id=n.id);
end $teste$;
select 'OK U08' resultado;
rollback;
