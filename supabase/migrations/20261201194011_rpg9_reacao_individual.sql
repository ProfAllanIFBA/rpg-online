-- Uma autorização de reação vale para uma carta em modo Individual. O bloqueio geral continua prevalecendo.
create or replace function rpg9.usar_cartas(p_sala public.salas, p_dados jsonb)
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
    equipamento rpg9.vinculos; parcela record; total integer; q integer; destino text; autorizada boolean;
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
    if v_reacao and not v_mestre then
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
            v_dados:=rpg9.dados_da_carta(v_carta,v_ficha,coalesce((v_acao->>'bonus')::integer,0));
            v_linha:=v_linha||(v_dados->>'texto');
            if v_aparar and v_carta.uso?'desgaste' and (v_dados->>'d10_acerto')::int=1 and equipamento.carta_id is not null then
                update rpg9.vinculos set desgaste=least(9999,desgaste+1) where ficha_id=v_ficha.id and carta_id=v_carta.id returning desgaste into q;
                v_dados:=v_dados||jsonb_build_object('desgaste',q); v_linha:=v_linha||' · Desgaste do equipamento: '||q;
            end if;
        end if;
        if v_reacao then v_linha:=v_linha||case when v_aparar then ' · Aparar' else ' · Reação' end; end if;
        insert into rpg9.cartas_em_jogo(sala_id,cena_id,ficha_id,carta_id,por_uso) values(p_sala.id,rpg9.cena_atual(),v_ficha.id,v_carta.id,true)
            on conflict(sala_id,cena_id,ficha_id,carta_id) do update set por_uso=true;
        insert into rpg9.acoes_cartas(sala_id,cena_id,sessao_id,turno,ficha_id,carta_id,personagem,nome,custo,dados,consequencia,situacao)
            values(p_sala.id,rpg9.cena_atual(),v_mesa.sessao_ativa_id,v_mesa.turno,v_ficha.id,v_carta.id,v_ficha.nome,v_carta.nome,
            jsonb_build_object('PA',coalesce(v_custo_carta,0))||case when v_aparar then '{}'::jsonb else coalesce(v_carta.uso->'custo','{}') end,
            v_dados||jsonb_build_object('reacao',v_reacao),v_consequencia,case when v_consequencia='{}' then 'registrada' else 'pendente' end);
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
    if rpg9.cena_atual() is not null then update rpg9.elenco set usos=v_usos_na_cena,reacao=case when v_reacao then false else reacao end
        where cena_id=rpg9.cena_atual() and ficha_id=v_ficha.id; end if;
    update rpg9.fichas
    set reacao=case when v_reacao and rpg9.cena_atual() is null then false else reacao end,pa = pa - v_custo, usos_cartas_turno = v_usos_por_carta, usos_cartas_cena = case when rpg9.cena_atual() is null then v_usos_na_cena else usos_cartas_cena end,
        usos_categorias_turno = v_categorias_turno, revisao = revisao + 1
    where sala_id = p_sala.id and id = v_ficha.id;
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

create or replace function rpg9.informacoes_cenas(p_sala public.salas) returns jsonb language sql stable set search_path='' as $$
    select jsonb_build_object('dados_bloqueados',p_sala.dado_modo='bloqueado','cena_id',rpg9.cena_atual(),'pode_agir_cena',
      case when p_sala.mestre_id=auth.uid() then rpg9.cena_atual() is null or exists(select from rpg9.cenas where id=rpg9.cena_atual() and estado='aberta'
          and sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)) else rpg9.participa_cena(p_sala.id,auth.uid()) end,
      'cenas',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'nome',c.nome,'estado',c.estado,'revisao',c.revisao,'sessao_id',c.sessao_id,
          'minha',exists(select from rpg9.elenco e join rpg9.fichas f on f.id=e.ficha_id where e.cena_id=c.id and e.participa and f.dono_id=auth.uid()),
          'fichas',case when p_sala.mestre_id=auth.uid() then array(select ficha_id from rpg9.elenco where cena_id=c.id and participa order by ficha_id) end)
          order by c.criada_em,c.id) from rpg9.cenas c where c.sala_id=p_sala.id and (c.estado<>'preparada' or p_sala.mestre_id=auth.uid())),'[]'::jsonb),
      'acoes_recentes',coalesce((select jsonb_agg(to_jsonb(i) order by i.criada_em desc) from (
          select a.id,a.personagem,a.nome,a.turno,a.custo,a.dados,a.consequencia,a.situacao,a.criada_em,a.alvos from rpg9.acoes_cartas a
          where a.sala_id=p_sala.id and a.cena_id is not distinct from rpg9.cena_atual()
          and (a.cena_id is not null or a.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)) and (a.situacao='pendente' or a.id in (
            select u.id from rpg9.acoes_cartas u where u.sala_id=p_sala.id and u.cena_id is not distinct from rpg9.cena_atual()
              and (u.cena_id is not null or u.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)) order by u.criada_em desc limit 15))
       ) i),'[]'::jsonb));
$$;
