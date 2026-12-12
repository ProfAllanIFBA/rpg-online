do $piloto$
declare
    s public.salas; c rpg9.cenas; f rpg9.fichas; k rpg9.cartas;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
    select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
    select * into strict k from rpg9.cartas where sala_id=s.id and nome='Bola de Fogo';
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte) values(s.id,f.id,k.id,false) on conflict do nothing;
    if c.tatica is null then
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica','{"op":"escala","ativa":true,"largura":16,"altura":9,"grade":true}');
    end if;
    if k.tatica is null then
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',jsonb_build_object('op','regra','carta',k.id,'revisao',k.revisao,
            'forma','circulo','alcance',6,'medida',2));
    end if;
end $piloto$;
