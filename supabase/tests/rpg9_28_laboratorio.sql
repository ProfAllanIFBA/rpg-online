-- Pilotos editáveis exclusivamente no Laboratório. Não substitui regras editadas.
do $piloto$
declare s public.salas; c rpg9.cenas; k rpg9.cartas; r jsonb;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
    select * into strict k from rpg9.cartas where sala_id=s.id and nome='Bola de Fogo';
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    if not coalesce(k.uso#>'{consequencia,etiquetas_dano}','[]')?'fogo' then
        update rpg9.cartas set uso=rpg9.validar_uso(jsonb_set(k.uso,'{consequencia,etiquetas_dano}',
            coalesce(k.uso#>'{consequencia,etiquetas_dano}','[]')||'["fogo"]')),revisao=revisao+1 where id=k.id;
    end if;
    for r in select value from jsonb_array_elements('[
        {"nome":"Condução","etiquetas":["eletricidade"],"condicao":"molhado","dano":2},
        {"nome":"Ignição","etiquetas":["fogo"],"condicao":"oleo","efeito":{"alvo":"atingidos","efeito":{
            "titulo":"Em chamas","restricoes":{"tipo_condicao":"em-chamas"},"etiquetas":["fogo"],"duracao":2,"publico":true}}},
        {"nome":"Extinção","etiquetas":["agua"],"condicao":"em-chamas","efeito":{"alvo":"atingidos","efeito":{
            "titulo":"Apagar","remover_condicao":"em-chamas"}}},
        {"nome":"Congelamento","etiquetas":["gelo"],"propriedade":"agua","transformar":"congelado"},
        {"nome":"Combustão","etiquetas":["fogo"],"propriedade":"inflamavel","transformar":"ardendo"}
    ]') loop
        if not exists(select from rpg9.regras_elementais where sala_id=s.id and regra->'nome'=r->'nome') then
            perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',jsonb_build_object('op','regra','id',gen_random_uuid(),
                'regra',r||'{"ativa":true,"publica":true,"prioridade":50}'));
        end if;
    end loop;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos','{"op":"automacao","ativa":true}');
end $piloto$;
