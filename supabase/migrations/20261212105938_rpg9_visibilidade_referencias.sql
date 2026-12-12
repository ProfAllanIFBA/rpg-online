-- Guardar o rótulo no histórico do mestre antes que o alvo deixe de estar
-- ativo. O histórico público continua passando pela projeção de chat.
do $$
declare
    corpo text:=pg_get_functiondef('rpg9.remover_condicao_compativel(uuid,uuid,text,text)'::regprocedure);
    trecho text:=$de$if found and rpg9.encerrar_condicao_alvo(efeito,alvo) then
        resultado:=format('Encerrou %s.',rpg9.rotulo_condicao_publico(efeito,alvo));
    end if;$de$;
begin
    if position(trecho in corpo)=0 then raise exception 'Versão inesperada da remoção de condição.'; end if;
    execute replace(corpo,trecho,$para$if found then
        declare rotulo text:=rpg9.rotulo_condicao_publico(efeito,alvo);
        begin
            if rpg9.encerrar_condicao_alvo(efeito,alvo) then resultado:=format('Encerrou %s.',rotulo); end if;
        end;
    end if;$para$);
end $$;

-- Uma condição pública pode bloquear um item reservado. Não entregar o
-- identificador a quem não tem acesso à carta, mesmo na consulta por número.
create function rpg9.restricoes_visiveis(s uuid, regras jsonb) returns jsonb
language sql stable set search_path='' as $$
    select case when regras?'cartas' then jsonb_set(regras,'{cartas}',coalesce((
        select jsonb_agg(c.id order by item.n)
        from jsonb_array_elements_text(regras->'cartas') with ordinality item(id,n)
        join rpg9.cartas c on c.sala_id=s and c.id=item.id::uuid
        where rpg9.pode_consultar_carta(s,c.id,c.basica,false)
    ),'[]')) else regras end;
$$;
revoke all on function rpg9.restricoes_visiveis(uuid,jsonb) from public,anon,authenticated;

do $$
declare
    corpo text:=pg_get_functiondef('rpg9.detalhes_do_efeito(rpg9.efeitos,int,boolean)'::regprocedure);
    trecho text:=$de$'pendente',rpg9.pendente(p_efeito)$de$;
begin
    if position(trecho in corpo)=0 then raise exception 'Versão inesperada da consulta de efeitos.'; end if;
    execute replace(corpo,trecho,$para$'restricoes',case when p_mestre then p_efeito.restricoes
            else rpg9.restricoes_visiveis(p_efeito.sala_id,p_efeito.restricoes) end,
        'pendente',rpg9.pendente(p_efeito)$para$);
end $$;

-- A resistência usa os campos do próprio jogador. O texto do ataque de
-- terceiros já foi substituído na origem. Não encaminhar o detalhe à sala.
do $$
declare
    corpo text:=pg_get_functiondef('rpg9.resistencia_avulsa(public.salas,text,jsonb)'::regprocedure);
    trecho text:=$de$return evento;$de$;
begin
    if position(trecho in corpo)=0 then raise exception 'Versão inesperada da resistência.'; end if;
    execute replace(corpo,trecho,$para$return rpg9.resumir_evento(evento,
        case when acao='rolar_avulsa' then 'Resistência avulsa · aguarda validação'
            when acao='refazer_avulsa' then 'Resistência avulsa · nova tentativa'
            else 'Resistência avulsa · total validado '||total end,
        case when acao='rolar_avulsa' then f.dono_id end);$para$);
end $$;
