create function rpg9.validar_teste_direcionado(p_dados jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
    titulo_tarefa text := trim(p_dados->>'titulo');
    nd_tarefa integer := (p_dados->>'nd')::integer;
    atributo text := p_dados->>'atributo';
    instrucao text := trim(coalesce(p_dados->>'instrucao', ''));
    bonus integer := coalesce((p_dados->>'bonus')::integer, 0);
    sucesso text := trim(coalesce(p_dados->>'sucesso', ''));
    narrativa text := trim(coalesce(p_dados->>'narrativa', ''));
    duracao integer := (p_dados->>'duracao')::integer;
    ajustes jsonb := coalesce(p_dados->'ajustes', '{}');
begin
    if coalesce(length(titulo_tarefa),0) not between 1 and 200 or coalesce(nd_tarefa,0) not between 1 and 9999
        or coalesce(atributo,'') not in ('F','A','V','I','P','D','E','C','S') or length(instrucao) > 1000
        or bonus not between -9999 and 9999 or length(narrativa) > 400 or length(sucesso) > 400
        or (duracao is not null and duracao not between 1 and 9999) then
        raise exception 'Confira nome, atributo, ND, bônus, instrução e consequência do teste.';
    end if;
    perform rpg9.validar_ajustes(ajustes,false);
    if duracao is not null and not ajustes ?| array['modificador','por_turno'] then
        raise exception 'Para usar duração em turnos, adicione um ajuste enquanto ativo ou a cada avanço.';
    end if;
    return jsonb_build_object('atributo', atributo, 'instrucao', instrucao, 'bonus', bonus,
        'sucesso', sucesso, 'narrativa', narrativa, 'duracao', duracao, 'ajustes', ajustes);
end;
$$;
revoke all on function rpg9.validar_teste_direcionado(jsonb) from public, anon, authenticated;

create or replace function rpg9.salvar_teste_direcionado(p_sala uuid, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    id_tarefa uuid := (p_dados->>'id')::uuid;
    titulo_tarefa text := trim(p_dados->>'titulo');
    nd_tarefa integer := (p_dados->>'nd')::integer;
    regra jsonb := rpg9.validar_teste_direcionado(p_dados);
begin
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

create or replace function rpg9.liberar_teste_direcionado(p_sala uuid, p_dados jsonb)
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
    if p_dados ? 'teste' then
        if jsonb_typeof(p_dados->'teste') is distinct from 'object' then
            raise exception 'Informe a regra do teste.';
        end if;
        tarefa.teste_direcionado := rpg9.validar_teste_direcionado(p_dados->'teste');
        tarefa.titulo := trim(p_dados->'teste'->>'titulo');
        tarefa.nd := (p_dados->'teste'->>'nd')::integer;
    else
        select * into tarefa from rpg9.tarefas where id = (p_dados->>'tarefa_id')::uuid
            and sala_id = p_sala and teste_direcionado is not null;
        if not found then raise exception 'Escolha um teste direcionado desta campanha.'; end if;
    end if;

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

create or replace function rpg9.resolver_teste_direcionado(p_sala public.salas, p_acao text, p_dados jsonb)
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
    dado := floor(random()*10)::integer + 1;
    total := dado::bigint + valor_atual + bonus + efeito.delta + forcas;
    passou := total >= teste.nd;
    if passou then
        desfecho := coalesce(E'\n' || nullif(teste.regra->>'sucesso',''), '');
    else
        desfecho := rpg9.aplicar_falha_direcionada(p_sala.id,ficha,teste);
    end if;

    update rpg9.testes_direcionados set resolvido_em = now(), resolvido_por = auth.uid(),
        resultado = jsonb_build_object('dado',dado,'atributo',valor_atual,'bonus',bonus,'efeitos',efeito.numeros,
            'ajuste_efeitos',efeito.delta,'redutor',forcas,'total',total,'sucesso',passou,'consequencia',case when not passou then trim(desfecho) else '' end)
    where id = teste.id;

    return rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s · 1d10 → %s%s (%s atual)%s%s%s = %s · ND %s · %s',
        teste.titulo,ficha.nome,dado,rpg9.notacao_bonus(valor_atual),atributo,
        case when bonus <> 0 then rpg9.notacao_bonus(bonus) || ' (bônus do teste)' else '' end,
        rpg9.notacao_efeitos(efeito.delta,efeito.numeros),
        rpg9.nota_forcas(forcas),total,teste.nd,case when passou then 'Sucesso' else 'Falha' end) || desfecho);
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
    -- A pendência bloqueia outras jogadas com dado no mesmo chat. O mestre ainda pode cancelar o teste.
    if not v_mestre and (
        p_acao in ('rolar', 'propor', 'rolar_teste')
        or (p_acao = 'usar_cartas' and jsonb_path_exists(p_dados, '$.acoes[*] ? (@.rolar == true || @.rolar == "true")'))
    ) and rpg9.pendencias_direcionadas(v_sala) @> '[{"pode_rolar":true}]'::jsonb then
        raise exception 'Realize o teste pendente no chat para liberar as outras rolagens.';
    end if;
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
