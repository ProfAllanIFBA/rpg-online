-- Início do piloto com a mesma identificação em duas conexões sobrepostas.
-- Executar em ambas com o MESMO UUID em rpg9.pedido39 e pg_sleep só na primeira.
do $abrir$
declare s public.salas; m rpg9.fluxos; f uuid; pedido uuid:=current_setting('rpg9.pedido39')::uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict m from rpg9.fluxos where sala_id=s.id and nome='Baú das marés · 39' and ativo;
 select id into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 perform public.rpg9_fluxos(s.id,m.cena_id,'iniciar',jsonb_build_object('id',m.id,'revisao',m.revisao,'ficha',f,'pedido',pedido));
 assert (select count(*)=1 from rpg9.fluxo_execucoes where sala_id=s.id and id=pedido and atual='bau' and revisao=2);
end $abrir$;
