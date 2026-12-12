-- Executar no Laboratório após a migração. As edições são revertidas.
begin;
set local plpgsql.check_asserts = on;
set local lock_timeout = '3s';

create function pg_temp.mapa_nome(sala uuid, cena uuid, ficha uuid) returns jsonb
language sql as $$
    select pino from jsonb_array_elements(public.rpg9_na_cena(sala,cena,'rpg9_cena','{}')->'pinos') pino
    where pino->>'id'=ficha::text
$$;

create function pg_temp.salvar_nome(sala uuid, cena uuid, dados jsonb) returns jsonb
language sql as $$
    select public.rpg9_na_cena(sala,cena,'rpg9_operar',jsonb_build_object('p_acao','ficha','p_dados',dados))
$$;

do $teste$
declare
    sala public.salas;
    cena uuid;
    npc rpg9.fichas;
    jogador rpg9.fichas;
    pedido jsonb;
    pedido_jogador jsonb;
    pino jsonb;
begin
    select * into strict sala from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    select id into strict cena from rpg9.cenas where sala_id=sala.id
        and nome='Etapa 12 · Pátio de treino' and estado='aberta';
    select * into strict npc from rpg9.fichas where sala_id=sala.id and nome='Personagem Etapa 12' and tipo='npc';
    select * into strict jogador from rpg9.fichas where sala_id=sala.id and nome='Allan1' and tipo='jogador';
    pedido := to_jsonb(npc) || jsonb_build_object('pa_turno',npc.pa_turno_manual);
    pedido_jogador := to_jsonb(jogador) || jsonb_build_object('pa_turno',jogador.pa_turno_manual);

    set local role authenticated;
    perform set_config('request.jwt.claim.sub',jogador.dono_id::text,true);
    begin
        perform pg_temp.salvar_nome(sala.id,cena,pedido || '{"nome_mapa":"Ensaio"}');
        assert false, 'Jogador editou outro personagem';
    exception when raise_exception then assert sqlerrm like '%indisponível%'; end;
    begin
        perform pg_temp.salvar_nome(sala.id,cena,pedido_jogador || '{"nome_mapa":"Ensaio"}');
        assert false, 'Jogador gravou o campo reservado a NPCs';
    exception when raise_exception then assert sqlerrm like '%Somente o mestre%'; end;

    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    begin
        perform pg_temp.salvar_nome(sala.id,cena,pedido || jsonb_build_object('nome_mapa',repeat('a',19)));
        assert false, 'Nome acima do limite foi aceito';
    exception when raise_exception then assert sqlerrm like '%18 caracteres%'; end;
    begin
        perform pg_temp.salvar_nome(sala.id,cena,pedido || '{"nome_mapa":42}');
        assert false, 'Valor numérico foi aceito';
    exception when raise_exception then assert sqlerrm like '%como texto%'; end;
    begin
        perform pg_temp.salvar_nome(sala.id,cena,pedido || jsonb_build_object('nome_mapa',E'Linha\nquebrada'));
        assert false, 'Quebra de linha foi aceita';
    exception when raise_exception then assert sqlerrm like '%uma linha%'; end;
    perform pg_temp.salvar_nome(sala.id,cena,pedido || '{"nome_mapa":"  Ensaio 12  "}');
    pino := pg_temp.mapa_nome(sala.id,cena,npc.id);
    assert pino->>'nome_mapa'='Ensaio 12' and pino->>'nome'=npc.nome;
    assert pg_temp.mapa_nome(sala.id,cena,jogador.id)->>'nome_mapa' is null;

    perform set_config('request.jwt.claim.sub',jogador.dono_id::text,true);
    pino := pg_temp.mapa_nome(sala.id,cena,npc.id);
    assert pino->>'nome_mapa'='Ensaio 12' and not pino ? 'forcas';
    reset role;
    update rpg9.elenco set visivel=false where sala_id=sala.id and cena_id=cena and ficha_id=npc.id;
    set local role authenticated;
    assert pg_temp.mapa_nome(sala.id,cena,npc.id) is null;
    reset role;
    update rpg9.elenco set visivel=true where sala_id=sala.id and cena_id=cena and ficha_id=npc.id;
    select to_jsonb(f) || jsonb_build_object('pa_turno',f.pa_turno_manual) into pedido
        from rpg9.fichas f where f.id=npc.id;
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform pg_temp.salvar_nome(sala.id,cena,pedido - 'nome_mapa');
    assert pg_temp.mapa_nome(sala.id,cena,npc.id)->>'nome_mapa'='Ensaio 12';
    reset role;
    select to_jsonb(f) || jsonb_build_object('pa_turno',f.pa_turno_manual) into pedido
        from rpg9.fichas f where f.id=npc.id;
    set local role authenticated;
    perform pg_temp.salvar_nome(sala.id,cena,pedido || '{"nome_mapa":"   "}');
    assert not (pg_temp.mapa_nome(sala.id,cena,npc.id) ? 'nome_mapa');
    perform pg_temp.salvar_nome(sala.id,cena,(pedido - array['id','revisao']) || '{"nome":"Ensaio de cadastro do rótulo","nome_mapa":"Guarda novo"}');
    reset role;
    assert exists(select from rpg9.fichas where sala_id=sala.id and nome='Ensaio de cadastro do rótulo'
        and nome_mapa='Guarda novo' and tipo='npc');
end $teste$;

rollback;
