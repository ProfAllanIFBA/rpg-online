-- Teste reversível no laboratório. Nenhuma alteração no jogo sobrevive.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.b46(s uuid,c uuid,d jsonb) returns jsonb language sql as $$
 select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao','bestiario','p_dados',d))
$$;
do $test$
declare s public.salas; c rpg9.cenas; jogador rpg9.fichas; m rpg9.fichas; f rpg9.fichas; alvo rpg9.fichas;
 r uuid; a uuid; k uuid; ladrao uuid; comum uuid; codigo text; h rpg9.cartas; p jsonb; d jsonb; lote jsonb; ids uuid[]; fv int; fm int; saldo int; x jsonb;
 atributos jsonb:='{"F":1,"A":1,"V":1,"I":1,"P":1,"D":1,"E":1,"C":1,"S":1}';
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict jogador from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Maré A · Cais das marés · 40';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 update rpg9.elenco set participa=false,visivel=false where ficha_id=jogador.id;
 perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',c.id,'revisao',c.revisao,'nome',c.nome,'estado','aberta','fichas',jsonb_build_array(jogador.id)));
 perform set_config('rpg9.cena',c.id::text,true);
 update rpg9.cenas set vez=null,turnos_ativos=true where id=c.id;
 r:=(public.rpg9_operar(s.id,'estrutura','{"estrutural":"raca","nome":"Goblin · 46","texto":"Experimental. Furtividade natural.","efeito_equipado":{"A":1}}')->>'id')::uuid;
 a:=(public.rpg9_operar(s.id,'estrutura','{"estrutural":"arquetipo","nome":"Guerreiro · 46","texto":"Experimental."}')->>'id')::uuid;
 k:=(public.rpg9_operar(s.id,'estrutura',jsonb_build_object('estrutural','habilidade','origem_estrutural',a,
 'nome','Foco · 46','tipo','Técnica','texto','Gaste 1 PA e 1 FM.','pa',1,'limite_uso','livre','uso','{"custo":{"FM":1}}'::jsonb))->>'id')::uuid;
 ladrao:=(public.rpg9_operar(s.id,'estrutura','{"estrutural":"arquetipo","nome":"Ladrão · 46","texto":"Experimental."}')->>'id')::uuid;
 comum:=(public.rpg9_operar(s.id,'carta','{"nome":"Bolsa · 46","tipo":"Item","texto":"Bolsa de teste.","pa":0,"uso":{}}')->>'id')::uuid;
 select cartas.codigo into codigo from rpg9.cartas where id=comum;
 x:=public.rpg9_operar(s.id,'ficha',jsonb_build_object('tipo','modelo','modelo_tipo','criatura','nome','Goblin · 46','nivel',1,
  'atributos',atributos,'estruturas',jsonb_build_object('raca_id',r,'arquetipo_id',a),'pa_turno',4,'codigos_cartas',jsonb_build_array(codigo)));
 select * into strict m from rpg9.fichas where id=(x->>'id')::uuid;
 assert m.raca_id=r and m.arquetipo_id=a;
 p:=jsonb_build_object('op','configurar','pedido',gen_random_uuid(),'ficha_id',m.id,'revisao',m.revisao,'grupo','Criaturas de teste',
 'comportamento',jsonb_build_object('ativo',true,'defesa',false,'regras',jsonb_build_array(jsonb_build_object('carta_id',k))),
 'fases',jsonb_build_array(
   jsonb_build_object('nome','Vigília','visual','','cor','neutra','publica',false,'gatilhos','[]'::jsonb,'cartas','[]'::jsonb,'bonus','{}'::jsonb,'sugestoes',jsonb_build_array(k)),
   jsonb_build_object('nome','Fúria','visual','','cor','vermelho','publica',false,'gatilhos','[{"tipo":"reserva","reserva":"FV","limiar":6}]'::jsonb,'cartas','[]'::jsonb,'bonus','{"F":1}'::jsonb,'sugestoes',jsonb_build_array(k))),
 'efeitos','[{"titulo":"Condição inicial · 46","texto":"Experimental.","publico":false,"duracao":3,"duracao_unidade":"turnos","ajustes":{"modificador":{"D":-1}}}]'::jsonb);
 perform pg_temp.b46(s.id,c.id,p);
 select * into strict m from rpg9.fichas where id=m.id;
 d:=jsonb_build_object('op','inserir','pedido',gen_random_uuid(),'ficha_id',m.id,'revisao',m.revisao,'nome','Goblin 46','quantidade',5,'cena_id',c.id,'sessao_id',rpg9.sessao_ativa(s.id));
 lote:=pg_temp.b46(s.id,c.id,d);
 ids:=array(select value::uuid from jsonb_array_elements_text(lote->'ids'));
 assert cardinality(ids)=5;
 assert pg_temp.b46(s.id,c.id,d)->>'reenvio'='true';
 assert (select count(*)=5 and count(distinct (elenco.x,elenco.y))=5 from rpg9.elenco where ficha_id=any(ids) and cena_id=c.id);
 assert (select count(*)=5 from rpg9.fichas where id=any(ids) and forcas=m.forcas and pa=m.pa and raca_id<>r and arquetipo_id<>a);
 assert (select count(*)=5 from rpg9.chefes where ficha_id=any(ids) and atual=1);
 assert (select count(*)=5 from rpg9.vinculos where ficha_id=any(ids) and carta_id=comum);
 update rpg9.vinculos set quantidade=2 where ficha_id=ids[2] and carta_id=comum;
 assert (select count(*)=4 from rpg9.vinculos where ficha_id=any(ids) and carta_id=comum and quantidade=1);
 assert (select quantidade=1 from rpg9.vinculos where ficha_id=m.id and carta_id=comum);
 assert (select count(*)=5 from rpg9.efeitos_alvos ea join rpg9.efeitos e on e.id=ea.efeito_id where ea.ficha_id=any(ids) and e.titulo='Condição inicial · 46');
 select * into strict f from rpg9.fichas where id=ids[1];
 select * into strict alvo from rpg9.fichas where id=ids[2];
 select * into strict h from rpg9.cartas where origem_estrutural=f.arquetipo_id and nome='Foco · 46';
 assert h.id<>k;
 assert (select regras->0->>'carta_id'=h.id::text from rpg9.comportamentos_npc where ficha_id=f.id);
 perform public.rpg9_operar(s.id,'estrutura',jsonb_build_object('id',k,'revisao',(select revisao from rpg9.cartas where id=k),'estrutural','habilidade','origem_estrutural',a,'nome','Foco alterado','tipo','Técnica','texto','Nova regra.','pa',3,'limite_uso','livre'));
 assert (select pa=1 and nome='Foco · 46' from rpg9.cartas where id=h.id);
 begin
  perform public.rpg9_operar(s.id,'estrutura',jsonb_build_object('id',h.id,'revisao',h.revisao,'estrutural','habilidade','origem_estrutural',f.arquetipo_id,'nome','Alteração indevida','tipo','Técnica','texto','Nova regra.','pa',3)); raise assert_failure;
 exception when raise_exception then null; end;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas','p_dados',jsonb_build_object(
 'ficha_id',f.id,'revisao',f.revisao,'turno',(rpg9.mesa_da_cena(s.id)).turno,'sessao_id',rpg9.sessao_ativa(s.id),'cena_id',c.id,
 'cena_acoes',(rpg9.mesa_da_cena(s.id)).cena_acoes,'turnos_ativos',true,'acoes',jsonb_build_array(jsonb_build_object('id',h.id,'revisao',h.revisao,'rolar',false)))));
 assert (select pa=f.pa-1 and (forcas#>>'{FM,atual}')::int=(f.forcas#>>'{FM,atual}')::int-1 from rpg9.fichas where id=f.id);
 perform rpg9.controlar_efeito(s.id,'efeito',jsonb_build_object('titulo','Ferido · 46','texto','Efeito somente neste goblin.','publico',true,'alvos',jsonb_build_array(alvo.id),'duracao',2,'ajustes','{"imediato":{"FV":-2},"modificador":{"A":-1}}'::jsonb));
 assert (select (forcas#>>'{FV,atual}')::int=(alvo.forcas#>>'{FV,atual}')::int-2 from rpg9.fichas where id=alvo.id);
 assert (select atual=2 from rpg9.chefes where ficha_id=alvo.id);
 assert (select count(*)=4 from rpg9.chefes where ficha_id=any(ids) and atual=1);
 assert (select count(*)=3 from rpg9.fichas where id=any(ids[3:5]) and forcas=m.forcas and pa=m.pa);
 assert (select forcas=m.forcas and pa=m.pa from rpg9.fichas where id=m.id);
 x:=pg_temp.b46(s.id,c.id,jsonb_build_object('op','duplicar','pedido',gen_random_uuid(),'ficha_id',m.id,'revisao',m.revisao,'nome','Guerreiro · 46'));
 assert (select tipo='modelo' and raca_id=r and arquetipo_id=a from rpg9.fichas where id=(x->>'id')::uuid);
 x:=public.rpg9_operar(s.id,'ficha',jsonb_build_object('tipo','modelo','modelo_tipo','jogador','nome','Ladrão · 46','nivel',1,'atributos',atributos,'estruturas',jsonb_build_object('raca_id',null,'arquetipo_id',ladrao)));
 assert (select tipo='modelo' and raca_id is null and arquetipo_id=ladrao from rpg9.fichas where id=(x->>'id')::uuid);
 perform set_config('request.jwt.claim.sub',jogador.dono_id::text,true);
 set local role authenticated;
 begin perform pg_temp.b46(s.id,c.id,'{"op":"listar"}'); raise assert_failure; exception when insufficient_privilege then null; end;
 begin perform pg_temp.b46(s.id,c.id,d); raise assert_failure; exception when insufficient_privilege then null; end;
 assert not has_table_privilege('authenticated','rpg9.bestiario_config','select');
 reset role;
end $test$;
rollback;
