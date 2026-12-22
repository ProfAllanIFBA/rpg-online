-- Instalação única dos nós experimentais; não concede nada nem altera ficha/saldo.
begin;
do $piloto$
declare s public.salas; postura uuid; golpe uuid; h uuid; estudo uuid; comum uuid; segredo uuid; n1 uuid; n2 uuid; n3 uuid; n4 uuid;
 base jsonb:='{"arvore":"Etapa 32 · Caminhos livres","ordem":1,"nivel":1,"visivel":true,"ativa":true}';
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 if exists(select from rpg9.arvore_nos where sala_id=s.id and arvore=base->>'arvore') then raise exception 'Piloto já instalado.'; end if;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 postura := (public.rpg9_operar(s.id,'estrutura','{"estrutural":"arquetipo","nome":"Postura do Guerreiro · 32","texto":"Passivo: +1 D efetivo enquanto desbloqueada. Sem custo de PA.","efeito_equipado":{"D":1}}')->>'id')::uuid;
 golpe := (public.rpg9_operar(s.id,'estrutura','{"estrutural":"arquetipo","nome":"Técnica do Guerreiro · 32","texto":"Desbloqueia o treino Golpe de precisão, sem equipar ou sortear."}')->>'id')::uuid;
 h := (public.rpg9_operar(s.id,'estrutura',jsonb_build_object('estrutural','habilidade','origem_estrutural',golpe,'nome','Golpe de precisão · 32','tipo','Técnica','texto','Treine um golpe preciso: 1 PA. O mestre arbitra o efeito narrativo.','pa',1,'limite_uso','livre'))->>'id')::uuid;
 estudo := (public.rpg9_operar(s.id,'estrutura','{"estrutural":"arquetipo","nome":"Aprendiz de erudição · 32","texto":"Passivo: +1 I efetivo enquanto desbloqueada. Sem custo de PA; caminho independente.","efeito_equipado":{"I":1}}')->>'id')::uuid;
 comum := (public.rpg9_operar(s.id,'carta','{"nome":"Manobra de erudição e espada · 32","tipo":"Técnica","texto":"Use a concentração para preparar uma manobra narrativa com o mestre. Custa 1 PA; recebe no Monte.","pa":1,"limite_uso":"livre","uso":{"nivel_minimo":1},"fichas_acesso":[]}')->>'id')::uuid;
 segredo := (public.rpg9_operar(s.id,'estrutura','{"estrutural":"arquetipo","nome":"Disciplina reservada · 32","texto":"Passivo reservado: +1 P efetivo. Sem PA.","efeito_equipado":{"P":1}}')->>'id')::uuid;
 n1 := (public.rpg9_operar(s.id,'salvar_no_arvore',base||jsonb_build_object('carta_id',postura,'ramo','Guerreiro','atributos','{"F":2}'::jsonb))->>'id')::uuid;
 n2 := (public.rpg9_operar(s.id,'salvar_no_arvore',base||jsonb_build_object('carta_id',golpe,'ramo','Guerreiro','ordem',2,'atributos','{"A":2}'::jsonb,'dependencias',jsonb_build_array(n1)))->>'id')::uuid;
 n3 := (public.rpg9_operar(s.id,'salvar_no_arvore',base||jsonb_build_object('carta_id',estudo,'ramo','Erudição','atributos','{"I":0}'::jsonb))->>'id')::uuid;
 n4 := (public.rpg9_operar(s.id,'salvar_no_arvore',base||jsonb_build_object('carta_id',comum,'ramo','Combinação','ordem',3,'nivel',2,'dependencias',jsonb_build_array(n2,n3)))->>'id')::uuid;
 perform public.rpg9_operar(s.id,'salvar_no_arvore',base||jsonb_build_object('carta_id',segredo,'ramo','Reservado','ordem',3,'visivel',false));
end $piloto$;
commit;
