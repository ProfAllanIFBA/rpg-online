-- Executar uma vez. Sem alteração dos atributos ou da composição das cenas existentes.
do $piloto$
declare s public.salas; c rpg9.cenas; f rpg9.fichas; modelo uuid; magia uuid; luz uuid;
    atributos jsonb:='{"A":2,"C":0,"D":0,"E":1,"F":0,"I":0,"P":1,"S":0,"V":1}';
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
    select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
    if exists(select from rpg9.cartas where sala_id=s.id and nome='Chamar o lume · Etapa 30') then return; end if;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    magia:=rpg9.salvar_carta(s.id,'{"nome":"Chamar o lume · Etapa 30","tipo":"Magia","texto":"O mestre confirma a chegada do espírito na cena. O controlador da origem conduz o lume. Cada uso cria uma ficha independente.","alvo":"Usuário","pa":1,"limite_uso":"livre","uso":{},"fichas_acesso":[]}'::jsonb);
    luz:=rpg9.salvar_carta(s.id,'{"nome":"Clarão do lume · Etapa 30","tipo":"Magia","texto":"Revele um detalhe próximo com luz azul. O mestre narra o que pode ser visto. Gasta uma carga.","pa":1,"limite_uso":"livre","uso":{"consumo":1,"custo":{"FE":1}},"fichas_acesso":[]}'::jsonb);
    insert into rpg9.fichas(sala_id,tipo,modelo_tipo,nome,nivel,atributos,atuais,forcas,pa,pa_turno,pa_turno_manual,formacao_confirmada)
        values(s.id,'modelo','criatura','Espírito do lume',1,atributos,atributos,
            '{"FV":{"atual":6,"limite":null,"maximo":6},"FM":{"atual":2,"limite":null,"maximo":2},"FE":{"atual":2,"limite":null,"maximo":2}}',
            2,2,2,true) returning id into modelo;
    insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte,quantidade) values(s.id,modelo,luz,false,2),(s.id,f.id,magia,false,1);
    insert into rpg9.comportamentos_npc values(modelo,true,false,jsonb_build_array(jsonb_build_object('carta_id',luz)));
    update rpg9.fichas set revisao=revisao+1 where id=f.id;
    perform rpg9.conferir_cartas(s.id,f.id);
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_invocacao',jsonb_build_object('op','salvar','sessao_id',c.sessao_id,
        'carta_id',magia,'modelo_id',modelo,'especie','Espírito','controle','origem','unidade','turnos','quantidade',1,'ativa',true,'revisao',0));
end $piloto$;
