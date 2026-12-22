-- Preparo idempotente do piloto, na cena aberta da Etapa 24.
do $piloto$
declare s public.salas; c rpg9.cenas; modelo uuid; chefe uuid; copia uuid; k1 uuid; k2 uuid; k3 uuid;
    atributos jsonb:='{"F":2,"A":1,"V":2,"I":1,"P":1,"D":1,"E":1,"C":0,"S":0}';
    fases jsonb;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza' and estado='aberta';
    if exists(select from rpg9.fichas where sala_id=s.id and nome='Guardião de Bronze · Etapa 31') then return; end if;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    k1:=rpg9.salvar_carta(s.id,'{"nome":"Vigília · Etapa 31","tipo":"Técnica","texto":"O guardião vigia a fortaleza. O mestre confirma a ação.","pa":1,"limite_uso":"livre","uso":{"consequencia":{"texto":"Vigília confirmada"}},"fichas_acesso":[]}');
    k2:=rpg9.salvar_carta(s.id,'{"nome":"Brado de bronze · Etapa 31","tipo":"Técnica","texto":"O guardião brada. Ao confirmar, pode mudar de fase. Custa 1 PA e 1 FE.","pa":1,"limite_uso":"turno","uso":{"custo":{"FE":1},"consequencia":{"texto":"Brado confirmado"}},"fichas_acesso":[]}');
    k3:=rpg9.salvar_carta(s.id,'{"nome":"Ímpeto final · Etapa 31","tipo":"Técnica","texto":"O guardião se lança em uma última investida. Custa 1 PA.","pa":1,"limite_uso":"cena","uso":{"consequencia":{"texto":"Ímpeto confirmado"}},"fichas_acesso":[]}');
    insert into rpg9.fichas(sala_id,tipo,modelo_tipo,nome,nivel,atributos,atuais,forcas,pa,pa_turno,pa_turno_manual,formacao_confirmada)
        values(s.id,'modelo','criatura','Modelo · Guardião de Bronze',1,atributos,atributos,
        '{"FV":{"atual":12,"maximo":12,"limite":null},"FM":{"atual":4,"maximo":4,"limite":null},"FE":{"atual":4,"maximo":4,"limite":null}}',
        3,3,3,true) returning id into modelo;
    insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte) values(s.id,modelo,k1,false),(s.id,modelo,k2,false),(s.id,modelo,k3,false);
    insert into rpg9.fichas(sala_id,tipo,modelo_tipo,nome,nivel,atributos,atuais,forcas,pa,pa_turno,pa_turno_manual,formacao_confirmada)
        select f.sala_id,'npc',f.modelo_tipo,'Guardião de Bronze · Etapa 31',f.nivel,f.atributos,f.atuais,f.forcas,f.pa,f.pa_turno,f.pa_turno_manual,true
        from rpg9.fichas f where id=modelo returning id into chefe;
    insert into rpg9.fichas(sala_id,tipo,modelo_tipo,nome,nivel,atributos,atuais,forcas,pa,pa_turno,pa_turno_manual,formacao_confirmada)
        select f.sala_id,'npc',f.modelo_tipo,'Guardião de Bronze · cópia de controle',f.nivel,f.atributos,f.atuais,f.forcas,f.pa,f.pa_turno,f.pa_turno_manual,true
        from rpg9.fichas f where id=modelo returning id into copia;
    insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte)
        select s.id,ids.id,v.carta_id,false from rpg9.vinculos v cross join unnest(array[chefe,copia]) ids(id) where v.ficha_id=modelo;
    insert into rpg9.elenco(sala_id,cena_id,ficha_id,x,y,visivel) values(s.id,c.id,chefe,6800,3500,true),(s.id,c.id,copia,8200,6600,false);
    perform rpg9.conferir_cartas(s.id,chefe); perform rpg9.conferir_cartas(s.id,copia);
    fases:=jsonb_build_array(
        jsonb_build_object('nome','Vigília','gatilhos','[]'::jsonb,'cartas',jsonb_build_array(k1),'bonus','{}'::jsonb,'sugestoes',jsonb_build_array(k1),'publica',true,'visual','Armadura de bronze intacta','cor','ouro'),
        jsonb_build_object('nome','Fúria','gatilhos','[{"tipo":"reserva","reserva":"FV","limiar":8}]'::jsonb,'cartas',jsonb_build_array(k2),'bonus','{"F":2}'::jsonb,'sugestoes',jsonb_build_array(k2),'publica',true,'visual','Fendas incandescentes','cor','vermelho'),
        jsonb_build_object('nome','Último ímpeto','gatilhos','[{"tipo":"reserva","reserva":"FV","limiar":3},{"tipo":"evento","evento":"acao_aplicada"}]'::jsonb,'cartas',jsonb_build_array(k3),'bonus','{"F":3,"A":1}'::jsonb,'sugestoes',jsonb_build_array(k3),'publica',true,'visual','Chamas azuis envolvem a armadura','cor','azul'));
    -- O evento da fase 3 é elegível após chegar à fase 2.
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_chefe',jsonb_build_object('op','salvar','ficha_id',chefe,'sessao_id',c.sessao_id,'revisao',0,'fases',fases));
end $piloto$;
