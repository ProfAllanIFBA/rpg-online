-- Etapa 07. O minuto é compartilhado pela mesa. Turnos continuam independentes por cena.
alter table rpg9.mesas add column minuto_narrativo bigint not null default 0 check (minuto_narrativo >= 0);
alter table rpg9.efeitos
    add column ativado boolean not null default true,
    add column ativar_turno integer,
    add column ativar_minuto bigint,
    add column expira_minuto bigint,
    add column duracao_unidade text not null default 'turnos' check (duracao_unidade in ('turnos','minutos','horas','dias')),
    add column sessao_origem uuid,
    add column rodada_cena_origem integer,
    add column dados_ativacao jsonb not null default '{}',
    add check (num_nonnulls(ativar_turno,ativar_minuto) <= 1 and (ativado or num_nonnulls(ativar_turno,ativar_minuto) = 1));
create index efeitos_agenda_minuto on rpg9.efeitos (sala_id,ativar_minuto)
    where not fim_manual and not ativado and ativar_minuto is not null;
create index efeitos_agenda_turno on rpg9.efeitos (sala_id,cena_id,ativar_turno)
    where not fim_manual and not ativado and ativar_turno is not null;
create index efeitos_vencimento_narrativo on rpg9.efeitos (sala_id,expira_minuto)
    where not fim_manual and expira_minuto is not null;
create table rpg9.recargas_narrativas (
    sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
    carta_id uuid not null references rpg9.cartas(id) on delete cascade,
    ficha_id uuid not null references rpg9.fichas(id) on delete cascade,
    tipo text not null check (tipo in ('hora','dia','pessoa_dia')),
    libera_minuto bigint not null check (libera_minuto > 0),
    chat_id uuid,
    primary key (sala_id,carta_id,ficha_id,tipo)
);
alter table rpg9.recargas_narrativas enable row level security;
revoke all on rpg9.recargas_narrativas from public, anon, authenticated;
create index recargas_por_minuto on rpg9.recargas_narrativas (sala_id,libera_minuto);

create function rpg9.minutos_por_unidade(unidade text) returns integer
language sql immutable set search_path='' as $$
    select case unidade when 'minutos' then 1 when 'horas' then 60 when 'dias' then 1440 end;
$$;

create function rpg9.validar_tempo_efeito(efeito jsonb) returns void
language plpgsql immutable set search_path='' as $$
declare espera jsonb := efeito->'latencia';
begin
    if espera is not null and (
        jsonb_typeof(espera) <> 'object' or espera-array['quantidade','unidade'] <> '{}'
        or coalesce(espera->>'unidade','') not in ('turnos','minutos','horas','dias')
        or coalesce((espera->'quantidade')::text,'') !~ '^(0|[1-9][0-9]{0,3})$'
    ) then raise exception 'Informe uma latência inteira de 0 a 9.999 em turnos, minutos, horas ou dias.'; end if;
    if efeito?'duracao_unidade' and (coalesce(efeito->>'duracao_unidade','') not in ('turnos','minutos','horas','dias')
        or coalesce((efeito->'duracao')::text,'') !~ '^[1-9][0-9]{0,3}$') then
        raise exception 'Informe uma duração inteira de 1 a 9.999 na unidade escolhida.';
    end if;
end $$;

create function rpg9.pendente(e rpg9.efeitos) returns boolean
language sql immutable set search_path='' as $$
    select not e.ativado and not e.fim_manual;
$$;

create function rpg9.minuto_da_mesa(sala uuid) returns bigint
language sql stable set search_path='' as $$
    select minuto_narrativo from rpg9.mesas where sala_id=sala;
$$;

create function rpg9.origem_pendente_na_cena(e rpg9.efeitos) returns boolean
language sql stable set search_path='' as $$
    select e.cena_id is not distinct from rpg9.cena_atual() and (
        e.cena_id is not null or (
            e.sessao_origem is not distinct from rpg9.sessao_ativa(e.sala_id)
            and e.rodada_cena_origem = (select m.cena_acoes from rpg9.mesas m where m.sala_id=e.sala_id)
        )
    );
$$;

create function rpg9.publicar_tempo(sala uuid, chat uuid, mensagem text) returns void
language sql set search_path='' as $$
    insert into public.eventos(sala,jogador,tipo,conteudo,usuario_id,sessao_rpg9_id,created_at)
    select sala::text,p.nome,'dado',mensagem,auth.uid(),chat,clock_timestamp() from public.participantes p
    where p.sala_id=sala and p.usuario_id=auth.uid();
$$;

create function rpg9.usar_recarga(sala uuid, carta rpg9.cartas, usuario uuid, destinatario uuid) returns void
language plpgsql set search_path='' as $$
declare
    tipo_recarga text := carta.uso->>'recarga';
    ficha uuid := usuario;
    minuto bigint;
    restante bigint;
begin
    if tipo_recarga is null then return; end if;
    if tipo_recarga='pessoa_dia' then
        if destinatario is null or not exists(select from public.salas s where s.id=sala and rpg9.alvo_de_ataque(s,destinatario)) then
            raise exception 'Escolha a pessoa atendida nesta cena para usar %.',carta.nome;
        end if;
        ficha:=destinatario;
    end if;
    minuto:=rpg9.minuto_da_mesa(sala);
    insert into rpg9.recargas_narrativas(sala_id,carta_id,ficha_id,tipo,libera_minuto,chat_id)
    values(sala,carta.id,ficha,tipo_recarga,
        case when tipo_recarga='hora' then minuto+60 else (minuto/1440+1)*1440 end,rpg9.chat_atual(sala))
    on conflict do nothing;
    if not found then
        select r.libera_minuto-minuto into restante from rpg9.recargas_narrativas r
        where r.sala_id=sala and r.carta_id=carta.id and r.ficha_id=ficha and r.tipo=tipo_recarga;
        raise exception '% já foi usada%. Recarga em % min de jogo.',carta.nome,
            case when tipo_recarga='pessoa_dia' then ' para esta pessoa' else '' end,restante;
    end if;
end $$;

create function rpg9.aplicar_ajustes_do_efeito(e rpg9.efeitos, origem text, dados jsonb, alvos uuid[]) returns void
language plpgsql set search_path='' as $$
declare alvo uuid; ajustes_alvo jsonb; reserva text;
begin
    foreach alvo in array alvos loop
        if dados?'remover_condicao' then
            perform rpg9.remover_condicao_compativel(e.sala_id,alvo,dados->>'remover_condicao',coalesce(e.titulo,'Remoção de condição'));
        end if;
        if dados?'dano_confirmado' then
            reserva:=dados->>'reserva';
            if (dados->'dano_confirmado'->>alvo::text)::integer>0 then
                perform rpg9.alterar_atuais_interno(e.sala_id,alvo,
                    jsonb_build_object(reserva,-(dados->'dano_confirmado'->>alvo::text)::integer),false);
                perform rpg9.disparar_gatilhos(e.sala_id,'receber_dano',e.id::text,alvo,null,(dados->>'portador')::uuid);
            end if;
        elsif e.ajustes?'imediato' or dados?'recuperacao_com_dano' then
            ajustes_alvo:=coalesce(e.ajustes->'imediato','{}');
            if dados?'recuperacao_com_dano' and exists(select from rpg9.bloqueios_condicao(e.sala_id,alvo,'recuperacao')) then
                reserva:=dados->'recuperacao_com_dano'->>'reserva';
                ajustes_alvo:=ajustes_alvo||jsonb_build_object(reserva,dados->'recuperacao_com_dano'->'dano');
            end if;
            perform rpg9.alterar_atuais_interno(e.sala_id,alvo,ajustes_alvo,origem='descanso');
        end if;
    end loop;
end $$;

create function rpg9.ativar_efeito_agendado(sala uuid, efeito uuid, turno integer, minuto bigint, antecipado boolean default false)
returns void language plpgsql set search_path='' as $$
declare
    e rpg9.efeitos;
    alvos uuid[];
    total integer;
begin
    select * into e from rpg9.efeitos t where t.sala_id=sala and t.id=efeito for update;
    if not found or not rpg9.pendente(e) then return; end if;
    select count(*),coalesce(array_agg(a.ficha_id order by a.ficha_id) filter(where
        not a.encerrado and (a.expira_passo is null or f.passo<a.expira_passo) and rpg9.ficha_na_cena(sala,a.ficha_id) and
        (e.etiquetas='[]' or e.dados_ativacao->'ignorar_protecao_condicao'='true'::jsonb
         or not exists(select from rpg9.afinidades_por_tipo(sala,a.ficha_id,e.etiquetas) t where t.protege_condicao))), '{}')
    into total,alvos from rpg9.efeitos_alvos a join rpg9.fichas f on f.id=a.ficha_id where a.efeito_id=e.id;
    if total>0 and cardinality(alvos)=0 then
        update rpg9.efeitos set fim_manual=true,revisao_condicao=revisao_condicao+1 where id=e.id;
        if e.publico then
            perform rpg9.publicar_tempo(sala,coalesce(e.cena_id,e.sessao_origem),
                format('Ativação impedida · %s (E%s).',e.titulo,e.numero));
        end if;
        return;
    end if;
    update rpg9.efeitos set ativado=true,inicio=turno,revisao_condicao=revisao_condicao+1,
        expira_minuto=minuto+duracao::bigint*rpg9.minutos_por_unidade(duracao_unidade)
    where id=e.id returning * into e;
    update rpg9.efeitos_alvos a set
        expira_passo=least(a.expira_passo,case when e.duracao_unidade='turnos' and f.id=any(alvos) then f.passo+e.duracao end),
        encerrado=not (f.id=any(alvos))
    from rpg9.fichas f where a.efeito_id=e.id and f.id=a.ficha_id;
    perform rpg9.aplicar_ajustes_do_efeito(e,'agendado',e.dados_ativacao,alvos);
    if e.publico or antecipado then
        perform rpg9.publicar_tempo(sala,coalesce(e.cena_id,e.sessao_origem),
            format('%s · %s.',case when antecipado then 'Ativação antecipada pelo mestre' else 'Efeito ativado' end,
                rpg9.rotulo_condicao_publico(e)));
    end if;
end $$;

create function rpg9.ativar_efeitos_do_turno(sala uuid, turno integer) returns void
language plpgsql set search_path='' as $$
declare e rpg9.efeitos; minuto bigint := rpg9.minuto_da_mesa(sala);
begin
    -- Uma ajuda com prazo pode terminar enquanto a condição ainda aguarda ativação.
    with encerrados as (
        update rpg9.efeitos_alvos a set encerrado=true
        from rpg9.efeitos t,rpg9.fichas f
        where t.id=a.efeito_id and f.id=a.ficha_id and t.sala_id=sala and not a.encerrado
            and a.recuperacao_agendada and a.expira_passo<=f.passo and rpg9.ficha_na_cena(sala,f.id)
            and rpg9.pendente(t) and rpg9.origem_pendente_na_cena(t)
        returning a.efeito_id,a.ficha_id
    )
    update rpg9.efeitos t set fim_manual=true,revisao_condicao=revisao_condicao+1
    where t.id in (select a.efeito_id from encerrados a)
        and not exists(select from rpg9.efeitos_alvos a where a.efeito_id=t.id and not a.encerrado
            and not exists(select from encerrados x where x.efeito_id=a.efeito_id and x.ficha_id=a.ficha_id));

    for e in select t.* from rpg9.efeitos t where t.sala_id=sala and t.cena_id is not distinct from rpg9.cena_atual()
        and not t.ativado and not t.fim_manual and t.ativar_turno<=turno and rpg9.origem_pendente_na_cena(t)
        order by t.ativar_turno,t.numero
    loop
        perform rpg9.ativar_efeito_agendado(sala,e.id,turno,minuto);
    end loop;
end $$;

create function rpg9.gerir_efeito_pendente(sala uuid, acao text, pedido jsonb) returns void
language plpgsql set search_path='' as $$
declare e rpg9.efeitos;
begin
    select * into e from rpg9.efeitos t where t.sala_id=sala and t.id=(pedido->>'id')::uuid for update;
    if not found or not rpg9.origem_pendente_na_cena(e) then raise exception 'Escolha um efeito pendente desta cena.'; end if;
    if not rpg9.pendente(e) then return; end if;
    if acao='cancelar_pendente' then
        update rpg9.efeitos set fim_manual=true,revisao_condicao=revisao_condicao+1 where id=e.id;
        perform rpg9.publicar_tempo(sala,coalesce(e.cena_id,e.sessao_origem),format('O mestre cancelou %s antes da ativação.',rpg9.rotulo_condicao_publico(e)));
    else
        perform rpg9.ativar_efeito_agendado(sala,e.id,(rpg9.mesa_da_cena(sala)).turno,rpg9.minuto_da_mesa(sala),true);
    end if;
end $$;

create function rpg9.avancar_relogio(sala uuid, pedido jsonb) returns void
language plpgsql set search_path='' as $$
declare
    unidade integer := rpg9.minutos_por_unidade(pedido->>'unidade');
    quantidade integer;
    atual bigint;
    destino bigint;
    marco bigint;
    e rpg9.efeitos;
    recarga record;
    cena_anterior text:=current_setting('rpg9.cena',true);
begin
    if unidade is null or coalesce((pedido->'quantidade')::text,'') !~ '^[1-9][0-9]{0,3}$' then
        raise exception 'Informe de 1 a 9.999 minutos, horas ou dias.';
    end if;
    quantidade:=(pedido->>'quantidade')::integer;
    select m.minuto_narrativo into strict atual from rpg9.mesas m where m.sala_id=sala for update;
    if atual is distinct from (pedido->>'minuto')::bigint then
        raise exception 'O relógio já mudou. Confira o novo horário e reabra o avanço.';
    end if;
    destino:=atual+quantidade::bigint*unidade;
    perform rpg9.publicar_dado(sala,format('Relógio narrativo · +%s min · Dia %s, %sh%s.',
        destino-atual,destino/1440+1,lpad((destino%1440/60)::text,2,'0'),lpad((destino%60)::text,2,'0')));
    loop
        select min(v.minuto) into marco from (
            select min(t.ativar_minuto) minuto from rpg9.efeitos t where t.sala_id=sala and not t.ativado and not t.fim_manual
                and t.ativar_minuto>atual and t.ativar_minuto<=destino
            union all
            select min(t.expira_minuto) from rpg9.efeitos t where t.sala_id=sala and not t.fim_manual
                and t.expira_minuto>atual and t.expira_minuto<=destino
            union all
            select min(r.libera_minuto) from rpg9.recargas_narrativas r where r.sala_id=sala and r.libera_minuto>atual and r.libera_minuto<=destino
        ) v;
        exit when marco is null;
        update rpg9.mesas set minuto_narrativo=marco where sala_id=sala;

        -- Vencimentos e recargas no marco precedem ativações. A próxima iteração inclui marcos recém-criados.
        for e in select t.* from rpg9.efeitos t where t.sala_id=sala and t.expira_minuto=marco and not t.fim_manual and t.publico order by t.numero loop
            perform rpg9.publicar_tempo(sala,coalesce(e.cena_id,e.sessao_origem),format('Duração cumprida · %s (E%s).',e.titulo,e.numero));
        end loop;
        for recarga in
            with liberadas as (delete from rpg9.recargas_narrativas r where r.sala_id=sala and r.libera_minuto=marco returning r.*)
            select l.chat_id,l.tipo,c.nome carta,f.nome ficha from liberadas l
            join rpg9.cartas c on c.id=l.carta_id join rpg9.fichas f on f.id=l.ficha_id order by c.id,f.id,l.tipo
        loop
            perform rpg9.publicar_tempo(sala,recarga.chat_id,format('Recarga liberada · %s · %s.',recarga.carta,recarga.ficha));
        end loop;
        for e in select t.* from rpg9.efeitos t where t.sala_id=sala and t.ativar_minuto=marco
            and not t.ativado and not t.fim_manual order by t.numero
        loop
            perform set_config('rpg9.cena',coalesce(e.cena_id::text,''),true);
            if (e.cena_id is null and not rpg9.origem_pendente_na_cena(e))
                or (e.cena_id is not null and not exists(select from rpg9.cenas c where c.id=e.cena_id and c.sala_id=sala and c.estado='aberta')) then
                update rpg9.efeitos set fim_manual=true,revisao_condicao=revisao_condicao+1 where id=e.id;
                if e.publico then
                    perform rpg9.publicar_tempo(sala,coalesce(e.cena_id,e.sessao_origem),format('Efeito pendente encerrado com a cena · %s (E%s).',e.titulo,e.numero));
                end if;
            else
                perform rpg9.ativar_efeito_agendado(sala,e.id,(rpg9.mesa_da_cena(sala)).turno,marco);
            end if;
        end loop;
        atual:=marco;
    end loop;
    update rpg9.mesas set minuto_narrativo=destino where sala_id=sala;
    perform set_config('rpg9.cena',coalesce(cena_anterior,''),true);
end $$;

revoke execute on function rpg9.minutos_por_unidade(text), rpg9.validar_tempo_efeito(jsonb),
    rpg9.pendente(rpg9.efeitos), rpg9.minuto_da_mesa(uuid), rpg9.origem_pendente_na_cena(rpg9.efeitos),
    rpg9.publicar_tempo(uuid,uuid,text), rpg9.usar_recarga(uuid,rpg9.cartas,uuid,uuid),
    rpg9.aplicar_ajustes_do_efeito(rpg9.efeitos,text,jsonb,uuid[]),
    rpg9.ativar_efeito_agendado(uuid,uuid,integer,bigint,boolean), rpg9.ativar_efeitos_do_turno(uuid,integer),
    rpg9.gerir_efeito_pendente(uuid,text,jsonb), rpg9.avancar_relogio(uuid,jsonb) from public, anon, authenticated;

-- A aplicação autorizada é o ponto comum de entrada para os efeitos.
create or replace function rpg9.controlar_efeito(p_sala uuid,p_acao text,p_dados jsonb)
returns void language plpgsql set search_path='' as $$
declare
    id_efeito uuid := coalesce((p_dados->>'id')::uuid,gen_random_uuid());
    titulo_efeito text := nullif(trim(p_dados->>'titulo'),'');
    texto_efeito text := trim(coalesce(p_dados->>'texto',''));
    duracao_efeito integer := (p_dados->>'duracao')::integer;
    unidade_duracao text := coalesce(p_dados->>'duracao_unidade','turnos');
    espera integer;
    unidade_espera text := p_dados#>>'{latencia,unidade}';
    ajustes_efeito jsonb := coalesce(p_dados->'ajustes','{}');
    visivel boolean := coalesce((p_dados->>'publico')::boolean,not (p_dados ? 'titulo'));
    restricoes_efeito jsonb := coalesce(p_dados->'restricoes','{}');
    etiquetas_efeito jsonb := nullif(p_dados->'etiquetas','[]');
    instante boolean;
    e rpg9.efeitos;
    alvos uuid[];
    mesa rpg9.mesas;
    dados_efeito jsonb;
begin
    if p_acao='visibilidade_efeito' then
        if jsonb_typeof(p_dados->'publico') is distinct from 'boolean' then
            raise exception 'Escolha se o efeito pode ser visto na cena.';
        end if;
        update rpg9.efeitos t set publico=visivel
        where t.sala_id=p_sala and t.id=id_efeito and t.carta_id is null
            and (t.ativado or rpg9.origem_pendente_na_cena(t));
        if not found then raise exception 'Escolha um efeito desta mesa.'; end if;
        return;
    end if;
    if p_acao='encerrar_efeito' then
        select * into e from rpg9.efeitos t
        where t.sala_id=p_sala and t.id=id_efeito and t.carta_id is null and not t.instantaneo
            and (t.cena_id is not distinct from rpg9.cena_atual() or exists(
                select from rpg9.efeitos_alvos a where a.efeito_id=t.id and rpg9.ficha_na_cena(p_sala,a.ficha_id)))
        for update;
        if not found then raise exception 'Escolha um efeito da cena.'; end if;
        if not rpg9.efeito_ativo(e,(rpg9.mesa_da_cena(p_sala)).turno) then return; end if;
        update rpg9.efeitos set fim_manual=true where id=id_efeito;
        perform rpg9.publicar_dado(p_sala,format('O mestre encerrou %s.',rpg9.rotulo_condicao_publico(e)));
        return;
    end if;
    if exists(select from rpg9.efeitos where sala_id=p_sala and id=id_efeito) then return; end if;
    perform rpg9.validar_tempo_efeito(p_dados);
    espera:=coalesce((p_dados#>>'{latencia,quantidade}')::integer,0);
    if titulo_efeito is null and texto_efeito='' then raise exception 'Informe o nome ou a descrição do efeito.'; end if;
    if char_length(titulo_efeito)>80 or char_length(texto_efeito)>2000
        or (duracao_efeito is not null and duracao_efeito not between 1 and 9999) then
        raise exception 'Confira o tamanho do texto, o nome e a duração do efeito.';
    end if;
    perform rpg9.validar_ajustes(ajustes_efeito,false);
    if p_dados ? 'alvos' and jsonb_typeof(p_dados->'alvos') is distinct from 'array' then
        raise exception 'Selecione os alvos do efeito.';
    end if;
    alvos := array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'alvos') order by 1);
    if exists(select from unnest(alvos) ids(id) where not exists(
        select from rpg9.fichas f where f.sala_id=p_sala and f.id=ids.id and f.tipo in ('jogador','npc') and rpg9.ficha_na_cena(p_sala,f.id)
    )) then raise exception 'Selecione fichas de personagens ou NPCs desta sala.'; end if;
    perform rpg9.validar_restricoes(restricoes_efeito);
    if restricoes_efeito<>'{}' and (titulo_efeito is null or cardinality(alvos)=0) then
        raise exception 'Dê um nome à condição restritiva e selecione pelo menos um alvo.';
    end if;
    if ajustes_efeito<>'{}' and cardinality(alvos)=0 then
        raise exception 'Selecione pelo menos um alvo para o ajuste numérico.';
    end if;
    perform rpg9.validar_etiquetas(etiquetas_efeito);
    if p_dados?'ignorar_protecao_condicao' and (p_acao<>'efeito'
        or jsonb_typeof(p_dados->'ignorar_protecao_condicao') is distinct from 'boolean'
        or not exists(select from public.salas s where s.id=p_sala and s.mestre_id=auth.uid())) then
        raise exception 'Somente o mestre pode ignorar a proteção em uma aplicação manual.';
    end if;
    if espera=0 and etiquetas_efeito is not null and cardinality(alvos)>0
        and p_dados->'ignorar_protecao_condicao' is distinct from 'true'::jsonb then
        alvos := array(select i.id from unnest(alvos) i(id)
            cross join lateral rpg9.afinidades_por_tipo(p_sala,i.id,etiquetas_efeito) a
            where not a.protege_condicao);
        if cardinality(alvos)=0 then return; end if;
    end if;
    mesa:=rpg9.mesa_da_cena(p_sala);
    instante := restricoes_efeito='{}'
        and (ajustes_efeito?'imediato' or (p_acao='consequencia_carta' and p_dados?'recuperacao_com_dano'))
        and not (ajustes_efeito ?| array['modificador','por_turno']);
    dados_efeito:=jsonb_strip_nulls(jsonb_build_object('ignorar_protecao_condicao',p_dados->'ignorar_protecao_condicao',
        'remover_condicao',p_dados->'remover_condicao','acao_origem',p_dados->'acao_origem','carta_origem',p_dados->'carta_origem',
        'evento_origem',p_dados->'evento_origem','origem_gatilho',p_dados->'origem_gatilho'));
    if p_acao='consequencia_carta' and p_dados?'recuperacao_com_dano' then
        dados_efeito:=dados_efeito||jsonb_build_object('recuperacao_com_dano',p_dados->'recuperacao_com_dano');
    end if;
    if p_acao='dano_agendado' then
        instante:=true;
        dados_efeito:=dados_efeito||jsonb_build_object('dano_confirmado',p_dados->'dano_confirmado',
            'reserva',p_dados->'reserva','portador',p_dados->'portador');
    end if;
    if p_dados?'remover_condicao' then
        perform rpg9.validar_recuperacao_condicao(jsonb_build_object('tipo_condicao',p_dados->'remover_condicao'));
        if ajustes_efeito<>'{}' or restricoes_efeito<>'{}' or duracao_efeito is not null or cardinality(alvos)=0 then
            raise exception 'Configure a remoção em um desfecho próprio com pelo menos um alvo.';
        end if;
        instante:=true;
    end if;
    if instante then duracao_efeito:=null; unidade_duracao:='turnos'; end if;
    insert into rpg9.efeitos(id,sala_id,numero,titulo,texto,inicio,duracao,publico,instantaneo,ajustes,cena_id,restricoes,etiquetas,
        ativado,ativar_turno,ativar_minuto,expira_minuto,duracao_unidade,sessao_origem,rodada_cena_origem,dados_ativacao)
    values(id_efeito,p_sala,rpg9.proximo_efeito(p_sala),titulo_efeito,texto_efeito,mesa.turno,duracao_efeito,visivel,instante,
        ajustes_efeito,rpg9.cena_atual(),restricoes_efeito,coalesce(etiquetas_efeito,'[]'),espera=0,
        case when espera>0 and unidade_espera='turnos' then mesa.turno+espera end,
        case when espera>0 then mesa.minuto_narrativo+espera::bigint*rpg9.minutos_por_unidade(unidade_espera) end,
        case when espera=0 then mesa.minuto_narrativo+duracao_efeito::bigint*rpg9.minutos_por_unidade(unidade_duracao) end,
        unidade_duracao,mesa.sessao_ativa_id,mesa.cena_acoes,dados_efeito)
    returning * into e;
    insert into rpg9.efeitos_alvos(sala_id,efeito_id,ficha_id,expira_passo)
    select p_sala,id_efeito,f.id,case when e.ativado and unidade_duracao='turnos' then f.passo+duracao_efeito end
    from rpg9.fichas f where f.id=any(alvos);
    if e.ativado then
        perform rpg9.aplicar_ajustes_do_efeito(e,p_acao,dados_efeito,alvos);
    elsif e.publico then
        perform rpg9.publicar_dado(p_sala,format('Efeito agendado · %s (E%s) · %s.',
            coalesce(e.titulo,'Efeito'),e.numero,case when e.ativar_turno is not null
                then format('após %s turno(s)',espera) else format('em %s min de jogo',e.ativar_minuto-mesa.minuto_narrativo) end));
    end if;
end $$;

create or replace function rpg9.efeito_ativo(p_efeito rpg9.efeitos,p_turno integer) returns boolean
language sql stable set search_path='' as $$
    select p_efeito.ativado and not p_efeito.fim_manual and not p_efeito.instantaneo
        and coalesce(p_efeito.expira_minuto>rpg9.minuto_da_mesa(p_efeito.sala_id),true)
        and coalesce(rpg9.restantes(p_efeito,p_turno)>0,true);
$$;

create or replace function rpg9.restantes(e rpg9.efeitos,p_turno integer) returns integer
language sql stable set search_path='' as $$
    select case when e.fim_manual then 0 when not e.ativado then null when e.duracao is null or e.duracao_unidade<>'turnos' then (
        select case when not bool_or(a.expira_passo is null) then max(greatest(0,a.expira_passo-f.passo)) end
        from rpg9.efeitos_alvos a join rpg9.fichas f on f.id=a.ficha_id
        where a.efeito_id=e.id and not a.encerrado
    ) else coalesce(
        (select max(greatest(0,a.expira_passo-f.passo)) from rpg9.efeitos_alvos a join rpg9.fichas f on f.id=a.ficha_id where a.efeito_id=e.id and not a.encerrado),
        greatest(0,e.duracao-(coalesce((select c.turno from rpg9.cenas c where c.id=e.cena_id),p_turno)-e.inicio))) end;
$$;
-- Cancela a agenda de uma cena encerrada e preserva o seu histórico.
create function rpg9.encerrar_agenda_da_cena() returns trigger
language plpgsql set search_path='' as $$
declare e rpg9.efeitos;
begin
    if tg_table_name='cenas' then
        for e in
            update rpg9.efeitos t set fim_manual=true,revisao_condicao=revisao_condicao+1
            where t.sala_id=old.sala_id and t.cena_id=old.id and not t.ativado and not t.fim_manual
            returning t.*
        loop
            if e.publico then
                perform rpg9.publicar_tempo(e.sala_id,e.cena_id,format('Efeito pendente encerrado com a cena · %s (E%s).',e.titulo,e.numero));
            end if;
        end loop;
    else
        for e in
            update rpg9.efeitos t set fim_manual=true,revisao_condicao=revisao_condicao+1
            where t.sala_id=old.sala_id and t.cena_id is null and not t.ativado and not t.fim_manual
                and t.sessao_origem is not distinct from old.sessao_ativa_id and t.rodada_cena_origem=old.cena_acoes
            returning t.*
        loop
            if e.publico then
                perform rpg9.publicar_tempo(e.sala_id,e.sessao_origem,format('Efeito pendente encerrado com a cena · %s (E%s).',e.titulo,e.numero));
            end if;
        end loop;
    end if;
    return new;
end $$;

revoke execute on function rpg9.encerrar_agenda_da_cena() from public, anon, authenticated;
create trigger encerrar_agenda_cena after update of estado on rpg9.cenas for each row
    when (old.estado is distinct from new.estado and new.estado='encerrada') execute function rpg9.encerrar_agenda_da_cena();
create trigger encerrar_agenda_principal after update of cena_acoes,sessao_ativa_id on rpg9.mesas for each row
    when (old.cena_acoes is distinct from new.cena_acoes or old.sessao_ativa_id is distinct from new.sessao_ativa_id)
    execute function rpg9.encerrar_agenda_da_cena();

-- Integrações nas rotinas existentes. Cada trecho deve ocorrer exatamente uma vez.
create function pg_temp.rpg9_integrar_tempo(rotina regprocedure, antes text, depois text) returns void
language plpgsql set search_path='' as $$
declare fonte text := pg_get_functiondef(rotina);
begin
    if (length(fonte)-length(replace(fonte,antes,'')))/length(antes)<>1 then
        raise exception 'A integração de % precisa ser revista.',rotina;
    end if;
    execute replace(fonte,antes,depois);
end $$;

select pg_temp.rpg9_integrar_tempo('rpg9.operar(uuid,text,jsonb)',
$antes$    if not v_mestre and p_acao in ('autorizar_excecao'$antes$,
$depois$    -- Turno, relógio, uso e resolução veem a mesma ordem de transações da sala.
    perform pg_advisory_xact_lock(hashtextextended(p_sala::text, 704));
    if not v_mestre and p_acao in ('avancar_relogio','cancelar_pendente','antecipar_pendente','autorizar_excecao'$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.operar(uuid,text,jsonb)',
$antes$    if (p_acao in ('responder_ataque'$antes$,
$depois$    if (p_acao in ('avancar_relogio','cancelar_pendente','antecipar_pendente','responder_ataque'$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.operar(uuid,text,jsonb)',
$antes$    if p_acao in ('escapar_condicao','ajudar_condicao','autorizar_excecao'$antes$,
$depois$    if p_acao in ('avancar_relogio','cancelar_pendente','antecipar_pendente','escapar_condicao','ajudar_condicao','autorizar_excecao'$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.operar(uuid,text,jsonb)',
$antes$        when 'avancar' then$antes$,
$depois$        when 'avancar_relogio' then perform rpg9.avancar_relogio(p_sala,p_dados);
        when 'cancelar_pendente','antecipar_pendente' then perform rpg9.gerir_efeito_pendente(p_sala,p_acao,p_dados);
        when 'avancar' then$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.operar(uuid,text,jsonb)',
$antes$            perform rpg9.aplicar_efeitos_do_turno(p_sala,(p_dados->>'turno')::integer+1);$antes$,
$depois$            perform rpg9.aplicar_efeitos_do_turno(p_sala,(p_dados->>'turno')::integer+1);
            perform rpg9.ativar_efeitos_do_turno(p_sala,(p_dados->>'turno')::integer+1);$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.estado(uuid)',
$antes$'faces_dado',rpg9.dado_faces(),$antes$,
$depois$'faces_dado',rpg9.dado_faces(),'minuto_narrativo',v_mesa.minuto_narrativo,$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.efeitos_ativos_da_ficha(uuid,uuid)',
$antes$and not a.encerrado and not e.fim_manual and not e.instantaneo and$antes$,
$depois$and not a.encerrado and e.ativado and not e.fim_manual and not e.instantaneo
        and coalesce(e.expira_minuto>rpg9.minuto_da_mesa(p_sala),true) and$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_efeitos_do_turno(uuid,integer)',
$antes$and not e.fim_manual and not a.encerrado and rpg9.ficha_na_cena$antes$,
$depois$and e.ativado and not e.fim_manual and not a.encerrado
              and coalesce(e.expira_minuto>rpg9.minuto_da_mesa(p_sala),true) and rpg9.ficha_na_cena$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_efeitos_do_turno(uuid,integer)',
$antes$    if exists(select from rpg9.cartas$antes$,
$depois$    for registro in
        select e.titulo,e.numero
        from rpg9.efeitos e
        where e.sala_id=p_sala and e.publico and e.ativado and not e.fim_manual and not e.instantaneo
          and (e.ativar_turno is not null or e.ativar_minuto is not null)
          and e.duracao_unidade='turnos' and e.duracao is not null
          and not rpg9.efeito_ativo(e,p_turno)
          and (
            exists(select from rpg9.efeitos_alvos a join rpg9.fichas f on f.id=a.ficha_id
                where a.efeito_id=e.id and f.passo=a.expira_passo and rpg9.ficha_na_cena(p_sala,f.id))
            or (e.cena_id is not distinct from rpg9.cena_atual() and p_turno=e.inicio+e.duracao
                and not exists(select from rpg9.efeitos_alvos a where a.efeito_id=e.id))
          )
        order by e.numero
    loop
        perform rpg9.publicar_dado(p_sala,format('Duração cumprida · %s (E%s).',registro.titulo,registro.numero));
    end loop;
    if exists(select from rpg9.cartas$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.estado_efeitos(public.salas,integer,boolean)',
$antes$(e.cena_id is not distinct from rpg9.cena_atual() or exists(select from rpg9.efeitos_alvos a where a.efeito_id=e.id and rpg9.ficha_na_cena(p_sala.id,a.ficha_id)))$antes$,
$depois$((not e.ativado and rpg9.origem_pendente_na_cena(e))
            or (e.ativado and (e.cena_id is not distinct from rpg9.cena_atual() or exists(
                select from rpg9.efeitos_alvos a where a.efeito_id=e.id and rpg9.ficha_na_cena(p_sala.id,a.ficha_id)))))$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.estado_efeitos(public.salas,integer,boolean)',
$antes$select e from manuais where not rpg9.efeito_ativo(e,p_turno)$antes$,
$depois$select e from manuais where not rpg9.pendente(e) and not rpg9.efeito_ativo(e,p_turno)$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.estado_efeitos(public.salas,integer,boolean)',
$antes$select e from manuais where rpg9.efeito_ativo(e,p_turno)$antes$,
$depois$select e from manuais where rpg9.pendente(e) or rpg9.efeito_ativo(e,p_turno)$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.pode_ler_efeito(public.salas,rpg9.efeitos)',
$antes$select p_efeito.sala_id=p_sala.id and ($antes$,
$depois$select p_efeito.sala_id=p_sala.id and (p_efeito.ativado or rpg9.origem_pendente_na_cena(p_efeito)) and ($depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.detalhes_do_efeito(rpg9.efeitos,integer,boolean)',
$antes$select (to_jsonb(p_efeito)-'sala_id') || jsonb_build_object($antes$,
$depois$select (to_jsonb(p_efeito)-array['sala_id','dados_ativacao','sessao_origem','rodada_cena_origem']) || jsonb_build_object(
        'pendente',rpg9.pendente(p_efeito),
        'restam_minutos',case when p_efeito.expira_minuto is not null
            then greatest(0,p_efeito.expira_minuto-rpg9.minuto_da_mesa(p_efeito.sala_id)) end,
        'ativar_em_minutos',case when p_efeito.ativar_minuto is not null and rpg9.pendente(p_efeito)
            then greatest(0,p_efeito.ativar_minuto-rpg9.minuto_da_mesa(p_efeito.sala_id)) end,
        'ativar_em_turnos',case when p_efeito.ativar_turno is not null and rpg9.pendente(p_efeito)
            then greatest(0,p_efeito.ativar_turno-coalesce((select c.turno from rpg9.cenas c where c.id=p_efeito.cena_id),p_turno)) end,$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.detalhes_do_efeito(rpg9.efeitos,integer,boolean)',
$antes$'ativo',not a.encerrado and not p_efeito.fim_manual and not p_efeito.instantaneo$antes$,
$depois$'ativo',not a.encerrado and rpg9.efeito_ativo(p_efeito,p_turno)$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.validar_independentes(jsonb)',
$antes$            perform rpg9.validar_etiquetas(efeito->'etiquetas');$antes$,
$depois$            perform rpg9.validar_tempo_efeito(efeito);
            perform rpg9.validar_etiquetas(efeito->'etiquetas');$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.validar_independentes(jsonb)',
$antes$'remover_condicao','etiquetas']$antes$,
$depois$'remover_condicao','etiquetas','latencia','duracao_unidade']$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.validar_uso(jsonb)',
$antes$'gatilhos','afinidades']$antes$,
$depois$'gatilhos','afinidades','recarga']$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.validar_uso(jsonb)',
$antes$    if p ? 'afinidades'$antes$,
$depois$    if p?'recarga' and (coalesce(p->>'recarga','') not in ('hora','dia','pessoa_dia')
        or (p->>'recarga'='pessoa_dia' and (defesa is not null or coalesce(a,'{}')='{}'))) then
        raise exception 'Escolha uma frequência válida. Uso por pessoa precisa de uma consequência e não pode ser configurado como defesa.';
    end if;
    if p ? 'afinidades'$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.validar_uso(jsonb)',
$antes$'etiquetas_dano','etiquetas']$antes$,
$depois$'etiquetas_dano','etiquetas','latencia','duracao_unidade']$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.validar_uso(jsonb)',
$antes$        perform rpg9.validar_etiquetas(a->'etiquetas_dano');$antes$,
$depois$        perform rpg9.validar_tempo_efeito(a);
        if a?'latencia' and not (a ?| array['titulo','texto','ajustes','reserva_dano']) then
            raise exception 'Configure o efeito principal ou ajuste a ativação no desfecho da consequência independente.';
        end if;
        perform rpg9.validar_etiquetas(a->'etiquetas_dano');$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)',
$antes$    v_aparar boolean;$antes$,
$depois$    pessoa_recarga uuid;
    v_aparar boolean;$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)',
$antes$        perform rpg9.conferir_condicao(p_sala.id,v_ficha.id,$antes$,
$depois$        pessoa_recarga:=case when v_carta.uso->>'recarga'='pessoa_dia' then (v_acao->>'pessoa_recarga')::uuid end;
        perform rpg9.usar_recarga(p_sala.id,v_carta,v_ficha.id,pessoa_recarga);
        perform rpg9.conferir_condicao(p_sala.id,v_ficha.id,$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)',
$antes$        insert into rpg9.cartas_em_jogo$antes$,
$depois$        if pessoa_recarga is not null then
            if alvo is not null and alvo<>pessoa_recarga then raise exception 'Use o mesmo alvo no ataque e na recarga por pessoa.'; end if;
            v_dados:=v_dados||jsonb_build_object('pessoa_recarga',pessoa_recarga);
        end if;
        insert into rpg9.cartas_em_jogo$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.consequencias_do_uso(rpg9.acoes_cartas,uuid[],jsonb)',
$antes$jsonb_build_object('alvos',to_jsonb(ids))$antes$,
$depois$jsonb_build_object('alvos',to_jsonb(ids),'acao_origem',acao.id,'carta_origem',acao.carta_id)$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.desfecho_do_uso(uuid,rpg9.testes_direcionados,boolean)',
$antes$'id',teste.id,'alvos',jsonb_build_array(teste.ficha_id)$antes$,
$depois$'id',teste.id,'alvos',jsonb_build_array(teste.ficha_id),'acao_origem',teste.regra->'acao_origem'$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.desfecho_do_uso(uuid,rpg9.testes_direcionados,boolean)',
$antes$return format(E'\n%s (E%s).',regra->>'titulo',numero);$antes$,
$depois$if exists(select from rpg9.efeitos e where e.id=teste.id and not e.ativado and not e.publico) then return ''; end if;
    return format(E'\n%s%s (E%s).',regra->>'titulo',case when exists(
        select from rpg9.efeitos e where e.id=teste.id and not e.ativado) then ' agendado' else '' end,numero);$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_falha_direcionada(uuid,rpg9.fichas,rpg9.testes_direcionados)',
$antes$if origem.consequencia?'etiquetas' and exists($antes$,
$depois$if coalesce((origem.consequencia#>>'{latencia,quantidade}')::int,0)=0 and origem.consequencia?'etiquetas' and exists($depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_falha_direcionada(uuid,rpg9.fichas,rpg9.testes_direcionados)',
$antes$         else '{}'::jsonb end);$antes$,
$depois$         else '{}'::jsonb end || jsonb_strip_nulls(jsonb_build_object('acao_origem',origem.id,'carta_origem',origem.carta_id,
            'latencia',origem.consequencia->'latencia','duracao_unidade',origem.consequencia->'duracao_unidade')));$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_falha_direcionada(uuid,rpg9.fichas,rpg9.testes_direcionados)',
$antes$return linha || format(E'\nConsequência aplicada à ficha (E%s).', numero);$antes$,
$depois$if exists(select from rpg9.efeitos e where e.id=efeito and not e.ativado) then
        if not coalesce((origem.consequencia->>'publico')::boolean,false) then return ''; end if;
        return linha || format(E'\nConsequência agendada (E%s).',numero);
    end if;
    return linha || format(E'\nConsequência aplicada à ficha (E%s).', numero);$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$    dano_tipificado boolean;$antes$,
$depois$    dano_tipificado boolean;
    retardado boolean;$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$        -- Uma consequência no usuário ou em alvos escolhidos tem destino próprio.$antes$,
$depois$        if a.dados?'pessoa_recarga' and ids is distinct from array[(a.dados->>'pessoa_recarga')::uuid] then
            raise exception 'Confirme a consequência para a pessoa escolhida no uso da carta.';
        end if;
        retardado:=coalesce((a.consequencia#>>'{latencia,quantidade}')::integer,0)>0;
        -- Uma consequência no usuário ou em alvos escolhidos tem destino próprio.$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$dano_tipificado := a.consequencia ?| array['etiquetas_dano','etiquetas'];$antes$,
$depois$dano_tipificado := retardado or a.consequencia ?| array['etiquetas_dano','etiquetas'];$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$                    if recebido>0 then$antes$,
$depois$                    if recebido>0 and not retardado then$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$                a.dados := a.dados||jsonb_build_object('dano_base',bruto,'dano_por_alvo',dano_por_alvo);$antes$,
$depois$                a.dados := a.dados||jsonb_build_object('dano_base',bruto,'dano_por_alvo',dano_por_alvo);
                if retardado and exists(select from jsonb_each_text(dano_por_alvo) j where j.value::integer>0) then
                    perform rpg9.controlar_efeito(p_sala,'dano_agendado',jsonb_build_object(
                        'titulo',left('Dano · '||a.nome,80),'latencia',a.consequencia->'latencia',
                        'alvos',to_jsonb(ids),'dano_confirmado',dano_por_alvo,'reserva',reserva,'portador',a.ficha_id,
                        'acao_origem',a.id,'carta_origem',a.carta_id,'publico',coalesce(a.consequencia->'publico','false')));
                end if;$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$            if a.consequencia?'etiquetas' then$antes$,
$depois$            if not retardado and a.consequencia?'etiquetas' then$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$'ajustes',ajustes,'alvos',to_jsonb(alvos_efeito))$antes$,
$depois$'ajustes',ajustes,'alvos',to_jsonb(alvos_efeito),'acao_origem',a.id,'carta_origem',a.carta_id)$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$select ' · Dano à '||reserva$antes$,
$depois$select (case when retardado then ' · Dano agendado à ' else ' · Dano à ' end)||reserva$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$format(' · %s absorveu %s. Estrutura %s. Dano à FV %s.'$antes$,
$depois$format(case when retardado then ' · %s absorveu %s. Estrutura %s. Dano agendado à FV %s.' else ' · %s absorveu %s. Estrutura %s. Dano à FV %s.' end$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.disparar_gatilhos(uuid,text,text,uuid,uuid,uuid,integer,integer)',
$antes$        if item.config->'efeito'?'etiquetas' and exists($antes$,
$depois$        if coalesce((item.config#>>'{efeito,latencia,quantidade}')::int,0)>0 and exists(
            select from rpg9.efeitos e where e.regra_gatilho=regra and (rpg9.pendente(e)
                or rpg9.efeito_ativo(e,(rpg9.mesa_da_cena(sala)).turno))
        ) then continue; end if;
        if coalesce((item.config#>>'{efeito,latencia,quantidade}')::int,0)=0 and item.config->'efeito'?'etiquetas' and exists($depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.disparar_gatilhos(uuid,text,text,uuid,uuid,uuid,integer,integer)',
$antes$jsonb_build_object('id',efeito,'alvos',jsonb_build_array(alvo))$antes$,
$depois$jsonb_build_object('id',efeito,'alvos',jsonb_build_array(alvo),'carta_origem',item.id,
                'evento_origem',evento,'origem_gatilho',origem)$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.disparar_gatilhos(uuid,text,text,uuid,uuid,uuid,integer,integer)',
$antes$and not instantaneo then vinculo end$antes$,
$depois$and (not instantaneo or not ativado) then vinculo end$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.remover_condicao_compativel(uuid,uuid,text,text)',
$antes$    select e.* into efeito from rpg9.efeitos_ativos_da_ficha(sala,alvo) e
    where e.carta_id is null and e.restricoes->>'tipo_condicao'=tipo order by e.numero limit 1;$antes$,
$depois$    select e.* into efeito from (
        select t.* from rpg9.efeitos_ativos_da_ficha(sala,alvo) t
        union all
        select t.* from rpg9.efeitos t join rpg9.efeitos_alvos a on a.efeito_id=t.id
        where t.sala_id=sala and a.ficha_id=alvo and not a.encerrado
            and rpg9.pendente(t) and rpg9.origem_pendente_na_cena(t)
    ) e where e.carta_id is null and e.restricoes->>'tipo_condicao'=tipo order by e.numero limit 1;$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.revisar_condicao(uuid,text,jsonb)',
$antes$and carta_id is null and not instantaneo and not fim_manual for update;$antes$,
$depois$and carta_id is null and ativado and not instantaneo and not fim_manual for update;$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.revisar_condicao(uuid,text,jsonb)',
$antes$t.passo+case when renovar then dur else e.duracao end$antes$,
$depois$case when e.duracao_unidade='turnos' then t.passo+case when renovar then dur else e.duracao end end$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.revisar_condicao(uuid,text,jsonb)',
$antes$            inicio=case when renovar then m.turno else inicio end$antes$,
$depois$            expira_minuto=case when renovar then m.minuto_narrativo+dur::bigint*rpg9.minutos_por_unidade(e.duracao_unidade) else expira_minuto end,
            inicio=case when renovar then m.turno else inicio end$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.revisar_condicao(uuid,text,jsonb)',
$antes$    if p_acao='ocorrencia' then$antes$,
$depois$    if e.expira_minuto is not null and e.expira_minuto<=m.minuto_narrativo then
        raise exception 'A duração deste efeito já foi cumprida.';
    end if;
    if p_acao='ocorrencia' then$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.recuperar_condicao(public.salas,text,jsonb)',
$antes$    if not found then raise exception 'A condição escolhida já não está ativa nessa ficha.'; end if;$antes$,
$depois$    if not found and acao='ajudar_condicao' then
        select e.* into efeito from rpg9.efeitos e join rpg9.efeitos_alvos a on a.efeito_id=e.id
        where e.sala_id=sala.id and e.id=efeito_id and a.ficha_id=alvo_id and not a.encerrado
            and rpg9.pendente(e) and rpg9.origem_pendente_na_cena(e) and e.restricoes?'ajuda_pa';
    end if;
    if efeito.id is null then raise exception 'A condição escolhida já não está ativa nessa ficha.'; end if;$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_falha_direcionada(uuid,rpg9.fichas,rpg9.testes_direcionados)',
$antes$    origem rpg9.acoes_cartas;$antes$,
$depois$    origem rpg9.acoes_cartas;
    tem_latencia boolean := false;$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_falha_direcionada(uuid,rpg9.fichas,rpg9.testes_direcionados)',
$antes$    if origem.id is not null then
        if coalesce((origem.consequencia#>>'{latencia,quantidade}')::int,0)=0$antes$,
$depois$    if origem.id is not null then
        tem_latencia:=coalesce((origem.consequencia#>>'{latencia,quantidade}')::int,0)>0;
        if not tem_latencia$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_falha_direcionada(uuid,rpg9.fichas,rpg9.testes_direcionados)',
$antes$    if (ajustes is null or ajustes='{}') and not coalesce(origem.consequencia?'etiquetas',false) then return linha; end if;$antes$,
$depois$    if (ajustes is null or ajustes='{}') and not tem_latencia and not coalesce(origem.consequencia?'etiquetas',false) then return linha; end if;$depois$);

select pg_temp.rpg9_integrar_tempo('rpg9.aplicar_falha_direcionada(uuid,rpg9.fichas,rpg9.testes_direcionados)',
$antes$    if ajustes='{}' and not coalesce(origem.consequencia?'etiquetas',false) then return linha; end if;$antes$,
$depois$    if ajustes='{}' and not tem_latencia and not coalesce(origem.consequencia?'etiquetas',false) then return linha; end if;$depois$);
