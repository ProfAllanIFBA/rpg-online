-- Testes adicionais reversíveis no mercador da Etapa 34.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare s public.salas; f rpg9.fichas; m rpg9.comercio_mercadores; e rpg9.comercio_estoques; moeda rpg9.comercio_moedas;
 p1 uuid:=gen_random_uuid(); p2 uuid:=gen_random_uuid(); p3 uuid:=gen_random_uuid(); req jsonb; saldo0 int; r jsonb;
 outra public.salas;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict m from rpg9.comercio_mercadores where sala_id=s.id and nome='Mercador experimental · Etapa 34';
 select * into strict e from rpg9.comercio_estoques where sala_id=s.id and mercador_id=m.id and carta_id=(select id from rpg9.cartas where sala_id=s.id and nome='Runa de prata · 34');
 select * into strict moeda from rpg9.comercio_moedas where sala_id=s.id and id=e.moeda_id;
 select saldo into strict saldo0 from rpg9.comercio_saldos where sala_id=s.id and ficha_id=f.id and moeda_id=moeda.id;
 -- Controle experimental independente de compras já realizadas.
 update rpg9.comercio_estoques set quantidade=1,compra=1000000000,ativo=true where sala_id=s.id and mercador_id=m.id and carta_id=e.carta_id;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 perform public.rpg9_alterar_comercio(s.id,'mercador',jsonb_build_object('id',m.id,'nome',m.nome,'condicoes','Aprovação obrigatória','visivel',true,'aprovar',true,'revisao',m.revisao));
 begin
  perform public.rpg9_alterar_comercio(s.id,'ajuste',jsonb_build_object('id',gen_random_uuid(),'ficha_id',f.id,'moeda_id',moeda.id,'delta',-saldo0-1,'motivo','Ilegal'));
  raise assert_failure;
 exception when raise_exception then assert sqlerrm like '%Saldo insuficiente%'; end;
 reset role;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 req:=jsonb_build_object('id',p1,'ficha_id',f.id,'mercador_id',m.id,'carta_id',e.carta_id,'revisao',e.revisao,'revisao_mercador',m.revisao+1);
 assert public.rpg9_alterar_comercio(s.id,'comprar',req)->>'estado'='pendente';
 begin perform public.rpg9_alterar_comercio(s.id,'comprar',req||'{"motivo":"mudou"}'); raise assert_failure; exception when raise_exception then assert sqlerrm like '%Identificador%'; end;
 assert public.rpg9_alterar_comercio(s.id,'cancelar',jsonb_build_object('id',p1))->>'estado'='cancelada';
 assert public.rpg9_alterar_comercio(s.id,'comprar',req||jsonb_build_object('id',p2))->>'estado'='pendente';
 assert public.rpg9_alterar_comercio(s.id,'comprar',req||jsonb_build_object('id',p3))->>'estado'='pendente';
 reset role;
 assert (select saldo=saldo0 from rpg9.comercio_saldos where ficha_id=f.id and moeda_id=moeda.id);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 assert public.rpg9_alterar_comercio(s.id,'recusar',jsonb_build_object('id',p2))->>'estado'='recusada';
 begin perform public.rpg9_alterar_comercio(s.id,'aprovar',jsonb_build_object('id',p3)); raise assert_failure; exception when raise_exception then assert sqlerrm like '%Saldo insuficiente%'; end;
 reset role;
 assert (select estado='pendente' from rpg9.comercio_transacoes where sala_id=s.id and id=p3);
 assert (select quantidade=1 from rpg9.comercio_estoques where mercador_id=m.id and carta_id=e.carta_id);
 assert (select saldo=saldo0 from rpg9.comercio_saldos where ficha_id=f.id and moeda_id=moeda.id);
 select * into outra from public.salas sl where sl.id<>s.id and not exists(select from public.participantes pp where pp.sala_id=sl.id and pp.usuario_id=f.dono_id) limit 1;
 if outra.id is not null then
  perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
  set local role authenticated;
  begin perform public.rpg9_comercio(outra.id); raise assert_failure; exception when raise_exception then assert sqlerrm like '%não pertence%'; end;
  reset role;
 end if;
end $teste$;
rollback;
