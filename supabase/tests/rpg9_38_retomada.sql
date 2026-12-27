-- Após a correção do piloto. Não deixa sessão ou mensagens persistidas.
begin;
set local plpgsql.check_asserts=on;
do $retomar$
declare s public.salas; c rpg9.cenas; outra uuid; sess uuid; antes jsonb; convidado uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 select id into strict outra from rpg9.cenas where sala_id=s.id and estado='aberta' and sessao_id is not distinct from c.sessao_id and id<>c.id limit 1;
 select dono_id into strict convidado from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 antes:=public.rpg9_mundo(s.id);
 perform public.rpg9_na_cena(s.id,outra,'rpg9_cena','{}');
 assert public.rpg9_mundo(s.id)=antes;
 perform public.rpg9_operar(s.id,'criar_sessao',jsonb_build_object('titulo','Retomada reversível 38'));
 reset role;
 sess:=rpg9.sessao_ativa(s.id);
 assert sess is not null and sess is distinct from c.sessao_id;
 set local role authenticated;
 assert public.rpg9_mundo(s.id)=antes;
 perform public.rpg9_operar(s.id,'ativar_sessao',jsonb_build_object('sessao_id',c.sessao_id));
 reset role;
 assert rpg9.sessao_ativa(s.id) is not distinct from c.sessao_id;
 set local role authenticated;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_cena','{}');
 assert public.rpg9_mundo(s.id)=antes;
 perform set_config('request.jwt.claim.sub',convidado::text,true);
 assert public.rpg9_mundo(s.id)='{"avisos":["A Guarda retomou o controle da muralha."]}'::jsonb;
end $retomar$;
rollback;
