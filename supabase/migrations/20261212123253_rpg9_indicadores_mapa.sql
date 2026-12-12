-- Etapa 16: o tabuleiro entrega somente a projeção autorizada do pino.
create function rpg9.vez_controla_movimento(s public.salas) returns uuid
language sql stable set search_path='' as $$
    select case when (rpg9.mesa_da_cena(s.id)).turnos_ativos then rpg9.vez_da_cena(s) end;
$$;

create function rpg9.reservas_visuais(f rpg9.fichas) returns jsonb
language sql stable set search_path='' as $$
    select jsonb_object_agg(k,jsonb_build_object('atual',(f.forcas->k->>'atual')::bigint+a.delta,
        'maximo',f.forcas->k->'maximo')) from unnest(array['FV','FM','FE']) k
    cross join lateral rpg9.ajuste_por_efeitos(f.sala_id,f.id,k) a;
$$;

create function rpg9.estado_geral_visual(f rpg9.fichas) returns text
language sql stable set search_path='' as $$
    select case
        when exists(select from rpg9.efeitos_ativos_da_ficha(f.sala_id,f.id) e where e.publico and e.carta_id is null
            and e.cena_id is not distinct from rpg9.cena_atual() and e.restricoes @> '{"movimento":true}')
            then 'Imobilizado'
        when (f.forcas#>>'{FV,atual}')::int < (f.forcas#>>'{FV,maximo}')::int then 'Ferido'
        end;
$$;

revoke all on function rpg9.vez_controla_movimento(public.salas),rpg9.reservas_visuais(rpg9.fichas),
    rpg9.estado_geral_visual(rpg9.fichas) from public,anon,authenticated;

create or replace function rpg9.consultas_visuais(s uuid,mestre boolean) returns jsonb
language sql stable set search_path='' as $$
    with elenco as materialized (
        select f,rpg9.opcoes_visuais(s,f.id) v from rpg9.fichas f
        where f.sala_id=s and f.tipo<>'modelo' and rpg9.ficha_na_cena(s,f.id)
          and (mestre or (f.dono_id is distinct from auth.uid() and rpg9.ficha_publica(s,f.id)))
    )
    select coalesce(jsonb_object_agg((f).id,case when mestre then v else
        jsonb_build_object('id',(f).id) ||
        case when (v->>'geral')::boolean then jsonb_strip_nulls(jsonb_build_object('estado',rpg9.estado_geral_visual(f)))
            else '{}' end ||
        case when (v->>'reservas')::boolean then jsonb_build_object('forcas',rpg9.reservas_visuais(f)) else '{}' end ||
        case when (v->>'atributos')::boolean then jsonb_build_object('atributos',(f).atributos,'atuais',(f).atuais) else '{}' end ||
        case when (v->>'estruturas')::boolean then jsonb_build_object('raca_id',(f).raca_id,'arquetipo_id',(f).arquetipo_id)
            else '{}' end end),'{}') from elenco;
$$;

create or replace function rpg9.estado_cena(p_sala uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
    v_rpg9 boolean := v_sala.modo='rpg9';
    v_mestre boolean := v_sala.mestre_id=auth.uid();
    v_participa boolean := not v_rpg9 or rpg9.participa_cena(p_sala,auth.uid());
    v_vez uuid := case when v_rpg9 then rpg9.vez_controla_movimento(v_sala) end;
begin
    return jsonb_build_object(
        'revisao', (select cena_revisao from rpg9.mesas where sala_id=p_sala),
        'fundo', (select caminho from rpg9.midia where sala_id=p_sala and ficha_id is null
            and cena_id is not distinct from rpg9.cena_atual() and estado='ativa'),
        'objetos', case when v_rpg9 then rpg9.objetos_do_tabuleiro(v_sala) end,
        'pinos', coalesce((
            select jsonb_agg(jsonb_build_object(
                'id', f.id, 'nome', f.nome, 'tipo', f.tipo,
                'x', p.x, 'y', p.y, 'avatar', a.caminho,
                'fora', saude.fora,
                'motivo_movimento', movimento.motivo,
                'movel', movimento.motivo is null and not saude.fora and controle.autorizado
            ) || case when v_rpg9 then jsonb_strip_nulls(jsonb_build_object(
                'da_vez', coalesce(v_vez=f.dono_id,false),
                'estado', case when permissao.geral and not saude.fora then rpg9.estado_geral_visual(j) end,
                'forcas', case when permissao.reservas then rpg9.reservas_visuais(j) end,
                'condicoes', condicoes.nomes
            )) else '{}' end order by f.nome,f.id)
            from rpg9.pinos_contexto(p_sala) p
            join mesa.personagens f on f.sala_id=p.sala_id and f.id=p.ficha_id
            left join rpg9.fichas j on v_rpg9 and j.sala_id=f.sala_id and j.id=f.id
            cross join lateral (select v_mestre or coalesce(f.dono_id=auth.uid(),false) propria,
                v_mestre or (v_participa and coalesce(f.dono_id=auth.uid(),false)) autorizado) controle
            cross join lateral (select case when j.id is not null and not controle.propria
                then rpg9.opcoes_visuais(p_sala,j.id) end opcoes) visibilidade
            cross join lateral (select
                coalesce((visibilidade.opcoes->>'geral')::boolean,false) geral,
                controle.propria or coalesce((visibilidade.opcoes->>'reservas')::boolean,false) reservas) permissao
            cross join lateral (select case
                when not v_rpg9 then false
                when controle.propria then coalesce((rpg9.condicao(p_sala,f.id)->>'fora')::boolean,false)
                -- Sem acesso completo, o estado geral só usa reservas da ficha,
                -- sem inferir modificadores de condições ou equipamentos privados.
                when permissao.geral or permissao.reservas then exists(
                    select from jsonb_each(j.forcas) as reserva(sigla,valor)
                    where sigla in ('FV','FM','FE') and (valor->>'atual')::bigint<=-5)
                else false end fora) saude
            cross join lateral (select case
                when not v_rpg9 or not controle.autorizado then null
                when restricao.motivo is not null then 'Movimento bloqueado por '||restricao.motivo
                when not v_mestre and v_vez is not null and v_vez<>auth.uid() then 'Aguarde a sua vez para mover o pino.'
                end motivo
                from (select case when v_rpg9 and controle.autorizado
                    then rpg9.motivo_condicao(p_sala,f.id,'movimento') end motivo) restricao) movimento
            left join lateral (
                select jsonb_agg(nome order by nome) nomes from (
                    select distinct coalesce(e.titulo,'Condição ativa') nome
                    from rpg9.efeitos_ativos_da_ficha(p_sala,f.id) e
                    where v_rpg9 and e.carta_id is null and e.cena_id is not distinct from rpg9.cena_atual()
                        and (controle.propria or e.publico)
                ) visiveis
            ) condicoes on v_rpg9
            left join rpg9.midia a on a.sala_id=p.sala_id and a.ficha_id=p.ficha_id and a.estado='ativa'
            where p.sala_id=p_sala and p.visivel and (not v_rpg9 or v_mestre or rpg9.ficha_publica(p_sala,f.id))
        ), '[]'::jsonb)
    );
end;
$$;

CREATE OR REPLACE FUNCTION rpg9.alterar_cena(p_sala uuid, p_acao text, p_dados jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
    v_sala public.salas := rpg9.acesso(p_sala, true);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_id uuid;
    v_x integer;
    v_y integer;
    v_fichas uuid[];
    v_ocultos integer;
    v_revelados integer;
    consumo_excecao boolean;
    v_vez uuid;
begin
    if jsonb_typeof(p_dados) is distinct from 'object' then
        raise exception 'Cena indisponível nesta sala.';
    end if;
    if v_sala.modo='rpg9' and p_acao='mover' then
        if not v_mestre and not rpg9.participa_cena(p_sala,auth.uid()) then raise exception 'Você está observando a cena.'; end if;
    end if;
    if p_acao = 'mover' then
        v_id := (p_dados->>'id')::uuid;
        v_x := (p_dados->>'x')::integer;
        v_y := (p_dados->>'y')::integer;
        if v_x is null or v_y is null or v_x not between 0 and 10000 or v_y not between 0 and 10000 then
            raise exception 'Posição fora da cena.';
        end if;
        if not exists (
            select 1 from rpg9.pinos_contexto(p_sala) p join mesa.personagens f on f.sala_id = p.sala_id and f.id = p.ficha_id
            where p.sala_id = p_sala and p.ficha_id = v_id and p.visivel
              and (v_mestre or f.dono_id = auth.uid())
        ) then
            raise exception 'Você só pode mover os seus personagens visíveis na cena.';
        end if;
        if v_sala.modo='rpg9' then
            v_vez := rpg9.vez_controla_movimento(v_sala);
            if not v_mestre and v_vez is not null and v_vez <> auth.uid() then
                raise exception 'Aguarde a sua vez para mover o pino.';
            end if;
            if (rpg9.condicao(p_sala,v_id)->>'fora')::boolean then
                raise exception 'Fora de combate. O pino está imóvel.';
            end if;
        end if;
        if v_sala.modo='rpg9' and exists(select from rpg9.pinos_contexto(p_sala) p
            where p.ficha_id=v_id and (p.x,p.y)<>(v_x,v_y)) then
            consumo_excecao:=exists(select from rpg9.excecoes_ativas(p_sala,v_id) x where x.acao='movimento');
            perform rpg9.conferir_condicao(p_sala,v_id,'movimento');
            if consumo_excecao then
                perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||p_sala::text,true);
            end if;
        end if;
        if rpg9.cena_atual() is not null then
            update rpg9.elenco set x=v_x,y=v_y where cena_id=rpg9.cena_atual() and ficha_id=v_id and (x,y)<>(v_x,v_y);
            if found then return rpg9.notificar_cena(p_sala,jsonb_build_object('id',v_id,'x',v_x,'y',v_y)); end if;
            return null;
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
        where not exists (select 1 from mesa.personagens f
            where f.sala_id = p_sala and f.id = t.id and f.tipo in ('jogador', 'npc'))
    ) then
        raise exception 'Selecione fichas desta sala.';
    end if;

    if rpg9.cena_atual() is not null then
        if exists(select from unnest(v_fichas) a(id) where not rpg9.ficha_na_cena(p_sala,id)) then raise exception 'Adicione primeiro as fichas ao elenco da cena.'; end if;
        update rpg9.elenco set visivel=(ficha_id=any(v_fichas)) where cena_id=rpg9.cena_atual() and participa and visivel<>(ficha_id=any(v_fichas));
        if found then return rpg9.notificar_cena(p_sala,jsonb_build_object('pinos',true)); end if;
        return null;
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
        return rpg9.notificar_cena(p_sala,jsonb_build_object('pinos',true));
    end if;
    return null;
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.notificar_cena(p_sala uuid, p_posicao jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    v_revisao integer;
    v_evento jsonb;
begin
    update rpg9.mesas set cena_revisao = cena_revisao + 1 where sala_id = p_sala
    returning cena_revisao into v_revisao;
    if not found then return null; end if;
    v_evento := p_posicao || jsonb_build_object('revisao',v_revisao,'cena_id',rpg9.cena_atual());
    if exists(select from rpg9.cenas where id=rpg9.cena_atual() and estado='preparada') then return v_evento; end if;
    -- A sala compartilha o canal entre cenas. No RPG 9, cada cliente
    -- autorizado busca a posição em seu contexto. Só o autor recebe a posição pela RPC.
    perform realtime.send(
        case when p_posicao ? 'id' and exists(select from public.salas where id=p_sala and modo='rpg9')
            then v_evento - array['id','x','y'] else v_evento end,
        'rpg9_cena_alterada', 'mesa-' || p_sala::text, true);
    return v_evento;
end;
$function$;
