-- Executar depois de rpg9_07_laboratorio.sql. As jogadas e o relógio são revertidos.
begin;
set local plpgsql.check_asserts=on;

create function pg_temp.usar_07(sala uuid, ficha uuid, carta uuid, pessoa uuid default null, rolar boolean default false) returns uuid
language plpgsql as $$
declare mesa rpg9.mesas := rpg9.mesa_da_cena(sala); acao uuid;
begin
    perform public.rpg9_operar(sala,'usar_cartas',jsonb_build_object('ficha_id',ficha,
        'revisao',(select f.revisao from rpg9.fichas f where f.id=ficha),
        'cena_id',rpg9.cena_atual(),'sessao_id',mesa.sessao_ativa_id,'turno',mesa.turno,
        'acoes',jsonb_build_array(jsonb_build_object('id',carta,'revisao',(select c.revisao from rpg9.cartas c where c.id=carta),
            'pessoa_recarga',pessoa,'rolar',rolar))));
    select a.id into acao from rpg9.acoes_cartas a where a.sala_id=sala and a.ficha_id=ficha and a.carta_id=carta
        and a.cena_id is not distinct from rpg9.cena_atual() and a.situacao='pendente' order by a.criada_em desc,a.id desc limit 1;
    return acao;
end $$;

create function pg_temp.resolver_07(sala uuid, acao uuid, alvo uuid) returns void
language sql as $$
    select public.rpg9_operar(sala,'resolver_acao',jsonb_build_object('id',acao,'decisao','aplicar','alvos',jsonb_build_array(alvo)));
$$;

create function pg_temp.avancar_07(sala uuid, quantidade integer, unidade text) returns void
language sql as $$
    select public.rpg9_operar(sala,'avancar_relogio',jsonb_build_object('minuto',rpg9.minuto_da_mesa(sala),
        'quantidade',quantidade,'unidade',unidade,'cena_id',rpg9.cena_atual(),'sessao_id',rpg9.sessao_ativa(sala)));
$$;

do $teste$
declare
    sala public.salas;
    piloto rpg9.fichas;
    convidado rpg9.fichas;
    outro rpg9.fichas;
    prova rpg9.fichas;
    veneno uuid;
    ampola uuid;
    socorros uuid;
    pulso uuid;
    acao uuid;
    primeira uuid;
    e uuid;
    oculto uuid:=gen_random_uuid();
    cancelado uuid:=gen_random_uuid();
    antecipado uuid:=gen_random_uuid();
    protegido uuid:=gen_random_uuid();
    salto uuid:=gen_random_uuid();
    gatilho uuid;
    placa uuid;
    cena uuid;
    cena_efeito uuid:=gen_random_uuid();
    cena_cancelado uuid:=gen_random_uuid();
    evasao uuid:=gen_random_uuid();
    resistencia uuid;
    carta_teste uuid;
    minuta bigint;
    turno_inicial integer;
    avanco integer;
    reserva integer;
    pa_inicial integer;
    contexto jsonb;
    estado jsonb;
begin
    select * into strict sala from public.salas where modo='rpg9' and nome='Laboratório de Testes';
    -- Esta suíte usa a mesa principal. O isolamento termina no ROLLBACK.
    update rpg9.cenas aberta set estado='encerrada' where aberta.sala_id=sala.id and aberta.estado='aberta';
    select * into strict piloto from rpg9.fichas where sala_id=sala.id and nome='Personagem Etapa 07';
    select * into strict convidado from rpg9.fichas where sala_id=sala.id and nome='Allan1';
    select * into strict outro from rpg9.fichas where sala_id=sala.id and nome='Personagem Etapa 04';
    select * into strict prova from rpg9.fichas where sala_id=sala.id and nome='Personagem Etapa 06';
    select id into strict veneno from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab07-veneno';
    select id into strict ampola from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab07-ampola';
    select id into strict socorros from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab07-socorros';
    select id into strict pulso from rpg9.cartas where sala_id=sala.id and nome='Pulso retardado';
    select id into strict placa from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab06-placa';
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    turno_inicial:=(rpg9.mesa_da_cena(sala.id)).turno;
    contexto:=jsonb_build_object('cena_id',rpg9.cena_atual(),'sessao_id',rpg9.sessao_ativa(sala.id));
    update public.salas set turno_usuario=null,dado_modo='livre' where id=sala.id;
    update rpg9.mesas set turnos_ativos=true where sala_id=sala.id;
    update rpg9.fichas set pa=pa_turno,usos_cartas_turno='{}',usos_categorias_turno='{}' where id in (piloto.id,convidado.id);
    -- O ensaio usa apenas as recargas de suas cartas.
    update rpg9.recargas_narrativas set libera_minuto=0 where sala_id=sala.id and carta_id in (ampola,socorros);
    assert not has_function_privilege('authenticated','rpg9.avancar_relogio(uuid,jsonb)','EXECUTE');
    assert not has_table_privilege('authenticated','rpg9.recargas_narrativas','SELECT');

    -- Carta comum e habilidade estrutural usam o mesmo relógio de turnos.
    reserva:=(piloto.forcas#>>'{FV,atual}')::integer;
    acao:=pg_temp.usar_07(sala.id,piloto.id,veneno);
    assert not exists(select from rpg9.efeitos t where t.dados_ativacao->>'acao_origem'=acao::text);
    perform pg_temp.resolver_07(sala.id,acao,piloto.id);
    perform pg_temp.resolver_07(sala.id,acao,piloto.id);
    select id into strict e from rpg9.efeitos t where t.dados_ativacao->>'acao_origem'=acao::text;
    acao:=pg_temp.usar_07(sala.id,piloto.id,pulso);
    perform pg_temp.resolver_07(sala.id,acao,piloto.id);
    assert (select f.pa=f.pa_turno-2 from rpg9.fichas f where f.id=piloto.id), 'PA somente no uso';
    for avanco in 0..5 loop
        if avanco>0 then perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',turno_inicial+avanco-1)); end if;
        assert (select a.delta=case when avanco between 2 and 4 then -1 else 0 end
            from rpg9.ajuste_por_efeitos(sala.id,piloto.id,'A') a), 'A na vigência';
        assert (select a.delta=case when avanco between 2 and 4 then -1 else 0 end
            from rpg9.ajuste_por_efeitos(sala.id,piloto.id,'F') a), 'F estrutural na vigência';
        assert exists(select from rpg9.bloqueios_condicao(sala.id,piloto.id,'movimento'))=(avanco between 2 and 4), 'Restrição na vigência';
        assert (select (f.forcas#>>'{FV,atual}')::integer=reserva-greatest(0,avanco-2)
            from rpg9.fichas f where f.id=piloto.id), 'Ocorrências no avanço, inclusive no vencimento';
        assert (select t.ativado=(avanco>=2) from rpg9.efeitos t where t.id=e);
    end loop;

    -- Desfecho secreto, cancelamento, antecipação e proteção avaliada na ativação.
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',oculto,'titulo','Segredo pendente 07',
        'alvos',jsonb_build_array(piloto.id),'latencia','{"quantidade":4,"unidade":"minutos"}'::jsonb));
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',cancelado,'titulo','Cancelamento 07','publico',true,
        'alvos',jsonb_build_array(piloto.id),'latencia','{"quantidade":4,"unidade":"minutos"}'::jsonb,
        'ajustes','{"imediato":{"FV":-1}}'::jsonb));
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',antecipado,'titulo','Antecipação 07','publico',true,
        'alvos',jsonb_build_array(piloto.id),'latencia','{"quantidade":1,"unidade":"horas"}'::jsonb,
        'ajustes','{"imediato":{"FV":-1}}'::jsonb));
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',protegido,'titulo','Proteção tardia 07','publico',true,
        'alvos',jsonb_build_array(prova.id),'latencia','{"quantidade":5,"unidade":"minutos"}'::jsonb,
        'etiquetas',jsonb_build_array('imobilizacao'),'restricoes','{"movimento":true}'::jsonb));
    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    estado:=public.estado_da_mesa(sala.id);
    assert not exists(select from jsonb_array_elements(estado->'efeitos') t where t->>'id'=oculto::text);
    begin
        perform pg_temp.avancar_07(sala.id,1,'horas');
        raise exception 'Avanço do convidado aceito.';
    exception when raise_exception then if sqlerrm not like '%reservada ao mestre%' then raise; end if; end;
    begin
        perform public.rpg9_operar(sala.id,'antecipar_pendente',contexto||jsonb_build_object('id',antecipado));
        raise exception 'Antecipação do convidado aceita.';
    exception when raise_exception then if sqlerrm not like '%reservada ao mestre%' then raise; end if; end;
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform public.rpg9_operar(sala.id,'cancelar_pendente',contexto||jsonb_build_object('id',cancelado));
    perform public.rpg9_operar(sala.id,'cancelar_pendente',contexto||jsonb_build_object('id',cancelado));
    perform public.rpg9_operar(sala.id,'antecipar_pendente',contexto||jsonb_build_object('id',antecipado));
    perform public.rpg9_operar(sala.id,'antecipar_pendente',contexto||jsonb_build_object('id',antecipado));
    assert (select (f.forcas#>>'{FV,atual}')::integer=reserva-4 from rpg9.fichas f where f.id=piloto.id);
    assert (select t.ativado and t.instantaneo from rpg9.efeitos t where t.id=antecipado);

    -- Recarga e efeito de uma hora. O salto cruza outro efeito inteiro e preserva a ordem.
    minuta:=rpg9.minuto_da_mesa(sala.id);
    acao:=pg_temp.usar_07(sala.id,piloto.id,ampola);
    perform pg_temp.resolver_07(sala.id,acao,piloto.id);
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',salto,'titulo','Salto de relógio 07','publico',true,
        'alvos',jsonb_build_array(piloto.id),'latencia','{"quantidade":15,"unidade":"minutos"}'::jsonb,
        'duracao',20,'duracao_unidade','minutos','ajustes','{"imediato":{"FV":-1},"modificador":{"D":-2}}'::jsonb));
    begin
        perform pg_temp.usar_07(sala.id,piloto.id,ampola);
        raise exception 'Recarga horária não cobrada.';
    exception when raise_exception then if sqlerrm not like '%Recarga em %' then raise; end if; end;
    perform pg_temp.avancar_07(sala.id,1,'horas');
    assert (public.estado_da_mesa(sala.id)->>'minuto_narrativo')::bigint=minuta+60;
    assert (select t.ativado and t.expira_minuto=minuta+35 and not rpg9.efeito_ativo(t,turno_inicial+5)
        from rpg9.efeitos t where t.id=salto);
    assert (select t.fim_manual and not t.ativado from rpg9.efeitos t where t.id in (cancelado,protegido) group by t.fim_manual,t.ativado having count(*)=2);
    assert (select (f.forcas#>>'{FV,atual}')::integer=reserva-5 from rpg9.fichas f where f.id=piloto.id);
    assert not exists(select from rpg9.recargas_narrativas r where r.sala_id=sala.id and r.carta_id=ampola);
    assert (select count(*)=1 from public.eventos x where x.sala=sala.id::text and x.conteudo like 'Duração cumprida · Salto de relógio 07%');
    begin
        perform public.rpg9_operar(sala.id,'avancar_relogio',contexto||jsonb_build_object('minuto',minuta,'quantidade',1,'unidade','horas'));
        raise exception 'Repetição do avanço aceita.';
    exception when raise_exception then if sqlerrm not like '%relógio já mudou%' then raise; end if; end;

    -- Convidado existente: pode tratar pessoas distintas, sem trocar o alvo na confirmação.
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',convidado.id,'carta_id',socorros,'movimento','preparar'));
    update rpg9.vinculos v set pronta_turno=f.passo from rpg9.fichas f where f.id=convidado.id and v.ficha_id=f.id and v.carta_id=socorros;
    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    primeira:=pg_temp.usar_07(sala.id,convidado.id,socorros,piloto.id);
    pa_inicial:=(select f.pa from rpg9.fichas f where f.id=convidado.id);
    begin
        perform pg_temp.usar_07(sala.id,convidado.id,socorros,piloto.id);
        raise exception 'Dois usos para a mesma pessoa no dia.';
    exception when raise_exception then if sqlerrm not like '%já foi usada para esta pessoa%' then raise; end if; end;
    assert (select f.pa=pa_inicial from rpg9.fichas f where f.id=convidado.id);
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    begin
        perform pg_temp.usar_07(sala.id,piloto.id,socorros,piloto.id);
        raise exception 'Outro curador contornou o limite do paciente.';
    exception when raise_exception then if sqlerrm not like '%já foi usada para esta pessoa%' then raise; end if; end;
    begin
        perform pg_temp.resolver_07(sala.id,primeira,outro.id);
        raise exception 'Troca da pessoa atendida aceita.';
    exception when raise_exception then if sqlerrm not like '%pessoa escolhida%' then raise; end if; end;
    perform pg_temp.resolver_07(sala.id,primeira,piloto.id);
    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    acao:=pg_temp.usar_07(sala.id,convidado.id,socorros,outro.id);
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform pg_temp.resolver_07(sala.id,acao,outro.id);
    perform pg_temp.avancar_07(sala.id,1,'dias');
    assert not exists(select from rpg9.recargas_narrativas r where r.sala_id=sala.id and r.carta_id=socorros);
    acao:=pg_temp.usar_07(sala.id,piloto.id,socorros,piloto.id);
    perform pg_temp.resolver_07(sala.id,acao,piloto.id);

    -- Ataque protegido: cálculo e Estrutura resolvidos na confirmação, dano e efeito do gatilho depois.
    perform public.rpg9_operar(sala.id,'modo_turnos',jsonb_build_object('turno',turno_inicial+5,'antes',true,'ativo',false));
    carta_teste:=(public.rpg9_operar(sala.id,'carta',jsonb_build_object(
        'nome','Prova de dano retardado 07','texto','Prova de dano e gatilho por minuto.','tipo','Magia','pa',1,'faixas',array[4,4,4],
        'uso','{"custo":{"FM":1},"consequencia":{"reserva_dano":"FV","etiquetas_dano":["gelo"],
            "publico":true,"latencia":{"quantidade":2,"unidade":"minutos"}},
            "gatilhos":[{"evento":"usar","alvo":"portador","efeito":{"titulo":"Estalo 07","publico":true,
            "latencia":{"quantidade":1,"unidade":"minutos"},"ajustes":{"imediato":{"FE":-1}}}}]}'::jsonb,
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',piloto.id,'estado','disponivel'))))->>'id')::uuid;
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',piloto.id,'carta_id',carta_teste,'movimento','preparar'));
    update rpg9.vinculos v set estrutura_atual=2 where v.ficha_id=prova.id and v.carta_id=placa;
    reserva:=(select (f.forcas#>>'{FV,atual}')::integer from rpg9.fichas f where f.id=prova.id);
    pa_inicial:=(select (f.forcas#>>'{FM,atual}')::integer from rpg9.fichas f where f.id=piloto.id);
    acao:=pg_temp.usar_07(sala.id,piloto.id,carta_teste,null,true);
    select t.id into strict gatilho from rpg9.efeitos t where t.sala_id=sala.id and t.titulo='Estalo 07';
    assert (select rpg9.pendente(t) from rpg9.efeitos t where t.id=gatilho);
    for avanco in 1..2 loop
        perform public.rpg9_operar(sala.id,'resolver_acao',jsonb_build_object('id',acao,'decisao','aplicar',
            'alvos',jsonb_build_array(prova.id),'protecao',placa));
    end loop;
    assert (select v.estrutura_atual=0 from rpg9.vinculos v where v.carta_id=placa and v.ficha_id=prova.id);
    assert (select (f.forcas#>>'{FV,atual}')::integer=reserva from rpg9.fichas f where f.id=prova.id);
    perform pg_temp.avancar_07(sala.id,1,'minutos');
    assert (select t.ativado from rpg9.efeitos t where t.id=gatilho);
    assert (select (f.forcas#>>'{FV,atual}')::integer=reserva from rpg9.fichas f where f.id=prova.id);
    perform pg_temp.avancar_07(sala.id,1,'minutos');
    assert (select (f.forcas#>>'{FV,atual}')::integer=reserva-4 from rpg9.fichas f where f.id=prova.id);
    assert (select (f.forcas#>>'{FM,atual}')::integer=pa_inicial-1 from rpg9.fichas f where f.id=piloto.id);

    -- A resistência partida de uma carta rege o agendamento. O calendário não substitui o teste.
    carta_teste:=(public.rpg9_operar(sala.id,'carta',jsonb_build_object(
        'nome','Prova de resistência retardada 07','texto','Prova de resistência com desfecho retardado.','tipo','Magia','pa',1,
        'uso','{"consequencia":{"titulo":"Resistência retardada 07","publico":true,
            "resistencia":{"atributo":"V","nd":9999,"etiquetas":["gelo"]},
            "latencia":{"quantidade":1,"unidade":"minutos"},"ajustes":{"imediato":{"FV":-1}}}}'::jsonb,
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',piloto.id,'estado','disponivel'))))->>'id')::uuid;
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',piloto.id,'carta_id',carta_teste,'movimento','preparar'));
    acao:=pg_temp.usar_07(sala.id,piloto.id,carta_teste);
    perform pg_temp.resolver_07(sala.id,acao,prova.id);
    select t.id into strict resistencia from rpg9.testes_direcionados t where t.lote=acao;
    assert not exists(select from rpg9.efeitos t where t.id=resistencia);
    perform public.rpg9_operar(sala.id,'rolar_teste_direcionado',contexto||jsonb_build_object('id',resistencia));
    assert (select (t.resultado->>'ajuste_resistencia_tipo')::integer=3 and t.resultado->>'sucesso'='false'
        from rpg9.testes_direcionados t where t.id=resistencia);
    assert (select rpg9.pendente(t) from rpg9.efeitos t where t.id=resistencia);
    perform pg_temp.avancar_07(sala.id,1,'minutos');
    assert (select (f.forcas#>>'{FV,atual}')::integer=reserva-5 from rpg9.fichas f where f.id=prova.id);

    -- A remoção da Etapa 05 pode chegar antes da ativação, sem aplicar a condição.
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',evasao,'titulo','Remoção prévia 07',
        'alvos',jsonb_build_array(prova.id),'restricoes','{"tipo_condicao":"previa","movimento":true}'::jsonb,
        'latencia','{"quantidade":1,"unidade":"minutos"}'::jsonb));
    carta_teste:=(public.rpg9_operar(sala.id,'carta',jsonb_build_object('nome','Remoção de prova 07','texto','Remova uma condição prévia.','tipo','Técnica','pa',1,
        'uso','{"consequencia":{"independentes":[{"alvo":"atingidos","efeito":{"titulo":"Desarmar","remover_condicao":"previa"}}]}}'::jsonb,
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',piloto.id,'estado','disponivel'))))->>'id')::uuid;
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',piloto.id,'carta_id',carta_teste,'movimento','preparar'));
    acao:=pg_temp.usar_07(sala.id,piloto.id,carta_teste);
    perform pg_temp.resolver_07(sala.id,acao,prova.id);
    assert (select t.fim_manual and not t.ativado from rpg9.efeitos t where t.id=evasao);

    -- Relógio compartilhado, mas comandos e agenda de cada cena ficam no contexto de origem.
    cena:=(public.rpg9_operar(sala.id,'criar_cena',jsonb_build_object('nome','Cena de verificação 07',
        'estado','aberta','fichas',jsonb_build_array(piloto.id)))->>'id')::uuid;
    perform public.rpg9_na_cena(sala.id,cena,'rpg9_operar',jsonb_build_object('p_acao','efeito','p_dados',jsonb_build_object(
        'id',cena_efeito,'titulo','Tempo de outra cena 07','publico',true,'alvos',jsonb_build_array(piloto.id),
        'latencia','{"quantidade":5,"unidade":"minutos"}'::jsonb,'duracao',1,'duracao_unidade','horas')));
    perform public.rpg9_na_cena(sala.id,cena,'rpg9_operar',jsonb_build_object('p_acao','efeito','p_dados',jsonb_build_object(
        'id',cena_cancelado,'titulo','Turno de outra cena 07','publico',true,'alvos',jsonb_build_array(piloto.id),
        'latencia','{"quantidade":1,"unidade":"turnos"}'::jsonb,'duracao',2)));
    assert not exists(select from jsonb_array_elements(public.estado_da_mesa(sala.id)->'efeitos') t where t->>'id'=cena_efeito::text);
    begin
        perform public.rpg9_operar(sala.id,'antecipar_pendente',contexto||jsonb_build_object('id',cena_efeito));
        raise exception 'Antecipação em outra cena aceita.';
    exception when raise_exception then if sqlerrm not like '%pendente desta cena%' then raise; end if; end;
    perform pg_temp.avancar_07(sala.id,5,'minutos');
    assert (select t.ativado and t.expira_minuto=rpg9.minuto_da_mesa(sala.id)+60 from rpg9.efeitos t where t.id=cena_efeito);
    assert (select rpg9.pendente(t) from rpg9.efeitos t where t.id=cena_cancelado);
    assert exists(select from public.eventos x where x.sessao_rpg9_id=cena and x.conteudo like 'Efeito ativado · Tempo de outra cena 07%');
    perform public.rpg9_operar(sala.id,'editar_cena',jsonb_build_object('id',cena,'revisao',(select c.revisao from rpg9.cenas c where c.id=cena),
        'nome','Cena de verificação 07','estado','encerrada','fichas',jsonb_build_array(piloto.id)));
    assert (select t.fim_manual and not t.ativado from rpg9.efeitos t where t.id=cena_cancelado);
end $teste$;

select 'Etapa 07: turnos, relógio, confirmação, proteção, sigilo e recargas verificados' resultado;
rollback;
