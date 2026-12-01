create table rpg9.chat_marcos (
    sala_id uuid not null references public.salas(id) on delete cascade,
    sessao_id uuid,
    arquivado_ate timestamptz,
    apagado_ate timestamptz,
    alterado_em timestamptz not null,
    unique nulls not distinct (sala_id, sessao_id),
    foreign key (sala_id, sessao_id) references rpg9.sessoes(sala_id,id) on delete cascade
);
alter table rpg9.chat_marcos enable row level security;
revoke all on rpg9.chat_marcos from public, anon, authenticated;

-- Os emissores e a limpeza compartilham o bloqueio da sala. Use o instante de
-- inserção para mensagens cujo envio começou enquanto a sala estava bloqueada.
alter table public.eventos alter column created_at set default clock_timestamp();

create function public.mesa_historico_chat(
    p_sala uuid, p_sessao uuid, p_arquivo boolean,
    p_antes_data timestamptz default null, p_antes_id uuid default null
)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_marco rpg9.chat_marcos;
    v_eventos jsonb;
begin
    perform rpg9.acesso(p_sala);
    if p_sessao is not null and not exists (
        select from rpg9.sessoes where sala_id=p_sala and id=p_sessao
    ) then raise exception 'A sessão não pertence a esta sala.'; end if;

    select * into v_marco from rpg9.chat_marcos
    where sala_id=p_sala and sessao_id is not distinct from p_sessao;

    select coalesce(jsonb_agg(to_jsonb(pagina) order by pagina.created_at desc, pagina.id desc), '[]'::jsonb)
    into v_eventos
    from (
        select e.id,e.jogador,e.tipo,e.conteudo,e.created_at,e.sessao_rpg9_id
        from public.eventos e
        where e.sala=p_sala::text
          and ((p_sessao is null and e.sessao_rpg9_id is null) or e.sessao_rpg9_id=p_sessao)
          and (v_marco.apagado_ate is null or e.created_at > v_marco.apagado_ate)
          and case when p_arquivo then e.created_at <= v_marco.arquivado_ate
                   else v_marco.arquivado_ate is null or e.created_at > v_marco.arquivado_ate end
          and (p_antes_data is null or (e.created_at,e.id) < (p_antes_data,p_antes_id))
        order by e.created_at desc,e.id desc
        limit 101
    ) pagina;
    return jsonb_build_object(
        'arquivado_ate', v_marco.arquivado_ate,
        'apagado_ate', v_marco.apagado_ate,
        'alterado_em', v_marco.alterado_em,
        'eventos', v_eventos
    );
end;
$$;

create function public.mesa_gerenciar_chat(p_sala uuid, p_sessao uuid, p_acao text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala, true);
    v_agora timestamptz := clock_timestamp();
    v_marco rpg9.chat_marcos;
    v_resultado jsonb;
    v_excluidas bigint;
begin
    if v_sala.mestre_id is distinct from auth.uid() then
        raise exception 'Somente o mestre pode arquivar ou apagar o chat.';
    end if;
    if p_sessao is not null and not exists (
        select from rpg9.sessoes where sala_id=p_sala and id=p_sessao
    ) then raise exception 'A sessão não pertence a esta sala.'; end if;

    case p_acao
        when 'arquivar' then
            insert into rpg9.chat_marcos(sala_id,sessao_id,arquivado_ate,alterado_em)
            values(p_sala,p_sessao,v_agora,v_agora)
            on conflict (sala_id,sessao_id) do update
                set arquivado_ate=excluded.arquivado_ate, alterado_em=excluded.alterado_em
            returning * into v_marco;
        when 'apagar' then
            delete from public.eventos
            where sala=p_sala::text
              and ((p_sessao is null and sessao_rpg9_id is null) or sessao_rpg9_id=p_sessao)
              and created_at <= v_agora;
            get diagnostics v_excluidas = row_count;
            insert into rpg9.chat_marcos(sala_id,sessao_id,apagado_ate,alterado_em)
            values(p_sala,p_sessao,v_agora,v_agora)
            on conflict (sala_id,sessao_id) do update
                set arquivado_ate=null, apagado_ate=excluded.apagado_ate, alterado_em=excluded.alterado_em
            returning * into v_marco;
        else raise exception 'Ação de chat inválida.';
    end case;
    v_resultado := (to_jsonb(v_marco) - 'sala_id');
    perform realtime.send(v_resultado,'chat_alterado','mesa-'||p_sala::text,true);
    return v_resultado || jsonb_build_object('excluidas',v_excluidas);
end;
$$;

revoke all on function public.mesa_historico_chat(uuid,uuid,boolean,timestamptz,uuid),
    public.mesa_gerenciar_chat(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.mesa_historico_chat(uuid,uuid,boolean,timestamptz,uuid),
    public.mesa_gerenciar_chat(uuid,uuid,text) to authenticated;
