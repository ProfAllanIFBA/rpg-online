-- Só metadados e transporte de bytes de ensaio. Não há upload ao Storage.
begin;
set local plpgsql.check_asserts=on;
do $$
declare s public.salas; c uuid; foto uuid:=gen_random_uuid(); fundo uuid:=gen_random_uuid();
 lote jsonb; r jsonb; nova uuid; x uuid; extra uuid; dados text:='/9j/2Q==';
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',s.mestre_id,'role','authenticated','is_anonymous',false)::text,true);
 select id into strict c from rpg9.cenas where sala_id=s.id and nome='Maré A · Cais das marés · 40';
 select dono_id into strict extra from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 update rpg9.midia set estado='excluir' where sala_id=s.id and estado='ativa';
 update rpg9.ambientacao_arquivos set estado='excluir' where cena_id in(select id from rpg9.cenas where sala_id=s.id) and estado='ativa';
 insert into rpg9.midia(id,sala_id,cena_id,editor_id,estado) values(foto,s.id,c,s.mestre_id,'ativa');
 insert into rpg9.ambientacao_arquivos(id,cena_id,slot,editor_id,estado) values(fundo,c,'ilustracao',s.mestre_id,'ativa');
 assert jsonb_array_length(public.rpg9_operar(s.id,'campanha49','{"acao":"anexos"}'))=2;
 begin
   perform public.rpg9_operar(s.id,'campanha49','{"acao":"exportar","arquivos":{}}');raise assert_failure;
 exception when raise_exception then assert sqlerrm like 'Mídia%';end;
 lote:=public.rpg9_operar(s.id,'campanha49',jsonb_build_object('acao','exportar','arquivos',jsonb_build_object(foto,dados,fundo,dados)));
 r:=public.rpg9_operar(s.id,'campanha49',lote||'{"acao":"restaurar","confirmar":true,"nome":"Teste de anexos 49-B","participantes":true}'::jsonb);
 nova:=(r->>'id')::uuid;
 assert exists(select from public.participantes where sala_id=nova and usuario_id=extra);
 assert (select count(*)=2 from rpg9.aventura_arquivos where sala_id=nova);
 for x in select id from rpg9.aventura_arquivos where sala_id=nova loop
    assert x not in (foto,fundo) and substr(x::text,15,1)='8';
    assert public.rpg9_ler_anexo(nova,x)=dados;
 end loop;
 perform set_config('request.jwt.claim.sub',extra::text,true);
 begin perform public.rpg9_operar(nova,'campanha49',lote||'{"acao":"restaurar","confirmar":true,"nome":"Indevida"}'); raise assert_failure;
 exception when insufficient_privilege then null; end;
end $$;
set constraints all immediate;
select 'Mídias, novos IDs, reinclusão opcional e permissões' as passou;
rollback;
