create function rpg9.consultar_efeito(p_sala uuid,p_numero integer)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    sala public.salas := rpg9.acesso(p_sala);
    efeito rpg9.efeitos;
    turno integer;
begin
    select * into efeito from rpg9.efeitos where sala_id=p_sala and numero=p_numero;
    if sala.modo<>'rpg9' or not found or not rpg9.pode_ler_efeito(sala,efeito) then
        raise exception 'Efeito disponível apenas ao mestre, aos alvos ou quando revelado na cena.';
    end if;
    select m.turno into turno from rpg9.mesas m where m.sala_id=p_sala;
    return rpg9.detalhes_do_efeito(efeito,turno,sala.mestre_id=auth.uid());
end;
$$;

create function rpg9.miniaturas_cena(p_sala uuid,p_cartas uuid[])
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    sala public.salas := rpg9.acesso(p_sala);
begin
    if sala.modo<>'rpg9' or coalesce(cardinality(p_cartas),0)>100 then
        raise exception 'Selecione as cartas reveladas desta cena.';
    end if;
    return coalesce((
        select jsonb_object_agg(c.id,coalesce(c.miniatura,c.imagem))
        from rpg9.cartas c
        where c.sala_id=p_sala and c.id=any(p_cartas) and rpg9.carta_revelada(p_sala,c.id)
    ),'{}'::jsonb);
end;
$$;

create or replace function public.rpg9_consultar_efeito(p_sala uuid,p_numero integer)
returns jsonb language sql stable security invoker set search_path = '' as $$
    select rpg9.consultar_efeito(p_sala,p_numero);
$$;

create or replace function public.rpg9_miniaturas_cena(p_sala uuid,p_cartas uuid[])
returns jsonb language sql stable security invoker set search_path = '' as $$
    select rpg9.miniaturas_cena(p_sala,p_cartas);
$$;

revoke all on function rpg9.consultar_efeito(uuid,integer),rpg9.miniaturas_cena(uuid,uuid[])
    from public,anon,authenticated;
grant execute on function rpg9.consultar_efeito(uuid,integer),rpg9.miniaturas_cena(uuid,uuid[]) to authenticated;
