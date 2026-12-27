-- Duas conexões, uma única correção do piloto. Usar após a escolha dos rebeldes.
begin;
do $ensaio$
declare s public.salas; d rpg9.mundo_decisoes;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict d from rpg9.mundo_decisoes where sala_id=s.id and nome='O destino do vale · Etapa 38';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 perform public.rpg9_alterar_mundo(s.id,'aplicar',jsonb_build_object('id',d.id,'revisao',2,'pedido',d.id,
    'resultado','Permanecer leal ao governo','motivo','Arbitragem do piloto · conferir o caminho do governo sem repetir o diálogo'));
end $ensaio$;
-- Para ensaiar reenvios sobrepostos, manter o bloqueio na primeira conexão por sete segundos antes do commit.
select transaction_timestamp() inicio,clock_timestamp() aplicado,pg_backend_pid() conexao;
commit;
