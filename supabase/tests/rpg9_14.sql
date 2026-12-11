-- Para instalar o piloto uma única vez, habilite rpg9.piloto14 e termine com COMMIT.
begin;
set local plpgsql.check_asserts = on;

create function pg_temp.operar14(s uuid, c uuid, a text, d jsonb) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;

do $teste$
declare
    s public.salas;
    c rpg9.cenas;
    jogador rpg9.fichas;
    arquetipo rpg9.cartas;
    habilidade rpg9.cartas;
    npc uuid;
    curta uuid;
    longa uuid;
    cargas uuid;
    oculta uuid;
    carta_externa uuid;
    ids uuid[];
    elenco jsonb;
    pinos jsonb;
    sala_cena jsonb;
    carta jsonb;
    estado jsonb;
    lidas jsonb;
    registro jsonb;
    saldo integer;
    id_evento text;
    id_estrutural text;
    imagem text:='data:image/jpeg;base64,/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAsHCAoIBwsKCQoMDAsNEBsSEA8PECEYGRQbJyMpKScjJiUsMT81LC47LyUmNko3O0FDRkdGKjRNUkxEUj9FRkP/2wBDAQwMDBAOECASEiBDLSYtQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0NDQ0P/wAARCABQAHADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwC3RRRXiHphRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQB//Z';
    piloto boolean:=coalesce(current_setting('rpg9.piloto14',true)='sim',false);
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    perform pg_advisory_xact_lock(hashtextextended(s.id::text,704));
    select cena.* into strict c from rpg9.cenas cena where cena.sala_id=s.id and cena.nome='Etapa 12 · Pátio de treino'
        and cena.estado='aberta' and cena.sessao_id is not distinct from rpg9.sessao_ativa(s.id);
    select * into strict jogador from rpg9.fichas where sala_id=s.id and nome='Allan1' and tipo='jogador';
    select * into strict habilidade from rpg9.cartas where sala_id=s.id and codigo='rpg9-lab04-postura';
    select * into strict arquetipo from rpg9.cartas where id=habilidade.origem_estrutural;
    select id into carta_externa from rpg9.cartas where sala_id<>s.id limit 1;
    assert carta_externa is not null;
    if piloto and exists(select from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 14') then
        raise exception 'Piloto já instalado.';
    end if;

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    npc:=(public.rpg9_operar(s.id,'ficha','{"nome":"Personagem Etapa 14","tipo":"npc","nivel":1,
        "pa_turno":12,"atributos":{"F":2,"A":2,"V":2,"I":2,"P":2,"D":2,"E":2,"C":2,"S":2}}')->>'id')::uuid;
    perform public.rpg9_operar(s.id,'vinculo_estrutural',jsonb_build_object('ficha_id',npc,'raca_id',null,'arquetipo_id',arquetipo.id,
        'revisao',(select revisao from rpg9.fichas where id=npc)));
    carta:=jsonb_build_object('tipo','Técnica','imagem',imagem,'miniatura',imagem,'pa',1,
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',npc,'estado','disponivel')));
    curta:=(public.rpg9_operar(s.id,'carta',carta||'{"nome":"Passo de treino · Etapa 14","texto":"Até duas vezes por turno. PA progressivos.",
        "limite_uso":"repetir","max_usos_turno":2}')->>'id')::uuid;
    longa:=(public.rpg9_operar(s.id,'carta',(carta-'miniatura')||jsonb_build_object('nome','Manual de campo · Etapa 14',
        'limite_uso','livre','max_usos_cena',3,'texto',repeat('Treino de orientação: confira a posição dos aliados e o caminho de volta. ',42)
            || 'Última regra: anote o percurso na ficha.'))->>'id')::uuid;
    cargas:=(public.rpg9_operar(s.id,'carta',carta||'{"nome":"Lanterna de treino · Etapa 14","tipo":"Item","pa":0,
        "limite_uso":"livre","texto":"Cada uso gasta uma carga. Ao esgotar, vai ao Descarte.",
        "uso":{"cargas":true,"consumo":1,"destino_esgotado":"descarte"}}')->>'id')::uuid;
    oculta:=(public.rpg9_operar(s.id,'carta',carta||'{"nome":"Sinal reservado · Etapa 14","pa":2,
        "limite_uso":"livre","texto":"Carta sem limite próprio de usos."}')->>'id')::uuid;
    ids:=array[curta,longa,cargas,oculta,carta_externa];
    foreach curta in array ids[1:4] loop
        perform public.rpg9_operar(s.id,'vinculo',jsonb_build_object('ficha_id',npc,'carta_id',curta,'movimento','preparar'));
    end loop;
    curta:=ids[1];
    perform public.rpg9_operar(s.id,'vinculo',jsonb_build_object('ficha_id',npc,'carta_id',cargas,
        'movimento','quantidade','quantidade',3,'revisao_estoque',(select revisao from rpg9.fichas where id=npc)));

    select jsonb_agg(id) into elenco from (select ficha_id id from rpg9.elenco where cena_id=c.id and participa union select npc) t;
    select jsonb_agg(id) into pinos from (select ficha_id id from rpg9.elenco where cena_id=c.id and visivel union select npc) t;
    perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',c.id,'nome',c.nome,'estado','aberta',
        'revisao',c.revisao,'fichas',elenco));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_alterar_cena',jsonb_build_object('p_acao','pinos','p_dados',jsonb_build_object('fichas',pinos)));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover','p_dados',
        jsonb_build_object('id',npc,'x',8350,'y',3800)));

    estado:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
    sala_cena:=jsonb_build_object('cena_id',c.id,'sessao_id',estado->'sessao_ativa_id','turno',estado->'turno',
        'ficha_id',npc,'cena_acoes',(select cena_acoes from rpg9.mesas where sala_id=s.id));
    registro:=pg_temp.operar14(s.id,c.id,'usar_cartas',sala_cena||jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=npc),
        'acoes',(select jsonb_agg(jsonb_build_object('id',d.id,'revisao',d.revisao,'rolar',false) order by d.id)
            from rpg9.cartas d where d.id in (curta,longa))));
    id_evento:=registro->'evento'->>'id';
    if id_evento is null then id_evento:=registro->>'id'; end if;
    assert id_evento is not null;
    registro:=pg_temp.operar14(s.id,c.id,'usar_cartas',sala_cena||jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=npc),
        'acoes',jsonb_build_array(jsonb_build_object('id',habilidade.id,'revisao',habilidade.revisao,'rolar',false))));
    id_estrutural:=coalesce(registro->'evento'->>'id',registro->>'id');
    assert id_estrutural is not null;
    select pa into saldo from rpg9.fichas where id=npc;

    set local role authenticated;
    estado:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
    assert (estado->'cartas_no_chat'->id_evento->'cartas') @> to_jsonb(array[curta,longa]);
    assert (estado->'cartas_no_chat'->id_estrutural->'cartas') @> to_jsonb(array[habilidade.id]);
    lidas:=public.rpg9_na_cena(s.id,c.id,'rpg9_miniaturas_cena',jsonb_build_object('p_cartas',ids));
    assert lidas ?& array[curta::text,cargas::text,oculta::text];
    assert not lidas ?| array[longa::text,carta_externa::text];
    reset role;

    perform set_config('request.jwt.claim.sub',jogador.dono_id::text,true);
    set local role authenticated;
    estado:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
    assert (estado->'cartas_no_chat'->id_evento->'cartas') @> to_jsonb(array[curta,longa]);
    assert (estado->'cartas_no_chat'->id_estrutural->'cartas') @> to_jsonb(array[habilidade.id]);
    lidas:=public.rpg9_na_cena(s.id,c.id,'rpg9_miniaturas_cena',jsonb_build_object('p_cartas',ids));
    assert lidas=jsonb_build_object(curta::text,imagem);
    carta:=public.rpg9_na_cena(s.id,c.id,'rpg9_carta',jsonb_build_object('p_carta',longa));
    assert carta->>'texto' like '%Última regra: anote o percurso na ficha.';
    assert carta->>'imagem'=imagem;
    begin
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_carta',jsonb_build_object('p_carta',oculta));
        raise sqlstate 'P1414' using message='A carta oculta foi exposta.';
    exception when raise_exception then null;
    end;
    estado:=public.rpg9_na_cena(s.id,null,'estado_da_mesa','{}');
    assert not ((estado->'cartas_no_chat') ? id_evento);
    lidas:=public.rpg9_na_cena(s.id,null,'rpg9_miniaturas_cena',jsonb_build_object('p_cartas',ids));
    assert lidas='{}'::jsonb;
    reset role;
    assert (select pa=saldo from rpg9.fichas where id=npc);
    assert (select quantidade=3 from rpg9.vinculos where ficha_id=npc and carta_id=cargas);

    if not piloto then
        perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
        perform pg_temp.operar14(s.id,c.id,'ocultar_carta',sala_cena||jsonb_build_object('carta_id',curta));
        perform set_config('request.jwt.claim.sub',jogador.dono_id::text,true);
        set local role authenticated;
        estado:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
        assert estado->'cartas_no_chat'->id_evento->'cartas'=to_jsonb(array[longa]);
        lidas:=public.rpg9_na_cena(s.id,c.id,'rpg9_miniaturas_cena',jsonb_build_object('p_cartas',ids));
        assert lidas='{}'::jsonb;
        reset role;
    else
        perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
        perform rpg9.publicar_tempo(s.id,c.id,'Etapa 14 · Nas jogadas de Personagem Etapa 14, clique nas miniaturas de Passo de treino, Manual de campo e Postura de treino. Abra Imprimir / PDF no Manual de campo para conferir o anexo.');
        perform rpg9.publicar_tempo(s.id,c.id,'Etapa 14 · No avatar do personagem, Cartas reveladas mostra o que o convidado pode consultar. Como mestre, abra Cartas e habilidades na ficha para ver a Lanterna com três cargas e o Sinal reservado com 2 PA (∞).');
        perform rpg9.publicar_tempo(s.id,rpg9.sessao_ativa(s.id),'Etapa 14 · A demonstração das cartas está na cena “Etapa 12 · Pátio de treino” do Laboratório de Testes.');
    end if;
end $teste$;
rollback;
