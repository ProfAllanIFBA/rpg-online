-- Executar após o preparo do piloto, com reversão.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare s public.salas; c rpg9.cenas; f rpg9.fichas; j rpg9.fichas; m rpg9.fichas; copia rpg9.fichas;
    h rpg9.chefes; k rpg9.cartas; a rpg9.acoes_cartas; d jsonb; v jsonb; antes int; e uuid;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
    select * into strict f from rpg9.fichas where sala_id=s.id and nome='Guardião de Bronze · Etapa 31';
    select * into strict j from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
    select * into strict m from rpg9.fichas where sala_id=s.id and nome='Modelo · Guardião de Bronze';
    select * into strict copia from rpg9.fichas where sala_id=s.id and nome='Guardião de Bronze · cópia de controle';
    select * into strict k from rpg9.cartas where sala_id=s.id and nome='Brado de bronze · Etapa 31';
    select * into strict h from rpg9.chefes where ficha_id=f.id;
    d:=jsonb_build_object('ficha_id',f.id,'sessao_id',c.sessao_id,'cena_id',c.id,'turno',c.turno);
    assert h.atual=1 and h.revisao=1;
    -- Negativas e projeção realmente autenticada como convidado.
    perform set_config('request.jwt.claim.sub',j.dono_id::text,true); set local role authenticated;
    begin perform 1 from rpg9.chefes; raise assert_failure; exception when insufficient_privilege then null; end;
    begin perform 1 from rpg9.chefes_historico; raise assert_failure; exception when insufficient_privilege then null; end;
    v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
    assert v->'chefes' @> jsonb_build_array(jsonb_build_object('ficha_id',f.id,'fase','Vigília'));
    assert not (v->'chefes'->0 ?| array['fases','historico','revisao','atual','automatica']);
    begin
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_chefe',d||'{"op":"mudar","revisao":1,"fase":3}');
        raise assert_failure; exception when raise_exception then assert sqlerrm like 'Somente o mestre%',sqlerrm; end;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    begin
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas','p_dados',
            d||jsonb_build_object('revisao',f.revisao,'acoes',jsonb_build_array(jsonb_build_object('id',k.id,'revisao',k.revisao,'rolar',false)))));
        raise assert_failure; exception when raise_exception then assert sqlerrm like 'Selecione ações%',sqlerrm; end;
    -- Queda por efeito normal, sem manipular a reserva diretamente.
    e:=gen_random_uuid();
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','efeito','p_dados',
        jsonb_build_object('id',e,'titulo','Ensaio de FV','publico',false,'alvos',jsonb_build_array(f.id),'ajustes','{"imediato":{"FV":-4}}'::jsonb)));
    -- Reenvio do efeito não repete a entrada.
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','efeito','p_dados',
        jsonb_build_object('id',e,'titulo','Ensaio de FV','publico',false,'alvos',jsonb_build_array(f.id),'ajustes','{"imediato":{"FV":-4}}'::jsonb)));
    reset role;
    select * into strict f from rpg9.fichas where id=f.id;
    assert (f.forcas#>>'{FV,atual}')::int=8;
    assert (select atual=2 and revisao=2 from rpg9.chefes where ficha_id=f.id);
    assert (select delta=2 from rpg9.ajuste_por_efeitos(s.id,f.id,'F'));
    assert not rpg9.carta_bloqueada_fase(s.id,f.id,k.id);
    assert (select regras=jsonb_build_array(jsonb_build_object('carta_id',k.id)) from rpg9.comportamentos_npc where ficha_id=f.id);
    -- Cura não retrocede. A carta continua disponível; custos usuais.
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','descanso','p_dados',
        d||jsonb_build_object('id',gen_random_uuid(),'reserva','FV','pontos',4)));
    reset role;
    select * into strict f from rpg9.fichas where id=f.id;
    assert (select atual=2 from rpg9.chefes where ficha_id=f.id);
    antes:=f.pa;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas','p_dados',
        d||jsonb_build_object('revisao',f.revisao,'acoes',jsonb_build_array(jsonb_build_object('id',k.id,'revisao',k.revisao,'rolar',false)))));
    reset role;
    select * into strict a from rpg9.acoes_cartas where ficha_id=f.id and carta_id=k.id and situacao='pendente';
    assert (select atual=2 from rpg9.chefes where ficha_id=f.id);
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao','p_dados',
        jsonb_build_object('id',a.id,'decisao','aplicar','alvos',jsonb_build_array(f.id))));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao','p_dados',
        jsonb_build_object('id',a.id,'decisao','aplicar','alvos',jsonb_build_array(f.id))));
    reset role;
    assert (select atual=3 and revisao=3 from rpg9.chefes where ficha_id=f.id);
    assert (select delta=3 from rpg9.ajuste_por_efeitos(s.id,f.id,'F'));
    assert (select pa=antes-1 and (forcas#>>'{FE,atual}')::int=3 from rpg9.fichas where id=f.id);
    assert (select count(*)=3 from rpg9.chefes_historico where ficha_id=f.id);
    assert (select count(*)=1 from rpg9.chefes_historico where ficha_id=f.id and origem='acao/'||a.id);
    assert (select to_jsonb(x)=to_jsonb(m) from rpg9.fichas x where x.id=m.id);
    assert (select to_jsonb(x)=to_jsonb(copia) from rpg9.fichas x where x.id=copia.id);
    -- Ocultar o pino impede a leitura da fase diretamente na RPC.
    update rpg9.elenco set visivel=false where ficha_id=f.id and cena_id=c.id;
    perform set_config('request.jwt.claim.sub',j.dono_id::text,true); set local role authenticated;
    v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}'); assert v->'chefes'='[]';
    reset role;
    update rpg9.elenco set visivel=true where ficha_id=f.id and cena_id=c.id;
    -- Corrigir para 1 desliga automação, sem restaurar o custo da carta.
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_chefe',d||'{"op":"corrigir","revisao":3,"fase":1}');
    reset role;
    assert (select atual=1 and not automatica and revisao=4 from rpg9.chefes where ficha_id=f.id);
    assert (select delta=0 from rpg9.ajuste_por_efeitos(s.id,f.id,'F'));
    assert rpg9.carta_bloqueada_fase(s.id,f.id,k.id);
    assert (select pa=antes-1 from rpg9.fichas where id=f.id);
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_chefe',d||'{"op":"automacao","revisao":4,"automatica":true}');
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','efeito','p_dados',
        jsonb_build_object('id',gen_random_uuid(),'titulo','Ensaio de salto','publico',false,'alvos',jsonb_build_array(f.id),'ajustes','{"imediato":{"FV":-10}}'::jsonb)));
    reset role;
    assert (select atual=3 and revisao=6 from rpg9.chefes where ficha_id=f.id);
    assert (select count(*)=6 from rpg9.chefes_historico where ficha_id=f.id);
    assert (select delta=3 from rpg9.ajuste_por_efeitos(s.id,f.id,'F'));
end $teste$;
rollback;
