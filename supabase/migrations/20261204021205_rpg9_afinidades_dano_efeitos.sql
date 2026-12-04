-- Etapa 06. Etiquetas são identificadores definidos pelo mestre nas regras da mesa.
alter table rpg9.fichas add column afinidades jsonb not null default '{}';
alter table rpg9.efeitos add column etiquetas jsonb not null default '[]';

create function rpg9.validar_etiquetas(etiquetas jsonb) returns void
language plpgsql immutable set search_path='' as $$
begin
    if etiquetas is null then return; end if;
    if jsonb_typeof(etiquetas) is distinct from 'array' then raise exception 'Informe uma lista de etiquetas.'; end if;
    if jsonb_array_length(etiquetas) not between 1 and 12 or exists (
        select from jsonb_array_elements(etiquetas) e
        where jsonb_typeof(e)<>'string' or (e#>>'{}') !~ '^[a-z0-9][a-z0-9-]{0,59}$'
    ) or (select count(distinct e) from jsonb_array_elements(etiquetas) e)<>jsonb_array_length(etiquetas) then
        raise exception 'Use de 1 a 12 etiquetas distintas, com letras minúsculas sem acento, números ou hífen.';
    end if;
end $$;

create function rpg9.validar_afinidades(afinidades jsonb) returns void
language plpgsql immutable set search_path='' as $$
declare tipo record; propriedade record;
begin
    if jsonb_typeof(afinidades) is distinct from 'object' then raise exception 'Informe as afinidades por etiqueta.'; end if;
    if (select count(*) from jsonb_each(afinidades))>24 then raise exception 'Configure até 24 afinidades por fonte.'; end if;
    for tipo in select * from jsonb_each(afinidades) loop
        perform rpg9.validar_etiquetas(jsonb_build_array(tipo.key));
        if jsonb_typeof(tipo.value)<>'object' or tipo.value='{}' then
            raise exception 'Configure ao menos uma propriedade por etiqueta.';
        end if;
        for propriedade in select * from jsonb_each(tipo.value) loop
            if not (case propriedade.key
                when 'imune' then jsonb_typeof(propriedade.value)='boolean'
                when 'protege_condicao' then jsonb_typeof(propriedade.value)='boolean'
                when 'reducao' then propriedade.value::text ~ '^[1-9][0-9]{0,3}$'
                when 'amplificacao' then propriedade.value::text ~ '^[1-9][0-9]{0,3}$'
                when 'resistencia' then propriedade.value::text ~ '^-?[1-9][0-9]{0,3}$'
                else false end) then
                raise exception 'Revise a propriedade % da etiqueta %.', propriedade.key, tipo.key;
            end if;
        end loop;
    end loop;
end $$;

create function rpg9.afinidades_por_tipo(sala uuid, ficha uuid, etiquetas jsonb)
returns table(imune boolean, reducao bigint, amplificacao bigint, resistencia bigint, protege_condicao boolean)
language sql stable set search_path='' as $$
    with alvo as (
        select f.* from rpg9.fichas f where f.sala_id=sala and f.id=ficha and f.tipo in ('jogador','npc')
    ), fontes as (
        select f.afinidades as regras from alvo f
        union all
        select c.uso->'afinidades' from alvo f join rpg9.cartas c
          on c.sala_id=f.sala_id and c.id in (f.raca_id,f.arquetipo_id) and c.uso?'afinidades'
        union all
        select c.uso->'afinidades' from alvo f join rpg9.vinculos v on v.sala_id=f.sala_id and v.ficha_id=f.id
        join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id and c.uso?'afinidades'
        where c.uso->'empunhar'='true'::jsonb and v.empunhada and not v.no_monte and not v.descartada and v.quantidade>0 and v.pronta_turno<=f.passo
          and (f.tipo='npc' or f.nivel>=rpg9.nivel_carta(c.uso))
          and not exists(select from rpg9.bloqueios_cartas b where b.sala_id=sala and b.ficha_id=f.id and b.carta_id=c.id)
    )
    select coalesce(bool_or((r.value->>'imune')::boolean),false),
        coalesce(sum((r.value->>'reducao')::int),0), coalesce(sum((r.value->>'amplificacao')::int),0),
        coalesce(sum((r.value->>'resistencia')::int),0), coalesce(bool_or((r.value->>'protege_condicao')::boolean),false)
    from fontes cross join lateral jsonb_each(fontes.regras) r where etiquetas ? r.key;
$$;

create function rpg9.dano_por_tipo(sala uuid, ficha uuid, etiquetas jsonb, bruto integer) returns integer
language sql stable set search_path='' as $$
    select case when bruto=0 or a.imune then 0
        else least(2147483647, greatest(0, bruto-a.reducao)+a.amplificacao)::integer end
    from rpg9.afinidades_por_tipo(sala,ficha,etiquetas) a;
$$;

revoke all on function rpg9.validar_etiquetas(jsonb), rpg9.validar_afinidades(jsonb),
    rpg9.afinidades_por_tipo(uuid,uuid,jsonb), rpg9.dano_por_tipo(uuid,uuid,jsonb,integer) from public,anon,authenticated;

-- Integra os pontos do motor atual, preservando os ramos sem etiquetas.
create function pg_temp.rpg9_integrar_etapa06(rotina regprocedure, antes text, depois text) returns void
language plpgsql as $$
declare fonte text := pg_get_functiondef(rotina);
begin
    if (length(fonte)-length(replace(fonte,antes,'')))/length(antes)<>1 then
        raise exception 'Ponto de integração ausente ou ambíguo em %.', rotina;
    end if;
    execute replace(fonte,antes,depois);
end $$;

select pg_temp.rpg9_integrar_etapa06('rpg9.validar_uso(jsonb)',
$antes$'vinculo_obrigatorio','gatilhos']$antes$,
$depois$'vinculo_obrigatorio','gatilhos','afinidades']$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.validar_uso(jsonb)',
$antes$    if p ? 'gatilhos'$antes$,
$depois$    if p ? 'afinidades' then perform rpg9.validar_afinidades(p->'afinidades'); end if;
    if p ? 'gatilhos'$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.validar_uso(jsonb)',
$antes$'reaplicar','resistencia','independentes']$antes$,
$depois$'reaplicar','resistencia','independentes','etiquetas_dano','etiquetas']$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.validar_uso(jsonb)',
$antes$        perform rpg9.validar_ajustes(coalesce(a->'ajustes','{}'),false);$antes$,
$depois$        perform rpg9.validar_etiquetas(a->'etiquetas_dano');
        perform rpg9.validar_etiquetas(a->'etiquetas');
        if a?'etiquetas_dano' and not a?'reserva_dano' then
            raise exception 'Escolha a reserva para o dano com etiquetas.';
        end if;
        if a?'etiquetas' and not (a ?| array['titulo','texto','ajustes']) then
            raise exception 'Configure um efeito para as etiquetas informadas.';
        end if;
        perform rpg9.validar_ajustes(coalesce(a->'ajustes','{}'),false);$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.validar_uso(jsonb)',
$antes$        if a ? 'resistencia' then$antes$,
$depois$        if a ? 'resistencia' then
            perform rpg9.validar_etiquetas(a->'resistencia'->'etiquetas');$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.validar_uso(jsonb)',
$antes$'atributo','nd','bonus','sucesso']$antes$,
$depois$'atributo','nd','bonus','sucesso','etiquetas']$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.validar_uso(jsonb)',
$antes$        if a?'etiquetas' and not$antes$,
$depois$        if a?'etiquetas' and not$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.validar_independentes(jsonb)',
$antes$            r := item->'resistencia';$antes$,
$depois$            r := item->'resistencia';
            perform rpg9.validar_etiquetas(r->'etiquetas');$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.validar_independentes(jsonb)',
$antes$'atributo','nd','bonus']$antes$,
$depois$'atributo','nd','bonus','etiquetas']$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.validar_independentes(jsonb)',
$antes$            efeito := item->chave;$antes$,
$depois$            efeito := item->chave;
            perform rpg9.validar_etiquetas(efeito->'etiquetas');$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.validar_independentes(jsonb)',
$antes$'publico','restricoes','remover_condicao']$antes$,
$depois$'publico','restricoes','remover_condicao','etiquetas']$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.validar_independentes(jsonb)',
$antes$efeito ?| array['duracao','ajustes','restricoes']$antes$,
$depois$efeito ?| array['duracao','ajustes','restricoes','etiquetas']$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.salvar_estrutura(uuid,jsonb)',
$antes$'cargas','aparar','reacao']$antes$,
$depois$'cargas','aparar','reacao','afinidades']$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.salvar_estrutura(uuid,jsonb)',
$antes$            || case when dados ? 'uso' then jsonb_build_object('uso',case when dados->'uso' ? 'gatilhos'
                then jsonb_build_object('gatilhos',dados->'uso'->'gatilhos') else '{}'::jsonb end) else '{}'::jsonb end;$antes$,
$depois$            || case when dados ? 'uso' then jsonb_build_object('uso',coalesce((
                select jsonb_object_agg(key,value) from jsonb_each(dados->'uso')
                where key in ('gatilhos','afinidades')
             ),'{}')) else '{}'::jsonb end;$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.salvar_ficha(public.salas,jsonb)',
$antes$    if v_evoluir and$antes$,
$depois$    if p_dados?'afinidades' then
        if (not v_mestre or coalesce(v_ficha.tipo,v_tipo)<>'npc') and p_dados->'afinidades'<>'{}'::jsonb then
            raise exception 'Somente o mestre pode alterar afinidades próprias de NPCs.';
        end if;
        perform rpg9.validar_afinidades(p_dados->'afinidades');
    end if;
    if v_evoluir and$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.salvar_ficha(public.salas,jsonb)',
$antes$        insert into rpg9.fichas (sala_id, dono_id, tipo, nome, nivel, atributos, atuais, forcas,$antes$,
$depois$        insert into rpg9.fichas (sala_id, dono_id, tipo, nome, nivel, atributos, atuais, forcas, afinidades,$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.salvar_ficha(public.salas,jsonb)',
$antes$            v_tipo, v_nome, v_nivel, v_atributos, v_atuais, v_forcas,$antes$,
$depois$            v_tipo, v_nome, v_nivel, v_atributos, v_atuais, v_forcas, coalesce(p_dados->'afinidades','{}'),$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.salvar_ficha(public.salas,jsonb)',
$antes$            pa = v_pa, pa_turno = v_pa_turno, notas = v_notas, itens_livres=v_itens,$antes$,
$depois$            pa = v_pa, pa_turno = v_pa_turno, notas = v_notas, itens_livres=v_itens,
            afinidades=coalesce(p_dados->'afinidades',afinidades),$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.controlar_efeito(uuid,text,jsonb)',
$antes$    ajustes_alvo jsonb;$antes$,
$depois$    etiquetas_efeito jsonb := nullif(p_dados->'etiquetas','[]');
    ajustes_alvo jsonb;$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.controlar_efeito(uuid,text,jsonb)',
$antes$    mesa:=rpg9.mesa_da_cena(p_sala);$antes$,
$depois$    perform rpg9.validar_etiquetas(etiquetas_efeito);
    if p_dados?'ignorar_protecao_condicao' and (p_acao<>'efeito'
        or jsonb_typeof(p_dados->'ignorar_protecao_condicao') is distinct from 'boolean'
        or not exists(select from public.salas s where s.id=p_sala and s.mestre_id=auth.uid())) then
        raise exception 'Somente o mestre pode ignorar a proteção em uma aplicação manual.';
    end if;
    if etiquetas_efeito is not null and cardinality(alvos)>0
        and p_dados->'ignorar_protecao_condicao' is distinct from 'true'::jsonb then
        alvos := array(select i.id from unnest(alvos) i(id)
            cross join lateral rpg9.afinidades_por_tipo(p_sala,i.id,etiquetas_efeito) a
            where not a.protege_condicao);
        if cardinality(alvos)=0 then return; end if;
    end if;
    mesa:=rpg9.mesa_da_cena(p_sala);$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.controlar_efeito(uuid,text,jsonb)',
$antes$cena_id,restricoes)$antes$,
$depois$cena_id,restricoes,etiquetas)$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.controlar_efeito(uuid,text,jsonb)',
$antes$rpg9.cena_atual(),restricoes_efeito);$antes$,
$depois$rpg9.cena_atual(),restricoes_efeito,coalesce(etiquetas_efeito,'[]'));$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.consequencias_do_uso(rpg9.acoes_cartas,uuid[],jsonb)',
$antes$'teste',(item->'resistencia') || jsonb_build_object($antes$,
$depois$'teste',((item->'resistencia')-'etiquetas') || jsonb_build_object($depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.desfecho_do_uso(uuid,rpg9.testes_direcionados,boolean)',
$antes$    select e.numero into strict numero from rpg9.efeitos e where e.id=teste.id and e.sala_id=sala;$antes$,
$depois$    select e.numero into numero from rpg9.efeitos e where e.id=teste.id and e.sala_id=sala;
    if not found then return E'\nA consequência foi impedida por proteção.'; end if;$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)',
$antes$    bonus integer;$antes$,
$depois$    bonus integer;
    ajuste_tipo bigint := 0;
    etiquetas_teste jsonb;$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)',
$antes$    bonus := (teste.regra->>'bonus')::integer;$antes$,
$depois$    bonus := (teste.regra->>'bonus')::integer;
    etiquetas_teste := coalesce(teste.regra#>'{consequencia_do_uso,resistencia,etiquetas}',teste.regra->'etiquetas_resistencia');
    if etiquetas_teste is not null then
        select a.resistencia into ajuste_tipo from rpg9.afinidades_por_tipo(p_sala.id,ficha.id,etiquetas_teste) a;
    end if;$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)',
$antes$ + bonus + efeito.delta$antes$,
$depois$ + bonus + ajuste_tipo + efeito.delta$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)',
$antes$'ajuste_efeitos',efeito.delta$antes$,
$depois$'ajuste_resistencia_tipo',ajuste_tipo,'ajuste_efeitos',efeito.delta$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)',
$antes$(%s atual)%s%s%s = %s$antes$,
$depois$(%s atual)%s%s%s%s = %s$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)',
$antes$        rpg9.notacao_efeitos(efeito.delta,efeito.numeros),$antes$,
$depois$        case when ajuste_tipo <> 0 then format(' %s (resistência por tipo)',
            case when ajuste_tipo>0 then '+'||ajuste_tipo else ajuste_tipo::text end) else '' end,
        rpg9.notacao_efeitos(efeito.delta,efeito.numeros),$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.aplicar_falha_direcionada(uuid,rpg9.fichas,rpg9.testes_direcionados)',
$antes$        efeito:=p_teste.id;$antes$,
$depois$        if origem.consequencia?'etiquetas' and exists(
            select from rpg9.afinidades_por_tipo(p_sala,p_ficha.id,origem.consequencia->'etiquetas') a where a.protege_condicao
        ) then return E'\nA consequência foi impedida por proteção.'; end if;
        efeito:=p_teste.id;$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.aplicar_falha_direcionada(uuid,rpg9.fichas,rpg9.testes_direcionados)',
$antes$    if ajustes is null or ajustes = '{}' then return linha; end if;$antes$,
$depois$    if (ajustes is null or ajustes='{}') and not coalesce(origem.consequencia?'etiquetas',false) then return linha; end if;
    ajustes := coalesce(ajustes,'{}');
    configurados := ajustes;$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.aplicar_falha_direcionada(uuid,rpg9.fichas,rpg9.testes_direcionados)',
$antes$    if ajustes = '{}' then return linha; end if;$antes$,
$depois$    if ajustes='{}' and not coalesce(origem.consequencia?'etiquetas',false) then return linha; end if;$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.aplicar_falha_direcionada(uuid,rpg9.fichas,rpg9.testes_direcionados)',
$antes$    ));$antes$,
$depois$    ) || case when origem.consequencia?'etiquetas' then jsonb_build_object('etiquetas',origem.consequencia->'etiquetas')
         else '{}'::jsonb end);$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.aplicar_falha_direcionada(uuid,rpg9.fichas,rpg9.testes_direcionados)',
$antes$    return linha || format$antes$,
$depois$    if numero is null then return E'\nA consequência foi impedida por proteção.'; end if;
    return linha || format$depois$);

CREATE OR REPLACE FUNCTION rpg9.aplicar_consequencia(p_sala uuid, p_dados jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare a rpg9.acoes_cartas; ids uuid[]; ajustes jsonb; reserva text; delta integer; e uuid:=gen_random_uuid(); destino text; protecao rpg9.cartas; estrutura integer; absorvido integer; recuperacao_com_dano jsonb;
    bruto integer; alvo uuid; recebido integer; dano_por_alvo jsonb := '{}'; alvos_efeito uuid[];
    dano_tipificado boolean;
begin
    select * into a from rpg9.acoes_cartas where sala_id=p_sala and id=(p_dados->>'id')::uuid
        and cena_id is not distinct from rpg9.cena_atual() and sessao_id is not distinct from rpg9.sessao_ativa(p_sala) for update;
    if a.id is null then raise exception 'Ação indisponível nesta cena.'; end if;
    if a.situacao<>'pendente' then return; end if;
    destino:=p_dados->>'decisao';
    if destino is null or destino not in ('aplicar','dispensar') then raise exception 'Confirme o resultado da ação.'; end if;
    if destino='aplicar' then
        ids:=array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'alvos'));
        -- Uma consequência no usuário ou em alvos escolhidos tem destino próprio.
        if cardinality(ids)=0 and a.alvejado_id is null and a.consequencia-'independentes'='{}'
            and a.consequencia?'independentes' and not exists (
                select from jsonb_array_elements(a.consequencia->'independentes') i where i->>'alvo'='atingidos'
            ) then ids:=array[a.ficha_id]; end if;
        if a.dados?'alvo_direcionado' and (a.alvejado_id is null or ids is distinct from array[a.alvejado_id]
            or not coalesce((a.defesa->>'acertou')::boolean,false)) then
            raise exception 'Confirme a defesa e aplique a consequência somente ao alvo do ataque.';
        end if;
        if cardinality(ids)=0 or exists(select from unnest(ids) al(id) where not exists(select from rpg9.fichas f
            where f.id=al.id and f.sala_id=p_sala and f.tipo<>'modelo' and rpg9.ficha_na_cena(p_sala,f.id))) then
            raise exception 'Escolha pelo menos um alvo desta cena.'; end if;
        -- O mestre confirmou a exposição: use o teste direcionado existente, uma vez por ação.
        if a.consequencia ? 'resistencia' then
            perform rpg9.liberar_teste_direcionado(p_sala,jsonb_build_object(
                'lote',a.id,'fichas',to_jsonb(ids),
                'teste',jsonb_build_object(
                    'titulo',left('Resistência · '||a.nome,200),
                    'atributo',a.consequencia->'resistencia'->>'atributo',
                    'nd',a.consequencia->'resistencia'->'nd',
                    'bonus',coalesce(a.consequencia->'resistencia'->'bonus','0'::jsonb),
                    'sucesso',coalesce(nullif(a.consequencia->'resistencia'->>'sucesso',''),'Resistiu. Nenhuma consequência.'),
                    'narrativa',left(coalesce(a.consequencia->>'texto',''),400),
                    'duracao',a.consequencia->'duracao',
                    'ajustes',coalesce(a.consequencia->'ajustes','{}'::jsonb)
                )));
            if a.consequencia#>'{resistencia,etiquetas}' is not null then
                update rpg9.testes_direcionados set regra=regra||jsonb_build_object(
                    'etiquetas_resistencia',a.consequencia#>'{resistencia,etiquetas}')
                where sala_id=p_sala and lote=a.id;
            end if;
            update rpg9.acoes_cartas set situacao='aplicada',
                dados=a.dados||jsonb_build_object('resistencia_liberada',true),
                alvos=ids,efeito_id=null,resolvida_em=now(),resolvida_por=auth.uid()
            where id=a.id;
            perform rpg9.consequencias_do_uso(a,ids,p_dados);
            return;
        end if;
        ajustes:=coalesce(a.consequencia->'ajustes','{}');
        reserva:=a.consequencia->>'reserva_dano';
        dano_tipificado := a.consequencia ?| array['etiquetas_dano','etiquetas'];
        if reserva is not null then
            delta:=coalesce((a.dados->>'potencia')::integer,(p_dados->>'valor_manual')::integer);
            if delta is null or delta not between 0 and 9999 then raise exception 'Informe o dano resolvido na mesa (0 a 9.999).'; end if;
            if exists(select from unnest(ids) alvo(id) join rpg9.fichas f on f.id=alvo.id where (f.forcas->reserva->>'atual') is null)
                then raise exception 'Uma ficha selecionada não possui %.',reserva; end if;
            bruto := delta;
            if dano_tipificado then
                perform 1 from rpg9.fichas f where f.sala_id=p_sala and f.id=any(ids) order by f.id for update;
            end if;
            if dano_tipificado and cardinality(ids)=1 then
                delta := rpg9.dano_por_tipo(p_sala,ids[1],a.consequencia->'etiquetas_dano',bruto);
            end if;
            if p_dados->>'protecao' is not null then
                if reserva<>'FV' or cardinality(ids)<>1 then raise exception 'Escolha um alvo e dano à FV para usar uma proteção.'; end if;
            end if;
            if p_dados->>'protecao' is not null and (not dano_tipificado or delta>0) then
                select c.* into protecao from rpg9.cartas c join rpg9.vinculos v on v.carta_id=c.id join rpg9.fichas f on f.id=v.ficha_id
                  where c.id=(p_dados->>'protecao')::uuid and c.sala_id=p_sala and f.id=ids[1] and not v.no_monte and v.pronta_turno<=f.passo
                    and not v.descartada and v.quantidade>0 and c.uso?'estrutura' and (not coalesce((c.uso->>'empunhar')::boolean,false) or v.empunhada);
                if not found then raise exception 'A proteção escolhida não está pronta para este alvo.'; end if;
                select least(coalesce(v.estrutura_atual,(protecao.uso->>'estrutura')::int),(protecao.uso->>'estrutura')::int) into estrutura
                  from rpg9.vinculos v where v.ficha_id=ids[1] and v.carta_id=protecao.id for update;
                perform rpg9.conferir_condicao(p_sala,ids[1],'defender',protecao,protecao.uso?'aparar');
                if estrutura<=0 then raise exception 'A proteção está sem estrutura.'; end if;
                absorvido:=least(estrutura,delta); delta:=delta-absorvido;
                update rpg9.vinculos set estrutura_atual=estrutura-absorvido where ficha_id=ids[1] and carta_id=protecao.id;
                insert into rpg9.cartas_em_jogo(sala_id,cena_id,ficha_id,carta_id,por_uso) values(p_sala,rpg9.cena_atual(),ids[1],protecao.id,true)
                    on conflict(sala_id,cena_id,ficha_id,carta_id) do update set por_uso=true;
                update rpg9.fichas set revisao=revisao+1 where id=ids[1];
                a.dados:=a.dados||jsonb_build_object('protecao',protecao.nome,'absorvido',absorvido,'excedente',delta);
            end if;
            if dano_tipificado then
                -- Dano e efeito têm destinos próprios, inclusive quando um deles é impedido.
                for alvo in select i.id from unnest(ids) i(id) order by i.id loop
                    recebido := case when cardinality(ids)=1 then delta
                        else rpg9.dano_por_tipo(p_sala,alvo,a.consequencia->'etiquetas_dano',bruto) end;
                    if recebido>0 then
                        perform rpg9.alterar_atuais_interno(p_sala,alvo,jsonb_build_object(reserva,-recebido),false);
                    end if;
                    dano_por_alvo := dano_por_alvo||jsonb_build_object(alvo,recebido);
                end loop;
                a.dados := a.dados||jsonb_build_object('dano_base',bruto,'dano_por_alvo',dano_por_alvo);
            else
                a.dados:=a.dados||jsonb_build_object('dano_recebido',delta);
                if delta>0 and (ajustes->'imediato'->>reserva)::int>0
                    and exists(select from unnest(ids) i(id)
                        cross join lateral rpg9.bloqueios_condicao(p_sala,i.id,'recuperacao')) then
                    recuperacao_com_dano:=jsonb_build_object('reserva',reserva,'dano',-delta);
                end if;
                delta:=coalesce((ajustes->'imediato'->>reserva)::int,0)-delta;
                if delta<>0 then ajustes:=ajustes||jsonb_build_object('imediato',coalesce(ajustes->'imediato','{}')||jsonb_build_object(reserva,delta));
                elsif ajustes->'imediato' ? reserva then ajustes:=ajustes #- array['imediato',reserva]; end if;
                if ajustes->'imediato'='{}' then ajustes:=ajustes-'imediato'; end if;
            end if;
        end if;
        if ajustes<>'{}' or recuperacao_com_dano is not null or a.consequencia?'titulo' or a.consequencia?'texto' then
            alvos_efeito := ids;
            if a.consequencia?'etiquetas' then
                alvos_efeito := array(select i.id from unnest(ids) i(id)
                    cross join lateral rpg9.afinidades_por_tipo(p_sala,i.id,a.consequencia->'etiquetas') t
                    where not t.protege_condicao);
            end if;
            if a.consequencia->>'reaplicar'='renovar' and cardinality(alvos_efeito)>0 then
                -- Um alvo pode receber a mesma condição de duas origens distintas. Renovar conserva os outros alvos.
                with anteriores as (
                    select h.efeito_id from rpg9.acoes_cartas h join rpg9.efeitos t on t.id=h.efeito_id
                    where h.sala_id=p_sala and h.carta_id=a.carta_id and h.ficha_id=a.ficha_id and h.situacao='aplicada'
                      and not t.fim_manual and not t.instantaneo
                ), retirados as (
                    delete from rpg9.efeitos_alvos x using anteriores h where x.efeito_id=h.efeito_id
                        and x.ficha_id=any(alvos_efeito) returning x.efeito_id
                )
                update rpg9.efeitos t set fim_manual=true where t.id in (select efeito_id from retirados)
                    and not exists(select from rpg9.efeitos_alvos x where x.efeito_id=t.id and not(x.ficha_id=any(alvos_efeito)));
            end if;
            if cardinality(alvos_efeito)>0 then
                perform rpg9.controlar_efeito(p_sala,'consequencia_carta',(a.consequencia-array['reserva_dano','reaplicar'])||jsonb_build_object('id',e,
                    'titulo',coalesce(nullif(a.consequencia->>'titulo',''),a.nome),'ajustes',ajustes,'alvos',to_jsonb(alvos_efeito))
                    || case when recuperacao_com_dano is not null then jsonb_build_object('recuperacao_com_dano',recuperacao_com_dano) else '{}'::jsonb end);
            else e:=null; end if;
        else e:=null; end if;
    end if;
    update rpg9.acoes_cartas set situacao=case when destino='aplicar' then 'aplicada' else 'dispensada' end,
        dados=a.dados,alvos=coalesce(ids,'{}'),efeito_id=case when destino='aplicar' then e end,resolvida_em=now(),resolvida_por=auth.uid() where id=a.id;
    perform rpg9.publicar_dado(p_sala,format('%s · %s',a.nome,case when destino='aplicar' then 'Consequência confirmada · '||
        (select string_agg(nome,', ' order by nome) from rpg9.fichas where id=any(ids)) else 'Sem consequência para o alvo' end||
        case when a.dados?'dano_por_alvo' then coalesce((
            select ' · Dano à '||reserva||': '||string_agg(f.nome||' '||(dano_por_alvo->>f.id::text),', ' order by f.nome,f.id)
            from rpg9.fichas f where f.sala_id=p_sala and f.id=any(ids)
        ),'') else '' end||
        case when protecao.id is not null then format(' · %s absorveu %s. Estrutura %s. Dano à FV %s.',protecao.nome,absorvido,estrutura-absorvido,a.dados->>'excedente') else '' end));
    if destino='aplicar' then perform rpg9.consequencias_do_uso(a,ids,p_dados); end if;
end;
$function$;

select pg_temp.rpg9_integrar_etapa06('rpg9.gatilhos_acao()',
$antes$if (new.dados->>'dano_recebido')::int>0 then$antes$,
$depois$if coalesce((new.dados->'dano_por_alvo'->>alvo::text)::integer,(new.dados->>'dano_recebido')::integer,0)>0 then$depois$);

select pg_temp.rpg9_integrar_etapa06('rpg9.disparar_gatilhos(uuid,text,text,uuid,uuid,uuid,integer,integer)',
$antes$        update rpg9.efeitos set fim_manual=true where regra_gatilho=regra$antes$,
$depois$        if item.config->'efeito'?'etiquetas' and exists(
            select from rpg9.afinidades_por_tipo(sala,alvo,item.config#>'{efeito,etiquetas}') a where a.protege_condicao
        ) then continue; end if;
        update rpg9.efeitos set fim_manual=true where regra_gatilho=regra$depois$);

drop function pg_temp.rpg9_integrar_etapa06(regprocedure,text,text);
