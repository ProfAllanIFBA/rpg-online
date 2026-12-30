-- Laboratório, duas conexões simultâneas, arquivo inteiro em cada uma.
-- Uma resposta deve obter o bloqueio e a outra aguardar ou falhar por 55P03.
-- A primeira transação mantém o bloqueio por três segundos. Ambas revertem.
begin;
set local lock_timeout='500ms';
do $conc$
declare s public.salas; c rpg9.cenas; jogador uuid; ataque uuid; d jsonb;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 12 · Pátio de treino' and estado='aberta';
 select f.dono_id,a.id into strict jogador,ataque
 from rpg9.acoes_cartas a join rpg9.fichas f on f.id=a.alvejado_id
 where a.cena_id=c.id and a.situacao='pendente' and a.defesa is null and f.tipo='jogador'
    and f.dono_id<>s.mestre_id order by a.id limit 1;
 d:=jsonb_build_object('id',ataque,'cena_id',c.id,'sessao_id',c.sessao_id,'resposta','rolar');
 perform set_config('request.jwt.claim.sub',jogador::text,true);
 set local role authenticated;
 begin
  perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','responder_ataque','p_dados',d));
  perform set_config('rpg9.teste_u04','defesa executada',true);
  perform pg_sleep(3);
 exception when lock_not_available then
  perform set_config('rpg9.teste_u04','bloqueada',true);
 end;
end $conc$;
select current_setting('rpg9.teste_u04') resultado, transaction_timestamp() inicio, clock_timestamp() fim;
rollback;
