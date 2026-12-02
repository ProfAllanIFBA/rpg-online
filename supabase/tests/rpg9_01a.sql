-- Run in the provisioned lab as project administrator. No fixture, roll or message survives rollback.
begin;
create function pg_temp.recusar(sala uuid, acao text, dados jsonb, mensagem text)
returns void language plpgsql as $$
begin
    begin
        perform public.rpg9_operar(sala, acao, dados);
    exception when raise_exception then
        if position(mensagem in sqlerrm)>0 then return; end if;
        raise;
    end;
    raise exception 'Era esperada a recusa de %: %',acao,mensagem;
end $$;

do $teste$
declare
    sala public.salas;
    piloto rpg9.fichas; reserva rpg9.fichas; alvo rpg9.fichas; ficha rpg9.fichas;
    jogador uuid := gen_random_uuid();
    h rpg9.cartas; vinculos jsonb; ataque jsonb; acao rpg9.acoes_cartas; estado jsonb;
    ficha_criada uuid; id_custo uuid; movimento text; fv integer; comum uuid; sessao uuid; turno int;
begin
    select * into strict sala from public.salas where nome='Laboratório 01-A · Guerreiro piloto' and modo='rpg9';
    select * into strict piloto from rpg9.fichas where sala_id=sala.id and nome='Guerreiro piloto';
    select * into strict reserva from rpg9.fichas where sala_id=sala.id and nome='Guerreiro reserva';
    select * into strict alvo from rpg9.fichas where sala_id=sala.id and nome='Alvo de treino';
    select * into strict h from rpg9.cartas where sala_id=sala.id and origem_estrutural=piloto.arquetipo_id and nome='Golpe treinado';
    select m.turno,m.sessao_ativa_id into turno,sessao from rpg9.mesa_da_cena(sala.id) m;
    insert into auth.users(id) values (jogador);
    insert into public.participantes(sala_id,usuario_id,nome) values(sala.id,jogador,'Jogador de validação 01-A');
    perform set_config('request.jwt.claim.sub',jogador::text,true);
    estado := public.estado_da_mesa(sala.id);
    assert estado->'estruturas'='[]', 'Modelo privado sem atribuição';
    ficha_criada := (public.rpg9_operar(sala.id,'ficha',jsonb_build_object('tipo','jogador','nome','Teste 01-A','nivel',1,'atributos',piloto.atributos))->>'id')::uuid;
    select * into strict ficha from rpg9.fichas where rpg9.fichas.id=ficha_criada;
    vinculos := jsonb_build_object('ficha_id',ficha.id,'raca_id',piloto.raca_id,'arquetipo_id',piloto.arquetipo_id,'revisao',ficha.revisao);
    perform pg_temp.recusar(sala.id,'vinculo_estrutural',vinculos,'reservada ao mestre');
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform public.rpg9_operar(sala.id,'vinculo_estrutural',vinculos);
    perform pg_temp.recusar(sala.id,'vinculo_estrutural',vinculos,'ficha mudou');
    perform public.rpg9_operar(sala.id,'vinculo_estrutural',vinculos||jsonb_build_object('revisao',ficha.revisao+1));
    foreach movimento in array array['preparar','guardar','descartar','transferir','receber'] loop
        perform pg_temp.recusar(sala.id,'vinculo',jsonb_build_object('ficha_id',ficha.id,'carta_id',h.id,'movimento',movimento,'destino',alvo.id),'indisponível');
        perform pg_temp.recusar(sala.id,'vinculo',jsonb_build_object('ficha_id',ficha.id,'carta_id',piloto.arquetipo_id,'movimento',movimento),'indisponível');
    end loop;
    perform rpg9.sortear_do_monte(sala.id);
    perform set_config('request.jwt.claim.sub',jogador::text,true);
    estado := public.estado_da_mesa(sala.id);
    assert jsonb_array_length(estado->'estruturas')=2 and jsonb_array_length(estado->'fichas')=1;
    assert (estado#>>'{fichas,0,ajustes_ativos,D,delta}')::int=1 and (estado#>>'{fichas,0,atributos,D}')::int=0;
    assert estado#>'{fichas,0,mao}'='[]' and estado#>'{fichas,0,monte}'='[]' and estado#>'{fichas,0,descarte}'='[]';
    assert (estado#>>'{fichas,0,custo_mao}')::int=0 and not exists(select from jsonb_array_elements(estado->'cartas') c where c->>'id'=h.id::text);
    perform public.rpg9_operar(sala.id,'confirmar_formacao',jsonb_build_object('id',ficha.id,'revisao',estado#>'{fichas,0,revisao}'));
    select * into strict ficha from rpg9.fichas f where f.id=ficha.id;
    ataque := jsonb_build_object('ficha_id',ficha.id,'revisao',ficha.revisao,'sessao_id',sessao,'turno',turno,
        'acoes',jsonb_build_array(jsonb_build_object('id',h.id,'revisao',h.revisao,'rolar',true,'alvo_id',alvo.id,'atributo_defesa','A')));
    perform pg_temp.recusar(sala.id,'usar_cartas',ataque||jsonb_build_object('ficha_id',piloto.id),'Ficha indisponível');
    perform pg_temp.recusar(sala.id,'usar_cartas',ataque#-'{acoes,0,alvo_id}','Escolha um alvo');
    perform pg_temp.recusar(sala.id,'usar_cartas',jsonb_set(ataque,'{acoes,0,bonus}','9'),'modificadores indicados');
    update public.salas set turno_usuario=sala.mestre_id where public.salas.id=sala.id;
    perform pg_temp.recusar(sala.id,'usar_cartas',ataque,'Aguarde o mestre');
    update public.salas set turno_usuario=null where public.salas.id=sala.id;
    perform public.rpg9_operar(sala.id,'usar_cartas',ataque);
    perform pg_temp.recusar(sala.id,'usar_cartas',ataque,'ficha mudou');
    perform pg_temp.recusar(sala.id,'usar_cartas',ataque||jsonb_build_object('revisao',ficha.revisao+1),'PA insuficiente');
    select * into strict acao from rpg9.acoes_cartas a where a.ficha_id=ficha.id and a.carta_id=h.id;
    assert acao.custo->>'PA'='1' and acao.alvejado_id=alvo.id and (acao.dados->>'potencia')::int between 1 and 3;
    assert (acao.dados->>'faces_dado')::int=rpg9.dado_faces() and (acao.dados->>'acerto')::int=(acao.dados->>'d10_acerto')::int+2;
    assert (select pa=1 from rpg9.fichas f where f.id=ficha.id);
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    -- The master may accept a hit to exercise the actual damage path deterministically.
    perform public.rpg9_operar(sala.id,'responder_ataque',jsonb_build_object('id',acao.id,'resposta','assumir','sessao_id',sessao));
    perform public.rpg9_operar(sala.id,'resolver_acao',jsonb_build_object('id',acao.id,'decisao','aplicar','alvos',jsonb_build_array(alvo.id)));
    perform public.rpg9_operar(sala.id,'resolver_acao',jsonb_build_object('id',acao.id,'decisao','aplicar','alvos',jsonb_build_array(alvo.id)));
    select (f.forcas#>>'{FV,atual}')::int into fv from rpg9.fichas f where f.id=alvo.id;
    assert fv=(alvo.forcas#>>'{FV,atual}')::int-(acao.dados->>'potencia')::int;
    perform public.rpg9_operar(sala.id,'usar_cartas',ataque||jsonb_build_object('ficha_id',reserva.id,'revisao',reserva.revisao));
    select * into strict acao from rpg9.acoes_cartas a where a.ficha_id=reserva.id and a.carta_id=h.id order by a.criada_em desc limit 1;
    perform public.rpg9_operar(sala.id,'responder_ataque',jsonb_build_object('id',acao.id,'resposta','rolar','sessao_id',sessao));
    assert (select defesa->>'atributo'='A' and (defesa->>'dado')::int between 1 and rpg9.dado_faces() from rpg9.acoes_cartas a where a.id=acao.id);
    assert (select pa=piloto.pa from rpg9.fichas f where f.id=piloto.id);
    perform public.rpg9_operar(sala.id,'modo_turnos',jsonb_build_object('turno',turno,'antes',true,'ativo',false));
    select * into strict ficha from rpg9.fichas f where f.id=ficha.id;
    perform public.rpg9_operar(sala.id,'usar_cartas',ataque||jsonb_build_object('revisao',ficha.revisao,'turnos_ativos',false));
    assert (select pa=ficha.pa from rpg9.fichas f where f.id=ficha.id);
    perform public.rpg9_operar(sala.id,'vinculo_estrutural',vinculos||jsonb_build_object('revisao',ficha.revisao+1,'arquetipo_id',null));
    assert (select delta=0 from rpg9.ajuste_por_efeitos(sala.id,ficha.id,'D'));
    assert (select delta=1 from rpg9.ajuste_por_efeitos(sala.id,reserva.id,'D'));
    perform pg_temp.recusar(sala.id,'usar_cartas',ataque||jsonb_build_object('revisao',ficha.revisao+2),'Selecione ações disponíveis');
    -- Custom active ability with a reserve cost; the rejection must leave PA and FM intact.
    perform public.rpg9_operar(sala.id,'modo_turnos',jsonb_build_object('turno',turno,'antes',false,'ativo',true));
    id_custo := (public.rpg9_operar(sala.id,'estrutura',jsonb_build_object('estrutural','habilidade',
        'origem_estrutural',piloto.raca_id,'nome','Foco de teste','tipo','Técnica','texto','Concentre-se. Custa 1 PA e 2 FM.',
        'pa',1,'limite_uso','livre','uso','{"custo":{"FM":2}}'::jsonb))->>'id')::uuid;
    select * into strict ficha from rpg9.fichas f where f.id=ficha.id;
    ataque := jsonb_build_object('ficha_id',ficha.id,'revisao',ficha.revisao,'sessao_id',sessao,'turno',turno,
        'acoes',jsonb_build_array(jsonb_build_object('id',id_custo,'revisao',(select revisao from rpg9.cartas c where c.id=id_custo))));
    perform set_config('request.jwt.claim.sub',jogador::text,true);
    perform public.rpg9_operar(sala.id,'usar_cartas',ataque);
    assert (select (forcas#>>'{FM,atual}')::int=(ficha.forcas#>>'{FM,atual}')::int-2 and pa=ficha.pa-1 from rpg9.fichas f where f.id=ficha.id);
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform public.rpg9_operar(sala.id,'avancar',jsonb_build_object('turno',turno));
    select * into strict ficha from rpg9.fichas f where f.id=ficha.id;
    perform pg_temp.recusar(sala.id,'usar_cartas',ataque||jsonb_build_object('revisao',ficha.revisao,'turno',turno+1),'FM');
    assert (select pa=ficha.pa and forcas=ficha.forcas from rpg9.fichas f where f.id=ficha.id);
    select c.id into strict comum from rpg9.cartas c where c.sala_id=sala.id and c.nome='Espada de ronda';
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',piloto.id,'carta_id',comum,'movimento','preparar'));
    assert exists(select from rpg9.vinculos v where v.ficha_id=piloto.id and v.carta_id=comum and not v.no_monte);
end $teste$;
rollback;

begin;
do $$
declare
    dono uuid;
    modo text;
    sala uuid;
    resposta jsonb;
begin
    select a.dono into strict dono from rpg9.administracao a where a.dono is not null;
    perform set_config('request.jwt.claim.sub',dono::text,true);
    perform set_config('request.jwt.claims',jsonb_build_object('sub',dono,'role','authenticated','is_anonymous',false)::text,true);
    foreach modo in array array['generico','gurps'] loop
        sala := (public.mesa_criar_sala(modo,'Verificação reversível 01-A','Mestre de teste',null,gen_random_uuid())->>'id')::uuid;
        resposta := public.estado_da_mesa(sala);
        assert resposta->>'modo'=modo and not resposta ? 'estruturas';
        begin
            perform public.rpg9_operar(sala,'estrutura','{}');
            raise exception 'Falhou o isolamento de modo';
        exception when raise_exception then
            if position('indisponível nesta sala' in sqlerrm)=0 then raise; end if;
        end;
    end loop;
end $$;
rollback;
