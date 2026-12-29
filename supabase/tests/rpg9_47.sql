-- Testes reversíveis, executados contra o Laboratório real com identidades existentes.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.c47(s uuid,d jsonb) returns jsonb language sql as $$
 select public.rpg9_operar(s,'conjuntos',d)
$$;
do $test$
declare s public.salas; convidado uuid; outro uuid; r uuid; a uuid; h uuid; m uuid; k uuid; mal uuid;
 conjunto uuid:=gen_random_uuid(); expansao uuid:=gen_random_uuid(); modelo2 uuid; carta2 uuid; estrutura2 uuid; habilidade2 uuid;
 cena rpg9.cenas; inst uuid; antes jsonb;
 meta jsonb:='{"nome":"Básico experimental · 47","descricao":"Conteúdo editável.","autoria":"Laboratório RPG 9","categoria":"Básico","tema":"Treino","licenca":"Uso experimental","direitos_imagens":"Sem imagens"}';
 p jsonb; q jsonb; arq jsonb; mapa jsonb; x jsonb; codigo text; f rpg9.fichas; n int; rev int; jog uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select id,dono_id into strict jog,convidado from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select id into outro from public.salas where id<>s.id and modo='rpg9' and mestre_id=s.mestre_id limit 1;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 r:=(public.rpg9_operar(s.id,'estrutura','{"estrutural":"raca","nome":"Povo do lume · 47","texto":"Raça experimental.","efeito_equipado":{"A":1}}')->>'id')::uuid;
 a:=(public.rpg9_operar(s.id,'estrutura','{"estrutural":"arquetipo","nome":"Vigia · 47","texto":"Arquétipo experimental."}')->>'id')::uuid;
 h:=(public.rpg9_operar(s.id,'estrutura',jsonb_build_object('estrutural','habilidade','origem_estrutural',a,'nome','Foco · 47','tipo','Técnica','texto','Gaste 1 PA e 1 FM.','pa',1,'uso','{"custo":{"FM":1}}'::jsonb))->>'id')::uuid;
 k:=(public.rpg9_operar(s.id,'carta','{"nome":"Bolsa · 47","tipo":"Item","texto":"Bolsa experimental.","pa":0,"uso":{}}')->>'id')::uuid;
 select cartas.codigo into codigo from rpg9.cartas where id=k;
 m:=(public.rpg9_operar(s.id,'ficha',jsonb_build_object('tipo','modelo','modelo_tipo','criatura','nome','Lume · 47','nivel',1,'atributos','{"F":1,"A":1,"V":1,"I":1,"P":1,"D":1,"E":1,"C":1,"S":1}'::jsonb,'estruturas',jsonb_build_object('raca_id',r,'arquetipo_id',a),'codigos_cartas',jsonb_build_array(codigo)))->>'id')::uuid;
 select * into f from rpg9.fichas where id=m;
 perform public.rpg9_operar(s.id,'bestiario',jsonb_build_object('op','configurar','pedido',gen_random_uuid(),'ficha_id',m,'revisao',f.revisao,'grupo','Teste 47','efeitos','[]'::jsonb,'comportamento',jsonb_build_object('ativo',true,'defesa',false,'regras',jsonb_build_array(jsonb_build_object('carta_id',h)))));
 p:=jsonb_build_object('op','preparar','conjunto',conjunto,'edicao',1,'meta',meta,'selecao',jsonb_build_array(m));
 q:=pg_temp.c47(s.id,p);
 assert (q->'resumo'->>'cartas')::int=4, q::text;
 perform pg_temp.c47(s.id,p||jsonb_build_object('op','salvar','previa',q->>'previa'));
 x:=jsonb_build_object('conjunto',conjunto,'edicao',1);
 arq:=pg_temp.c47(s.id,x||'{"op":"exportar"}');
 assert arq#>>'{conteudo,formato}'='rpg9.conjunto';
 q:=pg_temp.c47(s.id,jsonb_build_object('op','previa_importar','arquivo',arq));
 assert (q->>'existente')::bool;
 -- Mesma identidade/edição, metadados alterados: a prévia detecta conflito
 -- e o servidor recusa a gravação, sem substituir a edição existente.
 q:=pg_temp.c47(s.id,p||jsonb_build_object('meta',meta||'{"descricao":"Outra definição."}'));
 assert (q->>'conflito')::bool;
 begin
  perform pg_temp.c47(s.id,p||jsonb_build_object('op','salvar','meta',meta||'{"descricao":"Outra definição."}','previa',q->>'previa'));
  raise assert_failure;
 exception when raise_exception then null; end;
 q:=pg_temp.c47(s.id,jsonb_build_object('op','previa_importar','arquivo',arq));
 
 assert pg_temp.c47(s.id,jsonb_build_object('op','importar','arquivo',arq,'previa',q->>'previa'))->>'reenvio'='true';
 begin
  perform pg_temp.c47(s.id,jsonb_build_object('op','previa_importar','arquivo',jsonb_set(arq,'{conteudo,meta,nome}','"alterado"')));
  raise assert_failure;
 exception when raise_exception then null; end;
 q:=pg_temp.c47(s.id,x||'{"op":"previa_ativar"}');
 assert (q->>'reutilizar')::bool;
 perform pg_temp.c47(s.id,x||jsonb_build_object('op','ativar','previa',q->>'previa'));
 assert pg_temp.c47(s.id,x||jsonb_build_object('op','ativar','previa',q->>'previa'))->>'reenvio'='true';
 assert rpg9.conjunto_disponivel(s.id,k);
 -- Instância real numa cena preparada apenas dentro desta transação.
 select * into strict cena from rpg9.cenas where sala_id=s.id and nome='Maré A · Cais das marés · 40';
 update rpg9.elenco set participa=false,visivel=false where ficha_id=jog;
 perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',cena.id,'revisao',cena.revisao,'nome',cena.nome,'estado','aberta','fichas',jsonb_build_array(jog)));
 perform set_config('rpg9.cena',cena.id::text,true);
 select * into strict f from rpg9.fichas where id=m;
 inst:=(public.rpg9_na_cena(s.id,cena.id,'rpg9_operar',jsonb_build_object('p_acao','bestiario','p_dados',jsonb_build_object(
   'op','inserir','pedido',gen_random_uuid(),'ficha_id',m,'revisao',f.revisao,'nome','Lume em jogo · 47','quantidade',1,
   'cena_id',cena.id,'sessao_id',rpg9.sessao_ativa(s.id))))->>'id')::uuid;
 select to_jsonb(f1) into antes from rpg9.fichas f1 where id=inst;
 assert inst is not null and antes is not null;
 
 -- Personalização local de uma carta já concedida. Versão nova não a sobrescreve.
 perform rpg9.definir_acesso_carta(s.id,k,jsonb_build_array(jsonb_build_object('ficha',jog,'estado','disponivel')));
 update rpg9.cartas set texto='Personalização local · 47' where id=k;
 p:=jsonb_build_object('op','preparar','conjunto',conjunto,'edicao',2,'meta',meta||'{"descricao":"Nova edição experimental."}','origem',conjunto,'origem_edicao',1);
 q:=pg_temp.c47(s.id,p);
 perform pg_temp.c47(s.id,p||jsonb_build_object('op','salvar','previa',q->>'previa'));
 x:=jsonb_build_object('conjunto',conjunto,'edicao',2);
 arq:=pg_temp.c47(s.id,x||'{"op":"exportar"}');
 -- Simula receber um arquivo de edição ainda não cadastrada nesta biblioteca.
 delete from rpg9.conjuntos c where c.autor=s.mestre_id and c.conjunto=(x->>'conjunto')::uuid and c.versao=2;
 q:=pg_temp.c47(s.id,jsonb_build_object('op','previa_importar','arquivo',arq));
 assert not coalesce((q->>'existente')::boolean,false);
 assert pg_temp.c47(s.id,jsonb_build_object('op','importar','arquivo',arq,'previa',q->>'previa'))->>'edicao'='2';
 assert pg_temp.c47(s.id,jsonb_build_object('op','importar','arquivo',arq,'previa',q->>'previa'))->>'reenvio'='true';
 q:=pg_temp.c47(s.id,x||'{"op":"previa_ativar"}');
 assert not (q->>'reutilizar')::bool;
 perform pg_temp.c47(s.id,x||jsonb_build_object('op','ativar','previa',q->>'previa'));
 select cc.mapa into strict mapa from rpg9.conjunto_campanhas cc where sala_id=s.id and cc.conjunto=(x->>'conjunto')::uuid and versao=2;
 modelo2:=(mapa->>m::text)::uuid; carta2:=(mapa->>k::text)::uuid; estrutura2:=(mapa->>a::text)::uuid; habilidade2:=(mapa->>h::text)::uuid;
 assert modelo2<>m and carta2<>k and habilidade2<>h;
 assert (select texto='Personalização local · 47' from rpg9.cartas where id=k);
 assert (select texto='Bolsa experimental.' from rpg9.cartas where id=carta2);
 assert (select arquetipo_id=estrutura2 and tipo='modelo' from rpg9.fichas where id=modelo2);
 assert (select origem_estrutural=estrutura2 and pa=1 and uso#>>'{custo,FM}'='1' from rpg9.cartas where id=habilidade2);
 assert (select regras->0->>'carta_id'=habilidade2::text from rpg9.comportamentos_npc where ficha_id=modelo2);
 assert (select grupo='Teste 47' from rpg9.bestiario_config where ficha_id=modelo2);
 assert exists(select from rpg9.efeitos where carta_id=(mapa->>r::text)::uuid and ajustes#>>'{modificador,A}'='1');
 assert exists(select from rpg9.vinculos where ficha_id=modelo2 and carta_id=carta2);
 assert not exists(select from rpg9.vinculos where sala_id=s.id and carta_id in (estrutura2,habilidade2));
 assert not rpg9.conjunto_disponivel(s.id,k) and rpg9.conjunto_disponivel(s.id,carta2);
 assert (select to_jsonb(f1)=antes from rpg9.fichas f1 where id=inst);
 assert exists(select from rpg9.vinculos where ficha_id=inst and carta_id=k);
 assert rpg9.ficha_tem_carta(s.id,jog,k);
 select revisao into rev from rpg9.conjunto_campanhas cc where sala_id=s.id and cc.conjunto=(x->>'conjunto')::uuid and versao=2;
 perform pg_temp.c47(s.id,x||jsonb_build_object('op','desativar','revisao',rev));
 assert not rpg9.conjunto_disponivel(s.id,carta2);
 assert (rpg9.estado(s.id)->'conjuntos_inativos')?carta2::text;
 begin
  perform rpg9.definir_acesso_carta(s.id,carta2,jsonb_build_array(jsonb_build_object('ficha',jog,'estado','disponivel')));
  raise assert_failure;
 exception when raise_exception then null; end;
 q:=pg_temp.c47(s.id,x||'{"op":"previa_ativar"}');
 select count(*) into n from rpg9.cartas where sala_id=s.id;
 perform pg_temp.c47(s.id,x||jsonb_build_object('op','ativar','previa',q->>'previa'));
 assert (select count(*)=n from rpg9.cartas where sala_id=s.id);
 -- Expansão temática experimental, sem regra universal nova.
 mal:=(public.rpg9_operar(s.id,'carta','{"nome":"Amuleto do eco · 47","tipo":"Item","texto":"Maldição experimental. Arbitrada pelo mestre.","pa":0,"uso":{}}')->>'id')::uuid;
 p:=jsonb_build_object('op','preparar','conjunto',expansao,'edicao',1,'meta',meta||'{"nome":"Expansão de maldições · 47","categoria":"Expansão","tema":"Maldições"}','selecao',jsonb_build_array(mal));
 q:=pg_temp.c47(s.id,p);
 perform pg_temp.c47(s.id,p||jsonb_build_object('op','salvar','previa',q->>'previa'));
 if outro is not null then
  x:=jsonb_build_object('conjunto',expansao,'edicao',1);
  q:=pg_temp.c47(outro,x||'{"op":"previa_ativar"}');
  perform pg_temp.c47(outro,x||jsonb_build_object('op','ativar','previa',q->>'previa'));
  assert not exists(select from rpg9.conjunto_campanhas cc where cc.sala_id=s.id and cc.conjunto=expansao);
  assert exists(select from rpg9.conjunto_campanhas cc where cc.sala_id=outro and cc.conjunto=expansao and cc.ativo);
 end if;
 perform set_config('request.jwt.claim.sub',convidado::text,true);
 set local role authenticated;
 begin perform pg_temp.c47(s.id,'{"op":"listar"}'); raise assert_failure; exception when insufficient_privilege then null; end;
 begin perform pg_temp.c47(s.id,x||'{"op":"exportar"}'); raise assert_failure; exception when insufficient_privilege then null; end;
 begin perform pg_temp.c47(s.id,x||'{"op":"ativar"}'); raise assert_failure; exception when insufficient_privilege then null; end;
 assert not has_table_privilege('authenticated','rpg9.conjuntos','select');
 assert not has_table_privilege('authenticated','rpg9.conjunto_componentes','select');
 reset role;
end $test$;
rollback;
