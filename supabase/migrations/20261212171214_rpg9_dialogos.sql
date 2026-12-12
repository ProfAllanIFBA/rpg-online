-- Diálogos pertencem à cena. Só a projeção autorizada sai do schema interno.
create table rpg9.dialogos (
    id uuid primary key,
    cena_id uuid not null references rpg9.cenas(id) on delete cascade,
    npc_id uuid references rpg9.fichas(id) on delete set null,
    interlocutor text not null,
    enunciado text not null check (char_length(enunciado) between 1 and 2000),
    opcoes jsonb not null,
    estado text not null default 'rascunho' check (estado in ('rascunho','aberto','proposta','teste','resolvido','encerrado','arquivado')),
    revisao integer not null default 1,
    ficha_id uuid references rpg9.fichas(id) on delete set null,
    autor_proposta uuid,
    proposta text,
    decisao jsonb,
    teste_id uuid unique references rpg9.testes_direcionados(id) on delete set null,
    resultado jsonb,
    criado_em timestamptz not null default clock_timestamp()
);
create index dialogos_cena on rpg9.dialogos(cena_id, criado_em, id);
alter table rpg9.dialogos enable row level security;
revoke all on rpg9.dialogos from public, anon, authenticated;

create function rpg9.projetar_dialogos(s public.salas, cena uuid)
returns jsonb language sql stable set search_path='' as $$
    select coalesce(jsonb_agg(
        jsonb_build_object('id',d.id,'interlocutor',d.interlocutor,'enunciado',d.enunciado,
            'estado',d.estado,'revisao',d.revisao,
            'resultado',case when priv.mestre then d.resultado else d.resultado - 'reservado' end,
            'proposta',case when priv.mestre or d.autor_proposta=auth.uid() then d.proposta end,
            'personagem',case when priv.mestre or d.autor_proposta=auth.uid() then f.nome end,
            'opcoes',case when priv.mestre then d.opcoes else coalesce((
                select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                    'id',o->'id','nome',o->'nome','pa',o->'pa','requisito',o->'requisito',
                    'item',carta.nome,'atributo',o->'atributo',
                    'nd',case when not (o->>'nd_reservada')::boolean then o->'nd' end
                )) order by pos)
                from jsonb_array_elements(d.opcoes) with ordinality a(o,pos)
                left join rpg9.cartas carta on carta.sala_id=s.id and carta.id=(o->>'carta_id')::uuid
                where (o->>'visivel')::boolean
            ),'[]'::jsonb) end,
            'teste',case when d.estado='teste' and (priv.mestre or f.dono_id=auth.uid()) then
                jsonb_build_object('id',t.id,'ficha',f.nome,'atributo',t.regra->>'atributo',
                    'faces',t.faces_dado,'nd',case when priv.mestre or not (t.regra?'nd_dialogo_reservada') then t.nd end,
                    'pode_rolar',case when f.tipo='npc' then priv.mestre else f.dono_id=auth.uid() end)
            end
        ) || case when priv.mestre then jsonb_build_object('npc_id',d.npc_id) else '{}'::jsonb end
        order by d.criado_em,d.id), '[]'::jsonb)
    from rpg9.dialogos d join rpg9.cenas c on c.id=d.cena_id and c.sala_id=s.id
    left join rpg9.fichas f on f.id=d.ficha_id
    left join rpg9.testes_direcionados t on t.id=d.teste_id
    cross join lateral (select s.mestre_id=auth.uid() mestre) priv
    where d.cena_id=cena and (priv.mestre or (d.estado not in ('rascunho','arquivado') and rpg9.participa_cena(s.id,auth.uid())))
$$;

create function rpg9.validar_desfecho_dialogo(d jsonb)
returns void language plpgsql set search_path='' as $$
begin
    if jsonb_typeof(d) is distinct from 'object' or d-array['narrativa','ajustes','duracao','publico']<>'{}'
        or jsonb_typeof(d->'publico') is distinct from 'boolean' then
        raise exception 'Confira o desfecho e sua visibilidade.';
    end if;
    perform rpg9.validar_teste_direcionado(d||'{"titulo":"Desfecho","atributo":"C","nd":1}');
end;
$$;

create function rpg9.validar_opcao_dialogo(sala uuid, o jsonb)
returns void language plpgsql set search_path='' as $$
begin
    if jsonb_typeof(o) is distinct from 'object' or (o->>'id')::uuid is null
        or coalesce(char_length(trim(o->>'nome')),0) not between 1 and 80
        or coalesce(char_length(o->>'requisito'),0)>240
        or coalesce((o->>'pa')::int,-1) not between 0 and 9999
        or jsonb_typeof(o->'visivel') is distinct from 'boolean'
        or jsonb_typeof(o->'nd_reservada') is distinct from 'boolean' then
        raise exception 'Confira o nome, os requisitos, a visibilidade e o custo em PA.';
    end if;
    perform rpg9.validar_solucao_objeto(sala,jsonb_build_object(
        'nome',o->>'nome','carta_id',o->>'carta_id','atributo',o->>'atributo','nd',o->'nd'));
    perform rpg9.validar_desfecho_dialogo(o->'sucesso');
    perform rpg9.validar_desfecho_dialogo(o->'falha');
end;
$$;

create function rpg9.conferir_ficha_dialogo(s public.salas, ficha uuid, arbitrar boolean, regra jsonb)
returns rpg9.fichas language plpgsql set search_path='' as $$
declare
    f rpg9.fichas;
begin
    select * into f from rpg9.fichas where id=ficha and sala_id=s.id for update;
    if f.id is null or not rpg9.ficha_na_cena(s.id,f.id)
        or not ((f.tipo='npc' and s.mestre_id=auth.uid()) or (f.tipo='jogador' and f.formacao_confirmada
            and (f.dono_id=auth.uid() or (arbitrar and s.mestre_id=auth.uid()))
            and exists(select from public.participantes p where p.sala_id=s.id and p.usuario_id=f.dono_id))) then
        raise exception 'Escolha uma ficha autorizada do elenco da cena.';
    end if;
    if coalesce((rpg9.condicao(s.id,f.id)->>'fora')::boolean,false) then raise exception 'Personagem fora de jogo.'; end if;
    if regra->>'carta_id' is not null and not exists(select from rpg9.vinculos v where v.sala_id=s.id and v.ficha_id=f.id
        and v.carta_id=(regra->>'carta_id')::uuid and v.quantidade>0 and not v.descartada
        and rpg9.ficha_tem_carta(s.id,f.id,v.carta_id)) then raise exception 'Falta a carta ou o item exigido.'; end if;
    return f;
end;
$$;

create function rpg9.cobrar_dialogo(f rpg9.fichas, regra jsonb)
returns integer language plpgsql set search_path='' as $$
declare
    custo integer := coalesce((regra->>'pa')::int,0);
begin
    if custo=0 or not (rpg9.mesa_da_cena(f.sala_id)).turnos_ativos then return 0; end if;
    if custo>greatest(0, f.pa::bigint+rpg9.ajuste_pa_condicoes(f.sala_id,f.id)-rpg9.pa_de_protecao(f.sala_id,f.id)) then
        raise exception 'Sem PA suficiente para esta opção.';
    end if;
    update rpg9.fichas set pa=pa-custo,revisao=revisao+1 where id=f.id;
    return custo;
end;
$$;

create function rpg9.finalizar_dialogo(sala uuid, d rpg9.dialogos, f rpg9.fichas, passou boolean, custo integer)
returns void language plpgsql set search_path='' as $$
declare
    desfecho jsonb := case when passou then d.decisao->'sucesso' else d.decisao->'falha' end;
    publico boolean := (d.decisao->>'visivel')::boolean and (desfecho->>'publico')::boolean;
    texto text := nullif(trim(desfecho->>'narrativa'),'');
    relato text := concat_ws(' · ',d.interlocutor,f.nome,d.decisao->>'nome',
        case when passou then 'Sucesso' else 'Falha' end,case when custo>0 then custo||' PA' end);
begin
    if coalesce(desfecho->'ajustes','{}')<>'{}' then
        perform rpg9.controlar_efeito(sala,'efeito',jsonb_build_object(
            'id',d.id,'titulo','Desfecho de diálogo','texto',texto,'alvos',jsonb_build_array(f.id),
            'ajustes',desfecho->'ajustes','duracao',desfecho->'duracao','publico',publico));
    end if;
    if publico and texto is not null then relato:=relato||E'\n'||texto; end if;
    update rpg9.dialogos set estado='resolvido',revisao=revisao+1,
        resultado=jsonb_build_object('relato',relato,'reservado',case when not publico then desfecho end) where id=d.id;
    perform rpg9.publicar_dado(sala,relato);
    perform rpg9.notificar_cena(sala);
end;
$$;

create function rpg9.operar_dialogo(s public.salas, acao text, dados jsonb)
returns uuid language plpgsql set search_path='' as $$
declare
    mestre boolean := s.mestre_id=auth.uid();
    ident uuid := (dados->>'id')::uuid;
    revisao integer := (dados->>'revisao')::int;
    contexto rpg9.cenas;
    d rpg9.dialogos;
    f rpg9.fichas;
    regra jsonb;
    texto text;
    nome_npc text;
    dado_faces integer;
    teste uuid;
begin
    if not mestre and acao not in ('escolher_dialogo','propor_dialogo') then raise exception 'Somente o mestre pode fazer isso.'; end if;
    select * into contexto from rpg9.cenas where id=rpg9.cena_atual() and sala_id=s.id;
    if ident is null or contexto.id is null or (dados->>'cena_id')::uuid is distinct from contexto.id
        or (dados->>'sessao_id')::uuid is distinct from contexto.sessao_id
        or not ((acao='salvar_dialogo' and contexto.estado='preparada') or
            (contexto.estado='aberta' and contexto.sessao_id is not distinct from rpg9.sessao_ativa(s.id)))
        or (not mestre and not rpg9.participa_cena(s.id,auth.uid())) then
        raise exception 'Abra a cena autorizada para usar o diálogo.';
    end if;

    select * into d from rpg9.dialogos where id=ident and cena_id=contexto.id for update;
    if d.revisao is distinct from revisao or (not mestre and d.estado in ('rascunho','arquivado'))
        or (d.id is null and acao<>'salvar_dialogo') then
        raise exception 'Diálogo indisponível ou atualizado. Abra a cena novamente.';
    end if;

    if acao in ('liberar_dialogo','escolher_dialogo','propor_dialogo') and
        (d.npc_id is null or not rpg9.ficha_na_cena(s.id,d.npc_id)) then
        raise exception 'O NPC do diálogo precisa estar no elenco da cena.';
    end if;

    if acao='salvar_dialogo' then
        if d.id is not null and d.estado not in ('rascunho','aberto') then raise exception 'A decisão já está em andamento ou encerrada.'; end if;
        select nome into nome_npc from rpg9.fichas where id=(dados->>'npc_id')::uuid and sala_id=s.id
            and tipo='npc' and rpg9.ficha_na_cena(s.id,id);
        if not found then raise exception 'Escolha um NPC do elenco da cena.'; end if;
        texto:=trim(dados->>'enunciado');
        if coalesce(char_length(texto),0) not between 1 and 2000
            or jsonb_typeof(dados->'opcoes') is distinct from 'array' then raise exception 'Informe o enunciado e as opções.'; end if;
        if jsonb_array_length(dados->'opcoes')>12 then raise exception 'O diálogo pode ter até 12 opções.'; end if;
        for regra in select value from jsonb_array_elements(dados->'opcoes') loop
            perform rpg9.validar_opcao_dialogo(s.id,regra);
        end loop;
        if (select count(distinct (o->>'id')::uuid) from jsonb_array_elements(dados->'opcoes') o)<>jsonb_array_length(dados->'opcoes') then
            raise exception 'Cada opção deve ter uma identificação única.';
        end if;
        if d.id is null then
            insert into rpg9.dialogos(id,cena_id,npc_id,interlocutor,enunciado,opcoes)
            values(ident,contexto.id,(dados->>'npc_id')::uuid,nome_npc,texto,dados->'opcoes');
        else
            update rpg9.dialogos set npc_id=(dados->>'npc_id')::uuid,interlocutor=nome_npc,enunciado=texto,
                opcoes=dados->'opcoes',revisao=d.revisao+1 where id=d.id;
        end if;
    elsif acao='liberar_dialogo' and d.estado='rascunho' then
        update rpg9.dialogos set estado='aberto',revisao=d.revisao+1 where id=d.id;
        perform rpg9.publicar_dado(s.id,d.interlocutor||' abriu um diálogo. Veja as opções e proponha ações em Cena → Diálogos.');
    elsif acao='encerrar_dialogo' and d.estado in ('rascunho','aberto','proposta') then
        update rpg9.dialogos set estado=case when d.estado='rascunho' then 'arquivado' else 'encerrado' end,
            revisao=d.revisao+1 where id=d.id;
    elsif acao='devolver_dialogo' and d.estado='proposta' then
        update rpg9.dialogos set estado='aberto',ficha_id=null,autor_proposta=null,proposta=null,revisao=d.revisao+1 where id=d.id;
        perform rpg9.publicar_dado(s.id,'O mestre reabriu as opções do diálogo com '||d.interlocutor||'.');
    elsif acao='propor_dialogo' and d.estado='aberto' then
        f:=rpg9.conferir_ficha_dialogo(s,(dados->>'ficha_id')::uuid,false,'{}');
        texto:=trim(dados->>'proposta');
        if coalesce(char_length(texto),0) not between 1 and 1000 then raise exception 'Descreva a ação livre em até 1.000 caracteres.'; end if;
        update rpg9.dialogos set estado='proposta',ficha_id=f.id,autor_proposta=auth.uid(),
            proposta=texto,revisao=d.revisao+1 where id=d.id;
        perform rpg9.publicar_dado(s.id,f.nome||' propôs uma ação livre no diálogo com '||d.interlocutor||'. Aguarda o mestre.');
    elsif (acao='escolher_dialogo' and d.estado='aberto') or (acao='arbitrar_dialogo' and d.estado='proposta') then
        if acao='escolher_dialogo' then
            select o into regra from jsonb_array_elements(d.opcoes) o
            where o->>'id'=dados->>'opcao_id' and (mestre or (o->>'visivel')::boolean);
            if not found then raise exception 'Opção indisponível.'; end if;
            f:=rpg9.conferir_ficha_dialogo(s,(dados->>'ficha_id')::uuid,false,regra);
            -- Uma escolha reservada feita pelo mestre não publica o nome da opção.
            if not (regra->>'visivel')::boolean then regra:=regra||'{"nome":"Decisão do mestre"}'; end if;
        else
            regra:=jsonb_build_object('id',d.id,'nome','Ação livre','visivel',true,'pa',0,
                'atributo',dados->>'atributo','nd',dados->'nd','nd_reservada',dados->'nd_reservada',
                'sucesso',dados->'sucesso','falha',dados->'falha');
            if coalesce(dados->>'modo','') not in ('sucesso','falha','teste')
                or ((dados->>'modo'='teste')<>(regra->>'atributo' is not null)) then raise exception 'Escolha como arbitrar a proposta.'; end if;
            perform rpg9.validar_opcao_dialogo(s.id,regra);
            f:=rpg9.conferir_ficha_dialogo(s,d.ficha_id,true,regra);
        end if;
        d.decisao:=regra;
        update rpg9.dialogos set ficha_id=f.id,decisao=regra where id=d.id;
        if regra->>'atributo' is null then
            perform rpg9.finalizar_dialogo(s.id,d,f,coalesce(dados->>'modo'<>'falha',true) or acao='escolher_dialogo',
                rpg9.cobrar_dialogo(f,regra));
            return d.id;
        end if;
        perform rpg9.conferir_condicao(s.id,f.id,'teste');
        dado_faces:=rpg9.dado_faces(s.id);
        texto:=d.interlocutor||' · '||(regra->>'nome');
        insert into rpg9.testes_direcionados(sala_id,lote,chat_id,ficha_id,titulo,nd,regra,faces_dado)
        values(s.id,gen_random_uuid(),rpg9.chat_atual(s.id),f.id,texto,(regra->>'nd')::int,
            rpg9.validar_teste_direcionado(jsonb_build_object('titulo',texto,'atributo',regra->>'atributo','nd',regra->'nd'))
            ||'{"teste_dialogo":true}'::jsonb
            ||case when (regra->>'nd_reservada')::boolean or not (regra->>'visivel')::boolean then '{"nd_dialogo_reservada":true}'::jsonb else '{}'::jsonb end,
            dado_faces)
        returning id into teste;
        update rpg9.dialogos set estado='teste',teste_id=teste,revisao=d.revisao+1 where id=d.id;
        perform rpg9.publicar_dado(s.id,format('Teste de diálogo · %s · %s · 1d (d%s) + %s · %s. Role em Cena → Diálogos.',
            texto,f.nome,dado_faces,regra->>'atributo',
            case when (regra->>'nd_reservada')::boolean or not (regra->>'visivel')::boolean then 'ND reservada' else 'ND '||(regra->>'nd') end));
    else
        raise exception 'Diálogo indisponível para esta ação.';
    end if;
    perform rpg9.notificar_cena(s.id);
    return ident;
end;
$$;

create function rpg9.resolver_teste_dialogo(s public.salas, acao text, dados jsonb)
returns jsonb language plpgsql set search_path='' as $$
declare
    d rpg9.dialogos;
    f rpg9.fichas;
    t rpg9.testes_direcionados;
    evento jsonb;
    custo integer;
begin
    select ds.* into d from rpg9.dialogos ds join rpg9.cenas c on c.id=ds.cena_id
    where ds.teste_id=(dados->>'id')::uuid and c.sala_id=s.id for update of ds;
    if not found then return rpg9.resolver_teste_objeto(s,acao,dados); end if;
    if d.cena_id is distinct from rpg9.cena_atual() then raise exception 'Abra a cena do diálogo.'; end if;
    if d.estado<>'teste' then return null; end if;

    if acao='cancelar_teste_direcionado' then
        evento:=rpg9.resolver_teste_direcionado(s,acao,dados);
        update rpg9.dialogos set estado=case when d.proposta is null then 'aberto' else 'proposta' end,
            ficha_id=case when d.proposta is not null then d.ficha_id end,
            teste_id=null,decisao=null,revisao=revisao+1 where id=d.id;
        perform rpg9.notificar_cena(s.id);
    else
        f:=rpg9.conferir_ficha_dialogo(s,d.ficha_id,false,d.decisao);
        custo:=rpg9.cobrar_dialogo(f,d.decisao);
        evento:=rpg9.resolver_teste_direcionado(s,acao,dados);
        select * into strict t from rpg9.testes_direcionados where id=d.teste_id;
        if evento is null or t.resultado->>'sucesso' is null then raise exception 'O teste de diálogo está indisponível.'; end if;
        perform rpg9.finalizar_dialogo(s.id,d,f,(t.resultado->>'sucesso')::boolean,custo);
    end if;
    return evento;
end;
$$;

revoke all on function rpg9.projetar_dialogos(public.salas,uuid),rpg9.validar_desfecho_dialogo(jsonb),
    rpg9.validar_opcao_dialogo(uuid,jsonb),rpg9.conferir_ficha_dialogo(public.salas,uuid,boolean,jsonb),
    rpg9.cobrar_dialogo(rpg9.fichas,jsonb),rpg9.finalizar_dialogo(uuid,rpg9.dialogos,rpg9.fichas,boolean,integer),
    rpg9.operar_dialogo(public.salas,text,jsonb),rpg9.resolver_teste_dialogo(public.salas,text,jsonb) from public,anon,authenticated;

-- Integração localizada com o roteador de cena e o teste direcionado. A decisão
-- tem seu controle de rolagem na Cena, sem bloquear o dado avulso no chat.
do $$
declare
    mudanca record;
    def text;
begin
    for mudanca in select * from (values
        ('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure,
            $a$rpg9.projetar_ambientacao(p_cena, s.mestre_id = auth.uid()));$a$,
            $b$rpg9.projetar_ambientacao(p_cena, s.mestre_id = auth.uid()),
                  'dialogos', rpg9.projetar_dialogos(s,p_cena));$b$),
        ('rpg9.operar(uuid,text,jsonb)'::regprocedure,
            $a$    case p_acao$a$,
            $b$    case p_acao
        when 'salvar_dialogo','liberar_dialogo','encerrar_dialogo','escolher_dialogo','propor_dialogo','arbitrar_dialogo','devolver_dialogo'
            then v_id:=rpg9.operar_dialogo(v_sala,p_acao,p_dados);$b$),
        ('rpg9.operar(uuid,text,jsonb)'::regprocedure,
            $a$v_evento := rpg9.resolver_teste_objeto(v_sala,p_acao,p_dados)$a$,
            $b$v_evento := rpg9.resolver_teste_dialogo(v_sala,p_acao,p_dados)$b$),
        ('rpg9.pode_ler_efeito(public.salas,rpg9.efeitos)'::regprocedure,
            $a$where a.efeito_id=p_efeito.id and f.dono_id=auth.uid())$a$,
            $b$where a.efeito_id=p_efeito.id and f.dono_id=auth.uid()
                and (p_efeito.publico or not exists(select from rpg9.dialogos d where d.id=p_efeito.id)))$b$),
        ('rpg9.pendencias_direcionadas(public.salas)'::regprocedure,
            $a$and t.resolvido_em is null$a$,
            $b$and t.resolvido_em is null and not (t.regra?'teste_dialogo')$b$),
        ('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)'::regprocedure,
            $a$= %s · ND %s · %s'$a$,
            $b$= %s · %s · %s'$b$),
        ('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)'::regprocedure,
            $a$total,teste.nd,case when passou$a$,
            $b$total,case when teste.regra?'nd_dialogo_reservada' then 'ND reservada' else 'ND '||teste.nd end,case when passou$b$),
        ('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)'::regprocedure,
            $a$case when mestre then teste.titulo else 'Teste' end$a$,
            $b$case when mestre or teste.regra?'teste_dialogo' then teste.titulo else 'Teste' end$b$)
    ) p(proc,antes,depois) loop
        def:=pg_get_functiondef(mudanca.proc);
        if length(def)-length(replace(def,mudanca.antes,''))<>length(mudanca.antes) then
            raise exception 'Integração inesperada: %',mudanca.proc;
        end if;
        execute replace(def,mudanca.antes,mudanca.depois);
    end loop;
end;
$$;
