-- Direção: o painel não possui RPC própria. Exercita exatamente os pedidos autorizados
-- que os controles existentes emitem, na instância Maré A. O estado do Laboratório é revertido.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.dir41(s uuid,c uuid,a text,d jsonb) returns jsonb language sql as $$
  select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;
do $teste$
<<teste>>
declare
 s public.salas; f rpg9.fichas; c rpg9.cenas; b rpg9.cenas; npc uuid; golpe rpg9.cartas;
 m rpg9.fluxos; chave uuid; premio uuid; segredo uuid; missao uuid; fala uuid; opcao uuid;
 lote uuid:=gen_random_uuid(); t uuid; tn uuid; ataque uuid; p uuid:=gen_random_uuid(); contexto jsonb;
 e jsonb; v jsonb; pedido jsonb; rec jsonb; minuto int; antes int; rev int; destino uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Maré A · Cais das marés · 40';
 select * into strict b from rpg9.cenas where sala_id=s.id and nome='Maré B · Cais das marés · 40';
 select id into strict npc from rpg9.fichas where sala_id=s.id and nome='Maré A · Sentinela de sal · 40';
 select * into strict golpe from rpg9.cartas where sala_id=s.id and basica and nome='Golpe desarmado (soco ou chute)';
 select * into strict m from rpg9.fluxos where sala_id=s.id and cena_id=c.id and ativo;
 select id into strict chave from rpg9.cartas where sala_id=s.id and nome='Maré A · Chave das marés · 39';
 select id into strict premio from rpg9.cartas where sala_id=s.id and nome='Maré A · Pérola do farol · 39';
 select id into strict segredo from rpg9.segredos where cena_id=c.id;
 select id into strict missao from rpg9.diario where sala_id=s.id and titulo='Maré A · Reacender a luz · 40';
 select id,(opcoes#>>'{0,id}')::uuid into strict fala,opcao from rpg9.dialogos where cena_id=c.id;
 assert c.estado='preparada' and b.estado='preparada';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 contexto:=jsonb_build_object('cena_id',c.id,'sessao_id',rpg9.sessao_ativa(s.id));
 -- Preparação temporária, preservada na reversão: colocar o convidado na cópia e
 -- preparar uma sugestão básica para a sentinela (que foi importada sem cartas).
 update rpg9.elenco set participa=false,visivel=false where ficha_id=f.id;
 perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',c.id,'revisao',c.revisao,'nome',c.nome,
    'estado','aberta','fichas',jsonb_build_array(f.id,npc)));
 perform rpg9.receber_no_inventario(f.id,ca,1) from rpg9.cartas ca where id=chave;
 set local role authenticated;
 e:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
 assert e->>'mestre'='true' and e->>'pode_agir_cena'='true';
 assert (select count(*)=2 from jsonb_array_elements(e->'fichas') x where x->>'na_cena'='true' and x->>'tipo'<>'modelo');
 assert exists(select from jsonb_array_elements(e->'fichas') x where x->>'id'=f.id::text and x?'atributos' and x?'forcas' and x?'cartas');
 assert public.rpg9_na_cena(s.id,c.id,'rpg9_cena','{}')::text like '%A inscrição da lente%';
 -- Solicitação coletiva e reenvio com o mesmo lote.
 pedido:=contexto||jsonb_build_object('lote',lote,'fichas',jsonb_build_array(f.id,npc),
   'teste','{"titulo":"Direção 41 · Percepção","atributo":"P","nd":1}'::jsonb);
 perform pg_temp.dir41(s.id,c.id,'liberar_teste_direcionado',pedido);
 perform pg_temp.dir41(s.id,c.id,'liberar_teste_direcionado',pedido);
 reset role;
 assert (select count(*)=2 from rpg9.testes_direcionados where sala_id=s.id and testes_direcionados.lote=teste.lote);
 select id into strict t from rpg9.testes_direcionados where sala_id=s.id and testes_direcionados.lote=teste.lote and ficha_id=f.id;
 select id into strict tn from rpg9.testes_direcionados where sala_id=s.id and testes_direcionados.lote=teste.lote and ficha_id=npc;
 set local role authenticated;
 perform pg_temp.dir41(s.id,c.id,'rolar_teste_direcionado',contexto||jsonb_build_object('id',tn));
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 e:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
 assert e->>'mestre'='false' and e::text not like '%Maré B ·%' and e::text not like '%A inscrição da lente%';
 assert not (public.rpg9_fluxos(s.id,c.id,'consultar','{}')?'modelos');
 assert public.rpg9_diario(s.id)::text not like '%Maré A · Reacender a luz%';
 begin perform public.rpg9_biblioteca(s.id,'listar','{}'); raise assert_failure; exception when insufficient_privilege then null; end;
 begin perform public.rpg9_na_cena(s.id,b.id,'rpg9_cena','{}'); raise assert_failure; exception when no_data_found then null; end;
 begin perform pg_temp.dir41(s.id,c.id,'liberar_teste_direcionado',pedido||jsonb_build_object('lote',gen_random_uuid())); raise assert_failure; exception when insufficient_privilege or raise_exception then null; end;
 begin perform public.rpg9_fluxos(s.id,c.id,'iniciar',jsonb_build_object('id',m.id,'revisao',m.revisao,'pedido',p,'ficha',f.id)); raise assert_failure; exception when insufficient_privilege or raise_exception then null; end;
 begin perform public.rpg9_na_cena(s.id,c.id,'rpg9_investigar',jsonb_build_object('acao','revelar_grupo','segredo_id',segredo,'id',gen_random_uuid())); raise assert_failure; exception when insufficient_privilege or raise_exception then null; end;
 assert not has_table_privilege('authenticated','rpg9.segredos','SELECT') and not has_table_privilege('authenticated','rpg9.fluxos','SELECT');
 perform pg_temp.dir41(s.id,c.id,'rolar_teste_direcionado',contexto||jsonb_build_object('id',t));
 reset role;
 assert (select count(*)=2 from rpg9.testes_direcionados where sala_id=s.id and testes_direcionados.lote=teste.lote and resolvido_em is not null);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 -- Ação de NPC pela sugestão, com alvo convidado; repetir pedido não duplica.
 select revisao into rev from rpg9.fichas where id=npc;
 set local role authenticated;
 perform pg_temp.dir41(s.id,c.id,'configurar_npc',contexto||jsonb_build_object('ficha_id',npc,'revisao',rev,'ativo',true,'defesa',true,
   'regras',jsonb_build_array(jsonb_build_object('carta_id',golpe.id))));
 v:=pg_temp.dir41(s.id,c.id,'sugerir_npc',contexto||jsonb_build_object('ficha_id',npc));
 select (v->'contexto')||jsonb_build_object('contexto',v->'contexto','carta_id',golpe.id,'pa',o->'pa',
  'revisao_carta',o->'revisao','alvo_id',f.id,'revisao_alvo',(select a->'revisao' from jsonb_array_elements(o->'alvos') a where a->>'id'=f.id::text))
 into strict pedido from jsonb_array_elements(v->'opcoes') o where o->>'carta_id'=golpe.id::text;
 perform pg_temp.dir41(s.id,c.id,'confirmar_npc',pedido);
 begin perform pg_temp.dir41(s.id,c.id,'confirmar_npc',pedido); raise assert_failure; exception when raise_exception then null; end;
 reset role;
 select id into strict ataque from rpg9.acoes_cartas where ficha_id=npc and carta_id=golpe.id;
 set local role authenticated;
 e:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
 assert e->'defesas_pendentes' @> jsonb_build_array(jsonb_build_object('id',ataque));
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 perform pg_temp.dir41(s.id,c.id,'responder_ataque',contexto||jsonb_build_object('id',ataque,'resposta','receber'));
 reset role;
 assert (select defesa is not null from rpg9.acoes_cartas where id=ataque);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 if (select situacao='pendente' from rpg9.acoes_cartas where id=ataque) then
  perform pg_temp.dir41(s.id,c.id,'resolver_acao',contexto||jsonb_build_object('id',ataque,'decisao','dispensar'));
 end if;
 -- Liberar diálogo, iniciar fluxograma diretamente, acompanhar pelo mesmo pedido.
 set local role authenticated;
 perform pg_temp.dir41(s.id,c.id,'liberar_dialogo',contexto||jsonb_build_object('id',fala,'revisao',1));
 pedido:=jsonb_build_object('id',m.id,'revisao',m.revisao,'pedido',p,'ficha',f.id);
 v:=public.rpg9_fluxos(s.id,c.id,'iniciar',pedido);
 perform public.rpg9_fluxos(s.id,c.id,'iniciar',pedido);
 select x into strict rec from jsonb_array_elements(v->'execucoes') x where x->>'id'=p::text;
 v:=public.rpg9_fluxos(s.id,c.id,'responder',jsonb_build_object('id',p,'revisao',rec->'revisao','resposta','continuar'));
 select x into strict rec from jsonb_array_elements(v->'execucoes') x where x->>'id'=p::text;
 v:=public.rpg9_fluxos(s.id,c.id,'responder',jsonb_build_object('id',p,'revisao',rec->'revisao','resposta','continuar'));
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_investigar',jsonb_build_object('acao','revelar_grupo','id',gen_random_uuid(),'segredo_id',segredo));
 reset role;
 assert (select count(*)=1 from rpg9.fluxo_execucoes where sala_id=s.id and id=p);
 assert exists(select from rpg9.vinculos where ficha_id=f.id and carta_id=premio and quantidade=1);
 assert exists(select from rpg9.descobertas where cena_id=c.id and segredo_id=segredo);
 assert (select visivel from rpg9.diario where id=missao);
 -- Missão piloto não tem prêmio próprio; configurar temporariamente a recompensa
 -- de conclusão com a carta do módulo. O fluxo já entregou o primeiro exemplar.
 update rpg9.diario set itens=jsonb_build_array(jsonb_build_object('carta_id',premio,'quantidade',1)),destino_id=f.id where id=missao;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 perform pg_temp.dir41(s.id,c.id,'escolher_dialogo',contexto||jsonb_build_object('id',fala,'revisao',2,'ficha_id',f.id,'opcao_id',opcao));
 reset role;
 assert (select progresso=1 and entregue_em is not null from rpg9.diario where id=missao);
 assert (select quantidade=2 from rpg9.vinculos where ficha_id=f.id and carta_id=premio);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 minuto:=rpg9.minuto_da_mesa(s.id);
 set local role authenticated;
 pedido:=contexto||jsonb_build_object('minuto',minuto,'quantidade',1,'unidade','minutos');
 perform pg_temp.dir41(s.id,c.id,'avancar_relogio',pedido);
 begin perform pg_temp.dir41(s.id,c.id,'avancar_relogio',pedido); raise assert_failure; exception when raise_exception then null; end;
 -- Alternar projeções, depois consultar de novo como na reconexão.
 v:=public.rpg9_na_cena(s.id,b.id,'estado_da_mesa','{}');
 assert v->>'cena_id'=b.id::text and not exists(select from jsonb_array_elements(v->'fichas') x where x->>'na_cena'='true' and x->>'id'=f.id::text);
 e:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
 assert e->>'cena_id'=c.id::text and (e->>'minuto_narrativo')::int=minuto+1;
 assert not (e->'testes_pendentes' @> jsonb_build_array(jsonb_build_object('id',t)));
 assert public.rpg9_diario(s.id,missao)#>>'{entradas,0,progresso}'='1';
 reset role;
 assert not exists(select from rpg9.descobertas where cena_id=b.id);
 assert (select estado='preparada' from rpg9.cenas where id=b.id);
end $teste$;
rollback;
