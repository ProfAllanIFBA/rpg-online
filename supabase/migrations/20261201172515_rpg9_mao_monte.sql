alter table rpg9.mesas
    add column limites_mao jsonb not null default '{"1":4}',
    add column inicio_turnos_cartas integer,
    add column sorteio_intervalo integer check (sorteio_intervalo between 1 and 999);

alter table rpg9.fichas add column ultima_troca_cartas integer;
alter table rpg9.vinculos
    add column no_monte boolean not null default false,
    add column pronta_turno integer not null default 0;
alter table rpg9.cartas
    add column inicial boolean not null default false,
    add column subtitulo text check (char_length(subtitulo) <= 60),
    add column alvo text check (char_length(alvo) <= 60),
    add column duracao text check (char_length(duracao) <= 60);

create table rpg9.bloqueios_cartas (
    sala_id uuid not null,
    ficha_id uuid not null,
    carta_id uuid not null,
    primary key(ficha_id,carta_id),
    foreign key(sala_id,ficha_id) references rpg9.fichas(sala_id,id) on delete cascade,
    foreign key(sala_id,carta_id) references rpg9.cartas(sala_id,id) on delete cascade
);
create index bloqueios_cartas_carta_idx on rpg9.bloqueios_cartas(sala_id,carta_id);
alter table rpg9.bloqueios_cartas enable row level security;
revoke all on rpg9.bloqueios_cartas from public,anon,authenticated;

-- Nas mesas existentes, mantenha as cartas excedentes no Monte.
do $$
declare
    vinculo record;
    ficha_anterior uuid;
    total bigint := 0;
begin
    for vinculo in
        select v.ficha_id,v.carta_id,coalesce(c.pa,0) pa
        from rpg9.vinculos v
        join rpg9.fichas f on f.sala_id=v.sala_id and f.id=v.ficha_id
        join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
        where f.tipo='jogador' and not c.basica
        order by v.ficha_id,coalesce(c.pa,0),lower(c.nome),c.id
    loop
        if ficha_anterior is distinct from vinculo.ficha_id then
            ficha_anterior := vinculo.ficha_id;
            total := 0;
        end if;
        if total + vinculo.pa > 4 then
            update rpg9.vinculos set no_monte=true where ficha_id=vinculo.ficha_id and carta_id=vinculo.carta_id;
        else
            total := total + vinculo.pa;
        end if;
    end loop;
end;
$$;

create or replace function rpg9.ficha_tem_carta(p_sala uuid,p_ficha uuid,p_carta uuid)
returns boolean language sql stable set search_path = '' as $$
    select not exists(select from rpg9.bloqueios_cartas
        where sala_id=p_sala and ficha_id=p_ficha and carta_id=p_carta)
    and (
        exists(select from rpg9.destinos_carta where sala_id=p_sala and ficha_id=p_ficha and carta_id=p_carta)
        or exists(select from rpg9.vinculos where sala_id=p_sala and ficha_id=p_ficha and carta_id=p_carta)
        or exists(select from rpg9.fichas f join rpg9.cartas c on c.sala_id=f.sala_id
            where f.sala_id=p_sala and f.id=p_ficha and c.id=p_carta and c.inicial
                and f.tipo='jogador' and not f.formacao_confirmada)
    );
$$;

create or replace function rpg9.entregue(p_sala uuid,p_carta uuid)
returns boolean language sql stable set search_path = '' as $$
    select coalesce((
        select rpg9.ficha_tem_carta(p_sala,f.id,p_carta)
        from rpg9.fichas f where f.sala_id=p_sala and f.dono_id=auth.uid()
    ),exists(select from rpg9.cartas where sala_id=p_sala and id=p_carta and inicial));
$$;

create function rpg9.limite_mao(p_sala uuid,p_nivel integer)
returns integer language sql stable set search_path = '' as $$
    select regra.value::integer
    from rpg9.mesas m cross join lateral jsonb_each_text(m.limites_mao) regra
    where m.sala_id=p_sala and regra.key::integer <= p_nivel
    order by regra.key::integer desc limit 1;
$$;

create function rpg9.custo_cartas(p_sala uuid,p_ficha uuid,p_so_mao boolean)
returns bigint language sql stable set search_path = '' as $$
    select coalesce(sum(c.pa),0)
    from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
    where v.sala_id=p_sala and v.ficha_id=p_ficha and not c.basica and (not p_so_mao or not v.no_monte);
$$;

create function rpg9.conferir_cartas(p_sala uuid,p_ficha uuid)
returns void language plpgsql set search_path = '' as $$
declare
    ficha rpg9.fichas;
    limite integer;
    custo bigint;
begin
    select * into ficha from rpg9.fichas where sala_id=p_sala and id=p_ficha and tipo='jogador';
    if not found then return; end if;
    limite := rpg9.limite_mao(p_sala,ficha.nivel);
    custo := rpg9.custo_cartas(p_sala,p_ficha,true);
    if custo > limite then
        raise exception 'A mão de % soma % PA e o limite é % PA. Guarde uma carta no monte primeiro.',ficha.nome,custo,limite;
    end if;
    if not ficha.formacao_confirmada then
        select pa_cartas_iniciais into limite from rpg9.mesas where sala_id=p_sala;
        custo := rpg9.custo_cartas(p_sala,p_ficha,false);
        if custo > limite then
            raise exception 'As cartas iniciais somam % PA e o orçamento é % PA. Retire uma escolha primeiro.',custo,limite;
        end if;
    end if;
end;
$$;

create function rpg9.configurar_mao(p_sala uuid,p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    limites jsonb := p_dados->'limites_mao';
    intervalo integer := (p_dados->>'sorteio_intervalo')::integer;
    regra record;
    ficha uuid;
begin
    if jsonb_typeof(limites) is distinct from 'object' or not limites ? '1' then
        raise exception 'Informe pelo menos o limite de PA da mão no nível 1.';
    end if;
    for regra in select * from jsonb_each(limites) loop
        if regra.key !~ '^[1-9][0-9]{0,2}$' or jsonb_typeof(regra.value) <> 'number'
            or regra.value::text !~ '^[0-9]{1,4}$' then
            raise exception 'Use níveis entre 1 e 999 e limites inteiros entre 0 e 9.999.';
        end if;
    end loop;
    if intervalo is not null and intervalo not between 1 and 999 then
        raise exception 'Informe um intervalo de 1 a 999 turnos.';
    end if;
    update rpg9.mesas set limites_mao=limites, sorteio_intervalo=intervalo,
        inicio_turnos_cartas=case when inicio_turnos_cartas is not null and sorteio_intervalo is distinct from intervalo
            then turno else inicio_turnos_cartas end
    where sala_id=p_sala;
    for ficha in select id from rpg9.fichas where sala_id=p_sala and tipo='jogador' loop
        perform rpg9.conferir_cartas(p_sala,ficha);
    end loop;
end;
$$;

create function rpg9.modo_preparo(p_sala uuid,p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    usar_turnos boolean := (p_dados->>'usar_turnos')::boolean;
begin
    if usar_turnos is null then raise exception 'Escolha como preparar as cartas.'; end if;
    update rpg9.mesas
    set inicio_turnos_cartas=case when usar_turnos then coalesce(inicio_turnos_cartas,turno) end
    where sala_id=p_sala and turno=(p_dados->>'turno')::integer;
    if not found then raise exception 'O turno já mudou. Confira a contagem atual.'; end if;
    if not usar_turnos then
        update rpg9.vinculos set pronta_turno=0 where sala_id=p_sala and pronta_turno<>0;
    end if;
end;
$$;

create or replace function rpg9.vincular(p_sala public.salas,p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    ficha rpg9.fichas;
    mesa rpg9.mesas;
    carta rpg9.cartas;
    vinculo rpg9.vinculos;
    acao text := coalesce(p_dados->>'movimento',case when (p_dados->>'anexar')::boolean then 'preparar' else 'guardar' end);
    mestre boolean := p_sala.mestre_id=auth.uid();
    por_turno boolean;
    rascunho boolean;
begin
    select * into ficha from rpg9.fichas f where f.sala_id=p_sala.id and f.id=(p_dados->>'ficha_id')::uuid
        and (mestre or f.dono_id=auth.uid());
    if not found then raise exception 'Você não pode editar esta ficha.'; end if;
    select * into carta from rpg9.cartas c where c.sala_id=p_sala.id and c.id=(p_dados->>'carta_id')::uuid and not c.basica;
    if not found then raise exception 'Carta indisponível nesta mesa.'; end if;
    select * into strict mesa from rpg9.mesas where sala_id=p_sala.id;
    rascunho := ficha.tipo='jogador' and not ficha.formacao_confirmada;
    por_turno := mesa.inicio_turnos_cartas is not null and not rascunho and ficha.tipo<>'modelo';
    select * into vinculo from rpg9.vinculos where ficha_id=ficha.id and carta_id=carta.id;
    if exists(select from rpg9.bloqueios_cartas where ficha_id=ficha.id and carta_id=carta.id)
        or (not mestre and not rpg9.ficha_tem_carta(p_sala.id,ficha.id,carta.id)) then
        raise exception 'Esta carta não foi disponibilizada para esta ficha.';
    end if;

    if acao='retirar' and rascunho then
        delete from rpg9.vinculos where ficha_id=ficha.id and carta_id=carta.id;
    elsif acao='receber' then
        insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte)
        values(p_sala.id,ficha.id,carta.id,true) on conflict do nothing;
    elsif acao in ('preparar','guardar') then
        if acao='guardar' and (vinculo.carta_id is null or vinculo.no_monte) then
            raise exception 'A carta já está fora da mão.';
        end if;
        if acao='preparar' and vinculo.no_monte=false then raise exception 'A carta já está na mão.'; end if;
        if por_turno then
            if p_dados ? 'turno' and mesa.turno is distinct from (p_dados->>'turno')::integer then
                raise exception 'O turno mudou. Confira a ficha antes de trocar.';
            end if;
            if ficha.ultima_troca_cartas=mesa.turno then raise exception 'Esta ficha já trocou uma carta neste turno.'; end if;
            if not mestre and p_sala.turno_usuario is not null and p_sala.turno_usuario<>auth.uid() then
                raise exception 'Aguarde a sua vez para trocar uma carta.';
            end if;
        end if;
        insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte,pronta_turno)
        values(p_sala.id,ficha.id,carta.id,acao='guardar',
            case when por_turno and acao='preparar' then mesa.turno+1 else 0 end)
        on conflict(ficha_id,carta_id) do update
        set no_monte=excluded.no_monte,pronta_turno=excluded.pronta_turno;
        if por_turno then update rpg9.fichas set ultima_troca_cartas=mesa.turno where id=ficha.id; end if;
    else
        raise exception 'Escolha um movimento válido para a carta.';
    end if;
    perform rpg9.conferir_cartas(p_sala.id,ficha.id);
    update rpg9.fichas set revisao=revisao+1 where id=ficha.id;
end;
$$;

create function rpg9.sortear_do_monte(p_sala uuid)
returns void language plpgsql set search_path = '' as $$
declare
    mesa rpg9.mesas;
    ficha record;
    carta uuid;
begin
    select * into strict mesa from rpg9.mesas where sala_id=p_sala;
    if mesa.inicio_turnos_cartas is null or mesa.sorteio_intervalo is null
        or (mesa.turno-mesa.inicio_turnos_cartas) % mesa.sorteio_intervalo<>0 then return; end if;
    for ficha in select f.id,case when f.tipo='jogador'
            then rpg9.limite_mao(p_sala,f.nivel)-rpg9.custo_cartas(p_sala,f.id,true) end as espaco
        from rpg9.fichas f where f.sala_id=p_sala and (f.tipo='npc' or f.tipo='jogador' and f.formacao_confirmada)
            and f.ultima_troca_cartas is distinct from mesa.turno-1
    loop
        select c.id into carta
        from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
        where v.sala_id=p_sala and v.ficha_id=ficha.id and v.no_monte and not c.basica
            and (ficha.espaco is null or coalesce(c.pa,0)<=ficha.espaco)
        order by random() limit 1;
        if found then
            update rpg9.vinculos set no_monte=false,pronta_turno=mesa.turno where ficha_id=ficha.id and carta_id=carta;
            update rpg9.fichas set ultima_troca_cartas=mesa.turno-1,revisao=revisao+1 where id=ficha.id;
        end if;
    end loop;
end;
$$;

create or replace function rpg9.definir_acesso_carta(p_sala uuid,p_carta uuid,p_acessos jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    item jsonb;
    ficha uuid;
    estado text;
    sala public.salas;
begin
    if jsonb_typeof(p_acessos) is distinct from 'array' then raise exception 'Selecione o acesso por ficha.'; end if;
    for item in select value from jsonb_array_elements(p_acessos) loop
        ficha := (item->>'ficha')::uuid;
        estado := item->>'estado';
        if estado is null or estado not in ('automatico','bloqueada','disponivel','equipada') or not exists (
            select from rpg9.fichas where sala_id=p_sala and id=ficha and tipo in ('jogador','npc')
        ) then raise exception 'Escolha uma ficha desta campanha e um acesso válido.'; end if;
        if estado in ('bloqueada','automatico') then
            delete from rpg9.destinos_carta where sala_id=p_sala and carta_id=p_carta and ficha_id=ficha;
        else
            insert into rpg9.destinos_carta values(p_sala,p_carta,ficha) on conflict do nothing;
        end if;
        if estado='bloqueada' then
            insert into rpg9.bloqueios_cartas values(p_sala,ficha,p_carta) on conflict do nothing;
            delete from rpg9.vinculos where sala_id=p_sala and ficha_id=ficha and carta_id=p_carta;
        else
            delete from rpg9.bloqueios_cartas where sala_id=p_sala and ficha_id=ficha and carta_id=p_carta;
        end if;
        if estado='equipada' and not exists(
            select from rpg9.vinculos where sala_id=p_sala and ficha_id=ficha and carta_id=p_carta and not no_monte
        ) then
            select * into strict sala from public.salas where id=p_sala;
            perform rpg9.vincular(sala,jsonb_build_object('ficha_id',ficha,'carta_id',p_carta,'movimento','preparar'));
        end if;
        update rpg9.fichas set revisao=revisao+1 where sala_id=p_sala and id=ficha;
    end loop;
end;
$$;

revoke all on function rpg9.limite_mao(uuid,integer),rpg9.custo_cartas(uuid,uuid,boolean),
    rpg9.conferir_cartas(uuid,uuid),rpg9.configurar_mao(uuid,jsonb),rpg9.modo_preparo(uuid,jsonb),
    rpg9.sortear_do_monte(uuid) from public,anon,authenticated;

create or replace function rpg9.entregar(p_sala uuid,p_carta uuid,p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    acessos jsonb;
begin
    select coalesce(jsonb_agg(jsonb_build_object('ficha',item.ficha,'estado',item.estado)),'[]')
    into acessos from (
        select distinct a.value as ficha,'equipada' as estado
        from jsonb_array_elements_text(p_dados->'fichas_adicionar') a
        where not exists(select from jsonb_array_elements_text(p_dados->'fichas_remover') r where r.value=a.value)
        union all
        select distinct value,'bloqueada' from jsonb_array_elements_text(p_dados->'fichas_remover')
    ) item;
    perform rpg9.definir_acesso_carta(p_sala,p_carta,acessos);
end;
$$;

create or replace function rpg9.cartas_da_ficha(p_sala uuid, p_ficha uuid, p_mestre boolean)
returns jsonb language sql stable set search_path = '' as $$
    select coalesce(jsonb_agg(c.id order by lower(c.nome)), '[]'::jsonb)
    from rpg9.vinculos v join rpg9.cartas c on c.sala_id = v.sala_id and c.id = v.carta_id
    where v.sala_id = p_sala and v.ficha_id = p_ficha and not c.basica
        and not v.no_monte and v.pronta_turno <= (select turno from rpg9.mesas where sala_id=v.sala_id)
      and (p_mestre or rpg9.ficha_tem_carta(p_sala,p_ficha,c.id));
$$;

create or replace function rpg9.pa_de_protecao(p_sala uuid, p_ficha uuid)
returns bigint language sql stable set search_path = '' as $$
    select coalesce(sum(c.pa), 0)
    from rpg9.vinculos v
    join rpg9.cartas c on c.sala_id = v.sala_id and c.id = v.carta_id
    where v.sala_id = p_sala and v.ficha_id = p_ficha
        and c.tipo = 'Proteção'
        and not v.no_monte and v.pronta_turno <= (select turno from rpg9.mesas where sala_id=v.sala_id);
$$;

create or replace function rpg9.estado(p_sala uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_mesa rpg9.mesas;
begin
    if v_sala.modo <> 'rpg9' then
        return jsonb_build_object('modo', v_sala.modo);
    end if;
    select * into strict v_mesa from rpg9.mesas where sala_id=p_sala;
    return jsonb_build_object(
        'modo', 'rpg9', 'administrador', rpg9.eh_administrador(), 'mestre', v_mestre, 'eu', auth.uid(), 'turno', v_mesa.turno,
        'cena_acoes', v_mesa.cena_acoes, 'vez', v_sala.turno_usuario, 'dado_modo', v_sala.dado_modo,
        'dado_livre', v_mestre or v_sala.dado_modo = 'livre' or (
            v_sala.dado_modo = 'individual' and exists (
                select 1 from public.participantes p
                where p.sala_id = p_sala and p.usuario_id = auth.uid() and p.dado_autorizado
            )
        ),
        'categorias_cartas', coalesce((
            select jsonb_agg(jsonb_build_object('id',c.id,'nome',c.nome) order by lower(c.nome),c.id)
            from rpg9.categorias_cartas c where c.sala_id=p_sala
        ), '[]'::jsonb),
        'pontos_iniciais', v_mesa.pontos_iniciais, 'pa_cartas_iniciais', v_mesa.pa_cartas_iniciais,
        'limites_mao',v_mesa.limites_mao, 'trocas_por_turno',v_mesa.inicio_turnos_cartas is not null,
        'sorteio_intervalo',v_mesa.sorteio_intervalo,
        'campanha', v_sala.nome, 'sessao_ativa_id', v_mesa.sessao_ativa_id,
        'sessoes', coalesce((
            select jsonb_agg(jsonb_build_object('id', id, 'titulo', titulo) order by created_at desc, id)
            from rpg9.sessoes where sala_id = p_sala
        ), '[]'::jsonb),
        'tarefas', case when v_mestre then coalesce((
            select jsonb_agg(to_jsonb(t) - 'sala_id' order by lower(t.titulo), t.id)
            from rpg9.tarefas t where t.sala_id = p_sala
        ), '[]'::jsonb) else '[]'::jsonb end,
        'jogadores', coalesce((
            select jsonb_agg(jsonb_build_object('id', p.usuario_id, 'nome', p.nome, 'mestre', p.usuario_id = v_sala.mestre_id) order by lower(p.nome))
            from public.participantes p where p.sala_id = p_sala
        ), '[]'::jsonb),
        'fichas', coalesce((
            select jsonb_agg((to_jsonb(f) - 'sala_id') || jsonb_build_object(
                'cartas', rpg9.cartas_da_ficha(p_sala, f.id, v_mestre),
                'mao',coalesce((select jsonb_agg(v.carta_id order by v.carta_id)
                    from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
                    where v.sala_id=p_sala and v.ficha_id=f.id and not v.no_monte and not c.basica),'[]'::jsonb),
                'monte',coalesce((select jsonb_agg(v.carta_id order by v.carta_id)
                    from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
                    where v.sala_id=p_sala and v.ficha_id=f.id and v.no_monte and not c.basica),'[]'::jsonb),
                'limite_mao',case when f.tipo='jogador' then rpg9.limite_mao(p_sala,f.nivel) end,
                'custo_mao',rpg9.custo_cartas(p_sala,f.id,true),
                'pa_reservado', case when f.tipo <> 'modelo' then rpg9.pa_de_protecao(p_sala, f.id) else 0 end,
                'acoes_basicas', coalesce((select jsonb_agg(c.id order by lower(c.nome))
                    from rpg9.cartas c where c.sala_id = p_sala and c.basica and f.tipo <> 'modelo'
                        and rpg9.pode_usar_basica(p_sala, f.id, c.id)), '[]'::jsonb),
                'cartas_disponiveis',coalesce((select jsonb_agg(c.id order by c.id)
                   from rpg9.cartas c where c.sala_id=p_sala and not c.basica
                    and (exists(select from rpg9.destinos_carta d
                        where d.sala_id=p_sala and d.ficha_id=f.id and d.carta_id=c.id)
                        or (c.inicial and f.tipo='jogador' and not f.formacao_confirmada))
                    and not exists(select from rpg9.bloqueios_cartas b where b.ficha_id=f.id and b.carta_id=c.id)),'[]'::jsonb)
            ) order by lower(f.nome))
            from rpg9.fichas f
            where f.sala_id = p_sala and (v_mestre or f.dono_id = auth.uid())
        ), '[]'::jsonb),
        'modelo_ficha',case when not v_mestre and not exists(
            select from rpg9.fichas where sala_id=p_sala and dono_id=auth.uid()
        ) then (
            select (to_jsonb(f)-array['sala_id','notas']) || jsonb_build_object('cartas','[]'::jsonb)
            from rpg9.fichas f where f.sala_id=p_sala and f.tipo='modelo' order by f.id limit 1
        ) end,
        'cartas', coalesce((
            select jsonb_agg(jsonb_build_object('id', c.id, 'codigo', c.codigo, 'nome', c.nome, 'tipo', c.tipo, 'pa', c.pa,
                'basica', c.basica, 'inicial', c.inicial, 'limite_uso', c.limite_uso,
                'categoria_id', coalesce(c.categoria_id, rpg9.categoria_padrao(c.tipo)),
                'max_usos_turno', c.max_usos_turno, 'max_usos_cena', c.max_usos_cena, 'faixas', c.faixas, 'atributo', c.atributo, 'revisao', c.revisao, 'publica', c.publica) order by lower(c.nome))
            from rpg9.cartas c
            where c.sala_id = p_sala and (v_mestre or (not c.basica and rpg9.entregue(p_sala,c.id)) or (c.basica and exists (
            select from rpg9.fichas f where f.sala_id = p_sala and f.dono_id = auth.uid()
                and rpg9.pode_usar_basica(p_sala, f.id, c.id)
        )))
        ), '[]'::jsonb),
        'efeitos', coalesce((
            select jsonb_agg((to_jsonb(e) - 'sala_id') || jsonb_build_object(
                'restam', case when e.fim_manual then 0 else greatest(0, e.duracao - (v_mesa.turno - e.inicio)) end
            ) order by e.created_at desc)
            from (
                select * from rpg9.efeitos where sala_id = p_sala
                order by (not fim_manual and duracao > v_mesa.turno - inicio) desc, created_at desc
                limit 100
            ) e
        ), '[]'::jsonb),
        'testes', coalesce((
            select jsonb_agg((to_jsonb(t) - case when v_mestre then array['sala_id']
                else array['sala_id', 'atributo_npc', 'bonus_npc'] end) || jsonb_build_object(
                'npc', f.nome, 'jogadas', coalesce((
                    select jsonb_agg(to_jsonb(j) - 'teste_id' order by j.lado, j.nome)
                    from rpg9.jogadas j where j.teste_id = t.id and j.etapa = t.etapa
                      and (v_mestre or j.usuario_id = auth.uid() or j.estado = 'rolada')
                ), '[]'::jsonb)
            ) order by (t.situacao = 'aberto') desc, t.created_at desc)
            from (
                select * from rpg9.testes
                where sala_id = p_sala and sessao_id is not distinct from v_mesa.sessao_ativa_id
                  and (v_mestre or auth.uid() = any(jogadores) or auth.uid() = defensor_id)
                order by (situacao = 'aberto') desc, created_at desc
                limit 30
            ) t left join rpg9.fichas f on f.sala_id = p_sala and f.id = t.npc_id
        ), '[]'::jsonb)
    );
end;
$$;

create or replace function rpg9.ler_carta(p_sala uuid, p_carta uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_carta jsonb;
begin
    select (to_jsonb(c) - 'sala_id') || jsonb_build_object('categoria_nome', cat.nome) into v_carta
    from rpg9.cartas c
    left join rpg9.categorias_cartas cat on cat.sala_id=c.sala_id
        and cat.id=coalesce(c.categoria_id,rpg9.categoria_padrao(c.tipo))
    where c.sala_id = p_sala and c.id = p_carta
      and (v_mestre or (not c.basica and rpg9.entregue(p_sala,c.id)) or (c.basica and exists (
            select from rpg9.fichas f where f.sala_id = p_sala and f.dono_id = auth.uid()
                and rpg9.pode_usar_basica(p_sala, f.id, c.id)
        )));
    if not found then
        raise exception 'Esta carta não está disponível para você.';
    end if;
    if v_mestre then
        select v_carta || jsonb_build_object('fichas',coalesce((select jsonb_agg(ficha_id) from rpg9.destinos_carta
            where sala_id=p_sala and carta_id=p_carta),'[]'::jsonb),
            'bloqueios_cartas',coalesce((select jsonb_agg(ficha_id) from rpg9.bloqueios_cartas
                where sala_id=p_sala and carta_id=p_carta),'[]'::jsonb),
            'bloqueios_basicas', coalesce((select jsonb_agg(ficha_id) from rpg9.bloqueios_basicas
                where sala_id=p_sala and carta_id=p_carta),'[]'::jsonb),
            'equipadas',coalesce((select jsonb_agg(ficha_id) from rpg9.vinculos
                where sala_id=p_sala and carta_id=p_carta and not no_monte),'[]'::jsonb),'autor',b.dono_id=auth.uid(),'guardada',b.dados is not null,
            'compartilhada',b.compartilhar) into v_carta from rpg9.banco_cartas b where b.codigo=v_carta->>'codigo';
    else
        v_carta := v_carta - 'disponivel_para';
    end if;
    return v_carta;
end;
$$;

create or replace function rpg9.salvar_carta(p_sala uuid, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_id uuid := (p_dados->>'id')::uuid;
    v_codigo text := lower(trim(p_dados->>'codigo'));
    v_nome text := trim(p_dados->>'nome');
    v_tipo text := p_dados->>'tipo';
    v_texto text := trim(p_dados->>'texto');
    v_pa integer := (p_dados->>'pa')::integer;
    v_faixas integer[];
    v_basica boolean := (p_dados->>'basica')::boolean;
    v_limite text := p_dados->>'limite_uso';
    v_categoria text := nullif(p_dados->>'categoria_id','');
    v_max_turno integer := (p_dados->>'max_usos_turno')::integer;
    v_max_cena integer := (p_dados->>'max_usos_cena')::integer;
    v_bloqueios jsonb := p_dados->'bloqueios_basicas';
    v_atributo text := nullif(p_dados->>'atributo', '');
    v_ficha uuid;
    v_imagem text := p_dados->>'imagem';
begin
    if v_categoria is not null and not exists (
        select from rpg9.categorias_cartas where sala_id=p_sala and id=v_categoria
    ) then raise exception 'Selecione uma categoria desta mesa.'; end if;
    if v_max_turno <= 0 or v_max_cena <= 0 then
        raise exception 'Use um máximo maior que zero ou deixe o campo em branco.';
    end if;
    if v_limite is not null and v_limite not in ('repetir','turno','cena','livre') then
        raise exception 'Escolha um limite de uso válido.';
    end if;
    if jsonb_typeof(p_dados->'faixas') = 'array' then
        v_faixas := array(select value::integer from jsonb_array_elements_text(p_dados->'faixas'));
    end if;
    if v_id is null then
        if v_codigo is not null and v_codigo !~ '^[a-z0-9][a-z0-9_-]{0,39}$' then
            raise exception 'Use de 1 a 40 letras sem acento, números, hífens ou sublinhados no ID.';
        end if;
        v_codigo := coalesce(v_codigo,'c-' || gen_random_uuid()::text);
        insert into rpg9.banco_cartas(codigo,dono_id) values(v_codigo,auth.uid()) on conflict do nothing;
        if not found then raise exception 'Já existe uma carta com o ID %. Use o banco para reutilizá-la.',v_codigo; end if;
        insert into rpg9.cartas (sala_id, codigo, nome, tipo, texto, pa, faixas, atributo, imagem, publica, disponivel_para, basica, limite_uso, max_usos_turno, max_usos_cena, categoria_id)
        values (p_sala, coalesce(v_codigo, 'c-' || gen_random_uuid()::text), v_nome, v_tipo, v_texto, v_pa, v_faixas, v_atributo, v_imagem, false, ARRAY[]::uuid[],
            coalesce(v_basica,false), coalesce(v_limite,case when v_pa=0 then 'turno' else 'repetir' end),
            v_max_turno, v_max_cena, v_categoria)
        on conflict (sala_id,codigo) do nothing returning id, basica into v_id, v_basica;
        if not found then raise exception 'Já existe uma carta com o ID %.', v_codigo; end if;
    else
        update rpg9.cartas
        set nome = v_nome, tipo = v_tipo, texto = v_texto, pa = v_pa, faixas = v_faixas, atributo = v_atributo,
            imagem = case when p_dados ? 'imagem' then v_imagem else imagem end,
            basica = coalesce(v_basica,basica), limite_uso = coalesce(v_limite,limite_uso),
            max_usos_turno = case when p_dados ? 'max_usos_turno' then v_max_turno else max_usos_turno end,
            max_usos_cena = case when p_dados ? 'max_usos_cena' then v_max_cena else max_usos_cena end,
            categoria_id = case when p_dados ? 'categoria_id' then v_categoria else categoria_id end,
            publica = false, disponivel_para = ARRAY[]::uuid[], revisao = revisao + 1
        where sala_id = p_sala and id = v_id and revisao = (p_dados->>'revisao')::integer
        returning basica into v_basica;
        if not found then
            raise exception 'A carta foi atualizada. Reabra a carta antes de salvar.';
        end if;
    end if;
    update rpg9.cartas set
        inicial=not v_basica and coalesce((p_dados->>'inicial')::boolean,inicial),
        subtitulo=case when p_dados ? 'subtitulo' then nullif(trim(p_dados->>'subtitulo'),'') else subtitulo end,
        alvo=case when p_dados ? 'alvo' then nullif(trim(p_dados->>'alvo'),'') else alvo end,
        duracao=case when p_dados ? 'duracao' then nullif(trim(p_dados->>'duracao'),'') else duracao end
    where sala_id=p_sala and id=v_id;
    if v_basica then
        if p_dados ? 'bloqueios_basicas' then
            if jsonb_typeof(v_bloqueios) is distinct from 'array' or exists (
                select from jsonb_array_elements_text(v_bloqueios) item(id)
                where not exists (select from rpg9.fichas f where f.sala_id = p_sala
                    and f.id = item.id::uuid and f.tipo in ('jogador','npc'))
            ) then raise exception 'Selecione fichas desta campanha.'; end if;
            delete from rpg9.bloqueios_basicas where sala_id = p_sala and carta_id = v_id;
            insert into rpg9.bloqueios_basicas(sala_id,carta_id,ficha_id)
            select distinct p_sala, v_id, item.id::uuid from jsonb_array_elements_text(v_bloqueios) item(id);
        end if;
    elsif p_dados ? 'fichas_acesso' then
        perform rpg9.definir_acesso_carta(p_sala,v_id,p_dados->'fichas_acesso');
    else
        perform rpg9.entregar(p_sala,v_id,p_dados);
    end if;
    for v_ficha in select ficha_id from rpg9.vinculos where sala_id=p_sala and carta_id=v_id loop
        perform rpg9.conferir_cartas(p_sala,v_ficha);
    end loop;
    return v_id;
end;
$$;

create or replace function rpg9.salvar_ficha(p_sala public.salas, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_id uuid := (p_dados->>'id')::uuid;
    v_tipo text := coalesce(p_dados->>'tipo', 'jogador');
    v_nivel integer := (p_dados->>'nivel')::integer;
    v_atributos jsonb := '{}';
    v_atuais jsonb := '{}';
    v_forcas jsonb := '{}';
    v_atributo text;
    v_base integer;
    v_atual integer;
    v_forca text;
    v_maximo integer;
    v_limite integer;
    v_pa integer := (p_dados->>'pa')::integer;
    v_pa_turno integer := (p_dados->>'pa_turno')::integer;
    v_nome text := trim(p_dados->>'nome');
    v_codigo text;
    v_vinculos uuid[] := array[]::uuid[];
    v_carta uuid;
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_notas text := coalesce(p_dados->>'notas', '');
    v_itens text;
    v_confirmado boolean;
    v_no_monte boolean;
    v_ficha rpg9.fichas;
    v_pendentes integer := 0;
    v_incremento integer := 0;
    v_antigo integer;
    v_manual integer := v_pa_turno;
    v_evoluir boolean := coalesce((p_dados->>'evoluir')::boolean,false);
begin
    if v_nivel is null or v_nivel not between 1 and 999 then
        raise exception 'Informe um nível entre 1 e 999.';
    end if;
    if v_id is not null then
        select * into v_ficha from rpg9.fichas
        where sala_id=p_sala.id and id=v_id and (v_mestre or dono_id=auth.uid())
            and revisao=(p_dados->>'revisao')::integer;
        if not found then raise exception 'A ficha foi atualizada ou está indisponível. Reabra a ficha antes de salvar.'; end if;
        v_pendentes := v_ficha.pontos_evolucao;
        if not (p_dados ? 'pa_turno') then v_manual := v_ficha.pa_turno_manual; end if;
    end if;
    if v_evoluir and (v_ficha.tipo is distinct from 'jogador' or not v_ficha.formacao_confirmada
        or v_pendentes = 0 or v_nivel is distinct from v_ficha.nivel) then
        raise exception 'Esta ficha não tem pontos de evolução disponíveis.';
    end if;
    if not v_mestre or v_evoluir then
        if v_nivel is distinct from coalesce(v_ficha.nivel,1) then
            raise exception 'Somente o mestre pode aprovar mudanças de nível.';
        end if;
        v_manual := v_ficha.pa_turno_manual;
        v_pa := v_ficha.pa;
    elsif v_ficha.tipo='jogador' and v_ficha.formacao_confirmada then
        v_pendentes := greatest(0,v_pendentes + v_nivel - v_ficha.nivel);
    end if;
    v_itens := case when p_dados ? 'itens_livres' then coalesce(p_dados->>'itens_livres','')
                    else coalesce(v_ficha.itens_livres,'') end;
    v_pa_turno := coalesce(v_manual,2+(v_nivel-1)/3);
    v_pa := coalesce(v_pa, case when v_id is not null
        then greatest(-2147483648::bigint,least(2147483647::bigint,
            v_ficha.pa::bigint + v_pa_turno - v_ficha.pa_turno))::integer else v_pa_turno end);

    foreach v_atributo in array array['F','A','V','I','P','D','E','C','S'] loop
        v_base := (p_dados->'atributos'->>v_atributo)::integer;
        v_atual := (p_dados->'atuais'->>v_atributo)::integer;
        if not coalesce(v_base between -9999 and 9999, true) or
           not coalesce(v_atual between -9999 and 9999, true) then
            raise exception 'Valor de atributo fora do intervalo.';
        end if;
        if v_ficha.tipo='jogador' and v_ficha.formacao_confirmada and (not v_mestre or v_evoluir) then
            v_antigo := (v_ficha.atributos->>v_atributo)::integer;
            if v_base is distinct from v_antigo then
                if not v_evoluir or v_base is null or v_base <= coalesce(v_antigo,0) then
                    raise exception 'Os atributos Base estão travados. Use apenas os novos pontos de evolução.';
                end if;
                v_incremento := v_incremento + v_base - coalesce(v_antigo,0);
            end if;
        end if;
        v_atributos := v_atributos || jsonb_build_object(v_atributo, v_base);
        v_atuais := v_atuais || jsonb_build_object(v_atributo, v_atual);
    end loop;

    if v_evoluir then
        if v_incremento < 1 or v_incremento > v_pendentes then
            raise exception 'Distribua de 1 a % ponto(s) de evolução disponíveis.', v_pendentes;
        end if;
        v_pendentes := v_pendentes - v_incremento;
    end if;

    for v_forca, v_maximo in
        select f, case when count(valor) = 3 then greatest(1, 2 * (sum(valor)::integer + v_nivel)) end
        from (values ('FV', 'F'), ('FV', 'A'), ('FV', 'V'),
                     ('FM', 'I'), ('FM', 'P'), ('FM', 'D'),
                     ('FE', 'E'), ('FE', 'C'), ('FE', 'S')) as grupo(f, a)
        cross join lateral (select (v_atributos->>a)::integer as valor) x
        group by f
    loop
        v_limite := case when not v_mestre or v_evoluir then (v_ficha.forcas->v_forca->>'limite')::integer
                         else (p_dados->'forcas'->v_forca->>'limite')::integer end;
        v_maximo := coalesce(v_limite, v_maximo);
        if v_maximo < 1 then
            raise exception 'Uma Força existente tem máximo de pelo menos 1.';
        end if;
        v_atual := coalesce((p_dados->'forcas'->v_forca->>'atual')::integer, v_maximo);
        v_forcas := v_forcas || jsonb_build_object(v_forca,
            jsonb_build_object('maximo', v_maximo, 'atual', v_atual, 'limite', v_limite));
    end loop;

    if v_id is null then
        if v_tipo not in ('jogador', 'npc') or (v_tipo = 'npc' and p_sala.mestre_id <> auth.uid()) then
            raise exception 'Somente o mestre pode cadastrar NPCs.';
        end if;
        insert into rpg9.fichas (sala_id, dono_id, tipo, nome, nivel, atributos, atuais, forcas,
            pa, pa_turno, notas, itens_livres, pa_turno_manual, formacao_confirmada)
        values (p_sala.id, case when v_tipo = 'jogador' then auth.uid() end,
            v_tipo, v_nome, v_nivel, v_atributos, v_atuais, v_forcas, v_pa, v_pa_turno, v_notas, v_itens, v_manual, v_tipo <> 'jogador')
        on conflict (sala_id, dono_id) do nothing
        returning id into v_id;
        if not found then
            raise exception 'Você já tem uma ficha nesta sala. Abra a ficha existente para editá-la.';
        end if;
    else
        update rpg9.fichas
        set nome = v_nome, nivel = v_nivel, atributos = v_atributos, atuais = v_atuais, forcas = v_forcas,
            pa = v_pa, pa_turno = v_pa_turno, notas = v_notas, itens_livres=v_itens,
            pa_turno_manual=v_manual, pontos_evolucao=v_pendentes, revisao = revisao + 1
        where sala_id = p_sala.id and id = v_id and revisao = (p_dados->>'revisao')::integer
          and (p_sala.mestre_id = auth.uid() or dono_id = auth.uid());
        if not found then
            raise exception 'A ficha foi atualizada ou está indisponível. Reabra a ficha antes de salvar.';
        end if;
    end if;
    select tipo,formacao_confirmada into v_tipo,v_confirmado from rpg9.fichas where id=v_id;
    if p_dados ? 'codigos_cartas' then
        v_no_monte := (v_tipo='jogador' and v_confirmado)
            or (v_tipo='npc' and exists(select from rpg9.mesas where sala_id=p_sala.id and inicio_turnos_cartas is not null));
        if jsonb_typeof(p_dados->'codigos_cartas') is distinct from 'array' then
            raise exception 'Lista de IDs inválida.';
        end if;
        if jsonb_array_length(p_dados->'codigos_cartas') > 100 then
            raise exception 'A ficha aceita até 100 IDs de cartas.';
        end if;
        for v_codigo in select lower(trim(value)) from jsonb_array_elements_text(p_dados->'codigos_cartas') loop
            select c.id into v_carta from rpg9.cartas c where c.sala_id = p_sala.id and c.codigo = v_codigo and not c.basica
              and not exists(select from rpg9.bloqueios_cartas where ficha_id=v_id and carta_id=c.id)
              and (v_mestre or rpg9.ficha_tem_carta(p_sala.id,v_id,c.id));
            if not found then raise exception 'Carta % inexistente ou indisponível nesta sala.', v_codigo; end if;
            if v_carta = any(v_vinculos) then raise exception 'ID repetido na ficha: %.', v_codigo; end if;
            v_vinculos := array_append(v_vinculos, v_carta);
        end loop;
        if not v_no_monte then
            delete from rpg9.vinculos v using rpg9.cartas c
        where v.ficha_id = v_id and v.sala_id = p_sala.id and c.id = v.carta_id
          and not (c.id = any(v_vinculos)) and (v_mestre or rpg9.ficha_tem_carta(p_sala.id,v_id,c.id));
        end if;
        if v_mestre then
            insert into rpg9.destinos_carta (sala_id,ficha_id,carta_id)
            select p_sala.id,v_id,id from unnest(v_vinculos) id
            where exists(select from rpg9.fichas where sala_id=p_sala.id and id=v_id and tipo in ('jogador','npc'))
            on conflict do nothing;
        end if;
        insert into rpg9.vinculos (sala_id, ficha_id, carta_id, no_monte)
        select p_sala.id, v_id, id, v_no_monte from unnest(v_vinculos) id on conflict do nothing;
    end if;
    perform rpg9.conferir_cartas(p_sala.id,v_id);
    return v_id;
end;
$$;

create or replace function rpg9.rolar_teste(p_sala public.salas, p_acao text, p_dados jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_teste rpg9.testes := rpg9.teste_aberto(p_sala.id, p_dados);
    v_lado text := rpg9.papel_no_teste(v_teste);
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_dado integer := floor(random() * 10)::integer + 1;
    v_jogada rpg9.jogadas;
    v_nome_npc text;
    v_carta_id uuid := (p_dados->>'carta_id')::uuid;
    v_habilidade text;
begin
    if p_acao = 'rolar_npc' then
        if not v_mestre or v_teste.npc_id is null then
            raise exception 'Somente o mestre pode rolar a defesa do NPC.';
        end if;
        select nome into strict v_nome_npc from rpg9.fichas where id = v_teste.npc_id;
        if v_carta_id is not null then
            select c.nome into v_habilidade
            from rpg9.vinculos v join rpg9.cartas c on c.sala_id = v.sala_id and c.id = v.carta_id
            where v.sala_id = p_sala.id and v.ficha_id = v_teste.npc_id and v.carta_id = v_carta_id
        and not v.no_monte and v.pronta_turno <= (select turno from rpg9.mesas where sala_id=v.sala_id);
            if not found then
                raise exception 'Escolha uma carta anexada ao NPC.';
            end if;
        end if;
        insert into rpg9.jogadas (teste_id, etapa, usuario_id, lado, nome, atributo, bonus, descricao, estado, dado)
        values (v_teste.id, v_teste.etapa, auth.uid(), 'passivo', v_nome_npc, p_dados->>'atributo',
            (p_dados->>'bonus')::integer, coalesce(v_habilidade, ''), 'rolada', v_dado)
        on conflict (teste_id, etapa, usuario_id, lado) do nothing
        returning * into v_jogada;
    else
        if v_lado = 'ativo' and not v_mestre and p_sala.turno_usuario is not null
           and p_sala.turno_usuario <> auth.uid() then
            raise exception 'Aguarde o mestre liberar a sua vez.';
        end if;
        update rpg9.jogadas set estado = 'rolada', dado = v_dado
        where teste_id = v_teste.id and etapa = v_teste.etapa and usuario_id = auth.uid()
          and lado = v_lado and estado = 'liberada'
        returning * into v_jogada;
    end if;
    if v_jogada.id is null then
        raise exception 'A jogada precisa ser liberada e pode ser rolada uma vez por etapa.';
    end if;
    return rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s (%s)%s · etapa %s · 1d10 → %s%s = %s',
        v_teste.titulo, v_jogada.nome, v_jogada.atributo,
        coalesce(' · ' || v_habilidade, ''), v_teste.etapa,
        v_dado, rpg9.notacao_bonus(v_jogada.bonus), v_dado + v_jogada.bonus));
end;
$$;

create or replace function rpg9.usar_cartas(p_sala public.salas, p_dados jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_ficha rpg9.fichas;
    v_mesa rpg9.mesas;
    v_carta rpg9.cartas;
    v_acao jsonb;
    v_categoria text;
    v_usos_categoria bigint;
    v_categorias_turno jsonb;
    v_custo bigint := 0;
    v_reservado bigint;
    v_disponivel bigint;
    v_custo_carta bigint;
    v_usos integer;
    v_usos_cena integer;
    v_usos_por_carta jsonb;
    v_usos_na_cena jsonb;
    v_linhas text[] := '{}';
    v_linha text;
    v_resumo text;
    v_dado integer;
    v_base integer;
    v_atributo integer;
    v_bonus integer;
begin
    if not v_mestre and (p_sala.dado_modo = 'bloqueado' or
        (p_sala.dado_modo = 'individual' and not exists (
            select 1 from public.participantes where sala_id = p_sala.id
                and usuario_id = auth.uid() and dado_autorizado
        )) or (p_sala.turno_usuario is not null and p_sala.turno_usuario <> auth.uid())) then
        raise exception 'Aguarde o mestre liberar a ação para você.';
    end if;
    select * into strict v_mesa from rpg9.mesas where sala_id = p_sala.id;
    if v_mesa.turno is distinct from (p_dados->>'turno')::integer
        or v_mesa.sessao_ativa_id is distinct from (p_dados->>'sessao_id')::uuid then
        raise exception 'O turno ou a sessão mudou. Abra o seletor novamente.';
    end if;
    if p_dados ? 'cena_acoes' and v_mesa.cena_acoes is distinct from (p_dados->>'cena_acoes')::integer then
        raise exception 'O mestre iniciou outra cena. Abra o seletor novamente.';
    end if;
    select * into v_ficha from rpg9.fichas
    where sala_id = p_sala.id and id = (p_dados->>'ficha_id')::uuid and tipo <> 'modelo'
        and (v_mestre or dono_id = auth.uid());
    if not found then
        raise exception 'Ficha indisponível para esta ação.';
    end if;
    if v_ficha.revisao is distinct from (p_dados->>'revisao')::integer then
        raise exception 'A ficha mudou. Confira o saldo de PA antes de enviar novamente.';
    end if;
    if jsonb_typeof(p_dados->'acoes') is distinct from 'array' then
        raise exception 'Selecione as cartas que quer usar.';
    end if;
    if jsonb_array_length(p_dados->'acoes') not between 1 and 100 then
        raise exception 'Selecione de 1 a 100 ações.';
    end if;

    v_reservado := rpg9.pa_de_protecao(p_sala.id, v_ficha.id);
    v_disponivel := greatest(0, v_ficha.pa - v_reservado);
    v_usos_por_carta := v_ficha.usos_cartas_turno;
    v_usos_na_cena := v_ficha.usos_cartas_cena;
    v_categorias_turno := v_ficha.usos_categorias_turno;
    for v_acao in select a.value from jsonb_array_elements(p_dados->'acoes') with ordinality a order by a.ordinality loop
        select c.* into v_carta from rpg9.cartas c
        where c.sala_id = p_sala.id and c.id = (v_acao->>'id')::uuid and (
            (c.basica and rpg9.pode_usar_basica(p_sala.id, v_ficha.id, c.id))
            or (not c.basica and exists (select from rpg9.vinculos v where v.sala_id = c.sala_id
                and v.carta_id = c.id and v.ficha_id = v_ficha.id
                and not v.no_monte and v.pronta_turno <= (select turno from rpg9.mesas where sala_id=v.sala_id))
                and (v_mestre or rpg9.ficha_tem_carta(p_sala.id, v_ficha.id, c.id)))
        );
        if not found or v_carta.pa is null then
            raise exception 'Selecione ações disponíveis com custo em PA definido.';
        end if;
        if v_carta.revisao is distinct from (v_acao->>'revisao')::integer then
            raise exception 'Uma carta selecionada mudou. Abra o seletor novamente.';
        end if;
        if v_carta.tipo = 'Proteção' and v_carta.pa > 0 then
            raise exception '% já está equipada e reserva % PA por turno.', v_carta.nome, v_carta.pa;
        end if;
        v_usos := coalesce((v_usos_por_carta->>v_carta.id::text)::integer, 0);
        if v_carta.limite_uso = 'turno' and v_usos > 0 then
            raise exception '% já foi usada neste turno.', v_carta.nome;
        end if;
        -- Cenas abertas antes desta migração guardavam apenas se a carta havia sido usada.
        v_usos_cena := coalesce(
            nullif(v_usos_na_cena->>v_carta.id::text, 'true')::integer,
            case when v_usos_na_cena ? v_carta.id::text then greatest(1, v_usos) else 0 end
        );
        if v_carta.limite_uso = 'cena' and v_usos_cena > 0 then
            raise exception '% já foi usada nesta cena.', v_carta.nome;
        end if;
        if v_usos >= v_carta.max_usos_turno then
            raise exception '% atingiu o limite de % usos neste turno.', v_carta.nome, v_carta.max_usos_turno;
        end if;
        if v_usos_cena >= v_carta.max_usos_cena then
            raise exception '% atingiu o limite de % usos nesta cena.', v_carta.nome, v_carta.max_usos_cena;
        end if;
        v_categoria := coalesce(v_carta.categoria_id, rpg9.categoria_padrao(v_carta.tipo));
        v_usos_categoria := coalesce((v_categorias_turno->>v_categoria)::bigint, 0);
        v_custo_carta := v_carta.pa;
        if v_carta.limite_uso <> 'livre' and v_usos_categoria > 0 then
            -- O menor custo inicial para calcular a repetição é 1 PA.
            v_custo_carta := greatest(1, v_carta.pa)::bigint * (1::bigint << least(v_usos_categoria, 31)::integer);
        end if;
        v_custo := v_custo + v_custo_carta;
        if v_custo > v_disponivel then
            raise exception 'PA insuficiente para as ações selecionadas. % custa % PA no %º uso deste turno.',
                v_carta.nome, v_custo_carta, v_usos + 1;
        end if;
        v_categorias_turno := v_categorias_turno || jsonb_build_object(v_categoria, v_usos_categoria + 1);
        v_usos_por_carta := jsonb_set(v_usos_por_carta, array[v_carta.id::text], to_jsonb(v_usos + 1));
        v_usos_na_cena := v_usos_na_cena || jsonb_build_object(v_carta.id::text, v_usos_cena + 1);

        v_resumo := regexp_replace(trim(v_carta.texto), '[[:space:]]+', ' ', 'g');
        if char_length(v_resumo) > 160 then
            v_resumo := left(v_resumo, 157) || '…';
        end if;
        v_linha := format('• %s (%s PA%s) · %s', v_carta.nome, v_custo_carta,
            case when v_usos > 0 then format(' · %sº uso', v_usos + 1) else '' end, v_resumo);
        if coalesce((v_acao->>'rolar')::boolean, false) then
            v_bonus := coalesce((v_acao->>'bonus')::integer, 0);
            if v_carta.faixas is null or v_bonus not between -9999 and 9999 then
                raise exception 'Rolagem ou ajuste inválido para esta carta.';
            end if;
            v_dado := floor(random() * 10)::integer + 1;
            v_base := v_carta.faixas[case when v_dado <= 3 then 1 when v_dado <= 7 then 2 else 3 end];
            v_atributo := coalesce((v_ficha.atuais->>v_carta.atributo)::integer,
                (v_ficha.atributos->>v_carta.atributo)::integer, 0);
            v_linha := v_linha || format(' · d10: %s · %s: %s%s%s = %s',
                v_dado, case when v_carta.tipo = 'Arma' then 'Dano' else 'Potência' end, v_base,
                case when v_carta.atributo is null then '' else
                    format(' %s (%s atual)', ltrim(rpg9.notacao_bonus(v_atributo)), v_carta.atributo) end,
                case when v_bonus = 0 then '' else ' ' || ltrim(rpg9.notacao_bonus(v_bonus)) || ' (ajuste)' end,
                v_base::bigint + v_atributo + v_bonus);
        end if;
        v_linhas := array_append(v_linhas, v_linha);
    end loop;

    update rpg9.fichas
    set pa = pa - v_custo, usos_cartas_turno = v_usos_por_carta, usos_cartas_cena = v_usos_na_cena,
        usos_categorias_turno = v_categorias_turno, revisao = revisao + 1
    where sala_id = p_sala.id and id = v_ficha.id;
    return rpg9.publicar_dado(p_sala.id, format(
        E'%s · Turno %s\n%s\nNesta ação: %s PA · Restam %s/%s PA%s',
        v_ficha.nome, v_mesa.turno, array_to_string(v_linhas, E'\n'),
        v_custo, v_disponivel - v_custo, v_ficha.pa_turno,
        case when v_reservado > 0 then format(' · Proteções: %s PA reservados', v_reservado) else '' end));
end;
$$;

create or replace function rpg9.rolar_avulso(p_sala public.salas, p_dados jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_dado integer := floor(random() * 10)::integer + 1;
    v_bonus integer := coalesce((p_dados->>'bonus')::integer, 0);
    v_ficha uuid := (p_dados->>'ficha_id')::uuid;
    v_carta_id uuid := (p_dados->>'carta_id')::uuid;
    v_carta rpg9.cartas;
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_faixa integer;
    v_texto text;
begin
    if not v_mestre and (p_sala.dado_modo = 'bloqueado' or
        (p_sala.dado_modo = 'individual' and not exists (
            select 1 from public.participantes where sala_id = p_sala.id
            and usuario_id = auth.uid() and dado_autorizado
        )) or (p_sala.turno_usuario is not null and p_sala.turno_usuario <> auth.uid())
    ) then
        raise exception 'Aguarde o mestre liberar o d10 para você.';
    end if;
    if v_carta_id is not null then
        select c.* into v_carta
        from rpg9.cartas c join rpg9.vinculos v on v.sala_id = c.sala_id and v.carta_id = c.id
        join rpg9.fichas f on f.sala_id = v.sala_id and f.id = v.ficha_id
        where c.sala_id = p_sala.id and c.id = v_carta_id and f.id = v_ficha
          and (v_mestre or f.dono_id = auth.uid())
        and not v.no_monte and v.pronta_turno <= (select turno from rpg9.mesas where sala_id=v.sala_id)
          and (v_mestre or rpg9.ficha_tem_carta(p_sala.id,v_ficha,c.id)) and c.faixas is not null;
        if not found then
            raise exception 'Selecione uma carta pronta na mão com faixas de dano.';
        end if;
        v_faixa := case when v_dado <= 3 then 1 when v_dado <= 7 then 2 else 3 end;
        v_texto := format('🎲 %s · 1d10 → %s / %s%s', v_carta.nome, v_dado, v_carta.faixas[v_faixa],
            case when v_carta.atributo is not null then ' + ' || v_carta.atributo else '' end);
    else
        if v_bonus not between -9999 and 9999 then
            raise exception 'Bônus fora do intervalo.';
        end if;
        v_texto := format('🎲 1d10 → %s%s = %s', v_dado, rpg9.notacao_bonus(v_bonus), v_dado + v_bonus);
    end if;
    return rpg9.publicar_dado(p_sala.id, v_texto);
end;
$$;

create or replace function rpg9.operar(p_sala uuid, p_acao text, p_dados jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala, true);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_id uuid;
    v_evento jsonb;
begin
    if v_sala.modo <> 'rpg9' or jsonb_typeof(p_dados) is distinct from 'object' then
        raise exception 'Operação indisponível nesta sala.';
    end if;
    if not v_mestre and p_acao in ('carta', 'vez', 'avancar', 'efeito', 'encerrar_efeito',
        'criar_teste', 'liberar', 'rolar_npc', 'fechar_etapa',
        'criar_sessao', 'ativar_sessao', 'preparar_tarefa', 'nova_cena_acoes', 'categoria', 'regras_formacao', 'regras_mao', 'modo_preparo') then
        raise exception 'Esta ação é reservada ao mestre.';
    end if;
    if p_acao in ('criar_teste', 'rolar') and (p_dados ? 'sessao_id')
        and (p_dados->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(p_sala) then
        raise exception 'O mestre mudou a sessão. Abra o formulário novamente.';
    end if;
    if p_acao in ('usar_cartas','rolar') and exists (
        select from rpg9.fichas where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid
            and tipo='jogador' and not formacao_confirmada and (v_mestre or dono_id=auth.uid())
    ) then raise exception 'Confirme a formação antes de usar a ficha em jogadas.'; end if;
    case p_acao
        when 'regras_mao' then perform rpg9.configurar_mao(p_sala,p_dados);
        when 'modo_preparo' then perform rpg9.modo_preparo(p_sala,p_dados);
        when 'regras_formacao' then perform rpg9.configurar_formacao(p_sala,p_dados);
        when 'confirmar_formacao' then perform rpg9.confirmar_formacao(v_sala,p_dados);
        when 'ficha' then v_id := rpg9.salvar_ficha(v_sala, p_dados);
        when 'categoria' then perform rpg9.salvar_categoria(p_sala, p_dados);
        when 'carta' then v_id := rpg9.salvar_carta(p_sala, p_dados);
        when 'vinculo' then perform rpg9.vincular(v_sala, p_dados);
        when 'vez' then perform rpg9.controlar_turno(p_sala, p_acao, p_dados);
        when 'avancar' then
            perform rpg9.controlar_turno(p_sala, p_acao, p_dados);
            perform rpg9.sortear_do_monte(p_sala);
            update rpg9.fichas
            set pa = pa_turno, usos_cartas_turno = '{}'::jsonb, usos_categorias_turno = '{}'::jsonb, revisao = revisao + 1
            where sala_id = p_sala and tipo <> 'modelo'
                and (pa <> pa_turno or usos_cartas_turno <> '{}'::jsonb or usos_categorias_turno <> '{}'::jsonb);
        when 'nova_cena_acoes' then
            update rpg9.mesas set cena_acoes = cena_acoes + 1,
                inicio_turnos_cartas=case when inicio_turnos_cartas is not null then turno end
            where sala_id = p_sala and cena_acoes = (p_dados->>'cena_acoes')::integer;
            if not found then raise exception 'O mestre já iniciou outra cena.'; end if;
            update rpg9.fichas set usos_cartas_cena = '{}'::jsonb, revisao = revisao + 1
            where sala_id = p_sala and usos_cartas_cena <> '{}'::jsonb;
        when 'efeito', 'encerrar_efeito' then perform rpg9.controlar_efeito(p_sala, p_acao, p_dados);
        when 'criar_sessao', 'ativar_sessao' then v_id := rpg9.ativar_sessao(p_sala, p_acao, p_dados);
        when 'preparar_tarefa' then v_id := rpg9.preparar_tarefa(p_sala, p_dados);
        when 'criar_teste' then v_id := rpg9.criar_teste(p_sala, p_dados);
        when 'propor' then perform rpg9.propor_jogada(p_sala, p_dados);
        when 'liberar' then perform rpg9.liberar_jogada(p_sala, p_dados);
        when 'rolar_teste', 'rolar_npc' then v_evento := rpg9.rolar_teste(v_sala, p_acao, p_dados);
        when 'fechar_etapa' then perform rpg9.fechar_etapa(p_sala, p_dados);
        when 'usar_cartas' then v_evento := rpg9.usar_cartas(v_sala, p_dados);
        when 'rolar' then return jsonb_build_object('evento', rpg9.rolar_avulso(v_sala, p_dados));
        else raise exception 'Operação RPG 9 desconhecida.';
    end case;
    perform realtime.send('{}'::jsonb, 'rpg9_alterado', 'mesa-' || p_sala::text, true);
    return jsonb_build_object('id', v_id, 'evento', v_evento);
end;
$$;

create or replace function rpg9.banco(p_sala uuid,p_acao text,p_dados jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    s public.salas := rpg9.acesso(p_sala,p_acao<>'listar');
    c rpg9.cartas;
    b rpg9.banco_cartas;
    linhas jsonb;
    v_categoria text;
    v_nome_categoria text;
    pagina integer := greatest(0,coalesce((p_dados->>'pagina')::integer,0));
begin
    if s.modo<>'rpg9' or s.mestre_id<>auth.uid() then raise exception 'O banco de cartas é reservado ao mestre da mesa RPG 9.'; end if;
    if p_acao='listar' then
        select coalesce(jsonb_agg(to_jsonb(p)),'[]'::jsonb) into linhas from (
            select modelo.codigo,modelo.dados->>'nome' nome,modelo.dados->>'tipo' tipo,modelo.dono_id=auth.uid() minha,modelo.compartilhar,
                exists(select from rpg9.cartas local where local.sala_id=p_sala and local.codigo=modelo.codigo) na_sala
            from rpg9.banco_cartas modelo where modelo.dados is not null and (modelo.dono_id=auth.uid() or modelo.compartilhar)
                and (p_dados->>'busca' is null or strpos(lower(modelo.codigo || ' ' || (modelo.dados->>'nome')), left(lower(p_dados->>'busca'),80))>0)
            order by lower(modelo.dados->>'nome'),modelo.codigo limit 31 offset (pagina::bigint*30)
        ) p;
        return linhas;
    elsif p_acao='guardar' then
        select * into strict c from rpg9.cartas where sala_id=p_sala and id=(p_dados->>'id')::uuid;
        update rpg9.banco_cartas set dados=jsonb_build_object('nome',c.nome,'tipo',c.tipo,'texto',c.texto,'pa',c.pa,
                'faixas',c.faixas,'atributo',c.atributo,'imagem',c.imagem,'subtitulo',c.subtitulo,'alvo',c.alvo,'duracao',c.duracao,'basica',c.basica,'limite_uso',c.limite_uso,
                'max_usos_turno',c.max_usos_turno,'max_usos_cena',c.max_usos_cena, 'categoria_id',c.categoria_id,
                'categoria_nome',(select cat.nome from rpg9.categorias_cartas cat
                    where cat.sala_id=p_sala and cat.id=c.categoria_id)), compartilhar=coalesce((p_dados->>'compartilhar')::boolean,false)
        where codigo=c.codigo and dono_id=auth.uid();
        if not found then raise exception 'Somente o autor pode atualizar este modelo.'; end if;
    elsif p_acao='retirar' then
        update rpg9.banco_cartas set dados=null,compartilhar=false
            where codigo=p_dados->>'codigo' and dono_id=auth.uid();
        if not found then raise exception 'Somente o autor pode retirar este modelo do banco.'; end if;
        delete from rpg9.banco_cartas modelo where modelo.codigo=p_dados->>'codigo' and modelo.dados is null
            and not exists(select from rpg9.cartas existente where existente.codigo=modelo.codigo);
    elsif p_acao='usar' then
        select * into b from rpg9.banco_cartas where codigo=p_dados->>'codigo' and dados is not null and (dono_id=auth.uid() or compartilhar);
        if not found then raise exception 'Modelo indisponível.'; end if;
        if not exists (select from rpg9.cartas where sala_id=p_sala and codigo=b.codigo) then
            v_categoria := b.dados->>'categoria_id';
            v_nome_categoria := b.dados->>'categoria_nome';
            if v_categoria is not null and v_nome_categoria is not null and not exists (
                select from rpg9.categorias_cartas where sala_id=p_sala and id=v_categoria
            ) then
                select id into v_categoria from rpg9.categorias_cartas
                where sala_id=p_sala and lower(nome)=lower(v_nome_categoria);
                if not found then
                    insert into rpg9.categorias_cartas (sala_id,id,nome)
                    values (p_sala,b.dados->>'categoria_id',v_nome_categoria) returning id into v_categoria;
                end if;
            end if;
        end if;
        insert into rpg9.cartas(sala_id,codigo,nome,tipo,texto,pa,faixas,atributo,imagem,basica,limite_uso,max_usos_turno,max_usos_cena,categoria_id,subtitulo,alvo,duracao)
        values(p_sala,b.codigo,b.dados->>'nome',b.dados->>'tipo',b.dados->>'texto',(b.dados->>'pa')::int,
            case when jsonb_typeof(b.dados->'faixas')='array' then array(select value::int from jsonb_array_elements_text(b.dados->'faixas')) end,
            b.dados->>'atributo',b.dados->>'imagem',coalesce((b.dados->>'basica')::boolean,false),
            coalesce(b.dados->>'limite_uso',case when (b.dados->>'pa')::integer=0 then 'livre' else 'repetir' end),
            (b.dados->>'max_usos_turno')::integer,(b.dados->>'max_usos_cena')::integer,v_categoria,b.dados->>'subtitulo',b.dados->>'alvo',b.dados->>'duracao')
        on conflict(sala_id,codigo) do nothing;
        if found then perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||p_sala::text,true); end if;
    else raise exception 'Operação de banco desconhecida.';
    end if;
    return null;
end;
$$;

create or replace function public.mesa_exportar_campanha(p_sala uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
    sala public.salas := rpg9.acesso(p_sala);
    mestre boolean := sala.mestre_id=auth.uid();
    fichas jsonb;
    sistema jsonb := '{}'::jsonb;
begin
    if sala.modo='rpg9' then
        select coalesce(jsonb_agg(to_jsonb(f)-'sala_id' || jsonb_build_object(
            'cartas',rpg9.cartas_da_ficha(p_sala,f.id,mestre),
            'posicoes_cartas',coalesce((select jsonb_agg(to_jsonb(v)-array['sala_id','ficha_id'] order by v.carta_id)
                from rpg9.vinculos v where v.sala_id=p_sala and v.ficha_id=f.id
                    and (mestre or rpg9.ficha_tem_carta(p_sala,f.id,v.carta_id))),'[]'::jsonb)) order by lower(f.nome),f.id),'[]'::jsonb) into fichas
        from rpg9.fichas f where sala_id=p_sala and (mestre or dono_id=auth.uid() or tipo='modelo');

        sistema := jsonb_build_object('cartas',coalesce((
            select jsonb_agg(to_jsonb(c)-'sala_id' - case when mestre then array[]::text[] else array['disponivel_para'] end
                order by lower(c.nome),c.id)
            from rpg9.cartas c where c.sala_id=p_sala and (mestre or c.publica or auth.uid()=any(c.disponivel_para)
                or rpg9.entregue(p_sala,c.id))
        ),'[]'::jsonb));
        if mestre then
            sistema := sistema || jsonb_build_object(
                'tarefas',coalesce((select jsonb_agg(to_jsonb(t)-'sala_id' order by t.titulo,t.id) from rpg9.tarefas t where t.sala_id=p_sala),'[]'::jsonb),
                'testes',coalesce((select jsonb_agg((to_jsonb(t)-'sala_id') || jsonb_build_object(
                    'jogadas',coalesce((select jsonb_agg(to_jsonb(j)-'teste_id' order by j.etapa,j.lado,j.id)
                        from rpg9.jogadas j where j.teste_id=t.id),'[]'::jsonb)) order by t.created_at,t.id)
                    from rpg9.testes t where t.sala_id=p_sala),'[]'::jsonb),
                'bloqueios_cartas',coalesce((select jsonb_agg(to_jsonb(b)-'sala_id' order by b.carta_id,b.ficha_id)
                    from rpg9.bloqueios_cartas b where b.sala_id=p_sala),'[]'::jsonb),
                'entregas',coalesce((select jsonb_agg(to_jsonb(d)-'sala_id' order by d.carta_id,d.ficha_id)
                    from rpg9.destinos_carta d where d.sala_id=p_sala),'[]'::jsonb)
            );
        end if;
    else
        if sala.modo='gurps' then
            select coalesce(jsonb_agg(to_jsonb(f)-'sala_id' order by f.dados->>'nome',f.id),'[]'::jsonb)
            into fichas from gurps.fichas f where sala_id=p_sala and (mestre or dono_id=auth.uid());
        else
            select coalesce(jsonb_agg(to_jsonb(f)-'sala_id' order by lower(f.nome),f.id),'[]'::jsonb)
            into fichas from mesa.fichas f where sala_id=p_sala and (mestre or dono_id=auth.uid());
        end if;
        sistema := jsonb_build_object('acoes',coalesce((
            select jsonb_agg(to_jsonb(a)-'sala_id' order by a.criada_em,a.id) from mesa.acoes a
            where a.sala_id=p_sala and (mestre or (not a.modelo and auth.uid()=any(a.jogadores)))
        ),'[]'::jsonb));
    end if;

    return jsonb_build_object(
        'formato','rpg-online.campanha','versao',1,'exportado_em',statement_timestamp(), 'acesso',case when mestre then 'mestre' else 'jogador' end,
        'sala',to_jsonb(sala)-'codigo_convite',
        'mesa',(select to_jsonb(m)-'sala_id' from rpg9.mesas m where m.sala_id=p_sala),
        'sessoes',coalesce((select jsonb_agg(to_jsonb(s)-'sala_id' order by s.created_at,s.id)
            from rpg9.sessoes s where s.sala_id=p_sala),'[]'::jsonb),
        'participantes',coalesce((select jsonb_agg(to_jsonb(p)-'sala_id' order by p.nome)
            from public.participantes p where p.sala_id=p_sala and (mestre or p.usuario_id=auth.uid())),'[]'::jsonb),
        'efeitos',coalesce((select jsonb_agg(to_jsonb(e)-'sala_id' order by e.created_at,e.id)
            from rpg9.efeitos e where e.sala_id=p_sala),'[]'::jsonb),
        'fichas',fichas,
        'pinos',case when mestre then coalesce((
            select jsonb_agg(to_jsonb(p)-'sala_id' order by p.ficha_id) from rpg9.pinos p where p.sala_id=p_sala
        ),'[]'::jsonb) else rpg9.estado_cena(p_sala)->'pinos' end,
        'midias',coalesce((select jsonb_agg(jsonb_build_object('caminho',a.caminho,'ficha_id',a.ficha_id) order by a.caminho)
            from rpg9.midia a where a.sala_id=p_sala and a.estado='ativa' and (mestre or rpg9.pode_ler_midia(a.caminho))
        ),'[]'::jsonb)
    ) || sistema;
end;
$$;
