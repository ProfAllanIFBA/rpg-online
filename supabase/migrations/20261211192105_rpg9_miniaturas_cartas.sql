-- Metadados de consulta das cartas. As regras e o estoque permanecem no motor atual.
create table rpg9.cartas_no_chat (
    evento_id uuid primary key references public.eventos(id) on delete cascade,
    sala_id uuid not null references public.salas(id) on delete cascade,
    chat_id uuid,
    ficha_id uuid not null references rpg9.fichas(id) on delete cascade,
    cartas uuid[] not null,
    criado_em timestamptz not null
);
create index cartas_no_chat_contexto on rpg9.cartas_no_chat(sala_id, chat_id, criado_em desc, evento_id desc);
alter table rpg9.cartas_no_chat enable row level security;
revoke all on rpg9.cartas_no_chat from public, anon, authenticated;

create function rpg9.publicar_cartas(p_sala uuid, p_ficha uuid, p_acoes jsonb, p_conteudo text)
returns jsonb language plpgsql set search_path = '' as $$
declare
    evento jsonb := rpg9.publicar_dado(p_sala,p_conteudo);
begin
    insert into rpg9.cartas_no_chat(evento_id,sala_id,chat_id,ficha_id,cartas,criado_em)
    values ((evento->>'id')::uuid,p_sala,(evento->>'sessao_rpg9_id')::uuid,p_ficha,
        array(select (a->>'id')::uuid from jsonb_array_elements(p_acoes) a),
        (evento->>'created_at')::timestamptz);
    return evento;
end;
$$;

create function rpg9.referencias_cartas_chat(p_sala uuid, p_chat uuid)
returns jsonb language sql stable set search_path = '' as $$
    with recentes as (
        select c.evento_id,c.ficha_id,c.cartas
        from rpg9.cartas_no_chat c
        where c.sala_id=p_sala and c.chat_id is not distinct from p_chat
        order by c.criado_em desc,c.evento_id desc limit 100
    ), visiveis as (
        select r.evento_id,r.ficha_id,array(
            select acao.id
            from unnest(r.cartas) with ordinality acao(id,ordem)
            where exists (
                select from rpg9.cartas_em_jogo j
                where j.sala_id=p_sala and j.ficha_id=r.ficha_id and j.carta_id=acao.id
                  and j.cena_id is not distinct from rpg9.cena_atual()
                  and (j.por_uso or exists (
                      select from rpg9.pinos_contexto(p_sala) p where p.ficha_id=j.ficha_id and p.visivel))
            ) order by acao.ordem
        ) ids
        from recentes r
    )
    select coalesce(jsonb_object_agg(evento_id,jsonb_build_object('ficha_id',ficha_id,'cartas',ids)),'{}'::jsonb)
    from visiveis where cardinality(ids)>0;
$$;

create function rpg9.pode_consultar_carta(p_sala uuid, p_carta uuid, p_basica boolean, p_mestre boolean)
returns boolean language sql stable set search_path = '' as $$
    select p_mestre or rpg9.carta_revelada(p_sala,p_carta)
        or (not p_basica and rpg9.entregue(p_sala,p_carta))
        or (p_basica and exists (
            select from rpg9.fichas f where f.sala_id=p_sala and f.dono_id=auth.uid()
                and rpg9.pode_usar_basica(p_sala,f.id,p_carta)
        ));
$$;

create or replace function rpg9.miniaturas_cena(p_sala uuid,p_cartas uuid[])
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    sala public.salas := rpg9.acesso(p_sala);
begin
    if sala.modo<>'rpg9' or coalesce(cardinality(p_cartas),0)>100 then
        raise exception 'Selecione até 100 cartas desta mesa.';
    end if;
    return coalesce((
        select jsonb_object_agg(c.id,c.miniatura)
        from rpg9.cartas c
        where c.sala_id=p_sala and c.id=any(p_cartas) and c.miniatura is not null
          and rpg9.pode_consultar_carta(p_sala,c.id,c.basica,sala.mestre_id=auth.uid())
    ),'{}'::jsonb);
end;
$$;

revoke all on function rpg9.publicar_cartas(uuid,uuid,jsonb,text),rpg9.referencias_cartas_chat(uuid,uuid),
    rpg9.pode_consultar_carta(uuid,uuid,boolean,boolean) from public,anon,authenticated;

-- Sobre as funções vigentes, substitua somente as expressões verificadas abaixo.
create function pg_temp.ajustar14(alvo regprocedure, de text, para text, ocorrencias integer default 1)
returns void language plpgsql as $$
declare corpo text:=pg_get_functiondef(alvo);
begin
    if (length(corpo)-length(replace(corpo,de,'')))/length(de)<>ocorrencias then
        raise exception 'Etapa 14: versão inesperada da função %',alvo;
    end if;
    execute replace(corpo,de,para);
end;
$$;

select pg_temp.ajustar14('rpg9.ler_carta(uuid,uuid)',
    $de$and (v_mestre or rpg9.carta_revelada(p_sala,c.id) or (not c.basica and rpg9.entregue(p_sala,c.id)) or (c.basica and exists (
            select from rpg9.fichas f where f.sala_id = p_sala and f.dono_id = auth.uid()
                and rpg9.pode_usar_basica(p_sala, f.id, c.id)
        )));$de$,
    $para$and rpg9.pode_consultar_carta(p_sala,c.id,c.basica,v_mestre);$para$);
select pg_temp.ajustar14('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)',
    'return rpg9.publicar_dado(p_sala.id,',
    'return rpg9.publicar_cartas(p_sala.id,v_ficha.id,p_dados->''acoes'',',2);
select pg_temp.ajustar14('rpg9.estado(uuid)',
    $de$'cartas_em_jogo',coalesce(($de$,
    $para$'cartas_no_chat',rpg9.referencias_cartas_chat(p_sala,rpg9.chat_atual(p_sala)),
        'cartas_em_jogo',coalesce(($para$);
select pg_temp.ajustar14('rpg9.estado(uuid)',
    $de$'nome',c.nome,'revisao',c.revisao,'tem_foto',c.imagem is not null$de$,
    $para$'nome',c.nome,'revisao',c.revisao,'tipo',c.tipo,'tem_foto',c.miniatura is not null$para$);
select pg_temp.ajustar14('rpg9.estado(uuid)', $de$'uso',c.uso,'texto',c.texto$de$,
    $para$'uso',c.uso,'tem_foto',c.miniatura is not null,'texto',c.texto$para$);
