-- Tarefas direcionadas conservam o formato das outras tarefas da campanha.
alter table rpg9.tarefas add column teste_direcionado jsonb;

-- O lançamento copia a regra da tarefa. Editar a tarefa depois não altera testes já liberados.
create table rpg9.testes_direcionados (
    sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
    id uuid not null default gen_random_uuid(),
    lote uuid not null,
    chat_id uuid,
    ficha_id uuid not null,
    titulo text not null check (length(titulo) between 1 and 200),
    nd integer not null check (nd between 1 and 9999),
    regra jsonb not null,
    lancado_em timestamptz not null default clock_timestamp(),
    resolvido_em timestamptz,
    resolvido_por uuid,
    resultado jsonb,
    cancelado boolean not null default false,
    primary key (id),
    unique (sala_id, lote, ficha_id),
    foreign key (sala_id, chat_id) references rpg9.sessoes(sala_id, id) on delete cascade,
    foreign key (sala_id, ficha_id) references rpg9.fichas(sala_id, id) on delete cascade
);
create index testes_direcionados_pendentes on rpg9.testes_direcionados (sala_id, chat_id, lancado_em)
    where resolvido_em is null;
create index testes_direcionados_chat on rpg9.testes_direcionados (sala_id, chat_id);
create index testes_direcionados_ficha on rpg9.testes_direcionados (sala_id, ficha_id);
alter table rpg9.testes_direcionados enable row level security;
revoke all on rpg9.testes_direcionados from public, anon, authenticated;

create function rpg9.incluir_npc_na_cena(p_sala uuid, p_cena uuid, p_ficha uuid)
returns void language plpgsql set search_path = '' as $$
declare
    cena rpg9.cenas;
    fichas uuid[];
begin
    select * into cena from rpg9.cenas where sala_id = p_sala and id = p_cena
        and sessao_id is not distinct from rpg9.sessao_ativa(p_sala) and estado in ('preparada','aberta');
    if p_cena is distinct from rpg9.cena_atual() or cena.id is null then
        raise exception 'Abra uma cena ativa ou em preparação antes de cadastrar o NPC.';
    end if;
    select array_agg(ficha_id) into fichas from rpg9.elenco where cena_id = cena.id and participa;
    perform rpg9.gerir_cena(p_sala, 'editar_cena', jsonb_build_object(
        'id', cena.id, 'revisao', cena.revisao, 'nome', cena.nome, 'estado', cena.estado,
        'fichas', to_jsonb(array_append(coalesce(fichas, '{}'::uuid[]), p_ficha))
    ));
end;
$$;

create function rpg9.salvar_teste_direcionado(p_sala uuid, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    id_tarefa uuid := (p_dados->>'id')::uuid;
    titulo_tarefa text := trim(p_dados->>'titulo');
    nd_tarefa integer := (p_dados->>'nd')::integer;
    atributo text := p_dados->>'atributo';
    instrucao text := trim(coalesce(p_dados->>'instrucao', ''));
    bonus integer := coalesce((p_dados->>'bonus')::integer, 0);
    narrativa text := trim(coalesce(p_dados->>'narrativa', ''));
    duracao integer := (p_dados->>'duracao')::integer;
    ajustes jsonb := coalesce(p_dados->'ajustes', '{}');
    regra jsonb;
begin
    if coalesce(length(titulo_tarefa),0) not between 1 and 200 or coalesce(nd_tarefa,0) not between 1 and 9999
        or coalesce(atributo,'') not in ('F','A','V','I','P','D','E','C','S') or length(instrucao) > 1000
        or bonus not between -9999 and 9999 or length(narrativa) > 400
        or (duracao is not null and duracao not between 1 and 9999) then
        raise exception 'Confira nome, atributo, ND, bônus, instrução e consequência do teste.';
    end if;
    perform rpg9.validar_ajustes(ajustes,false);
    if duracao is not null and not ajustes ?| array['modificador','por_turno'] then
        raise exception 'Para usar duração em turnos, adicione um ajuste enquanto ativo ou a cada avanço.';
    end if;
    regra := jsonb_build_object('atributo', atributo, 'instrucao', instrucao, 'bonus', bonus,
        'narrativa', narrativa, 'duracao', duracao, 'ajustes', ajustes);

    if id_tarefa is null then
        insert into rpg9.tarefas(sala_id,titulo,modo,nd,teste_direcionado)
        values (p_sala,titulo_tarefa,'nd',nd_tarefa,regra) returning id into id_tarefa;
    else
        update rpg9.tarefas set titulo = titulo_tarefa, nd = nd_tarefa, teste_direcionado = regra
        where id = id_tarefa and sala_id = p_sala and teste_direcionado is not null;
        if not found then raise exception 'Escolha um teste direcionado desta campanha.'; end if;
    end if;
    return id_tarefa;
end;
$$;

create function rpg9.liberar_teste_direcionado(p_sala uuid, p_dados jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
    tarefa rpg9.tarefas;
    alvos uuid[];
    lote_teste uuid := (p_dados->>'lote')::uuid;
    participantes text;
begin
    if lote_teste is null or jsonb_typeof(p_dados->'fichas') is distinct from 'array' then
        raise exception 'Selecione os personagens para o teste.';
    end if;
    if exists(select from rpg9.testes_direcionados where sala_id = p_sala and lote = lote_teste) then return null; end if;
    select * into tarefa from rpg9.tarefas where id = (p_dados->>'tarefa_id')::uuid
        and sala_id = p_sala and teste_direcionado is not null;
    if not found then raise exception 'Escolha um teste direcionado desta campanha.'; end if;

    alvos := array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'fichas'));
    if cardinality(alvos) not between 1 and 50 or exists(
        select from unnest(alvos) alvo(id) where not exists(
            select from rpg9.fichas f where f.id = alvo.id and f.sala_id = p_sala
                and (f.tipo = 'npc' or (f.tipo = 'jogador' and f.formacao_confirmada
                    and exists(select from public.participantes p where p.sala_id = p_sala and p.usuario_id = f.dono_id)))
                and rpg9.ficha_na_cena(p_sala,f.id)
        )
    ) then raise exception 'Selecione de 1 a 50 NPCs ou personagens com ficha confirmada que participem desta cena.'; end if;

    insert into rpg9.testes_direcionados(sala_id,lote,chat_id,ficha_id,titulo,nd,regra)
    select p_sala,lote_teste,rpg9.chat_atual(p_sala),id,tarefa.titulo,tarefa.nd,tarefa.teste_direcionado from unnest(alvos) id;
    select string_agg(f.nome,', ' order by f.nome) into participantes from rpg9.fichas f where f.id = any(alvos);
    if length(participantes) > 450 then participantes := left(participantes,447) || '…'; end if;
    return rpg9.publicar_dado(p_sala, format('Teste liberado · %s · %s contra ND %s · %s',
        tarefa.titulo,tarefa.teste_direcionado->>'atributo',tarefa.nd,participantes)
        || coalesce(E'\n' || nullif(tarefa.teste_direcionado->>'instrucao',''), ''));
end;
$$;

create function rpg9.aplicar_falha_direcionada(p_sala uuid, p_ficha rpg9.fichas, p_teste rpg9.testes_direcionados)
returns text language plpgsql set search_path = '' as $$
declare
    ajustes jsonb := p_teste.regra->'ajustes';
    configurados jsonb := ajustes;
    narrativa text := p_teste.regra->>'narrativa';
    ausentes text[];
    linha text := coalesce(E'\n' || nullif(narrativa,''), '');
    efeito uuid := gen_random_uuid();
    numero integer;
begin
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

    perform rpg9.controlar_efeito(p_sala, 'efeito', jsonb_build_object(
        'id', efeito, 'titulo', 'Falha · ' || left(p_teste.titulo,72), 'texto', narrativa,
        'alvos', jsonb_build_array(p_ficha.id), 'ajustes', ajustes, 'duracao', p_teste.regra->'duracao', 'publico', true
    ));
    select e.numero into numero from rpg9.efeitos e where e.id = efeito;
    return linha || format(E'\nConsequência aplicada à ficha (E%s).', numero);
end;
$$;

create function rpg9.resolver_teste_direcionado(p_sala public.salas, p_acao text, p_dados jsonb)
returns jsonb language plpgsql set search_path = '' as $$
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
    falha text := '';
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
    if not mestre and p_sala.dado_modo = 'bloqueado' then raise exception 'Os dados estão bloqueados pelo mestre.'; end if;

    atributo := teste.regra->>'atributo';
    valor_atual := coalesce((ficha.atuais->>atributo)::integer, (ficha.atributos->>atributo)::integer);
    if valor_atual is null then raise exception 'Preencha o atributo % na ficha para fazer o teste.', atributo; end if;
    bonus := (teste.regra->>'bonus')::integer;
    forcas := rpg9.redutor(p_sala.id,ficha.id);
    select * into efeito from rpg9.ajuste_por_efeitos(p_sala.id,ficha.id,atributo);
    dado := floor(random()*10)::integer + 1;
    total := dado::bigint + valor_atual + bonus + efeito.delta + forcas;
    passou := total >= teste.nd;
    if not passou then falha := rpg9.aplicar_falha_direcionada(p_sala.id,ficha,teste); end if;

    update rpg9.testes_direcionados set resolvido_em = now(), resolvido_por = auth.uid(),
        resultado = jsonb_build_object('dado',dado,'atributo',valor_atual,'bonus',bonus,'efeitos',efeito.numeros,
            'ajuste_efeitos',efeito.delta,'redutor',forcas,'total',total,'sucesso',passou,'consequencia',trim(falha))
    where id = teste.id;

    return rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s · 1d10 → %s%s (%s atual)%s%s%s = %s · ND %s · %s',
        teste.titulo,ficha.nome,dado,rpg9.notacao_bonus(valor_atual),atributo,
        case when bonus <> 0 then rpg9.notacao_bonus(bonus) || ' (bônus do teste)' else '' end,
        rpg9.notacao_efeitos(efeito.delta,efeito.numeros),
        rpg9.nota_forcas(forcas),total,teste.nd,case when passou then 'Sucesso' else 'Falha' end) || falha);
end;
$$;

create function rpg9.pendencias_direcionadas(p_sala public.salas)
returns jsonb language sql stable set search_path = '' as $$
    select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'titulo',t.titulo,'nd',t.nd,
        'instrucao',t.regra->>'instrucao','atributo',t.regra->>'atributo','bonus',t.regra->'bonus',
        'ficha_id',f.id,'personagem',f.nome,'tipo',f.tipo,
        'na_cena',rpg9.ficha_na_cena(p_sala.id,f.id),
        'pode_rolar',(case when f.tipo='npc' then p_sala.mestre_id=auth.uid() else f.dono_id=auth.uid() end)
            and rpg9.ficha_na_cena(p_sala.id,f.id))
        order by t.lancado_em,f.nome,t.id),'[]')
    from rpg9.testes_direcionados t join rpg9.fichas f on f.sala_id=t.sala_id and f.id=t.ficha_id
    where t.sala_id=p_sala.id and t.chat_id is not distinct from rpg9.chat_atual(p_sala.id) and t.resolvido_em is null
      and (p_sala.mestre_id=auth.uid() or (f.dono_id=auth.uid() and rpg9.ficha_na_cena(p_sala.id,f.id)));
$$;

revoke all on function rpg9.incluir_npc_na_cena(uuid,uuid,uuid), rpg9.salvar_teste_direcionado(uuid,jsonb),
    rpg9.liberar_teste_direcionado(uuid,jsonb), rpg9.aplicar_falha_direcionada(uuid,rpg9.fichas,rpg9.testes_direcionados),
    rpg9.resolver_teste_direcionado(public.salas,text,jsonb), rpg9.pendencias_direcionadas(public.salas)
from public, anon, authenticated;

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
    if p_acao in ('usar_cartas','rolar','propor','rolar_teste','rolar_npc','avancar','vez','criar_teste','fechar_etapa','liberar','resolver_acao','reacao','liberar_saque','descanso')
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
          select a.id,a.personagem,a.nome,a.turno,a.custo,a.dados,a.consequencia,a.situacao,a.criada_em,a.alvos from rpg9.acoes_cartas a
          where a.sala_id=p_sala.id and a.cena_id is not distinct from rpg9.cena_atual()
          and (a.cena_id is not null or a.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)) and (a.situacao='pendente' or a.id in (
            select u.id from rpg9.acoes_cartas u where u.sala_id=p_sala.id and u.cena_id is not distinct from rpg9.cena_atual()
              and (u.cena_id is not null or u.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)) order by u.criada_em desc limit 15))
       ) i),'[]'::jsonb));
$$;

create or replace function public.mesa_exportar_campanha(p_sala uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
    sala public.salas := rpg9.acesso(p_sala);
    mestre boolean := sala.mestre_id=auth.uid();
    fichas jsonb;
    sistema jsonb := '{}'::jsonb;
begin
    if sala.modo='rpg9' then
        select coalesce(jsonb_agg(to_jsonb(f)-'sala_id' || jsonb_build_object(
            'cartas',rpg9.cartas_da_ficha(p_sala,f.id,mestre),
            'usos_cartas_turno',case when mestre then f.usos_cartas_turno else rpg9.sem_ids_ocultos(p_sala,f.id,f.usos_cartas_turno) end,
            'usos_cartas_cena',case when mestre then f.usos_cartas_cena else rpg9.sem_ids_ocultos(p_sala,f.id,f.usos_cartas_cena) end,
            'posicoes_cartas',coalesce((select jsonb_agg(to_jsonb(v)-array['sala_id','ficha_id'] order by v.carta_id)
                from rpg9.vinculos v where v.sala_id=p_sala and v.ficha_id=f.id
                    and (mestre or (rpg9.ficha_tem_carta(p_sala,f.id,v.carta_id) and not rpg9.monte_oculto(p_sala,f.id,v.carta_id)))),'[]'::jsonb)) order by lower(f.nome),f.id),'[]'::jsonb) into fichas
        from rpg9.fichas f where sala_id=p_sala and (mestre or dono_id=auth.uid() or tipo='modelo');

        sistema := jsonb_build_object('cartas',coalesce((
            select jsonb_agg(to_jsonb(c)-'sala_id' - case when mestre then array[]::text[] else array['disponivel_para'] end
                order by lower(c.nome),c.id)
            from rpg9.cartas c where c.sala_id=p_sala and (mestre or (not c.basica and rpg9.entregue(p_sala,c.id)) or (c.basica and exists(select from rpg9.fichas f where f.sala_id=p_sala and f.dono_id=auth.uid() and rpg9.pode_usar_basica(p_sala,f.id,c.id))))
        ),'[]'::jsonb));
        if mestre then
            sistema := sistema || jsonb_build_object(
                'tarefas',coalesce((select jsonb_agg(to_jsonb(t)-'sala_id' order by t.titulo,t.id) from rpg9.tarefas t where t.sala_id=p_sala),'[]'::jsonb),
                'testes',coalesce((select jsonb_agg((to_jsonb(t)-'sala_id') || jsonb_build_object(
                    'jogadas',coalesce((select jsonb_agg(to_jsonb(j)-'teste_id' order by j.etapa,j.lado,j.id)
                        from rpg9.jogadas j where j.teste_id=t.id),'[]'::jsonb)) order by t.created_at,t.id)
                    from rpg9.testes t where t.sala_id=p_sala),'[]'::jsonb),
                'testes_direcionados',coalesce((select jsonb_agg(to_jsonb(d)-'sala_id' order by d.lancado_em,d.id)
                    from rpg9.testes_direcionados d where d.sala_id=p_sala),'[]'::jsonb),
                'bloqueios_cartas',coalesce((select jsonb_agg(to_jsonb(b)-'sala_id' order by b.carta_id,b.ficha_id)
                    from rpg9.bloqueios_cartas b where b.sala_id=p_sala),'[]'::jsonb),
                'entregas',coalesce((select jsonb_agg(to_jsonb(d)-'sala_id' order by d.carta_id,d.ficha_id)
                    from rpg9.destinos_carta d where d.sala_id=p_sala),'[]'::jsonb)
            );
        end if;
    else
        if sala.modo='gurps' then
            select coalesce(jsonb_agg(to_jsonb(f)-'sala_id' order by f.dados->>'nome',f.id),'[]'::jsonb)
            into fichas from gurps.fichas f where sala_id=p_sala and (mestre or dono_id=auth.uid());
        else
            select coalesce(jsonb_agg(to_jsonb(f)-'sala_id' order by lower(f.nome),f.id),'[]'::jsonb)
            into fichas from mesa.fichas f where sala_id=p_sala and (mestre or dono_id=auth.uid());
        end if;
        sistema := jsonb_build_object('acoes',coalesce((
            select jsonb_agg(to_jsonb(a)-'sala_id' order by a.criada_em,a.id) from mesa.acoes a
            where a.sala_id=p_sala and (mestre or (not a.modelo and auth.uid()=any(a.jogadores)))
        ),'[]'::jsonb));
    end if;

    return jsonb_build_object(
        'formato','rpg-online.campanha','versao',1,'exportado_em',statement_timestamp(), 'acesso',case when mestre then 'mestre' else 'jogador' end,
        'sala',to_jsonb(sala)-'codigo_convite',
        'mesa',(select to_jsonb(m)-'sala_id' from rpg9.mesas m where m.sala_id=p_sala),
        'sessoes',coalesce((select jsonb_agg(to_jsonb(s)-'sala_id' order by s.created_at,s.id)
            from rpg9.sessoes s where s.sala_id=p_sala and not exists(select from rpg9.cenas c where c.id=s.id)),'[]'::jsonb),
        'participantes',coalesce((select jsonb_agg(to_jsonb(p)-'sala_id' order by p.nome)
            from public.participantes p where p.sala_id=p_sala and (mestre or p.usuario_id=auth.uid())),'[]'::jsonb),
        'efeitos',coalesce((select jsonb_agg(to_jsonb(e)-'sala_id' order by e.created_at,e.id)
            from rpg9.efeitos e where e.sala_id=p_sala and (sala.modo<>'rpg9' or rpg9.pode_ler_efeito(sala,e))),'[]'::jsonb),
        'efeitos_alvos',coalesce((select jsonb_agg(to_jsonb(a)-'sala_id' order by a.efeito_id,a.ficha_id)
            from rpg9.efeitos_alvos a join rpg9.efeitos e on e.sala_id=a.sala_id and e.id=a.efeito_id
            join rpg9.fichas f on f.sala_id=a.sala_id and f.id=a.ficha_id
            where a.sala_id=p_sala and (mestre or f.dono_id=auth.uid())), '[]'::jsonb),
        'fichas',fichas,
        'pinos',case when mestre then coalesce((
            select jsonb_agg(to_jsonb(p)-'sala_id' order by p.ficha_id) from rpg9.pinos p where p.sala_id=p_sala
        ),'[]'::jsonb) else rpg9.estado_cena(p_sala)->'pinos' end,
        'cenas',case when sala.modo='rpg9' then rpg9.informacoes_cenas(sala)->'cenas' end,
        'elencos',case when mestre then (select coalesce(jsonb_agg(to_jsonb(e)),'[]') from rpg9.elenco e where e.sala_id=p_sala) end,
        'estado_cenas',case when mestre then (select coalesce(jsonb_agg(to_jsonb(c)),'[]') from rpg9.cenas c where c.sala_id=p_sala) end,
        'cartas_reveladas',case when mestre then (select coalesce(jsonb_agg(to_jsonb(j)),'[]') from rpg9.cartas_em_jogo j where j.sala_id=p_sala) end,
        'acoes_cartas',case when mestre then (select coalesce(jsonb_agg(to_jsonb(a)),'[]') from rpg9.acoes_cartas a where a.sala_id=p_sala) end,
        'midias',coalesce((select jsonb_agg(jsonb_build_object('caminho',a.caminho,'cena_id',a.cena_id,'ficha_id',a.ficha_id) order by a.caminho)
            from rpg9.midia a where a.sala_id=p_sala and a.estado='ativa' and (mestre or rpg9.pode_ler_midia(a.caminho))
        ),'[]'::jsonb)
    ) || sistema;
end;
$$;
