create table rpg9.localidades (
    sala_id uuid not null references public.salas(id) on delete cascade,
    id uuid not null,
    nome text not null check (char_length(nome) between 1 and 100),
    descricao text not null default '' check (char_length(descricao)<=2000),
    x integer not null check (x between 5 and 95),
    y integer not null check (y between 5 and 95),
    visivel boolean not null default false,
    cena_id uuid references rpg9.cenas(id) on delete set null,
    primary key (sala_id,id)
);

create table rpg9.posicoes_mundi (
    sala_id uuid primary key references public.salas(id) on delete cascade,
    local_id uuid,
    revisao bigint not null default 0,
    foreign key (sala_id,local_id) references rpg9.localidades(sala_id,id)
);

create table rpg9.rotas_mundi (
    sala_id uuid not null references public.salas(id) on delete cascade,
    id uuid not null,
    nome text not null check (char_length(nome) between 1 and 100),
    origem_id uuid not null,
    destino_id uuid not null check (origem_id<>destino_id),
    duracao integer not null check (duracao between 1 and 9999),
    unidade text not null check (unidade in ('minutos','horas','dias')),
    ida_e_volta boolean not null default true,
    visivel boolean not null default false,
    pagador_id uuid references rpg9.fichas(id) on delete set null,
    itens jsonb not null default '[]',
    encontro_id uuid references rpg9.cenas(id) on delete set null,
    primary key (sala_id,id),
    foreign key (sala_id,origem_id) references rpg9.localidades(sala_id,id),
    foreign key (sala_id,destino_id) references rpg9.localidades(sala_id,id)
);

create table rpg9.viagens_mundi (
    sala_id uuid not null references public.salas(id) on delete cascade,
    id uuid not null,
    rota_id uuid not null,
    revisao bigint not null,
    origem_id uuid not null,
    destino_id uuid not null,
    minuto_partida bigint not null,
    minuto_chegada bigint not null,
    encontro_id uuid references rpg9.cenas(id) on delete set null,
    primary key (sala_id,id),
    unique (sala_id,revisao)
);

create index localidades_por_cena on rpg9.localidades(cena_id) where cena_id is not null;
create index rotas_mundi_por_pagador on rpg9.rotas_mundi(pagador_id) where pagador_id is not null;
create index rotas_mundi_por_encontro on rpg9.rotas_mundi(encontro_id) where encontro_id is not null;
create index viagens_mundi_por_encontro on rpg9.viagens_mundi(encontro_id) where encontro_id is not null;

alter table rpg9.localidades enable row level security;
alter table rpg9.posicoes_mundi enable row level security;
alter table rpg9.rotas_mundi enable row level security;
alter table rpg9.viagens_mundi enable row level security;
revoke all on rpg9.localidades,rpg9.posicoes_mundi,rpg9.rotas_mundi,rpg9.viagens_mundi from public,anon,authenticated;

-- Estoque utilizável segue as restrições do consumo de ingredientes da Oficina.
create function rpg9.estoque_viagem(sala uuid, pagador uuid, itens jsonb)
returns table(carta_id uuid, nome text, quantidade integer, saldo integer)
language sql stable set search_path='' as $$
    select i.carta_id,coalesce(c.nome,'Recurso indisponível'),i.quantidade,coalesce(v.quantidade,0)
    from jsonb_to_recordset(itens) i(carta_id uuid,quantidade integer)
    left join rpg9.cartas c on c.sala_id=sala and c.id=i.carta_id and not c.basica
        and c.estrutural is null and not c.uso?'estrutura'
    left join rpg9.vinculos v on v.sala_id=sala and v.ficha_id=pagador and v.carta_id=c.id
        and not v.descartada and coalesce(v.vinculo_obrigatorio,'liberado')='liberado'
        and not exists(select from rpg9.bloqueios_cartas b where b.ficha_id=pagador and b.carta_id=c.id)
    order by i.carta_id
$$;

create function rpg9.consultar_mapa_mundi(sala uuid, rota uuid, catalogo boolean)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
    s public.salas:=rpg9.acesso(sala);
    mestre boolean:=s.mestre_id=auth.uid();
    pos rpg9.posicoes_mundi;
    r rpg9.rotas_mundi;
    destino uuid;
    pagador text;
    encontro text;
    locais jsonb;
begin
    if s.modo<>'rpg9' then raise exception 'Selecione uma mesa RPG 9.'; end if;
    if (rota is not null or coalesce(catalogo,false)) and not mestre then
        raise insufficient_privilege using message='Somente o mestre pode preparar viagens.';
    end if;
    if coalesce(catalogo,false) then
        return jsonb_build_object(
            'cenas',coalesce((select jsonb_agg(to_jsonb(c) order by c.nome,c.id)
                from (select id,nome,estado from rpg9.cenas where sala_id=sala and estado<>'encerrada') c),'[]'),
            'fichas',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome) order by f.nome,f.id)
                from rpg9.fichas f where f.sala_id=sala and (f.tipo='npc' or (f.tipo='jogador' and f.formacao_confirmada))),'[]'),
            'cartas',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'nome',c.nome) order by c.nome,c.id)
                from rpg9.cartas c where c.sala_id=sala and not c.basica and c.estrutural is null and not c.uso?'estrutura'),'[]'));
    end if;
    select * into pos from rpg9.posicoes_mundi where sala_id=sala;
    if rota is not null then
        select * into r from rpg9.rotas_mundi where sala_id=sala and id=rota;
        if r.id is null or not coalesce(pos.local_id=r.origem_id or (r.ida_e_volta and pos.local_id=r.destino_id),false) then
            raise no_data_found using message='A rota não parte da posição atual do grupo.';
        end if;
        destino:=case when pos.local_id=r.origem_id then r.destino_id else r.origem_id end;
        select f.nome into pagador from rpg9.fichas f where f.sala_id=sala and f.id=r.pagador_id;
        select c.nome into encontro from rpg9.cenas c where c.sala_id=sala and c.id=r.encontro_id and c.estado<>'encerrada';
        return jsonb_build_object('nome',r.nome,'revisao',pos.revisao,'minuto',rpg9.minuto_da_mesa(sala),
            'sessao_id',rpg9.sessao_ativa(sala),
            'origem',(select nome from rpg9.localidades where sala_id=sala and id=pos.local_id),
            'destino',(select nome from rpg9.localidades where sala_id=sala and id=destino),
            'duracao',r.duracao,'unidade',r.unidade,'pagador',pagador,'encontro',encontro,
            'custos',coalesce((select jsonb_agg(to_jsonb(i) order by i.nome,i.carta_id)
                from rpg9.estoque_viagem(sala,r.pagador_id,r.itens) i),'[]'));
    end if;

    select coalesce(jsonb_agg(
        jsonb_build_object('id',l.id,'nome',l.nome,'descricao',l.descricao,'x',l.x,'y',l.y)
        || case when mestre then jsonb_build_object('visivel',l.visivel,'cena_id',l.cena_id) else '{}' end
        order by l.nome,l.id),'[]')
    into locais from rpg9.localidades l where l.sala_id=sala and (mestre or l.visivel);

    return jsonb_build_object(
        'localidades',locais,
        'local_id',case when mestre or exists(select from rpg9.localidades l
            where l.sala_id=sala and l.id=pos.local_id and l.visivel) then pos.local_id end,
        'rotas',coalesce((select jsonb_agg(jsonb_build_object(
                'id',rv.id,'nome',rv.nome,'origem_id',rv.origem_id,'destino_id',rv.destino_id,
                'duracao',rv.duracao,'unidade',rv.unidade,'ida_e_volta',rv.ida_e_volta)
                || case when mestre then jsonb_build_object('visivel',rv.visivel,'pagador_id',rv.pagador_id,
                    'itens',rv.itens,'encontro_id',rv.encontro_id,
                    'publica',rv.visivel and o.visivel and d.visivel) else '{}' end
                order by rv.nome,rv.id)
            from rpg9.rotas_mundi rv
            join rpg9.localidades o on o.sala_id=rv.sala_id and o.id=rv.origem_id
            join rpg9.localidades d on d.sala_id=rv.sala_id and d.id=rv.destino_id
            where rv.sala_id=sala and (mestre or (rv.visivel and o.visivel and d.visivel))),'[]'))
        || case when mestre then jsonb_build_object('revisao',coalesce(pos.revisao,0),
            'encontro_ultima_viagem',(select jsonb_build_object('id',c.id,'nome',c.nome)
                from (select v.encontro_id from rpg9.viagens_mundi v where v.sala_id=sala
                    order by v.revisao desc limit 1) ultima
                join rpg9.cenas c on c.sala_id=sala and c.id=ultima.encontro_id and c.estado<>'encerrada'))
            else '{}' end;
end $$;

create function rpg9.operar_mapa_mundi(sala uuid, acao text, dados jsonb)
returns void language plpgsql security definer set search_path='' as $$
declare
    s public.salas:=rpg9.acesso(sala,true);
    pos rpg9.posicoes_mundi;
    ident uuid:=(dados->>'id')::uuid;
    cena uuid:=(dados->>'cena_id')::uuid;
    nome text:=trim(dados->>'nome');
    origem uuid:=(dados->>'origem_id')::uuid;
    destino uuid:=(dados->>'destino_id')::uuid;
    pagador uuid:=(dados->>'pagador_id')::uuid;
    encontro uuid:=(dados->>'encontro_id')::uuid;
    itens jsonb:=coalesce(dados->'itens','[]');
begin
    if s.modo<>'rpg9' or s.mestre_id is distinct from auth.uid() then
        raise insufficient_privilege using message='Somente o mestre do RPG 9 pode alterar o mapa-múndi.';
    end if;
    select * into pos from rpg9.posicoes_mundi where sala_id=sala;
    if coalesce(pos.revisao,0) is distinct from (dados->>'revisao')::bigint then
        raise exception 'O mapa-múndi mudou. Atualize e reabra a ação.';
    end if;

    case acao
    when 'localidade' then
        if cena is not null and not exists(select from rpg9.cenas c where c.id=cena and c.sala_id=sala) then
            raise exception 'Selecione uma cena desta campanha.';
        end if;
        insert into rpg9.localidades as l (sala_id,id,nome,descricao,x,y,visivel,cena_id)
        values(sala,ident,nome,trim(coalesce(dados->>'descricao','')),(dados->>'x')::int,(dados->>'y')::int,
            coalesce((dados->>'visivel')::boolean,false),cena)
        on conflict (sala_id,id) do update set nome=excluded.nome,descricao=excluded.descricao,
            x=excluded.x,y=excluded.y,visivel=excluded.visivel,cena_id=excluded.cena_id;
    when 'rota' then
        if origem is null or destino is null or origem=destino or
            (select count(*) from rpg9.localidades l where l.sala_id=sala and l.id in (origem,destino))<>2 then
            raise exception 'Escolha duas localidades distintas desta campanha.';
        end if;
        perform rpg9.validar_lista_recompensas(sala,itens);
        if exists(select from jsonb_array_elements(itens) i join rpg9.cartas c
            on c.sala_id=sala and c.id=(i->>'carta_id')::uuid where c.uso?'estrutura') then
            raise exception 'Use recursos sem Estrutura no custo da viagem.';
        end if;
        if itens='[]' then
            pagador:=null;
        elsif not exists(select from rpg9.fichas f where f.sala_id=sala and f.id=pagador
            and (f.tipo='npc' or (f.tipo='jogador' and f.formacao_confirmada))) then
            raise exception 'Selecione a ficha que vai fornecer os recursos.';
        end if;
        if encontro is not null and not exists(select from rpg9.cenas c where c.id=encontro and c.sala_id=sala) then
            raise exception 'Selecione uma cena de encontro desta campanha.';
        end if;
        insert into rpg9.rotas_mundi(sala_id,id,nome,origem_id,destino_id,duracao,unidade,ida_e_volta,
            visivel,pagador_id,itens,encontro_id)
        values(sala,ident,nome,origem,destino,(dados->>'duracao')::int,dados->>'unidade',
            coalesce((dados->>'ida_e_volta')::boolean,true),coalesce((dados->>'visivel')::boolean,false),pagador,itens,encontro)
        on conflict(sala_id,id) do update set nome=excluded.nome,origem_id=excluded.origem_id,destino_id=excluded.destino_id,
            duracao=excluded.duracao,unidade=excluded.unidade,ida_e_volta=excluded.ida_e_volta,visivel=excluded.visivel,
            pagador_id=excluded.pagador_id,itens=excluded.itens,encontro_id=excluded.encontro_id;
    when 'revelar_localidade' then
        update rpg9.localidades set visivel=(dados->>'visivel')::boolean where sala_id=sala and id=ident;
        if not found then raise no_data_found using message='Localidade indisponível.'; end if;
    when 'revelar_rota' then
        update rpg9.rotas_mundi set visivel=(dados->>'visivel')::boolean where sala_id=sala and id=ident;
        if not found then raise no_data_found using message='Rota indisponível.'; end if;
    when 'localizacao' then
        if ident is not null and not exists(select from rpg9.localidades l where l.sala_id=sala and l.id=ident) then
            raise exception 'Escolha uma localidade desta campanha.';
        end if;
        pos.local_id:=ident;
    else
        raise exception 'Ação do mapa-múndi desconhecida.';
    end case;
    insert into rpg9.posicoes_mundi(sala_id,local_id,revisao)
    values(sala,pos.local_id,coalesce(pos.revisao,0)+1)
    on conflict(sala_id) do update set local_id=excluded.local_id,revisao=excluded.revisao;
    perform realtime.send('{}'::jsonb,'rpg9_mapa_mundi_alterado','mesa-'||sala::text,true);
end $$;

create function rpg9.confirmar_viagem(sala uuid, pedido jsonb)
returns void language plpgsql security definer set search_path='' as $$
declare
    s public.salas:=rpg9.acesso(sala,true);
    ident uuid:=(pedido->>'id')::uuid;
    rota uuid:=(pedido->>'rota_id')::uuid;
    cena uuid:=(pedido->>'cena_id')::uuid;
    cena_anterior text:=current_setting('rpg9.cena',true);
    pos rpg9.posicoes_mundi;
    r rpg9.rotas_mundi;
    o rpg9.localidades;
    d rpg9.localidades;
    viagem rpg9.viagens_mundi;
    m rpg9.mesas;
    recurso record;
    relato text;
begin
    if s.modo<>'rpg9' or s.mestre_id is distinct from auth.uid() then
        raise insufficient_privilege using message='Somente o mestre do RPG 9 pode confirmar uma viagem.';
    end if;
    if ident is null or rota is null then raise exception 'Reabra a confirmação da viagem.'; end if;
    select * into viagem from rpg9.viagens_mundi where sala_id=sala and id=ident;
    if found then
        if viagem.rota_id<>rota then raise exception 'Este pedido já foi usado em outra viagem.'; end if;
        return;
    end if;
    select * into strict m from rpg9.mesas where sala_id=sala for update;
    select * into pos from rpg9.posicoes_mundi where sala_id=sala;
    select * into r from rpg9.rotas_mundi where sala_id=sala and id=rota;
    if not coalesce(pos.local_id=r.origem_id or (r.ida_e_volta and pos.local_id=r.destino_id),false)
        or pos.revisao is distinct from (pedido->>'revisao')::bigint
        or m.minuto_narrativo is distinct from (pedido->>'minuto')::bigint
        or not pedido?'sessao_id' or m.sessao_ativa_id is distinct from (pedido->>'sessao_id')::uuid then
        raise exception 'A posição, o mapa, a sessão ou o relógio mudou. Confira a viagem novamente.';
    end if;
    if cena is not null and not exists(select from rpg9.cenas c where c.id=cena and c.sala_id=sala
        and c.estado='aberta' and c.sessao_id is not distinct from m.sessao_ativa_id) then
        raise exception 'A cena de partida já não está aberta. Confira a viagem novamente.';
    end if;
    select * into strict o from rpg9.localidades where sala_id=sala and id=pos.local_id;
    select * into strict d from rpg9.localidades where sala_id=sala
        and id=case when pos.local_id=r.origem_id then r.destino_id else r.origem_id end;

    if r.itens<>'[]' and not exists(select from rpg9.fichas f where f.sala_id=sala and f.id=r.pagador_id
        and (f.tipo='npc' or (f.tipo='jogador' and f.formacao_confirmada))) then
        raise exception 'A ficha que fornece os recursos está indisponível.';
    end if;
    for recurso in select * from rpg9.estoque_viagem(sala,r.pagador_id,r.itens) loop
        update rpg9.vinculos v set quantidade=v.quantidade-recurso.quantidade,
            no_monte=v.no_monte or v.quantidade=recurso.quantidade,
            descartada=v.quantidade=recurso.quantidade,
            empunhada=v.empunhada and v.quantidade>recurso.quantidade,
            pronta_turno=case when v.quantidade=recurso.quantidade then 0 else v.pronta_turno end
        where v.sala_id=sala and v.ficha_id=r.pagador_id and v.carta_id=recurso.carta_id
            and not v.descartada and coalesce(v.vinculo_obrigatorio,'liberado')='liberado'
            and recurso.saldo>=recurso.quantidade and v.quantidade>=recurso.quantidade;
        if not found then
            raise exception 'Recursos insuficientes ou indisponíveis: % × %.',recurso.quantidade,recurso.nome;
        end if;
    end loop;

    perform set_config('rpg9.cena',coalesce(cena::text,''),true);
    perform rpg9.avancar_relogio(sala,jsonb_build_object('minuto',m.minuto_narrativo,'quantidade',r.duracao,'unidade',r.unidade));
    update rpg9.posicoes_mundi set local_id=d.id,revisao=pos.revisao+1 where sala_id=sala;
    insert into rpg9.viagens_mundi(sala_id,id,rota_id,revisao,origem_id,destino_id,minuto_partida,minuto_chegada,encontro_id)
    values(sala,ident,r.id,pos.revisao+1,o.id,d.id,m.minuto_narrativo,rpg9.minuto_da_mesa(sala),r.encontro_id);
    relato:=case
        when r.visivel and o.visivel and d.visivel then format('Viagem · %s → %s · %s · %s min.',
            o.nome,d.nome,r.nome,r.duracao*rpg9.minutos_por_unidade(r.unidade))
        when d.visivel then format('Viagem · O grupo chegou a %s.',d.nome)
        else 'Viagem · O grupo mudou de localização.'
    end;
    perform rpg9.publicar_dado(sala,relato);
    perform set_config('rpg9.cena',coalesce(cena_anterior,''),true);
    perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||sala::text,true);
    perform realtime.send('{}'::jsonb,'rpg9_mapa_mundi_alterado','mesa-'||sala::text,true);
end $$;

create function public.rpg9_mapa_mundi(p_sala uuid,p_rota uuid default null,p_catalogo boolean default false)
returns jsonb language sql stable set search_path='' as $$
    select rpg9.consultar_mapa_mundi(p_sala,p_rota,p_catalogo)
$$;

create function public.rpg9_alterar_mapa_mundi(p_sala uuid,p_acao text,p_dados jsonb)
returns void language sql set search_path='' as $$
    select rpg9.operar_mapa_mundi(p_sala,p_acao,p_dados)
$$;

create function public.rpg9_confirmar_viagem(p_sala uuid,p_dados jsonb)
returns void language sql set search_path='' as $$
    select rpg9.confirmar_viagem(p_sala,p_dados)
$$;

revoke all on function rpg9.estoque_viagem(uuid,uuid,jsonb),rpg9.consultar_mapa_mundi(uuid,uuid,boolean),
    rpg9.operar_mapa_mundi(uuid,text,jsonb),rpg9.confirmar_viagem(uuid,jsonb),
    public.rpg9_mapa_mundi(uuid,uuid,boolean),public.rpg9_alterar_mapa_mundi(uuid,text,jsonb),
    public.rpg9_confirmar_viagem(uuid,jsonb) from public,anon,authenticated;
grant execute on function rpg9.consultar_mapa_mundi(uuid,uuid,boolean),rpg9.operar_mapa_mundi(uuid,text,jsonb),
    rpg9.confirmar_viagem(uuid,jsonb),public.rpg9_mapa_mundi(uuid,uuid,boolean),
    public.rpg9_alterar_mapa_mundi(uuid,text,jsonb),public.rpg9_confirmar_viagem(uuid,jsonb) to authenticated;
