-- Uma recuperação programada usa o mesmo vencimento por ficha do efeito original.
alter table rpg9.efeitos_alvos add column recuperacao_agendada boolean not null default false;

create or replace function rpg9.validar_recuperacao_condicao(regra jsonb) returns void
language plpgsql immutable set search_path='' as $$
declare
    teste jsonb:=regra->'escape';
    ajuda jsonb:=regra->'ajuda_teste';
begin
    if regra?'tipo_condicao' and (jsonb_typeof(regra->'tipo_condicao')<>'string'
        or regra->>'tipo_condicao' !~ '^[a-z0-9-]{1,60}$') then
        raise exception 'Use até 60 letras minúsculas, números ou hífens para o tipo da condição.';
    end if;
    if regra?'ajuda_pa' and (regra->'ajuda_pa')::text !~ '^(0|[1-9][0-9]{0,3})$' then
        raise exception 'Informe um custo de ajuda de 0 a 9.999 PA.';
    end if;
    if regra?'ajuda_teste' and (not regra?'ajuda_pa' or jsonb_typeof(ajuda)<>'object'
        or ajuda-array['atributo','nd']<>'{}'
        or coalesce(ajuda->>'atributo','') not in ('F','A','V','I','P','D','E','C','S')
        or coalesce((case when ajuda?'nd' then ajuda->'nd' else teste->'nd' end)::text,'') !~ '^[1-9][0-9]{0,3}$') then
        raise exception 'Configure o atributo e a ND da ajuda externa, ou use a ND do escape.';
    end if;
    if regra?'ajuda_turnos' and (not regra?'ajuda_pa' or (regra->'ajuda_turnos')::text !~ '^(0|[1-9][0-9]{0,3})$') then
        raise exception 'Configure a ajuda externa e informe de 0 a 9.999 turnos para a recuperação.';
    end if;
    if regra?'escape' and (jsonb_typeof(teste)<>'object' or teste-array['atributo','nd','pa','limite']<>'{}'
        or coalesce(teste->>'atributo','') not in ('F','A','V','I','P','D','E','C','S')
        or coalesce((teste->'nd')::text,'') !~ '^[1-9][0-9]{0,3}$'
        or coalesce((teste->'pa')::text,'') !~ '^(0|[1-9][0-9]{0,3})$'
        or coalesce((teste->'limite')::text,'') !~ '^[1-9][0-9]{0,3}$') then
        raise exception 'Configure atributo, ND, custo em PA e limite de tentativas do escape.';
    end if;
end $$;

create or replace function rpg9.recuperar_condicao(sala public.salas, acao text, dados jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
    mestre boolean:=sala.mestre_id=auth.uid();
    ficha rpg9.fichas;
    alvo rpg9.fichas;
    efeito rpg9.efeitos;
    mesa rpg9.mesas:=rpg9.mesa_da_cena(sala.id);
    pedido_id uuid:=(dados->>'pedido')::uuid;
    anterior rpg9.recuperacoes_condicao;
    ficha_id uuid:=(dados->>'ficha_id')::uuid;
    alvo_id uuid:=case when acao='escapar_condicao' then ficha_id else (dados->>'alvo_id')::uuid end;
    efeito_id uuid:=(dados->>'efeito_id')::uuid;
    escapando boolean:=acao='escapar_condicao';
    teste jsonb;
    ajuda_turnos integer:=0;
    restam integer;
    desfecho text;
    custo integer;
    tentativas integer;
    atributo text;
    valor integer;
    nd integer;
    faces integer;
    dado integer;
    forcas integer;
    ajuste record;
    total bigint;
    sucesso boolean:=true;
    mensagem text;
    nome_condicao text;
    avisos text[];
begin
    if pedido_id is null then raise exception 'Reabra a ação para gerar um pedido.'; end if;
    select * into anterior from rpg9.recuperacoes_condicao r where r.sala_id=sala.id and r.pedido=pedido_id;
    if found then
        if anterior.usuario_id=auth.uid() and anterior.acao=acao and anterior.efeito_id=efeito_id
            and anterior.ficha_id=ficha_id and anterior.alvo_id=alvo_id then return null; end if;
        raise exception 'Pedido de recuperação já utilizado.';
    end if;
    if (dados->>'turno')::int is distinct from mesa.turno
        or (dados->>'turnos_ativos')::boolean is distinct from mesa.turnos_ativos then
        raise exception 'O turno ou a contagem mudou. Reabra a ação.';
    end if;
    if not mestre and (sala.dado_modo='bloqueado' or (sala.dado_modo='individual' and not exists(
        select from public.participantes p where p.sala_id=sala.id and p.usuario_id=auth.uid() and p.dado_autorizado
    )) or (sala.turno_usuario is not null and sala.turno_usuario<>auth.uid())) then
        raise exception 'Aguarde o mestre liberar a sua vez.';
    end if;
    select * into ficha from rpg9.fichas f where f.sala_id=sala.id and f.id=ficha_id and f.tipo<>'modelo'
        and (mestre or f.dono_id=auth.uid()) and (f.tipo='npc' or f.formacao_confirmada)
        and rpg9.ficha_na_cena(sala.id,f.id) for no key update;
    if not found then raise exception 'Ficha indisponível para esta ação.'; end if;
    select * into alvo from rpg9.fichas f where f.sala_id=sala.id and f.id=alvo_id and f.tipo<>'modelo'
        and rpg9.ficha_na_cena(sala.id,f.id);
    if not found then raise exception 'Escolha um alvo desta cena.'; end if;
    select e.* into efeito from rpg9.efeitos_ativos_da_ficha(sala.id,alvo_id) e
    where e.id=efeito_id and e.carta_id is null;
    if not found then raise exception 'A condição escolhida já não está ativa nessa ficha.'; end if;
    if (dados->>'revisao')::int is distinct from efeito.revisao_condicao then
        raise exception 'A condição mudou. Reabra a ação.';
    end if;
    nome_condicao:=rpg9.rotulo_condicao_publico(efeito,alvo_id);
    if acao='escapar_condicao' then
        teste:=efeito.restricoes->'escape';
        if teste is null then raise exception 'A condição não tem teste de escape.'; end if;
        tentativas:=rpg9.tentativas_de_escape(efeito.id,alvo_id);
        if tentativas >= (teste->>'limite')::int then raise exception 'Limite de tentativas atingido.'; end if;
        if (dados->>'tentativas')::int is distinct from tentativas then
            raise exception 'As tentativas mudaram. Reabra a ficha.';
        end if;
        custo:=(teste->>'pa')::int;
        -- A condição escolhida pode impedir testes comuns e ainda assim permitir o seu escape.
        perform rpg9.conferir_condicao_ignorando(sala.id,ficha.id,'teste',null,false,efeito.id);
    else
        if alvo.id=ficha.id or not efeito.restricoes?'ajuda_pa' or (not mestre and not (
            efeito.publico and exists(select from rpg9.pinos_contexto(sala.id) p where p.ficha_id=alvo.id and p.visivel)
        )) then raise exception 'A condição não permite ajuda de outro personagem.'; end if;
        custo:=(efeito.restricoes->>'ajuda_pa')::int;
        if exists(select from rpg9.efeitos_alvos a where a.efeito_id=efeito.id and a.ficha_id=alvo_id
            and a.recuperacao_agendada) then
            raise exception 'A recuperação desse alvo já está agendada.';
        end if;
        ajuda_turnos:=coalesce((efeito.restricoes->>'ajuda_turnos')::int,0);
        if ajuda_turnos>0 and not mesa.turnos_ativos then
            raise exception 'Retome a contagem de turnos para usar esta ajuda.';
        end if;
        teste:=efeito.restricoes->'ajuda_teste';
        if teste is not null then
            if not mestre and rpg9.pendencias_direcionadas(sala.id) @> '[{"pode_rolar":true}]'::jsonb then
                raise exception 'Realize o teste pendente no chat para liberar as outras rolagens.';
            end if;
            perform rpg9.conferir_condicao(sala.id,ficha.id,'teste');
        end if;
        perform rpg9.conferir_condicao(sala.id,ficha.id,'usar');
    end if;
    if not mesa.turnos_ativos then custo:=0; end if;
    if custo>0 and custo>greatest(0,ficha.pa::bigint+rpg9.ajuste_pa_condicoes(sala.id,ficha.id)
        -rpg9.pa_de_protecao(sala.id,ficha.id)) then
        raise exception 'PA insuficiente. Esta ação custa % PA.',custo;
    end if;
    if teste is not null then
        atributo:=teste->>'atributo';
        nd:=coalesce((teste->>'nd')::int,(efeito.restricoes#>>'{escape,nd}')::int);
        valor:=coalesce((ficha.atuais->>atributo)::int,(ficha.atributos->>atributo)::int);
        if valor is null then raise exception 'Preencha o atributo % na ficha para fazer o teste.',atributo; end if;
        select * into ajuste from rpg9.ajuste_por_efeitos(sala.id,ficha.id,atributo);
        faces:=rpg9.dado_faces();
        dado:=rpg9.rolar_dx(faces);
        forcas:=rpg9.redutor(sala.id,ficha.id);
        total:=dado::bigint+valor+ajuste.delta+forcas;
        sucesso:=total>=nd;
    end if;

    if sucesso then
        if ajuda_turnos=0 then
            if not rpg9.encerrar_condicao_alvo(efeito,alvo_id) then raise exception 'A condição já foi encerrada.'; end if;
        else
            update rpg9.efeitos_alvos a
                set expira_passo=least(a.expira_passo,alvo.passo+ajuda_turnos), recuperacao_agendada=true
            where a.efeito_id=efeito.id and a.ficha_id=alvo_id
            returning a.expira_passo-alvo.passo into strict restam;
        end if;
    end if;
    desfecho:=case when not sucesso then 'Falha, condição mantida'
        when restam is not null then format('Sucesso, recuperação em %s turno(s)',restam)
        else 'Sucesso, condição encerrada' end;
    if teste is not null then
        mensagem:=format('🎲 %s · %s · 1d%s → %s%s (%s atual)%s%s = %s · ND %s · %s',
            case when escapando then 'Escapar' else 'Ajuda' end,
            case when escapando then ficha.nome||' · '||nome_condicao
                else format('%s ajudou %s · %s',ficha.nome,alvo.nome,nome_condicao) end,
            faces,dado,rpg9.notacao_bonus(valor),atributo,
            rpg9.notacao_efeitos(ajuste.delta,ajuste.numeros),rpg9.nota_forcas(forcas),total,nd,desfecho);
        if escapando then
            mensagem:=mensagem||format(' · Tentativa %s/%s',tentativas+1,teste->>'limite');
        end if;
    elsif restam is not null then
        mensagem:=format('Ajuda · %s ajudou %s · %s · Recuperação em %s turno(s).',ficha.nome,alvo.nome,nome_condicao,restam);
    else
        mensagem:=format('Ajuda · %s encerrou %s em %s.',ficha.nome,nome_condicao,alvo.nome);
    end if;
    if custo>0 then
        update rpg9.fichas set pa=pa-custo,revisao=revisao+1 where id=ficha.id;
    end if;
    insert into rpg9.recuperacoes_condicao(sala_id,pedido,efeito_id,ficha_id,alvo_id,usuario_id,acao,pa,sucesso)
    values(sala.id,pedido_id,efeito_id,ficha_id,alvo_id,auth.uid(),acao,custo,sucesso);
    if teste is not null then
        avisos:=rpg9.disparar_gatilhos(sala.id,'natural',
            (case when escapando then 'escape/' else 'ajuda/' end)||pedido_id,ficha.id,null,null,dado,faces);
        if cardinality(avisos)>0 then mensagem:=mensagem||E'\nGatilhos · '||array_to_string(avisos,', '); end if;
    end if;
    return rpg9.publicar_dado(sala.id,mensagem||format(' · %s PA',custo));
end $$;

create or replace function pg_temp.rpg9_integrar_ajuda(rotina regprocedure, antes text, depois text) returns void
language plpgsql as $$
declare definicao text:=pg_get_functiondef(rotina);
begin
    if (length(definicao)-length(replace(definicao,antes,'')))/length(antes)<>1 then
        raise exception 'Ponto de integração inesperado em %: %',rotina,antes;
    end if;
    execute replace(definicao,antes,depois);
end $$;

select pg_temp.rpg9_integrar_ajuda('rpg9.validar_restricoes(jsonb)',
$antes$'escape','tipo_condicao','ajuda_pa']$antes$,
$depois$'escape','tipo_condicao','ajuda_pa','ajuda_teste','ajuda_turnos']$depois$);
select pg_temp.rpg9_integrar_ajuda('rpg9.revisar_condicao(uuid,text,jsonb)',
$antes$(p_dados->'recuperacao_condicao')-array['escape','tipo_condicao','ajuda_pa']$antes$,
$depois$(p_dados->'recuperacao_condicao')-array['escape','tipo_condicao','ajuda_pa','ajuda_teste','ajuda_turnos']$depois$);
select pg_temp.rpg9_integrar_ajuda('rpg9.revisar_condicao(uuid,text,jsonb)',
$antes$(recuperacao-array['escape','tipo_condicao','ajuda_pa'])$antes$,
$depois$(recuperacao-array['escape','tipo_condicao','ajuda_pa','ajuda_teste','ajuda_turnos'])$depois$);
select pg_temp.rpg9_integrar_ajuda('rpg9.revisar_condicao(uuid,text,jsonb)',
$antes$set expira_passo=excluded.expira_passo where renovar and not efeitos_alvos.encerrado$antes$,
$depois$set expira_passo=excluded.expira_passo,recuperacao_agendada=false where renovar and not efeitos_alvos.encerrado$depois$);
select pg_temp.rpg9_integrar_ajuda('rpg9.detalhes_do_efeito(rpg9.efeitos,integer,boolean)',
$antes$'encerrado',a.encerrado or p_efeito.fim_manual,$antes$,
$depois$'encerrado',a.encerrado or p_efeito.fim_manual,
                'recuperacao_agendada',a.recuperacao_agendada,$depois$);
select pg_temp.rpg9_integrar_ajuda('rpg9.restantes(rpg9.efeitos,integer)',
$antes$when e.duracao is null then null else coalesce($antes$,
$depois$when e.duracao is null then (
        select case when not bool_or(a.expira_passo is null) then max(greatest(0,a.expira_passo-f.passo)) end
        from rpg9.efeitos_alvos a join rpg9.fichas f on f.id=a.ficha_id
        where a.efeito_id=e.id and not a.encerrado
    ) else coalesce($depois$);
drop function pg_temp.rpg9_integrar_ajuda(regprocedure,text,text);
