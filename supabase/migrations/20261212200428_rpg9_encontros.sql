-- Configuração e propostas são reservadas. Os consumidores externos usam somente a RPC autorizada.
create table rpg9.eventos_preparados (
    sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
    id uuid not null,
    nome text not null check (char_length(nome) between 1 and 100),
    notas text not null check (char_length(notas)<=2000),
    relato text not null check (char_length(relato)<=1000),
    elenco jsonb not null,
    ativo boolean not null default true,
    primary key (sala_id,id)
);

create table rpg9.tabelas_encontros (
    sala_id uuid not null,
    id uuid not null,
    local_id uuid not null,
    nome text not null check (char_length(nome) between 1 and 100),
    inicio integer check (inicio between 0 and 1439),
    fim integer check (fim between 0 and 1439),
    intervalo integer not null check (intervalo between 0 and 999999),
    relogio boolean not null,
    viagem boolean not null,
    ativa boolean not null,
    criada_minuto bigint not null,
    entradas jsonb not null,
    check ((inicio is null and fim is null) or (inicio is not null and fim is not null and inicio<>fim)),
    primary key (sala_id,id),
    foreign key (sala_id,local_id) references rpg9.localidades(sala_id,id) on delete cascade
);

create table rpg9.propostas_encontros (
    sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
    id uuid not null default gen_random_uuid(),
    origem text not null check (origem in ('sorteio','manual','relogio','viagem','fixo')),
    origem_nome text not null,
    tabela_id uuid,
    viagem_id uuid,
    fonte_cena_id uuid,
    local_id uuid,
    sessao_id uuid,
    cena_id uuid,
    minuto bigint not null,
    faces integer,
    rolagem integer check (rolagem between 1 and faces),
    sorteado text not null,
    evento jsonb,
    estado text not null default 'pendente' check (estado in ('pendente','confirmado','ignorado')),
    criado_em timestamptz not null default clock_timestamp(),
    resolvido_em timestamptz,
    mensagem_id uuid,
    primary key (sala_id,id)
);

create index tabelas_encontros_regiao on rpg9.tabelas_encontros(sala_id,local_id) where ativa;
create unique index propostas_encontros_por_marco on rpg9.propostas_encontros(sala_id,tabela_id,minuto)
    where origem in ('relogio','viagem');
create unique index propostas_encontros_por_viagem_fixa on rpg9.propostas_encontros(sala_id,viagem_id) where origem='fixo';
create index propostas_encontros_por_sessao on rpg9.propostas_encontros(sala_id,sessao_id,estado,criado_em);

alter table rpg9.eventos_preparados enable row level security;
alter table rpg9.tabelas_encontros enable row level security;
alter table rpg9.propostas_encontros enable row level security;
revoke all on rpg9.eventos_preparados,rpg9.tabelas_encontros,rpg9.propostas_encontros from public,anon,authenticated;

create function rpg9.evento_preparado(sala uuid, evento uuid) returns jsonb
language sql stable set search_path='' as $$
    select jsonb_build_object('nome',e.nome,'notas',e.notas,'relato',e.relato,'elenco',e.elenco)
    from rpg9.eventos_preparados e where e.sala_id=sala and e.id=evento and e.ativo
$$;

create function rpg9.horario_do_encontro(t rpg9.tabelas_encontros, minuto bigint) returns boolean
language sql immutable set search_path='' as $$
    select case when t.inicio is null then true
        when t.inicio<t.fim then minuto%1440>=t.inicio and minuto%1440<t.fim
        else minuto%1440>=t.inicio or minuto%1440<t.fim end
$$;

create function rpg9.cena_aberta_do_encontro(sala uuid, cena uuid, sessao uuid) returns uuid
language sql stable set search_path='' as $$
    select c.id from rpg9.cenas c
    where c.id=cena and c.sala_id=sala and c.estado='aberta' and c.sessao_id is not distinct from sessao
$$;

create function rpg9.sortear_encontro(t rpg9.tabelas_encontros, m rpg9.mesas, origem text, cena uuid, viagem uuid, pedido uuid)
returns void language plpgsql set search_path='' as $$
declare
    faces integer:=rpg9.dado_faces(t.sala_id);
    rolagem integer:=rpg9.rolar_dx(faces);
    evento jsonb;
begin
    select rpg9.evento_preparado(t.sala_id,i.evento_id) into evento
    from jsonb_to_recordset(t.entradas) i(de integer,ate integer,evento_id uuid)
    where rolagem between i.de and i.ate;

    insert into rpg9.propostas_encontros(sala_id,id,origem,origem_nome,tabela_id,viagem_id,
        local_id,sessao_id,cena_id,minuto,faces,rolagem,sorteado,evento)
    values(t.sala_id,pedido,origem,t.nome,t.id,viagem,t.local_id,m.sessao_ativa_id,cena,m.minuto_narrativo,faces,rolagem,
        coalesce(evento->>'nome','Sem encontro'),evento)
    on conflict do nothing;
end $$;

create function rpg9.verificar_encontros(sala uuid, origem text, cena uuid, viagem uuid default null)
returns void language plpgsql set search_path='' as $$
declare
    m rpg9.mesas;
    regiao rpg9.localidades;
    v rpg9.viagens_mundi;
    fixa rpg9.cenas;
    t rpg9.tabelas_encontros;
    local_cena uuid;
    elenco jsonb;
    rotulo text;
begin
    select * into strict m from rpg9.mesas where sala_id=sala;
    select l.* into regiao from rpg9.posicoes_mundi p
    join rpg9.localidades l on l.sala_id=p.sala_id and l.id=p.local_id where p.sala_id=sala;
    if regiao.id is null then return; end if;
    local_cena:=rpg9.cena_aberta_do_encontro(sala,regiao.cena_id,m.sessao_ativa_id);
    cena:=rpg9.cena_aberta_do_encontro(sala,cena,m.sessao_ativa_id);
    if origem='viagem' then
        select * into strict v from rpg9.viagens_mundi where sala_id=sala and id=viagem;
        cena:=coalesce(local_cena,cena);
        select * into fixa from rpg9.cenas c where c.sala_id=sala and c.id=v.encontro_id and c.estado<>'encerrada'
            and c.sessao_id is not distinct from m.sessao_ativa_id;
        if found then
            select nome into rotulo from rpg9.rotas_mundi where sala_id=sala and id=v.rota_id;
            select coalesce(jsonb_agg(jsonb_build_object('ficha_id',e.ficha_id,'visivel',e.visivel) order by f.nome,f.id),'[]')
            into elenco from rpg9.elenco e join rpg9.fichas f on f.sala_id=e.sala_id and f.id=e.ficha_id
            where e.cena_id=fixa.id and e.participa and f.tipo='npc';
            insert into rpg9.propostas_encontros(sala_id,origem,origem_nome,viagem_id,fonte_cena_id,local_id,sessao_id,cena_id,minuto,sorteado,evento)
            values(sala,'fixo',rotulo,v.id,fixa.id,regiao.id,m.sessao_ativa_id,cena,m.minuto_narrativo,fixa.nome,
                jsonb_build_object('nome',fixa.nome,'notas','','relato','','elenco',elenco))
            on conflict do nothing;
            return;
        end if;
    end if;

    cena:=coalesce(cena,local_cena);
    if cena is null then return; end if;
    for t in select q.* from rpg9.tabelas_encontros q
        cross join lateral (
            select max(p.minuto) as minuto from rpg9.propostas_encontros p
            where p.sala_id=sala and p.tabela_id=q.id and p.local_id=regiao.id and p.origem in ('relogio','viagem')
        ) ultima
        where q.sala_id=sala and q.local_id=regiao.id and q.ativa
        and ((origem='relogio' and q.relogio) or (origem='viagem' and q.viagem))
        and rpg9.horario_do_encontro(q,m.minuto_narrativo)
        and m.minuto_narrativo>coalesce(ultima.minuto,-1)
        and m.minuto_narrativo-coalesce(ultima.minuto,q.criada_minuto)>=q.intervalo
        order by q.id
    loop
        perform rpg9.sortear_encontro(t,m,origem,cena,viagem,gen_random_uuid());
    end loop;
end $$;

create function rpg9.resolver_encontro(sala uuid, m rpg9.mesas, cena uuid, acao text, pedido jsonb)
returns uuid language plpgsql set search_path='' as $$
declare
    p rpg9.propostas_encontros;
    c rpg9.cenas;
    local uuid;
    elenco_aberto uuid[];
    elenco_novo uuid[];
    ficha uuid;
    relato text;
    mensagem uuid;
    substituto jsonb;
    anterior text:=current_setting('rpg9.cena',true);
begin
    select * into p from rpg9.propostas_encontros where sala_id=sala and id=(pedido->>'id')::uuid for update;
    if not found then raise no_data_found using message='Resultado reservado indisponível.'; end if;
    if p.estado<>'pendente' then return p.id; end if;
    if acao='ignorar' then
        update rpg9.propostas_encontros set estado='ignorado',resolvido_em=clock_timestamp() where sala_id=sala and id=p.id;
        return p.id;
    end if;
    select local_id into local from rpg9.posicoes_mundi where sala_id=sala;
    if p.local_id is distinct from local or p.sessao_id is distinct from m.sessao_ativa_id or p.minuto>m.minuto_narrativo then
        raise exception 'O grupo mudou de região ou sessão. Ignore o resultado e prepare outro para a cena atual.';
    end if;

    if acao='substituir' then
        substituto:=rpg9.evento_preparado(sala,(pedido->>'evento_id')::uuid);
        if substituto is null then raise exception 'Escolha um evento preparado ativo.'; end if;
        update rpg9.propostas_encontros set evento=substituto,fonte_cena_id=null where sala_id=sala and id=p.id;
        return p.id;
    end if;

    if p.evento is null then raise exception 'Sem encontro. Ignore ou escolha outro evento.'; end if;
    select * into c from rpg9.cenas where sala_id=sala
        and id=rpg9.cena_aberta_do_encontro(sala,coalesce(p.cena_id,cena),m.sessao_ativa_id) for update;
    if not found then raise exception 'Abra a cena de destino antes de confirmar o evento.'; end if;

    for ficha in select (i->>'ficha_id')::uuid from jsonb_array_elements(p.evento->'elenco') i loop
        if not exists(select from rpg9.fichas f where f.sala_id=sala and f.id=ficha and f.tipo='npc') then
            raise exception 'Uma ficha do elenco foi removida. Escolha outro evento preparado.';
        end if;
    end loop;
    select array_agg(e.ficha_id order by e.ficha_id) into elenco_aberto from rpg9.elenco e where e.cena_id=c.id and e.participa;
    select array_agg((i->>'ficha_id')::uuid) into elenco_novo from jsonb_array_elements(p.evento->'elenco') i
        where not ((i->>'ficha_id')::uuid=any(coalesce(elenco_aberto,'{}')));
    if elenco_novo is not null then
        perform rpg9.gerir_cena(sala,'editar_cena',jsonb_build_object('id',c.id,'revisao',c.revisao,
            'nome',c.nome,'estado',c.estado,'fichas',to_jsonb(coalesce(elenco_aberto,'{}')||elenco_novo)));
        -- Fichas já presentes conservam posição, participação e visibilidade atuais.
        update rpg9.elenco e set visivel=(i->>'visivel')::boolean
        from jsonb_array_elements(p.evento->'elenco') i
        where e.cena_id=c.id and e.ficha_id=(i->>'ficha_id')::uuid and e.ficha_id=any(elenco_novo);
    end if;
    relato:=trim(case when pedido?'relato' then coalesce(pedido->>'relato','') else p.evento->>'relato' end);
    if char_length(relato)>1000 then raise exception 'O relato público deve ter até 1.000 caracteres.'; end if;
    if relato<>'' then
        perform set_config('rpg9.cena',c.id::text,true);
        mensagem:=(rpg9.resumir_evento(rpg9.publicar_dado(sala,relato),relato)->>'id')::uuid;
        perform set_config('rpg9.cena',coalesce(anterior,''),true);
    end if;
    update rpg9.propostas_encontros set estado='confirmado',cena_id=c.id,mensagem_id=mensagem,resolvido_em=clock_timestamp()
    where sala_id=sala and id=p.id;
    perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||sala::text,true);
    return p.id;
end $$;

create function rpg9.operar_encontros(sala uuid, cena uuid, acao text, pedido jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
    s public.salas:=rpg9.acesso(sala,acao<>'consultar');
    m rpg9.mesas;
    local uuid;
    t rpg9.tabelas_encontros;
    ident uuid:=(pedido->>'id')::uuid;
    evento jsonb;
    fichas jsonb;
    faixas jsonb;
    nome text:=trim(pedido->>'nome');
    origem_cena uuid;
    faces integer;
begin
    if s.modo<>'rpg9' or s.mestre_id is distinct from auth.uid() then
        raise insufficient_privilege using message='Encontros e eventos são reservados ao mestre do RPG 9.';
    end if;
    if acao='consultar' then
        select * into strict m from rpg9.mesas where sala_id=sala;
    else
        select * into strict m from rpg9.mesas where sala_id=sala for update;
    end if;
    select local_id into local from rpg9.posicoes_mundi where sala_id=sala;
    faces:=rpg9.dado_faces(sala);
    origem_cena:=rpg9.cena_aberta_do_encontro(sala,cena,m.sessao_ativa_id);

    case acao
    when 'consultar' then
        return jsonb_build_object('local_id',local,'cena_id',origem_cena,'minuto',m.minuto_narrativo,'faces',faces,
            'regioes',(select coalesce(jsonb_agg(jsonb_build_object('id',l.id,'nome',l.nome) order by l.nome,l.id),'[]')
                from rpg9.localidades l where l.sala_id=sala),
            'npcs',(select coalesce(jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome) order by f.nome,f.id),'[]')
                from rpg9.fichas f where f.sala_id=sala and f.tipo='npc'),
            'eventos',(select coalesce(jsonb_agg(to_jsonb(e)-'sala_id' order by e.nome,e.id),'[]')
                from rpg9.eventos_preparados e where e.sala_id=sala),
            'tabelas',(select coalesce(jsonb_agg(to_jsonb(q)-'sala_id' order by q.nome,q.id),'[]')
                from rpg9.tabelas_encontros q where q.sala_id=sala),
            'propostas',(select coalesce(jsonb_agg(to_jsonb(p)-'sala_id' order by p.criado_em desc,p.id),'[]')
                from rpg9.propostas_encontros p where p.sala_id=sala and p.estado='pendente' and p.sessao_id is not distinct from m.sessao_ativa_id),
            'historico',(select coalesce(jsonb_agg(to_jsonb(h)-'sala_id' order by h.resolvido_em desc,h.id),'[]')
                from (select * from rpg9.propostas_encontros p where p.sala_id=sala and p.estado<>'pendente'
                    and p.sessao_id is not distinct from m.sessao_ativa_id order by p.resolvido_em desc,p.id limit 12) h));
    when 'salvar_evento' then
        if ident is null or coalesce(char_length(nome),0) not between 1 and 100 then
            raise exception 'Dê um nome reservado ao evento (até 100 caracteres).';
        end if;
        fichas:=coalesce(pedido->'elenco','[]');
        if jsonb_typeof(fichas)<>'array' then raise exception 'Informe uma lista de NPCs e criaturas.'; end if;
        if jsonb_array_length(fichas)>30 or exists(
            select from jsonb_to_recordset(fichas) a(ficha_id uuid,visivel boolean)
            left join rpg9.fichas f on f.sala_id=sala and f.id=a.ficha_id and f.tipo='npc'
            group by a.ficha_id having count(*)>1 or count(f.id)=0) then
            raise exception 'Escolha até 30 NPCs ou criaturas distintos desta mesa.';
        end if;
        insert into rpg9.eventos_preparados(sala_id,id,nome,notas,relato,elenco,ativo)
        values(sala,ident,nome,trim(coalesce(pedido->>'notas','')),trim(coalesce(pedido->>'relato','')),
            (select coalesce(jsonb_agg(jsonb_build_object('ficha_id',a.ficha_id,'visivel',coalesce(a.visivel,false))),'[]')
                from jsonb_to_recordset(fichas) a(ficha_id uuid,visivel boolean)),
            coalesce((pedido->>'ativo')::boolean,true))
        on conflict(sala_id,id) do update set nome=excluded.nome,notas=excluded.notas,relato=excluded.relato,
            elenco=excluded.elenco,ativo=excluded.ativo;
    when 'salvar_tabela' then
        if ident is null or coalesce(char_length(nome),0) not between 1 and 100 then
            raise exception 'Dê um nome reservado à tabela (até 100 caracteres).';
        end if;
        if not exists(select from rpg9.localidades l where l.sala_id=sala and l.id=(pedido->>'local_id')::uuid) then
            raise exception 'Escolha uma região do mapa-múndi desta mesa.';
        end if;
        faixas:=coalesce(pedido->'entradas','[]');
        if jsonb_typeof(faixas)<>'array' then raise exception 'Informe os intervalos do dado.'; end if;
        if jsonb_array_length(faixas)>200 then raise exception 'Use até 200 intervalos.'; end if;
        if exists(select from jsonb_to_recordset(faixas) i(de integer,ate integer,evento_id uuid)
            where i.de is null or i.ate is null or i.de<1 or i.ate>faces or i.de>i.ate
            or (i.evento_id is not null and not exists(select from rpg9.eventos_preparados e WHERE e.sala_id=sala and e.id=i.evento_id))) then
            raise exception 'Use intervalos entre 1 e % e eventos desta mesa.',faces;
        end if;
        if exists(select from (select de,max(ate) over(order by de,ate rows between unbounded preceding and 1 preceding) anterior
            from jsonb_to_recordset(faixas) i(de integer,ate integer)) v where de<=anterior) then
            raise exception 'Os intervalos do dado não podem se sobrepor.';
        end if;
        insert into rpg9.tabelas_encontros(sala_id,id,nome,local_id,inicio,fim,intervalo,relogio,viagem,ativa,criada_minuto,entradas)
        values(sala,ident,nome,(pedido->>'local_id')::uuid,(pedido->>'inicio')::integer,(pedido->>'fim')::integer,
            coalesce((pedido->>'intervalo')::integer,0),coalesce((pedido->>'relogio')::boolean,false),
            coalesce((pedido->>'viagem')::boolean,false),coalesce((pedido->>'ativa')::boolean,true),m.minuto_narrativo,faixas)
        on conflict(sala_id,id) do update set nome=excluded.nome,local_id=excluded.local_id,inicio=excluded.inicio,fim=excluded.fim,
            intervalo=excluded.intervalo,relogio=excluded.relogio,viagem=excluded.viagem,ativa=excluded.ativa,
            criada_minuto=case when tabelas_encontros.local_id<>excluded.local_id then m.minuto_narrativo else tabelas_encontros.criada_minuto end,
            entradas=excluded.entradas;
    when 'sortear','escolher' then
        if ident is null then raise exception 'Reabra o pedido de encontro.'; end if;
        if exists(select from rpg9.propostas_encontros where sala_id=sala and id=ident) then return to_jsonb(ident); end if;
        if origem_cena is null then
            if cena is not null then raise exception 'A cena selecionada não está aberta na sessão ativa.'; end if;
            select rpg9.cena_aberta_do_encontro(sala,l.cena_id,m.sessao_ativa_id) into origem_cena
            from rpg9.localidades l where l.sala_id=sala and l.id=local;
        end if;
        if origem_cena is null then raise exception 'Abra uma cena da sessão ativa.'; end if;
        if acao='sortear' then
            select * into t from rpg9.tabelas_encontros where sala_id=sala and id=(pedido->>'tabela_id')::uuid and ativa;
            if not found or t.local_id is distinct from local or not rpg9.horario_do_encontro(t,m.minuto_narrativo) then
                raise exception 'Tabela indisponível para a região ou o horário atual.';
            end if;
            perform rpg9.sortear_encontro(t,m,'sorteio',origem_cena,null,ident);
        else
            evento:=rpg9.evento_preparado(sala,(pedido->>'evento_id')::uuid);
            if evento is null then raise exception 'Escolha um evento preparado ativo.'; end if;
            insert into rpg9.propostas_encontros(sala_id,id,origem,origem_nome,local_id,sessao_id,cena_id,minuto,sorteado,evento)
            values(sala,ident,'manual','Escolha do mestre',local,m.sessao_ativa_id,origem_cena,m.minuto_narrativo,evento->>'nome',evento);
        end if;
    when 'confirmar','ignorar','substituir' then
        ident:=rpg9.resolver_encontro(sala,m,origem_cena,acao,pedido);
    else
        raise exception 'Ação de encontro desconhecida.';
    end case;
    return to_jsonb(ident);
end $$;

create function public.rpg9_encontros(p_sala uuid,p_cena uuid default null,p_acao text default 'consultar',p_dados jsonb default '{}')
returns jsonb language sql set search_path='' as $$
    select rpg9.operar_encontros(p_sala,p_cena,p_acao,p_dados)
$$;

revoke all on function rpg9.evento_preparado(uuid,uuid),rpg9.horario_do_encontro(rpg9.tabelas_encontros,bigint),
    rpg9.cena_aberta_do_encontro(uuid,uuid,uuid),rpg9.sortear_encontro(rpg9.tabelas_encontros,rpg9.mesas,text,uuid,uuid,uuid),
    rpg9.verificar_encontros(uuid,text,uuid,uuid),rpg9.resolver_encontro(uuid,rpg9.mesas,uuid,text,jsonb),
    rpg9.operar_encontros(uuid,uuid,text,jsonb),public.rpg9_encontros(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function rpg9.operar_encontros(uuid,uuid,text,jsonb),public.rpg9_encontros(uuid,uuid,text,jsonb) to authenticated;

-- A viagem continua usando o mesmo motor do relógio e verifica uma única vez na chegada.
do $integrar$
declare
    relogio text:=pg_get_functiondef('rpg9.avancar_relogio(uuid,jsonb)'::regprocedure);
    viagem text:=pg_get_functiondef('rpg9.confirmar_viagem(uuid,jsonb)'::regprocedure);
    chamada constant text:='perform rpg9.avancar_relogio(sala,';
    publicar constant text:='    relato:=case';
begin
    if strpos(viagem,chamada)=0 or strpos(viagem,publicar)=0 then
        raise exception 'A integração com a viagem mudou.';
    end if;
    execute replace(relogio,'FUNCTION rpg9.avancar_relogio(','FUNCTION rpg9.avancar_relogio_sem_encontros(');
    execute replace(replace(viagem,chamada,'perform rpg9.avancar_relogio_sem_encontros(sala,'),publicar,
        E'    perform rpg9.verificar_encontros(sala,\'viagem\',cena,ident);\n'||publicar);
end $integrar$;

revoke all on function rpg9.avancar_relogio_sem_encontros(uuid,jsonb) from public,anon,authenticated;

create or replace function rpg9.avancar_relogio(sala uuid, pedido jsonb) returns void
language plpgsql set search_path='' as $$
begin
    perform rpg9.avancar_relogio_sem_encontros(sala,pedido);
    perform rpg9.verificar_encontros(sala,'relogio',rpg9.cena_atual());
end $$;
