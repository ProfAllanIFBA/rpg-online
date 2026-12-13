-- Laboratório: todas as alterações deste ensaio são revertidas, inclusive o elenco.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.dupla(s uuid,c uuid,op text,d jsonb) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_dupla',d||jsonb_build_object('op',op))
$$;
create function pg_temp.aceitar(s uuid,c uuid,d jsonb,i int) returns jsonb language plpgsql as $$
declare v jsonb;
begin
    d:=d||jsonb_build_object('papel',i);
    v:=pg_temp.dupla(s,c,'ver',d);
    return pg_temp.dupla(s,c,'aceitar',d||jsonb_build_object('versao',v->'versao','token',v->'token'));
end $$;
do $teste$
declare
    s public.salas; c rpg9.cenas; t rpg9.tecnicas; f rpg9.fichas; a rpg9.fichas; npc uuid; alvo uuid; oculto uuid;
    d jsonb; convite jsonb; v jsonb; w jsonb; ac rpg9.acoes_cartas; id_ uuid;
    evento int; rodadas int; par uuid; controlador uuid; saldo int; resposta jsonb; dano int;
    chave text; habilidade rpg9.cartas; outra_cena uuid;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
    select * into strict t from rpg9.tecnicas where sala_id=s.id and id='c1659674-6ed8-4b3d-a7dd-575592948529';
    select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
    select * into strict a from rpg9.fichas where sala_id=s.id and nome='Allan1' and dono_id<>f.dono_id and dono_id<>s.mestre_id;
    assert f.dono_id<>s.mestre_id;
    select id into strict npc from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 24';
    select id into strict alvo from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 23';
    select id into strict oculto from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 10';
    insert into rpg9.elenco(sala_id,cena_id,ficha_id,x,y) values(s.id,c.id,a.id,3000,8000)
        on conflict(cena_id,ficha_id) do update set participa=true,visivel=true;
    update rpg9.elenco set visivel=ficha_id<>oculto,x=case when ficha_id=f.id then 1000 when ficha_id=alvo then 2200 else 7000 end,
        y=8000,usos='{}' where cena_id=c.id and ficha_id in (a.id,f.id,npc,alvo,oculto);
    update rpg9.cenas set vez=null,turnos_ativos=true where id=c.id;
    update public.salas set dado_modo='livre' where id=s.id;
    update rpg9.fichas set pa=6,usos_cartas_turno='{}',usos_categorias_turno='{}',
        forcas=jsonb_set(forcas,'{FE,atual}','6') where id in (a.id,f.id,npc);
    update rpg9.tecnicas set adicionais='[{"PA":1},{"FM":1}]' where id=t.id;
    update rpg9.mesas set faces_dado=7 where sala_id=s.id;
    select count(*) into evento from public.eventos where sala=s.id::text and sessao_rpg9_id=c.id;
    for rodadas in 1..4 loop
        par:=case when rodadas=4 then npc else a.id end;
        controlador:=case when rodadas=4 then s.mestre_id else a.dono_id end;
        id_:=gen_random_uuid(); d:=jsonb_build_object('id',id_,'revisao',1);
        convite:=d||jsonb_build_object('tecnica',t.id,'fichas',jsonb_build_array(f.id,par),'mira',alvo);
        perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
        set local role authenticated;
        if rodadas=1 then
            begin perform pg_temp.dupla(s.id,c.id,'propor',convite||jsonb_build_object('mira',oculto));
                raise assert_failure; exception when raise_exception then assert sqlerrm like '%indisponível%'; end;
            foreach chave in array array['tecnicas','duplas'] loop
                begin execute format('select 1 from rpg9.%I limit 1',chave); raise assert_failure;
                exception when insufficient_privilege then null; end;
            end loop;
        end if;
        perform pg_temp.dupla(s.id,c.id,'propor',convite);
        perform pg_temp.dupla(s.id,c.id,'propor',convite);
        v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}')->'duplas';
        assert exists(select from jsonb_array_elements(v->'propostas') j where j->>'id'=id_::text and j->'papeis'='[1]');
        assert position(oculto::text in v::text)=0 and position('adicionais' in v::text)=0;
        begin perform pg_temp.dupla(s.id,c.id,'ver',d||'{"papel":2}'); raise assert_failure;
            exception when raise_exception then assert sqlerrm like '%própria%'; end;
        perform pg_temp.aceitar(s.id,c.id,d,1);
        if rodadas=1 then
            perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
            begin perform pg_temp.dupla(s.id,c.id,'ver',d||'{"papel":1}'); raise assert_failure;
                exception when raise_exception then assert sqlerrm like '%própria%'; end;
            perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
            perform pg_temp.dupla(s.id,c.id,'retirar',d||'{"papel":1,"versao":2}');
            perform pg_temp.aceitar(s.id,c.id,d,1);
            perform pg_temp.dupla(s.id,c.id,'cancelar',d);
            reset role;
            assert (select situacao='cancelada' from rpg9.duplas where id=id_);
            assert (select count(*)=evento from public.eventos where sala=s.id::text and sessao_rpg9_id=c.id);
            assert (select bool_and(pa=6) from rpg9.fichas where id in (f.id,par));
            continue;
        end if;
        perform set_config('request.jwt.claim.sub',controlador::text,true);
        perform pg_temp.aceitar(s.id,c.id,d,2);
        perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
        reset role;
        if rodadas=2 then
            -- O segundo aceite não reserva recursos. Falhas não deixam custos, gatilhos ou chat parciais.
            update rpg9.fichas set pa=0 where id=par;
            begin perform pg_temp.dupla(s.id,c.id,'executar',d); raise assert_failure;
                exception when raise_exception then assert sqlerrm like 'PA insuficiente%'; end;
            update rpg9.fichas set pa=6,forcas=jsonb_set(forcas,'{FM,atual}','0') where id=par;
            begin perform pg_temp.dupla(s.id,c.id,'executar',d); raise assert_failure;
                exception when raise_exception then assert sqlerrm ilike '%FM%'; end;
            update rpg9.fichas set forcas=jsonb_set(forcas,'{FM,atual}','5') where id=par;
            select id into strict outra_cena from rpg9.cenas where sala_id=s.id and nome='Etapa 19 · Pátio ao anoitecer';
            begin perform pg_temp.dupla(s.id,outra_cena,'executar',d); raise assert_failure;
                exception when raise_exception then assert sqlerrm like '%indisponível%' or sqlerrm like 'Abra uma cena%'; end;
            update rpg9.cenas set turno=turno+1 where id=c.id;
            begin perform pg_temp.dupla(s.id,c.id,'executar',d); raise assert_failure;
                exception when raise_exception then assert sqlerrm like 'Turno%'; end;
            update rpg9.cenas set turno=turno-1 where id=c.id;
            update rpg9.elenco set participa=false where cena_id=c.id and ficha_id=par;
            begin perform pg_temp.dupla(s.id,c.id,'executar',d); raise assert_failure;
                exception when raise_exception then assert sqlerrm like '%indisponível%'; end;
            update rpg9.elenco set participa=true where cena_id=c.id and ficha_id=par;
            update rpg9.elenco set visivel=false where cena_id=c.id and ficha_id=alvo;
            begin perform pg_temp.dupla(s.id,c.id,'executar',d); raise assert_failure;
                exception when raise_exception then assert sqlerrm like '%indisponível%'; end;
            update rpg9.elenco set visivel=true where cena_id=c.id and ficha_id=alvo;
            assert (select count(*)=evento from public.eventos where sala=s.id::text and sessao_rpg9_id=c.id);
            assert (select bool_and(pa=6) from rpg9.fichas where id in (f.id,par));
            assert not exists(select from rpg9.acoes_cartas where dados->>'proposta_tatica'=id_::text);
            update rpg9.fichas set usos_categorias_turno=jsonb_build_object((select coalesce(categoria_id,rpg9.categoria_padrao(tipo))
                from rpg9.cartas where id=t.cartas[1]),1) where id=f.id;
            assert pg_temp.dupla(s.id,c.id,'executar',d)->'rever'='true';
            assert (select aceites='{}' from rpg9.duplas where id=id_);
            update rpg9.fichas set usos_categorias_turno='{}' where id=f.id;
            perform pg_temp.dupla(s.id,c.id,'cancelar',d||'{"revisao":2}');
            continue;
        end if;
        -- Um ensaio com dois jogadores diferentes e outro com NPC. Isola os dois resultados.
        begin
            update rpg9.mesas set faces_dado=20 where sala_id=s.id;
            select (forcas#>>'{FM,atual}')::int into saldo from rpg9.fichas where id=par;
            set local role authenticated;
            v:=pg_temp.dupla(s.id,c.id,'executar',d);
            assert v->>'situacao'='executada';
            assert pg_temp.dupla(s.id,c.id,'executar',d)=v;
            assert pg_temp.dupla(s.id,c.id,'cancelar',d)=v;
            reset role;
            assert (select pa=4 and (forcas#>>'{FE,atual}')::int=5 and usos_cartas_turno->>t.cartas[1]::text='1'
                from rpg9.fichas where id=f.id);
            assert (select pa=5 and (forcas#>>'{FM,atual}')::int=saldo-1 and usos_cartas_turno->>t.cartas[2]::text='1'
                from rpg9.fichas where id=par);
            assert (select count(*)=evento+1 from public.eventos where sala=s.id::text and sessao_rpg9_id=c.id);
            select * into strict ac from rpg9.acoes_cartas where dados->>'proposta_tatica'=id_::text;
            assert ac.nome=t.nome and ac.dados->>'faces_dado'='7' and ac.alvejado_id=alvo;
            resposta:=jsonb_build_object('id',ac.id,'cena_id',c.id,'sessao_id',c.sessao_id,'resposta','assumir',
                'alvos',jsonb_build_array(alvo),'decisao','aplicar','manual_elemental',true);
            perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','responder_ataque','p_dados',resposta));
            select (forcas#>>'{FV,atual}')::int into dano from rpg9.fichas where id=alvo;
            perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao','p_dados',resposta));
            perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao','p_dados',resposta));
            assert (select situacao='aplicada' from rpg9.acoes_cartas where id=ac.id);
            assert (select (forcas#>>'{FV,atual}')::int=dano-(ac.dados->>'potencia')::int from rpg9.fichas where id=alvo);
            perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
            set local role authenticated;
            w:=public.mesa_historico_chat(s.id,c.id,false);
            assert exists(select from jsonb_array_elements(w->'eventos') j
                where j->>'conteudo'=t.nome||' · Consequência confirmada');
            assert exists(select from jsonb_array_elements(w->'eventos') j
                where j->>'conteudo' like t.nome||' · % · d7');
            assert position('Personagem Etapa 10' in w::text)=0;
            reset role;
            raise sqlstate 'Z0029';
        exception when sqlstate 'Z0029' then null; end;
        perform pg_temp.dupla(s.id,c.id,'cancelar',d);
    end loop;
    -- Habilidade estrutural de apoio com reação individual. A troca do alvo e
    -- a edição do mestre invalidam os dois aceites, mantendo o dado original.
    select * into strict habilidade from rpg9.cartas where sala_id=s.id and nome='Pulso retardado' and estrutural='habilidade';
    update rpg9.cartas set uso=uso||'{"reacao":true}' where id=habilidade.id;
    update rpg9.fichas set arquetipo_id=habilidade.origem_estrutural where id=a.id;
    select * into t from rpg9.tecnicas where id=t.id;
    perform pg_temp.dupla(s.id,c.id,'salvar',to_jsonb(t)||jsonb_build_object('cartas',jsonb_build_array(t.cartas[1],habilidade.id)));
    update rpg9.cenas set vez=f.dono_id where id=c.id;
    id_:=gen_random_uuid(); d:=jsonb_build_object('id',id_,'revisao',1);
    convite:=d||jsonb_build_object('tecnica',t.id,'fichas',jsonb_build_array(f.id,a.id),'mira',alvo);
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    perform pg_temp.dupla(s.id,c.id,'propor',convite);
    perform pg_temp.aceitar(s.id,c.id,d,1);
    perform set_config('request.jwt.claim.sub',a.dono_id::text,true);
    begin perform pg_temp.dupla(s.id,c.id,'ver',d||'{"papel":2}'); raise assert_failure;
        exception when raise_exception then assert sqlerrm like 'Aguarde o mestre%'; end;
    begin perform pg_temp.dupla(s.id,c.id,'ver',d||'{"papel":2,"reagir":true}'); raise assert_failure;
        exception when raise_exception then assert sqlerrm like 'Aguarde autorização%'; end;
    update rpg9.elenco set reacao=true where cena_id=c.id and ficha_id=a.id;
    perform pg_temp.aceitar(s.id,c.id,d||'{"reagir":true}',2);
    begin
        perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
        perform pg_temp.dupla(s.id,c.id,'executar',d);
        assert (select not reacao from rpg9.elenco where cena_id=c.id and ficha_id=a.id);
        assert (select usos_cartas_turno->>habilidade.id::text='1' from rpg9.fichas where id=a.id);
        raise sqlstate 'Z0029';
    exception when sqlstate 'Z0029' then null; end;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    update rpg9.mesas set faces_dado=20 where sala_id=s.id;
    perform pg_temp.dupla(s.id,c.id,'editar',convite||jsonb_build_object('alvos',jsonb_build_array(alvo)));
    assert (select aceites='{}' and revisao=2 and faces=7 from rpg9.duplas where id=id_);
    select * into t from rpg9.tecnicas where id=t.id;
    perform pg_temp.dupla(s.id,c.id,'salvar',to_jsonb(t));
    assert (select revisao=3 from rpg9.duplas where id=id_);
    perform set_config('request.jwt.claim.sub',a.dono_id::text,true);
    perform pg_temp.dupla(s.id,c.id,'recusar',d||'{"papel":2,"revisao":3}');
    assert (select situacao='recusada' from rpg9.duplas where id=id_);
    -- Duas contribuições básicas, mas o desfecho e o círculo vêm da Bola de Fogo.
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    select * into strict t from rpg9.tecnicas where sala_id=s.id and nome='Golpe em dupla';
    select * into strict habilidade from rpg9.cartas where sala_id=s.id and nome='Bola de Fogo';
    perform pg_temp.dupla(s.id,c.id,'salvar',to_jsonb(t)||jsonb_build_object('desfecho_id',habilidade.id));
    update rpg9.cenas set vez=null where id=c.id;
    id_:=gen_random_uuid(); d:=jsonb_build_object('id',id_,'revisao',1);
    convite:=d||jsonb_build_object('tecnica',t.id,'fichas',jsonb_build_array(f.id,a.id),'mira',alvo);
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    perform pg_temp.dupla(s.id,c.id,'propor',convite);
    perform pg_temp.aceitar(s.id,c.id,d,1);
    perform set_config('request.jwt.claim.sub',a.dono_id::text,true);
    perform pg_temp.aceitar(s.id,c.id,d,2);
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.dupla(s.id,c.id,'executar',d);
    select * into strict ac from rpg9.acoes_cartas where dados->>'proposta_tatica'=id_::text;
    assert ac.consequencia=habilidade.uso->'consequencia' and ac.carta_id=t.cartas[1];
    assert (select area_confirmada#>>'{regra,forma}'='circulo' from rpg9.propostas_taticas where id=id_);
    assert (select pa=5 and forcas#>>'{FE,atual}'='6' from rpg9.fichas where id=f.id);
end $teste$;
rollback;
