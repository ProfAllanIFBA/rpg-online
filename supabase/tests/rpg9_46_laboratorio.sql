-- Piloto experimental, separado das demais cenas do Laboratório. Executar uma vez.
begin;
create function pg_temp.b46(s uuid,c uuid,d jsonb) returns jsonb language sql as $$
 select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao','bestiario','p_dados',d))
$$;
create function pg_temp.op46(s uuid,c uuid,a text,d jsonb) returns jsonb language sql as $$
 select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;
do $pilot$
declare s public.salas; c uuid; rg uuid; rh uuid; ag uuid; al uuid; habilidade uuid; m uuid; g uuid; l uuid;
  f rpg9.fichas; h rpg9.cartas; j rpg9.acoes_cartas; ctx jsonb; ids uuid[]; x jsonb; alvo uuid;
  base jsonb:='{"F":1,"A":1,"V":1,"I":1,"P":1,"D":1,"E":1,"C":1,"S":1}';
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 if exists(select from rpg9.cenas where sala_id=s.id and nome='Etapa 46 · Bestiário experimental') then
   raise exception 'O piloto 46 já existe.';
 end if;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 c:=(public.rpg9_operar(s.id,'criar_cena','{"nome":"Etapa 46 · Bestiário experimental","estado":"aberta","fichas":[]}')->>'id')::uuid;
 perform set_config('rpg9.cena',c::text,true);
 update rpg9.cenas set turnos_ativos=true,vez=null where id=c;
 rg:=(public.rpg9_operar(s.id,'estrutura','{"estrutural":"raca","nome":"Goblin · 46","texto":"Raça experimental, sem balanceamento definitivo. Agilidade +1 enquanto vinculada.","efeito_equipado":{"A":1}}')->>'id')::uuid;
 rh:=(public.rpg9_operar(s.id,'estrutura','{"estrutural":"raca","nome":"Humano · 46","texto":"Modelo experimental sem modificadores."}')->>'id')::uuid;
 ag:=(public.rpg9_operar(s.id,'estrutura','{"estrutural":"arquetipo","nome":"Guerreiro · 46","texto":"Arquétipo experimental. Golpe de treino sempre disponível."}')->>'id')::uuid;
 al:=(public.rpg9_operar(s.id,'estrutura','{"estrutural":"arquetipo","nome":"Ladrão · 46","texto":"Arquétipo experimental sem raça obrigatória."}')->>'id')::uuid;
 habilidade:=(public.rpg9_operar(s.id,'estrutura',jsonb_build_object('estrutural','habilidade','origem_estrutural',ag,'nome','Golpe de treino · 46','tipo','Técnica','texto','1 PA. Ataque 1d+F contra 1d+A; dano 1/2/3 FV.','pa',1,'limite_uso','livre',
 'rolar_acerto',true,'atributo_acerto','F','faixas','[1,2,3]'::jsonb,'resultado_efeito','dano','defesa_estrutural','A','uso','{"consequencia":{"reserva_dano":"FV"}}'::jsonb))->>'id')::uuid;
 perform public.rpg9_operar(s.id,'estrutura',jsonb_build_object('estrutural','habilidade','origem_estrutural',al,'nome','Concentração furtiva · 46','tipo','Técnica','texto','Custa 1 PA e 1 FM.','pa',1,'limite_uso','livre','uso','{"custo":{"FM":1}}'::jsonb));
 m:=(public.rpg9_operar(s.id,'ficha',jsonb_build_object('tipo','modelo','modelo_tipo','criatura','nome','Goblin experimental · 46','nivel',1,'atributos',base,'pa_turno',4,'notas','Exemplo experimental editável.','estruturas',jsonb_build_object('raca_id',rg,'arquetipo_id',null)))->>'id')::uuid;
 g:=(public.rpg9_operar(s.id,'ficha',jsonb_build_object('tipo','modelo','modelo_tipo','jogador','nome','Guerreiro experimental · 46','nivel',1,'atributos',base,'pa_turno',4,'estruturas',jsonb_build_object('raca_id',rh,'arquetipo_id',ag)))->>'id')::uuid;
 l:=(public.rpg9_operar(s.id,'ficha',jsonb_build_object('tipo','modelo','modelo_tipo','jogador','nome','Ladrão experimental · 46','nivel',1,'atributos',base,'pa_turno',4,'estruturas',jsonb_build_object('raca_id',null,'arquetipo_id',al)))->>'id')::uuid;
 ctx:=jsonb_build_object('cena_id',c,'sessao_id',rpg9.sessao_ativa(s.id));
 perform pg_temp.b46(s.id,c,jsonb_build_object('op','configurar','pedido',gen_random_uuid(),'ficha_id',m,'revisao',(select revisao from rpg9.fichas where id=m),'grupo','Etapa 46 · Criaturas'));
 x:=pg_temp.b46(s.id,c,ctx||jsonb_build_object('op','inserir','pedido',gen_random_uuid(),'ficha_id',m,'revisao',(select revisao from rpg9.fichas where id=m),'nome','Goblin 46','quantidade',5));
 ids:=array(select value::uuid from jsonb_array_elements_text(x->'ids'));
 alvo:=ids[1];
 foreach m in array array[g,l] loop
  perform pg_temp.b46(s.id,c,jsonb_build_object('op','configurar','pedido',gen_random_uuid(),'ficha_id',m,'revisao',(select revisao from rpg9.fichas where id=m),'grupo','Etapa 46 · Personagens'));
  x:=pg_temp.b46(s.id,c,ctx||jsonb_build_object('op','inserir','pedido',gen_random_uuid(),'ficha_id',m,'revisao',(select revisao from rpg9.fichas where id=m),'nome',case when m=g then 'Guerreiro 46' else 'Ladrão 46' end,'quantidade',1));
  select * into strict f from rpg9.fichas where id=(x->>'id')::uuid;
  select * into strict h from rpg9.cartas where origem_estrutural=f.arquetipo_id and estrutural='habilidade';
  perform pg_temp.op46(s.id,c,'usar_cartas',ctx||jsonb_build_object('ficha_id',f.id,'revisao',f.revisao,'turno',(rpg9.mesa_da_cena(s.id)).turno,'cena_acoes',(rpg9.mesa_da_cena(s.id)).cena_acoes,'turnos_ativos',true,
    'acoes',jsonb_build_array(jsonb_build_object('id',h.id,'revisao',h.revisao,'rolar',m=g)||case when m=g then jsonb_build_object('alvo_id',alvo,'atributo_defesa','A') else '{}' end)));
  if m=g then
    select * into strict j from rpg9.acoes_cartas where ficha_id=f.id and carta_id=h.id and situacao='pendente';
    perform pg_temp.op46(s.id,c,'responder_ataque',ctx||jsonb_build_object('id',j.id,'resposta','assumir'));
    perform pg_temp.op46(s.id,c,'resolver_acao',ctx||jsonb_build_object('id',j.id,'decisao','aplicar','alvos',jsonb_build_array(alvo)));
  end if;
 end loop;
 perform pg_temp.op46(s.id,c,'efeito',jsonb_build_object('titulo','Desequilibrado · 46','texto','Teste de isolamento: −1 A por dois turnos.','duracao',2,'publico',true,'alvos',jsonb_build_array(alvo),'ajustes','{"modificador":{"A":-1}}'::jsonb));
end $pilot$;
commit;
