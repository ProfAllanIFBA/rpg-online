-- Executar após a migração. Usa o cenário existente e reverte todas as mudanças.
begin;
set local plpgsql.check_asserts=on;

create function pg_temp.mapa16(s uuid,c uuid) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_cena','{}')
$$;

create function pg_temp.pino16(s uuid,c uuid,f uuid) returns jsonb language sql as $$
    select p from jsonb_array_elements(pg_temp.mapa16(s,c)->'pinos') p where p->>'id'=f::text
$$;

create function pg_temp.acao16(s uuid,c uuid,a text,d jsonb) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;

create function pg_temp.mover16(s uuid,c uuid,f uuid,x int,y int) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_alterar_cena',
        jsonb_build_object('p_acao','mover','p_dados',jsonb_build_object('id',f,'x',x,'y',y)))
$$;

do $teste$
declare
    s public.salas; c rpg9.cenas; antiga uuid; externa uuid; estrangeira uuid;
    npc uuid; propria rpg9.fichas; outra rpg9.fichas; reserva jsonb; p jsonb; evento jsonb; mesa jsonb;
    cfg jsonb; antes integer; publico uuid:=gen_random_uuid(); privado uuid:=gen_random_uuid();
    terceiro uuid; conta uuid;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 12 · Pátio de treino' and estado='aberta';
    select id into strict npc from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 15';
    select * into strict propria from rpg9.fichas where sala_id=s.id and nome='Allan2' and tipo='jogador';
    select * into strict outra from rpg9.fichas where sala_id=s.id and nome='Allan1' and tipo='jogador';
    assert propria.dono_id<>outra.dono_id and propria.dono_id<>s.mestre_id and outra.dono_id<>s.mestre_id;
    select id into strict antiga from rpg9.cenas where sala_id=s.id and estado='encerrada' limit 1;
    select sala_id,id into strict estrangeira,externa from rpg9.cenas x where x.sala_id<>s.id
        and not exists(select from public.participantes where sala_id=x.sala_id and usuario_id=propria.dono_id) limit 1;
    select usuario_id into strict terceiro from public.participantes p where sala_id=s.id and usuario_id<>s.mestre_id
        and not exists(select from rpg9.elenco e join rpg9.fichas f on f.id=e.ficha_id where e.cena_id=c.id
            and e.participa and f.dono_id=p.usuario_id) limit 1;
    select forcas into strict reserva from rpg9.fichas where id=npc;
    assert reserva#>'{FV,atual}'='7' and reserva#>'{FV,maximo}'='12';
    -- Normaliza só para o teste, mesmo se a demonstração for deixada em outro estado.
    delete from rpg9.visibilidade where sala_id=s.id and cena_id=c.id and ficha_id=npc;
    update rpg9.cenas set vez=null,turnos_ativos=true where id=c.id;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.acao16(s.id,c.id,'efeito',jsonb_build_object('id',publico,'titulo','Indicador público 16',
        'publico',true,'alvos',jsonb_build_array(npc)));
    perform pg_temp.acao16(s.id,c.id,'efeito',jsonb_build_object('id',privado,'titulo','Indicador reservado 16',
        'restricoes','{"movimento":true}'::jsonb,'publico',false,'alvos',jsonb_build_array(npc,propria.id)));
    set local role authenticated;
    p:=pg_temp.pino16(s.id,c.id,npc);
    assert p->'forcas'->'FV'='{"atual":7,"maximo":12}' and p->'forcas' ?& array['FM','FE'];
    assert p->'condicoes' @> '["Indicador público 16","Indicador reservado 16"]';
    assert p->>'motivo_movimento' like '%Indicador reservado 16%';
    assert (p->>'movel')::boolean=false;
    mesa:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
    cfg:=jsonb_build_object('ficha_id',npc,'cena_id',c.id,'sessao_id',c.sessao_id,'cena_acoes',mesa->'cena_acoes');
    antes:=(pg_temp.mapa16(s.id,c.id)->>'revisao')::integer;
    foreach conta in array array[propria.dono_id,outra.dono_id] loop
        perform set_config('request.jwt.claim.sub',conta::text,true);
        p:=pg_temp.pino16(s.id,c.id,npc);
        assert p->>'estado'='Ferido' and (p->>'fora')::boolean=false and not (p ? 'forcas');
        assert p->'condicoes' @> '["Indicador público 16"]' and p::text not like '%Indicador reservado 16%';
        assert p->>'motivo_movimento' is null and (p->>'movel')::boolean=false;
        assert not (p ?| array['atributos','atuais','notas']);
    end loop;
    assert pg_temp.pino16(s.id,c.id,outra.id)->'forcas' ?& array['FV','FM','FE'];
    assert pg_temp.pino16(s.id,c.id,propria.id)::text not like '%Indicador reservado 16%';
    perform set_config('request.jwt.claim.sub',propria.dono_id::text,true);
    p:=pg_temp.pino16(s.id,c.id,propria.id);
    assert p->'forcas' ?& array['FV','FM','FE'] and p->'condicoes' @> '["Indicador reservado 16"]';
    begin
        perform pg_temp.mover16(s.id,c.id,propria.id,3100,5100);
        assert false,'Movimento bloqueado pela condição foi aceito';
    exception when raise_exception then assert sqlerrm like '%Indicador reservado 16%'; end;
    begin
        perform pg_temp.mover16(s.id,c.id,npc,2000,4000);
        assert false,'Movimento de NPC por jogador foi aceito';
    exception when raise_exception then assert sqlerrm like '%seus personagens%'; end;
    begin
        perform pg_temp.mover16(s.id,c.id,outra.id,2000,4000);
        assert false,'Movimento alheio foi aceito';
    exception when raise_exception then assert sqlerrm like '%seus personagens%'; end;
    begin
        perform pg_temp.mover16(s.id,c.id,propria.id,-1,10100);
        assert false,'Movimento fora da área foi aceito';
    exception when raise_exception then assert sqlerrm like '%Posição fora%'; end;
    begin
        perform pg_temp.mover16(s.id,antiga,propria.id,2000,4000);
        assert false,'Movimento em outra cena foi aceito';
    exception when no_data_found then null; end;
    begin
        perform pg_temp.mapa16(s.id,externa);
        assert false,'Leitura em cena de outra sala foi aceita';
    exception when no_data_found then null; end;
    begin
        perform public.rpg9_cena(estrangeira);
        assert false,'Leitura em outra sala foi aceita';
    exception when raise_exception then assert sqlerrm like '%não pertence%'; end;
    assert not exists(select from jsonb_array_elements(public.rpg9_cena(s.id)->'pinos') pino where pino->>'id'=npc::text);
    perform set_config('request.jwt.claim.sub',terceiro::text,true);
    begin
        perform pg_temp.mapa16(s.id,c.id);
        assert false,'Participante fora da cena leu o mapa';
    exception when no_data_found then null; end;

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.acao16(s.id,c.id,'visibilidade_ficha',cfg||'{"campo":"reservas","mostrar":true,"revisao":0}');
    perform set_config('request.jwt.claim.sub',propria.dono_id::text,true);
    p:=pg_temp.pino16(s.id,c.id,npc);
    assert p->'forcas'->'FV'='{"atual":7,"maximo":12}' and p->'forcas' ?& array['FM','FE'];
    assert (pg_temp.mapa16(s.id,c.id)->>'revisao')::int=antes;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.acao16(s.id,c.id,'visibilidade_ficha',cfg||'{"campo":"reservas","mostrar":false,"revisao":1}');
    perform pg_temp.acao16(s.id,c.id,'visibilidade_efeito',jsonb_build_object('id',privado,'publico',true));
    perform set_config('request.jwt.claim.sub',propria.dono_id::text,true);
    p:=pg_temp.pino16(s.id,c.id,npc);
    assert p->>'estado'='Imobilizado' and not (p ? 'forcas') and p->'condicoes' @> '["Indicador reservado 16"]';
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.acao16(s.id,c.id,'visibilidade_efeito',jsonb_build_object('id',privado,'publico',false));
    perform set_config('request.jwt.claim.sub',outra.dono_id::text,true);
    p:=pg_temp.pino16(s.id,c.id,npc);
    assert p->>'estado'='Ferido' and not (p ? 'forcas') and p::text not like '%Indicador reservado 16%';

    reset role;
    update rpg9.fichas set forcas=jsonb_set(forcas,'{FV,atual}','-5') where id=npc;
    set local role authenticated;
    p:=pg_temp.pino16(s.id,c.id,npc);
    assert (p->>'fora')::boolean and not (p ? 'forcas');
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.acao16(s.id,c.id,'visibilidade_ficha',cfg||'{"campo":"geral","mostrar":false,"revisao":2}');
    perform set_config('request.jwt.claim.sub',outra.dono_id::text,true);
    p:=pg_temp.pino16(s.id,c.id,npc);
    assert (p->>'fora')::boolean=false and not (p ?| array['estado','forcas']);
    assert p->'condicoes' @> '["Indicador público 16"]';
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    assert (pg_temp.pino16(s.id,c.id,npc)->>'fora')::boolean;
    perform pg_temp.acao16(s.id,c.id,'vez',jsonb_build_object('vez',outra.dono_id));
    perform set_config('request.jwt.claim.sub',propria.dono_id::text,true);
    assert (pg_temp.pino16(s.id,c.id,outra.id)->>'da_vez')::boolean;
    assert not (pg_temp.pino16(s.id,c.id,propria.id)->>'da_vez')::boolean;
    -- Retirar a restrição temporária para observar só a regra de turno.
    reset role;
    update rpg9.efeitos set fim_manual=true where id=privado;
    set local role authenticated;
    assert pg_temp.pino16(s.id,c.id,propria.id)->>'motivo_movimento' like '%Aguarde a sua vez%';
    begin
        perform pg_temp.mover16(s.id,c.id,propria.id,3100,5100);
        assert false,'Movimento fora da vez foi aceito';
    exception when raise_exception then assert sqlerrm like '%Aguarde a sua vez%'; end;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.acao16(s.id,c.id,'vez',jsonb_build_object('vez',propria.dono_id));
    perform set_config('request.jwt.claim.sub',propria.dono_id::text,true);
    p:=pg_temp.pino16(s.id,c.id,propria.id);
    assert p @> '{"da_vez":true,"movel":true}';
    evento:=pg_temp.mover16(s.id,c.id,propria.id,3100,5100);
    assert evento @> jsonb_build_object('id',propria.id,'cena_id',c.id,'x',3100,'y',5100);
    assert pg_temp.mover16(s.id,c.id,propria.id,3100,5100) is null;
    assert pg_temp.pino16(s.id,c.id,propria.id) @> '{"x":3100,"y":5100,"movel":true}';
    perform set_config('request.jwt.claim.sub',outra.dono_id::text,true);
    assert pg_temp.pino16(s.id,c.id,propria.id) @> '{"x":3100,"y":5100,"movel":false}';
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.acao16(s.id,c.id,'vez','{}');
    perform pg_temp.acao16(s.id,c.id,'rolar','{}');
    perform set_config('request.jwt.claim.sub',propria.dono_id::text,true);
    assert pg_temp.pino16(s.id,c.id,propria.id) @> '{"da_vez":false,"movel":true}';
    perform pg_temp.mover16(s.id,c.id,propria.id,3300,5200);
    reset role;
    assert exists(select from realtime.messages where topic='mesa-'||s.id and inserted_at>=transaction_timestamp() at time zone 'UTC'
        and event='rpg9_cena_alterada' and payload @> jsonb_build_object('cena_id',c.id));
    assert not exists(select from realtime.messages where topic='mesa-'||s.id and inserted_at>=transaction_timestamp() at time zone 'UTC'
        and event='rpg9_cena_alterada' and (payload ?| array['x','y','forcas','condicoes','fora'] or payload->>'id'=propria.id::text));
end $teste$;
rollback;
