alter table rpg9.mesas
    add column turnos_ativos boolean not null default true,
    add column ultimo_efeito integer not null default 0,
    add column modo_monte text not null default 'escolha' check (modo_monte in ('escolha','escolha_mestre','mestre','intervalo'));

update rpg9.mesas set modo_monte='intervalo' where sorteio_intervalo is not null;

alter table rpg9.efeitos
    alter column duracao drop not null,
    drop constraint efeitos_texto_check,
    add column numero integer,
    add column titulo text check (char_length(trim(titulo)) between 1 and 80),
    add column publico boolean not null default false,
    add column instantaneo boolean not null default false,
    add column ajustes jsonb not null default '{}',
    add column carta_id uuid,
    add constraint efeitos_texto_check check (char_length(trim(texto)) <= 2000 and
        (titulo is not null or char_length(trim(texto)) > 0)),
    add constraint efeitos_carta_fk foreign key (sala_id,carta_id) references rpg9.cartas(sala_id,id);

with numerados as (
    select id, row_number() over(partition by sala_id order by created_at,id)::integer numero from rpg9.efeitos
)
update rpg9.efeitos e set numero=n.numero, publico=true from numerados n where n.id=e.id;

update rpg9.mesas m
set ultimo_efeito=(select max(e.numero) from rpg9.efeitos e where e.sala_id=m.sala_id)
where exists(select from rpg9.efeitos e where e.sala_id=m.sala_id);

alter table rpg9.efeitos
    alter column numero set not null,
    add unique (sala_id,numero),
    add unique (sala_id,id);

create unique index rpg9_efeito_equipado_vigente_idx on rpg9.efeitos(sala_id,carta_id)
where carta_id is not null and not fim_manual;

create table rpg9.efeitos_alvos (
    sala_id uuid not null,
    efeito_id uuid not null,
    ficha_id uuid not null,
    primary key(efeito_id,ficha_id),
    foreign key(sala_id,efeito_id) references rpg9.efeitos(sala_id,id) on delete cascade,
    foreign key(sala_id,ficha_id) references rpg9.fichas(sala_id,id) on delete cascade
);
create index rpg9_efeitos_por_ficha_idx on rpg9.efeitos_alvos(sala_id,ficha_id);
alter table rpg9.efeitos_alvos enable row level security;
revoke all on rpg9.efeitos_alvos from public,anon,authenticated;

alter table rpg9.cartas
    add column miniatura text check (octet_length(miniatura)<=12000 and miniatura ~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}$'),
    add constraint rpg9_miniatura_tem_imagem check (miniatura is null or imagem is not null);

alter table rpg9.jogadas
    add column ajuste_efeitos bigint not null default 0,
    add column efeitos_aplicados integer[] not null default '{}';

create table rpg9.cartas_em_jogo (
    sala_id uuid not null,
    ficha_id uuid not null,
    carta_id uuid not null,
    primary key(sala_id,ficha_id,carta_id),
    foreign key(sala_id,ficha_id) references rpg9.fichas(sala_id,id) on delete cascade,
    foreign key(sala_id,carta_id) references rpg9.cartas(sala_id,id) on delete cascade
);
create index rpg9_cartas_reveladas_idx on rpg9.cartas_em_jogo(sala_id,carta_id);
alter table rpg9.cartas_em_jogo enable row level security;
revoke all on rpg9.cartas_em_jogo from public,anon,authenticated;

create function rpg9.carta_revelada(p_sala uuid,p_carta uuid)
returns boolean language sql stable set search_path = '' as $$
    select exists(
        select from rpg9.cartas_em_jogo j join rpg9.pinos p
            on p.sala_id=j.sala_id and p.ficha_id=j.ficha_id and p.visivel
        where j.sala_id=p_sala and j.carta_id=p_carta
    );
$$;

create function rpg9.revelar_carta(p_sala uuid,p_acao text,p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    ficha uuid := (p_dados->>'ficha_id')::uuid;
    carta uuid := (p_dados->>'carta_id')::uuid;
    mesa rpg9.mesas;
begin
    select * into strict mesa from rpg9.mesas where sala_id=p_sala;
    if mesa.cena_acoes is distinct from (p_dados->>'cena_acoes')::integer
        or mesa.sessao_ativa_id is distinct from (p_dados->>'sessao_id')::uuid then
        raise exception 'A cena ou a sessão mudou. Abra o painel novamente.';
    end if;
    if p_acao='ocultar_carta' then
        delete from rpg9.cartas_em_jogo where sala_id=p_sala and ficha_id=ficha and carta_id=carta;
        return;
    end if;
    if not exists(select from rpg9.pinos where sala_id=p_sala and ficha_id=ficha and visivel) then
        raise exception 'Adicione primeiro o personagem à cena.';
    end if;
    if not exists(
        select from rpg9.cartas c where c.sala_id=p_sala and c.id=carta and (
            (c.basica and rpg9.pode_usar_basica(p_sala,ficha,carta)) or
            (not c.basica and exists(select from rpg9.vinculos v
                where v.sala_id=p_sala and v.ficha_id=ficha and v.carta_id=carta
                    and not v.no_monte and v.pronta_turno<=mesa.turno))
        )
    ) then raise exception 'Escolha uma ação básica habilitada ou uma carta pronta na Mão.'; end if;
    insert into rpg9.cartas_em_jogo values(p_sala,ficha,carta) on conflict do nothing;
end;
$$;

create function public.rpg9_miniaturas_cena(p_sala uuid,p_cartas uuid[])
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

create function rpg9.validar_ajustes(p_ajustes jsonb,p_equipamento boolean)
returns void language plpgsql immutable set search_path = '' as $$
declare
    modo record;
    ajuste record;
begin
    if jsonb_typeof(p_ajustes) is distinct from 'object' then
        raise exception 'Informe os ajustes do efeito.';
    end if;
    for modo in select * from jsonb_each(p_ajustes) loop
        if modo.key not in ('modificador','imediato','por_turno')
            or (p_equipamento and modo.key<>'modificador') or jsonb_typeof(modo.value)<>'object'
            or modo.value='{}'::jsonb then raise exception 'Escolha quando cada ajuste é aplicado.'; end if;
        for ajuste in select * from jsonb_each(modo.value) loop
            if ajuste.key not in ('F','A','V','I','P','D','E','C','S','FV','FM','FE')
                or jsonb_typeof(ajuste.value)<>'number' or ajuste.value::text !~ '^-?[1-9][0-9]{0,3}$' then
                raise exception 'Escolha um atributo ou reserva e um ajuste inteiro de −9.999 a +9.999 diferente de zero.';
            end if;
        end loop;
    end loop;
end;
$$;

create function rpg9.proximo_efeito(p_sala uuid)
returns integer language plpgsql set search_path = '' as $$
declare
    numero integer;
begin
    update rpg9.mesas set ultimo_efeito=ultimo_efeito+1 where sala_id=p_sala returning ultimo_efeito into strict numero;
    return numero;
end;
$$;

create function rpg9.efeito_ativo(p_efeito rpg9.efeitos,p_turno integer)
returns boolean language sql immutable set search_path = '' as $$
    select not p_efeito.fim_manual and not p_efeito.instantaneo
        and (p_efeito.duracao is null or (p_turno-p_efeito.inicio)<p_efeito.duracao);
$$;

create function rpg9.alterar_atuais(p_sala uuid,p_ficha uuid,p_ajustes jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    ficha rpg9.fichas;
    ajuste record;
    novos_atuais jsonb;
    novas_forcas jsonb;
    atual bigint;
    novo bigint;
begin
    select * into strict ficha from rpg9.fichas where sala_id=p_sala and id=p_ficha;
    novos_atuais := ficha.atuais;
    novas_forcas := ficha.forcas;
    for ajuste in select * from jsonb_each_text(p_ajustes) loop
        if ajuste.key in ('FV','FM','FE') then
            atual := (novas_forcas->ajuste.key->>'atual')::bigint;
            if atual is not null then
                novo := greatest(-2147483648::bigint,least(2147483647::bigint,atual+ajuste.value::bigint));
                novas_forcas := jsonb_set(novas_forcas,array[ajuste.key,'atual'],to_jsonb(novo));
            end if;
        else
            atual := coalesce((novos_atuais->>ajuste.key)::bigint,(ficha.atributos->>ajuste.key)::bigint);
            if atual is not null then
                novo := greatest(-9999,least(9999,atual+ajuste.value::bigint));
                if novo<>atual then novos_atuais := jsonb_set(novos_atuais,array[ajuste.key],to_jsonb(novo)); end if;
            end if;
        end if;
    end loop;
    update rpg9.fichas f set atuais=novos_atuais, forcas=novas_forcas, revisao=f.revisao+1
    where f.sala_id=p_sala and f.id=p_ficha and (f.atuais,f.forcas) is distinct from
        (novos_atuais,novas_forcas);
end;
$$;

create or replace function rpg9.controlar_efeito(p_sala uuid,p_acao text,p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    id_efeito uuid := coalesce((p_dados->>'id')::uuid,gen_random_uuid());
    titulo_efeito text := nullif(trim(p_dados->>'titulo'),'');
    texto_efeito text := trim(coalesce(p_dados->>'texto',''));
    duracao_efeito integer := (p_dados->>'duracao')::integer;
    ajustes_efeito jsonb := coalesce(p_dados->'ajustes','{}');
    visivel boolean := coalesce((p_dados->>'publico')::boolean,not (p_dados ? 'titulo'));
    instante boolean;
    alvos uuid[];
    alvo uuid;
    mesa rpg9.mesas;
begin
    if p_acao='visibilidade_efeito' then
        if jsonb_typeof(p_dados->'publico') is distinct from 'boolean' then
            raise exception 'Escolha se o efeito pode ser visto na cena.';
        end if;
        update rpg9.efeitos set publico=visivel
        where sala_id=p_sala and id=id_efeito and carta_id is null;
        if not found then raise exception 'Escolha um efeito desta mesa.'; end if;
        return;
    end if;
    if p_acao='encerrar_efeito' then
        update rpg9.efeitos set fim_manual=true
        where sala_id=p_sala and id=id_efeito and carta_id is null and not instantaneo;
        if not found then raise exception 'Escolha um efeito ativo da mesa.'; end if;
        return;
    end if;
    if exists(select from rpg9.efeitos where sala_id=p_sala and id=id_efeito) then return; end if;
    if titulo_efeito is null and texto_efeito='' then raise exception 'Informe o nome ou a descrição do efeito.'; end if;
    if char_length(titulo_efeito)>80 or char_length(texto_efeito)>2000
        or (duracao_efeito is not null and duracao_efeito not between 1 and 9999) then
        raise exception 'Confira o tamanho do texto, o nome e a duração do efeito.';
    end if;
    perform rpg9.validar_ajustes(ajustes_efeito,false);
    if p_dados ? 'alvos' and jsonb_typeof(p_dados->'alvos') is distinct from 'array' then
        raise exception 'Selecione os alvos do efeito.';
    end if;
    alvos := array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'alvos'));
    if exists(select from unnest(alvos) ids(id) where not exists(
        select from rpg9.fichas f where f.sala_id=p_sala and f.id=ids.id and f.tipo in ('jogador','npc')
    )) then raise exception 'Selecione fichas de personagens ou NPCs desta sala.'; end if;
    if ajustes_efeito<>'{}' and cardinality(alvos)=0 then
        raise exception 'Selecione pelo menos um alvo para o ajuste numérico.';
    end if;
    select * into strict mesa from rpg9.mesas where sala_id=p_sala;
    if not mesa.turnos_ativos and (duracao_efeito is not null or ajustes_efeito ? 'por_turno') then
        raise exception 'Retome a contagem para cadastrar ajustes ou duração por turno.';
    end if;
    instante := ajustes_efeito ? 'imediato' and not (ajustes_efeito ?| array['modificador','por_turno']);
    if instante then duracao_efeito := null; end if;
    insert into rpg9.efeitos(id,sala_id,numero,titulo,texto,inicio,duracao,publico,instantaneo,ajustes)
    values(id_efeito,p_sala,rpg9.proximo_efeito(p_sala),titulo_efeito,texto_efeito,mesa.turno,duracao_efeito,visivel,instante,ajustes_efeito);
    insert into rpg9.efeitos_alvos select p_sala,id_efeito,id from unnest(alvos) ids(id);
    if ajustes_efeito ? 'imediato' then
        foreach alvo in array alvos loop
            perform rpg9.alterar_atuais(p_sala,alvo,ajustes_efeito->'imediato');
        end loop;
    end if;
end;
$$;

create function rpg9.aplicar_efeitos_do_turno(p_sala uuid,p_turno integer)
returns void language plpgsql set search_path = '' as $$
declare
    registro record;
begin
    -- Inclui a última ocorrência ao avançar para o turno de expiração.
    for registro in
        select ficha_id,jsonb_object_agg(campo,delta) ajustes
        from (
            select a.ficha_id,n.key campo,sum(n.value::integer) delta
            from rpg9.efeitos e join rpg9.efeitos_alvos a on a.sala_id=e.sala_id and a.efeito_id=e.id
            cross join lateral jsonb_each_text(e.ajustes->'por_turno') n
            where e.sala_id=p_sala and not e.fim_manual and p_turno>e.inicio
                and (e.duracao is null or p_turno-e.inicio<=e.duracao)
            group by a.ficha_id,n.key
        ) totais group by ficha_id
    loop
        perform rpg9.alterar_atuais(p_sala,registro.ficha_id,registro.ajustes);
    end loop;
end;
$$;

create function rpg9.efeito_do_equipamento(p_sala uuid,p_carta uuid,p_modificadores jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    anterior rpg9.efeitos;
    carta rpg9.cartas;
    ajustes_equipados jsonb := case when p_modificadores='{}'::jsonb then '{}'::jsonb
        else jsonb_build_object('modificador',p_modificadores) end;
begin
    select * into strict carta from rpg9.cartas where sala_id=p_sala and id=p_carta;
    perform rpg9.validar_ajustes(ajustes_equipados,true);
    if carta.basica and ajustes_equipados<>'{}' then raise exception 'Ações básicas não são equipamentos.'; end if;
    select * into anterior from rpg9.efeitos where sala_id=p_sala and carta_id=p_carta and not fim_manual;
    if anterior.ajustes=ajustes_equipados and anterior.titulo=carta.nome then return; end if;
    if anterior.id is not null then update rpg9.efeitos set fim_manual=true where id=anterior.id; end if;
    if ajustes_equipados<>'{}' then
        insert into rpg9.efeitos(sala_id,numero,titulo,texto,inicio,ajustes,carta_id)
        select p_sala,rpg9.proximo_efeito(p_sala),carta.nome,'',m.turno,ajustes_equipados,p_carta
        from rpg9.mesas m where m.sala_id=p_sala;
    end if;
end;
$$;

create function rpg9.efeitos_ativos_da_ficha(p_sala uuid,p_ficha uuid)
returns setof rpg9.efeitos language sql stable set search_path = '' as $$
    select e.* from rpg9.efeitos_alvos a
    join rpg9.efeitos e on e.sala_id=a.sala_id and e.id=a.efeito_id
    join rpg9.mesas m on m.sala_id=a.sala_id
    where a.sala_id=p_sala and a.ficha_id=p_ficha and rpg9.efeito_ativo(e,m.turno)
    union all
    select e.* from rpg9.vinculos v
    join rpg9.efeitos e on e.sala_id=v.sala_id and e.carta_id=v.carta_id and not e.fim_manual
    join rpg9.mesas m on m.sala_id=v.sala_id
    where v.sala_id=p_sala and v.ficha_id=p_ficha and not v.no_monte and v.pronta_turno<=m.turno;
$$;

create function rpg9.estado_dos_efeitos(p_sala uuid,p_ficha uuid)
returns jsonb language sql stable set search_path = '' as $$
    with ativos as materialized (
        select a.numero,a.ajustes from rpg9.efeitos_ativos_da_ficha(p_sala,p_ficha) a
    )
    select jsonb_build_object(
        'efeitos_ativos',coalesce((select jsonb_agg(numero order by numero) from ativos),'[]'),
        'ajustes_ativos',coalesce((
            select jsonb_object_agg(campo, jsonb_build_object('delta',delta,'numeros',numeros)) from (
                select n.key campo, sum(n.value::integer) delta, array_agg(a.numero order by a.numero) numeros
                from ativos a cross join lateral jsonb_each_text(a.ajustes->'modificador') n group by n.key
            ) totais
        ),'{}')
    );
$$;

create function rpg9.ajuste_por_efeitos(p_sala uuid,p_ficha uuid,p_campo text)
returns table(delta bigint,numeros integer[]) language sql stable set search_path = '' as $$
    select coalesce(sum((e.ajustes->'modificador'->>p_campo)::integer),0),
        coalesce(array_agg(e.numero order by e.numero),'{}')
    from rpg9.efeitos_ativos_da_ficha(p_sala,p_ficha) e
    join rpg9.fichas f on f.sala_id=p_sala and f.id=p_ficha
    where e.ajustes->'modificador' ? p_campo and coalesce(f.atuais->>p_campo,f.atributos->>p_campo) is not null;
$$;

create function rpg9.notacao_efeitos(p_delta bigint,p_numeros integer[])
returns text language sql immutable set search_path = '' as $$
    select case when cardinality(p_numeros)>0 then
        (case when p_delta<0 then ' − ' else ' + ' end) || abs(p_delta) ||
        ' (E' || array_to_string(p_numeros,',E') || ')' else '' end;
$$;

create function rpg9.efeito_visivel_na_cena(p_efeito rpg9.efeitos)
returns boolean language sql stable set search_path = '' as $$
    select p_efeito.publico and (
        not exists(select from rpg9.efeitos_alvos a where a.efeito_id=p_efeito.id)
        or exists(select from rpg9.efeitos_alvos a join rpg9.pinos p
            on p.sala_id=a.sala_id and p.ficha_id=a.ficha_id and p.visivel where a.efeito_id=p_efeito.id)
    );
$$;

create function rpg9.pode_ler_efeito(p_sala public.salas,p_efeito rpg9.efeitos)
returns boolean language sql stable set search_path = '' as $$
    select p_efeito.sala_id=p_sala.id and (
        p_sala.mestre_id=auth.uid()
        or (p_efeito.carta_id is not null and (
            rpg9.entregue(p_sala.id,p_efeito.carta_id) or rpg9.carta_revelada(p_sala.id,p_efeito.carta_id)
        ))
        or rpg9.efeito_visivel_na_cena(p_efeito)
        or exists(select from rpg9.efeitos_alvos a join rpg9.fichas f on f.sala_id=a.sala_id and f.id=a.ficha_id
            where a.efeito_id=p_efeito.id and f.dono_id=auth.uid())
    );
$$;

create function rpg9.detalhes_do_efeito(p_efeito rpg9.efeitos,p_turno integer,p_mestre boolean)
returns jsonb language sql stable set search_path = '' as $$
    select (to_jsonb(p_efeito)-'sala_id') || jsonb_build_object(
        'ativo',rpg9.efeito_ativo(p_efeito,p_turno),
        'restam',case when p_efeito.fim_manual then 0 when p_efeito.duracao is not null
            then greatest(0,p_efeito.duracao-(p_turno-p_efeito.inicio)) end,
        'visivel_na_cena',rpg9.efeito_visivel_na_cena(p_efeito),
        'alvos',coalesce((
            select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome) order by lower(f.nome),f.id)
            from rpg9.efeitos_alvos a join rpg9.fichas f on f.sala_id=a.sala_id and f.id=a.ficha_id
            where a.efeito_id=p_efeito.id and (p_mestre or f.dono_id=auth.uid() or
                (p_efeito.publico and exists(select from rpg9.pinos p
                    where p.sala_id=a.sala_id and p.ficha_id=a.ficha_id and p.visivel)))
        ),'[]')
    );
$$;

create function rpg9.estado_efeitos(p_sala public.salas,p_turno integer,p_mestre boolean)
returns jsonb language sql stable set search_path = '' as $$
    with manuais as materialized (
        select e from rpg9.efeitos e
        where e.sala_id=p_sala.id and e.carta_id is null and rpg9.pode_ler_efeito(p_sala,e)
    ), equipados as (
        select distinct e as efeito
        from rpg9.vinculos v
        join rpg9.fichas f on f.sala_id=v.sala_id and f.id=v.ficha_id
        join rpg9.efeitos e on e.sala_id=v.sala_id and e.carta_id=v.carta_id and not e.fim_manual
        where v.sala_id=p_sala.id and f.tipo<>'modelo' and (p_mestre or f.dono_id=auth.uid())
            and not v.no_monte and v.pronta_turno<=p_turno
    ), historico as (
        select e from manuais where not rpg9.efeito_ativo(e,p_turno) order by (e).numero desc limit 20
    ), todos as (
        select e from manuais where rpg9.efeito_ativo(e,p_turno)
        union all select e from historico
        union all select efeito from equipados
    )
    select coalesce(jsonb_agg(rpg9.detalhes_do_efeito(e,p_turno,p_mestre)
        order by rpg9.efeito_ativo(e,p_turno) desc,(e).numero desc),'[]') from todos;
$$;

create function public.rpg9_consultar_efeito(p_sala uuid,p_numero integer)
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

create function rpg9.mudar_contagem(p_sala uuid,p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    ativo boolean := (p_dados->>'ativo')::boolean;
    antes boolean := (p_dados->>'antes')::boolean;
begin
    if ativo is null then raise exception 'Escolha se a mesa usa contagem de turnos.'; end if;
    update rpg9.mesas set turnos_ativos=ativo
    where sala_id=p_sala and turno=(p_dados->>'turno')::integer and turnos_ativos=antes;
    if not found then raise exception 'A contagem já mudou. Confira o estado da mesa.'; end if;
    if not ativo then
        update public.salas set turno_usuario=null where id=p_sala;
        update rpg9.vinculos set pronta_turno=0 where sala_id=p_sala and pronta_turno>(p_dados->>'turno')::integer;
    end if;
end;
$$;

create function rpg9.puxar_do_monte(p_sala uuid,p_ficha uuid,p_movimento integer,p_pronta integer)
returns uuid language plpgsql set search_path = '' as $$
declare
    ficha rpg9.fichas;
    carta uuid;
    espaco bigint;
begin
    select * into ficha from rpg9.fichas where sala_id=p_sala and id=p_ficha
        and (tipo='npc' or (tipo='jogador' and formacao_confirmada));
    if not found or (p_movimento is not null and ficha.ultima_troca_cartas=p_movimento) then return null; end if;
    if ficha.tipo='jogador' then
        espaco := rpg9.limite_mao(p_sala,ficha.nivel)-rpg9.custo_cartas(p_sala,ficha.id,true);
    end if;
    select c.id into carta from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
    where v.sala_id=p_sala and v.ficha_id=ficha.id and v.no_monte and not c.basica
        and (espaco is null or coalesce(c.pa,0)<=espaco)
    order by random() limit 1;
    if carta is not null then
        update rpg9.vinculos set no_monte=false,pronta_turno=p_pronta where ficha_id=ficha.id and carta_id=carta;
        update rpg9.fichas set ultima_troca_cartas=coalesce(p_movimento,ultima_troca_cartas),revisao=revisao+1
        where id=ficha.id;
    end if;
    return carta;
end;
$$;

create or replace function rpg9.sortear_do_monte(p_sala uuid)
returns void language plpgsql set search_path = '' as $$
declare
    mesa rpg9.mesas;
    ficha uuid;
begin
    select * into strict mesa from rpg9.mesas where sala_id=p_sala;
    if not mesa.turnos_ativos or mesa.modo_monte<>'intervalo' or mesa.inicio_turnos_cartas is null
        or mesa.sorteio_intervalo is null
        or (mesa.turno-mesa.inicio_turnos_cartas) % mesa.sorteio_intervalo<>0 then return; end if;
    for ficha in select id from rpg9.fichas where sala_id=p_sala and tipo<>'modelo' loop
        perform rpg9.puxar_do_monte(p_sala,ficha,mesa.turno-1,mesa.turno);
    end loop;
end;
$$;

create function rpg9.liberar_saque(p_sala uuid,p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    ficha uuid := (p_dados->>'ficha_id')::uuid;
    mesa rpg9.mesas;
    carta uuid;
    por_turnos boolean;
begin
    select * into strict mesa from rpg9.mesas where sala_id=p_sala;
    if mesa.modo_monte<>'mestre' then raise exception 'Escolha Sorteio liberado pelo mestre nas Regras da Mão.'; end if;
    if mesa.turno is distinct from (p_dados->>'turno')::integer then
        raise exception 'O turno mudou. Abra o saque novamente.';
    end if;
    if not exists(select from rpg9.fichas f where f.sala_id=p_sala and f.id=ficha
        and f.revisao=(p_dados->>'revisao')::integer) then
        raise exception 'A ficha mudou. Abra o saque novamente.';
    end if;
    por_turnos := mesa.turnos_ativos and mesa.inicio_turnos_cartas is not null;
    carta := rpg9.puxar_do_monte(p_sala,ficha,case when por_turnos then mesa.turno end,
        case when por_turnos then mesa.turno+1 else mesa.turno end);
    if carta is null then raise exception 'Não há carta que caiba na Mão ou a ficha já fez sua troca neste turno.'; end if;
    return carta;
end;
$$;

revoke all on function rpg9.carta_revelada(uuid,uuid),rpg9.revelar_carta(uuid,text,jsonb),
    rpg9.validar_ajustes(jsonb,boolean),rpg9.proximo_efeito(uuid),rpg9.efeito_ativo(rpg9.efeitos,integer),
    rpg9.alterar_atuais(uuid,uuid,jsonb),rpg9.aplicar_efeitos_do_turno(uuid,integer),
    rpg9.efeito_do_equipamento(uuid,uuid,jsonb),rpg9.efeitos_ativos_da_ficha(uuid,uuid),
    rpg9.estado_dos_efeitos(uuid,uuid),rpg9.ajuste_por_efeitos(uuid,uuid,text),
    rpg9.notacao_efeitos(bigint,integer[]),rpg9.efeito_visivel_na_cena(rpg9.efeitos),rpg9.pode_ler_efeito(public.salas,rpg9.efeitos),
    rpg9.detalhes_do_efeito(rpg9.efeitos,integer,boolean),rpg9.estado_efeitos(public.salas,integer,boolean),
    rpg9.mudar_contagem(uuid,jsonb),rpg9.puxar_do_monte(uuid,uuid,integer,integer),rpg9.liberar_saque(uuid,jsonb),
    public.rpg9_consultar_efeito(uuid,integer),public.rpg9_miniaturas_cena(uuid,uuid[]) from public,anon,authenticated;
grant execute on function public.rpg9_consultar_efeito(uuid,integer),public.rpg9_miniaturas_cena(uuid,uuid[]) to authenticated;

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
        'turnos_ativos',v_mesa.turnos_ativos,'modo_monte',v_mesa.modo_monte,
        'pinos_visiveis',case when v_mestre then coalesce((
            select jsonb_agg(p.ficha_id order by p.ficha_id) from rpg9.pinos p where p.sala_id=p_sala and p.visivel
        ),'[]'::jsonb) end,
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
        'limites_mao',v_mesa.limites_mao, 'trocas_por_turno',v_mesa.turnos_ativos and v_mesa.inicio_turnos_cartas is not null,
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
                'pa_reservado', case when f.tipo <> 'modelo' and v_mesa.turnos_ativos then rpg9.pa_de_protecao(p_sala, f.id) else 0 end,
                'acoes_basicas', coalesce((select jsonb_agg(c.id order by lower(c.nome))
                    from rpg9.cartas c where c.sala_id = p_sala and c.basica and f.tipo <> 'modelo'
                        and rpg9.pode_usar_basica(p_sala, f.id, c.id)), '[]'::jsonb),
                'cartas_disponiveis',coalesce((select jsonb_agg(c.id order by c.id)
                   from rpg9.cartas c where c.sala_id=p_sala and not c.basica
                    and (exists(select from rpg9.destinos_carta d
                        where d.sala_id=p_sala and d.ficha_id=f.id and d.carta_id=c.id)
                        or (c.inicial and f.tipo='jogador' and not f.formacao_confirmada))
                    and not exists(select from rpg9.bloqueios_cartas b where b.ficha_id=f.id and b.carta_id=c.id)),'[]'::jsonb)
            ) || rpg9.estado_dos_efeitos(p_sala,f.id) order by lower(f.nome),f.id)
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
                'max_usos_turno', c.max_usos_turno, 'max_usos_cena', c.max_usos_cena, 'faixas', c.faixas, 'atributo', c.atributo,
                'rolar_acerto', c.rolar_acerto, 'atributo_acerto', c.atributo_acerto, 'bonus_acerto', c.bonus_acerto, 'nivel_acerto', c.nivel_acerto, 'bonus_efeito', c.bonus_efeito, 'nivel_efeito', c.nivel_efeito, 'resultado_efeito', c.resultado_efeito,
                'revisao', c.revisao, 'publica', c.publica) order by lower(c.nome))
            from rpg9.cartas c
            where c.sala_id = p_sala and (v_mestre or (not c.basica and rpg9.entregue(p_sala,c.id)) or (c.basica and exists (
            select from rpg9.fichas f where f.sala_id = p_sala and f.dono_id = auth.uid()
                and rpg9.pode_usar_basica(p_sala, f.id, c.id)
        )))
        ), '[]'::jsonb),
        'efeitos',rpg9.estado_efeitos(v_sala,v_mesa.turno,v_mestre),
        'cartas_em_jogo',coalesce((
            select jsonb_agg(jsonb_build_object('ficha_id',f.id,'personagem',f.nome,'carta_id',c.id,
                'nome',c.nome,'revisao',c.revisao,'tem_foto',c.imagem is not null)
                order by lower(f.nome),lower(c.nome),f.id,c.id)
            from rpg9.cartas_em_jogo j
            join rpg9.fichas f on f.sala_id=j.sala_id and f.id=j.ficha_id
            join rpg9.cartas c on c.sala_id=j.sala_id and c.id=j.carta_id
            join rpg9.pinos p on p.sala_id=j.sala_id and p.ficha_id=j.ficha_id and p.visivel
            where j.sala_id=p_sala
        ),'[]'::jsonb),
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
    select (to_jsonb(c) - array['sala_id','miniatura']) || jsonb_build_object(
        'categoria_nome',cat.nome,
        'efeito_equipado',coalesce(e.ajustes->'modificador','{}'::jsonb)
    ) into v_carta
    from rpg9.cartas c
    left join rpg9.categorias_cartas cat on cat.sala_id=c.sala_id
        and cat.id=coalesce(c.categoria_id,rpg9.categoria_padrao(c.tipo))
    left join rpg9.efeitos e on e.sala_id=c.sala_id and e.carta_id=c.id and not e.fim_manual
    where c.sala_id = p_sala and c.id = p_carta
      and (v_mestre or rpg9.carta_revelada(p_sala,c.id) or (not c.basica and rpg9.entregue(p_sala,c.id)) or (c.basica and exists (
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
    v_anterior rpg9.cartas;
    v_acerto boolean;
    v_atributo_acerto text;
    v_bonus_acerto integer;
    v_bonus_efeito integer;
    v_nivel_acerto boolean;
    v_nivel_efeito boolean;
    v_resultado_efeito text;
    v_imagem text := p_dados->>'imagem';
    v_miniatura text := p_dados->>'miniatura';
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
    if v_id is not null then
        select * into v_anterior from rpg9.cartas where sala_id=p_sala and id=v_id and revisao=(p_dados->>'revisao')::integer;
        if not found then raise exception 'A carta foi atualizada. Reabra a carta antes de salvar.'; end if;
    end if;
    v_acerto := coalesce((p_dados->>'rolar_acerto')::boolean,v_anterior.rolar_acerto,false);
    v_atributo_acerto := case when p_dados ? 'atributo_acerto' then nullif(p_dados->>'atributo_acerto','')
        else v_anterior.atributo_acerto end;
    v_bonus_acerto := coalesce((p_dados->>'bonus_acerto')::integer,v_anterior.bonus_acerto,0);
    v_nivel_acerto := coalesce((p_dados->>'nivel_acerto')::boolean,v_anterior.nivel_acerto,false);
    v_bonus_efeito := case when v_faixas is not null then
        coalesce((p_dados->>'bonus_efeito')::integer,v_anterior.bonus_efeito,0) else 0 end;
    v_nivel_efeito := v_faixas is not null and coalesce((p_dados->>'nivel_efeito')::boolean,v_anterior.nivel_efeito,false);
    v_resultado_efeito := case when v_faixas is not null then
        case when p_dados ? 'resultado_efeito' then nullif(p_dados->>'resultado_efeito','') else v_anterior.resultado_efeito end end;

    if v_id is null then
        if v_codigo is not null and v_codigo !~ '^[a-z0-9][a-z0-9_-]{0,39}$' then
            raise exception 'Use de 1 a 40 letras sem acento, números, hífens ou sublinhados no ID.';
        end if;
        v_codigo := coalesce(v_codigo,'c-' || gen_random_uuid()::text);
        insert into rpg9.banco_cartas(codigo,dono_id) values(v_codigo,auth.uid()) on conflict do nothing;
        if not found then raise exception 'Já existe uma carta com o ID %. Use o banco para reutilizá-la.',v_codigo; end if;
        insert into rpg9.cartas (sala_id, codigo, nome, tipo, texto, pa, faixas, atributo, imagem, miniatura, publica, disponivel_para, basica, limite_uso, max_usos_turno, max_usos_cena, categoria_id, rolar_acerto, atributo_acerto, bonus_acerto, nivel_acerto, bonus_efeito, nivel_efeito, resultado_efeito)
        values (p_sala, coalesce(v_codigo, 'c-' || gen_random_uuid()::text), v_nome, v_tipo, v_texto, v_pa, v_faixas, v_atributo, v_imagem, v_miniatura, false, ARRAY[]::uuid[],
            coalesce(v_basica,false), coalesce(v_limite,case when v_pa=0 then 'turno' else 'repetir' end),
            v_max_turno, v_max_cena, v_categoria, v_acerto, v_atributo_acerto, v_bonus_acerto, v_nivel_acerto, v_bonus_efeito, v_nivel_efeito, v_resultado_efeito)
        on conflict (sala_id,codigo) do nothing returning id, basica into v_id, v_basica;
        if not found then raise exception 'Já existe uma carta com o ID %.', v_codigo; end if;
    else
        update rpg9.cartas
        set nome = v_nome, tipo = v_tipo, texto = v_texto, pa = v_pa, faixas = v_faixas, atributo = v_atributo,
            rolar_acerto=v_acerto, atributo_acerto=v_atributo_acerto, bonus_acerto=v_bonus_acerto, nivel_acerto=v_nivel_acerto,
            bonus_efeito=v_bonus_efeito, nivel_efeito=v_nivel_efeito, resultado_efeito=v_resultado_efeito,
            imagem = case when p_dados ? 'imagem' then v_imagem else imagem end,
            miniatura = case when p_dados ? 'imagem' or p_dados ? 'miniatura' then v_miniatura else miniatura end,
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
    if p_dados ? 'efeito_equipado' then
        perform rpg9.efeito_do_equipamento(p_sala,v_id,p_dados->'efeito_equipado');
    elsif exists(select from rpg9.efeitos where sala_id=p_sala and carta_id=v_id and not fim_manual) then
        perform rpg9.efeito_do_equipamento(p_sala,v_id,case when v_basica then '{}'::jsonb else (
            select ajustes->'modificador' from rpg9.efeitos where sala_id=p_sala and carta_id=v_id and not fim_manual
        ) end);
    end if;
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

create or replace function rpg9.configurar_mao(p_sala uuid,p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    limites jsonb := p_dados->'limites_mao';
    intervalo integer := (p_dados->>'sorteio_intervalo')::integer;
    v_modo text := coalesce(p_dados->>'modo_monte',case when intervalo is not null then 'intervalo' else 'escolha' end);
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
    if v_modo not in ('escolha','escolha_mestre','mestre','intervalo') then raise exception 'Escolha o modo do Monte.'; end if;
    if v_modo='intervalo' and not coalesce(intervalo between 1 and 999,false) then
        raise exception 'Informe um intervalo de 1 a 999 turnos.';
    end if;
    if v_modo<>'intervalo' then intervalo := null; end if;
    update rpg9.mesas set limites_mao=limites, sorteio_intervalo=intervalo, modo_monte=v_modo,
        inicio_turnos_cartas=case when inicio_turnos_cartas is not null and (sorteio_intervalo is distinct from intervalo or modo_monte<>v_modo)
            then turno else inicio_turnos_cartas end
    where sala_id=p_sala;
    for ficha in select id from rpg9.fichas where sala_id=p_sala and tipo='jogador' loop
        perform rpg9.conferir_cartas(p_sala,ficha);
    end loop;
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
    por_turno := mesa.turnos_ativos and mesa.inicio_turnos_cartas is not null and not rascunho and ficha.tipo<>'modelo';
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
        if acao='preparar' and not rascunho and ficha.tipo<>'modelo' then
            if mesa.modo_monte in ('mestre','intervalo') then
                raise exception 'Esta mesa usa sorteio para preparar cartas do Monte.';
            end if;
            if mesa.modo_monte='escolha_mestre' and not mestre then
                raise exception 'O mestre escolhe as cartas do Monte nesta mesa.';
            end if;
        end if;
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
            or (v_tipo='npc' and exists(select from rpg9.mesas where sala_id=p_sala.id
                and (modo_monte<>'escolha' or (turnos_ativos and inicio_turnos_cartas is not null))));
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

create or replace function rpg9.total_da_carta(
    p_ficha rpg9.fichas, p_base integer, p_atributo text,
    p_bonus integer, p_somar_nivel boolean, p_ajuste integer
)
returns text language plpgsql stable set search_path = '' as $$
declare
    atributo integer := coalesce((p_ficha.atuais->>p_atributo)::integer,(p_ficha.atributos->>p_atributo)::integer,0);
    nivel integer := case when p_somar_nivel then p_ficha.nivel else 0 end;
    efeitos record;
begin
    select * into efeitos from rpg9.ajuste_por_efeitos(p_ficha.sala_id,p_ficha.id,p_atributo);
    return format('%s%s%s%s%s%s = %s',p_base,
        case when p_atributo is not null then rpg9.notacao_bonus(atributo) || format(' (%s atual)',p_atributo) else '' end,
        case when p_bonus<>0 then rpg9.notacao_bonus(p_bonus) else '' end,
        case when p_somar_nivel then rpg9.notacao_bonus(nivel) || ' (nível)' else '' end,
        case when p_ajuste<>0 then rpg9.notacao_bonus(p_ajuste) || ' (ajuste)' else '' end,
        rpg9.notacao_efeitos(efeitos.delta,efeitos.numeros),
        p_base::bigint+atributo+p_bonus+nivel+p_ajuste+efeitos.delta);
end;
$$;

create or replace function rpg9.rolar_avulso(p_sala public.salas, p_dados jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $$
declare
    v_dado integer;
    v_bonus integer := coalesce((p_dados->>'bonus')::integer, 0);
    v_ficha uuid := (p_dados->>'ficha_id')::uuid;
    v_carta_id uuid := (p_dados->>'carta_id')::uuid;
    v_carta rpg9.cartas;
    v_personagem rpg9.fichas;
    v_atributo text := nullif(p_dados->>'atributo', '');
    v_valor_atual integer;
    efeitos record;
    v_mestre boolean := p_sala.mestre_id = auth.uid();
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
          and f.tipo<>'modelo' and not v.no_monte
          and v.pronta_turno <= (select turno from rpg9.mesas where sala_id=v.sala_id)
          and (v_mestre or rpg9.ficha_tem_carta(p_sala.id,v_ficha,c.id))
          and (c.rolar_acerto or c.faixas is not null);
        if not found then
            raise exception 'Selecione uma carta pronta na mão com rolagem de acerto ou faixas de dano.';
        end if;
        select * into strict v_personagem from rpg9.fichas where sala_id=p_sala.id and id=v_ficha;
        v_texto := '🎲 ' || v_carta.nome || rpg9.rolagem_da_carta(v_carta,v_personagem,v_bonus);
    else
        if v_bonus not between -9999 and 9999 then
            raise exception 'Bônus fora do intervalo.';
        end if;
        if v_atributo is not null and v_atributo not in ('F','A','V','I','P','D','E','C','S') then
            raise exception 'Escolha um atributo válido.';
        end if;
        if v_ficha is not null or v_atributo is not null then
            select * into v_personagem from rpg9.fichas
            where id = v_ficha and sala_id = p_sala.id and tipo <> 'modelo'
                and (v_mestre or dono_id = auth.uid());
            if not found then
                raise exception 'Ficha indisponível para esta rolagem.';
            end if;
        end if;
        v_dado := floor(random() * 10)::integer + 1;
        if v_atributo is null then
            v_texto := format('🎲 %s1d10 → %s%s = %s',
                coalesce(v_personagem.nome || ' · ', ''),
                v_dado, rpg9.notacao_bonus(v_bonus), v_dado + v_bonus);
        else
            v_valor_atual := coalesce((v_personagem.atuais->>v_atributo)::integer,
                (v_personagem.atributos->>v_atributo)::integer);
            if v_valor_atual is null then
                raise exception 'O atributo escolhido está ausente na ficha.';
            end if;
            select * into efeitos from rpg9.ajuste_por_efeitos(p_sala.id,v_personagem.id,v_atributo);
            v_texto := format('🎲 %s · d10: %s%s (%s atual)%s%s = %s',
                v_personagem.nome, v_dado, rpg9.notacao_bonus(v_valor_atual), v_atributo,
                case when v_bonus = 0 then '' else rpg9.notacao_bonus(v_bonus) || ' (ajuste)' end,
                rpg9.notacao_efeitos(efeitos.delta,efeitos.numeros),
                v_dado::bigint + v_valor_atual + v_bonus + efeitos.delta);
        end if;
    end if;
    return rpg9.publicar_dado(p_sala.id, v_texto);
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
    v_ficha uuid;
    efeitos record;
begin
    if p_acao = 'rolar_npc' then
        if not v_mestre or v_teste.npc_id is null then
            raise exception 'Somente o mestre pode rolar a defesa do NPC.';
        end if;
        v_ficha := v_teste.npc_id;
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
    if p_acao<>'rolar_npc' then
        select id into v_ficha from rpg9.fichas where sala_id=p_sala.id and dono_id=v_jogada.usuario_id;
    end if;
    select * into efeitos from rpg9.ajuste_por_efeitos(p_sala.id,v_ficha,v_jogada.atributo);
    update rpg9.jogadas set ajuste_efeitos=efeitos.delta, efeitos_aplicados=efeitos.numeros where id=v_jogada.id;
    return rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s (%s)%s · etapa %s · 1d10 → %s%s%s = %s',
        v_teste.titulo, v_jogada.nome, v_jogada.atributo,
        coalesce(' · ' || v_habilidade, ''), v_teste.etapa,
        v_dado, rpg9.notacao_bonus(v_jogada.bonus),rpg9.notacao_efeitos(efeitos.delta,efeitos.numeros),
        v_dado::bigint + v_jogada.bonus + efeitos.delta));
end;
$$;

create or replace function rpg9.fechar_etapa(p_sala uuid, p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    v_teste rpg9.testes := rpg9.teste_aberto(p_sala, p_dados);
    v_decisao text := p_dados->>'decisao';
    v_margem integer := coalesce((p_dados->>'margem')::integer, 0);
    v_nota text := coalesce(trim(p_dados->>'nota'), '');
    v_totais jsonb;
begin
    if v_decisao is null or v_decisao not in ('continuar', 'concluido', 'encerrado')
       or v_margem not between 0 and 2000000 or char_length(v_nota) > 1000 then
        raise exception 'Revise a decisão, a margem e o registro do teste.';
    end if;
    if v_decisao = 'continuar' and v_teste.meta is null then
        raise exception 'Este teste tem só uma etapa.';
    end if;
    if v_decisao <> 'encerrado' then
        if not exists (select 1 from rpg9.jogadas where teste_id = v_teste.id and etapa = v_teste.etapa
                       and lado = 'ativo' and estado = 'rolada')
           or (v_teste.modo in ('disputa','disputa_acumulada') and not exists (
               select 1 from rpg9.jogadas where teste_id = v_teste.id and etapa = v_teste.etapa
               and lado = 'passivo' and estado = 'rolada'
           )) then
            raise exception 'Registre os dados de quem age e, na disputa, de quem defende.';
        end if;
        if v_teste.modo = 'disputa_acumulada' and v_margem < 1 then
            raise exception 'Informe a margem positiva ou encerre a tentativa.';
        end if;
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('nome', nome, 'lado', lado, 'total', dado + bonus + ajuste_efeitos, 'efeitos_aplicados', efeitos_aplicados)
        order by lado, nome), '[]'::jsonb) into v_totais
    from rpg9.jogadas where teste_id = v_teste.id and etapa = v_teste.etapa and estado = 'rolada';
    update rpg9.testes set
        acumulado = case when v_decisao = 'encerrado' then 0
                         when meta is not null then acumulado + v_margem else 0 end,
        etapa = etapa + case when v_decisao = 'continuar' then 1 else 0 end,
        situacao = case when v_decisao = 'continuar' then 'aberto' else v_decisao end,
        registros = registros || jsonb_build_array(jsonb_build_object(
            'etapa', etapa, 'decisao', v_decisao,
            'margem', case when meta is not null and v_decisao <> 'encerrado' then v_margem end,
            'nota', v_nota, 'totais', v_totais))
    where id = v_teste.id;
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
    if p_dados ? 'turnos_ativos' and v_mesa.turnos_ativos is distinct from (p_dados->>'turnos_ativos')::boolean then
        raise exception 'A contagem mudou. Abra o seletor novamente.';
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

    v_reservado := case when v_mesa.turnos_ativos then rpg9.pa_de_protecao(p_sala.id, v_ficha.id) else 0 end;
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
        if not found or (v_mesa.turnos_ativos and v_carta.pa is null) then
            raise exception 'Selecione ações disponíveis com custo em PA definido.';
        end if;
        if v_carta.revisao is distinct from (v_acao->>'revisao')::integer then
            raise exception 'Uma carta selecionada mudou. Abra o seletor novamente.';
        end if;
        if v_carta.tipo = 'Proteção' and v_carta.pa > 0 then
            raise exception '% já está equipada e reserva % PA por turno.', v_carta.nome, v_carta.pa;
        end if;
        v_usos := case when v_mesa.turnos_ativos then coalesce((v_usos_por_carta->>v_carta.id::text)::integer, 0) else 0 end;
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
        if v_mesa.turnos_ativos and v_usos >= v_carta.max_usos_turno then
            raise exception '% atingiu o limite de % usos neste turno.', v_carta.nome, v_carta.max_usos_turno;
        end if;
        if v_usos_cena >= v_carta.max_usos_cena then
            raise exception '% atingiu o limite de % usos nesta cena.', v_carta.nome, v_carta.max_usos_cena;
        end if;
        if v_mesa.turnos_ativos then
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
        end if;
        v_usos_na_cena := v_usos_na_cena || jsonb_build_object(v_carta.id::text, v_usos_cena + 1);

        v_resumo := regexp_replace(trim(v_carta.texto), '[[:space:]]+', ' ', 'g');
        if char_length(v_resumo) > 160 then
            v_resumo := left(v_resumo, 157) || '…';
        end if;
        v_linha := case when v_mesa.turnos_ativos then format('• %s (%s PA%s) · %s', v_carta.nome, v_custo_carta,
            case when v_usos > 0 then format(' · %sº uso', v_usos + 1) else '' end, v_resumo)
            else format('• %s · %s',v_carta.nome,v_resumo) end;
        if coalesce((v_acao->>'rolar')::boolean, false) then
            v_linha := v_linha || rpg9.rolagem_da_carta(v_carta, v_ficha, coalesce((v_acao->>'bonus')::integer, 0));
        end if;
        v_linhas := array_append(v_linhas, v_linha);
    end loop;

    update rpg9.fichas
    set pa = pa - v_custo, usos_cartas_turno = v_usos_por_carta, usos_cartas_cena = v_usos_na_cena,
        usos_categorias_turno = v_categorias_turno, revisao = revisao + 1
    where sala_id = p_sala.id and id = v_ficha.id;
    if not v_mesa.turnos_ativos then
        return rpg9.publicar_dado(p_sala.id,format(E'%s\n%s',v_ficha.nome,array_to_string(v_linhas,E'\n')));
    end if;
    return rpg9.publicar_dado(p_sala.id, format(
        E'%s · Turno %s\n%s\nNesta ação: %s PA · Restam %s/%s PA%s',
        v_ficha.nome, v_mesa.turno, array_to_string(v_linhas, E'\n'),
        v_custo, v_disponivel - v_custo, v_ficha.pa_turno,
        case when v_reservado > 0 then format(' · Proteções: %s PA reservados', v_reservado) else '' end));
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
    if not v_mestre and p_acao in ('carta', 'vez', 'avancar', 'efeito', 'encerrar_efeito', 'visibilidade_efeito',
        'criar_teste', 'liberar', 'rolar_npc', 'fechar_etapa',
        'criar_sessao', 'ativar_sessao', 'preparar_tarefa', 'nova_cena_acoes', 'categoria', 'regras_formacao', 'regras_mao', 'modo_preparo', 'modo_turnos', 'liberar_saque', 'revelar_carta', 'ocultar_carta') then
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
    if p_acao in ('vez','avancar','modo_preparo') and not exists(
        select from rpg9.mesas where sala_id=p_sala and turnos_ativos
    ) then raise exception 'A contagem de turnos está pausada.'; end if;
    case p_acao
        when 'modo_turnos' then perform rpg9.mudar_contagem(p_sala,p_dados);
        when 'liberar_saque' then v_id := rpg9.liberar_saque(p_sala,p_dados);
        when 'revelar_carta','ocultar_carta' then perform rpg9.revelar_carta(p_sala,p_acao,p_dados);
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
            perform rpg9.aplicar_efeitos_do_turno(p_sala,(p_dados->>'turno')::integer+1);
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
            delete from rpg9.cartas_em_jogo where sala_id=p_sala;
            update rpg9.fichas set usos_cartas_cena = '{}'::jsonb, revisao = revisao + 1
            where sala_id = p_sala and usos_cartas_cena <> '{}'::jsonb;
        when 'efeito', 'encerrar_efeito', 'visibilidade_efeito' then perform rpg9.controlar_efeito(p_sala, p_acao, p_dados);
        when 'criar_sessao', 'ativar_sessao' then
            v_id := rpg9.sessao_ativa(p_sala);
            if v_id is distinct from rpg9.ativar_sessao(p_sala, p_acao, p_dados) then
                delete from rpg9.cartas_em_jogo where sala_id=p_sala;
            end if;
            v_id := rpg9.sessao_ativa(p_sala);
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
    v_carta uuid;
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
                'faixas',c.faixas,'atributo',c.atributo,
                'rolar_acerto',c.rolar_acerto, 'atributo_acerto',c.atributo_acerto, 'bonus_acerto',c.bonus_acerto, 'nivel_acerto',c.nivel_acerto, 'bonus_efeito',c.bonus_efeito, 'nivel_efeito',c.nivel_efeito, 'resultado_efeito',c.resultado_efeito,
                'imagem',c.imagem,'miniatura',c.miniatura,
                'efeito_equipado',(select e.ajustes->'modificador' from rpg9.efeitos e
                    where e.sala_id=p_sala and e.carta_id=c.id and not e.fim_manual),'subtitulo',c.subtitulo,'alvo',c.alvo,'duracao',c.duracao,'basica',c.basica,'limite_uso',c.limite_uso,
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
        insert into rpg9.cartas(sala_id,codigo,nome,tipo,texto,pa,faixas,atributo,imagem,miniatura,basica,limite_uso,max_usos_turno,max_usos_cena,categoria_id,subtitulo,alvo,duracao,
            rolar_acerto, atributo_acerto, bonus_acerto, nivel_acerto, bonus_efeito, nivel_efeito, resultado_efeito)
        values(p_sala,b.codigo,b.dados->>'nome',b.dados->>'tipo',b.dados->>'texto',(b.dados->>'pa')::int,
            case when jsonb_typeof(b.dados->'faixas')='array' then array(select value::int from jsonb_array_elements_text(b.dados->'faixas')) end,
            b.dados->>'atributo',b.dados->>'imagem',b.dados->>'miniatura',coalesce((b.dados->>'basica')::boolean,false),
            coalesce(b.dados->>'limite_uso',case when (b.dados->>'pa')::integer=0 then 'livre' else 'repetir' end),
            (b.dados->>'max_usos_turno')::integer,(b.dados->>'max_usos_cena')::integer,v_categoria,b.dados->>'subtitulo',b.dados->>'alvo',b.dados->>'duracao',
            coalesce((b.dados->>'rolar_acerto')::boolean,false),b.dados->>'atributo_acerto',
            coalesce((b.dados->>'bonus_acerto')::integer,0),coalesce((b.dados->>'nivel_acerto')::boolean,false),
            coalesce((b.dados->>'bonus_efeito')::integer,0),coalesce((b.dados->>'nivel_efeito')::boolean,false),
            b.dados->>'resultado_efeito')
        on conflict(sala_id,codigo) do nothing returning id into v_carta;
        if found then
            if jsonb_typeof(b.dados->'efeito_equipado')='object' then
                perform rpg9.efeito_do_equipamento(p_sala,v_carta,b.dados->'efeito_equipado');
            end if;
            perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||p_sala::text,true);
        end if;
    else raise exception 'Operação de banco desconhecida.';
    end if;
    return null;
end;
$$;

create or replace function rpg9.importar_cartas(p_sala uuid, p_cartas jsonb) returns integer
language plpgsql security definer set search_path = '' as $$
declare
    v_sala public.salas;
    v_carta jsonb;
    v_indice integer := 0;
begin
    if not rpg9.eh_administrador() then raise exception 'Importação reservada ao administrador da plataforma.'; end if;
    v_sala := rpg9.acesso(p_sala,true);
    if v_sala.modo <> 'rpg9' or v_sala.mestre_id <> auth.uid() then
        raise exception 'Importe cartas em uma sala RPG 9 que você mestra.';
    end if;
    if jsonb_typeof(p_cartas) is distinct from 'array' or octet_length(p_cartas::text) > 140000 then
        raise exception 'Arquivo de cartas inválido ou grande demais.';
    end if;
    if jsonb_array_length(p_cartas) not between 1 and 100 then raise exception 'Envie de 1 a 100 cartas.'; end if;
    for v_carta in select value from jsonb_array_elements(p_cartas) loop
        v_indice := v_indice + 1;
        if jsonb_typeof(v_carta) is distinct from 'object' then raise exception 'Carta % inválida.', v_indice; end if;
        if v_carta - array['codigo','nome','tipo','texto','pa','faixas','atributo','publica',
            'rolar_acerto','atributo_acerto','bonus_acerto','nivel_acerto','bonus_efeito','nivel_efeito','resultado_efeito','efeito_equipado'] <> '{}'::jsonb
           or jsonb_typeof(v_carta->'codigo') is distinct from 'string'
           or jsonb_typeof(v_carta->'nome') is distinct from 'string'
           or jsonb_typeof(v_carta->'tipo') is distinct from 'string'
           or jsonb_typeof(v_carta->'texto') is distinct from 'string'
           or (v_carta ? 'publica' and jsonb_typeof(v_carta->'publica') <> 'boolean')
           or (v_carta ? 'faixas' and jsonb_typeof(v_carta->'faixas') not in ('array','null')) then
            raise exception 'Campos inválidos na carta %.', v_indice;
        end if;
        perform rpg9.salvar_carta(p_sala,v_carta);
    end loop;
    perform realtime.send('{}'::jsonb, 'rpg9_alterado', 'mesa-' || p_sala::text, true);
    return v_indice;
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
            from rpg9.efeitos e where e.sala_id=p_sala and (sala.modo<>'rpg9' or rpg9.pode_ler_efeito(sala,e))),'[]'::jsonb),
        'efeitos_alvos',coalesce((select jsonb_agg(to_jsonb(a)-'sala_id' order by a.efeito_id,a.ficha_id)
            from rpg9.efeitos_alvos a join rpg9.efeitos e on e.sala_id=a.sala_id and e.id=a.efeito_id
            join rpg9.fichas f on f.sala_id=a.sala_id and f.id=a.ficha_id
            where a.sala_id=p_sala and (mestre or f.dono_id=auth.uid())), '[]'::jsonb),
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

create or replace function rpg9.alterar_cena(p_sala uuid, p_acao text, p_dados jsonb)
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
    if jsonb_typeof(p_dados) is distinct from 'object' then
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
            select 1 from rpg9.pinos p join mesa.personagens f on f.sala_id = p.sala_id and f.id = p.ficha_id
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
        where not exists (select 1 from mesa.personagens f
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
        return rpg9.notificar_cena(p_sala,jsonb_build_object('pinos',true));
    end if;
    return null;
end;
$$;
