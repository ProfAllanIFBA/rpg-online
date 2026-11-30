alter table rpg9.mesas add column cena_revisao integer not null default 0;

create table rpg9.pinos (
    sala_id uuid not null,
    ficha_id uuid not null,
    x integer not null check (x between 0 and 10000),
    y integer not null check (y between 0 and 10000),
    visivel boolean not null default true,
    primary key (sala_id, ficha_id),
    foreign key (sala_id, ficha_id) references rpg9.fichas(sala_id, id) on delete cascade
);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('rpg9-imagens', 'rpg9-imagens', false, 2097152, array['image/jpeg']);

-- As referências pendentes sobrevivem à sala até que a API de Storage apague o arquivo.
create table rpg9.midia (
    id uuid primary key default gen_random_uuid(),
    sala_id uuid not null,
    ficha_id uuid,
    editor_id uuid not null,
    caminho text generated always as (sala_id::text || '/' || id::text || '.jpg') stored unique,
    estado text not null default 'envio' check (estado in ('envio', 'ativa', 'excluir')),
    criada_em timestamptz not null default now(),
    apagar_depois timestamptz
);

create unique index rpg9_midia_por_destino on rpg9.midia (sala_id, ficha_id, estado)
    nulls not distinct where estado in ('envio', 'ativa');
create index rpg9_midia_lixeira on rpg9.midia (apagar_depois) where estado = 'excluir';

alter table rpg9.pinos enable row level security;
alter table rpg9.midia enable row level security;
revoke all on rpg9.pinos, rpg9.midia from public, anon, authenticated;

create function rpg9.pode_ler_midia(p_caminho text)
returns boolean language sql stable security definer set search_path = '' as $$
    select exists (
        select 1 from rpg9.midia a
        join public.salas s on s.id = a.sala_id
        join public.participantes j on j.sala_id = s.id and j.usuario_id = auth.uid()
        left join rpg9.fichas f on f.sala_id = a.sala_id and f.id = a.ficha_id
        left join rpg9.pinos p on p.sala_id = a.sala_id and p.ficha_id = a.ficha_id
        where a.caminho = p_caminho and a.estado = 'ativa'
          and (a.ficha_id is null or s.mestre_id = j.usuario_id or
               f.dono_id = j.usuario_id or p.visivel)
    );
$$;

revoke execute on function rpg9.pode_ler_midia(text) from public, anon, authenticated;
grant execute on function rpg9.pode_ler_midia(text) to authenticated;
create policy "Participantes podem ver imagens reveladas do RPG 9"
    on storage.objects for select to authenticated
    using (bucket_id = 'rpg9-imagens' and rpg9.pode_ler_midia(name));

create function rpg9.estado_cena(p_sala uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
begin
    if v_sala.modo <> 'rpg9' then
        raise exception 'Cena indisponível nesta sala.';
    end if;
    return jsonb_build_object(
        'revisao', (select cena_revisao from rpg9.mesas where sala_id = p_sala),
        'fundo', (select caminho from rpg9.midia where sala_id = p_sala and ficha_id is null and estado = 'ativa'),
        'pinos', coalesce((
            select jsonb_agg(jsonb_build_object(
                'id', f.id, 'nome', f.nome, 'tipo', f.tipo,
                'x', p.x, 'y', p.y, 'avatar', a.caminho,
                'movel', auth.uid() = v_sala.mestre_id or coalesce(auth.uid() = f.dono_id, false)
            ) order by f.nome, f.id)
            from rpg9.pinos p
            join rpg9.fichas f on f.sala_id = p.sala_id and f.id = p.ficha_id
            left join rpg9.midia a on a.sala_id = p.sala_id and a.ficha_id = p.ficha_id and a.estado = 'ativa'
            where p.sala_id = p_sala and p.visivel
        ), '[]'::jsonb)
    );
end;
$$;

create function rpg9.avatar(p_sala uuid, p_ficha uuid)
returns text language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
begin
    return (
        select a.caminho from rpg9.midia a
        join rpg9.fichas f on f.sala_id = a.sala_id and f.id = a.ficha_id
        where a.sala_id = p_sala and a.ficha_id = p_ficha and a.estado = 'ativa'
          and (v_sala.mestre_id = auth.uid() or f.dono_id = auth.uid())
    );
end;
$$;

create function rpg9.notificar_cena(p_sala uuid, p_posicao jsonb default '{}'::jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_revisao integer;
    v_evento jsonb;
begin
    update rpg9.mesas set cena_revisao = cena_revisao + 1 where sala_id = p_sala
    returning cena_revisao into v_revisao;
    if not found then return null; end if;
    v_evento := p_posicao || jsonb_build_object('revisao', v_revisao);
    perform realtime.send(v_evento, 'rpg9_cena_alterada', 'mesa-' || p_sala::text, true);
    return v_evento;
end;
$$;

create function rpg9.alterar_cena(p_sala uuid, p_acao text, p_dados jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala, true);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_id uuid;
    v_x integer;
    v_y integer;
    v_fichas uuid[];
    v_ocultos integer;
    v_revelados integer;
begin
    if v_sala.modo <> 'rpg9' or jsonb_typeof(p_dados) is distinct from 'object' then
        raise exception 'Cena indisponível nesta sala.';
    end if;
    if p_acao = 'mover' then
        v_id := (p_dados->>'id')::uuid;
        v_x := (p_dados->>'x')::integer;
        v_y := (p_dados->>'y')::integer;
        if v_x is null or v_y is null or v_x not between 0 and 10000 or v_y not between 0 and 10000 then
            raise exception 'Posição fora da cena.';
        end if;
        if not exists (
            select 1 from rpg9.pinos p join rpg9.fichas f on f.sala_id = p.sala_id and f.id = p.ficha_id
            where p.sala_id = p_sala and p.ficha_id = v_id and p.visivel
              and (v_mestre or f.dono_id = auth.uid())
        ) then
            raise exception 'Você só pode mover os seus personagens visíveis na cena.';
        end if;
        update rpg9.pinos set x = v_x, y = v_y
        where sala_id = p_sala and ficha_id = v_id and (x, y) <> (v_x, v_y);
        if found then
            return rpg9.notificar_cena(p_sala, jsonb_build_object('id', v_id, 'x', v_x, 'y', v_y));
        end if;
        return null;
    end if;

    if p_acao <> 'pinos' or p_acao is null or not v_mestre then
        raise exception 'Apenas o mestre escolhe os personagens da cena.';
    end if;
    if jsonb_typeof(p_dados->'fichas') is distinct from 'array' then
        raise exception 'Escolha os personagens da cena.';
    end if;
    v_fichas := array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'fichas'));
    if exists (
        select 1 from unnest(v_fichas) t(id)
        where not exists (select 1 from rpg9.fichas f
            where f.sala_id = p_sala and f.id = t.id and f.tipo in ('jogador', 'npc'))
    ) then
        raise exception 'Selecione fichas desta sala.';
    end if;

    update rpg9.pinos set visivel = false
    where sala_id = p_sala and visivel and not (ficha_id = any(v_fichas));
    get diagnostics v_ocultos = row_count;

    insert into rpg9.pinos as p (sala_id, ficha_id, x, y)
    select p_sala, id, 1400 + ((n - 1) % 7) * 1200,
        8100 - (((n - 1) / 7) % 7) * 1100
    from (select id, row_number() over (order by id)::integer n from unnest(v_fichas) t(id)) lista
    on conflict (sala_id, ficha_id) do update set visivel = true where not p.visivel;
    get diagnostics v_revelados = row_count;
    if v_ocultos + v_revelados > 0 then
        return rpg9.notificar_cena(p_sala);
    end if;
    return null;
end;
$$;

create function public.rpg9_cena(p_sala uuid)
returns jsonb language sql stable set search_path = '' as $$
    select rpg9.estado_cena(p_sala);
$$;

create function public.rpg9_avatar(p_sala uuid, p_ficha uuid)
returns text language sql stable set search_path = '' as $$
    select rpg9.avatar(p_sala, p_ficha);
$$;

create function public.rpg9_alterar_cena(p_sala uuid, p_acao text, p_dados jsonb)
returns jsonb language sql set search_path = '' as $$
    select rpg9.alterar_cena(p_sala, p_acao, p_dados);
$$;

revoke execute on function rpg9.estado_cena(uuid), rpg9.avatar(uuid, uuid), rpg9.notificar_cena(uuid, jsonb),
    rpg9.alterar_cena(uuid, text, jsonb), public.rpg9_cena(uuid), public.rpg9_avatar(uuid, uuid),
    public.rpg9_alterar_cena(uuid, text, jsonb) from public, anon, authenticated;
grant execute on function rpg9.estado_cena(uuid), rpg9.avatar(uuid, uuid), rpg9.alterar_cena(uuid, text, jsonb),
    public.rpg9_cena(uuid), public.rpg9_avatar(uuid, uuid), public.rpg9_alterar_cena(uuid, text, jsonb)
    to authenticated;

-- Chamadas exclusivas da Edge Function, que autentica p_usuario antes de reservar ou confirmar.
create function public.rpg9_editar_midia(p_usuario uuid, p_sala uuid, p_ficha uuid, p_acao text, p_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala public.salas;
    v_arquivo rpg9.midia;
    v_trocou boolean;
begin
    if p_acao = 'cancelar' then
        update rpg9.midia set estado = 'excluir', apagar_depois = greatest(now(), criada_em + interval '10 minutes')
        where id = p_id and sala_id = p_sala and estado = 'envio' and editor_id = p_usuario;
        return null;
    end if;

    select s.* into v_sala from public.salas s
    where id = p_sala and modo = 'rpg9' and exists (
        select 1 from public.participantes where sala_id = p_sala and usuario_id = p_usuario
    ) for update;
    if not found then raise exception 'Você não pertence a esta sala.'; end if;
    if (p_ficha is null and v_sala.mestre_id <> p_usuario) or
       (p_ficha is not null and not exists (
        select 1 from rpg9.fichas where id = p_ficha and sala_id = p_sala
          and tipo in ('jogador','npc') and (dono_id = p_usuario or v_sala.mestre_id = p_usuario)
    )) then
        raise exception 'Você não pode editar esta imagem.';
    end if;

    if p_acao = 'reservar' then
        update rpg9.midia set estado = 'excluir', apagar_depois = now()
        where sala_id = p_sala and ficha_id is not distinct from p_ficha
          and estado = 'envio' and criada_em < now() - interval '10 minutes';
        if exists (select 1 from rpg9.midia where sala_id = p_sala
            and ficha_id is not distinct from p_ficha and estado = 'envio') then
            raise exception 'Já existe um envio em andamento para esta imagem.';
        end if;
        insert into rpg9.midia(sala_id, ficha_id, editor_id)
        values (p_sala, p_ficha, p_usuario) returning * into v_arquivo;
        return jsonb_build_object('id', v_arquivo.id, 'caminho', v_arquivo.caminho);
    end if;

    if p_acao = 'confirmar' then
        select * into v_arquivo from rpg9.midia where id = p_id and sala_id = p_sala
            and ficha_id is not distinct from p_ficha and editor_id = p_usuario and estado = 'envio'
            and criada_em >= now() - interval '10 minutes'
        for update;
        if not found then raise exception 'O envio expirou. Envie a imagem novamente.'; end if;
        if not exists (select 1 from storage.objects where bucket_id = 'rpg9-imagens' and name = v_arquivo.caminho) then
            raise exception 'O envio ainda não foi concluído.';
        end if;
    elsif p_acao <> 'remover' or p_acao is null then
        raise exception 'Ação de imagem desconhecida.';
    else
        update rpg9.midia
        set estado = 'excluir', apagar_depois = greatest(now(), criada_em + interval '10 minutes')
        where sala_id = p_sala and ficha_id is not distinct from p_ficha and estado = 'envio';
    end if;

    update rpg9.midia set estado = 'excluir', apagar_depois = now()
    where sala_id = p_sala and ficha_id is not distinct from p_ficha and estado = 'ativa';
    v_trocou := found;
    if p_acao = 'confirmar' then
        update rpg9.midia set estado = 'ativa' where id = v_arquivo.id;
        v_trocou := true;
    end if;
    if v_trocou and (p_ficha is null or exists (
        select 1 from rpg9.pinos where sala_id = p_sala and ficha_id = p_ficha and visivel
    )) then
        perform rpg9.notificar_cena(p_sala);
    end if;
    return jsonb_build_object('caminho', v_arquivo.caminho);
end;
$$;

create function public.rpg9_lixeira_midia(p_confirmados uuid[])
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
    if cardinality(p_confirmados) > 0 then
        delete from rpg9.midia where estado = 'excluir' and id = any(p_confirmados);
        return null;
    end if;
    update rpg9.midia set estado = 'excluir', apagar_depois = now()
    where estado = 'envio' and criada_em < now() - interval '10 minutes';
    return coalesce((
        select jsonb_agg(jsonb_build_object('id', id, 'caminho', caminho))
        from (select id, caminho from rpg9.midia
              where estado = 'excluir' and apagar_depois <= now()
              order by apagar_depois, id limit 50) pendentes
    ), '[]'::jsonb);
end;
$$;

revoke execute on function public.rpg9_editar_midia(uuid,uuid,uuid,text,uuid),
    public.rpg9_lixeira_midia(uuid[]) from public, anon, authenticated;
grant execute on function public.rpg9_editar_midia(uuid,uuid,uuid,text,uuid),
    public.rpg9_lixeira_midia(uuid[]) to service_role;

create function rpg9.descartar_midia_da_sala()
returns trigger language plpgsql set search_path = '' as $$
begin
    update rpg9.midia
    set estado = 'excluir', apagar_depois = case when estado = 'envio'
        then greatest(now(), criada_em + interval '10 minutes') else now() end
    where sala_id = old.sala_id and estado <> 'excluir';
    return old;
end;
$$;

create trigger rpg9_descartar_midia_da_sala before delete on rpg9.mesas
for each row execute function rpg9.descartar_midia_da_sala();

create function rpg9.atualizar_ficha_na_cena()
returns trigger language plpgsql set search_path = '' as $$
begin
    if tg_op = 'DELETE' then
        update rpg9.midia
        set estado = 'excluir', apagar_depois = case when estado = 'envio'
            then greatest(now(), criada_em + interval '10 minutes') else now() end
        where sala_id = old.sala_id and ficha_id = old.id and estado <> 'excluir';
    elsif old.nome is not distinct from new.nome then
        return new;
    end if;
    if exists (select 1 from public.salas where id = old.sala_id) and exists (
        select 1 from rpg9.pinos where sala_id = old.sala_id and ficha_id = old.id and visivel
    ) then
        perform rpg9.notificar_cena(old.sala_id);
    end if;
    if tg_op = 'DELETE' then return old; end if;
    return new;
end;
$$;

create trigger rpg9_atualizar_ficha_na_cena before update of nome or delete on rpg9.fichas
for each row execute function rpg9.atualizar_ficha_na_cena();

revoke execute on function rpg9.descartar_midia_da_sala(), rpg9.atualizar_ficha_na_cena()
    from public, anon, authenticated;
