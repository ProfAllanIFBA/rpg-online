-- Executar no laboratório 02. Todos os usos, efeitos, fichas e mensagens de teste são revertidos.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare
    sala public.salas;
    autor rpg9.fichas;
    alvo rpg9.fichas;
    arma rpg9.cartas;
    acao rpg9.acoes_cartas;
    teste rpg9.testes_direcionados;
    mesa rpg9.mesas;
    jogar jsonb;
    confirmar jsonb;
    estado jsonb;
    extras jsonb;
    regra jsonb;
    habilidade uuid;
    cenario_teste integer;
    fv integer;
    qtd integer;
    modelo uuid;
    jogador uuid:=gen_random_uuid();
begin
    select s.* into strict sala
    from public.salas s join rpg9.cartas c on c.sala_id=s.id
    where s.modo='rpg9' and c.codigo='rpg9-lab02-espada';
    -- Esta suíte usa a mesa principal. O isolamento termina no ROLLBACK.
    update rpg9.cenas aberta set estado='encerrada' where aberta.sala_id=sala.id and aberta.estado='aberta';
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    select * into strict autor from rpg9.fichas where sala_id=sala.id and nome='Espadachim';
    select * into strict alvo from rpg9.fichas where sala_id=sala.id and nome='Alvo de treino';
    select * into strict arma from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab02-espada';
    insert into auth.users(id) values(jogador);
    insert into public.participantes(sala_id,usuario_id,nome) values(sala.id,jogador,'Observador de teste');
    for cenario_teste in 1..4 loop
        mesa := rpg9.mesa_da_cena(sala.id);
        perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',mesa.turno));
        mesa := rpg9.mesa_da_cena(sala.id);
        -- Os extremos só existem nesta transação e garantem três resultados com dados reais.
        update rpg9.fichas set atuais=atuais||jsonb_build_object('A',case when cenario_teste=3 then 99 else -99 end,
            'V',case when cenario_teste=2 then -99 else 99 end)
            where id=alvo.id;
        if cenario_teste=4 then
            modelo := (public.rpg9_operar(sala.id,'estrutura',jsonb_build_object(
                'estrutural','arquetipo','nome','Modelo de teste 02','texto','Teste temporário.'))->>'id')::uuid;
            extras := '[{"alvo":"usuario","efeito":{"titulo":"Fôlego","duracao":1,"ajustes":{"modificador":{"D":1}}}},
                       {"alvo":"escolher","resistencia":{"atributo":"V","nd":12},"sucesso":{"titulo":"Lucidez","duracao":3,"ajustes":{"modificador":{"I":1}}}}]'::jsonb;
            regra := jsonb_set(arma.uso-'empunhar','{consequencia,independentes}',extras);
            habilidade := (public.rpg9_operar(sala.id,'estrutura',
                jsonb_build_object('estrutural','habilidade','origem_estrutural',modelo,'nome','Golpe de teste 02',
                    'texto','Teste temporário.','tipo','Técnica','pa',1,'rolar_acerto',true,'atributo_acerto','F',
                    'defesa_estrutural','A','faixas',array[1,2,3],'uso',regra))->>'id')::uuid;
            select * into strict arma from rpg9.cartas where id=habilidade;
            perform public.rpg9_operar(sala.id,'vinculo_estrutural',jsonb_build_object('ficha_id',autor.id,
                'raca_id',null,'arquetipo_id',modelo,'revisao',(select revisao from rpg9.fichas where id=autor.id)));
        end if;
        select * into strict autor from rpg9.fichas f where f.id=autor.id;
        select (forcas#>>'{FV,atual}')::int into strict fv from rpg9.fichas where id=alvo.id;
        jogar := jsonb_build_object('ficha_id',autor.id,'revisao',autor.revisao,'sessao_id',mesa.sessao_ativa_id,'turno',mesa.turno,
            'acoes',jsonb_build_array(jsonb_build_object('id',arma.id,'revisao',arma.revisao,'rolar',true,'alvo_id',alvo.id,'atributo_defesa','A')));
        perform public.rpg9_operar(sala.id,'usar_cartas',jogar);
        begin
            perform public.rpg9_operar(sala.id,'usar_cartas',jogar);
            raise exception 'Uso repetido aceito.';
        exception when raise_exception then if sqlerrm not ilike '%ficha mudou%' then raise; end if; end;
        select * into strict acao from rpg9.acoes_cartas where ficha_id=autor.id and turno=mesa.turno and carta_id=arma.id;
        confirmar := jsonb_build_object('id',acao.id,'decisao','aplicar','alvos',jsonb_build_array(alvo.id));
        assert acao.consequencia=arma.uso->'consequencia';
        perform public.rpg9_operar(sala.id,'responder_ataque',jsonb_build_object('id',acao.id,'resposta','rolar','sessao_id',mesa.sessao_ativa_id));
        assert (select (defesa->>'acertou')::boolean=(cenario_teste<>3) from rpg9.acoes_cartas where id=acao.id);
        if cenario_teste=4 then
            begin
                perform public.rpg9_operar(sala.id,'resolver_acao',confirmar||'{"alvos_independentes":{"2":["00000000-0000-0000-0000-000000000000"]}}');
                raise exception 'Alvo indevido aceito.';
            exception when raise_exception then if sqlerrm not like 'Selecione de 1 a 50%' then raise; end if; end;
            assert (select (forcas#>>'{FV,atual}')::int=fv from rpg9.fichas where id=alvo.id);
            assert not exists(select from rpg9.efeitos where sala_id=sala.id and titulo='Fôlego');
            confirmar := confirmar||jsonb_build_object('alvos_independentes',jsonb_build_object('2',jsonb_build_array(alvo.id)));
        end if;
        perform set_config('request.jwt.claim.sub',jogador::text,true);
        begin
            perform public.rpg9_operar(sala.id,'resolver_acao',confirmar);
            raise exception 'Confirmação aceita de observador.';
        exception when raise_exception then if sqlerrm not ilike '%mestre%' then raise; end if; end;
        perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
        perform public.rpg9_operar(sala.id,'resolver_acao',confirmar);
        estado := public.estado_da_mesa(sala.id);
        perform public.rpg9_operar(sala.id,'resolver_acao',confirmar);
        select count(*) into qtd from rpg9.testes_direcionados where sala_id=sala.id and testes_direcionados.regra->>'acao_origem'=acao.id::text;
        assert qtd=(case when cenario_teste=3 then 0 else 1 end);
        if cenario_teste<>3 then
            fv := fv-(acao.dados->>'potencia')::int;
            assert (select (forcas#>>'{FV,atual}')::int=fv from rpg9.fichas where id=alvo.id);
            select * into strict teste from rpg9.testes_direcionados t where t.regra->>'acao_origem'=acao.id::text;
            assert exists(select from jsonb_array_elements(estado->'testes_pendentes') t where t->>'id'=teste.id::text);
            perform set_config('request.jwt.claim.sub',jogador::text,true);
            begin
                perform public.rpg9_operar(sala.id,'rolar_teste_direcionado',jsonb_build_object('id',teste.id,'sessao_id',mesa.sessao_ativa_id));
                raise exception 'Teste do NPC aceito de observador.';
            exception when raise_exception then if sqlerrm not ilike '%selecionado%' then raise; end if; end;
            perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
            perform public.rpg9_operar(sala.id,'rolar_teste_direcionado',jsonb_build_object('id',teste.id,'sessao_id',mesa.sessao_ativa_id));
            estado := public.estado_da_mesa(sala.id);
            assert not exists(select from jsonb_array_elements(estado->'testes_pendentes') t where t->>'id'=teste.id::text);
            perform public.rpg9_operar(sala.id,'rolar_teste_direcionado',jsonb_build_object('id',teste.id,'sessao_id',mesa.sessao_ativa_id));
            assert (select (resultado->>'sucesso')::boolean=(cenario_teste<>2) from rpg9.testes_direcionados where id=teste.id);
            if cenario_teste=1 then assert not exists(select from rpg9.efeitos where id=teste.id);
            elsif cenario_teste=2 then
                assert (select titulo='Torpor' and duracao=2 and ajustes#>>'{modificador,A}'='-1' from rpg9.efeitos where id=teste.id);
                assert (select count(*)=1 from rpg9.efeitos_alvos where efeito_id=teste.id and ficha_id=alvo.id);
            else
                assert (select titulo='Lucidez' and duracao=3 from rpg9.efeitos where id=teste.id);
                assert (select count(*)=1 from rpg9.efeitos e join rpg9.efeitos_alvos x on x.efeito_id=e.id
                    where e.sala_id=sala.id and e.titulo='Fôlego' and e.duracao=1 and x.ficha_id=autor.id);
            end if;
        end if;
        assert (select (forcas#>>'{FV,atual}')::int=fv from rpg9.fichas where id=alvo.id);
        assert (select pa=autor.pa-1 from rpg9.fichas where id=autor.id);
    end loop;
    perform public.rpg9_operar(sala.id,'rolar','{}');
end $teste$;
rollback;
