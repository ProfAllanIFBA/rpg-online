alter table rpg9.efeitos_alvos add column encerrado boolean not null default false;

create table rpg9.recuperacoes_condicao (
    sala_id uuid not null references public.salas(id) on delete cascade,
    pedido uuid not null,
    efeito_id uuid not null,
    ficha_id uuid not null,
    alvo_id uuid not null,
    usuario_id uuid not null,
    acao text not null check (acao in ('escapar_condicao','ajudar_condicao')),
    pa integer not null,
    sucesso boolean not null,
    primary key (sala_id,pedido),
    foreign key (sala_id,efeito_id) references rpg9.efeitos(sala_id,id) on delete cascade
);
create index rpg9_tentativas_por_condicao_idx on rpg9.recuperacoes_condicao(efeito_id,alvo_id)
    where acao='escapar_condicao';
alter table rpg9.recuperacoes_condicao enable row level security;
revoke all on rpg9.recuperacoes_condicao from public,anon,authenticated;

create function rpg9.validar_recuperacao_condicao(regra jsonb) returns void
language plpgsql immutable set search_path='' as $$
declare teste jsonb:=regra->'escape';
begin
    if regra?'tipo_condicao' and (jsonb_typeof(regra->'tipo_condicao')<>'string'
        or regra->>'tipo_condicao' !~ '^[a-z0-9-]{1,60}$') then
        raise exception 'Use até 60 letras minúsculas, números ou hífens para o tipo da condição.';
    end if;
    if regra?'ajuda_pa' and (regra->'ajuda_pa')::text !~ '^(0|[1-9][0-9]{0,3})$' then
        raise exception 'Informe um custo de ajuda de 0 a 9.999 PA.';
    end if;
    if regra?'escape' and (jsonb_typeof(teste)<>'object' or teste-array['atributo','nd','pa','limite']<>'{}'
        or coalesce(teste->>'atributo','') not in ('F','A','V','I','P','D','E','C','S')
        or coalesce((teste->'nd')::text,'') !~ '^[1-9][0-9]{0,3}$'
        or coalesce((teste->'pa')::text,'') !~ '^(0|[1-9][0-9]{0,3})$'
        or coalesce((teste->'limite')::text,'') !~ '^[1-9][0-9]{0,3}$') then
        raise exception 'Configure atributo, ND, custo em PA e limite de tentativas do escape.';
    end if;
end $$;

create function rpg9.tentativas_de_escape(efeito uuid, alvo uuid) returns integer
language sql stable set search_path='' as $$
    select count(*)::int from rpg9.recuperacoes_condicao
    where efeito_id=efeito and alvo_id=alvo and acao='escapar_condicao';
$$;

create function rpg9.encerrar_condicao_alvo(efeito rpg9.efeitos, alvo uuid) returns boolean
language plpgsql set search_path='' as $$
begin
    update rpg9.efeitos_alvos a set encerrado=true
    from rpg9.fichas f
    where a.sala_id=efeito.sala_id and a.efeito_id=efeito.id and a.ficha_id=alvo
        and f.id=a.ficha_id and not a.encerrado and not efeito.fim_manual
        and (a.expira_passo is null or f.passo<a.expira_passo);
    if not found then return false; end if;
    update rpg9.efeitos e set fim_manual=true
    where e.id=efeito.id and not exists(
        select from rpg9.efeitos_alvos a join rpg9.fichas f on f.id=a.ficha_id
        where a.efeito_id=e.id and not a.encerrado and (a.expira_passo is null or f.passo<a.expira_passo)
    );
    return true;
end $$;

create function rpg9.rotulo_condicao_publico(efeito rpg9.efeitos, alvo uuid default null) returns text
language sql stable set search_path='' as $$
    select case when rpg9.efeito_visivel_na_cena(efeito)
        and (alvo is null or exists(
            select from rpg9.pinos_contexto(efeito.sala_id) p where p.ficha_id=alvo and p.visivel))
        then format('%s (E%s)',coalesce(efeito.titulo,'Efeito'),efeito.numero) else 'uma condição' end;
$$;

-- O desfecho usa os alvos já validados pelo motor de cartas. O tipo vem da regra gravada da carta.
create function rpg9.remover_condicao_compativel(sala uuid, alvo uuid, tipo text, acao text) returns void
language plpgsql set search_path='' as $$
declare
    efeito rpg9.efeitos;
    ficha rpg9.fichas;
    resultado text:='Nenhuma condição compatível foi removida.';
begin
    select * into strict ficha from rpg9.fichas f where f.sala_id=sala and f.id=alvo;
    select e.* into efeito from rpg9.efeitos_ativos_da_ficha(sala,alvo) e
    where e.carta_id is null and e.restricoes->>'tipo_condicao'=tipo order by e.numero limit 1;
    if found and rpg9.encerrar_condicao_alvo(efeito,alvo) then
        resultado:=format('Encerrou %s.',rpg9.rotulo_condicao_publico(efeito,alvo));
    end if;
    perform rpg9.publicar_dado(sala,format('%s · %s · %s',acao,ficha.nome,resultado));
end $$;

create function rpg9.recuperar_condicao(sala public.salas, acao text, dados jsonb) returns jsonb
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
    teste jsonb;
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
        atributo:=teste->>'atributo';
        nd:=(teste->>'nd')::int;
        valor:=coalesce((ficha.atuais->>atributo)::int,(ficha.atributos->>atributo)::int);
        if valor is null then raise exception 'Preencha o atributo % na ficha para fazer o teste.',atributo; end if;
        -- A condição escolhida pode impedir testes comuns e ainda assim permitir o seu escape.
        perform rpg9.conferir_condicao_ignorando(sala.id,ficha.id,'teste',null,false,efeito.id);
    else
        if alvo.id=ficha.id or not efeito.restricoes?'ajuda_pa' or (not mestre and not (
            efeito.publico and exists(select from rpg9.pinos_contexto(sala.id) p where p.ficha_id=alvo.id and p.visivel)
        )) then raise exception 'A condição não permite ajuda de outro personagem.'; end if;
        custo:=(efeito.restricoes->>'ajuda_pa')::int;
        perform rpg9.conferir_condicao(sala.id,ficha.id,'usar');
    end if;

    forcas:=rpg9.redutor(sala.id,ficha.id);
    if not mesa.turnos_ativos then custo:=0; end if;
    if custo>0 and custo>greatest(0,ficha.pa::bigint+rpg9.ajuste_pa_condicoes(sala.id,ficha.id)
        -rpg9.pa_de_protecao(sala.id,ficha.id)) then
        raise exception 'PA insuficiente. Esta ação custa % PA.',custo;
    end if;
    if acao='escapar_condicao' then
        select * into ajuste from rpg9.ajuste_por_efeitos(sala.id,ficha.id,atributo);
        faces:=rpg9.dado_faces();
        dado:=rpg9.rolar_dx(faces);
        total:=dado::bigint+valor+ajuste.delta+forcas;
        sucesso:=total>=nd;
        mensagem:=format('🎲 Escapar · %s · %s · 1d%s → %s%s (%s atual)%s%s = %s · ND %s · %s · Tentativa %s/%s',
            ficha.nome,nome_condicao,faces,dado,rpg9.notacao_bonus(valor),atributo,
            rpg9.notacao_efeitos(ajuste.delta,ajuste.numeros),rpg9.nota_forcas(forcas),total,nd,
            case when sucesso then 'Sucesso, condição encerrada' else 'Falha, condição mantida' end,
            tentativas+1,teste->>'limite');
    else
        mensagem:=format('Ajuda · %s encerrou %s em %s.',ficha.nome,nome_condicao,alvo.nome);
    end if;
    if custo>0 then
        update rpg9.fichas set pa=pa-custo,revisao=revisao+1 where id=ficha.id;
    end if;
    if sucesso and not rpg9.encerrar_condicao_alvo(efeito,alvo_id) then raise exception 'A condição já foi encerrada.'; end if;
    insert into rpg9.recuperacoes_condicao(sala_id,pedido,efeito_id,ficha_id,alvo_id,usuario_id,acao,pa,sucesso)
    values(sala.id,pedido_id,efeito_id,ficha_id,alvo_id,auth.uid(),acao,custo,sucesso);
    if acao='escapar_condicao' then
        avisos:=rpg9.disparar_gatilhos(sala.id,'natural','escape/'||pedido_id,ficha.id,null,null,dado,faces);
        if cardinality(avisos)>0 then mensagem:=mensagem||E'\nGatilhos · '||array_to_string(avisos,', '); end if;
    end if;
    return rpg9.publicar_dado(sala.id,mensagem||format(' · %s PA',custo));
end $$;

create function rpg9.conferir_condicao_ignorando(sala uuid, ficha uuid, operacao text, carta rpg9.cartas,
    aparo boolean, ignorar uuid) returns void
language plpgsql set search_path='' as $$
declare bloqueios uuid[]; motivo text;
begin
    select array_agg(e.id),string_agg(distinct coalesce(e.titulo,'Condição ativa'),', ')
        filter (where not exists(select from rpg9.excecoes_ativas(sala,ficha) x where x.acao=operacao
            and x.carta_id is not distinct from carta.id and e.id=any(x.efeitos)))
    into bloqueios,motivo
    from rpg9.bloqueios_condicao(sala,ficha,operacao,carta,aparo) e
    where e.id is distinct from ignorar;
    if bloqueios is null then return; end if;
    if motivo is not null then raise exception 'Bloqueado por %.',motivo; end if;
    update rpg9.excecoes_condicao x set usada=true
    where x.ficha_id=ficha and x.acao=operacao and x.carta_id is not distinct from carta.id and not x.usada;
end $$;

create or replace function rpg9.conferir_condicao(sala uuid, ficha uuid, operacao text, carta rpg9.cartas default null,
    aparo boolean default false) returns void
language sql set search_path='' as $$
    select rpg9.conferir_condicao_ignorando(sala,ficha,operacao,carta,aparo,null)
$$;

revoke all on function rpg9.validar_recuperacao_condicao(jsonb),rpg9.tentativas_de_escape(uuid,uuid),
    rpg9.encerrar_condicao_alvo(rpg9.efeitos,uuid),rpg9.rotulo_condicao_publico(rpg9.efeitos,uuid),
    rpg9.remover_condicao_compativel(uuid,uuid,text,text),rpg9.recuperar_condicao(public.salas,text,jsonb),
    rpg9.conferir_condicao_ignorando(uuid,uuid,text,rpg9.cartas,boolean,uuid) from public,anon,authenticated;

-- Integra pontos do motor compartilhado sem duplicar o despachante ou o ciclo de vida.
create or replace function pg_temp.rpg9_integrar_etapa05(rotina regprocedure, antes text, depois text) returns void
language plpgsql as $$
declare definicao text:=pg_get_functiondef(rotina);
begin
    if (length(definicao)-length(replace(definicao,antes,'')))/length(antes)<>1 then
        raise exception 'Ponto de integração inesperado em %: %',rotina,antes;
    end if;
    execute replace(definicao,antes,depois);
end $$;

select pg_temp.rpg9_integrar_etapa05('rpg9.validar_restricoes(jsonb)',
$antes$'movimento','recuperacao','pa']$antes$,
$depois$'movimento','recuperacao','pa','escape','tipo_condicao','ajuda_pa']$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.validar_restricoes(jsonb)',
$antes$    foreach chave$antes$,
$depois$    perform rpg9.validar_recuperacao_condicao(regra);
    foreach chave$depois$);

select pg_temp.rpg9_integrar_etapa05('rpg9.validar_independentes(jsonb)',
$antes$'publico','restricoes']$antes$,
$depois$'publico','restricoes','remover_condicao']$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.validar_independentes(jsonb)',
$antes$            perform rpg9.validar_restricoes$antes$,
$depois$            if efeito?'remover_condicao' then
                if efeito ?| array['duracao','ajustes','restricoes'] then
                    raise exception 'Configure a remoção em um desfecho próprio.';
                end if;
                perform rpg9.validar_recuperacao_condicao(jsonb_build_object('tipo_condicao',efeito->'remover_condicao'));
            end if;
            perform rpg9.validar_restricoes$depois$);

select pg_temp.rpg9_integrar_etapa05('rpg9.controlar_efeito(uuid,text,jsonb)',
$antes$    instante boolean;$antes$,
$depois$    instante boolean;
    efeito_encerrado rpg9.efeitos;$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.controlar_efeito(uuid,text,jsonb)',
$antes$        update rpg9.efeitos set fim_manual=true
        where sala_id=p_sala and id=id_efeito and carta_id is null and not instantaneo;
        if not found then raise exception 'Escolha um efeito ativo da mesa.'; end if;
        return;$antes$,
$depois$        select * into efeito_encerrado from rpg9.efeitos e
        where e.sala_id=p_sala and e.id=id_efeito and e.carta_id is null and not e.instantaneo
            and (e.cena_id is not distinct from rpg9.cena_atual() or exists(
                select from rpg9.efeitos_alvos a where a.efeito_id=e.id and rpg9.ficha_na_cena(p_sala,a.ficha_id)))
        for update;
        if not found then raise exception 'Escolha um efeito da cena.'; end if;
        if not rpg9.efeito_ativo(efeito_encerrado,(rpg9.mesa_da_cena(p_sala)).turno) then return; end if;
        update rpg9.efeitos set fim_manual=true where id=id_efeito;
        perform rpg9.publicar_dado(p_sala,format('O mestre encerrou %s.',rpg9.rotulo_condicao_publico(efeito_encerrado)));
        return;$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.controlar_efeito(uuid,text,jsonb)',
$antes$    if instante then duracao_efeito := null; end if;$antes$,
$depois$    if p_dados?'remover_condicao' then
        perform rpg9.validar_recuperacao_condicao(jsonb_build_object('tipo_condicao',p_dados->'remover_condicao'));
        if ajustes_efeito<>'{}' or restricoes_efeito<>'{}' or duracao_efeito is not null or cardinality(alvos)=0 then
            raise exception 'Configure a remoção em um desfecho próprio com pelo menos um alvo.';
        end if;
        instante:=true;
    end if;
    if instante then duracao_efeito := null; end if;$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.controlar_efeito(uuid,text,jsonb)',
$antes$    if ajustes_efeito ? 'imediato' or p_acao='consequencia_carta' then$antes$,
$depois$    if p_dados?'remover_condicao' then
        foreach alvo in array alvos loop
            perform rpg9.remover_condicao_compativel(p_sala,alvo,p_dados->>'remover_condicao',coalesce(titulo_efeito,'Remoção de condição'));
        end loop;
    end if;
    if ajustes_efeito ? 'imediato' or p_acao='consequencia_carta' then$depois$);

select pg_temp.rpg9_integrar_etapa05('rpg9.efeitos_ativos_da_ficha(uuid,uuid)',
$antes$and a.ficha_id=p_ficha and not e.fim_manual$antes$,
$depois$and a.ficha_id=p_ficha and not a.encerrado and not e.fim_manual$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.aplicar_efeitos_do_turno(uuid,integer)',
$antes$and not e.fim_manual and rpg9.ficha_na_cena$antes$,
$depois$and not e.fim_manual and not a.encerrado and rpg9.ficha_na_cena$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.restantes(rpg9.efeitos,integer)',
$antes$where a.efeito_id=e.id),$antes$,
$depois$where a.efeito_id=e.id and not a.encerrado),$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.detalhes_do_efeito(rpg9.efeitos,integer,boolean)',
$antes$'restam',greatest(0,a.expira_passo-f.passo)$antes$,
$depois$'restam',case when a.encerrado or p_efeito.fim_manual then 0 else greatest(0,a.expira_passo-f.passo) end,
                'encerrado',a.encerrado or p_efeito.fim_manual,
                'ativo',not a.encerrado and not p_efeito.fim_manual and not p_efeito.instantaneo
                    and rpg9.ficha_na_cena(p_efeito.sala_id,f.id) and (a.expira_passo is null or f.passo<a.expira_passo)$depois$);

select pg_temp.rpg9_integrar_etapa05('rpg9.estado_dos_efeitos(uuid,uuid)',
$antes$a.titulo,a.ajustes,a.restricoes$antes$,
$depois$a.titulo,a.ajustes,a.restricoes,a.revisao_condicao$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.estado_dos_efeitos(uuid,uuid)',
$antes$'excecoes_condicao',coalesce$antes$,
$depois$'escapes_ativos',coalesce((select jsonb_agg(jsonb_build_object('id',id,'titulo',titulo,
            'regra',restricoes->'escape','tentativas',rpg9.tentativas_de_escape(id,p_ficha),
            'revisao',revisao_condicao) order by numero) from ativos where restricoes?'escape'),'[]'),
        'excecoes_condicao',coalesce$depois$);

select pg_temp.rpg9_integrar_etapa05('rpg9.revisar_condicao(uuid,text,jsonb)',
$antes$begin
    select * into e$antes$,
$depois$    recuperacao jsonb;
begin
    select * into e$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.revisar_condicao(uuid,text,jsonb)',
$antes$where a.efeito_id=e.id
            and rpg9.ficha_na_cena$antes$,
$depois$where a.efeito_id=e.id and not a.encerrado
            and rpg9.ficha_na_cena$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.revisar_condicao(uuid,text,jsonb)',
$antes$        if cardinality(ids)=0 and e.ajustes<>'{}' then raise exception 'Mantenha um alvo ou encerre a condição.'; end if;$antes$,
$depois$        recuperacao:=e.restricoes;
        if p_dados?'recuperacao_condicao' then
            if jsonb_typeof(p_dados->'recuperacao_condicao') is distinct from 'object'
                or (p_dados->'recuperacao_condicao')-array['escape','tipo_condicao','ajuda_pa']<>'{}' then
                raise exception 'Revise a configuração de recuperação da condição.';
            end if;
            recuperacao:=(recuperacao-array['escape','tipo_condicao','ajuda_pa']) || (p_dados->'recuperacao_condicao');
            perform rpg9.validar_restricoes(recuperacao);
        end if;
        if (e.ajustes<>'{}' or recuperacao<>'{}') and not exists(
            select from unnest(ids) i(id) where not exists(
                select from rpg9.efeitos_alvos a where a.efeito_id=e.id and a.ficha_id=i.id and a.encerrado)
        ) then
            raise exception 'Mantenha um alvo ou encerre a condição.';
        end if;
        ids:=array(select unnest(ids) union
            select a.ficha_id from rpg9.efeitos_alvos a where a.efeito_id=e.id and a.encerrado);$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.revisar_condicao(uuid,text,jsonb)',
$antes$set expira_passo=excluded.expira_passo where renovar;$antes$,
$depois$set expira_passo=excluded.expira_passo where renovar and not efeitos_alvos.encerrado;$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.revisar_condicao(uuid,text,jsonb)',
$antes$update rpg9.efeitos set revisao_condicao$antes$,
$depois$update rpg9.efeitos set restricoes=recuperacao,revisao_condicao$depois$);

select pg_temp.rpg9_integrar_etapa05('rpg9.operar(uuid,text,jsonb)',
$antes$if (p_acao='responder_ataque' or$antes$,
$depois$if (p_acao in ('responder_ataque','escapar_condicao','ajudar_condicao') or$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.operar(uuid,text,jsonb)',
$antes$if p_acao in ('autorizar_excecao','responder_ataque',$antes$,
$depois$if p_acao in ('escapar_condicao','ajudar_condicao','autorizar_excecao','responder_ataque',$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.operar(uuid,text,jsonb)',
$antes$p_acao in ('rolar', 'propor', 'rolar_teste')$antes$,
$depois$p_acao in ('escapar_condicao','rolar', 'propor', 'rolar_teste')$depois$);
select pg_temp.rpg9_integrar_etapa05('rpg9.operar(uuid,text,jsonb)',
$antes$        when 'responder_ataque' then$antes$,
$depois$        when 'escapar_condicao','ajudar_condicao' then
            v_evento:=rpg9.recuperar_condicao(v_sala,p_acao,p_dados);
            if v_evento is null then return '{}'::jsonb; end if;
        when 'responder_ataque' then$depois$);
