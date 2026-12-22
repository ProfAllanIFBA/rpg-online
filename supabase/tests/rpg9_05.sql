-- Exercita as RPCs com o mestre e a conta convidada do Laboratório. Todos os ensaios são revertidos.
begin;
set local plpgsql.check_asserts=on;

create function pg_temp.pedido_recuperacao(sala uuid, ficha uuid, efeito uuid) returns jsonb
language sql as $$
    select jsonb_build_object('pedido',gen_random_uuid(),'ficha_id',ficha,'efeito_id',e.id,
        'revisao',e.revisao_condicao,'tentativas',rpg9.tentativas_de_escape(efeito,ficha),'turno',m.turno,'turnos_ativos',m.turnos_ativos,
        'cena_id',rpg9.cena_atual(),'sessao_id',rpg9.sessao_ativa(sala))
    from rpg9.efeitos e cross join rpg9.mesa_da_cena(sala) m where e.id=efeito
$$;

create function pg_temp.condicao(sala uuid, nome text, alvos uuid[], nd int, limite int,
    tipo text default 'imobilizacao', ajuda boolean default true, publico boolean default true) returns uuid
language plpgsql as $$
declare efeito uuid:=gen_random_uuid();
begin
    perform public.rpg9_operar(sala,'efeito',jsonb_build_object('id',efeito,'titulo',nome,'alvos',to_jsonb(alvos),
        'publico',publico,'restricoes',jsonb_build_object('movimento',true,'tipo_condicao',tipo,
            'escape',jsonb_build_object('atributo','F','nd',nd,'pa',1,'limite',limite))
            || case when ajuda then '{"ajuda_pa":1}'::jsonb else '{}'::jsonb end));
    return efeito;
end $$;

create function pg_temp.recusar(sala uuid, operacao text, dados jsonb, motivo text) returns void
language plpgsql as $$
begin
    perform public.rpg9_operar(sala,operacao,dados);
    raise exception 'O servidor aceitou a operação restrita %.',operacao;
exception when raise_exception then
    if position(motivo in sqlerrm)=0 then raise; end if;
end $$;

do $teste$
declare
    sala public.salas;
    npc uuid;
    ficha uuid;
    jogador uuid;
    carta uuid;
    sucesso uuid;
    falha uuid;
    ajuda uuid;
    sigilo uuid;
    compativel uuid;
    compativel_recente uuid;
    inaplicavel uuid;
    outro_bloqueio uuid:=gen_random_uuid();
    piloto uuid;
    acao uuid;
    dono uuid;
    modo_regressao text;
    sala_regressao uuid;
    pedido jsonb;
    resultado jsonb;
    estado jsonb;
    revisao int;
    antes bigint;
    pinos uuid[];
begin
    select * into strict sala from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    -- Esta suíte usa a mesa principal. O isolamento termina no ROLLBACK.
    update rpg9.cenas aberta set estado='encerrada' where aberta.sala_id=sala.id and aberta.estado='aberta';
    select id into strict npc from rpg9.fichas where sala_id=sala.id and nome='Personagem Etapa 05';
    select id,dono_id into strict ficha,jogador from rpg9.fichas where sala_id=sala.id and nome='Allan1';
    select id into strict carta from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab05-soltar';
    assert not has_table_privilege('authenticated','rpg9.recuperacoes_condicao','insert');
    assert not has_function_privilege('anon','rpg9.recuperar_condicao(public.salas,text,jsonb)','execute');

    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform public.rpg9_operar(sala.id,'vez','{"vez":null}');
    update public.salas set dado_modo='livre' where id=sala.id;
    update rpg9.mesas set turnos_ativos=true where sala_id=sala.id;
    update rpg9.fichas set pa=2,pa_turno=2,atuais=jsonb_set(atuais,'{F}','1'),
        forcas='{"FV":{"atual":3,"maximo":3},"FM":{"atual":3,"maximo":3},"FE":{"atual":3,"maximo":3}}'
        where id in (npc,ficha);
    pinos:=array(select p.ficha_id from rpg9.pinos p where p.sala_id=sala.id and p.visivel and p.ficha_id<>ficha);
    perform public.rpg9_alterar_cena(sala.id,'pinos',jsonb_build_object('fichas',array_append(pinos,ficha)));
    select e.id into piloto from rpg9.efeitos e where e.sala_id=sala.id and e.titulo='Imobilização' and not e.fim_manual order by e.numero limit 1;
    if piloto is not null then perform public.rpg9_operar(sala.id,'encerrar_efeito',jsonb_build_object('id',piloto)); end if;

    perform pg_temp.recusar(sala.id,'efeito',jsonb_build_object('titulo','Escape inválido','alvos',jsonb_build_array(npc),
        'restricoes','{"escape":{"atributo":"F","nd":0,"pa":1,"limite":2}}'::jsonb),'Configure atributo');
    sucesso:=pg_temp.condicao(sala.id,'Imobilização SQL sucesso',array[npc,ficha],1,2);
    falha:=pg_temp.condicao(sala.id,'Imobilização SQL falha',array[ficha],9999,1);
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',outro_bloqueio,'titulo','Bloqueio SQL',
        'alvos',jsonb_build_array(ficha),'restricoes','{"acoes":["teste"]}'::jsonb));
    pedido:=pg_temp.pedido_recuperacao(sala.id,npc,sucesso);
    perform set_config('request.jwt.claim.sub',jogador::text,true);
    perform pg_temp.recusar(sala.id,'escapar_condicao',pedido,'Ficha indisponível');
    perform pg_temp.recusar(sala.id,'escapar_condicao',pg_temp.pedido_recuperacao(sala.id,ficha,sucesso)
        ||jsonb_build_object('cena_id',gen_random_uuid()),'cena ou a sessão mudou');
    perform pg_temp.recusar(sala.id,'escapar_condicao',pg_temp.pedido_recuperacao(sala.id,ficha,sucesso),'Bloqueado por Bloqueio SQL');
    assert (select pa=2 from rpg9.fichas where id=ficha);

    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform public.rpg9_operar(sala.id,'encerrar_efeito',jsonb_build_object('id',outro_bloqueio));
    resultado:=public.rpg9_operar(sala.id,'escapar_condicao',pedido);
    assert resultado#>>'{evento,conteudo}' like '%Escape próprio%Sucesso, condição encerrada%';
    assert (select pa=1 from rpg9.fichas where id=npc);
    assert not exists(select from rpg9.bloqueios_condicao(sala.id,npc,'movimento') e where e.id=sucesso);
    assert exists(select from rpg9.bloqueios_condicao(sala.id,ficha,'movimento') e where e.id=sucesso);
    assert not (public.rpg9_operar(sala.id,'escapar_condicao',pedido) ? 'evento');
    assert rpg9.tentativas_de_escape(sucesso,npc)=1;
    assert (select pa=1 from rpg9.fichas where id=npc);

    perform set_config('request.jwt.claim.sub',jogador::text,true);
    pedido:=pg_temp.pedido_recuperacao(sala.id,ficha,falha);
    resultado:=public.rpg9_operar(sala.id,'escapar_condicao',pedido);
    assert resultado#>>'{evento,conteudo}' like '%Falha, condição mantida%';
    assert not (public.rpg9_operar(sala.id,'escapar_condicao',pedido) ? 'evento');
    assert (select count(*)=1 from public.eventos ev where ev.sala=sala.id::text and conteudo like '%Falha, condição mantida%' and conteudo like '%Imobilização SQL falha%');
    assert (select pa=1 from rpg9.fichas where id=ficha);
    assert rpg9.tentativas_de_escape(falha,ficha)=1;
    perform pg_temp.recusar(sala.id,'escapar_condicao',pg_temp.pedido_recuperacao(sala.id,ficha,falha),'Limite de tentativas atingido');
    assert (select pa=1 from rpg9.fichas where id=ficha);
    estado:=public.rpg9_estado(sala.id);
    assert exists(select from jsonb_array_elements(estado->'fichas') f
        where f->>'id'=ficha::text and f->'escapes_ativos' @> jsonb_build_array(jsonb_build_object('id',falha,'tentativas',1)));
    resultado:=public.rpg9_operar(sala.id,'escapar_condicao',pg_temp.pedido_recuperacao(sala.id,ficha,sucesso));
    assert resultado#>>'{evento,conteudo}' like '%Sucesso, condição encerrada%';
    assert exists(select from rpg9.bloqueios_condicao(sala.id,ficha,'movimento') e where e.id=falha);
    assert (select pa=0 from rpg9.fichas where id=ficha);

    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    ajuda:=pg_temp.condicao(sala.id,'Imobilização SQL ajuda',array[npc],1,2);
    compativel:=pg_temp.condicao(sala.id,'Imobilização SQL carta antiga',array[npc],1,2);
    compativel_recente:=pg_temp.condicao(sala.id,'Imobilização SQL carta recente',array[npc],1,2);
    inaplicavel:=pg_temp.condicao(sala.id,'Condição incompatível SQL',array[npc,ficha],1,2,'outra',false);
    sigilo:=pg_temp.condicao(sala.id,'Condição sigilosa SQL',array[npc],1,2,'outra',true,false);
    perform set_config('request.jwt.claim.sub',jogador::text,true);
    pedido:=pg_temp.pedido_recuperacao(sala.id,ficha,inaplicavel);
    perform pg_temp.recusar(sala.id,'escapar_condicao',pedido,'PA insuficiente');
    assert rpg9.tentativas_de_escape(inaplicavel,ficha)=0;
    perform pg_temp.recusar(sala.id,'escapar_condicao',pedido||'{"tentativas":1}'::jsonb,'As tentativas mudaram');
    perform pg_temp.recusar(sala.id,'ajudar_condicao',pedido||jsonb_build_object('alvo_id',npc),'não permite ajuda');
    perform pg_temp.recusar(sala.id,'ajudar_condicao',pg_temp.pedido_recuperacao(sala.id,ficha,sigilo)
        ||jsonb_build_object('alvo_id',npc),'não permite ajuda');
    pedido:=pg_temp.pedido_recuperacao(sala.id,ficha,ajuda)||jsonb_build_object('alvo_id',npc);
    perform pg_temp.recusar(sala.id,'ajudar_condicao',pedido,'PA insuficiente');
    assert (select pa=0 from rpg9.fichas where id=ficha);
    update rpg9.fichas set pa=2 where id=ficha;
    resultado:=public.rpg9_operar(sala.id,'ajudar_condicao',pedido);
    assert resultado#>>'{evento,conteudo}' like '%Ajuda de aliado%Allan1 encerrou Imobilização SQL ajuda%';
    assert not (public.rpg9_operar(sala.id,'ajudar_condicao',pedido) ? 'evento');
    assert (select pa=1 from rpg9.fichas where id=ficha);
    assert not exists(select from rpg9.efeitos_ativos_da_ficha(sala.id,npc) e where e.id=ajuda);

    perform public.rpg9_operar(sala.id,'usar_cartas',(select jsonb_build_object('ficha_id',ficha,'revisao',f.revisao,
        'turno',m.turno,'sessao_id',m.sessao_ativa_id,'acoes',jsonb_build_array(jsonb_build_object('id',carta,'revisao',c.revisao,'rolar',false)))
        from rpg9.fichas f join rpg9.cartas c on c.id=carta cross join rpg9.mesa_da_cena(sala.id) m where f.id=ficha));
    select id into strict acao from rpg9.acoes_cartas
    where sala_id=sala.id and ficha_id=ficha and carta_id=carta and situacao='pendente';
    assert (select pa=0 from rpg9.fichas where id=ficha);
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    pedido:=jsonb_build_object('id',acao,'decisao','aplicar','alvos',jsonb_build_array(npc));
    perform public.rpg9_operar(sala.id,'resolver_acao',pedido);
    perform public.rpg9_operar(sala.id,'resolver_acao',pedido);
    assert not exists(select from rpg9.efeitos_ativos_da_ficha(sala.id,npc) e where e.id=compativel);
    assert exists(select from rpg9.efeitos_ativos_da_ficha(sala.id,npc) e where e.id=compativel_recente);
    assert exists(select from rpg9.efeitos_ativos_da_ficha(sala.id,npc) e where e.id=inaplicavel);
    assert (select count(*)=1 from public.eventos ev where ev.sala=sala.id::text and conteudo like 'Soltar amarras%Encerrou Imobilização SQL carta antiga%');

    select revisao_condicao into strict revisao from rpg9.efeitos where id=inaplicavel;
    perform public.rpg9_operar(sala.id,'editar_condicao',jsonb_build_object('id',inaplicavel,'revisao',revisao,
        'alvos',jsonb_build_array(npc,ficha),'recuperacao_condicao','{"escape":{"atributo":"F","nd":5,"pa":1,"limite":3},"tipo_condicao":"outra"}'::jsonb));
    assert (select restricoes#>>'{escape,nd}'='5' and restricoes->'movimento'='true' from rpg9.efeitos where id=inaplicavel);
    select count(*) into antes from public.eventos ev where ev.sala=sala.id::text and conteudo like 'O mestre encerrou%';
    perform public.rpg9_operar(sala.id,'encerrar_efeito',jsonb_build_object('id',inaplicavel));
    perform public.rpg9_operar(sala.id,'encerrar_efeito',jsonb_build_object('id',inaplicavel));
    assert not exists(select from rpg9.efeitos_ativos_da_ficha(sala.id,npc) e where e.id=inaplicavel);
    assert not exists(select from rpg9.efeitos_ativos_da_ficha(sala.id,ficha) e where e.id=inaplicavel);
    assert (select count(*)=antes+1 from public.eventos ev where ev.sala=sala.id::text and conteudo like 'O mestre encerrou%');

    update rpg9.mesas set turnos_ativos=false where sala_id=sala.id;
    update rpg9.fichas set pa=0 where id=npc;
    resultado:=public.rpg9_operar(sala.id,'escapar_condicao',pg_temp.pedido_recuperacao(sala.id,npc,compativel_recente));
    assert resultado#>>'{evento,conteudo}' like '%Sucesso, condição encerrada%0 PA';
    assert (select pa=0 from rpg9.fichas where id=npc);
    resultado:=public.rpg9_operar(sala.id,'rolar','{}');
    assert resultado#>>'{evento,conteudo}' like '%d20%';

    select a.dono into strict dono from rpg9.administracao a where a.dono is not null;
    perform set_config('request.jwt.claim.sub',dono::text,true);
    perform set_config('request.jwt.claims',jsonb_build_object('sub',dono,'role','authenticated','is_anonymous',false)::text,true);
    foreach modo_regressao in array array['generico','gurps'] loop
        sala_regressao:=(public.mesa_criar_sala(modo_regressao,'Verificação reversível 05','Mestre de teste',null,gen_random_uuid())->>'id')::uuid;
        assert public.estado_da_mesa(sala_regressao)->>'modo'=modo_regressao;
        perform pg_temp.recusar(sala_regressao,'escapar_condicao',pedido,'Operação indisponível');
        perform pg_temp.recusar(sala_regressao,'ajudar_condicao',pedido,'Operação indisponível');
    end loop;
end $teste$;

-- Ensaios reversíveis na sala padrão com os personagens já cadastrados.
do $teste$
declare
    sala public.salas;
    ajudante rpg9.fichas;
    alvo uuid;
    outro uuid;
    efeito uuid;
    pedido jsonb;
    resultado jsonb;
    pinos uuid[];
    turno integer;
begin
    select * into strict sala from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    select * into strict ajudante from rpg9.fichas where sala_id=sala.id and nome='Allan1';
    select id into strict alvo from rpg9.fichas where sala_id=sala.id and nome='Personagem Etapa 05';
    select id into strict outro from rpg9.fichas where sala_id=sala.id and nome='Personagem Etapa 04';
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    update public.salas set dado_modo='livre' where id=sala.id;
    update rpg9.mesas set turnos_ativos=true where sala_id=sala.id;
    perform public.rpg9_operar(sala.id,'vez','{"vez":null}');
    update rpg9.efeitos set fim_manual=true where sala_id=sala.id and carta_id is null;
    update rpg9.fichas set pa=4,pa_turno=4,atuais=atuais||'{"C":1,"I":40}'::jsonb,
        forcas='{"FV":{"atual":3,"maximo":3},"FM":{"atual":3,"maximo":3},"FE":{"atual":3,"maximo":3}}'
        where id=ajudante.id;
    pinos:=array(select p.ficha_id from rpg9.pinos p where p.sala_id=sala.id and p.visivel
        union select unnest(array[ajudante.id,alvo,outro]));
    perform public.rpg9_alterar_cena(sala.id,'pinos',jsonb_build_object('fichas',pinos));

    efeito:=gen_random_uuid();
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',efeito,'titulo','Paralisia SQL',
        'alvos',jsonb_build_array(alvo,outro),'publico',true,'restricoes',
        '{"movimento":true,"escape":{"atributo":"V","nd":1,"pa":0,"limite":1},"ajuda_pa":1,"ajuda_teste":{"atributo":"C","nd":9999},"ajuda_turnos":2}'::jsonb));
    perform set_config('request.jwt.claim.sub',ajudante.dono_id::text,true);
    pedido:=pg_temp.pedido_recuperacao(sala.id,ajudante.id,efeito)||jsonb_build_object('alvo_id',alvo);
    resultado:=public.rpg9_operar(sala.id,'ajudar_condicao',pedido);
    assert resultado#>>'{evento,conteudo}' like '%Ajuda de aliado · Allan1 tentou ajudar Personagem Etapa 05%d20%C atual%ND 9999%Falha, condição mantida%';
    assert (select pa=3 from rpg9.fichas where id=ajudante.id);
    assert not (public.rpg9_operar(sala.id,'ajudar_condicao',pedido) ? 'evento');
    assert (select not recuperacao_agendada from rpg9.efeitos_alvos where efeito_id=efeito and ficha_id=alvo);
    assert rpg9.tentativas_de_escape(efeito,alvo)=0;

    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform pg_temp.recusar(sala.id,'editar_condicao',jsonb_build_object('id',efeito,'revisao',1,
        'alvos',jsonb_build_array(alvo,outro),'recuperacao_condicao','{"ajuda_pa":1,"ajuda_teste":{"atributo":"I"}}'::jsonb),
        'Configure o atributo e a ND');
    perform public.rpg9_operar(sala.id,'editar_condicao',jsonb_build_object('id',efeito,'revisao',1,
        'alvos',jsonb_build_array(alvo,outro),'recuperacao_condicao',
        '{"escape":{"atributo":"V","nd":1,"pa":0,"limite":1},"ajuda_pa":1,"ajuda_teste":{"atributo":"I"},"ajuda_turnos":2}'::jsonb));
    perform set_config('request.jwt.claim.sub',ajudante.dono_id::text,true);
    pedido:=pg_temp.pedido_recuperacao(sala.id,ajudante.id,efeito)||jsonb_build_object('alvo_id',alvo);
    resultado:=public.rpg9_operar(sala.id,'ajudar_condicao',pedido);
    assert resultado#>>'{evento,conteudo}' like '%d20%I atual%ND 1 · Sucesso, recuperação em 2 turno(s)%';
    assert not (public.rpg9_operar(sala.id,'ajudar_condicao',pedido) ? 'evento');
    perform pg_temp.recusar(sala.id,'ajudar_condicao',pedido||jsonb_build_object('pedido',gen_random_uuid()),'já está agendada');
    assert (select pa=2 from rpg9.fichas where id=ajudante.id);
    assert (select recuperacao_agendada from rpg9.efeitos_alvos where efeito_id=efeito and ficha_id=alvo);
    assert (select expira_passo is null from rpg9.efeitos_alvos where efeito_id=efeito and ficha_id=outro);
    assert exists(select from rpg9.bloqueios_condicao(sala.id,alvo,'movimento') e where e.id=efeito);

    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    turno:=(rpg9.mesa_da_cena(sala.id)).turno;
    perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',turno));
    assert exists(select from rpg9.bloqueios_condicao(sala.id,alvo,'movimento') e where e.id=efeito);
    perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',turno+1));
    assert not exists(select from rpg9.bloqueios_condicao(sala.id,alvo,'movimento') e where e.id=efeito);
    assert exists(select from rpg9.bloqueios_condicao(sala.id,outro,'movimento') e where e.id=efeito);

    -- Paralisia com duração própria funciona mesmo quando a ajuda está desativada.
    efeito:=gen_random_uuid();
    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('id',efeito,'titulo','Paralisia breve SQL',
        'alvos',jsonb_build_array(alvo),'duracao',1,'restricoes','{"movimento":true}'::jsonb));
    assert exists(select from rpg9.bloqueios_condicao(sala.id,alvo,'movimento') e where e.id=efeito);
    perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',turno+2));
    assert not exists(select from rpg9.bloqueios_condicao(sala.id,alvo,'movimento') e where e.id=efeito);
end $teste$;

select 'Etapa 05 validada' resultado;
rollback;
