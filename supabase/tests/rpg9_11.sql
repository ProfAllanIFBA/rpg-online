-- Laboratório existente. A execução normal termina com rollback.
-- Para instalar a demonstração, usar SET LOCAL rpg9.piloto11='sim' após BEGIN
-- e COMMIT no fim. O baú da chave fica reservado para duas conexões concorrentes.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.obj11(s uuid,c uuid,a text,d jsonb) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;
create function pg_temp.recusa11(s uuid,c uuid,a text,d jsonb,motivo text) returns void language plpgsql as $$
begin
    begin perform pg_temp.obj11(s,c,a,d);
    exception when raise_exception then
        if strpos(lower(sqlerrm),lower(motivo))=0 then raise; end if;
        return;
    end;
    raise exception 'Faltou recusar % (%)',a,motivo;
end $$;

do $teste$
declare
    s public.salas; f rpg9.fichas; npc uuid; c uuid; cena_nome text:='Etapa 11 · Câmara do tesouro';
    chave uuid; gazuas uuid; moeda uuid; item uuid; rotulo text;
    bau uuid:=gen_random_uuid(); copia uuid:=gen_random_uuid(); porta uuid:=gen_random_uuid(); armadilha uuid:=gen_random_uuid();
    local_cena jsonb; config jsonb; pedido jsonb; manual jsonb; t uuid; antes int; minuto bigint; faces int;
    alvo_nd int; delta int; leitura jsonb; linha record;
    piloto boolean:=coalesce(current_setting('rpg9.piloto11',true)='sim',false);
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    select * into strict f from rpg9.fichas where sala_id=s.id and nome='Allan1' and tipo='jogador' and formacao_confirmada;
    -- Somente a regressão reversível retira o convidado de outra cena aberta.
    if not piloto then
        update rpg9.elenco e set participa=false,visivel=false from rpg9.cenas aberta
        where aberta.id=e.cena_id and aberta.sala_id=s.id and aberta.estado='aberta'
            and e.ficha_id=f.id and e.participa;
    end if;
    if piloto and exists(select from rpg9.cenas where sala_id=s.id and nome=cena_nome) then raise exception 'Piloto já cadastrado.'; end if;
    -- Libera a ficha apenas dentro desta transação revertida se o piloto ainda estiver em exibição.
    if not piloto then
        update rpg9.cenas set estado='encerrada' where sala_id=s.id and nome=cena_nome and estado='aberta';
    end if;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    npc:=(public.rpg9_operar(s.id,'ficha','{"tipo":"npc","nome":"Personagem Etapa 11","nivel":1,"pa_turno":6,"atributos":{"F":4,"A":2,"V":2,"I":2,"P":2,"D":2,"E":2,"C":2,"S":2}}')->>'id')::uuid;
    foreach rotulo in array array['Chave de bronze','Gazuas de treino','Moeda do baú'] loop
        item:=(public.rpg9_operar(s.id,'carta',jsonb_build_object('nome',rotulo||' · Etapa 11','tipo','Item','pa',0,
            'texto','Material da Câmara do tesouro.','fichas_acesso','[]'::jsonb))->>'id')::uuid;
        case rotulo when 'Chave de bronze' then chave:=item; when 'Gazuas de treino' then gazuas:=item; else moeda:=item; end case;
    end loop;
    perform public.rpg9_operar(s.id,'entregar_recompensa',jsonb_build_object('destino',f.id,'revisao',(select revisao from rpg9.fichas where id=f.id),
        'itens',jsonb_build_array(jsonb_build_object('carta_id',chave,'quantidade',1),jsonb_build_object('carta_id',gazuas,'quantidade',1))));
    c:=(public.rpg9_operar(s.id,'criar_cena',jsonb_build_object('nome',cena_nome,'estado','aberta','fichas',jsonb_build_array(f.id,npc)))->>'id')::uuid;
    local_cena:=jsonb_build_object('cena_id',c,'sessao_id',rpg9.sessao_ativa(s.id));
    faces:=rpg9.dado_faces(s.id);
    perform public.rpg9_operar(s.id,'regras_dado','{"faces_dado":7}');
    perform public.rpg9_na_cena(s.id,c,'rpg9_alterar_cena',jsonb_build_object('p_acao','pinos','p_dados',jsonb_build_object('fichas',jsonb_build_array(f.id,npc))));
    perform public.rpg9_na_cena(s.id,c,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover',
        'p_dados',jsonb_build_object('id',f.id,'x',1200,'y',1200)));
    -- Selecionar uma ND atingível nos dois sentidos, mantendo os modificadores reais da ficha.
    perform set_config('rpg9.cena',c::text,true);
    select a.delta into delta from rpg9.ajuste_por_efeitos(s.id,f.id,'A') a;
    alvo_nd:=coalesce((f.atuais->>'A')::int,(f.atributos->>'A')::int)+delta+rpg9.redutor(s.id,f.id)+4;
    perform set_config('rpg9.cena','',true);
    config:=local_cena||jsonb_build_object('id',bau,'tipo','bau','nome','Baú das gazuas','x',6200,'y',5200,'raio',900,
        'solucoes',jsonb_build_array(jsonb_build_object('nome','Usar a chave','carta_id',chave),
            jsonb_build_object('nome','Usar as gazuas','carta_id',gazuas,'atributo','A','nd',alvo_nd)),
        'sucesso','{"narrativa":"A tampa se abre."}'::jsonb,
        'falha','{"narrativa":"A agulha da fechadura fere a mão.","ajustes":{"imediato":{"FV":-1}}}'::jsonb,
        'itens',jsonb_build_array(jsonb_build_object('carta_id',moeda,'quantidade',1)));
    perform pg_temp.obj11(s.id,c,'salvar_objeto',config);
    perform pg_temp.obj11(s.id,c,'salvar_objeto',config||jsonb_build_object('id',copia,'nome','Baú da chave','raio',0,'x',2800));
    perform pg_temp.obj11(s.id,c,'salvar_objeto',config||jsonb_build_object('id',porta,'tipo','porta','nome','Porta de carvalho',
        'raio',0,'x',8300,'y',2500,'sucesso','{"narrativa":"A madeira cede."}'::jsonb,'itens','[]'::jsonb));
    perform pg_temp.obj11(s.id,c,'salvar_objeto',config||jsonb_build_object('id',armadilha,'tipo','armadilha','nome','Placa de pressão',
        'sucesso','{"narrativa":"A placa foi desarmada."}'::jsonb,'itens','[]'::jsonb,'x',2000,'y',8000,'solucoes','[{"nome":"Desarmar a placa","atributo":"P","nd":8}]'::jsonb));
    pedido:=local_cena||jsonb_build_object('id',bau,'revisao',1,'solucao',1,'ficha_id',f.id);
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    set local role authenticated;
    assert not has_table_privilege('authenticated','rpg9.objetos_cena','SELECT');
    assert not has_function_privilege('authenticated','rpg9.finalizar_objeto(rpg9.objetos_cena,rpg9.fichas,jsonb,boolean)','EXECUTE');
    perform pg_temp.recusa11(s.id,c,'salvar_objeto',config,'mestre');
    perform pg_temp.recusa11(s.id,c,'improvisar_objeto',pedido,'mestre');
    perform pg_temp.recusa11(s.id,c,'interagir_objeto',pedido||jsonb_build_object('ficha_id',npc),'autorizado');
    perform pg_temp.recusa11(s.id,c,'interagir_objeto',pedido,'aproxime');
    leitura:=public.rpg9_na_cena(s.id,c,'rpg9_cena','{}');
    assert not exists(select from jsonb_array_elements(leitura->'objetos') o where o?'itens' or o?'falha');
    assert not exists(select from jsonb_array_elements(public.rpg9_cena(s.id)->'objetos') o where o->>'id'=bau::text);
    perform public.rpg9_na_cena(s.id,c,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover','p_dados',jsonb_build_object('id',f.id,'x',5800,'y',5200)));
    perform pg_temp.obj11(s.id,c,'interagir_objeto',pedido);
    reset role;
    select teste_id into strict t from rpg9.objetos_cena where id=bau;
    assert (select faces_dado=7 from rpg9.testes_direcionados where id=t);
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform public.rpg9_operar(s.id,'regras_dado',jsonb_build_object('faces_dado',faces));
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    perform public.rpg9_na_cena(s.id,c,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover','p_dados',jsonb_build_object('id',f.id,'x',1500,'y',1000)));
    perform pg_temp.recusa11(s.id,c,'rolar_teste_direcionado',local_cena||jsonb_build_object('id',t),'aproxime');
    perform public.rpg9_na_cena(s.id,c,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover','p_dados',jsonb_build_object('id',f.id,'x',5800,'y',5200)));
    -- Simula a perda das gazuas enquanto o teste está pendente e restaura o exemplar.
    update rpg9.vinculos set quantidade=0 where ficha_id=f.id and carta_id=gazuas;
    perform pg_temp.recusa11(s.id,c,'rolar_teste_direcionado',local_cena||jsonb_build_object('id',t),'exigido');
    update rpg9.vinculos set quantidade=1 where ficha_id=f.id and carta_id=gazuas;
    select (forcas#>>'{FV,atual}')::int into antes from rpg9.fichas where id=f.id;
    -- Escolher uma semente pelo valor natural, sem substituir o motor de rolagem.
    for linha in select i/100.0 semente from generate_series(1,99) i loop
        perform setseed(linha.semente); exit when rpg9.rolar_dx(7)<4;
    end loop;
    perform setseed(linha.semente);
    perform pg_temp.obj11(s.id,c,'rolar_teste_direcionado',local_cena||jsonb_build_object('id',t));
    perform pg_temp.obj11(s.id,c,'rolar_teste_direcionado',local_cena||jsonb_build_object('id',t));
    assert (select not resolvido and teste_id is null from rpg9.objetos_cena where id=bau);
    assert (select (forcas#>>'{FV,atual}')::int=antes-1 from rpg9.fichas where id=f.id);
    assert (select count(*)=1 from rpg9.efeitos where cena_id=c and titulo='Baú das gazuas · Falha');
    assert not exists(select from rpg9.vinculos where carta_id=moeda and quantidade>0);
    perform pg_temp.recusa11(s.id,c,'interagir_objeto',pedido,'mudou');

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform public.rpg9_operar(s.id,'regras_dado','{"faces_dado":7}');
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    pedido:=pedido||jsonb_build_object('revisao',(select revisao from rpg9.objetos_cena where id=bau));
    perform pg_temp.obj11(s.id,c,'interagir_objeto',pedido);
    select teste_id into strict t from rpg9.objetos_cena where id=bau;
    for linha in select i/100.0 semente from generate_series(1,99) i loop
        perform setseed(linha.semente); exit when rpg9.rolar_dx(7)>=5;
    end loop;
    perform setseed(linha.semente);
    perform pg_temp.obj11(s.id,c,'rolar_teste_direcionado',local_cena||jsonb_build_object('id',t));
    perform pg_temp.obj11(s.id,c,'rolar_teste_direcionado',local_cena||jsonb_build_object('id',t));
    leitura:=public.rpg9_na_cena(s.id,c,'rpg9_cena','{}');
    assert exists(select from jsonb_array_elements(leitura->'objetos') o where o->>'id'=bau::text and (o->>'resolvido')::boolean);
    assert (select quantidade=1 from rpg9.vinculos where carta_id=moeda and ficha_id=f.id);

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform public.rpg9_operar(s.id,'regras_dado',jsonb_build_object('faces_dado',faces));
    manual:=local_cena||jsonb_build_object('id',porta,'ficha_id',npc,'revisao',1,'solucao',0);
    perform pg_temp.recusa11(s.id,c,'interagir_objeto',manual,'exigido');
    select minuto_narrativo into minuto from rpg9.mesas where sala_id=s.id;
    perform pg_temp.obj11(s.id,c,'improvisar_objeto',manual||
        '{"desfecho":"teste","minutos":3,"improviso":{"nome":"Arrombar a porta","atributo":"F","nd":3}}');
    select teste_id into strict t from rpg9.objetos_cena where id=porta;
    perform pg_temp.obj11(s.id,c,'rolar_teste_direcionado',local_cena||jsonb_build_object('id',t));
    perform pg_temp.obj11(s.id,c,'rolar_teste_direcionado',local_cena||jsonb_build_object('id',t));
    assert (select resolvido from rpg9.objetos_cena where id=porta);
    assert (select minuto_narrativo=minuto+3 from rpg9.mesas where sala_id=s.id);
    assert (pg_temp.obj11(s.id,c,'rolar',jsonb_build_object('ficha_id',npc))->'evento') is not null;
    if not piloto then
        perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
        pedido:=local_cena||jsonb_build_object('id',copia,'ficha_id',f.id,'revisao',1,'solucao',0);
        -- Uma recompensa bloqueada deve reverter inclusive o estado da abertura.
        begin
            insert into rpg9.bloqueios_cartas(sala_id,ficha_id,carta_id) values(s.id,f.id,moeda);
            perform pg_temp.recusa11(s.id,c,'interagir_objeto',pedido,'não pode receber');
            assert (select not resolvido and revisao=1 from rpg9.objetos_cena where id=copia);
            raise sqlstate 'P9111' using message='Reverter somente o bloqueio de teste';
        exception when sqlstate 'P9111' then null;
        end;
        perform pg_temp.obj11(s.id,c,'interagir_objeto',pedido);
        perform pg_temp.recusa11(s.id,c,'interagir_objeto',pedido,'mudou');
        assert (select quantidade=2 from rpg9.vinculos where carta_id=moeda and ficha_id=f.id);
        perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
        perform public.rpg9_na_cena(s.id,c,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover','p_dados',jsonb_build_object('id',npc,'x',2000,'y',8000)));
        perform pg_temp.obj11(s.id,c,'interagir_objeto',local_cena||jsonb_build_object('id',armadilha,'ficha_id',npc,'revisao',1,'solucao',0));
        select teste_id into strict t from rpg9.objetos_cena where id=armadilha;
        perform pg_temp.obj11(s.id,c,'cancelar_teste_direcionado',local_cena||jsonb_build_object('id',t));
        assert (select not resolvido and teste_id is null from rpg9.objetos_cena where id=armadilha);
        for rotulo in select unnest(array['generico','gurps']) loop
            update public.salas set modo=rotulo where id=s.id;
            assert jsonb_typeof(public.rpg9_cena(s.id)->'objetos')='null';
            begin
                perform public.rpg9_operar(s.id,'salvar_objeto',config);
                raise exception 'A operação de RPG 9 foi aceita em %',rotulo;
            exception when raise_exception then
                if strpos(sqlerrm,'indisponível nesta sala')=0 then raise; end if;
            end;
        end loop;
    end if;
end $teste$;
rollback;
