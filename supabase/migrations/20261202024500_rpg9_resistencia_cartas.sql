-- Resistência opcional nas consequências de cartas, sem novas tabelas ou RPC públicas.
CREATE OR REPLACE FUNCTION rpg9.validar_uso(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare n record; a jsonb:=p->'consequencia'; defesa jsonb:=p->'aparar';
begin
    if jsonb_typeof(p) is distinct from 'object' or p-array['custo','empunhar','reacao','destino','consequencia','aparar','cargas','estrutura','desgaste']<>'{}'
        or octet_length(p::text)>10000 then raise exception 'Configuração de uso inválida.'; end if;
    if p?'custo' then
        if jsonb_typeof(p->'custo')<>'object' then raise exception 'Informe o custo em reservas.'; end if;
        for n in select * from jsonb_each(p->'custo') loop
            if n.key not in ('FV','FM','FE') or n.value::text !~ '^[1-9][0-9]{0,3}$' then raise exception 'Informe um custo inteiro positivo em FV, FM ou FE.'; end if;
        end loop;
    end if;
    if exists(select from jsonb_each(p) kv where key in ('empunhar','reacao','cargas') and jsonb_typeof(value)<>'boolean')
        or (p?'destino' and coalesce(p->>'destino','') not in ('mao','monte','descarte','consumir')) then raise exception 'Revise as opções de uso da carta.'; end if;
    if (p?'estrutura' and coalesce((p->'estrutura')::text,'') !~ '^[1-9][0-9]{0,3}$')
        or (p?'desgaste' and (coalesce(p->>'desgaste','') not in ('faixas','defesa') or defesa is null)) then
        raise exception 'Informe estrutura positiva e configure a defesa para usar desgaste.'; end if;
    if defesa is not null and (jsonb_typeof(defesa)<>'object' or coalesce(defesa->>'atributo','') not in ('F','A','V','I','P','D','E','C','S')
        or coalesce((defesa->'bonus')::text,'0') !~ '^-?[0-9]{1,4}$' or coalesce((defesa->'pa')::text,'0') !~ '^[0-9]{1,4}$') then raise exception 'Revise o atributo, bônus e PA da defesa.'; end if;
    if a is not null then
        if jsonb_typeof(a)<>'object' or a-array['titulo','texto','ajustes','duracao','reserva_dano','publico','reaplicar','resistencia']<>'{}'
            or coalesce(length(a->>'titulo'),0)>80 or coalesce(length(a->>'texto'),0)>2000
            or (a?'reserva_dano' and coalesce(a->>'reserva_dano','') not in ('FV','FM','FE'))
            or (a?'duracao' and coalesce((a->'duracao')::text,'') !~ '^[1-9][0-9]{0,3}$')
            or (a?'publico' and jsonb_typeof(a->'publico')<>'boolean') or (a?'reaplicar' and coalesce(a->>'reaplicar','') not in ('somar','renovar')) then raise exception 'Revise a consequência da carta.'; end if;
        perform rpg9.validar_ajustes(coalesce(a->'ajustes','{}'),false);
        if a ? 'resistencia' then
            if jsonb_typeof(a->'resistencia') is distinct from 'object'
                or (a->'resistencia')-array['atributo','nd','bonus','sucesso'] <> '{}'
                or coalesce(a->'resistencia'->>'atributo','') not in ('F','A','V','I','P','D','E','C','S')
                or coalesce((a->'resistencia'->'nd')::text,'') !~ '^[1-9][0-9]{0,3}
    end if;
    return p;
end;
$function$

                or coalesce((a->'resistencia'->'bonus')::text,'0') !~ '^-?[0-9]{1,4}
    end if;
    return p;
end;
$function$

                or (a->'resistencia' ? 'sucesso' and jsonb_typeof(a->'resistencia'->'sucesso') is distinct from 'string')
                or coalesce(length(a->'resistencia'->>'sucesso'),0)>400
                or a ? 'reserva_dano'
                or (a ? 'duracao' and not coalesce(a->'ajustes','{}') ?| array['modificador','por_turno'])
            then raise exception 'Revise atributo, ND, bônus e consequência da resistência. Use ajustes fixos, não dano da rolagem.'; end if;
        end if;
    end if;
    return p;
end;
$function$

CREATE OR REPLACE FUNCTION rpg9.aplicar_consequencia(p_sala uuid, p_dados jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare a rpg9.acoes_cartas; ids uuid[]; ajustes jsonb; reserva text; delta integer; e uuid:=gen_random_uuid(); destino text; protecao rpg9.cartas; estrutura integer; absorvido integer;
begin
    select * into a from rpg9.acoes_cartas where sala_id=p_sala and id=(p_dados->>'id')::uuid
        and cena_id is not distinct from rpg9.cena_atual() and sessao_id is not distinct from rpg9.sessao_ativa(p_sala) for update;
    if a.id is null then raise exception 'Ação indisponível nesta cena.'; end if;
    if a.situacao<>'pendente' then return; end if;
    destino:=p_dados->>'decisao';
    if destino is null or destino not in ('aplicar','dispensar') then raise exception 'Confirme o resultado da ação.'; end if;
    if destino='aplicar' then
        ids:=array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'alvos'));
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
            update rpg9.acoes_cartas set situacao='aplicada',
                dados=a.dados||jsonb_build_object('resistencia_liberada',true),
                alvos=ids,efeito_id=null,resolvida_em=now(),resolvida_por=auth.uid()
            where id=a.id;
            return;
        end if;
        ajustes:=coalesce(a.consequencia->'ajustes','{}');
        reserva:=a.consequencia->>'reserva_dano';
        if reserva is not null then
            delta:=coalesce((a.dados->>'potencia')::integer,(p_dados->>'valor_manual')::integer);
            if delta is null or delta not between 0 and 9999 then raise exception 'Informe o dano resolvido na mesa (0 a 9.999).'; end if;
            if exists(select from unnest(ids) alvo(id) join rpg9.fichas f on f.id=alvo.id where (f.forcas->reserva->>'atual') is null)
                then raise exception 'Uma ficha selecionada não possui %.',reserva; end if;
            if p_dados->>'protecao' is not null then
                if reserva<>'FV' or cardinality(ids)<>1 then raise exception 'Escolha um alvo e dano à FV para usar uma proteção.'; end if;
                select c.* into protecao from rpg9.cartas c join rpg9.vinculos v on v.carta_id=c.id join rpg9.fichas f on f.id=v.ficha_id
                  where c.id=(p_dados->>'protecao')::uuid and c.sala_id=p_sala and f.id=ids[1] and not v.no_monte and v.pronta_turno<=f.passo
                    and v.quantidade>0 and c.uso?'estrutura' and (not coalesce((c.uso->>'empunhar')::boolean,false) or v.empunhada);
                if not found then raise exception 'A proteção escolhida não está pronta para este alvo.'; end if;
                select least(coalesce(v.estrutura_atual,(protecao.uso->>'estrutura')::int),(protecao.uso->>'estrutura')::int) into estrutura
                  from rpg9.vinculos v where v.ficha_id=ids[1] and v.carta_id=protecao.id for update;
                if estrutura<=0 then raise exception 'A proteção está sem estrutura.'; end if;
                absorvido:=least(estrutura,delta); delta:=delta-absorvido;
                update rpg9.vinculos set estrutura_atual=estrutura-absorvido where ficha_id=ids[1] and carta_id=protecao.id;
                insert into rpg9.cartas_em_jogo(sala_id,cena_id,ficha_id,carta_id,por_uso) values(p_sala,rpg9.cena_atual(),ids[1],protecao.id,true)
                    on conflict(sala_id,cena_id,ficha_id,carta_id) do update set por_uso=true;
                update rpg9.fichas set revisao=revisao+1 where id=ids[1];
                a.dados:=a.dados||jsonb_build_object('protecao',protecao.nome,'absorvido',absorvido,'excedente',delta);
            end if;
            delta:=coalesce((ajustes->'imediato'->>reserva)::int,0)-delta;
            if delta<>0 then ajustes:=ajustes||jsonb_build_object('imediato',coalesce(ajustes->'imediato','{}')||jsonb_build_object(reserva,delta));
            elsif ajustes->'imediato' ? reserva then ajustes:=ajustes #- array['imediato',reserva]; end if;
            if ajustes->'imediato'='{}' then ajustes:=ajustes-'imediato'; end if;
        end if;
        if ajustes<>'{}' or a.consequencia?'titulo' or a.consequencia?'texto' then
            if a.consequencia->>'reaplicar'='renovar' then
                -- Um alvo pode receber a mesma condição de duas origens distintas. Renovar conserva os outros alvos.
                with anteriores as (
                    select h.efeito_id from rpg9.acoes_cartas h join rpg9.efeitos t on t.id=h.efeito_id
                    where h.sala_id=p_sala and h.carta_id=a.carta_id and h.ficha_id=a.ficha_id and h.situacao='aplicada'
                      and not t.fim_manual and not t.instantaneo
                ), retirados as (
                    delete from rpg9.efeitos_alvos x using anteriores h where x.efeito_id=h.efeito_id
                        and x.ficha_id=any(ids) returning x.efeito_id
                )
                update rpg9.efeitos t set fim_manual=true where t.id in (select efeito_id from retirados)
                    and not exists(select from rpg9.efeitos_alvos x where x.efeito_id=t.id and not(x.ficha_id=any(ids)));
            end if;
            perform rpg9.controlar_efeito(p_sala,'efeito',(a.consequencia-array['reserva_dano','reaplicar'])||jsonb_build_object('id',e,
                'titulo',coalesce(nullif(a.consequencia->>'titulo',''),a.nome),'ajustes',ajustes,'alvos',to_jsonb(ids)));
        else e:=null; end if;
    end if;
    update rpg9.acoes_cartas set situacao=case when destino='aplicar' then 'aplicada' else 'dispensada' end,
        dados=a.dados,alvos=coalesce(ids,'{}'),efeito_id=case when destino='aplicar' then e end,resolvida_em=now(),resolvida_por=auth.uid() where id=a.id;
    perform rpg9.publicar_dado(p_sala,format('%s · %s',a.nome,case when destino='aplicar' then 'Consequência confirmada · '||
        (select string_agg(nome,', ' order by nome) from rpg9.fichas where id=any(ids)) else 'Sem consequência para o alvo' end||
        case when protecao.id is not null then format(' · %s absorveu %s. Estrutura %s. Dano à FV %s.',protecao.nome,absorvido,estrutura-absorvido,a.dados->>'excedente') else '' end));
end;
$function$

CREATE OR REPLACE FUNCTION rpg9.aplicar_falha_direcionada(p_sala uuid, p_ficha rpg9.fichas, p_teste rpg9.testes_direcionados)
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    ajustes jsonb := p_teste.regra->'ajustes';
    configurados jsonb := ajustes;
    narrativa text := p_teste.regra->>'narrativa';
    ausentes text[];
    linha text := coalesce(E'\n' || nullif(narrativa,''), '');
    efeito uuid := gen_random_uuid();
    numero integer;
    origem rpg9.acoes_cartas;
begin
    select a.* into origem from rpg9.acoes_cartas a
        where a.sala_id=p_sala and a.id=p_teste.lote
          and a.dados->>'resistencia_liberada'='true' and p_ficha.id=any(a.alvos);
    if origem.id is not null then
        efeito:=p_teste.id;
        narrativa:=coalesce(origem.consequencia->>'texto',narrativa);
        linha:=coalesce(E'\n' || nullif(narrativa,''),'');
    end if;
    if ajustes is null or ajustes = '{}' then return linha; end if;

    -- Fichas parciais continuam jogáveis. Mostra quando um ajuste exigiria um campo ausente.
    select coalesce(jsonb_object_agg(momento,valores),'{}') into ajustes
    from (
        select m.key as momento, jsonb_object_agg(a.key,a.value) as valores
        from jsonb_each(configurados) m cross join lateral jsonb_each(m.value) a
        where case when a.key in ('FV','FM','FE') then p_ficha.forcas->a.key->>'atual' is not null
            else coalesce(p_ficha.atuais->>a.key,p_ficha.atributos->>a.key) is not null end
        group by m.key
    ) filtrados;

    select array_agg(distinct a.key order by a.key) into ausentes
    from jsonb_each(configurados) m cross join lateral jsonb_each(m.value) a
    where not (coalesce(ajustes->m.key,'{}') ? a.key);
    if ausentes is not null then
        linha := linha || E'\nCampos ausentes na ficha: ' || array_to_string(ausentes,', ') || '.';
    end if;
    if ajustes = '{}' then return linha; end if;

    -- Cada efeito de resistência pertence a um único alvo; renovar não toca outros personagens.
    if origem.id is not null and origem.consequencia->>'reaplicar'='renovar' then
        update rpg9.efeitos e set fim_manual=true
        where e.sala_id=p_sala and not e.fim_manual and not e.instantaneo
          and e.id in (
              select t.id from rpg9.testes_direcionados t
              join rpg9.acoes_cartas a on a.id=t.lote and a.sala_id=t.sala_id
              where t.sala_id=p_sala and t.id<>p_teste.id and t.ficha_id=p_ficha.id
                and a.carta_id=origem.carta_id and a.ficha_id=origem.ficha_id
                and a.dados->>'resistencia_liberada'='true'
                and t.resultado->>'sucesso'='false'
          );
    end if;
    perform rpg9.controlar_efeito(p_sala, 'efeito', jsonb_build_object(
        'id', efeito, 'titulo', case when origem.id is not null then coalesce(nullif(origem.consequencia->>'titulo',''),origem.nome) else 'Falha · ' || left(p_teste.titulo,72) end, 'texto', narrativa,
        'alvos', jsonb_build_array(p_ficha.id), 'ajustes', ajustes, 'duracao', p_teste.regra->'duracao', 'publico', case when origem.id is not null then coalesce((origem.consequencia->>'publico')::boolean,false) else true end
    ));
    select e.numero into numero from rpg9.efeitos e where e.id = efeito;
    return linha || format(E'\nConsequência aplicada à ficha (E%s).', numero);
end;
$function$
