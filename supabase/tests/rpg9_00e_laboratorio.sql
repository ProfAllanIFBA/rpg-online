-- Demonstração na sala existente. Use begin/rollback para repetir sem persistir o piloto.
-- Sementes de teste fazem a primeira rolagem atingir a face máxima.
set plpgsql.check_asserts=on;

create or replace function pg_temp.operar_00e(sala uuid,cena uuid,acao text,pedido jsonb) returns jsonb
language sql as $$
    select public.rpg9_na_cena(sala,cena,'rpg9_operar',jsonb_build_object('p_acao',acao,
        'p_dados',pedido||jsonb_build_object('cena_id',cena,'sessao_id',rpg9.sessao_ativa(sala))))
$$;

create or replace function pg_temp.recusa_00e(sala uuid,pedido jsonb,mensagem text) returns void
language plpgsql as $$
begin
    perform public.rpg9_operar(sala,'regras_dado',pedido);
    raise exception 'Configuração indevidamente aceita: %',pedido;
exception when raise_exception then
    if sqlerrm not like mensagem then raise; end if;
end $$;

create or replace function pg_temp.semente_00e(faces integer) returns void
language plpgsql as $$
declare s double precision;
begin
    for i in 0..1000 loop
        s:=i/1000.0;
        perform setseed(s);
        if rpg9.rolar_dx(faces)=faces then
            perform setseed(s);
            return;
        end if;
    end loop;
    raise exception 'Semente de teste não encontrada para d%.',faces;
end $$;

do $$
declare
    sala public.salas;
    convidado rpg9.fichas;
    outra uuid;
    outras_faces integer;
    cena uuid;
    piloto uuid;
    alvo uuid;
    carta uuid;
    escudo uuid;
    ataque uuid;
    ataques uuid[]:='{}';
    teste uuid;
    lote_direcionado uuid:=gen_random_uuid();
    direcionado uuid;
    resistencia uuid;
    evento jsonb;
    dados jsonb;
    faces integer;
    faixa integer;
    n integer;
    esperado integer[];
    pedido jsonb;
begin
    select * into strict sala from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    select * into strict convidado from rpg9.fichas where sala_id=sala.id and nome='Allan1' and tipo='jogador';
    if exists(select from rpg9.cenas c where c.sala_id=sala.id and c.nome='Revisão 00-E · Dado único') then
        raise exception 'A demonstração da Revisão 00-E já existe.';
    end if;
    select m.sala_id,m.faces_dado into strict outra,outras_faces from rpg9.mesas m
        where m.sala_id<>sala.id order by m.sala_id limit 1;
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    assert (public.estado_da_mesa(sala.id)->>'faces_dado')::int=20;
    assert not has_table_privilege('authenticated','rpg9.mesas','UPDATE');
    assert not has_function_privilege('authenticated','rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer)','execute');
    assert not has_function_privilege('authenticated','rpg9.liberar_teste_direcionado(uuid,jsonb,integer)','execute');
    foreach pedido in array array['{}','{"faces_dado":2}','{"faces_dado":10000}','{"faces_dado":7.5}','{"faces_dado":"7"}','{"faces_dado":null}']::jsonb[] loop
        perform pg_temp.recusa_00e(sala.id,pedido,'%inteiro de faces%');
    end loop;
    foreach faces in array array[3,5,7,10,20,25,9999] loop
        esperado:=case faces when 3 then array[1,2,3] when 5 then array[2,4,5] when 7 then array[2,5,7]
            when 10 then array[3,7,10] when 20 then array[6,14,20]
            when 25 then array[8,18,25] else array[3000,6999,9999] end;
        for n in 1..faces loop
            faixa:=case when n<=esperado[1] then 1 when n<=esperado[2] then 2 else 3 end;
            assert rpg9.faixa_dx(n,faces)=faixa;
        end loop;
        perform public.rpg9_operar(sala.id,'regras_dado',jsonb_build_object('faces_dado',faces));
        assert rpg9.dado_faces(sala.id)=faces and rpg9.dado_faces(outra)=outras_faces;
    end loop;
    perform public.rpg9_operar(sala.id,'regras_dado','{"faces_dado":20}');

    piloto:=(public.rpg9_operar(sala.id,'ficha','{"tipo":"npc","nome":"Personagem Revisão 00-E","nivel":1,
        "atributos":{"F":4,"A":0,"V":0,"I":0,"P":0,"D":0,"E":0,"C":0,"S":0}}')->>'id')::uuid;
    alvo:=(public.rpg9_operar(sala.id,'ficha','{"tipo":"npc","nome":"Alvo Revisão 00-E","nivel":1,
        "atributos":{"F":0,"A":0,"V":0,"I":0,"P":0,"D":0,"E":0,"C":0,"S":0}}')->>'id')::uuid;
    carta:=(public.rpg9_operar(sala.id,'carta',jsonb_build_object('codigo','rpg9-lab00e-espada',
        'nome','Espada de teste 00-E','tipo','Arma','texto','Acerto com 1d + F. Dano à FV definido por 1d*.',
        'pa',0,'limite_uso','livre','rolar_acerto',true,'atributo_acerto','F','faixas',array[1,2,3],
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',piloto,'estado','disponivel')),
        'uso','{"consequencia":{"reserva_dano":"FV","independentes":[{"alvo":"atingidos","resistencia":{"atributo":"V","nd":1},"falha":{"titulo":"Resistência 00-E","texto":"Observação de teste."}}]},"gatilhos":[{"evento":"natural","escuta":"carta","alvo":"portador","natural":"maximo","efeito":{"titulo":"Máximo natural 00-E","ajustes":{"modificador":{"D":1}}}}]}'::jsonb))->>'id')::uuid;
    escudo:=(public.rpg9_operar(sala.id,'carta',jsonb_build_object('codigo','rpg9-lab00e-escudo',
        'nome','Escudo de teste 00-E','tipo','Proteção','pa',0,'texto','Aparo com 1d + F.',
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',alvo,'estado','disponivel')),
        'uso','{"aparar":{"atributo":"F","pa":0}}'::jsonb))->>'id')::uuid;
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',piloto,'carta_id',carta,'movimento','preparar'));
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',alvo,'carta_id',escudo,'movimento','preparar'));
    cena:=(public.rpg9_operar(sala.id,'criar_cena',jsonb_build_object('nome','Revisão 00-E · Dado único',
        'estado','aberta','fichas',jsonb_build_array(piloto,alvo,convidado.id)))->>'id')::uuid;

    foreach faces in array array[7,10,20] loop
        perform pg_temp.operar_00e(sala.id,cena,'regras_dado',jsonb_build_object('faces_dado',faces));
        assert (public.rpg9_na_cena(sala.id,cena,'estado_da_mesa','{}')->>'faces_dado')::int=faces;
        assert (public.estado_da_mesa(sala.id)->>'faces_dado')::int=faces and rpg9.dado_faces(outra)=outras_faces;
        perform pg_temp.semente_00e(faces);
        evento:=pg_temp.operar_00e(sala.id,cena,'rolar','{"faces_dado":9999}');
        assert evento#>>'{evento,conteudo}' like format('%%1d%s → %s + 0 = %s',faces,faces,faces);
        perform pg_temp.semente_00e(faces);
        evento:=pg_temp.operar_00e(sala.id,cena,'usar_cartas',jsonb_build_object('ficha_id',piloto,
            'revisao',(select f.revisao from rpg9.fichas f where f.id=piloto),
            'turno',(select c.turno from rpg9.cenas c where c.id=cena),
            'acoes',jsonb_build_array(jsonb_build_object('id',carta,'revisao',(select c.revisao from rpg9.cartas c where c.id=carta),
                'rolar',true,'alvo_id',alvo,'atributo_defesa','A','faces_dado',9999))));
        select a.id,a.dados into strict ataque,dados from rpg9.acoes_cartas a
            where a.carta_id=carta and (a.dados->>'faces_dado')::integer=faces;
        assert (dados->>'d10_acerto')::integer=faces and (dados->>'acerto')::integer=faces+4;
        n:=(dados->>'d10_efeito')::integer;
        faixa:=rpg9.faixa_dx(n,faces);
        assert n between 1 and faces and (dados->>'faixa_indice')::integer=faixa
            and (dados->>'valor_faixa')::integer=faixa and (dados->>'potencia')::integer=faixa;
        assert evento#>>'{evento,conteudo}' like format('%%1d* (d%s): natural %s → faixa %%',faces,n);
        assert exists(select from rpg9.efeitos e where e.sala_id=sala.id and e.titulo='Máximo natural 00-E');
        ataques:=array_append(ataques,ataque);

        if faces=7 then
            perform pg_temp.operar_00e(sala.id,cena,'liberar_teste_direcionado',jsonb_build_object('lote',lote_direcionado,'fichas',jsonb_build_array(convidado.id),
                'teste','{"titulo":"Teste direcionado 00-E aberto em d7","atributo":"F","nd":1}'::jsonb));
            select id into strict direcionado from rpg9.testes_direcionados where sala_id=sala.id and lote=lote_direcionado;
            teste:=(pg_temp.operar_00e(sala.id,cena,'criar_teste',jsonb_build_object('titulo','Teste manual 00-E aberto em d7',
                'modo','disputa','jogadores',jsonb_build_array(convidado.dono_id),'npc_id',alvo,'atributo_npc','F','bonus_npc',0))->>'id')::uuid;
            perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
            set local role authenticated;
            perform pg_temp.recusa_00e(sala.id,'{"faces_dado":10}','%reservada ao mestre%');
            reset role;
            perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
        elsif faces=10 then
            perform pg_temp.semente_00e(7);
            perform pg_temp.operar_00e(sala.id,cena,'responder_ataque',jsonb_build_object('id',ataques[1],'resposta','aparar','carta_id',escudo));
            assert (select defesa @> '{"faces_dado":7,"d10_acerto":7,"acertou":true}' from rpg9.acoes_cartas where id=ataques[1]);
            perform pg_temp.operar_00e(sala.id,cena,'resolver_acao',jsonb_build_object('id',ataques[1],'decisao','aplicar','alvos',jsonb_build_array(alvo)));
            select t.id into strict resistencia from rpg9.testes_direcionados t where t.regra->>'acao_origem'=ataques[1]::text;
            assert (select t.faces_dado=7 and t.nd=1 from rpg9.testes_direcionados t where t.id=resistencia);
            perform pg_temp.semente_00e(7);
            perform pg_temp.operar_00e(sala.id,cena,'rolar_teste_direcionado',jsonb_build_object('id',resistencia));
            assert (select resultado @> '{"faces_dado":7,"dado":7}' from rpg9.testes_direcionados where id=resistencia);
            perform pg_temp.semente_00e(7);
            perform pg_temp.operar_00e(sala.id,cena,'rolar_npc',jsonb_build_object('teste_id',teste,'etapa',1,'atributo','F','bonus',0));
            assert (select t.faces_dado=7 and j.dado=7 from rpg9.testes t join rpg9.jogadas j on j.teste_id=t.id where t.id=teste);
            perform pg_temp.operar_00e(sala.id,cena,'fechar_etapa',jsonb_build_object('decisao','encerrado','etapa',1,'teste_id',teste));
            assert (select registros#>>'{0,totais,0,dado}'='7' from rpg9.testes where id=teste);

            perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
            perform pg_temp.semente_00e(7);
            pedido:=jsonb_build_object('p_acao','rolar_teste_direcionado','p_dados',
                jsonb_build_object('id',direcionado,'cena_id',cena,'sessao_id',rpg9.sessao_ativa(sala.id)));
            set local role authenticated;
            perform public.rpg9_na_cena(sala.id,cena,'rpg9_operar',pedido);
            reset role;
            assert (select resultado @> '{"faces_dado":7,"dado":7}' from rpg9.testes_direcionados where id=direcionado);
            perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
        else
            perform pg_temp.semente_00e(10);
            perform pg_temp.operar_00e(sala.id,cena,'responder_ataque',jsonb_build_object('id',ataques[2],'resposta','rolar'));
            assert (select defesa @> '{"faces_dado":10,"dado":10}' from rpg9.acoes_cartas where id=ataques[2]);
            foreach ataque in array ataques[2:3] loop
                perform pg_temp.operar_00e(sala.id,cena,'resolver_acao',jsonb_build_object('id',ataque,'decisao','dispensar'));
            end loop;
        end if;
    end loop;
    perform public.rpg9_operar(sala.id,'editar_cena',jsonb_build_object('id',cena,'nome','Revisão 00-E · Dado único',
        'revisao',(select c.revisao from rpg9.cenas c where c.id=cena),'estado','encerrada','fichas',jsonb_build_array(piloto,alvo,convidado.id)));
    assert rpg9.dado_faces(sala.id)=20 and rpg9.dado_faces(outra)=outras_faces;
    assert (select count(*)>=10 from public.eventos e where e.sessao_rpg9_id=cena);
    perform rpg9.publicar_dado(sala.id,'Revisão 00-E · Veja o histórico da cena “Revisão 00-E · Dado único”. A mesma Espada de teste demonstra 1d + F e 1d* em d7, d10 e d20. As rolagens de teste usaram sementes para atingir o máximo natural. Passaram os limites de faixa, a recusa ao jogador, o isolamento entre mesas e a continuidade do aparo, da defesa direta, dos testes e da resistência após mudar X. O Laboratório voltou ao d20.');
end $$;

reset plpgsql.check_asserts;
