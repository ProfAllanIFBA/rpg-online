-- Receita editável na sala existente. Mantém elenco, regras táticas e saldos.
do $piloto$
declare s public.salas; c rpg9.cenas; fogo uuid; apoio uuid;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
    if exists(select from rpg9.tecnicas where sala_id=s.id and id='c1659674-6ed8-4b3d-a7dd-575592948529') then return; end if;
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
    select id into strict fogo from rpg9.cartas where sala_id=s.id and nome='Bola de Fogo';
    select id into strict apoio from rpg9.cartas where sala_id=s.id and basica and nome='Golpe desarmado (soco ou chute)';
    -- Também permite ao NPC conduzir enquanto o convidado oferece apoio.
    insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte)
        select s.id,f.id,fogo,false from rpg9.fichas f where f.sala_id=s.id and f.nome='Personagem Etapa 24'
        on conflict do nothing;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_dupla',jsonb_build_object('op','salvar','id','c1659674-6ed8-4b3d-a7dd-575592948529',
        'revisao',0,'ativa',true,'nome','Chama em dupla','resumo','O apoio abre espaço. Bola de Fogo faz um ataque conjunto. Cada alvo pode se defender antes do dano de fogo.',
        'cartas',jsonb_build_array(fogo,apoio),'adicionais','[{},{}]'::jsonb));
end $piloto$;

-- No Pátio já estão os dois jogadores de controladores distintos. A técnica
-- de alvo único permite repetir o piloto sem deslocá-los de suas cenas.
do $patio$
declare s public.salas; c rpg9.cenas; golpe uuid;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
    if exists(select from rpg9.tecnicas where sala_id=s.id and id='e524df6a-0325-40c8-948b-ecc7f572fbc1') then return; end if;
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 12 · Pátio de treino';
    select id into strict golpe from rpg9.cartas where sala_id=s.id and basica and nome='Golpe desarmado (soco ou chute)';
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_dupla',jsonb_build_object('op','salvar','id','e524df6a-0325-40c8-948b-ecc7f572fbc1',
        'revisao',0,'ativa',true,'nome','Golpe em dupla','resumo','O apoio abre a guarda do alvo. Quem conduz faz o golpe desarmado com defesa e dano da carta.',
        'cartas',jsonb_build_array(golpe,golpe),'adicionais','[{},{}]'::jsonb));
end $patio$;
