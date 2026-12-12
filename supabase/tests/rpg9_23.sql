-- Executar no Supabase depois da migração da Etapa 23. O piloto deste ensaio é revertido.
begin;

create function pg_temp.editar_mundi(sala uuid, acao text, dados jsonb)
returns void language sql as $$
    select public.rpg9_alterar_mapa_mundi(sala,acao,dados||jsonb_build_object(
        'revisao',public.rpg9_mapa_mundi(sala)->'revisao'))
$$;

create function pg_temp.prever_viagem(sala uuid, rota uuid, viagem uuid)
returns jsonb language sql as $$
    select jsonb_build_object('id',viagem,'rota_id',rota,'revisao',p->'revisao',
        'minuto',p->'minuto','sessao_id',p->'sessao_id')
    from public.rpg9_mapa_mundi(sala,rota) p
$$;

do $teste$
declare
    sala public.salas;
    visitante uuid;
    outro uuid;
    ficha uuid;
    encontro uuid;
    vila uuid:=gen_random_uuid();
    fortaleza uuid:=gen_random_uuid();
    oculta uuid:=gen_random_uuid();
    estrada uuid:=gen_random_uuid();
    trilha uuid:=gen_random_uuid();
    atalho uuid:=gen_random_uuid();
    viagem uuid:=gen_random_uuid();
    recurso uuid;
    pouco uuid;
    recarga uuid;
    minuto bigint;
    inicio timestamptz:=clock_timestamp();
    sessao uuid;
    mapa jsonb;
    historico jsonb;
    pedido jsonb;
    efeito uuid:=gen_random_uuid();
    total bigint;
begin
    select * into strict sala from public.salas where modo='rpg9' and nome='Laboratório de Testes';
    perform 1 from public.salas where id=sala.id for update;
    select f.dono_id into strict visitante from rpg9.fichas f
        join public.participantes p on p.sala_id=f.sala_id and p.usuario_id=f.dono_id
        where f.sala_id=sala.id and f.nome='Allan1' and f.tipo='jogador' and f.formacao_confirmada;
    select p.usuario_id into outro from public.participantes p
        where p.sala_id<>sala.id and not exists(
            select from public.participantes l where l.sala_id=sala.id and l.usuario_id=p.usuario_id) limit 1;
    assert visitante<>sala.mestre_id;
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform set_config('rpg9.cena','',true);
    minuto:=rpg9.minuto_da_mesa(sala.id);
    sessao:=rpg9.sessao_ativa(sala.id);

    assert not has_table_privilege('authenticated','rpg9.localidades','SELECT');
    assert not has_table_privilege('authenticated','rpg9.rotas_mundi','SELECT');
    assert not has_table_privilege('authenticated','rpg9.viagens_mundi','SELECT');
    assert not has_table_privilege('authenticated','rpg9.posicoes_mundi','SELECT');
    assert not has_function_privilege('anon','public.rpg9_mapa_mundi(uuid,uuid,boolean)','EXECUTE');
    assert not has_function_privilege('authenticated','rpg9.estoque_viagem(uuid,uuid,jsonb)','EXECUTE');

    ficha:=(public.rpg9_operar(sala.id,'ficha','{"tipo":"npc","nome":"Ensaio reversível 23","nivel":1,
        "atributos":{"F":2,"A":2,"V":2,"I":2,"P":2,"D":2,"E":2,"C":2,"S":2}}')->>'id')::uuid;
    encontro:=rpg9.gerir_cena(sala.id,'criar_cena','{"nome":"Encontro reservado 23","estado":"preparada","fichas":[]}');
    insert into rpg9.cartas(sala_id,nome,tipo,texto) values(sala.id,'Provisões reversíveis 23','Item','Recurso do ensaio de viagens.') returning id into recurso;
    insert into rpg9.cartas(sala_id,nome,tipo,texto) values(sala.id,'Água reversível 23','Item','Recurso do ensaio de viagens.') returning id into pouco;
    insert into rpg9.cartas(sala_id,nome,tipo,texto) values(sala.id,'Recarga reversível 23','Item','Recurso do ensaio de viagens.') returning id into recarga;
    insert into rpg9.vinculos(sala_id,ficha_id,carta_id,quantidade)
    values(sala.id,ficha,recurso,2),(sala.id,ficha,pouco,1);
    insert into rpg9.recargas_narrativas(sala_id,carta_id,ficha_id,tipo,libera_minuto,chat_id)
    values(sala.id,recarga,ficha,'hora',minuto+45,rpg9.sessao_ativa(sala.id));
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',efeito,
        'titulo','Vencimento reversível 23','publico',true,'alvos',jsonb_build_array(ficha),
        'duracao',40,'duracao_unidade','minutos','ajustes','{"modificador":{"D":1}}'::jsonb));

    perform pg_temp.editar_mundi(sala.id,'localidade',jsonb_build_object(
        'id',vila,'nome','Vila reversível 23','x',18,'y',65,'visivel',true));
    perform pg_temp.editar_mundi(sala.id,'localidade',jsonb_build_object(
        'id',fortaleza,'nome','Fortaleza reversível 23','x',75,'y',35,'visivel',true,'cena_id',encontro));
    perform pg_temp.editar_mundi(sala.id,'localidade',jsonb_build_object(
        'id',oculta,'nome','Covil reservado 23','descricao','Descrição secreta 23','x',51,'y',25));
    perform pg_temp.editar_mundi(sala.id,'rota',jsonb_build_object(
        'id',estrada,'nome','Estrada reversível 23','origem_id',vila,'destino_id',fortaleza,'duracao',1,'unidade','horas',
        'visivel',true,'pagador_id',ficha,'itens',jsonb_build_array(jsonb_build_object('carta_id',recurso,'quantidade',2)),
        'encontro_id',encontro));
    perform pg_temp.editar_mundi(sala.id,'rota',jsonb_build_object(
        'id',trilha,'nome','Passagem reservada 23','origem_id',fortaleza,'destino_id',oculta,
        'duracao',15,'unidade','minutos','visivel',true,'ida_e_volta',false));
    perform pg_temp.editar_mundi(sala.id,'rota',jsonb_build_object(
        'id',atalho,'nome','Trilha reservada 23','origem_id',vila,'destino_id',fortaleza,'duracao',2,'unidade','dias',
        'pagador_id',ficha,'itens',jsonb_build_array(
            jsonb_build_object('carta_id',recurso,'quantidade',1),jsonb_build_object('carta_id',pouco,'quantidade',2))));
    perform pg_temp.editar_mundi(sala.id,'localizacao',jsonb_build_object('id',vila));

    pedido:=pg_temp.prever_viagem(sala.id,estrada,viagem);
    mapa:=public.rpg9_mapa_mundi(sala.id,estrada);
    assert mapa->>'origem'='Vila reversível 23' and mapa->>'destino'='Fortaleza reversível 23';
    assert mapa->>'encontro'='Encontro reservado 23' and mapa#>>'{custos,0,saldo}'='2';
    assert not exists(select from rpg9.viagens_mundi where sala_id=sala.id and id=viagem);
    assert rpg9.minuto_da_mesa(sala.id)=minuto, 'Dispensar a prévia não altera o relógio.';
    assert public.rpg9_mapa_mundi(sala.id)->>'local_id'=vila::text;

    perform set_config('request.jwt.claim.sub',visitante::text,true);
    execute 'set local role authenticated';
    mapa:=public.rpg9_mapa_mundi(sala.id);
    assert mapa->>'local_id'=vila::text and mapa::text like '%Estrada reversível 23%';
    assert mapa::text not like '%'||oculta::text||'%' and mapa::text not like '%'||trilha::text||'%'
        and mapa::text not like '%'||atalho::text||'%' and mapa::text not like '%'||encontro::text||'%'
        and mapa::text not like '%Descrição secreta 23%' and not mapa?'revisao';
    begin
        perform * from rpg9.localidades where id=oculta;
        assert false, 'Leitura direta pelo convidado.';
    exception when insufficient_privilege then null;
    end;
    begin
        perform * from rpg9.rotas_mundi where id=trilha;
        assert false, 'Leitura direta da rota pelo convidado.';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.rpg9_mapa_mundi(sala.id,trilha);
        assert false, 'Prévia direta da rota pelo convidado.';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.rpg9_mapa_mundi(sala.id,null,true);
        assert false, 'Catálogo lido pelo convidado.';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.rpg9_confirmar_viagem(sala.id,pedido);
        assert false, 'Confirmação aceita para convidado.';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.rpg9_alterar_mapa_mundi(sala.id,'localizacao',jsonb_build_object('id',oculta));
        assert false, 'Ajuste aceito para convidado.';
    exception when insufficient_privilege then null;
    end;
    reset role;
    if outro is not null then
        perform set_config('request.jwt.claim.sub',outro::text,true);
        begin
            perform public.rpg9_mapa_mundi(sala.id);
            assert false, 'Leitura por usuário de outra sala.';
        exception when raise_exception then assert sqlerrm like '%não pertence%';
        end;
    end if;

    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform pg_temp.editar_mundi(sala.id,'revelar_localidade',jsonb_build_object('id',oculta,'visivel',true));
    perform set_config('request.jwt.claim.sub',visitante::text,true);
    mapa:=public.rpg9_mapa_mundi(sala.id);
    assert mapa::text like '%Covil reservado 23%' and mapa::text like '%Passagem reservada 23%';
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform pg_temp.editar_mundi(sala.id,'revelar_rota',jsonb_build_object('id',trilha,'visivel',false));
    perform set_config('request.jwt.claim.sub',visitante::text,true);
    mapa:=public.rpg9_mapa_mundi(sala.id);
    assert mapa::text like '%Covil reservado 23%' and mapa::text not like '%Passagem reservada 23%';
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform pg_temp.editar_mundi(sala.id,'revelar_localidade',jsonb_build_object('id',oculta,'visivel',false));
    pedido:=pg_temp.prever_viagem(sala.id,estrada,viagem);
    begin
        perform public.rpg9_confirmar_viagem(sala.id,pg_temp.prever_viagem(sala.id,atalho,gen_random_uuid()));
        assert false, 'Saldo insuficiente aceito.';
    exception when raise_exception then assert sqlerrm like 'Recursos insuficientes%';
    end;
    assert (select quantidade=2 from rpg9.vinculos where ficha_id=ficha and carta_id=recurso);
    assert rpg9.minuto_da_mesa(sala.id)=minuto;
    assert public.rpg9_mapa_mundi(sala.id)->>'local_id'=vila::text;

    execute 'set local role authenticated';
    perform public.rpg9_confirmar_viagem(sala.id,pedido);
    perform public.rpg9_confirmar_viagem(sala.id,pedido);
    begin
        perform public.rpg9_confirmar_viagem(sala.id,pedido||jsonb_build_object('id',gen_random_uuid()));
        assert false, 'Nova chave em prévia vencida foi aceita.';
    exception when raise_exception then assert sqlerrm like '%mudou%';
    end;
    reset role;
    assert rpg9.minuto_da_mesa(sala.id)=minuto+60;
    assert public.rpg9_mapa_mundi(sala.id)->>'local_id'=fortaleza::text;
    assert (select quantidade=0 and descartada from rpg9.vinculos where ficha_id=ficha and carta_id=recurso);
    assert (select estado='preparada' from rpg9.cenas where id=encontro);
    assert public.rpg9_mapa_mundi(sala.id)#>>'{encontro_ultima_viagem,id}'=encontro::text;
    assert not exists(select from rpg9.recargas_narrativas where ficha_id=ficha and carta_id=recarga);
    assert not (select rpg9.efeito_ativo(e,0) from rpg9.efeitos e where e.id=efeito);
    select count(*) into total from public.eventos e where e.sala=sala.id::text
        and e.created_at>=inicio and e.conteudo like 'Recarga liberada · Recarga reversível 23%';
    assert total=1, 'Recarga deve aparecer uma vez.';
    select count(*) into total from public.eventos e where e.sala=sala.id::text
        and e.created_at>=inicio and e.conteudo like 'Duração cumprida · Vencimento reversível 23%';
    assert total=1, 'Vencimento deve aparecer uma vez.';
    select count(*) into total from public.eventos e where e.sala=sala.id::text
        and e.created_at>=inicio and e.conteudo='Viagem · Vila reversível 23 → Fortaleza reversível 23 · Estrada reversível 23 · 60 min.';
    assert total=1, 'A viagem deve aparecer uma vez.';

    perform public.rpg9_confirmar_viagem(sala.id,pg_temp.prever_viagem(sala.id,trilha,gen_random_uuid()));
    assert rpg9.minuto_da_mesa(sala.id)=minuto+75;
    assert (select quantidade=1 from rpg9.vinculos where ficha_id=ficha and carta_id=pouco);
    assert exists(select from public.eventos e where e.sala=sala.id::text and e.created_at>=inicio
        and e.conteudo='Viagem · O grupo mudou de localização.');
    assert not exists(select from public.eventos e where e.sala=sala.id::text and e.created_at>=inicio
        and (e.conteudo like '%reservado 23%' or e.conteudo like '%reservada 23%'));
    perform set_config('request.jwt.claim.sub',visitante::text,true);
    assert public.rpg9_mapa_mundi(sala.id)->>'local_id' is null;
    execute 'set local role authenticated';
    historico:=public.mesa_historico_chat(sala.id,sessao,false)->'eventos';
    assert (select count(*)=1 from jsonb_array_elements(historico) e where e->>'conteudo'=
        'Viagem · Vila reversível 23 → Fortaleza reversível 23 · Estrada reversível 23 · 60 min.');
    assert exists(select from jsonb_array_elements(historico) e where e->>'conteudo'=
        'Viagem · O grupo mudou de localização.');
    assert historico::text not like '%Covil reservado 23%' and historico::text not like '%Passagem reservada 23%';
    reset role;
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    begin
        perform public.rpg9_mapa_mundi(sala.id,trilha);
        assert false, 'Rota de mão única aceita no sentido contrário.';
    exception when no_data_found then null;
    end;
    perform pg_temp.editar_mundi(sala.id,'localizacao',jsonb_build_object('id',vila));
    assert rpg9.minuto_da_mesa(sala.id)=minuto+75;
end $teste$;

rollback;
