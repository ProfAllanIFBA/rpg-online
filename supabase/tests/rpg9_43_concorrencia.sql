-- Enviar em duas conexões simultâneas no Laboratório. Reversão de ambos os pedidos.
begin;
set local lock_timeout='500ms';
do $conc$
declare s public.salas; c rpg9.cenas; f rpg9.fichas; d jsonb; cc int;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza' and estado='aberta';
 select x.* into strict f from rpg9.fichas x join rpg9.elenco e on e.ficha_id=x.id where e.cena_id=c.id and e.participa and x.tipo='npc' order by x.id limit 1;
 select cena_acoes into cc from rpg9.mesas where sala_id=s.id;
 d:=jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id,'cena_acoes',cc,'turno',c.turno,
   'ficha_id',f.id,'revisao',f.revisao,'pedido',gen_random_uuid(),'operacao','valores','dados',jsonb_build_object('pa',f.pa));
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 begin
  perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','intervencao_rapida','p_dados',d));
  perform pg_sleep(5);
  perform set_config('rpg9.teste43','exclusiva',true);
 exception when lock_not_available then perform set_config('rpg9.teste43','bloqueada',true); end;
end $conc$;
select current_setting('rpg9.teste43') resultado;
rollback;
