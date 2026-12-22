-- Executar após o cadastro em rpg9_06_laboratorio.sql. Todas as jogadas são revertidas.
begin;
set local plpgsql.check_asserts=on;

create function pg_temp.usar_etapa06(sala uuid, ficha uuid, carta uuid, rolar boolean) returns uuid
language plpgsql as $$
declare
    mesa rpg9.mesas := rpg9.mesa_da_cena(sala);
    acao uuid;
begin
    perform public.rpg9_operar(sala,'usar_cartas',jsonb_build_object(
        'ficha_id',ficha,'revisao',(select f.revisao from rpg9.fichas f where f.id=ficha),
        'turno',mesa.turno,'sessao_id',mesa.sessao_ativa_id,
        'acoes',jsonb_build_array(jsonb_build_object('id',carta,'rolar',rolar,
            'revisao',(select c.revisao from rpg9.cartas c where c.id=carta)))));
    select a.id into strict acao from rpg9.acoes_cartas a
    where a.sala_id=sala and a.turno=mesa.turno and a.ficha_id=ficha and a.carta_id=carta and a.situacao='pendente';
    return acao;
end $$;

do $teste$
declare
    sala public.salas;
    npc rpg9.fichas;
    convidado rpg9.fichas;
    outro rpg9.fichas;
    arma uuid;
    placa uuid;
    acao uuid;
    raca uuid;
    arquetipo uuid;
    habilidade uuid;
    resistencia uuid;
    efeito uuid := gen_random_uuid();
    escolha jsonb;
    estado jsonb;
    dano jsonb;
    item text;
    fv integer;
    saldo integer;
    sessao uuid;
begin
    select * into strict sala from public.salas where modo='rpg9' and nome='Laboratório de Testes';
    -- Esta suíte usa a mesa principal. O isolamento termina no ROLLBACK.
    update rpg9.cenas aberta set estado='encerrada' where aberta.sala_id=sala.id and aberta.estado='aberta';
    select * into strict npc from rpg9.fichas where sala_id=sala.id and nome='Personagem Etapa 06';
    select * into strict convidado from rpg9.fichas where sala_id=sala.id and nome='Allan1';
    select * into strict outro from rpg9.fichas where sala_id=sala.id and nome='Alvo de treino';
    select id into strict placa from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab06-placa';
    sessao:=rpg9.sessao_ativa(sala.id);
    fv:=(npc.forcas#>>'{FV,atual}')::int;

    assert not has_function_privilege('authenticated','rpg9.afinidades_por_tipo(uuid,uuid,jsonb)','EXECUTE');
    assert not has_function_privilege('anon','rpg9.dano_por_tipo(uuid,uuid,jsonb,integer)','EXECUTE');
    assert rpg9.dano_por_tipo(sala.id,npc.id,'["fogo","gelo"]',4)=0;
    assert rpg9.dano_por_tipo(sala.id,npc.id,'["gelo"]',0)=0;
    assert rpg9.dano_por_tipo(sala.id,npc.id,'["gelo"]',4)=6;
    assert rpg9.dano_por_tipo(sala.id,outro.id,'["gelo"]',4)=4;
    begin
        perform rpg9.validar_uso('{"consequencia":{"reserva_dano":"FV","etiquetas_dano":["fogo","fogo"]}}');
        raise exception 'Etiquetas duplicadas aceitas.';
    exception when raise_exception then if sqlerrm not like 'Use de 1 a 12%' then raise; end if; end;
    begin
        perform rpg9.validar_uso('{"afinidades":{"gelo":{"amplificacao":-1}}}');
        raise exception 'Amplificação negativa aceita.';
    exception when raise_exception then if sqlerrm not like 'Revise a propriedade%' then raise; end if; end;

    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    estado:=public.estado_da_mesa(sala.id);
    assert not exists(select from jsonb_array_elements(estado->'fichas') f where f->>'id'=npc.id::text);
    assert not exists(select from jsonb_array_elements(estado->'cartas') c where c->>'id'=placa::text);
    begin
        perform public.rpg9_operar(sala.id,'ficha',jsonb_build_object('id',convidado.id,'revisao',convidado.revisao,
            'nome',convidado.nome,'nivel',convidado.nivel,'afinidades','{"fogo":{"imune":true}}'::jsonb));
        raise exception 'Autoatribuição de imunidade aceita.';
    exception when raise_exception then if sqlerrm not like 'Somente o mestre%' then raise; end if; end;
    begin
        perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('titulo','Burlar proteção',
            'alvos',jsonb_build_array(npc.id),'etiquetas','["imobilizacao"]'::jsonb,'ignorar_protecao_condicao',true));
        raise exception 'Efeito manual aceito de jogador.';
    exception when raise_exception then if sqlerrm not like '%reservada ao mestre%' then raise; end if; end;

    foreach item in array array['fogo','gelo','nevoa'] loop
        perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
        perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',(rpg9.mesa_da_cena(sala.id)).turno));
        select id into strict arma from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab06-'||item;
        perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',convidado.id,'carta_id',arma,'movimento','preparar'));
        update rpg9.vinculos v set pronta_turno=f.passo from rpg9.fichas f
        where v.ficha_id=f.id and f.id=convidado.id and v.carta_id=arma;
        select f.pa into saldo from rpg9.fichas f where f.id=convidado.id;
        perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
        acao:=pg_temp.usar_etapa06(sala.id,convidado.id,arma,item<>'nevoa');
        assert (select f.pa=saldo-1 from rpg9.fichas f where f.id=convidado.id);
        escolha:=jsonb_build_object('id',acao,'decisao','aplicar','alvos',
            case when item='nevoa' then jsonb_build_array(npc.id,outro.id) else jsonb_build_array(npc.id) end,
            'protecao',case when item<>'nevoa' then placa end);
        begin
            perform public.rpg9_operar(sala.id,'resolver_acao',escolha);
            raise exception 'Confirmação aceita do convidado.';
        exception when raise_exception then if sqlerrm not like '%reservada ao mestre%' then raise; end if; end;
        perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
        perform public.rpg9_operar(sala.id,'resolver_acao',escolha);
        perform public.rpg9_operar(sala.id,'resolver_acao',escolha);
        select dados into dano from rpg9.acoes_cartas where id=acao;
        if item='fogo' then
            assert (dano->'dano_por_alvo'->>npc.id::text)::int=0;
            assert (select coalesce(estrutura_atual,2)=2 from rpg9.vinculos where ficha_id=npc.id and carta_id=placa);
            assert (select (forcas#>>'{FV,atual}')::int=fv from rpg9.fichas where id=npc.id);
            assert (select count(*)=1 from rpg9.efeitos e join rpg9.efeitos_alvos x on x.efeito_id=e.id
                where e.sala_id=sala.id and e.titulo='Marca de fuligem' and x.ficha_id=npc.id);
        elsif item='gelo' then
            assert (dano->'dano_por_alvo'->>npc.id::text)::int=4 and dano->>'absorvido'='2';
            assert (select estrutura_atual=0 from rpg9.vinculos where ficha_id=npc.id and carta_id=placa);
            assert (select (forcas#>>'{FV,atual}')::int=fv-4 from rpg9.fichas where id=npc.id);
            select id into strict resistencia from rpg9.testes_direcionados where regra->>'acao_origem'=acao::text;
            update rpg9.fichas set atuais=atuais||'{"V":-99}'::jsonb where id=npc.id;
            perform public.rpg9_operar(sala.id,'rolar_teste_direcionado',jsonb_build_object('id',resistencia,'sessao_id',sessao));
            perform public.rpg9_operar(sala.id,'rolar_teste_direcionado',jsonb_build_object('id',resistencia,'sessao_id',sessao));
            assert (select resultado->>'ajuste_resistencia_tipo'='3' and resultado->>'sucesso'='false'
                from rpg9.testes_direcionados where id=resistencia);
            assert (select titulo='Geada' and etiquetas='["gelo"]'::jsonb from rpg9.efeitos where id=resistencia);
        else
            assert not exists(select from rpg9.efeitos e join rpg9.efeitos_alvos x on x.efeito_id=e.id
                where e.sala_id=sala.id and e.titulo='Névoa imobilizante' and x.ficha_id=npc.id);
            assert (select count(*)=1 from rpg9.efeitos e join rpg9.efeitos_alvos x on x.efeito_id=e.id
                where e.sala_id=sala.id and e.titulo='Névoa imobilizante' and x.ficha_id=outro.id);
        end if;
        perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',convidado.id,'carta_id',arma,'movimento','guardar'));
    end loop;

    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',efeito,'titulo','Imobilização arbitrada',
        'alvos',jsonb_build_array(npc.id),'etiquetas','["imobilizacao"]'::jsonb));
    assert not exists(select from rpg9.efeitos where id=efeito);
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',efeito,'titulo','Imobilização arbitrada',
        'alvos',jsonb_build_array(npc.id),'etiquetas','["imobilizacao"]'::jsonb,'ignorar_protecao_condicao',true));
    assert exists(select from rpg9.efeitos where id=efeito);

    -- Vínculos acumulam propriedades e o mesmo motor resolve a habilidade estrutural em múltiplos alvos.
    raca:=(public.rpg9_operar(sala.id,'estrutura','{"estrutural":"raca","nome":"Raça privada 06","texto":"Teste",
        "uso":{"afinidades":{"gelo":{"resistencia":-5},"nevoa":{"protege_condicao":true}}}}'::jsonb)->>'id')::uuid;
    arquetipo:=(public.rpg9_operar(sala.id,'estrutura','{"estrutural":"arquetipo","nome":"Arquétipo privado 06","texto":"Teste",
        "uso":{"afinidades":{"gelo":{"amplificacao":1}}}}'::jsonb)->>'id')::uuid;
    -- O redutor da raça só altera o teste. A amplificação do arquétipo só altera o dano.
    perform public.rpg9_operar(sala.id,'vinculo_estrutural',jsonb_build_object('ficha_id',npc.id,'raca_id',raca,
        'arquetipo_id',arquetipo,'revisao',(select revisao from rpg9.fichas where id=npc.id)));
    assert (select a.resistencia=-2 from rpg9.afinidades_por_tipo(sala.id,npc.id,'["gelo"]') a);
    habilidade:=(public.rpg9_operar(sala.id,'estrutura',jsonb_build_object('estrutural','habilidade',
        'origem_estrutural',arquetipo,'nome','Rajada estrutural 06','texto','Teste','tipo','Técnica','pa',1,'limite_uso','livre',
        'faixas',array[2,2,2],'uso','{"consequencia":{"reserva_dano":"FV","etiquetas_dano":["gelo"]}}'::jsonb))->>'id')::uuid;
    acao:=pg_temp.usar_etapa06(sala.id,npc.id,habilidade,true);
    perform public.rpg9_operar(sala.id,'resolver_acao',jsonb_build_object('id',acao,'decisao','aplicar',
        'alvos',jsonb_build_array(npc.id,outro.id)));
    assert (select dados->'dano_por_alvo'=jsonb_build_object(npc.id,5,outro.id,2) from rpg9.acoes_cartas where id=acao);
    habilidade:=(public.rpg9_operar(sala.id,'estrutura',jsonb_build_object('estrutural','habilidade',
        'origem_estrutural',arquetipo,'nome','Provação estrutural 06','texto','Teste','tipo','Técnica','pa',1,'limite_uso','livre',
        'uso','{"consequencia":{"resistencia":{"atributo":"V","nd":12,"etiquetas":["gelo"]},"titulo":"Névoa estrutural",
                 "etiquetas":["nevoa"],"ajustes":{"modificador":{"A":-1}}}}'::jsonb))->>'id')::uuid;
    acao:=pg_temp.usar_etapa06(sala.id,npc.id,habilidade,false);
    escolha:=jsonb_build_object('id',acao,'decisao','aplicar','alvos',jsonb_build_array(npc.id));
    perform public.rpg9_operar(sala.id,'resolver_acao',escolha);
    perform public.rpg9_operar(sala.id,'resolver_acao',escolha);
    select id into strict resistencia from rpg9.testes_direcionados where lote=acao;
    perform public.rpg9_operar(sala.id,'rolar_teste_direcionado',jsonb_build_object('id',resistencia,'sessao_id',sessao));
    assert (select resultado->>'ajuste_resistencia_tipo'='-2' and resultado->>'sucesso'='false'
        from rpg9.testes_direcionados where id=resistencia);
    assert not exists(select from rpg9.efeitos where id=resistencia);
    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    estado:=public.estado_da_mesa(sala.id);
    assert not exists(select from jsonb_array_elements(estado->'estruturas') e where e->>'id' in (raca::text,arquetipo::text));
    perform public.rpg9_operar(sala.id,'rolar',jsonb_build_object('sessao_id',sessao));
end $teste$;
rollback;
