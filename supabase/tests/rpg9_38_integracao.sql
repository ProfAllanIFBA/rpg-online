-- Estado persistido depois do piloto, da confirmação e da correção. Usar antes de novas decisões.
begin;
set local plpgsql.check_asserts=on;
do $integracao$
declare s public.salas; f rpg9.fichas; c rpg9.cenas; ro uuid; loc uuid; amb uuid; porta uuid; ev uuid; mer uuid;
 dia uuid; mis uuid; p jsonb; v jsonb; x jsonb; d uuid:=gen_random_uuid(); teste uuid:=gen_random_uuid();
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 select r.id,p0.local_id into strict ro,loc from rpg9.rotas_mundi r join rpg9.posicoes_mundi p0 on p0.sala_id=r.sala_id
 where r.sala_id=s.id and (r.origem_id=p0.local_id or (r.ida_e_volta and r.destino_id=p0.local_id)) limit 1;
 select id,destino into strict porta,amb from rpg9.saidas where cena_id=c.id and nome='Passagem dos rebeldes · 38';
 select id into strict ev from rpg9.eventos_preparados where sala_id=s.id limit 1;
 select id into strict mer from rpg9.comercio_mercadores where sala_id=s.id and nome='Armazém da Guarda · 38';
 select id into strict mis from rpg9.diario where sala_id=s.id and titulo='Proteger a muralha · 38';
 select z.id into strict dia from rpg9.dialogos z join rpg9.cenas h on h.id=z.cena_id where h.sala_id=s.id and z.estado in ('aberto','rascunho') limit 1;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 assert public.rpg9_mundo(s.id)='{"avisos":["A Guarda retomou o controle da muralha."]}'::jsonb;
 assert exists(select from jsonb_array_elements(public.rpg9_reputacao(s.id)->'relacoes') z where z->>'nome'='Guarda do Vale · 38' and z->>'disposicao'='aliada');
 assert public.rpg9_diario(s.id)::text like '%Proteger a muralha%' and public.rpg9_diario(s.id)::text not like '%Evacuar o refúgio%';
 assert (public.rpg9_na_cena(s.id,c.id,'rpg9_cena','{}')->'exploracao')::text not like '%Passagem dos rebeldes%';
 select z->'produtos'->0 into strict v from jsonb_array_elements(public.rpg9_comercio(s.id,f.id)->'mercadores') z where z->>'nome'='Armazém da Guarda · 38';
 assert v->>'compra'='2' and v->>'venda'='3';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 v:=public.rpg9_mundo(s.id);
 assert (select count(*) from jsonb_array_elements(v->'historico') z where z->>'nome'='O destino do vale · Etapa 38')=2;
 select jsonb_agg(jsonb_build_object('alvo',k,'valor',nv)) into x from (values
  ('local:'||loc,'Local em disputa'),('mapa:'||loc,'true'),('rota:'||ro,'false'),
  ('ambiente:'||amb||':'||c.id,'false'),('saida:'||porta||':'||c.id,'true'),
  ('evento:'||ev,'false'),('dialogo:'||dia,'false'),('descricao:'||mis,'Nova etapa de patrulha'),
  ('condicoes:'||mer,'Com autorização'),('negociacao:'||mer,'true'),('mercador:'||mer,'false')
 ) lista(k,nv);
 p:=jsonb_build_object('pedido',teste,'motivo','Intervenção reversível','efeitos',x);
 perform public.rpg9_alterar_mundo(s.id,'ajuste',p);
 perform public.rpg9_alterar_mundo(s.id,'ajuste',p);
 v:=public.rpg9_mundo(s.id);
 assert jsonb_array_length(v#>'{historico,0,efeitos}')=11;
 assert not exists(select from jsonb_array_elements(x) z where (v->'alvos'->(z->>'alvo')->>'valor') is distinct from (z->>'valor'));
 begin perform public.rpg9_mapa_mundi(s.id,ro); raise assert_failure; exception when no_data_found then null; end;
 begin perform public.rpg9_alterar_mundo(s.id,'ajuste',jsonb_build_object('pedido',gen_random_uuid(),'motivo','Obsoleto','efeitos',
   jsonb_build_array(jsonb_build_object('alvo','mercador:'||mer,'valor','true','esperado','true')))); raise assert_failure;
 exception when raise_exception then assert sqlerrm like 'Estado alterado%'; end;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 assert public.rpg9_comercio(s.id,f.id)::text not like '%Armazém da Guarda%';
 assert public.rpg9_diario(s.id)::text like '%Nova etapa de patrulha%';
 assert (public.rpg9_na_cena(s.id,c.id,'rpg9_cena','{}')->'exploracao')::text not like '%Passagem dos rebeldes%';
 reset role;
 assert rpg9.evento_preparado(s.id,ev) is null;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 perform public.rpg9_alterar_mundo(s.id,'salvar',jsonb_build_object('id',d,'nome','Ronda','ativa',true,'revisao',0,'opcoes',
  jsonb_build_array(jsonb_build_object('nome','Fim','fonte','missao:'||mis||'::true','efeitos',
    jsonb_build_array(jsonb_build_object('alvo','evento:'||ev,'valor','true'))))));
 perform public.rpg9_alterar_diario(s.id,'progresso',jsonb_build_object('id',mis,'revisao',(select revisao from rpg9.diario where sala_id=s.id and id=mis),'progresso',1));
 assert rpg9.evento_preparado(s.id,ev) is not null,'Desfecho de missão';
end $integracao$;
rollback;
