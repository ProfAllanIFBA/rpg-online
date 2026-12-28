-- Requer pilotos 11, 24, 31, 39 e 40. Mesma situação, uma subtransação revertida por nível.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.cmd42(s uuid,c uuid,a text,d jsonb) returns jsonb language sql as $$
 select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;
create function pg_temp.sim42(s uuid,c uuid,ctx jsonb,m text) returns void language plpgsql as $$
declare chave uuid; pedido jsonb;
begin
 select (e->>'id')::uuid into strict chave from jsonb_array_elements(
  public.rpg9_na_cena(s,c,'estado_da_mesa','{}')#>'{automacao,fila}')e where e->>'mecanismo'=m;
 pedido:=ctx||jsonb_build_object('id',chave,'decisao','confirmar');
 perform pg_temp.cmd42(s,c,'automacao_decidir',pedido);
 perform pg_temp.cmd42(s,c,'automacao_decidir',pedido);
end $$;
do $piloto$
declare
 s public.salas; f rpg9.fichas; c rpg9.cenas; b rpg9.cenas; h rpg9.fichas; npc uuid; golpe rpg9.cartas;
 m rpg9.fluxos; chave uuid; premio uuid; missao uuid; fala uuid; opcao uuid; rev int; p uuid;
 ctx jsonb; cfg jsonb; pedido jsonb; e jsonb; v jsonb; x rpg9.fluxo_execucoes; a rpg9.acoes_cartas;
 modo text; maximo boolean; antes int; saldo int; minuto bigint; ev uuid; res uuid; outra uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and salas.modo='rpg9' for update;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Maré A · Cais das marés · 40';
 select * into strict b from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 select * into strict h from rpg9.fichas where sala_id=s.id and nome='Guardião de Bronze · Etapa 31';
 select id into strict npc from rpg9.fichas where sala_id=s.id and nome='Maré A · Sentinela de sal · 40';
 select * into strict golpe from rpg9.cartas where sala_id=s.id and basica and nome='Golpe desarmado (soco ou chute)';
 select * into strict m from rpg9.fluxos where sala_id=s.id and cena_id=c.id and ativo;
 select id into strict chave from rpg9.cartas where sala_id=s.id and nome='Maré A · Chave das marés · 39';
 select id into strict premio from rpg9.cartas where sala_id=s.id and nome='Maré A · Pérola do farol · 39';
 select id into strict missao from rpg9.diario where sala_id=s.id and titulo='Maré A · Reacender a luz · 40';
 select id,(opcoes#>>'{0,id}')::uuid into strict fala,opcao from rpg9.dialogos where cena_id=c.id;
 select id into outra from public.salas z where z.id<>s.id and not exists(select from public.participantes where sala_id=z.id and usuario_id=f.dono_id) limit 1;
 assert c.estado='preparada' and rpg9.auto_revisao(s.id)=0;
 assert not has_function_privilege('authenticated','rpg9.auto_decidir(uuid,jsonb)','EXECUTE');
 assert not has_table_privilege('authenticated','rpg9.automacao_fila','select')
  and not has_table_privilege('anon','rpg9.automacao','insert');
 assert (select bool_and(relrowsecurity) from pg_class where relnamespace='rpg9'::regnamespace and relkind='r' and relname like 'automacao%');
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 ctx:=jsonb_build_object('cena_id',c.id,'sessao_id',rpg9.sessao_ativa(s.id));
 update rpg9.elenco set participa=false,visivel=false where ficha_id=f.id;
 perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',c.id,'revisao',c.revisao,'nome',c.nome,
    'estado','aberta','fichas',jsonb_build_array(f.id,npc)));
 perform rpg9.receber_no_inventario(f.id,ca,1) from rpg9.cartas ca where id=chave;
 update rpg9.cartas set uso=uso||'{"gatilhos":[{"evento":"usar","alvo":"portador","efeito":{"titulo":"Marca de teste 42","duracao":2,"publico":false}}],
 "consequencia":{"reserva_dano":"FV","titulo":"Abalo 42","restricoes":{"movimento":true},"duracao":2}}'::jsonb where id=golpe.id;
 select revisao,forcas#>>'{FV,atual}' into rev,antes from rpg9.fichas where id=f.id;
 select revisao,z.pa into rev,saldo from rpg9.fichas z where id=npc;
 perform pg_temp.cmd42(s.id,c.id,'configurar_npc',ctx||jsonb_build_object('ficha_id',npc,'revisao',rev,'ativo',true,'defesa',true,
   'regras',jsonb_build_array(jsonb_build_object('carta_id',golpe.id))));
 update rpg9.diario set itens=jsonb_build_array(jsonb_build_object('carta_id',premio,'quantidade',1)),destino_id=f.id where id=missao;
 perform public.rpg9_alterar_xp(s.id,'vincular',jsonb_build_object('diario_id',missao,'revisao',0,'xp',1,'destinos',jsonb_build_array(f.id)));
 perform public.rpg9_operar(s.id,'regras_dado','{"faces_dado":7}');
 foreach modo in array array['manual','hibrido','maximo'] loop
 begin
  maximo:=modo='maximo';
  cfg:=ctx||jsonb_build_object('escopo','mesa','mecanismo','todos','nivel',modo,'revisao',0);
  set local role authenticated;
  perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg);
  begin perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg); raise assert_failure; exception when raise_exception then null; end;
  begin perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg||'{"revisao":1,"nivel":"invalido"}'); raise assert_failure; exception when raise_exception then null; end;
  begin perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg||jsonb_build_object('sessao_id',gen_random_uuid())); raise assert_failure; exception when insufficient_privilege then null; end;
  begin perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg||jsonb_build_object('revisao',1,'escopo','carta','carta',gen_random_uuid())); raise assert_failure; exception when raise_exception then null; end;
  perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
  assert not (public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}')?'automacao');
  begin perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg); raise assert_failure; exception when insufficient_privilege then null; end;
  begin perform pg_temp.cmd42(s.id,c.id,'automacao_decidir',ctx); raise assert_failure; exception when insufficient_privilege then null; end;
  if outra is not null then
   begin perform public.rpg9_operar(outra,'automacao_configurar',cfg); raise assert_failure; exception when raise_exception then null; end;
  end if;
  perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
  -- Golpe do NPC. O envio repetido da sugestão ou da atuação não gasta PA outra vez.
  v:=pg_temp.cmd42(s.id,c.id,'sugerir_npc',ctx||jsonb_build_object('ficha_id',npc));
  select (v->'contexto')||jsonb_build_object('contexto',v->'contexto','carta_id',golpe.id,'pa',o->'pa','politica',1,
    'revisao_carta',o->'revisao','alvo_id',f.id,'revisao_alvo',o#>'{alvos,0,revisao}')
   into strict pedido from jsonb_array_elements(v->'opcoes') o where o->>'carta_id'=golpe.id::text;
  if maximo then perform pg_temp.cmd42(s.id,c.id,'automacao_npc',pedido);
  else
   assert pg_temp.cmd42(s.id,c.id,'automacao_npc',pedido)->>'arbitrar'='true';
   perform pg_temp.cmd42(s.id,c.id,'confirmar_npc',pedido);
  end if;
  begin perform pg_temp.cmd42(s.id,c.id,case when maximo then 'automacao_npc' else 'confirmar_npc' end,pedido);
   raise assert_failure; exception when raise_exception then null; end;
  reset role;
  select * into strict a from rpg9.acoes_cartas where sala_id=s.id and ficha_id=npc and carta_id=golpe.id;
  assert a.custo->>'PA'='1' and a.situacao='pendente' and a.dados->>'faces_dado'='7';
  assert (select z.pa=saldo-(a.custo->>'PA')::int from rpg9.fichas z where id=npc);
  assert exists(select from rpg9.efeitos where sala_id=s.id and titulo='Marca de teste 42')=maximo;
  if not maximo then perform pg_temp.sim42(s.id,c.id,ctx,'gatilho'); end if;
  assert (select count(*)=1 from rpg9.efeitos where sala_id=s.id and titulo='Marca de teste 42');
  -- Trocar o nível após o gasto e antes da defesa.
  perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg||jsonb_build_object('revisao',1,'nivel',case when maximo then 'manual' else 'maximo' end));
  e:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
  assert e#>>'{automacao,acoes,0,niveis,dano}'=modo and e#>>'{automacao,acoes,0,revisao}'='1';
  perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
  set local role authenticated;
  pedido:=ctx||jsonb_build_object('id',a.id,'resposta','receber');
  perform pg_temp.cmd42(s.id,c.id,'responder_ataque',pedido);
  perform pg_temp.cmd42(s.id,c.id,'responder_ataque',pedido);
  reset role;
  assert (select (situacao='aplicada')=maximo and defesa is not null from rpg9.acoes_cartas where id=a.id),'Ação '||modo;
  perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
  pedido:=ctx||jsonb_build_object('id',a.id,'alvos',jsonb_build_array(f.id),'decisao','aplicar');
  perform pg_temp.cmd42(s.id,c.id,'resolver_acao',pedido);
  perform pg_temp.cmd42(s.id,c.id,'resolver_acao',pedido);
  assert (select (forcas#>>'{FV,atual}')::int=antes-(a.dados->>'potencia')::int from rpg9.fichas where id=f.id);
  assert (select count(*)=1 from rpg9.efeitos where sala_id=s.id and titulo='Abalo 42');
  assert (select dados->'d10_acerto'=a.dados->'d10_acerto' and custo=a.custo from rpg9.acoes_cartas where id=a.id);
  -- Regra geral < mecanismo < cena < carta. Remover exceções sem tocar a ação resolvida.
  perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg||'{"revisao":2}');
  perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg||'{"revisao":3,"mecanismo":"dano","nivel":"manual"}');
  perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg||'{"revisao":4,"escopo":"cena","nivel":"hibrido"}');
  perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg||jsonb_build_object('revisao',5,'escopo','carta','carta',golpe.id,'nivel','maximo'));
  e:=rpg9.auto_regras(s.id);
  assert rpg9.auto_ler(e,'dano',c.id,golpe.id)='maximo' and rpg9.auto_ler(e,'dano',c.id,null)='hibrido'
    and rpg9.auto_ler(e,'dano',b.id,null)='manual';
  perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg||jsonb_build_object('revisao',6,'escopo','carta','carta',golpe.id,'nivel','herdar'));
  perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg||'{"revisao":7,"escopo":"cena","nivel":"herdar"}');
  perform pg_temp.cmd42(s.id,c.id,'automacao_configurar',cfg||'{"revisao":8,"mecanismo":"dano","nivel":"herdar"}');
  assert rpg9.auto_regras(s.id)=jsonb_build_object('mesa',modo);
  -- O piloto pode estar numa fase posterior. Preparação restrita à subtransação.
  perform pg_temp.cmd42(s.id,b.id,'descanso',jsonb_build_object('id',gen_random_uuid(),'ficha_id',h.id,'reserva','FV','pontos',12));
  select revisao into rev from rpg9.chefes where ficha_id=h.id;
  perform public.rpg9_na_cena(s.id,b.id,'rpg9_chefe',jsonb_build_object('sessao_id',b.sessao_id,'op','corrigir','ficha_id',h.id,'revisao',rev,'fase',1));
  select revisao into rev from rpg9.chefes where ficha_id=h.id;
  perform public.rpg9_na_cena(s.id,b.id,'rpg9_chefe',jsonb_build_object('sessao_id',b.sessao_id,'op','automacao','ficha_id',h.id,'revisao',rev,'automatica',true));
  select revisao into rev from rpg9.chefes where ficha_id=h.id;
  perform pg_temp.cmd42(s.id,b.id,'efeito',jsonb_build_object('id',gen_random_uuid(),'titulo','Limiar 42','publico',false,
    'alvos',jsonb_build_array(h.id),'ajustes','{"imediato":{"FV":-4}}'::jsonb));
  assert (select (atual=2)=maximo from rpg9.chefes where ficha_id=h.id);
  if not maximo then
   assert public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}')#>'{automacao,fila}'='[]';
   perform pg_temp.sim42(s.id,b.id,jsonb_build_object('cena_id',b.id,'sessao_id',b.sessao_id),'chefe');
  end if;
  assert (select atual=2 and revisao=rev+1 from rpg9.chefes where ficha_id=h.id);
  -- Decisão explícita, relógio, reenvio e nova projeção.
  minuto:=rpg9.minuto_da_mesa(s.id);
  ev:=gen_random_uuid();
  perform pg_temp.cmd42(s.id,c.id,'efeito',ctx||jsonb_build_object('id',ev,'titulo','Atraso 42','alvos',jsonb_build_array(npc),
   'latencia','{"quantidade":1,"unidade":"minutos"}'::jsonb));
  insert into rpg9.recargas_narrativas(sala_id,carta_id,ficha_id,tipo,libera_minuto,chat_id) values(s.id,golpe.id,npc,'hora',minuto+1,c.id);
  pedido:=ctx||jsonb_build_object('minuto',minuto,'quantidade',1,'unidade','minutos');
  perform pg_temp.cmd42(s.id,c.id,'avancar_relogio',pedido);
  assert (rpg9.minuto_da_mesa(s.id)=minuto+1)=maximo;
  assert (select ativado=maximo from rpg9.efeitos where id=ev);
  if not maximo then perform pg_temp.sim42(s.id,c.id,ctx,'tempo'); end if;
  assert (select ativado from rpg9.efeitos where id=ev);
  assert not exists(select from rpg9.recargas_narrativas where sala_id=s.id and carta_id=golpe.id and ficha_id=npc);
  assert rpg9.minuto_da_mesa(s.id)=minuto+1;
  begin perform pg_temp.cmd42(s.id,c.id,'avancar_relogio',pedido); raise assert_failure; exception when raise_exception then null; end;
  -- Defesa do NPC configurada. Sem comando do mestre em consultas ou ao recarregar.
  begin
   update rpg9.cartas set uso=uso-'gatilhos' where id=golpe.id;
   select revisao into rev from rpg9.fichas where id=f.id;
   perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
   set local role authenticated;
   perform pg_temp.cmd42(s.id,c.id,'usar_cartas',ctx||jsonb_build_object('ficha_id',f.id,'revisao',rev,
    'turno',c.turno,'acoes',jsonb_build_array(jsonb_build_object('id',golpe.id,'revisao',golpe.revisao,
     'alvo_id',npc,'atributo_defesa','A','rolar',true))));
   reset role;
   assert (select (defesa is not null)=maximo from rpg9.acoes_cartas where cena_id=c.id and ficha_id=f.id and alvejado_id=npc),'Defesa do NPC · '||modo;
   raise sqlstate 'X4201';
  exception when sqlstate 'X4201' then null; end;
  -- Interação elemental com revisão do plano. O alvo escolhe receber o golpe.
  begin
   perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos','{"op":"automacao","ativa":true}');
   perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',jsonb_build_object('op','regra','id',gen_random_uuid(),
     'regra','{"nome":"Sal do mar","ativa":true,"publica":false,"prioridade":30,"etiquetas":["mare"],"condicao":"molhado","dano":1}'::jsonb));
   perform pg_temp.cmd42(s.id,c.id,'efeito',ctx||jsonb_build_object('id',gen_random_uuid(),'titulo','Umidade',
     'alvos',jsonb_build_array(f.id),'restricoes','{"tipo_condicao":"molhado"}'::jsonb));
   update rpg9.cartas set uso='{"consequencia":{"reserva_dano":"FV","etiquetas_dano":["mare"]}}' where id=golpe.id;
   select revisao into rev from rpg9.fichas where id=npc;
   perform pg_temp.cmd42(s.id,c.id,'usar_cartas',ctx||jsonb_build_object('ficha_id',npc,'revisao',rev,
    'turno',c.turno,'acoes',jsonb_build_array(jsonb_build_object('id',golpe.id,'revisao',golpe.revisao,'rolar',true,
     'alvo_id',f.id,'atributo_defesa','A'))));
   select id into strict res from rpg9.acoes_cartas where cena_id=c.id and ficha_id=npc and situacao='pendente';
   perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
   perform pg_temp.cmd42(s.id,c.id,'responder_ataque',ctx||jsonb_build_object('id',res,'resposta','receber'));
   perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
   assert (select (situacao='aplicada')=maximo from rpg9.acoes_cartas where id=res);
   if not maximo then
    pedido:=ctx||jsonb_build_object('op','previa','id',res,'alvos',jsonb_build_array(f.id),'decisao','aplicar');
    v:=public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',pedido);
    perform pg_temp.cmd42(s.id,c.id,'resolver_acao',pedido||jsonb_build_object('revisao_elemental',v->'revisao'));
   end if;
   assert (select (dados->'dano_por_alvo'->>f.id::text)::int=(dados->>'potencia')::int+1 from rpg9.acoes_cartas where id=res),'Reação · '||modo;
   raise sqlstate 'X4201';
  exception when sqlstate 'X4201' then null; end;
  -- No Máximo também se pode dispensar um uso sem alvo antes de qualquer efeito.
  -- Mesmo ensaio nos outros níveis. A ação não direcionada exige arbitragem.
  select revisao into rev from rpg9.fichas where id=npc;
  begin
   perform pg_temp.cmd42(s.id,c.id,'usar_cartas',ctx||jsonb_build_object('ficha_id',npc,'revisao',rev,
    'turno',c.turno,'acoes',jsonb_build_array(jsonb_build_object('id',golpe.id,'revisao',golpe.revisao,'rolar',true))));
   select id into strict res from rpg9.acoes_cartas where ficha_id=npc and carta_id=golpe.id and situacao='pendente';
   perform pg_temp.cmd42(s.id,c.id,'resolver_acao',ctx||jsonb_build_object('id',res,'decisao','dispensar'));
   perform pg_temp.cmd42(s.id,c.id,'resolver_acao',ctx||jsonb_build_object('id',res,'decisao','aplicar','alvos',jsonb_build_array(f.id)));
   assert (select situacao='dispensada' and efeito_id is null from rpg9.acoes_cartas where id=res);
   raise sqlstate 'X4201';
  exception when sqlstate 'X4201' then null; end;
  -- Destino único e teste que falha, uma única aplicação após a rolagem.
  begin
   ev:=gen_random_uuid();
   perform pg_temp.cmd42(s.id,c.id,'liberar_teste_direcionado',ctx||jsonb_build_object('lote',ev,'fichas',jsonb_build_array(f.id),
     'teste','{"titulo":"Resistência 42","atributo":"V","nd":9999,"ajustes":{"imediato":{"FV":-1}}}'::jsonb));
   select id into strict res from rpg9.testes_direcionados where sala_id=s.id and lote=ev;
   select (forcas#>>'{FV,atual}')::int into rev from rpg9.fichas where id=f.id;
   perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
   perform pg_temp.cmd42(s.id,c.id,'rolar_teste_direcionado',ctx||jsonb_build_object('id',res));
   perform pg_temp.cmd42(s.id,c.id,'rolar_teste_direcionado',ctx||jsonb_build_object('id',res));
   perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
   assert (select ((forcas#>>'{FV,atual}')::int=rev-1)=maximo from rpg9.fichas where id=f.id);
   if not maximo then perform pg_temp.sim42(s.id,c.id,ctx,'resistencia'); end if;
   assert (select (forcas#>>'{FV,atual}')::int=rev-1 from rpg9.fichas where id=f.id);
   raise sqlstate 'X4201';
  exception when sqlstate 'X4201' then null; end;
  -- Encontro preparado com relato já definido, sem decisão de elenco.
  ev:=gen_random_uuid(); res:=gen_random_uuid();
  perform public.rpg9_encontros(s.id,c.id,'salvar_evento',jsonb_build_object('id',ev,'nome','Piloto de automação','relato','O vento sopra no cais.'));
  perform public.rpg9_encontros(s.id,c.id,'escolher',jsonb_build_object('id',res,'evento_id',ev));
  assert (select (estado='confirmado')=maximo from rpg9.propostas_encontros where sala_id=s.id and id=res);
  perform public.rpg9_encontros(s.id,c.id,'confirmar',jsonb_build_object('id',res));
  assert (select estado='confirmado' and mensagem_id is not null from rpg9.propostas_encontros where sala_id=s.id and id=res);
  -- Sem a chave, o motor deve aguardar a escolha narrativa até em Máximo.
  begin
   delete from rpg9.vinculos where ficha_id=f.id and carta_id=chave and sala_id=s.id;
   p:=gen_random_uuid();
   perform public.rpg9_fluxos(s.id,c.id,'iniciar',jsonb_build_object('id',m.id,'revisao',m.revisao,'pedido',p,'ficha',f.id));
   perform public.rpg9_fluxos(s.id,c.id,'responder',jsonb_build_object('id',p,'revisao',
    (select revisao from rpg9.fluxo_execucoes where id=p),'resposta','continuar'));
   select * into strict x from rpg9.fluxo_execucoes where id=p;
   assert (x.situacao='pausada')=(modo='manual');
   if x.situacao='pausada' then
    perform public.rpg9_fluxos(s.id,c.id,'retomar',jsonb_build_object('id',p,'revisao',x.revisao));
   end if;
   select * into strict x from rpg9.fluxo_execucoes where id=p;
   assert x.atual='tentar' and x.situacao='aberta';
   perform public.rpg9_fluxos(s.id,c.id,'responder',jsonb_build_object('id',p,'revisao',x.revisao,'resposta','nao'));
   assert (select situacao='concluida' from rpg9.fluxo_execucoes where id=p);
   assert not exists(select from rpg9.vinculos where ficha_id=f.id and carta_id=premio);
   raise sqlstate 'X4201';
  exception when sqlstate 'X4201' then null; end;
  -- Fluxo de Maré A, ramo com chave.
  p:=gen_random_uuid(); pedido:=jsonb_build_object('id',m.id,'revisao',m.revisao,'pedido',p,'ficha',f.id);
  perform public.rpg9_fluxos(s.id,c.id,'iniciar',pedido);
  perform public.rpg9_fluxos(s.id,c.id,'iniciar',pedido);
  for i in 1..15 loop
   select * into strict x from rpg9.fluxo_execucoes where sala_id=s.id and id=p;
   if i=2 then assert (x.situacao='pausada')=(not maximo),modo||' '||x.atual; end if;
   exit when x.situacao='concluida';
   perform public.rpg9_fluxos(s.id,c.id,case when x.situacao='pausada' then 'retomar' else 'responder' end,
    jsonb_build_object('id',x.id,'revisao',x.revisao,'resposta','continuar'));
  end loop;
  assert x.situacao='concluida' and (select quantidade=1 from rpg9.vinculos where ficha_id=f.id and carta_id=premio);
  -- Improviso no diálogo e dado avulso. Reverter apenas a proposta para usar o ramo de missão.
  perform pg_temp.cmd42(s.id,c.id,'liberar_dialogo',ctx||jsonb_build_object('id',fala,'revisao',1));
  perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
  set local role authenticated;
  perform pg_temp.cmd42(s.id,c.id,'rolar',ctx||jsonb_build_object('ficha_id',f.id,'bonus',1,'faces_esperadas',7));
  begin
   perform pg_temp.cmd42(s.id,c.id,'propor_dialogo',ctx||jsonb_build_object('id',fala,'revisao',2,'ficha_id',f.id,'proposta','Ofereço minha ajuda no farol.'));
   raise sqlstate 'X4201';
  exception when sqlstate 'X4201' then null; end;
  perform pg_temp.cmd42(s.id,c.id,'escolher_dialogo',ctx||jsonb_build_object('id',fala,'revisao',2,'ficha_id',f.id,'opcao_id',opcao));
  reset role;
  perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
  assert (select (progresso=1)=maximo from rpg9.diario where id=missao);
  if not maximo then
   perform pg_temp.sim42(s.id,c.id,ctx,'missao');
   assert not exists(select from rpg9.xp_lotes where diario_id=missao);
   assert (select quantidade=1 from rpg9.vinculos where ficha_id=f.id and carta_id=premio);
   perform pg_temp.sim42(s.id,c.id,ctx,'recompensa');
   perform pg_temp.sim42(s.id,c.id,ctx,'xp');
  end if;
  if not maximo then perform pg_temp.sim42(s.id,c.id,ctx,'mundo'); end if;
  assert exists(select from rpg9.mundo_decisoes where sala_id=s.id and nome='Maré A · Sinal no horizonte · 40' and resultado='Acender');
  assert (select count(*)=1 from rpg9.xp_lotes where diario_id=missao);
  assert (select quantidade=2 from rpg9.vinculos where ficha_id=f.id and carta_id=premio);
  e:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
  assert e#>>'{automacao,regras,mesa}'=modo and (e->>'minuto_narrativo')::int=minuto+1;
  assert e#>'{automacao,fila}'='[]', (e#>'{automacao,fila}')::text;
  raise sqlstate 'X4200';
 exception when sqlstate 'X4200' then null;
 end;
 end loop;
 -- Projeções dos outros modos sob reversão, sem criar novas salas.
 <<outro_modo>>
 declare atual text;
 begin
 foreach atual in array array['generico','gurps'] loop
 begin
  update public.salas set modo=outro_modo.atual where id=s.id;
  set local role authenticated;
  e:=public.estado_da_mesa(s.id);
  assert e->>'modo'=atual and not (e?'automacao');
  begin perform public.rpg9_operar(s.id,'automacao_configurar',ctx); raise assert_failure; exception when raise_exception then null; end;
  raise sqlstate 'X4200';
 exception when sqlstate 'X4200' then null; end;
 end loop;
 end outro_modo;
end $piloto$;
rollback;
