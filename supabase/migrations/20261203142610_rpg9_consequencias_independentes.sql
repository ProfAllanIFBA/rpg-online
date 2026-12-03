-- Etapa 02. A ação guarda a regra vigente no uso. Cada resistência guarda
-- seus próprios desfechos e compartilha o bloqueio do teste direcionado.
create function rpg9.validar_independentes(lista jsonb) returns void
language plpgsql immutable set search_path='' as $$
declare
    item jsonb;
    efeito jsonb;
    chave text;
    r jsonb;
begin
    if jsonb_typeof(lista) is distinct from 'array' or jsonb_array_length(lista) not between 1 and 12 then
        raise exception 'Informe de 1 a 12 consequências adicionais.';
    end if;
    for item in select value from jsonb_array_elements(lista) loop
        if jsonb_typeof(item) <> 'object' or item-array['alvo','resistencia','efeito','sucesso','falha'] <> '{}'
            or coalesce(item->>'alvo','') not in ('atingidos','usuario','escolher') then
            raise exception 'Escolha o alvo de cada consequência.';
        end if;
        if item ? 'resistencia' then
            r := item->'resistencia';
            if jsonb_typeof(r)<>'object' or r-array['atributo','nd','bonus'] <> '{}'
                or coalesce(r->>'atributo','') not in ('F','A','V','I','P','D','E','C','S')
                or coalesce((r->'nd')::text,'') !~ '^[1-9][0-9]{0,3}$'
                or coalesce((r->'bonus')::text,'0') !~ '^-?[0-9]{1,4}$'
                or item?'efeito' or not item ?| array['sucesso','falha'] then
                raise exception 'Revise a resistência e configure ao menos um desfecho.';
            end if;
        elsif not item?'efeito' or item ?| array['sucesso','falha'] then
            raise exception 'Informe o efeito direto ou configure uma resistência.';
        end if;
        foreach chave in array array['efeito','sucesso','falha'] loop
            if not item ? chave then continue; end if;
            efeito := item->chave;
            if jsonb_typeof(efeito)<>'object' or efeito-array['titulo','texto','duracao','ajustes','publico'] <> '{}'
                or jsonb_typeof(efeito->'titulo') is distinct from 'string'
                or length(trim(efeito->>'titulo')) not between 1 and 80
                or (efeito?'texto' and jsonb_typeof(efeito->'texto')<>'string')
                or length(efeito->>'texto')>2000
                or (efeito?'duracao' and coalesce((efeito->'duracao')::text,'') !~ '^[1-9][0-9]{0,3}$')
                or (efeito?'publico' and jsonb_typeof(efeito->'publico')<>'boolean')
                or (efeito?'duracao' and efeito->'ajustes'?'imediato' and not (efeito->'ajustes' ?| array['por_turno','modificador'])) then
                raise exception 'Revise nome, descrição, visibilidade e duração do desfecho.';
            end if;
            perform rpg9.validar_ajustes(coalesce(efeito->'ajustes','{}'),false);
        end loop;
    end loop;
end $$;

create function rpg9.consequencias_do_uso(acao rpg9.acoes_cartas, atingidos uuid[], pedido jsonb) returns void
language plpgsql set search_path='' as $$
declare
    parte record;
    item jsonb;
    ids uuid[];
    id_lote uuid;
    titulo text;
begin
    for parte in select value, ordinality from jsonb_array_elements(acao.consequencia->'independentes') with ordinality loop
        item := parte.value;
        case item->>'alvo'
            when 'atingidos' then ids := atingidos;
            when 'usuario' then ids := array[acao.ficha_id];
            when 'escolher' then
                ids := array(select distinct value::uuid from jsonb_array_elements_text(
                    pedido->'alvos_independentes'->(parte.ordinality::text)));
        end case;
        if cardinality(ids) not between 1 and 50 or array_position(ids,null) is not null then
            raise exception 'Selecione os alvos da consequência %.',parte.ordinality;
        end if;
        if item ? 'resistencia' then
            id_lote := gen_random_uuid();
            titulo := coalesce(item#>>'{falha,titulo}',item#>>'{sucesso,titulo}');
            perform rpg9.liberar_teste_direcionado(acao.sala_id,jsonb_build_object(
                'lote',id_lote,'fichas',to_jsonb(ids),'teste',(item->'resistencia') || jsonb_build_object(
                    'titulo',left('Resistência · '||titulo||' · '||acao.nome,200),
                    'instrucao','Sucesso · '||coalesce(item#>>'{sucesso,titulo}','sem efeito adicional')||
                        '. Falha · '||coalesce(item#>>'{falha,titulo}','sem efeito adicional')||'.')));
            update rpg9.testes_direcionados set regra=regra||jsonb_build_object(
                'acao_origem',acao.id,'consequencia_do_uso',item)
                where sala_id=acao.sala_id and lote=id_lote;
        else
            perform rpg9.controlar_efeito(acao.sala_id,'efeito',(item->'efeito')||jsonb_build_object('alvos',to_jsonb(ids)));
        end if;
    end loop;
end $$;

create function rpg9.desfecho_do_uso(sala uuid, teste rpg9.testes_direcionados, passou boolean) returns text
language plpgsql set search_path='' as $$
declare
    regra jsonb := teste.regra->'consequencia_do_uso'->(case when passou then 'sucesso' else 'falha' end);
    numero integer;
begin
    if regra is null then return E'\nSem efeito adicional.'; end if;
    perform rpg9.controlar_efeito(sala,'efeito',regra||jsonb_build_object('id',teste.id,'alvos',jsonb_build_array(teste.ficha_id)));
    select e.numero into strict numero from rpg9.efeitos e where e.id=teste.id and e.sala_id=sala;
    return format(E'\n%s (E%s).',regra->>'titulo',numero);
end $$;

revoke all on function rpg9.validar_independentes(jsonb), rpg9.consequencias_do_uso(rpg9.acoes_cartas,uuid[],jsonb),
    rpg9.desfecho_do_uso(uuid,rpg9.testes_direcionados,boolean) from public,anon,authenticated;

CREATE OR REPLACE FUNCTION rpg9.validar_uso(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare n record; a jsonb:=p->'consequencia'; defesa jsonb:=p->'aparar';
begin
    if jsonb_typeof(p) is distinct from 'object' or p-array['custo','empunhar','reacao','destino','consequencia','aparar','cargas','estrutura','desgaste','nivel_minimo','vinculo_obrigatorio']<>'{}'
        or octet_length(p::text)>10000 then raise exception 'Configuração de uso inválida.'; end if;
    if p ? 'vinculo_obrigatorio' and (
        coalesce(p->>'vinculo_obrigatorio','') not in ('receber','equipar','usar','mestre')
        or (p->>'vinculo_obrigatorio'='equipar' and p->'empunhar' is distinct from 'true'::jsonb)
    ) then raise exception 'Escolha um gatilho válido. Ao equipar, marque Exigir equipar.'; end if;
    if p?'nivel_minimo' and coalesce((p->'nivel_minimo')::text,'') !~ '^[1-9][0-9]{0,2}$' then raise exception 'Informe nível mínimo inteiro de 1 a 999.'; end if;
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
        or coalesce((defesa->'bonus')::text,'0') !~ '^-?[0-9]{1,4}$' or coalesce((defesa->'pa')::text,'0') !~ '^[0-9]{1,4}$'
        or (defesa ? 'progressivo' and jsonb_typeof(defesa->'progressivo') is distinct from 'boolean')) then raise exception 'Revise o atributo, bônus e PA da defesa.'; end if;
    if a is not null then
        if jsonb_typeof(a)<>'object' or a-array['titulo','texto','ajustes','duracao','reserva_dano','publico','reaplicar','resistencia','independentes']<>'{}'
            or coalesce(length(a->>'titulo'),0)>80 or coalesce(length(a->>'texto'),0)>2000
            or (a?'reserva_dano' and coalesce(a->>'reserva_dano','') not in ('FV','FM','FE'))
            or (a?'duracao' and coalesce((a->'duracao')::text,'') !~ '^[1-9][0-9]{0,3}$')
            or (a?'publico' and jsonb_typeof(a->'publico')<>'boolean') or (a?'reaplicar' and coalesce(a->>'reaplicar','') not in ('somar','renovar')) then raise exception 'Revise a consequência da carta.'; end if;
        perform rpg9.validar_ajustes(coalesce(a->'ajustes','{}'),false);
        if a ? 'independentes' then perform rpg9.validar_independentes(a->'independentes'); end if;
        if a ? 'resistencia' then
            if jsonb_typeof(a->'resistencia') is distinct from 'object'
                or (a->'resistencia')-array['atributo','nd','bonus','sucesso'] <> '{}'
                or coalesce(a->'resistencia'->>'atributo','') not in ('F','A','V','I','P','D','E','C','S')
                or coalesce((a->'resistencia'->'nd')::text,'') !~ '^[1-9][0-9]{0,3}$'
                or coalesce((a->'resistencia'->'bonus')::text,'0') !~ '^-?[0-9]{1,4}$'
                or (a->'resistencia' ? 'sucesso' and jsonb_typeof(a->'resistencia'->'sucesso') is distinct from 'string')
                or coalesce(length(a->'resistencia'->>'sucesso'),0)>400
                or a ? 'reserva_dano'
                or (a ? 'duracao' and not coalesce(a->'ajustes','{}') ?| array['modificador','por_turno'])
            then raise exception 'Revise atributo, ND, bônus e consequência da resistência. Use ajustes fixos, não dano da rolagem.'; end if;
        end if;
    end if;
    return p;
end;
$function$;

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
            update rpg9.acoes_cartas set situacao='aplicada',
                dados=a.dados||jsonb_build_object('resistencia_liberada',true),
                alvos=ids,efeito_id=null,resolvida_em=now(),resolvida_por=auth.uid()
            where id=a.id;
            perform rpg9.consequencias_do_uso(a,ids,p_dados);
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
    if destino='aplicar' then perform rpg9.consequencias_do_uso(a,ids,p_dados); end if;
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.resolver_teste_direcionado(p_sala salas, p_acao text, p_dados jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    teste rpg9.testes_direcionados;
    ficha rpg9.fichas;
    mestre boolean := p_sala.mestre_id = auth.uid();
    atributo text;
    valor_atual integer;
    bonus integer;
    forcas integer;
    efeito record;
    dado integer;
    total bigint;
    passou boolean;
    desfecho text;
begin
    select * into teste from rpg9.testes_direcionados where sala_id = p_sala.id
        and id = (p_dados->>'id')::uuid and chat_id is not distinct from rpg9.chat_atual(p_sala.id) for update;
    if not found then raise exception 'Este teste não pertence à cena em exibição.'; end if;
    select * into strict ficha from rpg9.fichas where sala_id = p_sala.id and id = teste.ficha_id;

    if p_acao = 'cancelar_teste_direcionado' then
        if not mestre then raise exception 'Somente o mestre pode cancelar um teste.'; end if;
        if teste.resolvido_em is not null then return null; end if;
        update rpg9.testes_direcionados set cancelado = true, resolvido_em = now(), resolvido_por = auth.uid() where id = teste.id;
        return rpg9.publicar_dado(p_sala.id, format('Teste cancelado · %s · %s',teste.titulo,ficha.nome));
    end if;

    if (ficha.tipo = 'npc' and not mestre) or (ficha.tipo <> 'npc' and ficha.dono_id is distinct from auth.uid())
        or not rpg9.ficha_na_cena(p_sala.id,ficha.id) then
        raise exception 'Somente o jogador selecionado ou o mestre de um NPC pode rolar este teste.';
    end if;
    if teste.resolvido_em is not null then return null; end if;

    atributo := teste.regra->>'atributo';
    valor_atual := coalesce((ficha.atuais->>atributo)::integer, (ficha.atributos->>atributo)::integer);
    if valor_atual is null then raise exception 'Preencha o atributo % na ficha para fazer o teste.', atributo; end if;
    bonus := (teste.regra->>'bonus')::integer;
    forcas := rpg9.redutor(p_sala.id,ficha.id);
    select * into efeito from rpg9.ajuste_por_efeitos(p_sala.id,ficha.id,atributo);
    dado := rpg9.rolar_dx(teste.faces_dado);
    total := dado::bigint + valor_atual + bonus + efeito.delta + forcas;
    passou := total >= teste.nd;
    if teste.regra ? 'consequencia_do_uso' then
        desfecho := rpg9.desfecho_do_uso(p_sala.id,teste,passou);
    elsif passou then
        desfecho := coalesce(E'\n' || nullif(teste.regra->>'sucesso',''), '');
    else
        desfecho := rpg9.aplicar_falha_direcionada(p_sala.id,ficha,teste);
    end if;

    update rpg9.testes_direcionados set resolvido_em = now(), resolvido_por = auth.uid(),
        resultado = jsonb_build_object('dado',dado,'faces_dado',teste.faces_dado,'atributo',valor_atual,'bonus',bonus,'efeitos',efeito.numeros,
            'ajuste_efeitos',efeito.delta,'redutor',forcas,'total',total,'sucesso',passou,'consequencia',case when not passou or teste.regra ? 'consequencia_do_uso' then trim(desfecho) else '' end)
    where id = teste.id;

    return rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s · 1d'||teste.faces_dado||' → %s%s (%s atual)%s%s%s = %s · ND %s · %s',
        teste.titulo,ficha.nome,dado,rpg9.notacao_bonus(valor_atual),atributo,
        case when bonus <> 0 then rpg9.notacao_bonus(bonus) || ' (bônus do teste)' else '' end,
        rpg9.notacao_efeitos(efeito.delta,efeito.numeros),
        rpg9.nota_forcas(forcas),total,teste.nd,case when passou then 'Sucesso' else 'Falha' end) || desfecho);
end;
$function$;
