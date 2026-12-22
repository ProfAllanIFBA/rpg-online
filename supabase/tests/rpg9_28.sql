-- Depois do piloto do Laboratório. Ensaio reversível.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare
    s public.salas; c rpg9.cenas; f rpg9.fichas; k rpg9.cartas; m rpg9.mesas;
    proposta uuid:=gen_random_uuid(); um uuid; dois uuid; oculto uuid;
    uso jsonb; d jsonb; v jsonb; a rpg9.acoes_cartas; resposta jsonb;
    fonte uuid:=gen_random_uuid(); outra uuid:=gen_random_uuid(); objeto uuid; r jsonb;
    etapa text; tmp jsonb; uid uuid; teste uuid;
    antes int; fe int; pa int;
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
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    -- Isola os pilotos, mesmo se a cena já tiver sido usada.
    delete from rpg9.propriedades where sala_id=s.id and cena_id=c.id;
    update rpg9.efeitos_alvos x set encerrado=true from rpg9.efeitos e where x.efeito_id=e.id and e.cena_id=c.id
        and x.ficha_id in (um,dois) and e.restricoes?'tipo_condicao';
    select id into strict objeto from rpg9.objetos_cena where cena_id=c.id and nome='Cofre do alojamento';
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',jsonb_build_object('op','fonte','id',fonte,
        'regiao',jsonb_build_array(2100,7500,2600,8100),'etiqueta','inflamavel'));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',jsonb_build_object('op','fonte','id',outra,'objeto',objeto,'etiqueta','reservada'));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',jsonb_build_object('op','fonte','id',outra,'revisao',1,'objeto',objeto,'etiqueta','sigilosa'));
    for r in select value from jsonb_array_elements('[
        {"nome":"Baixa","etiquetas":["eletricidade"],"condicao":"molhado","dano":99,"prioridade":2},
        {"nome":"Calor","etiquetas":["fogo"],"propriedade":"inflamavel","escopo":"regiao","emitir":"vapor",
            "efeito":{"alvo":"atingidos","efeito":{"titulo":"Bruma","duracao":1}}},
        {"nome":"Vapor","etiquetas":["vapor"],"emitir":"fogo","efeito":{"alvo":"atingidos","efeito":{"titulo":"Névoa","duracao":1}}},
        {"nome":"Teste reservado","etiquetas":["vapor"],"efeito":{"alvo":"atingidos","resistencia":{"atributo":"V","nd":9999,"bonus":0,"etiquetas":["fogo"]},
            "falha":{"titulo":"Abalo","duracao":1}}},
        {"nome":"Volta","etiquetas":["fogo"],"propriedade":"ardendo","transformar":"inflamavel"}
    ]') loop
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',jsonb_build_object('op','regra','id',gen_random_uuid(),
            'regra','{"ativa":true,"publica":true,"prioridade":30}'::jsonb||r));
    end loop;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','efeito','p_dados',
        jsonb_build_object('titulo','Óleo','publico',true,'restricoes','{"tipo_condicao":"oleo"}'::jsonb,'alvos',jsonb_build_array(um))));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','efeito','p_dados',
        jsonb_build_object('titulo','Molhado','restricoes','{"tipo_condicao":"molhado"}'::jsonb,'alvos',jsonb_build_array(dois))));
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
    assert v->'ambiente_elemental'='[]' and position('sigilosa' in v::text)=0 and position('inflamavel' in v::text)=0;
    foreach etapa in array array['listar','regra','previa','retirar','fonte','automacao'] loop
        begin
            perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',jsonb_build_object('op',etapa,'id',fonte));
            raise exception 'permitiu acesso direto';
        exception when raise_exception then assert sqlerrm like '%mestre%'; end;
    end loop;
    assert not has_table_privilege('authenticated','rpg9.reacoes_elementais','select')
        and not has_table_privilege('anon','rpg9.propriedades','select')
        and not has_function_privilege('authenticated','rpg9.operar_elementos(public.salas,uuid,jsonb)','execute');
    update rpg9.mesas set faces_dado=7 where sala_id=s.id;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d);
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    v:=public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',jsonb_build_object('op','revisar','id',proposta));
    -- Outros NPCs podem estar na cena. Confira os dois alvos e o sigilo pelo ID.
    assert v->'opcoes' @> jsonb_build_array(jsonb_build_object('id',um,'dentro',true),
        jsonb_build_object('id',dois,'dentro',true));
    assert not exists(select from jsonb_array_elements(v->'opcoes') i where i->>'id'=oculto::text);
    update rpg9.mesas set faces_dado=20 where sala_id=s.id;
    d:=jsonb_build_object('op','confirmar','id',proposta,'revisao',v->>'revisao','alvos',jsonb_build_array(um,dois));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d);
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_tatica',d);
    assert (select j.pa=f.pa-1 and (j.forcas#>>'{FE,atual}')::int=fe-1 from rpg9.fichas j where id=f.id);
    for a in select * from rpg9.acoes_cartas where dados->>'proposta_tatica'=proposta::text order by alvejado_id=um desc loop
        resposta:=jsonb_build_object('id',a.id,'cena_id',c.id,'sessao_id',c.sessao_id,'resposta','assumir',
            'alvos',jsonb_build_array(a.alvejado_id),'decisao','aplicar','op','previa');
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','responder_ataque','p_dados',resposta));
        v:=public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',resposta);
        if a.alvejado_id=um then
            assert jsonb_array_length(v->'itens')=2 and jsonb_array_length(v#>'{itens,0,passos}')=4, v;
            assert jsonb_array_length(v#>'{itens,1,passos}')=2;
            update rpg9.elenco set x=2700 where cena_id=c.id and ficha_id=um;
            begin
                perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao','p_dados',
                    resposta||jsonb_build_object('revisao_elemental',v->'revisao')));
                raise exception 'aceitou prévia antiga';
            exception when raise_exception then assert sqlerrm like '%Revise as interações%'; end;
            update rpg9.elenco set x=2450 where cena_id=c.id and ficha_id=um;
            update rpg9.fichas set afinidades='{"fogo":{"protege_condicao":true}}' where id=um;
            tmp:=public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',resposta);
            assert tmp#>>'{itens,0,passos,0,bloqueio}'='Proteção contra a condição';
            update rpg9.fichas set afinidades='{}' where id=um;
            tmp:=public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',resposta||jsonb_build_object('ignorar',jsonb_build_array(v#>'{itens,0,passos,1,chave}')));
            assert jsonb_array_length(tmp#>'{itens,0,passos}')=1;
        else
            assert v->'itens'='[]',v;
        end if;
        resposta:=resposta||jsonb_build_object('revisao_elemental',v->'revisao');
        for i in 1..2 loop
            perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao','p_dados',resposta));
            if i=1 then select count(*) into antes from public.eventos where sala=s.id::text;
            else assert (select count(*)=antes from public.eventos where sala=s.id::text); end if;
        end loop;
    end loop;
    v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
    assert v->'acoes_recentes' @? '$[*].interacoes[*] ? (@.nome == "Vapor")';
    assert (select count(*)=6 from rpg9.reacoes_elementais where evento=proposta);
    assert (select count(*)=1 from rpg9.efeitos_ativos_da_ficha(s.id,um) where restricoes->>'tipo_condicao'='em-chamas');
    assert not exists(select from rpg9.efeitos_ativos_da_ficha(s.id,dois) where restricoes->>'tipo_condicao'='em-chamas');
    select id into strict teste from rpg9.testes_direcionados where ficha_id=um and regra?'elemental' and faces_dado=7 and resolvido_em is null;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','rolar_teste_direcionado',
        'p_dados',jsonb_build_object('id',teste,'cena_id',c.id,'sessao_id',c.sessao_id)));
    assert exists(select from rpg9.efeitos_ativos_da_ficha(s.id,um) where titulo='Abalo');
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    v:=public.mesa_historico_chat(s.id,c.id,false);
    assert not (public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}')->'acoes_recentes' @? '$[*].interacoes');
    assert position('sigilosa' in v::text)=0 and position('inflamavel' in v::text)=0 and position('Calor' in v::text)=0
        and position('Ignição' in v::text)>0;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    -- Mesma carta piloto, com etiquetas temporárias e sem mapa. Um único
    -- resultado cobre dois alvos, com afinidades distintas.
    update rpg9.cenas set tatica=null,turnos_ativos=false where id=c.id;
    update rpg9.elenco set visivel=false where cena_id=c.id;
    update rpg9.fichas set afinidades=case when id=um then '{"eletricidade":{"imune":true}}'::jsonb
        else '{"eletricidade":{"reducao":1,"amplificacao":3}}' end where id in (um,dois);
    update rpg9.cartas set uso=jsonb_set(k.uso,'{consequencia,etiquetas_dano}','["eletricidade","agua","gelo"]'),
        rolar_acerto=false,atributo_acerto=null where id=k.id;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',jsonb_build_object('op','fonte','id',outra,'revisao',2,'objeto',objeto,'etiqueta','agua'));
    select * into f from rpg9.fichas where id=f.id;
    uso:=jsonb_set(uso,'{revisao}',to_jsonb(f.revisao))||'{"turnos_ativos":false}';
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas','p_dados',uso));
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    select * into strict a from rpg9.acoes_cartas where sala_id=s.id and cena_id=c.id and ficha_id=f.id and carta_id=k.id and situacao='pendente';
    assert (select j.pa=f.pa and (j.forcas#>>'{FE,atual}')::int=fe-2 from rpg9.fichas j where id=f.id);
    resposta:=jsonb_build_object('op','previa','id',a.id,'alvos',jsonb_build_array(um,dois,um),'decisao','aplicar');
    v:=public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',resposta);
    assert v::text not like '%Congelamento%';
    resposta:=resposta||jsonb_build_object('objeto_elemental',objeto);
    v:=public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',resposta);
    assert v::text like '%Congelamento%' and v::text like '%Extinção%' and v::text not like '%Baixa%',v;
    assert (v->'danos'->>um::text)::int=0 and (v->'danos'->>dois::text)::int=(a.dados->>'potencia')::int+4,v;
    begin
        update rpg9.fichas set afinidades='{"eletricidade":{"imune":true,"amplificacao":10}}' where id=dois;
        tmp:=public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',resposta);
        assert tmp->'danos'->>dois::text='0' and tmp::text like '%Imunidade%';
        raise sqlstate 'Z0028';
    exception when sqlstate 'Z0028' then null; end;
    select regra,id into r,uid from rpg9.regras_elementais where sala_id=s.id and regra->>'nome'='Condução';
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',jsonb_build_object('op','regra','id',uid,
        'revisao',(select revisao from rpg9.regras_elementais where id=uid),'regra',r||'{"ativa":false}'));
    tmp:=public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',resposta);
    assert tmp::text like '%Baixa%' and tmp::text not like '%Condução%';
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',jsonb_build_object('op','regra','id',uid,
        'revisao',(select revisao from rpg9.regras_elementais where id=uid),'regra',r));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos','{"op":"automacao","ativa":false}');
    assert public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',resposta)->'itens'='[]';
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_elementos','{"op":"automacao","ativa":true}');
    begin
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao',
            'p_dados',resposta||'{"decisao":"dispensar"}'));
        assert not exists(select from rpg9.reacoes_elementais where acao_id=a.id);
        assert (select situacao='dispensada' from rpg9.acoes_cartas where id=a.id);
        raise sqlstate 'Z0028';
    exception when sqlstate 'Z0028' then null; end;
    begin
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao',
            'p_dados',resposta||'{"manual_elemental":true}'));
        assert not exists(select from rpg9.reacoes_elementais where acao_id=a.id);
        assert (select situacao='aplicada' from rpg9.acoes_cartas where id=a.id);
        raise sqlstate 'Z0028';
    exception when sqlstate 'Z0028' then null; end;
    v:=public.rpg9_na_cena(s.id,c.id,'rpg9_elementos',resposta);
    select (forcas#>>'{FV,atual}')::int into antes from rpg9.fichas where id=dois;
    for i in 1..2 loop
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao',
            'p_dados',resposta||jsonb_build_object('revisao_elemental',v->'revisao')));
    end loop;
    assert (select etiqueta='congelado' from rpg9.propriedades where id=outra);
    assert not exists(select from rpg9.efeitos_ativos_da_ficha(s.id,um) where restricoes->>'tipo_condicao'='em-chamas');
    assert (select (forcas#>>'{FV,atual}')::int=antes-(a.dados->>'potencia')::int-4 from rpg9.fichas where id=dois);
    assert (select count(*)=3 from rpg9.reacoes_elementais where evento=a.id);
end $teste$;
rollback;
