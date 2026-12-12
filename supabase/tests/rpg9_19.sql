-- Laboratório de Testes. O ensaio reverte projeções, metadados e a rolagem.
begin;
set local plpgsql.check_asserts = on;

create function pg_temp.ambientar19(s uuid, c uuid, d jsonb) returns jsonb
language sql as $$ select public.rpg9_na_cena(s, c, 'rpg9_ambientar', d); $$;

create function pg_temp.cena19(s uuid, c uuid) returns jsonb
language sql as $$ select public.rpg9_na_cena(s, c, 'rpg9_cena', '{}'); $$;

do $teste$
declare
    s public.salas;
    c rpg9.cenas;
    privada uuid;
    jogador uuid;
    observador uuid;
    ilustracao uuid;
    retrato uuid;
    audio uuid;
    reposicao uuid;
    pele uuid;
    evento uuid;
    fundo jsonb;
    mapa jsonb;
    depois jsonb;
    a jsonb;
    m record;
begin
    select * into strict s from public.salas where nome = 'Laboratório de Testes' and modo = 'rpg9';
    select * into strict c from rpg9.cenas where sala_id = s.id and nome = 'Etapa 12 · Pátio de treino' and estado = 'aberta';
    select dono_id into strict jogador from rpg9.fichas where sala_id = s.id and nome = 'Allan1' and tipo = 'jogador';
    select j.usuario_id into strict observador from public.participantes j where j.sala_id = s.id
        and j.usuario_id <> s.mestre_id and not exists (
            select from rpg9.elenco e join rpg9.fichas f on f.id = e.ficha_id
            where e.cena_id = c.id and e.participa and f.dono_id = j.usuario_id
        ) order by j.usuario_id limit 1;

    delete from rpg9.ambientacoes where cena_id = c.id;
    delete from rpg9.ambientacao_arquivos where cena_id = c.id;
    set local role authenticated;
    perform set_config('request.jwt.claim.sub', s.mestre_id::text, true);
    privada := (public.rpg9_na_cena(s.id, null, 'rpg9_operar',
        '{"p_acao":"criar_cena","p_dados":{"nome":"Etapa 19 · Cena privada de ensaio","estado":"preparada","fichas":[]}}')->>'id')::uuid;
    perform public.rpg9_na_cena(s.id, c.id, 'rpg9_operar', jsonb_build_object(
        'p_acao', 'salvar_objeto', 'p_dados', jsonb_build_object(
            'cena_id', c.id, 'sessao_id', c.sessao_id, 'id', gen_random_uuid(), 'tipo', 'porta',
            'nome', 'Porta de ensaio 19', 'x', 4000, 'y', 6000, 'raio', 0, 'itens', '[]'::jsonb, 'sucesso', '{}'::jsonb, 'falha', '{}'::jsonb, 'solucoes', '[{"nome":"Abrir"}]'::jsonb)));
    reset role;
    if not exists (select from rpg9.midia where sala_id = s.id and cena_id = c.id and ficha_id is null and estado = 'ativa') then
        fundo := public.rpg9_editar_midia_cena(s.mestre_id, s.id, null, 'reservar', null, c.id);
        insert into storage.objects(bucket_id, name) values ('rpg9-imagens', fundo->>'caminho');
        perform public.rpg9_editar_midia_cena(s.mestre_id, s.id, null, 'confirmar', (fundo->>'id')::uuid, c.id);
    end if;
    for m in select * from (values ('ilustracao', ''), ('audio', ''), ('retrato-1', 'Guardiã do pátio')) x(slot, titulo) loop
        pele := public.rpg9_arquivo_ambientacao(s.mestre_id, s.id, c.id, m.slot, 'reservar', null, m.titulo);
        -- A confirmação exige a existência do objeto. O ensaio SQL usa metadados temporários de Storage.
        insert into storage.objects(bucket_id, name) values ('rpg9-ambientacao', pele::text);
        assert public.rpg9_arquivo_ambientacao(s.mestre_id, s.id, c.id, m.slot, 'confirmar', pele, null) = pele;
        case m.slot when 'ilustracao' then ilustracao := pele; when 'audio' then audio := pele; else retrato := pele; end case;
    end loop;
    pele := public.rpg9_arquivo_ambientacao(s.mestre_id, s.id, privada, 'ilustracao', 'reservar', null, '');
    insert into storage.objects(bucket_id, name) values ('rpg9-ambientacao', pele::text);
    perform public.rpg9_arquivo_ambientacao(s.mestre_id, s.id, privada, 'ilustracao', 'confirmar', pele, null);

    set local role authenticated;
    perform set_config('request.jwt.claim.sub', s.mestre_id::text, true);
    mapa := pg_temp.cena19(s.id, c.id);
    assert mapa#>>'{ambientacao,modo}' = 'mapa';
    assert mapa#>>'{ambientacao,midias,retrato-1,visivel}' = 'false';
    assert jsonb_array_length(mapa->'pinos') > 0 and jsonb_array_length(mapa->'objetos') > 0 and mapa->>'fundo' is not null;
    perform pg_temp.ambientar19(s.id, c.id, '{"acao":"descricao","descricao":"O vento atravessa o pátio.","mostrar":false,"revisao":0}');
    perform pg_temp.ambientar19(s.id, c.id, '{"acao":"modo","modo":"ilustracao"}');
    perform pg_temp.ambientar19(s.id, privada, '{"acao":"modo","modo":"ilustracao"}');
    perform pg_temp.ambientar19(s.id, privada, jsonb_build_object('acao','midia','id',pele,'mostrar',true));

    perform set_config('request.jwt.claim.sub', jogador::text, true);
    a := pg_temp.cena19(s.id, c.id)->'ambientacao';
    assert a->>'modo' = 'ilustracao' and a->>'descricao' is null and a->'midias' = '{}';
    begin
        perform pg_temp.ambientar19(s.id, c.id, '{"acao":"modo","modo":"mapa"}');
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'Apenas o mestre%'; end;
    begin
        perform pg_temp.cena19(s.id, privada);
        raise assert_failure;
    exception when no_data_found then null; end;
    begin
        perform public.rpg9_arquivo_ambientacao(s.mestre_id, s.id, c.id, null, 'ler', ilustracao, null);
        raise assert_failure;
    exception when insufficient_privilege then null; end;
    assert not exists (select from storage.objects where bucket_id = 'rpg9-ambientacao' and name = ilustracao::text);

    perform set_config('request.jwt.claim.sub', s.mestre_id::text, true);
    perform pg_temp.ambientar19(s.id, c.id, '{"acao":"descricao","descricao":"O vento atravessa o pátio.","mostrar":true,"revisao":1}');
    begin
        perform pg_temp.ambientar19(s.id, c.id, '{"acao":"descricao","descricao":"Antiga","mostrar":false,"revisao":1}');
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'A descrição mudou%'; end;
    for m in select unnest(array[ilustracao,retrato,audio]) as id loop
        perform pg_temp.ambientar19(s.id, c.id, jsonb_build_object('acao','midia','id',m.id,'mostrar',true));
    end loop;

    perform set_config('request.jwt.claim.sub', jogador::text, true);
    a := pg_temp.cena19(s.id, c.id)->'ambientacao';
    assert a->>'descricao' = 'O vento atravessa o pátio.';
    assert a#>>'{midias,retrato-1,titulo}' = 'Guardiã do pátio';
    assert a#>>'{midias,audio,id}' = audio::text;
    assert not exists (select from storage.objects where bucket_id = 'rpg9-ambientacao' and name = ilustracao::text);
    evento := (public.rpg9_na_cena(s.id,c.id,'rpg9_operar','{"p_acao":"rolar","p_dados":{}}')->'evento'->>'id')::uuid;
    assert evento is not null;
    assert exists (select from jsonb_array_elements(public.mesa_historico_chat(s.id,c.id,false)->'eventos') e
        where e->>'id' = evento::text and e->>'tipo' = 'dado' and e->>'conteudo' like '🎲 %');

    reset role;
    for m in select unnest(array[ilustracao,retrato,audio]) as id loop
        assert public.rpg9_arquivo_ambientacao(jogador, s.id, c.id, null, 'ler', m.id, null) = m.id;
    end loop;
    assert public.rpg9_arquivo_ambientacao(jogador, s.id, c.id, null, 'ler', pele, null) is null;
    begin
        perform public.rpg9_arquivo_ambientacao(jogador, s.id, privada, null, 'ler', pele, null);
        raise assert_failure;
    exception when no_data_found then null; end;
    begin
        perform public.rpg9_arquivo_ambientacao(observador, s.id, c.id, null, 'ler', ilustracao, null);
        raise assert_failure;
    exception when no_data_found then null; end;
    begin
        perform public.rpg9_arquivo_ambientacao(jogador, s.id, c.id, 'audio', 'reservar', audio, null);
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'Apenas o mestre%'; end;

    reposicao := public.rpg9_arquivo_ambientacao(s.mestre_id, s.id, c.id, 'audio', 'reservar', audio, null);
    begin
        perform public.rpg9_arquivo_ambientacao(s.mestre_id, s.id, c.id, 'audio', 'reservar', audio, null);
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'Já existe um envio%'; end;
    insert into storage.objects(bucket_id, name) values ('rpg9-ambientacao', reposicao::text);
    assert public.rpg9_arquivo_ambientacao(s.mestre_id, s.id, c.id, 'audio', 'confirmar', reposicao, null) = reposicao;
    assert public.rpg9_arquivo_ambientacao(jogador, s.id, c.id, null, 'ler', audio, null) is null;
    assert public.rpg9_arquivo_ambientacao(jogador, s.id, c.id, null, 'ler', reposicao, null) is null;

    set local role authenticated;
    perform set_config('request.jwt.claim.sub', s.mestre_id::text, true);
    perform pg_temp.ambientar19(s.id, c.id, '{"acao":"descricao","descricao":"O vento atravessa o pátio.","mostrar":false,"revisao":2}');
    perform pg_temp.ambientar19(s.id, c.id, jsonb_build_object('acao','midia','id',retrato,'mostrar',false));
    perform set_config('request.jwt.claim.sub', jogador::text, true);
    a := pg_temp.cena19(s.id, c.id)->'ambientacao';
    assert a->>'descricao' is null and not (a->'midias' ? 'retrato-1');

    perform set_config('request.jwt.claim.sub', s.mestre_id::text, true);
    perform pg_temp.ambientar19(s.id, c.id, '{"acao":"modo","modo":"mapa"}');
    depois := pg_temp.cena19(s.id, c.id);
    assert depois#>>'{ambientacao,modo}' = 'mapa';
    assert depois->'fundo' = mapa->'fundo' and depois->'objetos' = mapa->'objetos';
    assert (select jsonb_agg(jsonb_build_array(p->'id',p->'x',p->'y') order by p->>'id') from jsonb_array_elements(depois->'pinos') p)
         = (select jsonb_agg(jsonb_build_array(p->'id',p->'x',p->'y') order by p->>'id') from jsonb_array_elements(mapa->'pinos') p);
    reset role;
    assert public.rpg9_arquivo_ambientacao(jogador, s.id, c.id, null, 'ler', retrato, null) is null;
    assert public.rpg9_arquivo_ambientacao(jogador, s.id, c.id, null, 'ler', ilustracao, null) is null;
end
$teste$;

rollback;
