-- Ataques com alvo escolhido mantêm a defesa ligada ao uso original da carta.
alter table rpg9.acoes_cartas
    add column alvejado_id uuid references rpg9.fichas(id) on delete set null,
    add column atributo_defesa text check (atributo_defesa in ('F','A','V','I','P','D','E','C','S')),
    add column defesa jsonb;
create index acoes_cartas_defesas_pendentes on rpg9.acoes_cartas(sala_id,cena_id,sessao_id,alvejado_id)
    where alvejado_id is not null and situacao='pendente' and defesa is null;
create index acoes_cartas_alvejado on rpg9.acoes_cartas(alvejado_id) where alvejado_id is not null;

create function rpg9.alvo_de_ataque(p_sala public.salas,p_ficha uuid) returns boolean
language sql stable set search_path='' as $$
    select rpg9.ficha_na_cena(p_sala.id,p_ficha) and exists(
        select from rpg9.fichas f where f.id=p_ficha and f.sala_id=p_sala.id and f.tipo<>'modelo'
            and (f.tipo='npc' or (f.formacao_confirmada and exists(
                select from public.participantes p where p.sala_id=p_sala.id and p.usuario_id=f.dono_id
            )))
            and (p_sala.mestre_id=auth.uid() or f.dono_id=auth.uid() or exists(
                select from rpg9.pinos_contexto(p_sala.id) p where p.ficha_id=f.id and p.visivel
            ))
    );
$$;

create function rpg9.dados_ataques(p_sala public.salas) returns jsonb
language sql stable set search_path='' as $$
    select jsonb_build_object(
        'alvos_ataque',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome,'tipo',f.tipo) order by f.nome,f.id)
            from rpg9.fichas f where f.sala_id=p_sala.id and rpg9.alvo_de_ataque(p_sala,f.id)),'[]'),
        'defesas_pendentes',coalesce((select jsonb_agg(jsonb_build_object(
            'id',a.id,'atacante',a.personagem,'carta',a.nome,'acerto',a.dados->'acerto',
            'alvo_id',f.id,'alvo',f.nome,'atributo_defesa',a.atributo_defesa,
            'na_cena',rpg9.ficha_na_cena(p_sala.id,f.id),
            'minha',case when f.tipo='npc' then p_sala.mestre_id=auth.uid() else f.dono_id=auth.uid() end
        ) order by a.criada_em,a.id)
        from rpg9.acoes_cartas a join rpg9.fichas f on f.id=a.alvejado_id
        where a.sala_id=p_sala.id and a.cena_id is not distinct from rpg9.cena_atual()
            and a.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)
            and a.situacao='pendente' and a.defesa is null
            and (p_sala.mestre_id=auth.uid() or (f.dono_id=auth.uid() and rpg9.ficha_na_cena(p_sala.id,f.id)))),'[]')
    );
$$;

create function rpg9.usar_cartas_interno(p_sala public.salas, p_dados jsonb, p_defesa_dir boolean)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_ficha rpg9.fichas;
    v_mesa rpg9.mesas;
    v_carta rpg9.cartas;
    v_acao jsonb;
    v_categoria text;
    v_usos_categoria bigint;
    v_categorias_turno jsonb;
    v_custo bigint := 0;
    v_reservado bigint;
    v_disponivel bigint;
    v_custo_carta bigint;
    v_usos integer;
    v_usos_cena integer;
    v_usos_por_carta jsonb;
    v_usos_na_cena jsonb;
    v_linhas text[] := '{}';
    v_linha text;
    v_resumo text;
    v_reacao boolean:=coalesce((p_dados->>'reagir')::boolean,false);
    v_aparar boolean; v_dados jsonb; v_consequencia jsonb; v_custos jsonb:='{}'; v_vez uuid;
    alvo uuid; atributo_defesa text; nome_alvo text; equipamento rpg9.vinculos; parcela record; total integer; q integer; destino text; autorizada boolean;
begin
    v_vez:=p_sala.turno_usuario;
    if not v_mestre and (p_sala.dado_modo = 'bloqueado' or
        (not v_reacao and p_sala.dado_modo = 'individual' and not exists (
            select 1 from public.participantes where sala_id = p_sala.id
                and usuario_id = auth.uid() and dado_autorizado
        )) or (not v_reacao and v_vez is not null and v_vez <> auth.uid())) then
        raise exception 'Aguarde o mestre liberar a ação para você.';
    end if;
    v_mesa:=rpg9.mesa_da_cena(p_sala.id);
    if v_mesa.turno is distinct from (p_dados->>'turno')::integer
        or v_mesa.sessao_ativa_id is distinct from (p_dados->>'sessao_id')::uuid then
        raise exception 'O turno ou a sessão mudou. Abra o seletor novamente.';
    end if;
    if p_dados ? 'turnos_ativos' and v_mesa.turnos_ativos is distinct from (p_dados->>'turnos_ativos')::boolean then
        raise exception 'A contagem mudou. Abra o seletor novamente.';
    end if;
    if p_dados ? 'cena_acoes' and v_mesa.cena_acoes is distinct from (p_dados->>'cena_acoes')::integer then
        raise exception 'O mestre iniciou outra cena. Abra o seletor novamente.';
    end if;
    select * into v_ficha from rpg9.fichas
    where sala_id = p_sala.id and id = (p_dados->>'ficha_id')::uuid and tipo <> 'modelo'
        and (v_mestre or dono_id = auth.uid());
    if not found then
        raise exception 'Ficha indisponível para esta ação.';
    end if;
    if v_ficha.revisao is distinct from (p_dados->>'revisao')::integer then
        raise exception 'A ficha mudou. Confira o saldo de PA antes de enviar novamente.';
    end if;
    if jsonb_typeof(p_dados->'acoes') is distinct from 'array' then
        raise exception 'Selecione as cartas que quer usar.';
    end if;
    if jsonb_array_length(p_dados->'acoes') not between 1 and 100 then
        raise exception 'Selecione de 1 a 100 ações.';
    end if;

    perform rpg9.redutor(p_sala.id,v_ficha.id);
    if not rpg9.ficha_na_cena(p_sala.id,v_ficha.id) then raise exception 'Escolha quem participa desta cena.'; end if;
    if v_reacao and not v_mestre and not p_defesa_dir then
        autorizada:=case when rpg9.cena_atual() is null then v_ficha.reacao else
            (select e.reacao from rpg9.elenco e where e.cena_id=rpg9.cena_atual() and e.ficha_id=v_ficha.id and e.participa) end;
        if not coalesce(autorizada,false) then raise exception 'Aguarde autorização para reagir.'; end if;
    end if;
    if v_reacao and jsonb_array_length(p_dados->'acoes')<>1 then raise exception 'Escolha uma carta para a reação.'; end if;
    v_reservado := case when v_mesa.turnos_ativos then rpg9.pa_de_protecao(p_sala.id, v_ficha.id) else 0 end;
    v_disponivel := greatest(0, v_ficha.pa - v_reservado);
    v_usos_por_carta := v_ficha.usos_cartas_turno;
    v_usos_na_cena := case when rpg9.cena_atual() is null then v_ficha.usos_cartas_cena else
        (select usos from rpg9.elenco where cena_id=rpg9.cena_atual() and ficha_id=v_ficha.id) end;
    v_categorias_turno := v_ficha.usos_categorias_turno;
    for v_acao in select a.value from jsonb_array_elements(p_dados->'acoes') with ordinality a order by a.ordinality loop
        select c.* into v_carta from rpg9.cartas c
        where c.sala_id = p_sala.id and c.id = (v_acao->>'id')::uuid and (
            (c.basica and rpg9.pode_usar_basica(p_sala.id, v_ficha.id, c.id))
            or (not c.basica and exists (select from rpg9.vinculos v where v.sala_id = c.sala_id
                and v.carta_id = c.id and v.ficha_id = v_ficha.id
                and not v.no_monte and v.pronta_turno <= v_ficha.passo and v.quantidade>0 and (not coalesce((c.uso->>'empunhar')::boolean,false) or v.empunhada))
                and (v_mestre or rpg9.ficha_tem_carta(p_sala.id, v_ficha.id, c.id)))
        );
        if not found or (v_mesa.turnos_ativos and v_carta.pa is null and not(v_reacao and v_carta.uso?'aparar')) then
            raise exception 'Selecione ações disponíveis com custo em PA definido.';
        end if;
        if v_carta.revisao is distinct from (v_acao->>'revisao')::integer then
            raise exception 'Uma carta selecionada mudou. Abra o seletor novamente.';
        end if;
        select * into equipamento from rpg9.vinculos where ficha_id=v_ficha.id and carta_id=v_carta.id;
        if coalesce(equipamento.estrutura_atual,(v_carta.uso->>'estrutura')::int)=0 then raise exception '% está sem estrutura.',v_carta.nome; end if;
        if v_carta.uso->>'desgaste'='faixas' and coalesce(equipamento.desgaste,0)>0 then
            v_carta.faixas:=array(select greatest(0,valor-equipamento.desgaste) from unnest(v_carta.faixas) with ordinality f(valor,n) order by n);
            if v_carta.faixas[2]=0 then raise exception '% precisa de reparo.',v_carta.nome; end if;
        end if;
        v_aparar:=v_reacao and v_carta.uso?'aparar';
        if v_reacao and not v_aparar and not coalesce((v_carta.uso->>'reacao')::boolean,false) then raise exception 'Esta carta não possui reação.'; end if;
        if v_aparar then
            v_carta.pa:=coalesce((v_carta.uso->'aparar'->>'pa')::int,0); v_carta.faixas:=null;
            v_carta.rolar_acerto:=true; v_carta.atributo_acerto:=v_carta.uso->'aparar'->>'atributo';
            v_carta.bonus_acerto:=coalesce((v_carta.uso->'aparar'->>'bonus')::int,0); v_carta.nivel_acerto:=false;
            if v_carta.uso->>'desgaste'='defesa' and coalesce(equipamento.desgaste,0)>0 then
                v_carta.bonus_acerto:=greatest(0,v_carta.bonus_acerto-equipamento.desgaste); end if;
            v_carta.categoria_id:='defesa'; v_carta.limite_uso:='livre';
        end if;
        if not v_reacao and v_carta.tipo = 'Proteção' and v_carta.pa > 0 then
            raise exception '% já está equipada e reserva % PA por turno.', v_carta.nome, v_carta.pa;
        end if;
        v_usos := case when v_mesa.turnos_ativos then coalesce((v_usos_por_carta->>v_carta.id::text)::integer, 0) else 0 end;
        if v_carta.limite_uso = 'turno' and v_usos > 0 then
            raise exception '% já foi usada neste turno.', v_carta.nome;
        end if;
        -- Cenas abertas antes desta migração guardavam apenas se a carta havia sido usada.
        v_usos_cena := coalesce(
            nullif(v_usos_na_cena->>v_carta.id::text, 'true')::integer,
            case when v_usos_na_cena ? v_carta.id::text then greatest(1, v_usos) else 0 end
        );
        if v_carta.limite_uso = 'cena' and v_usos_cena > 0 then
            raise exception '% já foi usada nesta cena.', v_carta.nome;
        end if;
        if v_mesa.turnos_ativos and v_usos >= v_carta.max_usos_turno then
            raise exception '% atingiu o limite de % usos neste turno.', v_carta.nome, v_carta.max_usos_turno;
        end if;
        if v_usos_cena >= v_carta.max_usos_cena then
            raise exception '% atingiu o limite de % usos nesta cena.', v_carta.nome, v_carta.max_usos_cena;
        end if;
        if v_mesa.turnos_ativos then
            v_categoria := coalesce(v_carta.categoria_id, rpg9.categoria_padrao(v_carta.tipo));
            v_usos_categoria := coalesce((v_categorias_turno->>v_categoria)::bigint, 0);
            v_custo_carta := v_carta.pa;
            if v_carta.limite_uso <> 'livre' and v_usos_categoria > 0 then
                -- O menor custo inicial para calcular a repetição é 1 PA.
                v_custo_carta := greatest(1, v_carta.pa)::bigint * (1::bigint << least(v_usos_categoria, 31)::integer);
            end if;
            v_custo := v_custo + v_custo_carta;
            if v_custo > v_disponivel then
                raise exception 'PA insuficiente para as ações selecionadas. % custa % PA no %º uso deste turno.',
                    v_carta.nome, v_custo_carta, v_usos + 1;
            end if;
            v_categorias_turno := v_categorias_turno || jsonb_build_object(v_categoria, v_usos_categoria + 1);
            v_usos_por_carta := jsonb_set(v_usos_por_carta, array[v_carta.id::text], to_jsonb(v_usos + 1));
        end if;
        v_usos_na_cena := v_usos_na_cena || jsonb_build_object(v_carta.id::text, v_usos_cena + 1);

        alvo := (v_acao->>'alvo_id')::uuid;
        atributo_defesa := nullif(v_acao->>'atributo_defesa','');
        if alvo is not null then
            if v_reacao or not v_carta.rolar_acerto or not coalesce((v_acao->>'rolar')::boolean,false)
                or coalesce(v_carta.uso->'consequencia','{}')='{}' then
                raise exception 'Para direcionar o ataque, use a rolagem de acerto de uma carta com consequência.';
            end if;
            if alvo=v_ficha.id or not rpg9.alvo_de_ataque(p_sala,alvo) then
                raise exception 'Escolha outro personagem disponível nesta cena.';
            end if;
            select nome into nome_alvo from rpg9.fichas where sala_id=p_sala.id and id=alvo;
        end if;
        v_dados:='{}'; v_consequencia:=case when v_aparar then '{}'::jsonb else coalesce(v_carta.uso->'consequencia','{}') end;
        for parcela in select * from jsonb_each_text(case when v_aparar then '{}'::jsonb else coalesce(v_carta.uso->'custo','{}') end) loop
            total:=coalesce((v_custos->>parcela.key)::int,0)+parcela.value::int;
            perform rpg9.saldo_reserva(v_ficha.forcas,parcela.key,total);
            v_custos:=v_custos||jsonb_build_object(parcela.key,total);
        end loop;
        v_resumo := regexp_replace(trim(v_carta.texto), '[[:space:]]+', ' ', 'g');
        if char_length(v_resumo) > 160 then
            v_resumo := left(v_resumo, 157) || '…';
        end if;
        v_linha := case when v_mesa.turnos_ativos then format('• %s (%s PA%s) · %s', v_carta.nome, v_custo_carta,
            case when v_usos > 0 then format(' · %sº uso', v_usos + 1) else '' end, v_resumo)
            else format('• %s · %s',v_carta.nome,v_resumo) end;
        if coalesce((v_acao->>'rolar')::boolean, false) then
            alvo := (v_acao->>'alvo_id')::uuid;
        atributo_defesa := nullif(v_acao->>'atributo_defesa','');
        if alvo is not null then
            if v_reacao or not v_carta.rolar_acerto or not coalesce((v_acao->>'rolar')::boolean,false)
                or coalesce(v_carta.uso->'consequencia','{}')='{}' then
                raise exception 'Para direcionar o ataque, use a rolagem de acerto de uma carta com consequência.';
            end if;
            if alvo=v_ficha.id or not rpg9.alvo_de_ataque(p_sala,alvo) then
                raise exception 'Escolha outro personagem disponível nesta cena.';
            end if;
            select nome into nome_alvo from rpg9.fichas where sala_id=p_sala.id and id=alvo;
        end if;
        v_dados:=rpg9.dados_da_carta(v_carta,v_ficha,coalesce((v_acao->>'bonus')::integer,0));
            v_linha:=v_linha||(v_dados->>'texto');
            if v_aparar and v_carta.uso?'desgaste' and (v_dados->>'d10_acerto')::int=1 and equipamento.carta_id is not null then
                update rpg9.vinculos set desgaste=least(9999,desgaste+1) where ficha_id=v_ficha.id and carta_id=v_carta.id returning desgaste into q;
                alvo := (v_acao->>'alvo_id')::uuid;
        atributo_defesa := nullif(v_acao->>'atributo_defesa','');
        if alvo is not null then
            if v_reacao or not v_carta.rolar_acerto or not coalesce((v_acao->>'rolar')::boolean,false)
                or coalesce(v_carta.uso->'consequencia','{}')='{}' then
                raise exception 'Para direcionar o ataque, use a rolagem de acerto de uma carta com consequência.';
            end if;
            if alvo=v_ficha.id or not rpg9.alvo_de_ataque(p_sala,alvo) then
                raise exception 'Escolha outro personagem disponível nesta cena.';
            end if;
            select nome into nome_alvo from rpg9.fichas where sala_id=p_sala.id and id=alvo;
        end if;
        v_dados:=v_dados||jsonb_build_object('desgaste',q); v_linha:=v_linha||' · Desgaste do equipamento: '||q;
            end if;
        end if;
        if alvo is not null then
            if v_dados->>'acerto' is null then raise exception 'A carta precisa gerar uma rolagem de acerto.'; end if;
            v_dados := v_dados||jsonb_build_object('alvo_direcionado',nome_alvo);
            v_linha := v_linha || ' · Alvo: ' || nome_alvo || ' · Aguardando defesa';
        end if;
        if v_reacao then v_linha:=v_linha||case when v_aparar then ' · Aparar' else ' · Reação' end; end if;
        insert into rpg9.cartas_em_jogo(sala_id,cena_id,ficha_id,carta_id,por_uso) values(p_sala.id,rpg9.cena_atual(),v_ficha.id,v_carta.id,true)
            on conflict(sala_id,cena_id,ficha_id,carta_id) do update set por_uso=true;
        insert into rpg9.acoes_cartas(sala_id,cena_id,sessao_id,turno,ficha_id,carta_id,personagem,nome,custo,dados,consequencia,situacao,alvejado_id,atributo_defesa)
            values(p_sala.id,rpg9.cena_atual(),v_mesa.sessao_ativa_id,v_mesa.turno,v_ficha.id,v_carta.id,v_ficha.nome,v_carta.nome,
            jsonb_build_object('PA',coalesce(v_custo_carta,0))||case when v_aparar then '{}'::jsonb else coalesce(v_carta.uso->'custo','{}') end,
            v_dados||jsonb_build_object('reacao',v_reacao),v_consequencia,case when v_consequencia='{}' then 'registrada' else 'pendente' end,alvo,case when alvo is not null then atributo_defesa end);
        destino:=case when v_aparar then 'mao' else coalesce(v_carta.uso->>'destino','mao') end;
        if not v_carta.basica then
            if destino='consumir' or (not v_aparar and coalesce((v_carta.uso->>'cargas')::boolean,false)) then
                update rpg9.vinculos set quantidade=quantidade-1 where ficha_id=v_ficha.id and carta_id=v_carta.id and quantidade>0 returning quantidade into q;
                if not found then raise exception 'Sem doses ou cargas de %.',v_carta.nome; end if;
                v_linha:=v_linha||format(' · Restam %s carga(s)',q);
                if q=0 and destino='consumir' then destino:='descarte'; end if;
            end if;
            if destino in ('monte','descarte') then
                update rpg9.vinculos set no_monte=true,descartada=(destino='descarte'),empunhada=false,pronta_turno=0
                where ficha_id=v_ficha.id and carta_id=v_carta.id;
            end if;
        end if;
        v_linhas := array_append(v_linhas, v_linha);
    end loop;

    if v_custos<>'{}' then
        perform rpg9.alterar_atuais(p_sala.id,v_ficha.id,(select jsonb_object_agg(key,-value::int) from jsonb_each_text(v_custos)));
        v_linhas:=array_append(v_linhas,'Custo ao usar · '||(select string_agg(value||' '||key,', ' order by key) from jsonb_each_text(v_custos)));
    end if;
    if rpg9.cena_atual() is not null then update rpg9.elenco set usos=v_usos_na_cena,reacao=case when v_reacao and not p_defesa_dir then false else reacao end
        where cena_id=rpg9.cena_atual() and ficha_id=v_ficha.id; end if;
    update rpg9.fichas
    set reacao=case when v_reacao and not p_defesa_dir and rpg9.cena_atual() is null then false else reacao end,pa = pa - v_custo, usos_cartas_turno = v_usos_por_carta, usos_cartas_cena = case when rpg9.cena_atual() is null then v_usos_na_cena else usos_cartas_cena end,
        usos_categorias_turno = v_categorias_turno, revisao = revisao + 1
    where sala_id = p_sala.id and id = v_ficha.id;
    if p_defesa_dir then return v_dados; end if;
    if not v_mesa.turnos_ativos then
        return rpg9.publicar_dado(p_sala.id,format(E'%s\n%s',v_ficha.nome,array_to_string(v_linhas,E'\n')));
    end if;
    return rpg9.publicar_dado(p_sala.id, format(
        E'%s · Turno %s\n%s\nNesta ação: %s PA · Restam %s/%s PA%s',
        v_ficha.nome, v_mesa.turno, array_to_string(v_linhas, E'\n'),
        v_custo, v_disponivel - v_custo, v_ficha.pa_turno,
        case when v_reservado > 0 then format(' · Proteções: %s PA reservados', v_reservado) else '' end));
end;
$$;

create or replace function rpg9.usar_cartas(p_sala public.salas,p_dados jsonb) returns jsonb
language sql set search_path='' as $$ select rpg9.usar_cartas_interno(p_sala,p_dados,false); $$;

create function rpg9.responder_ataque(p_sala public.salas,p_dados jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
    ataque rpg9.acoes_cartas;
    ficha rpg9.fichas;
    carta rpg9.cartas;
    mesa rpg9.mesas := rpg9.mesa_da_cena(p_sala.id);
    mestre boolean := p_sala.mestre_id=auth.uid();
    resposta text := p_dados->>'resposta';
    atributo text;
    valor integer;
    redutor integer;
    dado integer;
    trecho text;
    detalhes jsonb;
    total bigint;
    acertou boolean;
    acerto bigint;
    efeito record;
begin
    select * into ataque from rpg9.acoes_cartas where id=(p_dados->>'id')::uuid
        and sala_id=p_sala.id and alvejado_id is not null and cena_id is not distinct from rpg9.cena_atual()
        and sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id) for update;
    if not found then raise exception 'Este ataque não pertence à cena em exibição.'; end if;
    select * into strict ficha from rpg9.fichas where sala_id=p_sala.id and id=ataque.alvejado_id;
    if coalesce(resposta,'') not in ('rolar','aparar','receber','assumir') then raise exception 'Escolha a resposta ao ataque.'; end if;
    if resposta='assumir' then
        if not mestre then raise exception 'O mestre confirma um acerto sem defesa.'; end if;
    elsif not rpg9.ficha_na_cena(p_sala.id,ficha.id) or
        (ficha.tipo='npc' and not mestre) or (ficha.tipo<>'npc' and ficha.dono_id is distinct from auth.uid()) then
        raise exception 'A resposta cabe a quem controla o alvo nesta cena.';
    end if;
    if ataque.situacao<>'pendente' or ataque.defesa is not null then return null; end if;
    if resposta in ('rolar','aparar') then
        if not mestre and p_sala.dado_modo='bloqueado' then raise exception 'Os dados estão bloqueados pelo mestre.'; end if;
        redutor := rpg9.redutor(p_sala.id,ficha.id);
    end if;

    if resposta='aparar' then
        select * into carta from rpg9.cartas c where c.sala_id=p_sala.id and c.id=(p_dados->>'carta_id')::uuid and c.uso?'aparar';
        if not found then raise exception 'Escolha uma carta com defesa.'; end if;
        if coalesce(ficha.atuais->>(carta.uso->'aparar'->>'atributo'),ficha.atributos->>(carta.uso->'aparar'->>'atributo')) is null then
            raise exception 'Preencha o atributo de defesa na ficha.';
        end if;
        detalhes := rpg9.usar_cartas_interno(p_sala,jsonb_build_object(
            'ficha_id',ficha.id,'revisao',ficha.revisao,'turno',mesa.turno,'sessao_id',mesa.sessao_ativa_id,'reagir',true,
            'acoes',jsonb_build_array(jsonb_build_object('id',carta.id,'revisao',carta.revisao,'rolar',true))
        ),true);
        total := (detalhes->>'acerto')::bigint;
        trecho := 'Aparou com ' || carta.nome || (detalhes->>'texto');
        detalhes := detalhes || jsonb_build_object('carta_id',carta.id,'carta',carta.nome);
    elsif resposta='rolar' then
        atributo := ataque.atributo_defesa;
        valor := coalesce((ficha.atuais->>atributo)::integer,(ficha.atributos->>atributo)::integer);
        if atributo is not null and valor is null then raise exception 'Preencha % na ficha ou escolha uma carta de defesa.',atributo; end if;
        select * into efeito from rpg9.ajuste_por_efeitos(p_sala.id,ficha.id,atributo);
        dado := floor(random()*10)::integer + 1;
        total := dado::bigint + coalesce(valor,0) + efeito.delta + redutor;
        trecho := 'Defesa · 1d10 → ' || dado ||
            case when atributo is not null then rpg9.notacao_bonus(valor) || ' (' || atributo || ' atual)' else '' end
            || rpg9.notacao_efeitos(efeito.delta,efeito.numeros) || rpg9.nota_forcas(redutor) || ' = ' || total;
        detalhes := jsonb_build_object('dado',dado,'atributo',atributo,'redutor',redutor,'efeitos',efeito.numeros);
    else
        trecho := case when resposta='assumir' then 'Mestre confirmou o acerto sem defesa' else 'Recebeu o ataque sem defender' end;
        detalhes := '{}';
    end if;
    acerto := (ataque.dados->>'acerto')::bigint;
    acertou := total is null or acerto>total;
    update rpg9.acoes_cartas set defesa=detalhes||jsonb_build_object('modo',resposta,'total',total,'acertou',acertou,'por',auth.uid()),
        situacao=case when acertou then 'pendente' else 'dispensada' end,
        resolvida_em=case when not acertou then now() end,resolvida_por=case when not acertou then auth.uid() end
    where id=ataque.id;
    return rpg9.publicar_dado(p_sala.id,format('%s contra %s · %s · %s · Ataque %s · %s',
        ataque.personagem,ficha.nome,ataque.nome,trecho,acerto,
        case when acertou then 'Atingiu · Mestre confirma a consequência' else 'Defendeu' end));
end;
$$;

revoke all on function rpg9.alvo_de_ataque(public.salas,uuid),rpg9.dados_ataques(public.salas),
    rpg9.usar_cartas_interno(public.salas,jsonb,boolean),rpg9.responder_ataque(public.salas,jsonb) from public,anon,authenticated;

create or replace function rpg9.aplicar_consequencia(p_sala uuid,p_dados jsonb) returns void language plpgsql set search_path='' as $$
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
$$;

create or replace function rpg9.operar(p_sala uuid, p_acao text, p_dados jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala, true);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_id uuid;
    v_evento jsonb;
begin
    if v_sala.modo <> 'rpg9' or jsonb_typeof(p_dados) is distinct from 'object' then
        raise exception 'Operação indisponível nesta sala.';
    end if;
    if not v_mestre and p_acao in ('carta', 'vez', 'avancar', 'efeito', 'encerrar_efeito', 'visibilidade_efeito',
        'editar_condicao','ocorrencia','reembaralhar','criar_cena','editar_cena','salvar_teste_direcionado','liberar_teste_direcionado','cancelar_teste_direcionado','reacao','resolver_acao','descanso','criar_teste', 'liberar', 'rolar_npc', 'fechar_etapa',
        'criar_sessao', 'ativar_sessao', 'preparar_tarefa', 'nova_cena_acoes', 'categoria', 'regras_formacao', 'regras_mao', 'modo_preparo', 'modo_turnos', 'liberar_saque', 'revelar_carta', 'ocultar_carta') then
        raise exception 'Esta ação é reservada ao mestre.';
    end if;
    v_sala.turno_usuario:=rpg9.vez_da_cena(v_sala);
    if (p_acao='responder_ataque' or (p_acao='usar_cartas' and p_dados?'cena_id'))
        and ((p_dados->>'cena_id')::uuid is distinct from rpg9.cena_atual()
            or (p_dados->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(p_sala)) then
        raise exception 'A cena ou a sessão mudou. Abra a ação novamente.';
    end if;
    if p_acao in ('liberar_teste_direcionado','rolar_teste_direcionado','cancelar_teste_direcionado') then
        if (p_dados->>'cena_id')::uuid is distinct from rpg9.cena_atual()
            or (p_dados->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(p_sala) then
            raise exception 'A cena ou a sessão mudou. Abra o teste novamente.';
        end if;
        if rpg9.cena_atual() is not null and not exists(
            select from rpg9.cenas where id=rpg9.cena_atual() and estado='aberta'
                and sessao_id is not distinct from rpg9.sessao_ativa(p_sala)
        ) then raise exception 'Libere e abra a cena desta sessão para usar o teste.'; end if;
        if p_acao='liberar_teste_direcionado' and rpg9.cena_atual() is null and not rpg9.participa_cena(p_sala,auth.uid()) then
            raise exception 'Abra a cena dos participantes para liberar o teste.';
        end if;
        if not v_mestre and not rpg9.participa_cena(p_sala,auth.uid()) then
            raise exception 'Você está observando esta cena.';
        end if;
    end if;
    if p_acao in ('responder_ataque','usar_cartas','rolar','propor','rolar_teste','rolar_npc','avancar','vez','criar_teste','fechar_etapa','liberar','resolver_acao','reacao','liberar_saque','descanso')
        and ((not v_mestre and not rpg9.participa_cena(p_sala,auth.uid())) or (rpg9.cena_atual() is not null and not exists(
            select from rpg9.cenas where id=rpg9.cena_atual() and estado='aberta' and sessao_id is not distinct from rpg9.sessao_ativa(p_sala)))) then
        raise exception 'Você está observando esta cena. Somente os participantes da cena aberta podem agir.'; end if;
    if p_acao='vinculo' and not v_mestre and (rpg9.cena_atual() is not null or exists(select from rpg9.cenas c where c.sala_id=p_sala and c.estado='aberta' and c.sessao_id is not distinct from rpg9.sessao_ativa(p_sala)))
        and not rpg9.participa_cena(p_sala,auth.uid()) then raise exception 'Abra sua cena para movimentar cartas.'; end if;
    if p_acao in ('criar_teste', 'rolar') and (p_dados ? 'sessao_id')
        and (p_dados->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(p_sala) then
        raise exception 'O mestre mudou a sessão. Abra o formulário novamente.';
    end if;
    if p_acao in ('usar_cartas','rolar') and exists (
        select from rpg9.fichas where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid
            and tipo='jogador' and not formacao_confirmada and (v_mestre or dono_id=auth.uid())
    ) then raise exception 'Confirme a formação antes de usar a ficha em jogadas.'; end if;
    if p_acao in ('vez','avancar','modo_preparo') and not exists(
        select from rpg9.mesa_da_cena(p_sala) m where m.turnos_ativos
    ) then raise exception 'A contagem de turnos está pausada.'; end if;
    case p_acao
        when 'criar_cena','editar_cena' then v_id:=rpg9.gerir_cena(p_sala,p_acao,p_dados);
        when 'editar_condicao','ocorrencia' then perform rpg9.revisar_condicao(p_sala,p_acao,p_dados);
        when 'reembaralhar' then
            if not exists(select from rpg9.fichas where id=(p_dados->>'ficha_id')::uuid and sala_id=p_sala and revisao=(p_dados->>'revisao')::int) then raise exception 'A ficha mudou. Reabra o descarte.'; end if;
            update rpg9.vinculos set descartada=false where sala_id=p_sala and ficha_id=(p_dados->>'ficha_id')::uuid and descartada and quantidade>0;
            update rpg9.fichas set revisao=revisao+1 where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid;
        when 'responder_ataque' then v_evento:=rpg9.responder_ataque(v_sala,p_dados);
        when 'resolver_acao' then perform rpg9.aplicar_consequencia(p_sala,p_dados);
        when 'descanso' then
            if not rpg9.ficha_na_cena(p_sala,(p_dados->>'ficha_id')::uuid) or not exists(select from rpg9.fichas where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid and tipo<>'modelo') or coalesce(p_dados->>'reserva','') not in ('FV','FM','FE') or coalesce((p_dados->>'pontos')::int,0) not between 1 and 9999 then raise exception 'Escolha a ficha, a reserva e os pontos do descanso.'; end if;
            perform rpg9.controlar_efeito(p_sala,'efeito',jsonb_build_object('id',p_dados->'id','titulo','Descanso','alvos',jsonb_build_array(p_dados->'ficha_id'),
                'ajustes',jsonb_build_object('imediato',jsonb_build_object(p_dados->>'reserva',(p_dados->>'pontos')::int))));
        when 'reacao' then
            if not rpg9.ficha_na_cena(p_sala,(p_dados->>'ficha_id')::uuid) then raise exception 'Escolha uma ficha da cena.'; end if;
            if rpg9.cena_atual() is null then update rpg9.fichas set reacao=(p_dados->>'permitir')::boolean where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid;
            else update rpg9.elenco set reacao=(p_dados->>'permitir')::boolean where cena_id=rpg9.cena_atual() and ficha_id=(p_dados->>'ficha_id')::uuid; end if;
        when 'modo_turnos' then if rpg9.cena_atual() is null then perform rpg9.mudar_contagem(p_sala,p_dados); else perform rpg9.turno_nomeado(p_sala,p_acao,p_dados); end if;
        when 'liberar_saque' then v_id := rpg9.liberar_saque(p_sala,p_dados);
        when 'revelar_carta','ocultar_carta' then perform rpg9.revelar_carta(p_sala,p_acao,p_dados);
        when 'regras_mao' then perform rpg9.configurar_mao(p_sala,p_dados);
        when 'modo_preparo' then if rpg9.cena_atual() is null then perform rpg9.modo_preparo(p_sala,p_dados); else perform rpg9.turno_nomeado(p_sala,p_acao,p_dados); end if;
        when 'regras_formacao' then perform rpg9.configurar_formacao(p_sala,p_dados);
        when 'confirmar_formacao' then perform rpg9.confirmar_formacao(v_sala,p_dados);
        when 'salvar_teste_direcionado' then v_id := rpg9.salvar_teste_direcionado(p_sala,p_dados);
        when 'liberar_teste_direcionado' then v_evento := rpg9.liberar_teste_direcionado(p_sala,p_dados);
        when 'rolar_teste_direcionado','cancelar_teste_direcionado' then v_evento := rpg9.resolver_teste_direcionado(v_sala,p_acao,p_dados);
        when 'ficha' then
            v_id := rpg9.salvar_ficha(v_sala, p_dados);
            if p_dados->>'incluir_na_cena' is not null then
                if not v_mestre or p_dados->>'id' is not null or p_dados->>'tipo' is distinct from 'npc' then
                    raise exception 'Somente o mestre pode cadastrar e incluir um novo NPC na cena.';
                end if;
                perform rpg9.incluir_npc_na_cena(p_sala,(p_dados->>'incluir_na_cena')::uuid,v_id);
            end if;
        when 'categoria' then perform rpg9.salvar_categoria(p_sala, p_dados);
        when 'carta' then v_id := rpg9.salvar_carta(p_sala, p_dados);
        when 'vinculo' then perform rpg9.vincular(v_sala, p_dados);
        when 'vez' then if rpg9.cena_atual() is null then perform rpg9.controlar_turno(p_sala,p_acao,p_dados); else perform rpg9.turno_nomeado(p_sala,p_acao,p_dados); end if;
        when 'avancar' then
            if rpg9.cena_atual() is null then perform rpg9.controlar_turno(p_sala,p_acao,p_dados); else perform rpg9.turno_nomeado(p_sala,p_acao,p_dados); end if;
            update rpg9.fichas set passo=passo+1,reacao=false where sala_id=p_sala and tipo<>'modelo' and rpg9.ficha_na_cena(p_sala,id);
            update rpg9.elenco set reacao=false where cena_id=rpg9.cena_atual() and reacao;
            perform rpg9.aplicar_efeitos_do_turno(p_sala,(p_dados->>'turno')::integer+1);
            perform rpg9.sortear_do_monte(p_sala);
            update rpg9.fichas
            set pa = pa_turno, usos_cartas_turno = '{}'::jsonb, usos_categorias_turno = '{}'::jsonb, revisao = revisao + 1
            where sala_id = p_sala and tipo <> 'modelo' and rpg9.ficha_na_cena(p_sala,id)
                and (pa <> pa_turno or usos_cartas_turno <> '{}'::jsonb or usos_categorias_turno <> '{}'::jsonb);
        when 'nova_cena_acoes' then
            if rpg9.cena_atual() is not null then raise exception 'Crie outra cena no menu Cenas.'; end if;
            update rpg9.mesas set cena_acoes = cena_acoes + 1,
                inicio_turnos_cartas=case when inicio_turnos_cartas is not null then turno end
            where sala_id = p_sala and cena_acoes = (p_dados->>'cena_acoes')::integer;
            if not found then raise exception 'O mestre já iniciou outra cena.'; end if;
            delete from rpg9.cartas_em_jogo where sala_id=p_sala and cena_id is null;
            update rpg9.fichas set usos_cartas_cena = '{}'::jsonb, revisao = revisao + 1
            where sala_id = p_sala and usos_cartas_cena <> '{}'::jsonb;
        when 'efeito', 'encerrar_efeito', 'visibilidade_efeito' then perform rpg9.controlar_efeito(p_sala, p_acao, p_dados);
        when 'criar_sessao', 'ativar_sessao' then
            v_id := rpg9.sessao_ativa(p_sala);
            if v_id is distinct from rpg9.ativar_sessao(p_sala, p_acao, p_dados) then
                delete from rpg9.cartas_em_jogo where sala_id=p_sala and cena_id is null;
            end if;
            v_id := rpg9.sessao_ativa(p_sala);
        when 'preparar_tarefa' then v_id := rpg9.preparar_tarefa(p_sala, p_dados);
        when 'criar_teste' then v_id := rpg9.criar_teste(p_sala, p_dados);
        when 'propor' then perform rpg9.propor_jogada(p_sala, p_dados);
        when 'liberar' then perform rpg9.liberar_jogada(p_sala, p_dados);
        when 'rolar_teste', 'rolar_npc' then v_evento := rpg9.rolar_teste(v_sala, p_acao, p_dados);
        when 'fechar_etapa' then perform rpg9.fechar_etapa(p_sala, p_dados);
        when 'usar_cartas' then v_evento := rpg9.usar_cartas(v_sala, p_dados);
        when 'rolar' then return jsonb_build_object('evento', rpg9.rolar_avulso(v_sala, p_dados));
        else raise exception 'Operação RPG 9 desconhecida.';
    end case;
    perform realtime.send('{}'::jsonb, 'rpg9_alterado', 'mesa-' || p_sala::text, true);
    return jsonb_build_object('id', v_id, 'evento', v_evento);
end;
$$;

create or replace function rpg9.informacoes_cenas(p_sala public.salas) returns jsonb language sql stable set search_path='' as $$
    select jsonb_build_object('dados_bloqueados',p_sala.dado_modo='bloqueado','cena_id',rpg9.cena_atual(),'pode_agir_cena',
      case when p_sala.mestre_id=auth.uid() then rpg9.cena_atual() is null or exists(select from rpg9.cenas where id=rpg9.cena_atual() and estado='aberta'
          and sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)) else rpg9.participa_cena(p_sala.id,auth.uid()) end,
      'cenas',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'nome',c.nome,'estado',c.estado,'revisao',c.revisao,'sessao_id',c.sessao_id,
          'minha',exists(select from rpg9.elenco e join rpg9.fichas f on f.id=e.ficha_id where e.cena_id=c.id and e.participa and f.dono_id=auth.uid()),
          'fichas',case when p_sala.mestre_id=auth.uid() then array(select ficha_id from rpg9.elenco where cena_id=c.id and participa order by ficha_id) end)
          order by c.criada_em,c.id) from rpg9.cenas c where c.sala_id=p_sala.id and (c.estado<>'preparada' or p_sala.mestre_id=auth.uid())),'[]'::jsonb),
      'testes_pendentes',rpg9.pendencias_direcionadas(p_sala),
      'acoes_recentes',coalesce((select jsonb_agg(to_jsonb(i) order by i.criada_em desc) from (
          select a.id,a.personagem,a.nome,a.turno,a.custo,a.dados,a.consequencia,a.alvejado_id,a.defesa,a.situacao,a.criada_em,a.alvos from rpg9.acoes_cartas a
          where a.sala_id=p_sala.id and a.cena_id is not distinct from rpg9.cena_atual()
          and (a.cena_id is not null or a.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)) and (a.situacao='pendente' or a.id in (
            select u.id from rpg9.acoes_cartas u where u.sala_id=p_sala.id and u.cena_id is not distinct from rpg9.cena_atual()
              and (u.cena_id is not null or u.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)) order by u.criada_em desc limit 15))
       ) i),'[]'::jsonb)) || rpg9.dados_ataques(p_sala);
$$;

create or replace function rpg9.atualizar_acervo(p_sala uuid) returns void language plpgsql set search_path='' as $$
declare c record;
begin
    -- Atualiza só os exemplares reconhecíveis do kit e mantém a edição e as permissões da mesa.
    for c in select * from (values
        ('Espada de ronda','Ataque com A.','{"empunhar":true,"desgaste":"faixas","aparar":{"atributo":"F","pa":0},"consequencia":{"reserva_dano":"FV"}}'::jsonb),
        ('Golpe desarmado (soco ou chute)','Faça um ataque desarmado.','{"consequencia":{"reserva_dano":"FV"}}'),
        ('Arco de caça','Dispare com A','{"cargas":true,"consequencia":{"reserva_dano":"FV"}}'),
        ('Remo ferrado','Em alcance próximo','{"consequencia":{"reserva_dano":"FV"}}'),
        ('Sopro de brasa','Escolha um alvo visível','{"consequencia":{"reserva_dano":"FV"}}'),
        ('Dreno mágico','Toque uma criatura com FE','{"consequencia":{"reserva_dano":"FE","titulo":"Marca do dreno","texto":"A marca retém a energia drenada até ser desfeita."}}'),
        ('Atar','Use E contra','{"consequencia":{"titulo":"Pés presos","reaplicar":"renovar","texto":"Compare a potência com a FV atual antes de confirmar. Um aliado pode soltar o laço por 1 PA.","duracao":1,"publico":true}}'),
        ('Escudo de ferro','Defenda com F','{"reacao":true,"estrutura":15,"desgaste":"defesa","aparar":{"atributo":"F","bonus":2,"pa":0}}'),
        ('Último clique','Uma vez por cena','{"reacao":true}'),
        ('Juramento de vigia','Quando pedirem','{"reacao":true}'),
        ('Gazuas ressonantes','Encoste as hastes','{}'),
        ('Chave da corrente','No cadeado','{}'),
        ('Porta da casa de medição','F contra ND','{}')
    ) kit(nome,inicio,uso) loop
        update rpg9.cartas t set uso=rpg9.validar_uso(c.uso),revisao=t.revisao+1,
            pa=case when t.nome in ('Último clique','Juramento de vigia') then coalesce(t.pa,0) else t.pa end,
            max_usos_cena=case when t.nome='Último clique' then coalesce(t.max_usos_cena,1) else t.max_usos_cena end,
            rolar_acerto=case when t.nome in ('Gazuas ressonantes','Juramento de vigia') then true else t.rolar_acerto end,
            atributo_acerto=case when t.nome='Gazuas ressonantes' then coalesce(t.atributo_acerto,'P') when t.nome='Juramento de vigia' then coalesce(t.atributo_acerto,'D') else t.atributo_acerto end,
            bonus_acerto=case when t.nome='Gazuas ressonantes' and not t.rolar_acerto then 1 else t.bonus_acerto end
        where t.sala_id=p_sala and t.nome=c.nome and starts_with(t.texto,c.inicio) and t.uso='{}';
    end loop;
    for c in select id from rpg9.cartas t where t.sala_id=p_sala and t.nome='Espada de ronda' and t.uso?'empunhar'
            and not exists(select from rpg9.efeitos e where e.carta_id=t.id) loop
        perform rpg9.efeito_do_equipamento(p_sala,c.id,'{"F":1}');
    end loop;
    insert into rpg9.cartas(sala_id,nome,tipo,texto,pa,rolar_acerto,atributo_acerto,bonus_acerto,faixas,resultado_efeito,uso,publica)
    select p_sala,ex.nome,ex.tipo,ex.texto,ex.pa,ex.acerto,ex.atr,ex.bonus,ex.faixas,case when ex.faixas is not null then 'dano' end,rpg9.validar_uso(ex.uso),false
    from (values
      ('Bola de Fogo','Magia','Ao lançar, gaste 1 FE e teste P. Se acertar, o mestre aplica o dano à FV de quem foi atingido.',1,true,'P',0,array[3,6,9],'{"custo":{"FE":1},"consequencia":{"reserva_dano":"FV"}}'::jsonb),
      ('Míssil Mágico','Magia','Role o acerto com +2. Se atingir o alvo, aplique o dano à FV.',1,true,null,2,array[1,2,3],'{"consequencia":{"reserva_dano":"FV"}}'),
      ('Visão da Verdade','Técnica','Reaja a uma tentativa de enganar você. Teste P e peça ao mestre que narre o que percebeu.',1,true,'P',0,null,'{"reacao":true}'),
      ('Poção Vital','Item','Beba uma dose. O mestre confirma quem recupera até 2 FV, até a Base.',1,false,null,0,null,'{"destino":"consumir","consequencia":{"titulo":"Poção Vital","ajustes":{"imediato":{"FV":2}}}}'),
      ('Pó Cegante','Armadilha','Teste A ao lançar uma dose. Se acertar, o mestre pode aplicar Cegueira até a cura.',1,true,'A',0,null,'{"destino":"consumir","consequencia":{"titulo":"Cegueira","reaplicar":"renovar","ajustes":{"modificador":{"A":-4,"P":-4}},"publico":true}}'),
      ('Veneno do Vau','Armadilha','Use uma dose. Confirmada a exposição, o alvo perde 2 FV em cada um dos próximos três avanços.',1,false,null,0,null,'{"destino":"consumir","consequencia":{"titulo":"Veneno do Vau","reaplicar":"renovar","ajustes":{"por_turno":{"FV":-2}},"duracao":3,"publico":true}}'),
      ('Anel da Serenidade','Item','Ao vestir o anel, receba +1 em D. O bônus termina ao desequipá-lo.',0,false,null,0,null,'{"empunhar":true}')
    ) ex(nome,tipo,texto,pa,acerto,atr,bonus,faixas,uso) where not exists(select from rpg9.cartas t where t.sala_id=p_sala and lower(t.nome)=lower(ex.nome));
    for c in select id from rpg9.cartas t where t.sala_id=p_sala and t.nome='Anel da Serenidade' and t.texto like 'Ao vestir o anel,%'
        and not exists(select from rpg9.efeitos e where e.carta_id=t.id) loop perform rpg9.efeito_do_equipamento(p_sala,c.id,'{"D":1}'); end loop;
-- Completa somente os rótulos ausentes dos exemplos que têm as regras conhecidas.
update rpg9.cartas set alvo=coalesce(nullif(alvo,''),'1 alvo'),duracao=coalesce(nullif(duracao,''),'até a cura'),revisao=revisao+1
where sala_id=p_sala and nome='Pó Cegante' and starts_with(texto,'Teste A ao lançar uma dose.')
  and uso#>>'{consequencia,titulo}'='Cegueira' and (nullif(alvo,'') is null or nullif(duracao,'') is null);
update rpg9.cartas set alvo='você',revisao=revisao+1
where sala_id=p_sala and nome='Anel da Serenidade' and starts_with(texto,'Ao vestir o anel,') and nullif(alvo,'') is null;
end; $$;

create or replace function rpg9.criar_sala(p_nome_sala text, p_nome_jogador text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala jsonb := public.criar_sala(p_nome_sala, p_nome_jogador);
    v_id uuid := (v_sala->>'id')::uuid;
begin
    update public.salas set modo = 'rpg9' where id = v_id;
    insert into rpg9.mesas (sala_id) values (v_id) on conflict do nothing;

    insert into rpg9.cartas (sala_id, nome, tipo, texto, pa, faixas, atributo, publica)
    values
        (v_id, 'Espada de ronda', 'Arma', 'Ataque com A. Um acerto atinge a FV. Pode aparar um golpe físico compatível com F a 0 PA. Se igualar ou superar o ataque, detém o golpe. Num 1 natural ao aparar, reduza cada faixa em 1, até 0. A lâmina fica inutilizada se a faixa média chegar a 0.', 2, array[2,4,6], 'F', false),
        (v_id, 'Arco de caça', 'Arma', 'Dispare com A contra a defesa pertinente. Um acerto atinge a FV. O disparo exige um alvo ao alcance e gasta uma flecha.', 1, array[2,3,5], 'F', false),
        (v_id, 'Escudo de ferro', 'Proteção', 'Defenda com F + 2 contra um golpe físico que alcance o escudo. Se bloquear, o dano atinge a estrutura, que começa em 15. Ao chegar a 0, o escudo quebra e o excedente atinge a FV. Num 1 natural na defesa, reduza o bônus em 1, até 0.', 0, null, null, false),
        (v_id, 'Gazuas ressonantes', 'Item', 'Encoste as hastes num mecanismo que produza vibrações e use P + 1 para identificar os encaixes. Se decifrar a trava e ela for o único obstáculo, abra-a. É preciso alcançar o mecanismo e distinguir seu sinal.', 1, null, null, false),
        (v_id, 'Último clique', 'Técnica', 'Uma vez por cena, depois de rolar com gazuas e antes de aplicar o efeito, some +1 ao total se puder ficar em silêncio por um instante.', null, null, null, false),
        (v_id, 'Chave da corrente', 'Item', 'No cadeado da balsa, a chave solta a corrente sem teste. É preciso chegar ao cadeado e ter uma mão livre. Em turnos, girá-la custa 1 PA.', 1, null, null, false),
        (v_id, 'Dreno mágico', 'Magia', 'Toque uma criatura com FE e dispute E contra sua resposta. Um acerto atinge a FE. Se houver perda, uma marca retém os pontos drenados. Em lugar seguro, alguém com E pode gastar 1 PA para apagar a marca. Uma noite de repouso recupera os pontos retidos, até o máximo.', 2, array[1,2,4], 'E', false),
        (v_id, 'Atar', 'Magia', 'Use E contra uma defesa que possa impedir o laço. Após acertar, role a potência. Se superar a FV atual do alvo, prenda seus pés até o fim do seu próximo turno. Um aliado ao alcance pode soltá-lo por 1 PA. A FV fica intacta.', 2, array[1,3,5], 'A', false),
        (v_id, 'Porta da casa de medição', 'Outro', 'F contra ND 7 força a porta, faz barulho e racha a travessa. A trava vibrante pode ser aberta em silêncio com ND 9. O mestre anuncia o custo de insistir antes de uma nova tentativa.', null, null, null, false),
        (v_id, 'Juramento de vigia', 'Técnica', 'Quando pedirem a chave sob risco para a população, defenda com D. Na cena da balsa, o mestre pede +4 de margem acumulada. Empatar ou perder encerra a tentativa de quem tomou a iniciativa.', null, null, null, false),
        (v_id, 'Remo ferrado', 'Arma', 'Em alcance próximo, ataque com A. Um acerto atinge a FV. Um escudo pode interceptar o golpe.', 1, array[2,3,4], 'F', false),
        (v_id, 'Sopro de brasa', 'Técnica', 'Escolha um alvo visível ao alcance do sopro e ataque com E. Um acerto atinge a FV e acende material seco que o sopro atingir.', 2, array[4,6,8], null, false);

    insert into rpg9.fichas (sala_id, tipo, nome, nivel, atributos, forcas, pa, pa_turno, notas)
    select v_id, s.tipo, s.nome, s.nivel, s.atributos::jsonb, jsonb_build_object(
        'FV', jsonb_build_object('maximo', s.fv, 'atual', s.fv, 'limite', null),
        'FM', jsonb_build_object('maximo', s.fm, 'atual', s.fm, 'limite', null),
        'FE', jsonb_build_object('maximo', s.fe, 'atual', s.fe, 'limite', null)
    ), s.pa, s.pa, s.notas
    from (values
        ('modelo', 'Sophia', 1, '{"F":0,"A":3,"V":0,"I":1,"P":2,"D":-1,"E":-1,"C":1,"S":1}', 8, 6, 4, 2,
            'Ladra. Procura uma passagem seca para os vizinhos.'),
        ('npc', 'Ivo', 1, '{"F":1,"A":1,"V":1,"I":0,"P":1,"D":2,"E":0,"C":0,"S":0}', 8, 8, 2, 2,
            'Vigia. Guarda a chave da corrente da balsa.'),
        ('npc', 'Ogro do vau', 2, '{"F":3,"A":1,"V":2,"I":-1,"P":1,"D":0,"E":0,"C":-1,"S":0}', 16, 4, 2, 2,
            'Barqueiro. Segura a balsa com uma mão e o remo com a outra.'),
        ('npc', 'Dragão das telhas', 8, '{"F":7,"A":3,"V":5,"I":5,"P":4,"D":4,"E":6,"C":-2,"S":2}', 46, 42, 28, 4,
            'Coleciona os sinos de bronze das aldeias que o desafiaram.')
    ) as s(tipo, nome, nivel, atributos, fv, fm, fe, pa, notas);

    insert into rpg9.vinculos (sala_id, ficha_id, carta_id)
    select v_id, f.id, c.id
    from (values
        ('Sophia', 'Gazuas ressonantes'), ('Sophia', 'Último clique'),
        ('Ivo', 'Juramento de vigia'), ('Ivo', 'Chave da corrente'),
        ('Ogro do vau', 'Remo ferrado'), ('Dragão das telhas', 'Sopro de brasa')
    ) as kit(personagem, carta)
    join rpg9.fichas f on f.sala_id = v_id and f.nome = kit.personagem
    join rpg9.cartas c on c.sala_id = v_id and c.nome = kit.carta;

    update rpg9.cartas set limite_uso = 'livre' where sala_id = v_id and pa = 0;
    perform rpg9.criar_categorias_padrao(v_id);
    perform rpg9.incluir_golpe_desarmado(v_id);
    perform rpg9.configurar_ataques_de_exemplo(v_id);
    perform rpg9.atualizar_acervo(v_id);
    return v_sala || jsonb_build_object('modo', 'rpg9', 'papel', 'mestre');
end;
$$;

-- Completa somente os rótulos ausentes dos exemplos que têm as regras conhecidas.
update rpg9.cartas set alvo=coalesce(nullif(alvo,''),'1 alvo'),duracao=coalesce(nullif(duracao,''),'até a cura'),revisao=revisao+1
where nome='Pó Cegante' and starts_with(texto,'Teste A ao lançar uma dose.')
  and uso#>>'{consequencia,titulo}'='Cegueira' and (nullif(alvo,'') is null or nullif(duracao,'') is null);
update rpg9.cartas set alvo='você',revisao=revisao+1
where nome='Anel da Serenidade' and starts_with(texto,'Ao vestir o anel,') and nullif(alvo,'') is null;
