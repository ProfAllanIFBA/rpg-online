-- Exercita as projeções que alimentam o feedback no Pátio, com reversão.
begin;
set local plpgsql.check_asserts=on;

create function pg_temp.acao18(s uuid,c uuid,a text,d jsonb) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;

create function pg_temp.pino18(s uuid,c uuid,f uuid) returns jsonb language sql as $$
    select p from jsonb_array_elements(public.rpg9_na_cena(s,c,'rpg9_cena','{}')->'pinos') p
    where p->>'id'=f::text
$$;

do $teste$
declare
    s public.salas; c rpg9.cenas; alvo uuid; jogador uuid; p jsonb; antes jsonb; evento uuid;
    dano uuid:=gen_random_uuid(); cura uuid:=gen_random_uuid();
    publico uuid:=gen_random_uuid(); privado uuid:=gen_random_uuid();
    dados jsonb; revisao int;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 12 · Pátio de treino' and estado='aberta';
    select id into strict alvo from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 15';
    select dono_id into strict jogador from rpg9.fichas where sala_id=s.id and nome='Allan1' and tipo='jogador';
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    assert c.turnos_ativos;
    dados:=jsonb_build_object('ficha_id',alvo,'cena_id',c.id,'sessao_id',c.sessao_id,
        'cena_acoes',public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}')->'cena_acoes');
    revisao:=coalesce((public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}')->'consultas'->alvo::text->>'revisao')::int,0);
    perform pg_temp.acao18(s.id,c.id,'visibilidade_ficha',dados||jsonb_build_object(
        'campo','reservas','mostrar',false,'revisao',revisao));
    antes:=pg_temp.pino18(s.id,c.id,alvo);
    dados:=jsonb_build_object('alvos',jsonb_build_array(alvo));
    perform pg_temp.acao18(s.id,c.id,'efeito',dados||jsonb_build_object('id',dano,'titulo','Dano de treino 18',
        'ajustes','{"imediato":{"FV":-2}}'::jsonb));
    p:=pg_temp.pino18(s.id,c.id,alvo);
    assert (p#>>'{forcas,FV,atual}')::int=(antes#>>'{forcas,FV,atual}')::int-2;

    perform pg_temp.acao18(s.id,c.id,'efeito',dados||jsonb_build_object('id',publico,'titulo','Imobilização de treino 18',
        'publico',true,'restricoes','{"movimento":true}'::jsonb));
    perform pg_temp.acao18(s.id,c.id,'efeito',dados||jsonb_build_object('id',privado,'titulo','Condição reservada 18',
        'publico',false));
    perform set_config('request.jwt.claim.sub',jogador::text,true);
    p:=pg_temp.pino18(s.id,c.id,alvo);
    assert not p ? 'forcas';
    assert p->>'estado'='Imobilizado' and p->'condicoes' @> '["Imobilização de treino 18"]';
    assert p::text not like '%Condição reservada 18%';

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    dados:=jsonb_build_object('ficha_id',alvo,'cena_id',c.id,'sessao_id',c.sessao_id,
        'cena_acoes',public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}')->'cena_acoes');
    perform pg_temp.acao18(s.id,c.id,'visibilidade_ficha',dados||jsonb_build_object('campo','reservas','mostrar',true,'revisao',revisao+1));
    perform pg_temp.acao18(s.id,c.id,'descanso',jsonb_build_object('id',cura,'ficha_id',alvo,'reserva','FV','pontos',2));
    perform pg_temp.acao18(s.id,c.id,'encerrar_efeito',jsonb_build_object('id',publico));
    evento:=(pg_temp.acao18(s.id,c.id,'rolar','{}')->'evento'->>'id')::uuid;
    assert evento is not null;
    perform pg_temp.acao18(s.id,c.id,'avancar',jsonb_build_object('turno',c.turno));

    perform set_config('request.jwt.claim.sub',jogador::text,true);
    p:=pg_temp.pino18(s.id,c.id,alvo);
    assert p#>'{forcas,FV}'=antes#>'{forcas,FV}';
    assert not coalesce(p->'condicoes' @> '["Imobilização de treino 18"]',false);
    assert p::text not like '%Condição reservada 18%';
    assert (public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}')->>'turno')::int=c.turno+1;
    assert exists(select from jsonb_array_elements(public.mesa_historico_chat(s.id,c.id,false)->'eventos') e
        where e->>'id'=evento::text and e->>'conteudo' like '🎲 d% · Resultado %');
    assert not exists(select from public.eventos where id=evento);
end $teste$;

rollback;
