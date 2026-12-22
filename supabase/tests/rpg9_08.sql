-- Executar no Laboratório após cadastrar o piloto. Os estados e mensagens do teste são revertidos.
begin;
set local plpgsql.check_asserts=on;

create function pg_temp.trabalho_08(ficha uuid, receita uuid, alvo uuid default null)
returns jsonb language sql as $$
    select jsonb_build_object('id',gen_random_uuid(),'ficha_id',f.id,'ficha_revisao',f.revisao,
       'receita_id',r.id,'receita_revisao',r.revisao,'equipamento_id',alvo,
       'cena_id',rpg9.cena_atual(),'sessao_id',rpg9.sessao_ativa(f.sala_id))
    from rpg9.fichas f cross join rpg9.receitas r where f.id=ficha and r.id=receita
$$;

create function pg_temp.uso_08(ficha uuid, carta uuid)
returns jsonb language sql as $$
    select jsonb_build_object('ficha_id',f.id,'revisao',f.revisao,'cena_id',rpg9.cena_atual(),
        'sessao_id',rpg9.sessao_ativa(f.sala_id),'turno',(rpg9.mesa_da_cena(f.sala_id)).turno,
        'acoes',jsonb_build_array(jsonb_build_object('id',c.id,'revisao',c.revisao,'rolar',false)))
    from rpg9.fichas f cross join rpg9.cartas c where f.id=ficha and c.id=carta
$$;

create function pg_temp.saldo_08(ficha uuid, carta uuid)
returns integer language sql as $$
    select coalesce((select v.quantidade from rpg9.vinculos v where v.ficha_id=ficha and v.carta_id=carta),0)
$$;

create function pg_temp.recusa_08(sala uuid, acao text, pedido jsonb, mensagem text)
returns void language plpgsql as $$
begin
    perform public.rpg9_operar(sala,acao,pedido);
    raise exception 'Operação % indevidamente aceita.',acao;
exception when raise_exception then
    if sqlerrm not like mensagem then raise; end if;
end $$;

do $$
declare
    sala public.salas;
    jogador rpg9.fichas;
    npc rpg9.fichas;
    fabricar rpg9.receitas;
    reparar uuid;
    materiais jsonb;
    folhas uuid;
    seiva uuid;
    veneno uuid;
    escudo uuid;
    espada uuid;
    metal uuid;
    tochas uuid;
    receita_teste uuid;
    reparo jsonb;
    pedido jsonb;
    avanco jsonb;
    estado jsonb;
    minuto bigint;
    saldo_pa integer;
    saldo_fm integer;
    carga integer;
    nd integer;
    acao uuid;
begin
    select * into strict sala from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    -- Esta suíte usa a mesa principal. O isolamento termina no ROLLBACK.
    update rpg9.cenas aberta set estado='encerrada' where aberta.sala_id=sala.id and aberta.estado='aberta';
    select * into strict jogador from rpg9.fichas where sala_id=sala.id and nome='Allan1';
    select * into strict npc from rpg9.fichas where sala_id=sala.id and nome='Personagem Etapa 08';
    select * into strict fabricar from rpg9.receitas where sala_id=sala.id and nome='Veneno do Vau';
    select id into strict reparar from rpg9.receitas where sala_id=sala.id and nome='Reparo de oficina';
    select jsonb_object_agg(substr(codigo,12),id) into materiais from rpg9.cartas
    where sala_id=sala.id and codigo like 'rpg9-lab08-%';
    folhas:=(materiais->>'folha')::uuid;
    seiva:=(materiais->>'seiva')::uuid;
    veneno:=(materiais->>'vau')::uuid;
    escudo:=(materiais->>'escudo')::uuid;
    espada:=(materiais->>'espada')::uuid;
    metal:=(materiais->>'metal')::uuid;
    tochas:=(materiais->>'tochas')::uuid;

    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    update public.salas set turno_usuario=null,dado_modo='livre' where id=sala.id;
    update rpg9.mesas set turnos_ativos=true,inicio_turnos_cartas=null,modo_monte='escolha' where sala_id=sala.id;
    update rpg9.fichas set pa=5,usos_cartas_turno='{}',usos_categorias_turno='{}' where id in (jogador.id,npc.id);
    update rpg9.vinculos set quantidade=4,descartada=false where ficha_id=jogador.id and carta_id=folhas;
    update rpg9.vinculos set quantidade=0 where ficha_id=jogador.id and carta_id in (seiva,veneno);
    update rpg9.vinculos set quantidade=2,descartada=false where ficha_id=npc.id and carta_id=metal;
    update rpg9.vinculos set quantidade=1,descartada=false,estrutura_atual=4 where ficha_id=npc.id and carta_id=escudo;
    update rpg9.vinculos set quantidade=1,descartada=false,estrutura_atual=0 where ficha_id=npc.id and carta_id=espada;
    update rpg9.vinculos set quantidade=3,descartada=false,no_monte=false,pronta_turno=0 where ficha_id=npc.id and carta_id=tochas;
    minuto:=rpg9.minuto_da_mesa(sala.id);
    avanco:=jsonb_build_object('minuto',minuto,'quantidade',59,'unidade','minutos','sessao_id',rpg9.sessao_ativa(sala.id));
    assert not has_table_privilege('authenticated','rpg9.trabalhos','SELECT');
    assert not has_function_privilege('authenticated','rpg9.entregar_trabalho(rpg9.trabalhos)','EXECUTE');

    receita_teste:=(public.rpg9_operar(sala.id,'salvar_receita',jsonb_build_object(
        'nome','Receita privada 08','regra',fabricar.regra))->>'id')::uuid;
    perform set_config('request.jwt.claim.sub',jogador.dono_id::text,true);
    assert not (public.estado_da_mesa(sala.id)#>'{oficina,receitas}') @> jsonb_build_array(jsonb_build_object('id',receita_teste));
    perform pg_temp.recusa_08(sala.id,'salvar_receita','{}','%reservada ao mestre%');
    perform pg_temp.recusa_08(sala.id,'avancar_relogio',avanco,'%reservada ao mestre%');
    perform pg_temp.recusa_08(sala.id,'iniciar_trabalho',pg_temp.trabalho_08(npc.id,fabricar.id),'%ficha formada%');
    perform pg_temp.recusa_08(sala.id,'iniciar_trabalho',pg_temp.trabalho_08(jogador.id,receita_teste),'%Receita indisponível%');

    pedido:=pg_temp.trabalho_08(jogador.id,fabricar.id);
    perform pg_temp.recusa_08(sala.id,'iniciar_trabalho',pedido,'%Ingredientes insuficientes%');
    assert pg_temp.saldo_08(jogador.id,folhas)=4 and pg_temp.saldo_08(jogador.id,seiva)=0;
    update rpg9.vinculos set quantidade=1,descartada=false where ficha_id=jogador.id and carta_id=seiva;
    perform public.rpg9_operar(sala.id,'iniciar_trabalho',pedido);
    perform public.rpg9_operar(sala.id,'iniciar_trabalho',pedido);
    perform pg_temp.recusa_08(sala.id,'iniciar_trabalho',pedido||jsonb_build_object('id',gen_random_uuid()),'%A ficha mudou%');
    assert pg_temp.saldo_08(jogador.id,folhas)=2 and pg_temp.saldo_08(jogador.id,seiva)=0;
    assert (public.estado_da_mesa(sala.id)#>'{oficina,trabalhos}') @>
        jsonb_build_array(jsonb_build_object('id',pedido->'id','estado','pendente','prazo',minuto+60));

    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform public.rpg9_operar(sala.id,'avancar_relogio',avanco);
    assert pg_temp.saldo_08(jogador.id,veneno)=0;
    reparo:=pg_temp.trabalho_08(npc.id,reparar,escudo);
    perform public.rpg9_operar(sala.id,'iniciar_trabalho',reparo);
    perform public.rpg9_operar(sala.id,'iniciar_trabalho',reparo);
    perform pg_temp.recusa_08(sala.id,'iniciar_trabalho',pg_temp.trabalho_08(npc.id,reparar,escudo),'%já está em reparação%');
    assert pg_temp.saldo_08(npc.id,metal)=1;
    perform public.rpg9_operar(sala.id,'iniciar_trabalho',pg_temp.trabalho_08(npc.id,reparar,espada));
    avanco:=avanco||jsonb_build_object('minuto',minuto+59,'quantidade',2,'unidade','horas');
    perform public.rpg9_operar(sala.id,'avancar_relogio',avanco);
    perform pg_temp.recusa_08(sala.id,'avancar_relogio',avanco,'%O relógio já mudou%');
    perform public.rpg9_operar(sala.id,'recolher_trabalho',pedido);
    assert pg_temp.saldo_08(jogador.id,veneno)=1;
    assert (select v.estrutura_atual=5 from rpg9.vinculos v where v.ficha_id=npc.id and v.carta_id=escudo);
    assert (select v.estrutura_atual=2 from rpg9.vinculos v where v.ficha_id=npc.id and v.carta_id=espada);

    perform set_config('request.jwt.claim.sub',jogador.dono_id::text,true);
    estado:=public.estado_da_mesa(sala.id);
    assert (estado#>array['fichas','0','estoque',veneno::text,'quantidade'])='1'::jsonb;
    assert (estado#>'{oficina,trabalhos}') @> jsonb_build_array(jsonb_build_object('id',pedido->'id','estado','concluido'));
    perform pg_temp.recusa_08(sala.id,'recolher_trabalho',reparo,'%Trabalho indisponível%');
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',jogador.id,'carta_id',veneno,'movimento','preparar'));
    pedido:=pg_temp.uso_08(jogador.id,veneno);
    perform public.rpg9_operar(sala.id,'usar_cartas',pedido);
    perform pg_temp.recusa_08(sala.id,'usar_cartas',pedido,'%A ficha mudou%');
    select id into strict acao from rpg9.acoes_cartas a where a.carta_id=veneno and a.ficha_id=jogador.id and a.situacao='pendente';
    assert (select v.quantidade=0 and v.descartada from rpg9.vinculos v where v.ficha_id=jogador.id and v.carta_id=veneno);
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    pedido:=jsonb_build_object('id',acao,'decisao','aplicar','alvos',jsonb_build_array(npc.id));
    perform public.rpg9_operar(sala.id,'resolver_acao',pedido);
    perform public.rpg9_operar(sala.id,'resolver_acao',pedido);
    assert (select f.pa=4 from rpg9.fichas f where f.id=jogador.id);

    foreach nd in array array[9999,1] loop
        receita_teste:=(public.rpg9_operar(sala.id,'salvar_receita',jsonb_build_object(
            'nome','Teste opcional 08 · '||nd,'regra',fabricar.regra||jsonb_build_object('duracao',0,
                'teste',jsonb_build_object('atributo','I','nd',nd))))->>'id')::uuid;
        pedido:=pg_temp.trabalho_08(npc.id,receita_teste);
        perform public.rpg9_operar(sala.id,'iniciar_trabalho',pedido);
        perform public.rpg9_operar(sala.id,'iniciar_trabalho',pedido);
        assert (select t.teste_aprovado=(nd=1) and t.teste_resumo<>'' from rpg9.trabalhos t where t.id=(pedido->>'id')::uuid);
        assert pg_temp.saldo_08(npc.id,veneno)=case when nd=1 then 1 else 0 end;
        assert pg_temp.saldo_08(npc.id,folhas)=case when nd=1 then 0 else 2 end;
    end loop;

    for carga in reverse 2..0 loop
        pedido:=pg_temp.uso_08(npc.id,tochas);
        perform public.rpg9_operar(sala.id,'usar_cartas',pedido);
        perform pg_temp.recusa_08(sala.id,'usar_cartas',pedido,'%A ficha mudou%');
        assert (select v.quantidade=carga and v.descartada=(carga=0) from rpg9.vinculos v where v.ficha_id=npc.id and v.carta_id=tochas);
    end loop;
    assert (select f.pa=2 from rpg9.fichas f where f.id=npc.id);
    perform pg_temp.recusa_08(sala.id,'usar_cartas',pg_temp.uso_08(npc.id,tochas),'%Selecione ações disponíveis%');
    update rpg9.cartas set uso=uso||'{"consumo":2,"vinculo_obrigatorio":"usar","custo":{"FM":1}}' where id=tochas;
    update rpg9.vinculos set quantidade=1,no_monte=false,descartada=false where ficha_id=npc.id and carta_id=tochas;
    select f.pa,(f.forcas#>>'{FM,atual}')::int into saldo_pa,saldo_fm from rpg9.fichas f where f.id=npc.id;
    perform pg_temp.recusa_08(sala.id,'usar_cartas',pg_temp.uso_08(npc.id,tochas),'%Doses ou cargas insuficientes%');
    assert (select f.pa=saldo_pa and (f.forcas#>>'{FM,atual}')::int=saldo_fm from rpg9.fichas f where f.id=npc.id);
    update rpg9.vinculos set quantidade=2 where ficha_id=npc.id and carta_id=tochas;
    perform public.rpg9_operar(sala.id,'usar_cartas',pg_temp.uso_08(npc.id,tochas));
    assert (select v.quantidade=0 and not v.no_monte and not v.descartada and v.vinculo_obrigatorio='usar'
        from rpg9.vinculos v where v.ficha_id=npc.id and v.carta_id=tochas);
    assert (select f.pa=saldo_pa-1 and (f.forcas#>>'{FM,atual}')::int=saldo_fm-1 from rpg9.fichas f where f.id=npc.id);
end $$;

select 'Etapa 08 OK' resultado;
rollback;
