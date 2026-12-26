-- Piloto experimental persistente, isolado das cartas anteriores.
do $piloto$
declare s public.salas; f rpg9.fichas; moeda uuid; m uuid; c uuid; x text; estoque integer; p int; v int;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 select id into moeda from rpg9.comercio_moedas where sala_id=s.id and nome='Fichas de bronze · 34';
 if moeda is null then
   moeda:=gen_random_uuid();
   perform public.rpg9_alterar_comercio(s.id,'moeda',jsonb_build_object('id',moeda,'nome','Fichas de bronze · 34','ativa',true,'revisao',0));
   perform public.rpg9_alterar_comercio(s.id,'ajuste',jsonb_build_object('id',gen_random_uuid(),'ficha_id',f.id,'moeda_id',moeda,'delta',12,'motivo','Saldo experimental da Etapa 34'));
 end if;
 select id into m from rpg9.comercio_mercadores where sala_id=s.id and nome='Mercador experimental · Etapa 34';
 if m is null then
   m:=gen_random_uuid();
   perform public.rpg9_alterar_comercio(s.id,'mercador',jsonb_build_object('id',m,'nome','Mercador experimental · Etapa 34',
      'visivel',true,'aprovar',false,'condicoes','Preços experimentais por unidade. Ofertas diferentes exigem aprovação do mestre.','revisao',0));
 end if;
 for x,estoque,p,v in values ('Medalhão de cobre · 34',2,4,2),('Runa de prata · 34',1,15,7),('Broche de treino · 34',1,3,1)
 loop
   select id into c from rpg9.cartas where sala_id=s.id and nome=x;
   if c is null then
      insert into rpg9.cartas(sala_id,nome,tipo,texto,uso) values(s.id,x,'Item','Exemplar experimental de comércio, sem efeito de jogo.','{}') returning id into c;
   end if;
   if not exists(select from rpg9.comercio_estoques where sala_id=s.id and mercador_id=m and carta_id=c) then
      perform public.rpg9_alterar_comercio(s.id,'produto',jsonb_build_object('id',c,'mercador_id',m,'moeda_id',moeda,
        'quantidade',estoque,'compra',p,'venda',v,'ativo',true,'revisao',0));
   end if;
 end loop;
end $piloto$;
