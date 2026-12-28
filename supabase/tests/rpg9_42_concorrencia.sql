-- Enviar em duas conexões simultâneas. A primeira segura a sala por 3 segundos,
-- a concorrente deve indicar "bloqueada" (55P03). Ambas revertem. Executar só no Laboratório.
begin;
set local lock_timeout='500ms';
do $conc$
declare s public.salas; c rpg9.cenas; v int; d jsonb;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 v:=rpg9.auto_revisao(s.id);
 d:=jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id,'escopo','cena','nivel','hibrido','mecanismo','tempo','revisao',v);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 begin
  perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','automacao_configurar','p_dados',d));
  perform pg_sleep(3);
  perform set_config('rpg9.teste42','exclusiva',true);
 exception when lock_not_available then perform set_config('rpg9.teste42','bloqueada',true); end;
end $conc$;
select current_setting('rpg9.teste42') resultado;
rollback;
