-- Piloto editável na cena do Explorador; não desloca as fichas de cenas existentes.
do $piloto$
declare s public.salas; c uuid; v record; receita uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select id into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 if exists(select from rpg9.acampamentos where cena_id=c) then return; end if;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 perform public.rpg9_alterar_acampamento(s.id,c,'camp','{"aberto":true}');
 for v in select * from (values
 ('Pausa breve · 36','descanso','{"minutos":10,"recupera":{"FV":1},"sucesso":"Pausa concluída."}'::jsonb),
 ('Conversa ao redor da fogueira · 36','conversa','{"minutos":25,"sucesso":"Conversa concluída."}'::jsonb),
 ('Estudar anotações · 36','estudo','{"minutos":30,"teste":{"atributo":"I","nd":10},"sucesso":"Anotações examinadas.","falha":"Estudo inconclusivo."}'::jsonb),
 ('Treino experimental · 36','treinamento','{"minutos":60,"custos":{"FM":1},"xp":1,"sucesso":"Treino concluído."}'::jsonb)
 ) x(nome,tipo,regra) loop
  perform public.rpg9_alterar_acampamento(s.id,c,'atividade',jsonb_build_object('id',gen_random_uuid(),'nome',v.nome,'tipo',v.tipo,'visivel',true,'regra',v.regra));
 end loop;
 for v in select id,nome,regra from rpg9.receitas where sala_id=s.id and nome in ('Veneno do Vau','Reparo de oficina') loop
  perform public.rpg9_alterar_acampamento(s.id,c,'atividade',jsonb_build_object('id',gen_random_uuid(),'nome',v.nome||' · Acampamento 36','tipo',case v.regra->>'tipo' when 'fabricar' then 'fabricacao' else 'reparacao' end,'visivel',true,'regra',jsonb_build_object('receita_id',v.id)));
 end loop;
end $piloto$;
