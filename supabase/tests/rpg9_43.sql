-- Etapa 43. Pilotos existentes do Laboratório; todas as alterações revertidas.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.cmd43(s uuid,c uuid,a text,d jsonb) returns jsonb language sql as $$
 select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;
do $teste$
<<teste>>
declare
 s public.salas; c rpg9.cenas; b rpg9.cenas; f rpg9.fichas; npc rpg9.fichas;
 golpe rpg9.cartas; k rpg9.cartas; raca uuid; ctx jsonb; pedido jsonb; base jsonb; v jsonb; estado jsonb;
 estado_f jsonb; efeito uuid; a rpg9.acoes_cartas; a2 rpg9.acoes_cartas; rev int; modo text; registro uuid;
 sess uuid; cc int; idteste uuid; alvo uuid; atual rpg9.fichas; antes rpg9.fichas;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and salas.modo='rpg9' for update;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Maré A · Cais das marés · 40';
 select * into strict b from rpg9.cenas where sala_id=s.id and nome='Maré B · Cais das marés · 40';
 select * into strict npc from rpg9.fichas where sala_id=s.id and nome='Maré A · Sentinela de sal · 40';
 select * into strict golpe from rpg9.cartas where sala_id=s.id and basica and nome='Golpe desarmado (soco ou chute)';
 select * into strict k from rpg9.cartas where sala_id=s.id and nome='Maré A · Chave das marés · 39';
 select id into raca from rpg9.cartas z where sala_id=s.id and estrutural='raca' and not exists(select from rpg9.arvore_nos n where n.carta_id=z.id) limit 1;
 assert not has_table_privilege('authenticated','rpg9.intervencoes_mestre','select')
  and not has_function_privilege('authenticated','rpg9.intervencao_rapida(public.salas,jsonb)','execute')
  and (select relrowsecurity from pg_class where oid='rpg9.intervencoes_mestre'::regclass);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 update rpg9.elenco set participa=false,visivel=false where ficha_id=f.id;
 perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',c.id,'revisao',c.revisao,'nome',c.nome,
    'estado','aberta','fichas',jsonb_build_array(f.id,npc.id)));
 sess:=rpg9.sessao_ativa(s.id);
 select cena_acoes into cc from rpg9.mesas where sala_id=s.id;
 ctx:=jsonb_build_object('cena_id',c.id,'sessao_id',sess,'cena_acoes',cc,'turno',c.turno);
 perform public.rpg9_operar(s.id,'regras_dado','{"faces_dado":7}');
 update rpg9.cartas set uso='{"consequencia":{"reserva_dano":"FV"}}',max_usos_turno=1 where id=golpe.id;
 foreach modo in array array['manual','hibrido','maximo'] loop
 begin
  perform pg_temp.cmd43(s.id,c.id,'automacao_configurar',ctx||jsonb_build_object('escopo','mesa','mecanismo','todos','nivel',modo,'revisao',rpg9.auto_revisao(s.id)));
  foreach alvo in array array[f.id,npc.id] loop
   select * into strict antes from rpg9.fichas where id=alvo;
   pedido:=ctx||jsonb_build_object('pedido',gen_random_uuid(),'ficha_id',alvo,'revisao',antes.revisao,'operacao','valores',
       'dados','{"pa":0,"forcas":{"FV":4,"FM":5,"FE":6},"atuais":{"P":3}}'::jsonb);
   set local role authenticated;
   perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido);
   assert pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido)->>'reenvio'='true';
   begin perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido||jsonb_build_object('dados','{"pa":1}'::jsonb)); raise assert_failure; exception when raise_exception then null; end;
   begin perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido||jsonb_build_object('pedido',gen_random_uuid())); raise assert_failure; exception when raise_exception then null; end;
   reset role;
   select * into strict atual from rpg9.fichas where id=alvo;
   assert atual.pa=0 and atual.forcas#>>'{FV,atual}'='4' and atual.forcas#>>'{FM,atual}'='5' and atual.forcas#>>'{FE,atual}'='6';
   assert atual.atuais->>'P'='3' and atual.usos_cartas_turno=antes.usos_cartas_turno and atual.usos_cartas_cena=antes.usos_cartas_cena;
   assert (select count(*)=1 from rpg9.intervencoes_mestre where sala_id=s.id and intervencoes_mestre.pedido=(teste.pedido->>'pedido')::uuid);
  end loop;
  -- Devolver PA ao NPC para uso normal de um golpe, deixando o convidado a zero.
  select revisao into rev from rpg9.fichas where id=npc.id;
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',ctx||jsonb_build_object('pedido',gen_random_uuid(),'ficha_id',npc.id,'revisao',rev,'operacao','valores','dados','{"pa":4}'::jsonb));
  select revisao into rev from rpg9.fichas where id=npc.id;
  v:=ctx||jsonb_build_object('ficha_id',npc.id,'revisao',rev,'acoes',jsonb_build_array(jsonb_build_object('id',golpe.id,'revisao',golpe.revisao,'rolar',true,'alvo_id',f.id,'atributo_defesa','A')));
  pedido:=ctx||jsonb_build_object('pedido',gen_random_uuid(),'ficha_id',npc.id,'revisao',rev,'operacao','usar','dados',v);
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido);
  assert pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido)->>'reenvio'='true';
  select * into strict a from rpg9.acoes_cartas where cena_id=c.id and ficha_id=npc.id and carta_id=golpe.id and situacao='pendente';
  assert a.custo->>'PA'='1' and a.dados->>'faces_dado'='7';
  assert (select pa=3 from rpg9.fichas where id=npc.id);
  select revisao into rev from rpg9.fichas where id=npc.id;
  begin perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido||jsonb_build_object('pedido',gen_random_uuid(),'revisao',rev,'dados',v||jsonb_build_object('revisao',rev))); raise assert_failure; exception when raise_exception then null; end;
  -- Cegueira arbitrada em uma ficha com 0 PA; nenhuma cobrança ou modificação da ação aberta.
  select * into strict antes from rpg9.fichas where id=f.id;
  efeito:=gen_random_uuid();
  pedido:=ctx||jsonb_build_object('pedido',efeito,'ficha_id',f.id,'revisao',antes.revisao,'operacao','aplicar',
    'dados','{"titulo":"Cegueira · piloto 43","duracao":3,"ajustes":{"modificador":{"P":-2,"A":-1}},"restricoes":{"movimento":true},"publico":false}'::jsonb);
  set local role authenticated;
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido);
  assert pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido)->>'reenvio'='true';
  perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
  estado:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
  select x into strict estado_f from jsonb_array_elements(estado->'fichas') x where x->>'id'=f.id::text;
  assert estado_f#>>'{ajustes_ativos,P,delta}'='-2' and estado_f->>'pa'='0';
  assert estado_f->'restricoes_ativas' @> '[{"titulo":"Cegueira · piloto 43","regra":{"movimento":true}}]'::jsonb;
  begin perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido); raise assert_failure; exception when insufficient_privilege then null; end;
  begin perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido||'{"operacao":"historico"}'); raise assert_failure; exception when insufficient_privilege then null; end;
  reset role;
  assert (select count(*)=1 from rpg9.efeitos where id=efeito);
  select * into strict atual from rpg9.fichas where id=f.id;
  assert atual.pa=0 and atual.usos_cartas_turno=antes.usos_cartas_turno and atual.usos_cartas_cena=antes.usos_cartas_cena;
  assert (select expira_passo=atual.passo+3 from rpg9.efeitos_alvos where efeito_id=efeito and ficha_id=f.id);
  select * into strict a2 from rpg9.acoes_cartas where id=a.id;
  assert to_jsonb(a)=to_jsonb(a2) and rpg9.auto_origem(s.id,'acoes_cartas',a.id)=rpg9.auto_revisao(s.id);
  perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
  pedido:=ctx||jsonb_build_object('pedido',gen_random_uuid(),'ficha_id',f.id,'revisao',atual.revisao,'operacao','editar',
   'dados',jsonb_build_object('id',efeito,'revisao',(select revisao_condicao from rpg9.efeitos where id=efeito),'renovar',true,'duracao',5,
   'ajustes','{"modificador":{"P":-3}}'::jsonb,'restricoes','{"movimento":true}'::jsonb));
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido);
  assert (select ajustes#>>'{modificador,P}'='-3' and duracao=5 from rpg9.efeitos where id=efeito);
  -- Autorizar exceção restritiva e encerrar apenas este alvo.
  select revisao into rev from rpg9.fichas where id=f.id;
  base:=ctx||jsonb_build_object('ficha_id',f.id,'revisao',rev);
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',base||jsonb_build_object('pedido',gen_random_uuid(),'operacao','excecao','dados','{"acao":"movimento"}'::jsonb));
  assert exists(select from rpg9.excecoes_condicao where ficha_id=f.id and acao='movimento' and not usada);
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',base||jsonb_build_object('pedido',gen_random_uuid(),'operacao','remover',
     'dados',jsonb_build_object('id',efeito,'revisao',(select revisao_condicao from rpg9.efeitos where id=efeito))));
  assert (select encerrado from rpg9.efeitos_alvos where efeito_id=efeito and ficha_id=f.id);
  select revisao into rev from rpg9.fichas where id=f.id;
  base:=ctx||jsonb_build_object('ficha_id',f.id,'revisao',rev);
  idteste:=gen_random_uuid();
  pedido:=base||jsonb_build_object('pedido',idteste,'operacao','teste','dados','{"titulo":"Resistência 43","atributo":"V","nd":8}'::jsonb);
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido);
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',pedido);
  assert (select count(*)=1 from rpg9.testes_direcionados where lote=idteste and ficha_id=f.id and faces_dado=7);
  -- Conceder, proteger por vínculo, desbloquear e retirar carta não estrutural.
  update rpg9.cartas set uso=uso||'{"vinculo_obrigatorio":"mestre"}'::jsonb where id=k.id;
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',base||jsonb_build_object('pedido',gen_random_uuid(),'operacao','conceder','dados',jsonb_build_object('carta_id',k.id)));
  assert exists(select from rpg9.vinculos where ficha_id=f.id and carta_id=k.id and quantidade>0);
  select revisao into rev from rpg9.fichas where id=f.id;
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',base||jsonb_build_object('revisao',rev,'pedido',gen_random_uuid(),'operacao','vinculo_item','dados',jsonb_build_object('carta_id',k.id,'movimento','vincular_obrigatorio')));
  assert exists(select from rpg9.vinculos where ficha_id=f.id and carta_id=k.id and vinculo_obrigatorio='mestre');
  select revisao into rev from rpg9.fichas where id=f.id;
  begin perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',base||jsonb_build_object('revisao',rev,'pedido',gen_random_uuid(),'operacao','retirar','dados',jsonb_build_object('carta_id',k.id))); raise assert_failure; exception when raise_exception then null; end;
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',base||jsonb_build_object('revisao',rev,'pedido',gen_random_uuid(),'operacao','vinculo_item','dados',jsonb_build_object('carta_id',k.id,'movimento','liberar_vinculo')));
  assert exists(select from rpg9.vinculos where ficha_id=f.id and carta_id=k.id and vinculo_obrigatorio='liberado');
  select revisao into rev from rpg9.fichas where id=f.id;
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',base||jsonb_build_object('revisao',rev,'pedido',gen_random_uuid(),'operacao','retirar','dados',jsonb_build_object('carta_id',k.id)));
  assert exists(select from rpg9.vinculos where ficha_id=f.id and carta_id=k.id and quantidade=0);
  select revisao into rev from rpg9.fichas where id=f.id;
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',base||jsonb_build_object('revisao',rev,'pedido',gen_random_uuid(),'operacao','vinculos','dados',jsonb_build_object('raca_id',raca,'arquetipo_id',null)));
  assert (select raca_id is not distinct from raca and pa=0 from rpg9.fichas where id=f.id);
  select revisao into rev from rpg9.fichas where id=f.id;
  base:=base||jsonb_build_object('revisao',rev);
  perform pg_temp.cmd43(s.id,c.id,'intervencao_rapida',base||jsonb_build_object('pedido',gen_random_uuid(),'operacao','rolar','dados','{"atributo":"P","bonus":0,"faces_esperadas":7}'::jsonb));
  estado:=pg_temp.cmd43(s.id,c.id,'intervencao_rapida',base||jsonb_build_object('pedido',gen_random_uuid(),'operacao','historico','dados','{}'::jsonb));
  assert jsonb_array_length(estado->'historico')>=8;
  begin perform pg_temp.cmd43(s.id,b.id,'intervencao_rapida',pedido); raise assert_failure; exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
  estado:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
  assert not (estado?'historico') and not (estado?'automacao');
  select x into strict estado_f from jsonb_array_elements(estado->'fichas') x where x->>'id'=f.id::text;
  assert not (coalesce(estado_f->'restricoes_ativas','[]') @> '[{"titulo":"Cegueira · piloto 43"}]'::jsonb);
  raise notice 'Etapa 43: nível % validado',modo;
  raise sqlstate 'X4301';
 exception when sqlstate 'X4301' then null; end;
 end loop;
end $teste$;
select 'Etapa 43: três níveis, permissões, reenvio e contexto verificados' as resultado;
rollback;
