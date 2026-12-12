-- Ambientação independente do tabuleiro, com leitura autorizada a cada arquivo.
create table rpg9.ambientacoes (
    cena_id uuid primary key references rpg9.cenas(id) on delete cascade,
    modo text not null default 'mapa' check (modo in ('mapa', 'ilustracao')),
    descricao text not null default '' check (char_length(descricao) <= 3000),
    descricao_visivel boolean not null default false,
    revisao integer not null default 0
);

create table rpg9.ambientacao_arquivos (
    id uuid primary key default gen_random_uuid(),
    cena_id uuid references rpg9.cenas(id) on delete set null,
    slot text not null check (slot in ('ilustracao', 'audio') or slot ~ '^retrato-[1-6]$'),
    titulo text not null default '' check (char_length(titulo) <= 70),
    visivel boolean not null default false,
    editor_id uuid not null,
    estado text not null default 'envio' check (estado in ('envio', 'ativa', 'excluir')),
    criado_em timestamptz not null default now(),
    apagar_depois timestamptz
);
create unique index ambientacao_arquivo_por_slot_estado
    on rpg9.ambientacao_arquivos(cena_id, slot, estado) where estado in ('envio', 'ativa');
alter table rpg9.ambientacoes enable row level security;
alter table rpg9.ambientacao_arquivos enable row level security;
revoke all on rpg9.ambientacoes, rpg9.ambientacao_arquivos from public, anon, authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('rpg9-ambientacao', 'rpg9-ambientacao', false, 8388608, array['image/jpeg','audio/mpeg']);

-- O armazenamento não entrega arquivos desta coleção diretamente nem emite URLs assinados para participantes.
create policy rpg9_ambientacao_acesso_pela_funcao on storage.objects
    as restrictive for select to anon, authenticated using (bucket_id <> 'rpg9-ambientacao');

create function rpg9.projetar_ambientacao(p_cena uuid, p_mestre boolean)
returns jsonb language sql stable set search_path = '' as $$
    select jsonb_build_object(
        'modo', coalesce(a.modo, 'mapa'),
        'descricao', case when p_mestre or (a.modo = 'ilustracao' and a.descricao_visivel) then coalesce(a.descricao, '') end,
        'midias', coalesce((
            select jsonb_object_agg(m.slot, case when p_mestre then
                jsonb_build_object('id', m.id, 'titulo', m.titulo, 'visivel', m.visivel)
                else jsonb_build_object('id', m.id, 'titulo', m.titulo) end)
            from rpg9.ambientacao_arquivos m
            where m.cena_id = p_cena and m.estado = 'ativa' and (p_mestre or (a.modo = 'ilustracao' and m.visivel))
        ), '{}'::jsonb)
    ) || case when p_mestre then jsonb_build_object(
        'revisao', coalesce(a.revisao, 0), 'descricao_visivel', coalesce(a.descricao_visivel, false))
        else '{}'::jsonb end
    from (values (p_cena)) as c(id) left join rpg9.ambientacoes a on a.cena_id = c.id;
$$;

create function rpg9.alterar_ambientacao(p_sala uuid, p_cena uuid, p_dados jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_acao text := p_dados->>'acao';
    v_revisao integer := (p_dados->>'revisao')::integer;
    v_descricao text := trim(p_dados->>'descricao');
    v_mostrar boolean := (p_dados->>'mostrar')::boolean;
begin
    if p_cena is null then raise exception 'Escolha uma cena da campanha.'; end if;
    case v_acao
        when 'modo' then
            if coalesce(p_dados->>'modo', '') not in ('mapa', 'ilustracao') then
                raise exception 'Apresentação de cena inválida.';
            end if;
            insert into rpg9.ambientacoes(cena_id, modo) values (p_cena, p_dados->>'modo')
            on conflict (cena_id) do update set modo = excluded.modo;
        when 'descricao' then
            if v_revisao is null or v_descricao is null or char_length(v_descricao) > 3000 or v_mostrar is null then
                raise exception 'Descrição de cena inválida.';
            end if;
            insert into rpg9.ambientacoes(cena_id) values (p_cena) on conflict do nothing;
            update rpg9.ambientacoes set descricao = v_descricao,
                descricao_visivel = v_mostrar and v_descricao <> '', revisao = revisao + 1
            where cena_id = p_cena and revisao = v_revisao;
            if not found then raise exception 'A descrição mudou. Reabra a ambientação antes de salvar.'; end if;
        when 'midia' then
            if v_mostrar is null then raise exception 'Escolha se a mídia será revelada.'; end if;
            update rpg9.ambientacao_arquivos set visivel = v_mostrar
            where cena_id = p_cena and id = (p_dados->>'id')::uuid and estado = 'ativa';
            if not found then raise exception 'Este arquivo mudou. Atualize a cena e tente novamente.'; end if;
        else raise exception 'Ação de ambientação desconhecida.';
    end case;
    perform rpg9.notificar_cena(p_sala);
    return rpg9.projetar_ambientacao(p_cena, true);
end;
$$;

-- Mesmo contexto do mapa e do chat. A autorização de escrita usa o bloqueio da sala.
create or replace function rpg9.pedido_na_cena(p_sala uuid,p_cena uuid,p_pedido text,p_dados jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
    s public.salas := rpg9.acesso(p_sala, p_pedido in ('rpg9_operar','rpg9_alterar_cena','rpg9_ambientar'));
    resultado jsonb;
    anterior text := current_setting('rpg9.cena', true);
begin
    if s.modo <> 'rpg9' then raise exception 'Selecione uma mesa RPG 9.'; end if;
    perform rpg9.validar_contexto(p_sala, p_cena, auth.uid());
    case p_pedido
      when 'estado_da_mesa' then resultado := rpg9.estado(p_sala);
      when 'rpg9_operar' then resultado := rpg9.operar(p_sala,p_dados->>'p_acao',p_dados->'p_dados');
      when 'rpg9_cena' then
          resultado := rpg9.estado_cena(p_sala);
          if p_cena is not null then
              resultado := resultado || jsonb_build_object('ambientacao',
                  rpg9.projetar_ambientacao(p_cena, s.mestre_id = auth.uid()));
          end if;
      when 'rpg9_alterar_cena' then resultado := rpg9.alterar_cena(p_sala,p_dados->>'p_acao',p_dados->'p_dados');
      when 'rpg9_ambientar' then
          if s.mestre_id is distinct from auth.uid() then raise exception 'Apenas o mestre pode editar a ambientação.'; end if;
          resultado := rpg9.alterar_ambientacao(p_sala, p_cena, p_dados);
      when 'rpg9_carta' then resultado := rpg9.ler_carta(p_sala,(p_dados->>'p_carta')::uuid);
      when 'rpg9_consultar_efeito' then resultado := rpg9.consultar_efeito(p_sala,(p_dados->>'p_numero')::int);
      when 'rpg9_miniaturas_cena' then resultado := rpg9.miniaturas_cena(p_sala,array(select value::uuid from jsonb_array_elements_text(p_dados->'p_cartas')));
      else raise exception 'Pedido de cena desconhecido.';
    end case;
    perform set_config('rpg9.cena', coalesce(anterior, ''), true);
    return resultado;
end;
$$;

-- Chamado apenas pela função de mídia mediante identidade autenticada.
create function public.rpg9_arquivo_ambientacao(
    p_usuario uuid, p_sala uuid, p_cena uuid, p_slot text, p_acao text, p_id uuid, p_titulo text
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
    s public.salas;
    v_id uuid;
begin
    if p_cena is null or p_usuario is null then raise exception 'Cena inválida.'; end if;
    if p_acao = 'ler' then
        select salas.* into s from public.salas where id = p_sala;
    else
        select salas.* into s from public.salas where id = p_sala for update;
    end if;
    if s.id is null or s.modo <> 'rpg9' or not exists (
        select 1 from public.participantes where sala_id = p_sala and usuario_id = p_usuario
    ) then raise exception 'Você não pertence a esta sala.'; end if;
    perform rpg9.validar_contexto(p_sala, p_cena, p_usuario);

    if p_acao = 'ler' then
        select id into v_id from rpg9.ambientacao_arquivos
        where id = p_id and cena_id = p_cena and estado = 'ativa' and (
            s.mestre_id = p_usuario or (visivel and exists (
                select 1 from rpg9.ambientacoes where cena_id = p_cena and modo = 'ilustracao'
            ))
        );
        return v_id;
    end if;
    if s.mestre_id is distinct from p_usuario then raise exception 'Apenas o mestre pode editar a ambientação.'; end if;
    if p_acao = 'cancelar' then
        update rpg9.ambientacao_arquivos set estado = 'excluir', apagar_depois = criado_em + interval '10 minutes'
        where id = p_id and cena_id = p_cena and editor_id = p_usuario and estado = 'envio';
        return null;
    end if;
    if p_slot is null or (p_slot not in ('ilustracao','audio') and p_slot !~ '^retrato-[1-6]$') then
        raise exception 'Tipo de mídia inválido.';
    end if;

    if p_acao in ('reservar', 'remover') then
        select id into v_id from rpg9.ambientacao_arquivos
        where cena_id = p_cena and slot = p_slot and estado = 'ativa';
        if v_id is distinct from p_id then raise exception 'Este arquivo mudou. Reabra a ambientação.'; end if;
        update rpg9.ambientacao_arquivos set estado = 'excluir',
            apagar_depois = greatest(now(), criado_em + interval '10 minutes')
        where cena_id = p_cena and slot = p_slot and estado = 'envio'
          and (p_acao = 'remover' or criado_em < now() - interval '10 minutes');
    end if;

    if p_acao = 'reservar' then
        if p_slot like 'retrato-%' and coalesce(char_length(trim(p_titulo)), 0) not between 1 and 70 then
            raise exception 'Informe o nome do retrato (até 70 caracteres).';
        end if;
        if exists (select 1 from rpg9.ambientacao_arquivos
            where cena_id = p_cena and slot = p_slot and estado = 'envio') then
            raise exception 'Já existe um envio em andamento para este arquivo.';
        end if;
        insert into rpg9.ambientacao_arquivos (cena_id, slot, titulo, editor_id)
        values (p_cena, p_slot, case when p_slot like 'retrato-%' then trim(p_titulo) else '' end, p_usuario)
        returning id into v_id;
        return v_id;
    end if;

    if p_acao = 'confirmar' then
        if not exists (select 1 from rpg9.ambientacao_arquivos
            where id = p_id and cena_id = p_cena and slot = p_slot and editor_id = p_usuario
                and estado = 'envio' and criado_em >= now() - interval '10 minutes') then
            raise exception 'O envio expirou. Envie o arquivo novamente.';
        end if;
        if not exists (select 1 from storage.objects
            where bucket_id = 'rpg9-ambientacao' and name = p_id::text) then
            raise exception 'O envio ainda não foi concluído.';
        end if;
    elsif p_acao is distinct from 'remover' then
        raise exception 'Ação de arquivo desconhecida.';
    end if;

    update rpg9.ambientacao_arquivos set estado = 'excluir', apagar_depois = now()
    where cena_id = p_cena and slot = p_slot and estado = 'ativa';
    if p_acao = 'confirmar' then
        update rpg9.ambientacao_arquivos set estado = 'ativa' where id = p_id;
        v_id := p_id;
    end if;
    if v_id is not null then perform rpg9.notificar_cena(p_sala); end if;
    return case when p_acao = 'confirmar' then v_id end;
end;
$$;

create function public.rpg9_lixeira_ambientacao(p_confirmados uuid[])
returns uuid[] language plpgsql security definer set search_path = '' as $$
declare v_pendentes uuid[];
begin
    delete from rpg9.ambientacao_arquivos where id = any(p_confirmados)
        and (cena_id is null or estado = 'excluir');
    update rpg9.ambientacao_arquivos set estado = 'excluir', apagar_depois = now()
    where estado = 'envio' and criado_em < now() - interval '10 minutes';
    select coalesce(array_agg(id), '{}'::uuid[]) into v_pendentes from (
        select id from rpg9.ambientacao_arquivos
        where (cena_id is null and (estado <> 'envio' or criado_em < now() - interval '10 minutes'))
            or (estado = 'excluir' and apagar_depois <= now())
        order by criado_em limit 50
    ) pendentes;
    return v_pendentes;
end;
$$;

revoke all on function rpg9.projetar_ambientacao(uuid,boolean), rpg9.alterar_ambientacao(uuid,uuid,jsonb),
    public.rpg9_arquivo_ambientacao(uuid,uuid,uuid,text,text,uuid,text),
    public.rpg9_lixeira_ambientacao(uuid[]) from public, anon, authenticated;
grant execute on function public.rpg9_arquivo_ambientacao(uuid,uuid,uuid,text,text,uuid,text),
    public.rpg9_lixeira_ambientacao(uuid[]) to service_role;
