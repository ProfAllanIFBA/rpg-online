-- Etapa 17. Preserva as rotinas, permissões e travas das etapas anteriores.
-- Interrompe a transação se a definição de origem já não for a esperada.
create function pg_temp.editar17(fn regprocedure, antes text, depois text)
returns void language plpgsql as $$
declare corpo text := pg_get_functiondef(fn);
begin
    if array_length(string_to_array(corpo,antes),1) is distinct from 2 then
        raise exception 'Trecho ausente ou ambíguo em %: %',fn,antes;
    end if;
    execute replace(corpo,antes,depois);
end $$;

select pg_temp.editar17('rpg9.validar_uso(jsonb)',
    $a$'local_equipamento','atributos_minimos']<>'{}'$a$,
    $b$'local_equipamento','atributos_minimos','respostas','defesa_alvo']<>'{}'
        or (p?'respostas' and coalesce(p->>'respostas','') not in ('bloqueio','atributo'))
        or (p?'defesa_alvo' and coalesce(p->>'defesa_alvo','') not in ('F','A','V','I','P','D','E','C','S'))
        or (defesa?'bloqueio' and jsonb_typeof(defesa->'bloqueio') is distinct from 'boolean')$b$);

-- Habilidades vinculadas podem oferecer aparo, nunca equipamento ou reação avulsa autônoma.
select pg_temp.editar17('rpg9.salvar_estrutura(uuid,jsonb)',
    $a$'cargas','aparar','reacao','afinidades'$a$,$b$'cargas','reacao','afinidades','defesa_alvo'$b$);

-- Apenas a resposta a uma pendência usa a habilidade sem o ataque próprio.
select pg_temp.editar17('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    $a$if v_carta.estrutural='habilidade' and$a$,
    $b$if v_carta.estrutural='habilidade' and not p_defesa_dir and$b$);
select pg_temp.editar17('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    $a$if v_carta.defesa_estrutural is not null and$a$,
    $b$if v_carta.defesa_estrutural is not null and not p_defesa_dir and$b$);
select pg_temp.editar17('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    $a$and not v.no_monte and v.pronta_turno$a$,
    $b$and not v.no_monte and not v.descartada and v.pronta_turno$b$);
select pg_temp.editar17('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    $a$if v_carta.revisao is distinct from$a$,
    $b$if v_acao->>'alvo_id' is not null and v_carta.uso?'defesa_alvo'
            and v_acao->>'atributo_defesa' is distinct from v_carta.uso->>'defesa_alvo' then
            raise exception 'Use o atributo de defesa indicado na carta.';
        end if;
        if v_carta.revisao is distinct from$b$);
-- Congelar as opções com o dado da jogada. Edições posteriores só afetam novos ataques.
select pg_temp.editar17('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    $a$jsonb_build_object('alvo_direcionado',nome_alvo)$a$,
    $b$jsonb_build_object('alvo_direcionado',nome_alvo,'respostas',coalesce(v_carta.uso->>'respostas','todas'))$b$);
select pg_temp.editar17('rpg9.dados_ataques(public.salas)',
    $a$'avulsa',a.avulsa$a$,$b$'respostas',coalesce(a.dados->>'respostas','todas'),'avulsa',a.avulsa$b$);
select pg_temp.editar17('rpg9.pendencias_direcionadas(public.salas)',
    $a$'avulsa',t.avulsa$a$,$b$'secundaria',t.regra?'consequencia_do_uso','avulsa',t.avulsa$b$);

create function rpg9.aceita_aparo17(dados jsonb, carta rpg9.cartas)
returns boolean language sql immutable set search_path='' as $$
    select case dados->>'respostas'
        when 'atributo' then false
        when 'bloqueio' then coalesce((carta.uso#>>'{aparar,bloqueio}')::boolean,carta.tipo='Proteção')
        else true end
$$;
revoke all on function rpg9.aceita_aparo17(jsonb,rpg9.cartas) from public,anon,authenticated;

select pg_temp.editar17('rpg9.responder_ataque(public.salas,jsonb)',
    $a$if resposta='assumir' then$a$,
    $b$if not rpg9.ficha_na_cena(p_sala.id,ficha.id) then raise exception 'O alvo saiu da cena.'; end if;
    if resposta='assumir' then$b$);
select pg_temp.editar17('rpg9.responder_ataque(public.salas,jsonb)',
    $a$if coalesce(ficha.atuais$a$,
    $b$if not rpg9.aceita_aparo17(ataque.dados,carta) then
            raise exception 'Defesa incompatível com o ataque.';
        end if;
        if coalesce(ficha.atuais$b$);
select pg_temp.editar17('rpg9.responder_ataque(public.salas,jsonb)',
    $a$trecho := 'Aparou com ' || carta.nome$a$,
    $b$trecho := case when coalesce((carta.uso#>>'{aparar,bloqueio}')::boolean,carta.tipo='Proteção')
            then 'Bloqueou com ' else 'Aparou com ' end || carta.nome$b$);

-- A descrição fica na tentativa privada. A rolagem inicial cobra o uso.
-- Refazer e validar operam sobre a versão bloqueada, sem novo uso de carta.
select pg_temp.editar17('rpg9.resistencia_avulsa(public.salas,text,jsonb)',
    $a$if not carta.basica and not exists$a$,
    $b$if not carta.basica and carta.estrutural is distinct from 'habilidade' and not exists$b$);
select pg_temp.editar17('rpg9.resistencia_avulsa(public.salas,text,jsonb)',
    $a$proposta:=coalesce((d->>'proposta')::int,0);$a$,
    $b$if length(d->>'descricao')>240 then raise exception 'Descreva a resposta em até 240 caracteres.'; end if;
            proposta:=coalesce((d->>'proposta')::int,0);$b$);
select pg_temp.editar17('rpg9.resistencia_avulsa(public.salas,text,jsonb)',
    $a$'atributo_aparo',carta.uso#>>'{aparar,atributo}'$a$,
    $b$'descricao',nullif(trim(d->>'descricao'),''),
                'atributo_aparo',case when defesa and rpg9.aceita_aparo17(ataque.dados,carta)
                    then carta.uso#>>'{aparar,atributo}' end$b$);
select pg_temp.editar17('rpg9.resistencia_avulsa(public.salas,text,jsonb)',
    $a$tentativa->>'proposta'));$a$,
    $b$tentativa->>'proposta')||coalesce(E'\nReação proposta · '||(tentativa->>'descricao'),'') );$b$);
