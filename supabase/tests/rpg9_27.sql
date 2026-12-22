-- Depois do piloto do Laboratório. Ensaio reversível.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare
    s public.salas; c rpg9.cenas; f rpg9.fichas; k rpg9.cartas; m rpg9.mesas;
    proposta uuid:=gen_random_uuid(); outro uuid:=gen_random_uuid(); um uuid; dois uuid; oculto uuid;
    uso jsonb; d jsonb; v jsonb; rev jsonb; lista jsonb; a rpg9.acoes_cartas; resposta jsonb;
    antes int; fe int; pa int; forma text; evento jsonb;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
    select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
    select * into strict k from rpg9.cartas where sala_id=s.id and nome='Bola de Fogo';
    select * into strict m from rpg9.mesas where sala_id=s.id;
    select id into strict um from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 24';
    select id into strict dois from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 23';
    select id into strict oculto from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 10';
    -- Posições e saldo reproduzíveis, inclusive após usar o piloto na sessão.
    update rpg9.fichas set pa=2,usos_cartas_turno='{}',usos_categorias_turno='{}',
        forcas=jsonb_set(forcas,'{FE,atual}','2') where id=f.id returning * into f;
    update rpg9.elenco set x=case when ficha_id=f.id then 1200 when ficha_id=dois then 3700 else 2450 end,
        y=8000,visivel=ficha_id<>oculto where cena_id=c.id and ficha_id in (um,dois,oculto,f.id);
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    uso:=jsonb_build_object('ficha_id',f.id,'revisao',f.revisao,'turno',c.turno,'turnos_ativos',c.turnos_ativos,
        'cena_id',c.id,'sessao_id',c.sessao_id,'cena_acoes',m.cena_acoes,
        'acoes',jsonb_build_array(jsonb_build_object('id',k.id,'revisao',k.revisao,'rolar',true,'atributo_defesa','A')));
    d:=jsonb_build_object('op','propor','id',proposta,'uso',uso,'x',2450,'y',8000);
    fe:=(f.forcas#>>'{FE,atual}')::int; pa:=f.pa;
    -- Exercita a habilidade estrutural sem acerto e a configuração de linha/cone.
    begin
        perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
        select * into strict k from rpg9.cartas where sala_id=s.id and nome='Pulso retardado';
        update rpg9.fichas set arquetipo_id=k.origem_estrutural where id=f.id returning * into f;
        foreach forma in array array['linha','cone'] loop
            perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',jsonb_build_object('op','regra','carta',k.id,
                'revisao',k.revisao,'forma',forma,'alcance',4,'medida',case when forma='linha' then 1 else 60 end));
            select * into k from rpg9.cartas where id=k.id;
            outro:=gen_random_uuid();
            evento:=jsonb_set(uso,'{acoes,0}',jsonb_build_object('id',k.id,'revisao',k.revisao))
                ||jsonb_build_object('revisao',f.revisao);
            perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
            perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d||jsonb_build_object('id',outro,'uso',evento));
            perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
            v:=public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',jsonb_build_object('op','revisar','id',outro));
            -- Outros NPCs podem estar na cena. Confira os dois alvos e o sigilo pelo ID.
            assert v->'opcoes' @> jsonb_build_array(jsonb_build_object('id',um,'dentro',true),
                jsonb_build_object('id',dois,'dentro',true));
            assert not exists(select from jsonb_array_elements(v->'opcoes') i where i->>'id'=oculto::text);
            if forma='linha' then
                perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',jsonb_build_object('op','cancelar','id',outro));
            else
                perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',jsonb_build_object('op','confirmar','id',outro,
                    'alvos',jsonb_build_array(um),'revisao',v->>'revisao'));
                select * into strict a from rpg9.acoes_cartas where dados->>'proposta_tatica'=outro::text;
                assert a.dados->'alvos_taticos'=jsonb_build_array(um);
                perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao',
                    'p_dados',jsonb_build_object('id',a.id,'decisao','aplicar','alvos',jsonb_build_array(um))));
                assert (select situacao='aplicada' from rpg9.acoes_cartas where id=a.id);
            end if;
        end loop;
        raise sqlstate 'Z0027';
    exception when sqlstate 'Z0027' then null; end;
    select * into f from rpg9.fichas where id=f.id;
    select * into k from rpg9.cartas where sala_id=s.id and nome='Bola de Fogo';
    outro:=gen_random_uuid();
    -- Uma única exposição à resistência só abre um teste por alvo.
    begin
        update rpg9.cartas set uso=jsonb_set(rpg9.cartas.uso,'{consequencia}',
            '{"resistencia":{"atributo":"V","nd":11,"bonus":0},"texto":"O eco distrai o alvo por um instante."}')
            where id=k.id;
        outro:=gen_random_uuid();
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d||jsonb_build_object('id',outro));
        perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
        v:=public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',jsonb_build_object('op','revisar','id',outro));
        assert (v->>'pa')::int=1;
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',jsonb_build_object('op','confirmar','id',outro,
            'alvos',jsonb_build_array(um),'revisao',v->>'revisao'));
        select * into strict a from rpg9.acoes_cartas where dados->>'proposta_tatica'=outro::text;
        resposta:=jsonb_build_object('id',a.id,'cena_id',c.id,'sessao_id',c.sessao_id,'resposta','assumir',
            'alvos',jsonb_build_array(um),'decisao','aplicar');
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','responder_ataque','p_dados',resposta));
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao','p_dados',resposta));
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao','p_dados',resposta));
        assert (select count(*)=1 from rpg9.testes_direcionados where lote=a.id and ficha_id=um);
        raise sqlstate 'Z0027';
    exception when sqlstate 'Z0027' then null; end;
    update rpg9.mesas set faces_dado=7 where sala_id=s.id;
    assert rpg9.na_area('{"forma":"linha","alcance":4,"medida":2}',2,0,4,1);
    assert not rpg9.na_area('{"forma":"linha","alcance":4,"medida":2}',2,0,4,1.01);
    assert rpg9.na_area('{"forma":"cone","alcance":4,"medida":90}',2,0,2,2);
    assert not rpg9.na_area('{"forma":"cone","alcance":4,"medida":90}',2,0,2,2.01);
    assert not rpg9.na_area('{"forma":"cone","alcance":4,"medida":90}',2,0,-1,0);
    begin
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d||'{"x":9900}');
        raise exception 'aceitou fora';
    exception when raise_exception then assert sqlerrm like '%fora do alcance%'; end;
    begin
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas','p_dados',uso));
        raise exception 'desvio';
    exception when raise_exception then assert sqlerrm like '%prévia%'; end;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d||jsonb_build_object('id',outro));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',jsonb_build_object('op','cancelar','id',outro));
    assert (select situacao='cancelada' from rpg9.propostas_taticas where id=outro);
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d);
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d);
    v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
    assert v->'propostas_taticas' @> jsonb_build_array(jsonb_build_object('id',proposta));
    assert position(oculto::text in (v->'propostas_taticas')::text)=0;
    assert exists(select from jsonb_array_elements(v->'cartas') i where i->>'id'=k.id::text and i->'tatica'=k.tatica);
    begin
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',jsonb_build_object('op','confirmar','id',proposta));
        raise exception 'jogador confirmou';
    exception when raise_exception then assert sqlerrm like '%mestre%'; end;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    rev:=public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',jsonb_build_object('op','revisar','id',proposta));
    -- Outros NPCs podem estar na cena. Confira os dois alvos e o sigilo pelo ID.
    assert rev->'opcoes' @> jsonb_build_array(jsonb_build_object('id',um,'dentro',true),
        jsonb_build_object('id',dois,'dentro',true));
    assert not exists(select from jsonb_array_elements(rev->'opcoes') i where i->>'id'=oculto::text);
    assert position(oculto::text in rev::text)=0;
    lista:=jsonb_build_array(um,dois);
    d:=jsonb_build_object('op','confirmar','id',proposta,'revisao',rev->>'revisao','alvos',lista);
    begin
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d||jsonb_build_object('alvos',jsonb_build_array(oculto),'excecao',true));
        raise exception 'oculto';
    exception when raise_exception then assert sqlerrm like '%elegíveis%'; end;
    update rpg9.elenco set x=3800 where cena_id=c.id and ficha_id=dois;
    rev:=public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d);
    assert rev->'rever'='true' and exists(select from jsonb_array_elements(rev->'opcoes') i where i->>'id'=dois::text and i->'dentro'='false');
    assert (select j.pa=f.pa and forcas=f.forcas from rpg9.fichas j where id=f.id);
    d:=d||jsonb_build_object('revisao',rev->>'revisao');
    begin
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d);
        raise exception 'aceitou sem exceção';
    exception when raise_exception then assert sqlerrm like '%Autorize%'; end;
    d:=d||'{"excecao":true}';
    update rpg9.mesas set faces_dado=20 where sala_id=s.id;
    select count(*) into antes from rpg9.cartas_no_chat where sala_id=s.id;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d);
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d);
    assert (select count(*)=antes+1 from rpg9.cartas_no_chat where sala_id=s.id);
    assert (select j.pa=f.pa-1 and (j.forcas#>>'{FE,atual}')::int=fe-1 from rpg9.fichas j where id=f.id);
    assert (select count(*)=2 and count(distinct dados->>'acerto')=1 and bool_and(dados->>'faces_dado'='7')
        from rpg9.acoes_cartas where dados->>'proposta_tatica'=proposta::text);
    for a in select * from rpg9.acoes_cartas where dados->>'proposta_tatica'=proposta::text loop
        resposta:=jsonb_build_object('id',a.id,'cena_id',c.id,'sessao_id',c.sessao_id,'resposta','assumir',
            'alvos',jsonb_build_array(a.alvejado_id),'decisao','aplicar');
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','responder_ataque','p_dados',resposta));
        select (forcas#>>'{FV,atual}')::int into antes from rpg9.fichas where id=a.alvejado_id;
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao','p_dados',resposta));
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao','p_dados',resposta));
        assert (select (forcas#>>'{FV,atual}')::int=antes-(a.dados->>'potencia')::int from rpg9.fichas where id=a.alvejado_id);
    end loop;
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    v:=public.mesa_historico_chat(s.id,c.id,false);
    assert position('Personagem Etapa 10' in v::text)=0;
    update rpg9.cenas set tatica=null,turnos_ativos=false where id=c.id;
    update rpg9.elenco set visivel=false where cena_id=c.id;
    select * into f from rpg9.fichas where id=f.id;
    uso:=jsonb_set(uso,'{revisao}',to_jsonb(f.revisao))||'{"turnos_ativos":false}';
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas','p_dados',uso));
    assert (select j.pa=f.pa and (j.forcas#>>'{FE,atual}')::int=fe-2 from rpg9.fichas j where id=f.id);
end $teste$;
rollback;
