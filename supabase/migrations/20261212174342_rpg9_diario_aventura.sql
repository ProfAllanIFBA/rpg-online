create table rpg9.diario (
    sala_id uuid not null references public.salas(id) on delete cascade,
    id uuid not null,
    tipo text not null check (tipo in ('principal','secundario','descoberta','local')),
    titulo text not null check (char_length(titulo) between 1 and 100),
    descricao text not null default '' check (char_length(descricao)<=2000),
    requisitos text not null default '' check (char_length(requisitos)<=1000),
    visivel boolean not null default false,
    meta integer check (meta between 1 and 9999),
    progresso integer not null default 0 check (progresso between 0 and coalesce(meta,0)),
    proximo_id uuid,
    fonte_tipo text check (fonte_tipo in ('objeto','dialogo')),
    fonte_id uuid,
    opcao_id uuid,
    desfecho boolean,
    avanco integer check (avanco between 1 and 9999),
    itens jsonb not null default '[]',
    destino_id uuid,
    concluido_em timestamptz,
    liberacao_processada boolean not null default false,
    entregue_em timestamptz,
    criado_em timestamptz not null default clock_timestamp(),
    revisao integer not null default 1,
    primary key (sala_id,id),
    foreign key (sala_id,proximo_id) references rpg9.diario(sala_id,id),
    check ((tipo in ('principal','secundario'))=(meta is not null)),
    check ((fonte_tipo is null)=(fonte_id is null) and (fonte_id is null)=(desfecho is null)),
    check (opcao_id is null or fonte_tipo='dialogo')
);
create index diario_por_fonte on rpg9.diario(sala_id,fonte_tipo,fonte_id,desfecho)
    where concluido_em is null and fonte_id is not null;
create index diario_por_proximo on rpg9.diario(sala_id,proximo_id) where proximo_id is not null;

create table rpg9.diario_historico (
    sala_id uuid not null,
    entrada_id uuid not null,
    id uuid not null,
    progresso integer not null,
    conclusao boolean not null,
    registrado_em timestamptz not null default clock_timestamp(),
    primary key (sala_id,entrada_id,id),
    foreign key (sala_id,entrada_id) references rpg9.diario(sala_id,id) on delete cascade
);

alter table rpg9.diario enable row level security;
alter table rpg9.diario_historico enable row level security;
revoke all on rpg9.diario,rpg9.diario_historico from public,anon,authenticated;

create function rpg9.projetar_diario(sala uuid, mestre boolean, entrada uuid)
returns jsonb language sql stable set search_path='' as $$
    select coalesce(jsonb_agg(
        jsonb_build_object('id',d.id,'tipo',d.tipo,'titulo',d.titulo,'descricao',d.descricao,
            'meta',d.meta,'progresso',d.progresso,'concluido_em',d.concluido_em,'entregue_em',d.entregue_em,
            'historico',coalesce((select jsonb_agg(jsonb_build_object('progresso',h.progresso,
                'conclusao',h.conclusao,'registrado_em',h.registrado_em) order by h.registrado_em,h.id)
                from rpg9.diario_historico h where h.sala_id=d.sala_id and h.entrada_id=d.id),'[]'),
            'recompensas',coalesce((select jsonb_agg(jsonb_build_object('nome',c.nome,'quantidade',i.item->'quantidade')
                order by i.ordem)
                from jsonb_array_elements(d.itens) with ordinality i(item,ordem)
                join rpg9.cartas c on c.sala_id=d.sala_id and c.id=(i.item->>'carta_id')::uuid
                where mestre or (d.entregue_em is not null and (c.publica or auth.uid()=any(c.disponivel_para)))),'[]'))
        || case when mestre then to_jsonb(d)-'sala_id' else '{}'::jsonb end
        order by d.criado_em,d.id),'[]')
    from rpg9.diario d where d.sala_id=sala and (entrada is null or d.id=entrada) and (mestre or d.visivel)
$$;

create function rpg9.consultar_diario(sala uuid, entrada uuid, catalogo boolean)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
    s public.salas:=rpg9.acesso(sala);
    mestre boolean:=s.mestre_id=auth.uid();
    entradas jsonb;
begin
    if s.modo<>'rpg9' then raise exception 'Selecione uma mesa RPG 9.'; end if;
    if coalesce(catalogo,false) and not mestre then raise insufficient_privilege using message='Somente o mestre configura o diário.'; end if;
    entradas:=rpg9.projetar_diario(sala,mestre,entrada);
    if entrada is not null and entradas='[]' then raise no_data_found using message='Entrada do diário indisponível.'; end if;
    if not coalesce(catalogo,false) then return jsonb_build_object('entradas',entradas); end if;

    return jsonb_build_object('entradas',entradas,
        'fontes',coalesce((select jsonb_agg(to_jsonb(f) order by f.local,f.nome,f.id) from (
            select 'objeto' as tipo,o.id,o.nome,coalesce(c.nome,'Mesa principal') as local,null::jsonb as opcoes
            from rpg9.objetos_cena o left join rpg9.cenas c on c.id=o.cena_id
            where o.sala_id=sala and not o.resolvido and coalesce(c.estado,'aberta') in ('preparada','aberta')
            union all
            select 'dialogo',d.id,d.interlocutor||' · '||left(d.enunciado,80),c.nome,
                (select jsonb_agg(jsonb_build_object('id',op->>'id','nome',op->>'nome'))
                    from jsonb_array_elements(d.opcoes) op)
            from rpg9.dialogos d join rpg9.cenas c on c.id=d.cena_id
            where c.sala_id=sala and c.estado in ('preparada','aberta') and d.estado in ('rascunho','aberto','proposta','teste')
        ) f),'[]'),
        'destinos',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome) order by f.nome,f.id)
            from rpg9.fichas f where f.sala_id=sala and (f.tipo='npc' or (f.tipo='jogador' and f.formacao_confirmada))),'[]'),
        'cartas',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'nome',c.nome) order by c.nome,c.id)
            from rpg9.cartas c where c.sala_id=sala and not c.basica and c.estrutural is null),'[]'));
end $$;

create function rpg9.sinalizar_diario(sala uuid) returns void language sql set search_path='' as $$
    select realtime.send('{}'::jsonb,'rpg9_diario_alterado','mesa-'||sala::text,true)
$$;

-- Uma entrega recusada pelo inventário fica pendente. A arbitragem e o desfecho já confirmado continuam válidos.
create function rpg9.recompensar_diario(d rpg9.diario, destino uuid)
returns boolean language plpgsql set search_path='' as $$
declare
    ficha_revisao integer;
begin
    if not d.visivel or d.concluido_em is null or d.entregue_em is not null or d.itens='[]' or destino is null then
        return false;
    end if;
    select f.revisao into ficha_revisao from rpg9.fichas f where f.sala_id=d.sala_id and f.id=destino
    for no key update;
    if not found then return false; end if;
    perform rpg9.entregar_recompensa(d.sala_id,'entregar_recompensa',jsonb_build_object(
        'destino',destino,'revisao',ficha_revisao,'itens',d.itens));
    update rpg9.diario set entregue_em=clock_timestamp(),destino_id=destino,revisao=revisao+1
    where sala_id=d.sala_id and id=d.id;
    return true;
exception when raise_exception or no_data_found then
    return false;
end $$;

-- Chamado sob o bloqueio de escrita da sala, compartilhado com as etapas 11 e 20.
create function rpg9.publicar_conclusoes_diario(d rpg9.diario) returns void
language plpgsql set search_path='' as $$
begin
    while d.visivel and d.concluido_em is not null and not d.liberacao_processada loop
        update rpg9.diario set liberacao_processada=true where sala_id=d.sala_id and id=d.id;
        perform rpg9.recompensar_diario(d,d.destino_id);
        exit when d.proximo_id is null;
        update rpg9.diario set visivel=true,revisao=revisao+1
        where sala_id=d.sala_id and id=d.proximo_id and not visivel returning * into d;
        exit when not found;
    end loop;
end $$;

create function rpg9.registrar_progresso_diario(d rpg9.diario, marco uuid, valor integer, ficha uuid)
returns boolean language plpgsql set search_path='' as $$
begin
    if d.meta is null or d.concluido_em is not null or valor=d.progresso then return false; end if;
    insert into rpg9.diario_historico(sala_id,entrada_id,id,progresso,conclusao)
    values(d.sala_id,d.id,marco,valor,valor=d.meta) on conflict do nothing;
    if not found then return false; end if;

    update rpg9.diario set progresso=valor,revisao=revisao+1,
        concluido_em=case when valor=meta then clock_timestamp() end,
        destino_id=case when valor=meta and itens<>'[]' then coalesce(destino_id,ficha) else destino_id end
    where sala_id=d.sala_id and id=d.id returning * into d;
    perform rpg9.publicar_conclusoes_diario(d);
    return true;
end $$;

create function rpg9.desfecho_diario(sala uuid, tipo_fonte text, fonte uuid, opcao uuid, sucesso boolean, ficha uuid)
returns void language plpgsql set search_path='' as $$
declare
    entrada uuid;
    d rpg9.diario;
    mudou boolean:=false;
begin
    for entrada in select id from rpg9.diario
        where sala_id=sala and fonte_tipo=tipo_fonte and fonte_id=fonte and desfecho=sucesso
            and (opcao_id is null or opcao_id=opcao) and concluido_em is null
        order by id
    loop
        select * into strict d from rpg9.diario where sala_id=sala and id=entrada;
        if rpg9.registrar_progresso_diario(d,fonte,least(d.meta,d.progresso+coalesce(d.avanco,d.meta)),ficha) then
            mudou:=mudou or d.visivel;
        end if;
    end loop;
    if mudou then perform rpg9.sinalizar_diario(sala); end if;
end $$;

create function rpg9.operar_diario(sala uuid, acao text, dados jsonb)
returns void language plpgsql security definer set search_path='' as $$
<<edicao>>
declare
    s public.salas:=rpg9.acesso(sala,true);
    ident uuid:=(dados->>'id')::uuid;
    d rpg9.diario;
    tipo text:=dados->>'tipo';
    titulo text:=trim(dados->>'titulo');
    descricao text:=coalesce(trim(dados->>'descricao'),'');
    requisitos text:=coalesce(trim(dados->>'requisitos'),'');
    meta integer:=(dados->>'meta')::int;
    proximo uuid:=(dados->>'proximo_id')::uuid;
    fonte_tipo text:=dados->>'fonte_tipo';
    fonte uuid:=(dados->>'fonte_id')::uuid;
    opcao uuid:=(dados->>'opcao_id')::uuid;
    desfecho boolean:=(dados->>'desfecho')::boolean;
    avanco integer:=(dados->>'avanco')::int;
    itens jsonb:=coalesce(dados->'itens','[]');
    destino uuid:=(dados->>'destino_id')::uuid;
    quantidade integer:=(dados->>'progresso')::int;
    visivel boolean;
    notificar boolean:=false;
begin
    if s.modo<>'rpg9' or s.mestre_id is distinct from auth.uid() then
        raise insufficient_privilege using message='Somente o mestre do RPG 9 pode alterar o diário.';
    end if;

    select * into d from rpg9.diario where sala_id=sala and id=ident;
    if ident is null or d.revisao is distinct from (dados->>'revisao')::int
        or (d.id is null and acao<>'salvar') then
        raise no_data_found using message='Entrada indisponível ou alterada. Atualize o diário.';
    end if;
    notificar:=coalesce(d.visivel,false);

    case acao
    when 'salvar' then
        if coalesce(tipo,'') not in ('principal','secundario','descoberta','local')
            or coalesce(char_length(titulo),0) not between 1 and 100
            or char_length(descricao)>2000 or char_length(requisitos)>1000 then
            raise exception 'Confira o tipo, o título e os textos da entrada.';
        end if;
        if d.id is not null and (d.meta is not null)<>(tipo in ('principal','secundario')) then
            raise exception 'Preserve a categoria de objetivo ou anotação desta entrada.';
        end if;

        if d.concluido_em is not null then
            update rpg9.diario set tipo=edicao.tipo,titulo=edicao.titulo,descricao=edicao.descricao,
                requisitos=edicao.requisitos,revisao=revisao+1 where sala_id=sala and id=ident;
        else
            if tipo in ('principal','secundario') then
                if meta is null or meta not between greatest(1,coalesce(d.progresso,0)+1) and 9999
                    or (avanco is not null and (fonte is null or avanco not between 1 and meta)) then
                    raise exception 'A meta deve superar o progresso atual. Confira a meta e o avanço automático.';
                end if;
                if proximo is not null then
                    if not exists(select from rpg9.diario p where p.sala_id=sala and p.id=proximo and p.meta is not null) or exists(
                        with recursive cadeia(id,proximo_id) as (
                            select p.id,p.proximo_id from rpg9.diario p where p.sala_id=sala and p.id=proximo
                            union
                            select p.id,p.proximo_id from rpg9.diario p join cadeia c on c.proximo_id=p.id where p.sala_id=sala
                        ) select from cadeia c where c.id=ident
                    ) then raise exception 'Escolha outro objetivo da campanha, sem formar um ciclo.'; end if;
                end if;
                if fonte is not null and (
                    (fonte_tipo='objeto' and opcao is null and exists(select from rpg9.objetos_cena o
                        where o.sala_id=sala and o.id=fonte))
                    or (fonte_tipo='dialogo' and exists(select from rpg9.dialogos g join rpg9.cenas c on c.id=g.cena_id
                        where c.sala_id=sala and g.id=fonte and (opcao is null or opcao=g.id or exists(
                            select from jsonb_array_elements(g.opcoes) o where o->>'id'=opcao::text))))
                ) is not true then raise exception 'Escolha um objeto ou diálogo desta campanha e confira a opção.'; end if;
                if (fonte is null and (fonte_tipo is not null or opcao is not null or desfecho is not null))
                    or (fonte is not null and desfecho is null) then raise exception 'Configure o desfecho da automação.'; end if;
                perform rpg9.validar_lista_recompensas(sala,itens);
                if destino is not null and (itens='[]' or not exists(select from rpg9.fichas f
                    where f.sala_id=sala and f.id=destino and (f.tipo='npc' or (f.tipo='jogador' and f.formacao_confirmada))))
                    then raise exception 'Escolha uma ficha formada desta campanha para receber a recompensa.'; end if;
            elsif meta is not null or proximo is not null or fonte_tipo is not null or fonte is not null
                or opcao is not null or desfecho is not null or avanco is not null or itens<>'[]' or destino is not null then
                raise exception 'Descobertas e locais são anotações do diário.';
            end if;
            insert into rpg9.diario as atual (sala_id,id,tipo,titulo,descricao,requisitos,meta,proximo_id,
                fonte_tipo,fonte_id,opcao_id,desfecho,avanco,itens,destino_id)
            values(sala,ident,tipo,titulo,descricao,requisitos,meta,proximo,fonte_tipo,fonte,opcao,desfecho,avanco,itens,destino)
            on conflict on constraint diario_pkey do update set tipo=excluded.tipo,titulo=excluded.titulo,
                descricao=excluded.descricao,requisitos=excluded.requisitos,meta=excluded.meta,proximo_id=excluded.proximo_id,
                fonte_tipo=excluded.fonte_tipo,fonte_id=excluded.fonte_id,opcao_id=excluded.opcao_id,desfecho=excluded.desfecho,
                avanco=excluded.avanco,itens=excluded.itens,destino_id=excluded.destino_id,revisao=atual.revisao+1;
        end if;
    when 'visibilidade' then
        visivel:=(dados->>'visivel')::boolean;
        if visivel is null then raise exception 'Informe a visibilidade da entrada.'; end if;
        if visivel=d.visivel then return; end if;
        update rpg9.diario set visivel=edicao.visivel,revisao=revisao+1
        where sala_id=sala and id=ident returning * into d;
        perform rpg9.publicar_conclusoes_diario(d);
        notificar:=true;
    when 'progresso' then
        if d.meta is null or quantidade is null or quantidade not between 0 and d.meta then
            raise exception 'Informe um progresso entre zero e a meta.';
        end if;
        if not rpg9.registrar_progresso_diario(d,gen_random_uuid(),quantidade,null) then return; end if;
    when 'recompensa' then
        if not rpg9.recompensar_diario(d,coalesce(destino,d.destino_id)) then
            raise exception 'A recompensa não pôde ser entregue. Confira a ficha, os bloqueios e o inventário.';
        end if;
    else
        raise exception 'Ação do diário desconhecida.';
    end case;
    if notificar then perform rpg9.sinalizar_diario(sala); end if;
end $$;

create function public.rpg9_diario(p_sala uuid,p_id uuid default null,p_catalogo boolean default false)
returns jsonb language sql stable security invoker set search_path='' as $$
    select rpg9.consultar_diario(p_sala,p_id,p_catalogo)
$$;

create function public.rpg9_alterar_diario(p_sala uuid,p_acao text,p_dados jsonb)
returns void language sql security invoker set search_path='' as $$
    select rpg9.operar_diario(p_sala,p_acao,p_dados)
$$;

revoke all on function rpg9.projetar_diario(uuid,boolean,uuid),rpg9.consultar_diario(uuid,uuid,boolean),
    rpg9.sinalizar_diario(uuid),rpg9.recompensar_diario(rpg9.diario,uuid),
    rpg9.publicar_conclusoes_diario(rpg9.diario),rpg9.registrar_progresso_diario(rpg9.diario,uuid,integer,uuid),
    rpg9.desfecho_diario(uuid,text,uuid,uuid,boolean,uuid),rpg9.operar_diario(uuid,text,jsonb),
    public.rpg9_diario(uuid,uuid,boolean),public.rpg9_alterar_diario(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function rpg9.consultar_diario(uuid,uuid,boolean),rpg9.operar_diario(uuid,text,jsonb),
    public.rpg9_diario(uuid,uuid,boolean),public.rpg9_alterar_diario(uuid,text,jsonb) to authenticated;

do $migration$
declare
    ajuste record;
    definicao text;
begin
    for ajuste in select * from (values
        ('rpg9.finalizar_objeto(rpg9.objetos_cena,rpg9.fichas,jsonb,boolean)'::regprocedure,
            '    perform rpg9.publicar_dado(o.sala_id,relato);',
            $novo$    perform rpg9.publicar_dado(o.sala_id,relato);
    perform rpg9.desfecho_diario(o.sala_id,'objeto',o.id,null,passou,f.id);$novo$),
        ('rpg9.finalizar_dialogo(uuid,rpg9.dialogos,rpg9.fichas,boolean,integer)'::regprocedure,
            '    perform rpg9.publicar_dialogo(sala,relato);',
            $novo$    perform rpg9.publicar_dialogo(sala,relato);
    perform rpg9.desfecho_diario(sala,'dialogo',d.id,(d.decisao->>'id')::uuid,passou,f.id);$novo$),
        ('public.mesa_exportar_campanha(uuid)'::regprocedure,
            $antigo$) || sistema;$antigo$,
            $novo$) || sistema || case when sala.modo='rpg9' then
        jsonb_build_object('diario',rpg9.projetar_diario(p_sala,mestre,null)) else '{}'::jsonb end;$novo$)
    ) a(funcao,antes,depois) loop
        definicao:=pg_get_functiondef(ajuste.funcao);
        if length(definicao)-length(replace(definicao,ajuste.antes,''))<>length(ajuste.antes) then
            raise exception 'Integração do diário inesperada: %',ajuste.funcao;
        end if;
        execute replace(definicao,ajuste.antes,ajuste.depois);
    end loop;
end $migration$;
