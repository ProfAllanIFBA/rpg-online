-- A mestria pertence ao participante atual, sem recriar a mesa ou seus registros.
create function mesa.exigir_mestre_no_rodizio(p_sala uuid,p_escrita boolean)
returns void language plpgsql set search_path = '' as $$
declare
    sala public.salas := rpg9.acesso(p_sala,p_escrita);
begin
    if not mesa.conta_permanente() or sala.mestre_id is distinct from auth.uid() then
        raise exception 'Apenas o mestre atual, em uma conta cadastrada, pode passar a vez.';
    end if;
end;
$$;

create function public.mesa_rodizio_opcoes(p_sala uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
    perform mesa.exigir_mestre_no_rodizio(p_sala,false);
    return coalesce((
        select jsonb_agg(jsonb_build_object('id',p.usuario_id,'nome',p.nome) order by lower(p.nome),p.usuario_id)
        from public.participantes p join auth.users u on u.id=p.usuario_id
        where p.sala_id=p_sala and p.usuario_id<>auth.uid() and not u.is_anonymous and u.email_confirmed_at is not null
    ),'[]'::jsonb);
end;
$$;

create function public.mesa_passar_mestria(p_sala uuid,p_destino uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
    perform mesa.exigir_mestre_no_rodizio(p_sala,true);
    perform p.usuario_id
    from public.participantes p join auth.users u on u.id=p.usuario_id
    where p.sala_id=p_sala and p.usuario_id=p_destino and p.usuario_id<>auth.uid()
      and not u.is_anonymous and u.email_confirmed_at is not null
    for key share of p;
    if not found then raise exception 'Escolha outro integrante da sala com uma conta cadastrada.'; end if;

    update public.salas set mestre_id=p_destino where id=p_sala;
    perform realtime.send('{}'::jsonb,'participantes_alterados','mesa-'||p_sala::text,true);
    -- Quem controla os pinos muda com a mestria.
    perform rpg9.notificar_cena(p_sala);
    return true;
end;
$$;

revoke execute on function mesa.exigir_mestre_no_rodizio(uuid,boolean),
    public.mesa_rodizio_opcoes(uuid),public.mesa_passar_mestria(uuid,uuid) from public,anon,authenticated;
grant execute on function public.mesa_rodizio_opcoes(uuid),public.mesa_passar_mestria(uuid,uuid) to authenticated;
