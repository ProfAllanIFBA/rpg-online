-- A sessão continua agrupando a aventura. Cada cena tem um canal próprio de histórico.
create table rpg9.cenas (
    id uuid primary key, sala_id uuid not null, sessao_id uuid, nome text not null check(length(trim(nome)) between 1 and 100),
    estado text not null default 'preparada' check(estado in ('preparada','aberta','encerrada')),
    turno integer not null default 1, turnos_ativos boolean not null default true, inicio_preparo integer,
    vez uuid references auth.users(id) on delete set null, revisao integer not null default 1,
    criada_em timestamptz not null default now(), unique(sala_id,id),
    foreign key(sala_id,id) references rpg9.sessoes(sala_id,id) on delete cascade,
    foreign key(sala_id,sessao_id) references rpg9.sessoes(sala_id,id) on delete cascade
);
create index cenas_por_sessao on rpg9.cenas(sala_id,sessao_id,estado);
create table rpg9.elenco (
    sala_id uuid not null, cena_id uuid not null, ficha_id uuid not null,
    participa boolean not null default true, visivel boolean not null default true,
    x integer not null check(x between 0 and 10000), y integer not null check(y between 0 and 10000),
    usos jsonb not null default '{}', reacao boolean not null default false,
    primary key(cena_id,ficha_id),
    foreign key(sala_id,cena_id) references rpg9.cenas(sala_id,id) on delete cascade,
    foreign key(sala_id,ficha_id) references rpg9.fichas(sala_id,id) on delete cascade
);
create index elenco_por_ficha on rpg9.elenco(sala_id,ficha_id) where participa;
alter table rpg9.cenas enable row level security;
alter table rpg9.elenco enable row level security;
revoke all on rpg9.cenas,rpg9.elenco from public,anon,authenticated;

alter table rpg9.midia add column cena_id uuid;
drop index rpg9.rpg9_midia_por_destino;
create unique index rpg9_midia_por_destino on rpg9.midia(sala_id,cena_id,ficha_id,estado)
    nulls not distinct where estado in ('envio','ativa');
alter table rpg9.cartas_em_jogo add column cena_id uuid references rpg9.cenas(id) on delete cascade,
    add column por_uso boolean not null default false;
alter table rpg9.cartas_em_jogo drop constraint cartas_em_jogo_pkey;
create unique index revelacao_por_cena on rpg9.cartas_em_jogo(sala_id,cena_id,ficha_id,carta_id) nulls not distinct;
alter table rpg9.vinculos add column estrutura_atual integer check(estrutura_atual between 0 and 9999),
    add column desgaste integer not null default 0 check(desgaste between 0 and 9999);
alter table rpg9.fichas add column passo integer not null default 1, add column reacao boolean not null default false;
update rpg9.fichas f set passo=m.turno from rpg9.mesas m where f.sala_id=m.sala_id;
alter table rpg9.efeitos add column cena_id uuid references rpg9.cenas(id) on delete cascade;
alter table rpg9.efeitos_alvos add column expira_passo integer;
update rpg9.efeitos_alvos a set expira_passo=e.inicio+e.duracao from rpg9.efeitos e where e.id=a.efeito_id and e.duracao is not null;
alter table rpg9.vinculos add column descartada boolean not null default false check(not descartada or no_monte),
    add column empunhada boolean not null default false, add column quantidade integer not null default 1 check(quantidade between 0 and 9999);
alter table rpg9.cartas add column uso jsonb not null default '{}';
alter table rpg9.jogadas add column redutor_forcas smallint not null default 0;
alter table rpg9.testes add column regras_grupo jsonb not null default '{}';
alter table rpg9.tarefas add column regras_grupo jsonb not null default '{}';
create table rpg9.acoes_cartas (
    id uuid primary key default gen_random_uuid(), sala_id uuid not null references public.salas(id) on delete cascade,
    cena_id uuid references rpg9.cenas(id) on delete cascade, sessao_id uuid, turno integer not null,
    ficha_id uuid not null, carta_id uuid not null, personagem text not null, nome text not null,
    custo jsonb not null, dados jsonb not null, consequencia jsonb not null,
    situacao text not null check(situacao in ('registrada','pendente','aplicada','dispensada')),
    alvos uuid[] not null default '{}', efeito_id uuid, criada_em timestamptz not null default clock_timestamp(),
    resolvida_em timestamptz, resolvida_por uuid, foreign key(sala_id,ficha_id) references rpg9.fichas(sala_id,id) on delete cascade,
    foreign key(sala_id,carta_id) references rpg9.cartas(sala_id,id) on delete cascade
);
create index acoes_cartas_por_cena on rpg9.acoes_cartas(sala_id,cena_id,sessao_id,situacao,criada_em);
alter table rpg9.acoes_cartas enable row level security;
revoke all on rpg9.acoes_cartas from public,anon,authenticated;

create function rpg9.cena_atual() returns uuid language sql stable set search_path='' as $$
    select nullif(current_setting('rpg9.cena',true),'')::uuid;
$$;
create function rpg9.chat_atual(p_sala uuid) returns uuid language sql stable set search_path='' as $$
    select coalesce(rpg9.cena_atual(),rpg9.sessao_ativa(p_sala));
$$;
create function rpg9.mesa_da_cena(p_sala uuid) returns rpg9.mesas language plpgsql stable set search_path='' as $$
declare m rpg9.mesas; c rpg9.cenas;
begin
    select * into strict m from rpg9.mesas where sala_id=p_sala;
    if rpg9.cena_atual() is not null then
        select * into strict c from rpg9.cenas where sala_id=p_sala and id=rpg9.cena_atual();
        m.turno:=c.turno; m.turnos_ativos:=c.turnos_ativos; m.inicio_turnos_cartas:=c.inicio_preparo;
    end if;
    return m;
end;
$$;
create function rpg9.vez_da_cena(p_sala public.salas) returns uuid language sql stable set search_path='' as $$
    select case when rpg9.cena_atual() is null then p_sala.turno_usuario else
        (select vez from rpg9.cenas where id=rpg9.cena_atual() and sala_id=p_sala.id) end;
$$;
create function rpg9.ficha_na_cena(p_sala uuid,p_ficha uuid) returns boolean language sql stable set search_path='' as $$
    select case when rpg9.cena_atual() is not null then exists(
        select from rpg9.elenco where cena_id=rpg9.cena_atual() and sala_id=p_sala and ficha_id=p_ficha and participa)
    else not exists(select from rpg9.elenco e join rpg9.cenas c on c.id=e.cena_id
        where e.sala_id=p_sala and e.ficha_id=p_ficha and e.participa and c.estado='aberta'
            and c.sessao_id is not distinct from rpg9.sessao_ativa(p_sala)) end;
$$;
create function rpg9.participa_cena(p_sala uuid,p_usuario uuid) returns boolean language sql stable set search_path='' as $$
    select case when rpg9.cena_atual() is not null then exists(select from rpg9.cenas c join rpg9.elenco e on e.cena_id=c.id
        join rpg9.fichas f on f.id=e.ficha_id where c.id=rpg9.cena_atual() and c.sala_id=p_sala and c.estado='aberta'
        and c.sessao_id is not distinct from rpg9.sessao_ativa(p_sala) and e.participa and f.dono_id=p_usuario)
    else not exists(select from rpg9.cenas c where c.sala_id=p_sala and c.sessao_id is not distinct from rpg9.sessao_ativa(p_sala) and c.estado='aberta') end;
$$;
create function rpg9.validar_contexto(p_sala uuid,p_cena uuid,p_usuario uuid) returns void language plpgsql set search_path='' as $$
begin
    if p_cena is not null and not exists(select from rpg9.cenas c join public.salas s on s.id=c.sala_id
        where c.id=p_cena and c.sala_id=p_sala and (s.mestre_id=p_usuario or c.estado<>'preparada')) then
        raise exception 'Esta cena ainda não está disponível.' using errcode='P0002';
    end if;
    perform set_config('rpg9.cena',coalesce(p_cena::text,''),true);
end;
$$;
create function rpg9.gerir_cena(p_sala uuid,p_acao text,p_dados jsonb) returns uuid language plpgsql set search_path='' as $$
declare c rpg9.cenas; nome text:=trim(p_dados->>'nome'); ids uuid[]; novo_estado text:=p_dados->>'estado';
begin
    if nome is null or length(nome) not between 1 and 100 then raise exception 'Dê um nome à cena (até 100 caracteres).'; end if;
    if novo_estado is null or novo_estado not in ('preparada','aberta','encerrada') then raise exception 'Escolha a situação da cena.'; end if;
    if jsonb_typeof(p_dados->'fichas') is distinct from 'array' then raise exception 'Escolha os participantes da cena.'; end if;
    ids:=array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'fichas'));
    if exists(select from unnest(ids) a(id) where not exists(select from rpg9.fichas f where f.sala_id=p_sala and f.id=a.id and f.tipo<>'modelo')) then
        raise exception 'Escolha personagens desta mesa.'; end if;
    if p_acao='criar_cena' then
        insert into rpg9.sessoes(sala_id,titulo) values(p_sala,nome) returning id into c.id;
        insert into rpg9.cenas(id,sala_id,sessao_id,nome,inicio_preparo) select c.id,p_sala,sessao_ativa_id,nome,
            case when inicio_turnos_cartas is not null then 1 end from rpg9.mesas where sala_id=p_sala returning * into c;
    else
        select * into c from rpg9.cenas where id=(p_dados->>'id')::uuid and sala_id=p_sala and revisao=(p_dados->>'revisao')::int;
        if not found then raise exception 'A cena mudou. Reabra a edição para atualizar.'; end if;
        if c.estado<>'preparada' and novo_estado='preparada' then raise exception 'Encerre a cena para guardar seu histórico.'; end if;
    end if;
    if novo_estado='aberta' and exists(select from rpg9.elenco e join rpg9.cenas outra on outra.id=e.cena_id
        where e.sala_id=p_sala and e.ficha_id=any(ids) and e.participa and outra.id<>c.id and outra.estado='aberta'
        and outra.sessao_id is not distinct from c.sessao_id) then
        raise exception 'Uma ficha está em outra cena aberta. Retire-a do elenco anterior ou encerre aquela cena.'; end if;
    update rpg9.elenco set participa=false,visivel=false,reacao=false where cena_id=c.id and participa and not(ficha_id=any(ids));
    insert into rpg9.elenco as e(sala_id,cena_id,ficha_id,x,y) select p_sala,c.id,i,1200+((n-1)%7)*1250,8000-(((n-1)/7)%7)*1050
        from unnest(ids) with ordinality a(i,n) on conflict(cena_id,ficha_id) do update set participa=true,visivel=true where not e.participa;
    update rpg9.cenas set nome=trim(p_dados->>'nome'),estado=novo_estado,revisao=revisao+1,
        vez=case when novo_estado='aberta' and exists(select from rpg9.fichas f where f.id=any(ids) and f.dono_id=vez) then vez end
        where id=c.id;
    update rpg9.sessoes set titulo=nome where id=c.id;
    return c.id;
end;
$$;

create function rpg9.validar_uso(p jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare n record; a jsonb:=p->'consequencia'; defesa jsonb:=p->'aparar';
begin
    if jsonb_typeof(p) is distinct from 'object' or p-array['custo','empunhar','reacao','destino','consequencia','aparar','cargas','estrutura','desgaste']<>'{}'
        or octet_length(p::text)>10000 then raise exception 'Configuração de uso inválida.'; end if;
    if p?'custo' then
        if jsonb_typeof(p->'custo')<>'object' then raise exception 'Informe o custo em reservas.'; end if;
        for n in select * from jsonb_each(p->'custo') loop
            if n.key not in ('FV','FM','FE') or n.value::text !~ '^[1-9][0-9]{0,3}$' then raise exception 'Informe um custo inteiro positivo em FV, FM ou FE.'; end if;
        end loop;
    end if;
    if exists(select from jsonb_each(p) kv where key in ('empunhar','reacao','cargas') and jsonb_typeof(value)<>'boolean')
        or (p?'destino' and coalesce(p->>'destino','') not in ('mao','monte','descarte','consumir')) then raise exception 'Revise as opções de uso da carta.'; end if;
    if (p?'estrutura' and coalesce((p->'estrutura')::text,'') !~ '^[1-9][0-9]{0,3}$')
        or (p?'desgaste' and (coalesce(p->>'desgaste','') not in ('faixas','defesa') or defesa is null)) then
        raise exception 'Informe estrutura positiva e configure a defesa para usar desgaste.'; end if;
    if defesa is not null and (jsonb_typeof(defesa)<>'object' or coalesce(defesa->>'atributo','') not in ('F','A','V','I','P','D','E','C','S')
        or coalesce((defesa->'bonus')::text,'0') !~ '^-?[0-9]{1,4}$' or coalesce((defesa->'pa')::text,'0') !~ '^[0-9]{1,4}$') then raise exception 'Revise o atributo, bônus e PA da defesa.'; end if;
    if a is not null then
        if jsonb_typeof(a)<>'object' or a-array['titulo','texto','ajustes','duracao','reserva_dano','publico','reaplicar']<>'{}'
            or coalesce(length(a->>'titulo'),0)>80 or coalesce(length(a->>'texto'),0)>2000
            or (a?'reserva_dano' and coalesce(a->>'reserva_dano','') not in ('FV','FM','FE'))
            or (a?'duracao' and coalesce((a->'duracao')::text,'') !~ '^[1-9][0-9]{0,3}$')
            or (a?'publico' and jsonb_typeof(a->'publico')<>'boolean') or (a?'reaplicar' and coalesce(a->>'reaplicar','') not in ('somar','renovar')) then raise exception 'Revise a consequência da carta.'; end if;
        perform rpg9.validar_ajustes(coalesce(a->'ajustes','{}'),false);
    end if;
    return p;
end;
$$;
create function rpg9.condicao(p_sala uuid,p_ficha uuid) returns jsonb language sql stable set search_path='' as $$
    select jsonb_build_object('redutor',-count(*) filter(where valor<0),'fora',coalesce(bool_or(valor<=-5),false))
    from (select (f.forcas->k->>'atual')::bigint+a.delta valor from rpg9.fichas f
        cross join unnest(array['FV','FM','FE']) k cross join lateral rpg9.ajuste_por_efeitos(p_sala,f.id,k) a
        where f.id=p_ficha and f.sala_id=p_sala) reservas;
$$;
create function rpg9.redutor(p_sala uuid,p_ficha uuid) returns integer language plpgsql stable set search_path='' as $$
declare c jsonb:=rpg9.condicao(p_sala,p_ficha);
begin
    if (c->>'fora')::boolean then raise exception 'Fora de jogo. O mestre pode ajustar as reservas da ficha.'; end if;
    return (c->>'redutor')::integer;
end;
$$;
create function rpg9.nota_forcas(p integer) returns text language sql immutable set search_path='' as $$
    select case when p<0 then rpg9.notacao_bonus(p)||' (Forças negativas)' else '' end;
$$;
create function rpg9.saldo_reserva(p_forcas jsonb,p_campo text,p_custo integer) returns void language plpgsql immutable set search_path='' as $$
begin
    if p_custo>0 and coalesce((p_forcas->p_campo->>'atual')::int,-1)<p_custo then
        raise exception '% insuficiente. Custo %; saldo %.',p_campo,p_custo,coalesce(p_forcas->p_campo->>'atual','ausente'); end if;
end;
$$;
create function rpg9.aplicar_consequencia(p_sala uuid,p_dados jsonb) returns void language plpgsql set search_path='' as $$
declare a rpg9.acoes_cartas; ids uuid[]; ajustes jsonb; reserva text; delta integer; e uuid:=gen_random_uuid(); destino text; protecao rpg9.cartas; estrutura integer; absorvido integer;
begin
    select * into a from rpg9.acoes_cartas where sala_id=p_sala and id=(p_dados->>'id')::uuid
        and cena_id is not distinct from rpg9.cena_atual() and sessao_id is not distinct from rpg9.sessao_ativa(p_sala) for update;
    if a.id is null then raise exception 'Ação indisponível nesta cena.'; end if;
    if a.situacao<>'pendente' then return; end if;
    destino:=p_dados->>'decisao';
    if destino is null or destino not in ('aplicar','dispensar') then raise exception 'Confirme o resultado da ação.'; end if;
    if destino='aplicar' then
        ids:=array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'alvos'));
        if cardinality(ids)=0 or exists(select from unnest(ids) al(id) where not exists(select from rpg9.fichas f
            where f.id=al.id and f.sala_id=p_sala and f.tipo<>'modelo' and rpg9.ficha_na_cena(p_sala,f.id))) then
            raise exception 'Escolha pelo menos um alvo desta cena.'; end if;
        ajustes:=coalesce(a.consequencia->'ajustes','{}');
        reserva:=a.consequencia->>'reserva_dano';
        if reserva is not null then
            delta:=coalesce((a.dados->>'potencia')::integer,(p_dados->>'valor_manual')::integer);
            if delta is null or delta not between 0 and 9999 then raise exception 'Informe o dano resolvido na mesa (0 a 9.999).'; end if;
            if exists(select from unnest(ids) alvo(id) join rpg9.fichas f on f.id=alvo.id where (f.forcas->reserva->>'atual') is null)
                then raise exception 'Uma ficha selecionada não possui %.',reserva; end if;
            if p_dados->>'protecao' is not null then
                if reserva<>'FV' or cardinality(ids)<>1 then raise exception 'Escolha um alvo e dano à FV para usar uma proteção.'; end if;
                select c.* into protecao from rpg9.cartas c join rpg9.vinculos v on v.carta_id=c.id join rpg9.fichas f on f.id=v.ficha_id
                  where c.id=(p_dados->>'protecao')::uuid and c.sala_id=p_sala and f.id=ids[1] and not v.no_monte and v.pronta_turno<=f.passo
                    and v.quantidade>0 and c.uso?'estrutura' and (not coalesce((c.uso->>'empunhar')::boolean,false) or v.empunhada);
                if not found then raise exception 'A proteção escolhida não está pronta para este alvo.'; end if;
                select least(coalesce(v.estrutura_atual,(protecao.uso->>'estrutura')::int),(protecao.uso->>'estrutura')::int) into estrutura
                  from rpg9.vinculos v where v.ficha_id=ids[1] and v.carta_id=protecao.id for update;
                if estrutura<=0 then raise exception 'A proteção está sem estrutura.'; end if;
                absorvido:=least(estrutura,delta); delta:=delta-absorvido;
                update rpg9.vinculos set estrutura_atual=estrutura-absorvido where ficha_id=ids[1] and carta_id=protecao.id;
                insert into rpg9.cartas_em_jogo(sala_id,cena_id,ficha_id,carta_id,por_uso) values(p_sala,rpg9.cena_atual(),ids[1],protecao.id,true)
                    on conflict(sala_id,cena_id,ficha_id,carta_id) do update set por_uso=true;
                update rpg9.fichas set revisao=revisao+1 where id=ids[1];
                a.dados:=a.dados||jsonb_build_object('protecao',protecao.nome,'absorvido',absorvido,'excedente',delta);
            end if;
            delta:=coalesce((ajustes->'imediato'->>reserva)::int,0)-delta;
            if delta<>0 then ajustes:=ajustes||jsonb_build_object('imediato',coalesce(ajustes->'imediato','{}')||jsonb_build_object(reserva,delta));
            elsif ajustes->'imediato' ? reserva then ajustes:=ajustes #- array['imediato',reserva]; end if;
            if ajustes->'imediato'='{}' then ajustes:=ajustes-'imediato'; end if;
        end if;
        if ajustes<>'{}' or a.consequencia?'titulo' or a.consequencia?'texto' then
            if a.consequencia->>'reaplicar'='renovar' then
                -- Um alvo pode receber a mesma condição de duas origens distintas. Renovar conserva os outros alvos.
                with anteriores as (
                    select h.efeito_id from rpg9.acoes_cartas h join rpg9.efeitos t on t.id=h.efeito_id
                    where h.sala_id=p_sala and h.carta_id=a.carta_id and h.ficha_id=a.ficha_id and h.situacao='aplicada'
                      and not t.fim_manual and not t.instantaneo
                ), retirados as (
                    delete from rpg9.efeitos_alvos x using anteriores h where x.efeito_id=h.efeito_id
                        and x.ficha_id=any(ids) returning x.efeito_id
                )
                update rpg9.efeitos t set fim_manual=true where t.id in (select efeito_id from retirados)
                    and not exists(select from rpg9.efeitos_alvos x where x.efeito_id=t.id and not(x.ficha_id=any(ids)));
            end if;
            perform rpg9.controlar_efeito(p_sala,'efeito',(a.consequencia-array['reserva_dano','reaplicar'])||jsonb_build_object('id',e,
                'titulo',coalesce(nullif(a.consequencia->>'titulo',''),a.nome),'ajustes',ajustes,'alvos',to_jsonb(ids)));
        else e:=null; end if;
    end if;
    update rpg9.acoes_cartas set situacao=case when destino='aplicar' then 'aplicada' else 'dispensada' end,
        dados=a.dados,alvos=coalesce(ids,'{}'),efeito_id=case when destino='aplicar' then e end,resolvida_em=now(),resolvida_por=auth.uid() where id=a.id;
    perform rpg9.publicar_dado(p_sala,format('%s · %s',a.nome,case when destino='aplicar' then 'Consequência confirmada · '||
        (select string_agg(nome,', ' order by nome) from rpg9.fichas where id=any(ids)) else 'Sem consequência para o alvo' end||
        case when protecao.id is not null then format(' · %s absorveu %s. Estrutura %s. Dano à FV %s.',protecao.nome,absorvido,estrutura-absorvido,a.dados->>'excedente') else '' end));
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
        select from rpg9.fichas f where f.sala_id=p_sala and f.id=ids.id and f.tipo in ('jogador','npc') and rpg9.ficha_na_cena(p_sala,f.id)
    )) then raise exception 'Selecione fichas de personagens ou NPCs desta sala.'; end if;
    if ajustes_efeito<>'{}' and cardinality(alvos)=0 then
        raise exception 'Selecione pelo menos um alvo para o ajuste numérico.';
    end if;
    mesa:=rpg9.mesa_da_cena(p_sala);

    instante := ajustes_efeito ? 'imediato' and not (ajustes_efeito ?| array['modificador','por_turno']);
    if instante then duracao_efeito := null; end if;
    insert into rpg9.efeitos(id,sala_id,numero,titulo,texto,inicio,duracao,publico,instantaneo,ajustes,cena_id)
    values(id_efeito,p_sala,rpg9.proximo_efeito(p_sala),titulo_efeito,texto_efeito,mesa.turno,duracao_efeito,visivel,instante,ajustes_efeito,rpg9.cena_atual());
    insert into rpg9.efeitos_alvos(sala_id,efeito_id,ficha_id,expira_passo) select p_sala,id_efeito,f.id,f.passo+duracao_efeito from rpg9.fichas f where f.id=any(alvos);
    if ajustes_efeito ? 'imediato' then
        foreach alvo in array alvos loop
            perform rpg9.alterar_atuais(p_sala,alvo,ajustes_efeito->'imediato');
        end loop;
    end if;
end;
$$;

create or replace function rpg9.aplicar_efeitos_do_turno(p_sala uuid,p_turno integer)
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
            join rpg9.fichas f on f.id=a.ficha_id
            cross join lateral jsonb_each_text(e.ajustes->'por_turno') n
            where e.sala_id=p_sala and not e.fim_manual and rpg9.ficha_na_cena(p_sala,f.id) and (a.expira_passo is null or f.passo<=a.expira_passo)
            group by a.ficha_id,n.key
        ) totais group by ficha_id
    loop
        perform rpg9.alterar_atuais(p_sala,registro.ficha_id,registro.ajustes);
    end loop;
end;
$$;

create or replace function rpg9.efeitos_ativos_da_ficha(p_sala uuid,p_ficha uuid)
returns setof rpg9.efeitos language sql stable set search_path = '' as $$
    select e.* from rpg9.efeitos_alvos a
    join rpg9.efeitos e on e.sala_id=a.sala_id and e.id=a.efeito_id
    join rpg9.fichas f on f.id=a.ficha_id
    where a.sala_id=p_sala and a.ficha_id=p_ficha and not e.fim_manual and not e.instantaneo and (a.expira_passo is null or f.passo<a.expira_passo)
    union all
    select e.* from rpg9.vinculos v
    join rpg9.efeitos e on e.sala_id=v.sala_id and e.carta_id=v.carta_id and not e.fim_manual
    join rpg9.fichas f on f.id=v.ficha_id join rpg9.cartas c on c.id=v.carta_id
    where v.sala_id=p_sala and v.ficha_id=p_ficha and not v.no_monte and v.pronta_turno<=f.passo and (not coalesce((c.uso->>'empunhar')::boolean,false) or v.empunhada);
$$;

create or replace function rpg9.alterar_atuais(p_sala uuid,p_ficha uuid,p_ajustes jsonb)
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
                if ajuste.value::bigint>0 and (novas_forcas->ajuste.key->>'maximo') is not null then
                    novo:=least(novo,greatest(atual,(novas_forcas->ajuste.key->>'maximo')::bigint));
                end if;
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

create or replace function rpg9.cartas_da_ficha(p_sala uuid, p_ficha uuid, p_mestre boolean)
returns jsonb language sql stable set search_path = '' as $$
    select coalesce(jsonb_agg(c.id order by lower(c.nome)), '[]'::jsonb)
    from rpg9.vinculos v join rpg9.cartas c on c.sala_id = v.sala_id and c.id = v.carta_id
    where v.sala_id = p_sala and v.ficha_id = p_ficha and not c.basica
        and not v.no_monte and v.pronta_turno <= (select passo from rpg9.fichas where id=v.ficha_id)
      and (p_mestre or rpg9.ficha_tem_carta(p_sala,p_ficha,c.id));
$$;

create or replace function rpg9.pa_de_protecao(p_sala uuid, p_ficha uuid)
returns bigint language sql stable set search_path = '' as $$
    select coalesce(sum(c.pa), 0)
    from rpg9.vinculos v
    join rpg9.cartas c on c.sala_id = v.sala_id and c.id = v.carta_id
    where v.sala_id = p_sala and v.ficha_id = p_ficha
        and c.tipo = 'Proteção'
        and not v.no_monte and v.pronta_turno <= (select passo from rpg9.fichas where id=v.ficha_id) and (not coalesce((c.uso->>'empunhar')::boolean,false) or v.empunhada);
$$;

create or replace function rpg9.puxar_do_monte(p_sala uuid,p_ficha uuid,p_movimento integer,p_pronta integer)
returns uuid language plpgsql set search_path = '' as $$
declare
    ficha rpg9.fichas;
    carta uuid;
    espaco bigint;
begin
    select * into ficha from rpg9.fichas where sala_id=p_sala and id=p_ficha
        and (tipo='npc' or (tipo='jogador' and formacao_confirmada));
    if not found or (select count(*) from rpg9.vinculos v where v.ficha_id=p_ficha and not v.no_monte)>=(select max_cartas_mao from rpg9.mesas where sala_id=p_sala) or (p_movimento is not null and ficha.ultima_troca_cartas=p_movimento) then return null; end if;
    if ficha.tipo='jogador' then
        espaco := rpg9.limite_mao(p_sala,ficha.nivel)-rpg9.custo_cartas(p_sala,ficha.id,true);
    end if;
    select c.id into carta from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
    where v.sala_id=p_sala and v.ficha_id=ficha.id and v.no_monte and not v.descartada and v.quantidade>0 and not c.basica
        and (espaco is null or coalesce(c.pa,0)<=espaco)
        and (c.tipo<>'Proteção' or coalesce((c.uso->>'empunhar')::boolean,false) or coalesce((select m.max_equipadas>(
            select count(*) from rpg9.vinculos e join rpg9.cartas t on t.id=e.carta_id where e.ficha_id=p_ficha and not e.no_monte
            and ((e.empunhada and coalesce((t.uso->>'empunhar')::boolean,false)) or (t.tipo='Proteção' and not coalesce((t.uso->>'empunhar')::boolean,false)))) from rpg9.mesas m where m.sala_id=p_sala),true))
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
    mesa:=rpg9.mesa_da_cena(p_sala);
    if not mesa.turnos_ativos or mesa.modo_monte<>'intervalo' or mesa.inicio_turnos_cartas is null
        or mesa.sorteio_intervalo is null
        or (mesa.turno-mesa.inicio_turnos_cartas) % mesa.sorteio_intervalo<>0 then return; end if;
    for ficha in select id from rpg9.fichas where sala_id=p_sala and tipo<>'modelo' and rpg9.ficha_na_cena(p_sala,id) loop
        perform rpg9.puxar_do_monte(p_sala,ficha,(select passo-1 from rpg9.fichas where id=ficha),(select passo from rpg9.fichas where id=ficha));
    end loop;
end;
$$;

create or replace function rpg9.liberar_saque(p_sala uuid,p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    ficha uuid := (p_dados->>'ficha_id')::uuid;
    mesa rpg9.mesas;
    carta uuid;
    por_turnos boolean;
begin
    mesa:=rpg9.mesa_da_cena(p_sala);
    if mesa.modo_monte<>'mestre' then raise exception 'Escolha Sorteio liberado pelo mestre nas Regras da Mão.'; end if;
    if mesa.turno is distinct from (p_dados->>'turno')::integer then
        raise exception 'O turno mudou. Abra o saque novamente.';
    end if;
    if not exists(select from rpg9.fichas f where f.sala_id=p_sala and f.id=ficha
        and f.revisao=(p_dados->>'revisao')::integer) then
        raise exception 'A ficha mudou. Abra o saque novamente.';
    end if;
    if not rpg9.ficha_na_cena(p_sala,ficha) then raise exception 'Escolha uma ficha desta cena.'; end if;
    select passo into mesa.turno from rpg9.fichas where id=ficha;
    por_turnos := mesa.turnos_ativos and mesa.inicio_turnos_cartas is not null;
    carta := rpg9.puxar_do_monte(p_sala,ficha,case when por_turnos then mesa.turno end,
        case when por_turnos then mesa.turno+1 else mesa.turno end);
    if carta is null then raise exception 'Não há carta que caiba na Mão ou a ficha já fez sua troca neste turno.'; end if;
    return carta;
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
    rascunho boolean; recebedor rpg9.fichas;
begin
    select * into ficha from rpg9.fichas f where f.sala_id=p_sala.id and f.id=(p_dados->>'ficha_id')::uuid
        and (mestre or f.dono_id=auth.uid());
    if not found then raise exception 'Você não pode editar esta ficha.'; end if;
    select * into carta from rpg9.cartas c where c.sala_id=p_sala.id and c.id=(p_dados->>'carta_id')::uuid and not c.basica;
    if not found then raise exception 'Carta indisponível nesta mesa.'; end if;
    mesa:=rpg9.mesa_da_cena(p_sala.id);
    rascunho := ficha.tipo='jogador' and not ficha.formacao_confirmada;
    por_turno := mesa.turnos_ativos and mesa.inicio_turnos_cartas is not null and not rascunho and ficha.tipo<>'modelo';
    select * into vinculo from rpg9.vinculos where ficha_id=ficha.id and carta_id=carta.id;
    if exists(select from rpg9.bloqueios_cartas where ficha_id=ficha.id and carta_id=carta.id)
        or (not mestre and not rpg9.ficha_tem_carta(p_sala.id,ficha.id,carta.id)) then
        raise exception 'Esta carta não foi disponibilizada para esta ficha.';
    end if;

    if acao='reparar' then
        if not mestre or vinculo.carta_id is null or not(carta.uso?'estrutura' or carta.uso?'desgaste') then raise exception 'Escolha um equipamento da ficha.'; end if;
        if carta.uso?'estrutura' and coalesce((p_dados->>'estrutura')::int,-1) not between 0 and (carta.uso->>'estrutura')::int
          or coalesce((p_dados->>'desgaste')::int,0) not between 0 and 9999 then raise exception 'Confira a estrutura e o desgaste.'; end if;
        update rpg9.vinculos set estrutura_atual=case when carta.uso?'estrutura' then (p_dados->>'estrutura')::int end,
            desgaste=coalesce((p_dados->>'desgaste')::int,0) where ficha_id=ficha.id and carta_id=carta.id;
    elsif acao='transferir' then
        if not mestre or vinculo.carta_id is null or vinculo.quantidade=0 or ficha.tipo='modelo' then raise exception 'Somente o mestre pode transferir um item possuído.'; end if;
        select * into recebedor from rpg9.fichas f where f.id=(p_dados->>'destino')::uuid and f.sala_id=p_sala.id and f.tipo<>'modelo' and f.id<>ficha.id;
        if not found or exists(select from rpg9.vinculos where ficha_id=recebedor.id and carta_id=carta.id and (quantidade>0 or not descartada))
           or exists(select from rpg9.bloqueios_cartas where ficha_id=recebedor.id and carta_id=carta.id)
           or (not ficha.formacao_confirmada and ficha.tipo='jogador') or (not recebedor.formacao_confirmada and recebedor.tipo='jogador') then
            raise exception 'Escolha outra ficha formada que possa receber o item e ainda não o possua.'; end if;
        insert into rpg9.destinos_carta(sala_id,ficha_id,carta_id) values(p_sala.id,recebedor.id,carta.id) on conflict do nothing;
        insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte,quantidade,estrutura_atual,desgaste)
        values(p_sala.id,recebedor.id,carta.id,true,vinculo.quantidade,vinculo.estrutura_atual,vinculo.desgaste)
        on conflict(ficha_id,carta_id) do update set no_monte=true,descartada=false,empunhada=false,pronta_turno=0,
            quantidade=excluded.quantidade,estrutura_atual=excluded.estrutura_atual,desgaste=excluded.desgaste;
        update rpg9.vinculos set no_monte=true,descartada=true,quantidade=0,empunhada=false,pronta_turno=0
        where ficha_id=ficha.id and carta_id=carta.id;
        update rpg9.fichas set revisao=revisao+1 where id=recebedor.id;
    elsif acao='quantidade' then
        if not mestre or (p_dados->>'quantidade') is null or (p_dados->>'quantidade')::int not between 0 and 9999 or vinculo.carta_id is null then
            raise exception 'O mestre pode ajustar as doses de uma carta possuída.'; end if;
        update rpg9.vinculos set quantidade=(p_dados->>'quantidade')::int where ficha_id=ficha.id and carta_id=carta.id;
    elsif acao in ('empunhar','desequipar') then
        if not coalesce((carta.uso->>'empunhar')::boolean,false) or vinculo.carta_id is null or vinculo.no_monte or vinculo.pronta_turno>ficha.passo then
            raise exception 'Escolha um equipamento pronto na Mão.'; end if;
        update rpg9.vinculos set empunhada=(acao='empunhar') where ficha_id=ficha.id and carta_id=carta.id;
    elsif acao='retirar' and rascunho then
        delete from rpg9.vinculos where ficha_id=ficha.id and carta_id=carta.id;
    elsif acao='receber' then
        insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte)
        values(p_sala.id,ficha.id,carta.id,true) on conflict do nothing;
    elsif acao in ('preparar','guardar','descartar','recuperar') then
        if acao='recuperar' and (vinculo.carta_id is null or not vinculo.descartada or vinculo.quantidade=0) then raise exception 'Escolha uma carta disponível no descarte.'; end if;
        if acao='preparar' and (vinculo.descartada or vinculo.quantidade=0) then raise exception 'Use Recuperar para uma carta disponível no descarte.'; end if;
        if acao='preparar' and not rascunho and ficha.tipo<>'modelo' then
            if mesa.modo_monte in ('mestre','intervalo') then
                raise exception 'Esta mesa usa sorteio para preparar cartas do Monte.';
            end if;
            if mesa.modo_monte='escolha_mestre' and not mestre then
                raise exception 'O mestre escolhe as cartas do Monte nesta mesa.';
            end if;
        end if;
        if acao in ('guardar','descartar') and (vinculo.carta_id is null or vinculo.no_monte) then
            raise exception 'A carta já está fora da mão.';
        end if;
        if acao='preparar' and vinculo.no_monte=false then raise exception 'A carta já está na mão.'; end if;
        if por_turno then
            if p_dados ? 'turno' and mesa.turno is distinct from (p_dados->>'turno')::integer then
                raise exception 'O turno mudou. Confira a ficha antes de trocar.';
            end if;
            if ficha.ultima_troca_cartas=ficha.passo then raise exception 'Esta ficha já trocou uma carta neste turno.'; end if;
            if not mestre and p_sala.turno_usuario is not null and p_sala.turno_usuario<>auth.uid() then
                raise exception 'Aguarde a sua vez para trocar uma carta.';
            end if;
        end if;
        insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte,pronta_turno)
        values(p_sala.id,ficha.id,carta.id,acao in ('guardar','descartar'),
            case when por_turno and acao in ('preparar','recuperar') then ficha.passo+1 else 0 end)
        on conflict(ficha_id,carta_id) do update
        set no_monte=excluded.no_monte,pronta_turno=excluded.pronta_turno,descartada=(acao='descartar'),empunhada=false;
        if por_turno then update rpg9.fichas set ultima_troca_cartas=ficha.passo where id=ficha.id; end if;
    else
        raise exception 'Escolha um movimento válido para a carta.';
    end if;
    perform rpg9.conferir_cartas(p_sala.id,ficha.id);
    update rpg9.fichas set revisao=revisao+1 where id=ficha.id;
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
        uso=case when p_dados ? 'uso' then rpg9.validar_uso(p_dados->'uso') else uso end,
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
                'uso',c.uso,'faixas',c.faixas,'atributo',c.atributo,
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
            update rpg9.cartas set uso=rpg9.validar_uso(coalesce(b.dados->'uso','{}')) where id=v_carta;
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
    if jsonb_typeof(p_cartas) is distinct from 'array' or octet_length(p_cartas::text) > 900000 then
        raise exception 'Arquivo de cartas inválido ou grande demais.';
    end if;
    if jsonb_array_length(p_cartas) not between 1 and 100 then raise exception 'Envie de 1 a 100 cartas.'; end if;
    for v_carta in select value from jsonb_array_elements(p_cartas) loop
        v_indice := v_indice + 1;
        if jsonb_typeof(v_carta) is distinct from 'object' then raise exception 'Carta % inválida.', v_indice; end if;
        if v_carta - array['codigo','nome','tipo','texto','pa','faixas','atributo','publica',
            'rolar_acerto','atributo_acerto','bonus_acerto','nivel_acerto','bonus_efeito','nivel_efeito','resultado_efeito','efeito_equipado','uso','subtitulo','alvo','duracao','max_usos_turno','max_usos_cena','categoria_id','limite_uso','basica','inicial','imagem','miniatura'] <> '{}'::jsonb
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

create or replace function rpg9.parcela_carta(
    p_ficha rpg9.fichas, p_base integer, p_atributo text,
    p_bonus integer, p_somar_nivel boolean, p_ajuste integer, p_redutor integer, p_piso boolean
)
returns jsonb language plpgsql stable set search_path = '' as $$
declare
    atributo integer := coalesce((p_ficha.atuais->>p_atributo)::integer,(p_ficha.atributos->>p_atributo)::integer,0);
    nivel integer := case when p_somar_nivel then p_ficha.nivel else 0 end;
    efeitos record; total bigint;
begin
    select * into efeitos from rpg9.ajuste_por_efeitos(p_ficha.sala_id,p_ficha.id,p_atributo);
    total:=p_base::bigint+atributo+p_bonus+nivel+p_ajuste+efeitos.delta+p_redutor;
    if p_piso then total:=greatest(0,total); end if;
    return jsonb_build_object('total',total,'texto',format('%s%s%s%s%s%s%s = %s',p_base,
        case when p_atributo is not null then rpg9.notacao_bonus(atributo) || format(' (%s atual)',p_atributo) else '' end,
        case when p_bonus<>0 then rpg9.notacao_bonus(p_bonus) else '' end,
        case when p_somar_nivel then rpg9.notacao_bonus(nivel) || ' (nível)' else '' end,
        case when p_ajuste<>0 then rpg9.notacao_bonus(p_ajuste) || ' (ajuste)' else '' end,
        rpg9.notacao_efeitos(efeitos.delta,efeitos.numeros),
        rpg9.nota_forcas(p_redutor),total));
end;
$$;

create or replace function rpg9.dados_da_carta(p_carta rpg9.cartas,p_ficha rpg9.fichas,p_ajuste integer)
returns jsonb language plpgsql set search_path = '' as $$
declare
    dado_acerto integer;
    dado_efeito integer;
    base integer;
    rotulo text;
    resultado text := ''; acerto jsonb; efeito jsonb; redutor integer:=rpg9.redutor(p_ficha.sala_id,p_ficha.id); faixa integer;
begin
    if p_ajuste not between -9999 and 9999 or (not p_carta.rolar_acerto and p_carta.faixas is null) then
        raise exception 'Rolagem ou ajuste inválido para esta carta.';
    end if;
    if p_carta.rolar_acerto then
        dado_acerto := floor(random()*10)::integer+1;
        acerto:=rpg9.parcela_carta(p_ficha,dado_acerto,p_carta.atributo_acerto,
            p_carta.bonus_acerto,p_carta.nivel_acerto,case when p_carta.faixas is null then p_ajuste else 0 end,redutor,false);
        resultado:=' · Acerto · d10: '||(acerto->>'texto');
    end if;
    if p_carta.faixas is not null then
        dado_efeito := floor(random()*10)::integer+1;
        faixa:=greatest(1,dado_efeito+redutor);
        base:=p_carta.faixas[case when faixa<=3 then 1 when faixa<=7 then 2 else 3 end];
        efeito:=rpg9.parcela_carta(p_ficha,base,p_carta.atributo,p_carta.bonus_efeito,p_carta.nivel_efeito,p_ajuste,0,true);
        rotulo := case
            when p_carta.resultado_efeito='dano' then 'Dano'
            when p_carta.resultado_efeito='efeito' then 'Efeito'
            when p_carta.tipo='Arma' then 'Dano'
            else 'Potência' end;
        resultado := resultado || format(' · d10 %s: %s · %s%s: %s',
            case when rotulo='Dano' then 'de dano' else 'de efeito' end, dado_efeito::text || case when redutor<0 then rpg9.nota_forcas(redutor)||' → '||faixa else '' end, rotulo,
            case when p_carta.rolar_acerto then ' (se acertar)' else '' end,
            (efeito->>'texto'));
    end if;
    return jsonb_strip_nulls(jsonb_build_object('texto',resultado,'d10_acerto',dado_acerto,'acerto',acerto->'total','d10_efeito',dado_efeito,'faixa',faixa,'potencia',efeito->'total','redutor',redutor));
end;
$$;

create or replace function rpg9.rolagem_da_carta(p_carta rpg9.cartas,p_ficha rpg9.fichas,p_ajuste integer)
returns text language plpgsql set search_path = '' as $$
begin return rpg9.dados_da_carta(p_carta,p_ficha,p_ajuste)->>'texto'; end;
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
    v_reacao boolean:=coalesce((p_dados->>'reagir')::boolean,false);
    v_aparar boolean; v_dados jsonb; v_consequencia jsonb; v_custos jsonb:='{}'; v_vez uuid;
    equipamento rpg9.vinculos; parcela record; total integer; q integer; destino text; autorizada boolean;
begin
    v_vez:=p_sala.turno_usuario;
    if not v_mestre and (p_sala.dado_modo = 'bloqueado' or
        (p_sala.dado_modo = 'individual' and not exists (
            select 1 from public.participantes where sala_id = p_sala.id
                and usuario_id = auth.uid() and dado_autorizado
        )) or (not v_reacao and v_vez is not null and v_vez <> auth.uid())) then
        raise exception 'Aguarde o mestre liberar a ação para você.';
    end if;
    v_mesa:=rpg9.mesa_da_cena(p_sala.id);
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

    perform rpg9.redutor(p_sala.id,v_ficha.id);
    if not rpg9.ficha_na_cena(p_sala.id,v_ficha.id) then raise exception 'Escolha quem participa desta cena.'; end if;
    if v_reacao and not v_mestre then
        autorizada:=case when rpg9.cena_atual() is null then v_ficha.reacao else
            (select e.reacao from rpg9.elenco e where e.cena_id=rpg9.cena_atual() and e.ficha_id=v_ficha.id and e.participa) end;
        if not coalesce(autorizada,false) then raise exception 'Aguarde autorização para reagir.'; end if;
    end if;
    if v_reacao and jsonb_array_length(p_dados->'acoes')<>1 then raise exception 'Escolha uma carta para a reação.'; end if;
    v_reservado := case when v_mesa.turnos_ativos then rpg9.pa_de_protecao(p_sala.id, v_ficha.id) else 0 end;
    v_disponivel := greatest(0, v_ficha.pa - v_reservado);
    v_usos_por_carta := v_ficha.usos_cartas_turno;
    v_usos_na_cena := case when rpg9.cena_atual() is null then v_ficha.usos_cartas_cena else
        (select usos from rpg9.elenco where cena_id=rpg9.cena_atual() and ficha_id=v_ficha.id) end;
    v_categorias_turno := v_ficha.usos_categorias_turno;
    for v_acao in select a.value from jsonb_array_elements(p_dados->'acoes') with ordinality a order by a.ordinality loop
        select c.* into v_carta from rpg9.cartas c
        where c.sala_id = p_sala.id and c.id = (v_acao->>'id')::uuid and (
            (c.basica and rpg9.pode_usar_basica(p_sala.id, v_ficha.id, c.id))
            or (not c.basica and exists (select from rpg9.vinculos v where v.sala_id = c.sala_id
                and v.carta_id = c.id and v.ficha_id = v_ficha.id
                and not v.no_monte and v.pronta_turno <= v_ficha.passo and v.quantidade>0 and (not coalesce((c.uso->>'empunhar')::boolean,false) or v.empunhada))
                and (v_mestre or rpg9.ficha_tem_carta(p_sala.id, v_ficha.id, c.id)))
        );
        if not found or (v_mesa.turnos_ativos and v_carta.pa is null and not(v_reacao and v_carta.uso?'aparar')) then
            raise exception 'Selecione ações disponíveis com custo em PA definido.';
        end if;
        if v_carta.revisao is distinct from (v_acao->>'revisao')::integer then
            raise exception 'Uma carta selecionada mudou. Abra o seletor novamente.';
        end if;
        select * into equipamento from rpg9.vinculos where ficha_id=v_ficha.id and carta_id=v_carta.id;
        if coalesce(equipamento.estrutura_atual,(v_carta.uso->>'estrutura')::int)=0 then raise exception '% está sem estrutura.',v_carta.nome; end if;
        if v_carta.uso->>'desgaste'='faixas' and coalesce(equipamento.desgaste,0)>0 then
            v_carta.faixas:=array(select greatest(0,valor-equipamento.desgaste) from unnest(v_carta.faixas) with ordinality f(valor,n) order by n);
            if v_carta.faixas[2]=0 then raise exception '% precisa de reparo.',v_carta.nome; end if;
        end if;
        v_aparar:=v_reacao and v_carta.uso?'aparar';
        if v_reacao and not v_aparar and not coalesce((v_carta.uso->>'reacao')::boolean,false) then raise exception 'Esta carta não possui reação.'; end if;
        if v_aparar then
            v_carta.pa:=coalesce((v_carta.uso->'aparar'->>'pa')::int,0); v_carta.faixas:=null;
            v_carta.rolar_acerto:=true; v_carta.atributo_acerto:=v_carta.uso->'aparar'->>'atributo';
            v_carta.bonus_acerto:=coalesce((v_carta.uso->'aparar'->>'bonus')::int,0); v_carta.nivel_acerto:=false;
            if v_carta.uso->>'desgaste'='defesa' and coalesce(equipamento.desgaste,0)>0 then
                v_carta.bonus_acerto:=greatest(0,v_carta.bonus_acerto-equipamento.desgaste); end if;
            v_carta.categoria_id:='defesa'; v_carta.limite_uso:='livre';
        end if;
        if not v_reacao and v_carta.tipo = 'Proteção' and v_carta.pa > 0 then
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

        v_dados:='{}'; v_consequencia:=case when v_aparar then '{}'::jsonb else coalesce(v_carta.uso->'consequencia','{}') end;
        for parcela in select * from jsonb_each_text(case when v_aparar then '{}'::jsonb else coalesce(v_carta.uso->'custo','{}') end) loop
            total:=coalesce((v_custos->>parcela.key)::int,0)+parcela.value::int;
            perform rpg9.saldo_reserva(v_ficha.forcas,parcela.key,total);
            v_custos:=v_custos||jsonb_build_object(parcela.key,total);
        end loop;
        v_resumo := regexp_replace(trim(v_carta.texto), '[[:space:]]+', ' ', 'g');
        if char_length(v_resumo) > 160 then
            v_resumo := left(v_resumo, 157) || '…';
        end if;
        v_linha := case when v_mesa.turnos_ativos then format('• %s (%s PA%s) · %s', v_carta.nome, v_custo_carta,
            case when v_usos > 0 then format(' · %sº uso', v_usos + 1) else '' end, v_resumo)
            else format('• %s · %s',v_carta.nome,v_resumo) end;
        if coalesce((v_acao->>'rolar')::boolean, false) then
            v_dados:=rpg9.dados_da_carta(v_carta,v_ficha,coalesce((v_acao->>'bonus')::integer,0));
            v_linha:=v_linha||(v_dados->>'texto');
            if v_aparar and v_carta.uso?'desgaste' and (v_dados->>'d10_acerto')::int=1 and equipamento.carta_id is not null then
                update rpg9.vinculos set desgaste=least(9999,desgaste+1) where ficha_id=v_ficha.id and carta_id=v_carta.id returning desgaste into q;
                v_dados:=v_dados||jsonb_build_object('desgaste',q); v_linha:=v_linha||' · Desgaste do equipamento: '||q;
            end if;
        end if;
        if v_reacao then v_linha:=v_linha||case when v_aparar then ' · Aparar' else ' · Reação' end; end if;
        insert into rpg9.cartas_em_jogo(sala_id,cena_id,ficha_id,carta_id,por_uso) values(p_sala.id,rpg9.cena_atual(),v_ficha.id,v_carta.id,true)
            on conflict(sala_id,cena_id,ficha_id,carta_id) do update set por_uso=true;
        insert into rpg9.acoes_cartas(sala_id,cena_id,sessao_id,turno,ficha_id,carta_id,personagem,nome,custo,dados,consequencia,situacao)
            values(p_sala.id,rpg9.cena_atual(),v_mesa.sessao_ativa_id,v_mesa.turno,v_ficha.id,v_carta.id,v_ficha.nome,v_carta.nome,
            jsonb_build_object('PA',coalesce(v_custo_carta,0))||case when v_aparar then '{}'::jsonb else coalesce(v_carta.uso->'custo','{}') end,
            v_dados||jsonb_build_object('reacao',v_reacao),v_consequencia,case when v_consequencia='{}' then 'registrada' else 'pendente' end);
        destino:=case when v_aparar then 'mao' else coalesce(v_carta.uso->>'destino','mao') end;
        if not v_carta.basica then
            if destino='consumir' or (not v_aparar and coalesce((v_carta.uso->>'cargas')::boolean,false)) then
                update rpg9.vinculos set quantidade=quantidade-1 where ficha_id=v_ficha.id and carta_id=v_carta.id and quantidade>0 returning quantidade into q;
                if not found then raise exception 'Sem doses ou cargas de %.',v_carta.nome; end if;
                v_linha:=v_linha||format(' · Restam %s carga(s)',q);
                if q=0 and destino='consumir' then destino:='descarte'; end if;
            end if;
            if destino in ('monte','descarte') then
                update rpg9.vinculos set no_monte=true,descartada=(destino='descarte'),empunhada=false,pronta_turno=0
                where ficha_id=v_ficha.id and carta_id=v_carta.id;
            end if;
        end if;
        v_linhas := array_append(v_linhas, v_linha);
    end loop;

    if v_custos<>'{}' then
        perform rpg9.alterar_atuais(p_sala.id,v_ficha.id,(select jsonb_object_agg(key,-value::int) from jsonb_each_text(v_custos)));
        v_linhas:=array_append(v_linhas,'Custo ao usar · '||(select string_agg(value||' '||key,', ' order by key) from jsonb_each_text(v_custos)));
    end if;
    if rpg9.cena_atual() is not null then update rpg9.elenco set usos=v_usos_na_cena,reacao=case when v_reacao then false else reacao end
        where cena_id=rpg9.cena_atual() and ficha_id=v_ficha.id; end if;
    update rpg9.fichas
    set reacao=case when v_reacao and rpg9.cena_atual() is null then false else reacao end,pa = pa - v_custo, usos_cartas_turno = v_usos_por_carta, usos_cartas_cena = case when rpg9.cena_atual() is null then v_usos_na_cena else usos_cartas_cena end,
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

create or replace function rpg9.rolar_avulso(p_sala public.salas, p_dados jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $$
declare
    v_dado integer; redutor integer;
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
    if not v_mestre and v_ficha is null then select id into v_ficha from rpg9.fichas where sala_id=p_sala.id and dono_id=auth.uid(); end if;
    if not v_mestre and exists(select from rpg9.fichas where id=v_ficha and not formacao_confirmada and dono_id=auth.uid()) then raise exception 'Confirme a formação da ficha antes de jogar.'; end if;
    if v_ficha is not null and not rpg9.ficha_na_cena(p_sala.id,v_ficha) then raise exception 'Escolha uma ficha participante da cena.'; end if;
    if v_carta_id is not null then raise exception 'Use o botão Usar carta para rolar com uma carta.'; else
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
        redutor:=rpg9.redutor(p_sala.id,v_ficha);
        v_dado := floor(random() * 10)::integer + 1;
        if v_atributo is null then
            v_texto := format('🎲 %s1d10 → %s%s = %s',
                coalesce(v_personagem.nome || ' · ', ''),
                v_dado, rpg9.notacao_bonus(v_bonus)||rpg9.nota_forcas(redutor), v_dado + v_bonus+redutor);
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
                rpg9.notacao_efeitos(efeitos.delta,efeitos.numeros)||rpg9.nota_forcas(redutor),
                v_dado::bigint + v_valor_atual + v_bonus + efeitos.delta+redutor);
        end if;
    end if;
    return rpg9.publicar_dado(p_sala.id, v_texto);
end;
$$;

create or replace function rpg9.publicar_dado(p_sala uuid, p_conteudo text)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_evento public.eventos;
begin
    insert into public.eventos (sala, jogador, tipo, conteudo, usuario_id, sessao_rpg9_id)
    select p_sala::text, p.nome, 'dado', p_conteudo, auth.uid(), rpg9.chat_atual(p_sala)
    from public.participantes p where p.sala_id = p_sala and p.usuario_id = auth.uid()
    returning * into strict v_evento;
    return to_jsonb(v_evento);
end;
$$;

create or replace function rpg9.teste_aberto(p_sala uuid, p_dados jsonb)
returns rpg9.testes language plpgsql set search_path = '' as $$
declare
    v_teste rpg9.testes;
begin
    select * into v_teste from rpg9.testes
    where sala_id = p_sala and id = (p_dados->>'teste_id')::uuid
      and sessao_id is not distinct from rpg9.chat_atual(p_sala)
      and situacao = 'aberto' and etapa = (p_dados->>'etapa')::integer;
    if not found then
        raise exception 'Essa etapa já mudou ou é de outra sessão. Confira o estado do teste.';
    end if;
    return v_teste;
end;
$$;

create function rpg9.validar_grupo(p jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
begin
    if jsonb_typeof(p) is distinct from 'object' or p-array['todos','automatico','somar','maximo','minimo','insistencia']<>'{}' or exists(
        select from jsonb_each(p) q where (key in ('todos','automatico','somar') and jsonb_typeof(value)<>'boolean')
            or (key in ('maximo','minimo','insistencia') and value::text !~ '^[1-9][0-9]{0,3}$')
    ) then raise exception 'Revise as regras e limites do teste de grupo.'; end if;
    return p;
end; $$;

create or replace function rpg9.preparar_tarefa(p_sala uuid, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_id uuid;
    v_titulo text := btrim(coalesce(p_dados->>'titulo', ''), E' \t\r\n');
begin
    if char_length(v_titulo) not between 1 and 200 then
        raise exception 'Digite um título para a tarefa de até 200 caracteres.';
    end if;
    insert into rpg9.tarefas (sala_id, titulo, modo, nd, meta)
    values (p_sala, v_titulo, p_dados->>'modo', (p_dados->>'nd')::integer, (p_dados->>'meta')::integer)
    returning id into v_id;
    update rpg9.tarefas set regras_grupo=rpg9.validar_grupo(coalesce(p_dados->'regras_grupo','{}')) where id=v_id;
    return v_id;
end;
$$;

create or replace function rpg9.criar_teste(p_sala uuid, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_id uuid;
    v_sessao uuid := rpg9.chat_atual(p_sala);
    v_jogadores uuid[] := array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'jogadores'));
    v_npc uuid := (p_dados->>'npc_id')::uuid;
    v_defensor uuid := (p_dados->>'defensor_id')::uuid;
    v_bonus_npc integer := (p_dados->>'bonus_npc')::integer;
begin
    if cardinality(v_jogadores) = 0 or array_position(v_jogadores, null) is not null or exists (
        select 1 from unnest(v_jogadores) j(id)
        where not exists (select 1 from public.participantes p where p.sala_id = p_sala and p.usuario_id = j.id)
    ) or (v_defensor is not null and not exists (
        select 1 from public.participantes where sala_id = p_sala and usuario_id = v_defensor
    )
    ) then
        raise exception 'Selecione quem vai agir entre os participantes da sala.';
    end if;
    if v_npc is not null and not exists (
        select 1 from rpg9.fichas where id = v_npc and sala_id = p_sala and tipo = 'npc'
    ) then
        raise exception 'Selecione um NPC desta sala.';
    end if;
    if v_defensor is not null and v_defensor = any(v_jogadores) then
        raise exception 'Escolha um defensor diferente de quem toma a iniciativa.';
    end if;
    if not coalesce(v_bonus_npc between -9999 and 9999, true) then
        raise exception 'Bônus do NPC fora do intervalo.';
    end if;
    insert into rpg9.testes (sala_id, sessao_id, titulo, modo, nd, meta, jogadores, npc_id, defensor_id, atributo_npc, bonus_npc)
    values (p_sala, v_sessao, coalesce(nullif(btrim(p_dados->>'titulo', E' \t\r\n'), ''),
        case p_dados->>'modo'
            when 'nd' then 'Teste contra ND'
            when 'nd_acumulado' then 'ND prolongado'
            when 'disputa' then 'Disputa simples'
            when 'disputa_acumulada' then 'Disputa cumulativa'
        end), p_dados->>'modo', (p_dados->>'nd')::integer,
        (p_dados->>'meta')::integer, v_jogadores, v_npc, v_defensor, p_dados->>'atributo_npc', v_bonus_npc)
    returning id into v_id;
    if rpg9.cena_atual() is not null and (exists(select from unnest(v_jogadores||array_remove(array[v_defensor],null)) u
        where not rpg9.participa_cena(p_sala,u)) or (v_npc is not null and not rpg9.ficha_na_cena(p_sala,v_npc))) then raise exception 'Selecione quem participa da cena.'; end if;
    if (p_dados->'regras_grupo'->>'maximo')::int < cardinality(v_jogadores)*coalesce((p_dados->'regras_grupo'->>'minimo')::int,
        case when (p_dados->'regras_grupo'->>'todos')::boolean then 1 else 0 end) then raise exception 'O máximo do grupo é menor que a participação exigida.'; end if;
    update rpg9.testes set regras_grupo=rpg9.validar_grupo(coalesce(p_dados->'regras_grupo','{}')) where id=v_id;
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
    v_ficha uuid;
    efeitos record; redutor integer; custo integer;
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
        and not v.no_monte and v.pronta_turno <= (select passo from rpg9.fichas where id=v.ficha_id);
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
    if not v_mestre and exists(select from rpg9.fichas where id=v_ficha and not formacao_confirmada and dono_id=auth.uid()) then raise exception 'Confirme a formação da ficha antes de jogar.'; end if;
    if v_ficha is not null and not rpg9.ficha_na_cena(p_sala.id,v_ficha) then raise exception 'A ficha saiu desta cena.'; end if;
    redutor:=rpg9.redutor(p_sala.id,v_ficha);
    if v_jogada.lado='ativo' then
        if (select count(*) from rpg9.jogadas where teste_id=v_teste.id and lado='ativo' and dado is not null)>(v_teste.regras_grupo->>'maximo')::int then raise exception 'O grupo atingiu o máximo de jogadas.'; end if;
        custo:=(v_teste.regras_grupo->>'insistencia')::int;
        if custo>0 and exists(select from rpg9.jogadas where teste_id=v_teste.id and usuario_id=v_jogada.usuario_id and lado='ativo' and etapa<v_teste.etapa and dado is not null) then
            perform rpg9.saldo_reserva((select forcas from rpg9.fichas where id=v_ficha),'FM',custo);
            perform rpg9.alterar_atuais(p_sala.id,v_ficha,jsonb_build_object('FM',-custo));
        else custo:=0; end if;
    end if;
    if v_carta_id is not null and p_acao='rolar_npc' then
        insert into rpg9.cartas_em_jogo(sala_id,cena_id,ficha_id,carta_id,por_uso) values(p_sala.id,rpg9.cena_atual(),v_ficha,v_carta_id,true)
        on conflict(sala_id,cena_id,ficha_id,carta_id) do update set por_uso=true;
    end if;
    select * into efeitos from rpg9.ajuste_por_efeitos(p_sala.id,v_ficha,v_jogada.atributo);
    update rpg9.jogadas set redutor_forcas=redutor, ajuste_efeitos=efeitos.delta, efeitos_aplicados=efeitos.numeros where id=v_jogada.id;
    return rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s (%s)%s · etapa %s · 1d10 → %s%s%s = %s',
        v_teste.titulo, v_jogada.nome, v_jogada.atributo,
        coalesce(' · ' || v_habilidade, ''), v_teste.etapa,
        v_dado, rpg9.notacao_bonus(v_jogada.bonus),rpg9.notacao_efeitos(efeitos.delta,efeitos.numeros)||rpg9.nota_forcas(redutor),
        v_dado::bigint + v_jogada.bonus + efeitos.delta+redutor)||case when custo>0 then format(' · Insistência: %s FM',custo) else '' end);
end;
$$;

create or replace function rpg9.fechar_etapa(p_sala uuid, p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    v_teste rpg9.testes := rpg9.teste_aberto(p_sala, p_dados);
    v_decisao text := p_dados->>'decisao';
    v_margem integer := coalesce((p_dados->>'margem')::integer, 0);
    v_nota text := coalesce(trim(p_dados->>'nota'), '');
    v_totais jsonb; regra jsonb:=v_teste.regras_grupo; base bigint; margem bigint; total_grupo bigint;
begin
    if v_decisao is null or v_decisao not in ('continuar', 'concluido', 'encerrado')
       or v_margem not between 0 and 2000000 or char_length(v_nota) > 1000 then
        raise exception 'Revise a decisão, a margem e o registro do teste.';
    end if;
    if v_decisao = 'continuar' and v_teste.meta is null and not coalesce((regra->>'todos')::boolean,false) and not regra?'minimo' then
        raise exception 'Este teste tem só uma etapa.';
    end if;
    if coalesce((regra->>'somar')::boolean,false) then
        select sum(dado+bonus+ajuste_efeitos+redutor_forcas) into total_grupo from rpg9.jogadas
            where teste_id=v_teste.id and etapa=v_teste.etapa and lado='ativo' and dado is not null;
    end if;
    if v_decisao<>'encerrado' and coalesce((regra->>'automatico')::boolean,false) and v_teste.meta is not null then
        select coalesce(v_teste.nd,max(dado+bonus+ajuste_efeitos+redutor_forcas)) into base from rpg9.jogadas where teste_id=v_teste.id and etapa=v_teste.etapa and lado='passivo' and dado is not null;
        select case when bool_or(dado+bonus+ajuste_efeitos+redutor_forcas<base or (v_teste.modo='disputa_acumulada' and dado+bonus+ajuste_efeitos+redutor_forcas=base))
            then -1 else sum(greatest(0,dado+bonus+ajuste_efeitos+redutor_forcas-base)) end into margem from rpg9.jogadas where teste_id=v_teste.id and etapa=v_teste.etapa and lado='ativo' and dado is not null;
        if total_grupo is not null then margem:=total_grupo-base; end if;
        if margem<0 or (v_teste.modo='disputa_acumulada' and margem=0) then v_decisao:='encerrado'; v_margem:=0;
        else v_margem:=greatest(0,margem); end if;
        if v_decisao='concluido' and v_teste.acumulado+v_margem<v_teste.meta then raise exception 'A meta cumulativa ainda não foi atingida.'; end if;
    end if;
    if v_decisao='concluido' and exists(select from unnest(v_teste.jogadores) u where
        (select count(*) from rpg9.jogadas j where j.teste_id=v_teste.id and j.usuario_id=u and j.lado='ativo' and j.dado is not null)
            <coalesce((regra->>'minimo')::int,0)
        or (coalesce((regra->>'todos')::boolean,false) and not exists(select from rpg9.jogadas j where j.teste_id=v_teste.id and j.usuario_id=u
            and j.lado='ativo' and j.dado is not null and (case when v_teste.nd is not null then j.dado+j.bonus+j.ajuste_efeitos+j.redutor_forcas>=v_teste.nd else
            j.dado+j.bonus+j.ajuste_efeitos+j.redutor_forcas>(select max(d.dado+d.bonus+d.ajuste_efeitos+d.redutor_forcas) from rpg9.jogadas d
                where d.teste_id=j.teste_id and d.etapa=j.etapa and d.lado='passivo' and d.dado is not null) end)))
    ) then raise exception 'Falta um participante cumprir o mínimo ou passar no teste.'; end if;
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
    select coalesce(jsonb_agg(jsonb_build_object('nome', nome, 'lado', lado, 'total', dado + bonus + ajuste_efeitos + redutor_forcas, 'efeitos_aplicados', efeitos_aplicados)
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
            'nota', v_nota, 'soma_grupo',total_grupo,'totais', v_totais))
    where id = v_teste.id;
end;
$$;

alter table rpg9.mesas add column max_cartas_mao integer check(max_cartas_mao between 1 and 100),
    add column max_equipadas integer check(max_equipadas between 1 and 100);
alter table rpg9.efeitos add column revisao_condicao integer not null default 1;
create table rpg9.ocorrencias_manuais (
    id uuid primary key, efeito_id uuid not null references rpg9.efeitos(id) on delete cascade,
    alvos uuid[] not null, criada_em timestamptz not null default clock_timestamp()
);
alter table rpg9.ocorrencias_manuais enable row level security;
revoke all on rpg9.ocorrencias_manuais from public,anon,authenticated;

create function rpg9.revisar_condicao(p_sala uuid,p_acao text,p_dados jsonb) returns void language plpgsql set search_path='' as $$
declare e rpg9.efeitos; f uuid; ids uuid[]; dur integer:=(p_dados->>'duracao')::int; renovar boolean:=coalesce((p_dados->>'renovar')::boolean,false); m rpg9.mesas:=rpg9.mesa_da_cena(p_sala);
begin
    select * into e from rpg9.efeitos where sala_id=p_sala and id=(p_dados->>'id')::uuid and carta_id is null and not instantaneo and not fim_manual for update;
    if not found or (e.cena_id is distinct from rpg9.cena_atual() and not exists(select from rpg9.efeitos_alvos x where x.efeito_id=e.id and rpg9.ficha_na_cena(p_sala,x.ficha_id))) then
        raise exception 'Escolha uma condição da cena.'; end if;
    if p_acao='ocorrencia' then
        if m.turnos_ativos or not e.ajustes?'por_turno' then raise exception 'A ocorrência manual usa um efeito periódico com a contagem pausada.'; end if;
        ids:=array(select a.ficha_id from rpg9.efeitos_alvos a join rpg9.fichas t on t.id=a.ficha_id where a.efeito_id=e.id
            and rpg9.ficha_na_cena(p_sala,t.id) and (a.expira_passo is null or t.passo<a.expira_passo));
        if cardinality(ids)=0 then raise exception 'Nenhum alvo tem ocorrências pendentes nesta cena.'; end if;
        insert into rpg9.ocorrencias_manuais(id,efeito_id,alvos) values((p_dados->>'pedido')::uuid,e.id,ids) on conflict do nothing;
        if not found then return; end if;
        foreach f in array ids loop perform rpg9.alterar_atuais(p_sala,f,e.ajustes->'por_turno'); end loop;
        update rpg9.efeitos_alvos set expira_passo=expira_passo-1 where efeito_id=e.id and ficha_id=any(ids) and expira_passo is not null;
        perform rpg9.publicar_dado(p_sala,format('Ocorrência · %s (E%s)',coalesce(e.titulo,e.texto),e.numero));
    else
        if e.revisao_condicao is distinct from (p_dados->>'revisao')::int then raise exception 'A condição mudou. Reabra a edição.'; end if;
        if jsonb_typeof(p_dados->'alvos') is distinct from 'array' or (dur is not null and dur not between 1 and 9999) then raise exception 'Revise os alvos e a duração.'; end if;
        ids:=array(select distinct value::uuid from jsonb_array_elements_text(p_dados->'alvos'));
        if exists(select from unnest(ids) a(id) where not exists(select from rpg9.fichas t where t.id=a.id and t.sala_id=p_sala and t.tipo<>'modelo')) then raise exception 'Escolha fichas da mesa.'; end if;
        if cardinality(ids)=0 and e.ajustes<>'{}' then raise exception 'Mantenha um alvo ou encerre a condição.'; end if;
        delete from rpg9.efeitos_alvos where efeito_id=e.id and not(ficha_id=any(ids));
        insert into rpg9.efeitos_alvos(sala_id,efeito_id,ficha_id,expira_passo) select p_sala,e.id,t.id,t.passo+case when renovar then dur else e.duracao end
            from rpg9.fichas t where t.id=any(ids) on conflict(efeito_id,ficha_id) do update set expira_passo=excluded.expira_passo where renovar;
        update rpg9.efeitos set revisao_condicao=revisao_condicao+1,duracao=case when renovar then dur else duracao end,
            inicio=case when renovar then m.turno else inicio end where id=e.id;
    end if;
end;
$$;

create function rpg9.pinos_contexto(p_sala uuid) returns setof rpg9.pinos language sql stable set search_path='' as $$
    select p.* from rpg9.pinos p where p.sala_id=p_sala and rpg9.cena_atual() is null
    union all select e.sala_id,e.ficha_id,e.x,e.y,e.visivel from rpg9.elenco e where e.sala_id=p_sala and e.cena_id=rpg9.cena_atual() and e.participa;
$$;
create function rpg9.restantes(e rpg9.efeitos,p_turno integer) returns integer language sql stable set search_path='' as $$
    select case when e.fim_manual then 0 when e.duracao is null then null else coalesce(
        (select max(greatest(0,a.expira_passo-f.passo)) from rpg9.efeitos_alvos a join rpg9.fichas f on f.id=a.ficha_id where a.efeito_id=e.id),
        greatest(0,e.duracao-(coalesce((select c.turno from rpg9.cenas c where c.id=e.cena_id),p_turno)-e.inicio))) end;
$$;
create function rpg9.monte_oculto(p_sala uuid,p_ficha uuid,p_carta uuid) returns boolean language sql stable set search_path='' as $$
    select exists(select from rpg9.vinculos v join rpg9.mesas m on m.sala_id=v.sala_id join rpg9.fichas f on f.id=v.ficha_id
        where v.sala_id=p_sala and v.ficha_id=p_ficha and v.carta_id=p_carta and v.no_monte and not v.descartada
            and m.modo_monte in ('mestre','intervalo') and f.formacao_confirmada);
$$;
create function rpg9.informacoes_cenas(p_sala public.salas) returns jsonb language sql stable set search_path='' as $$
    select jsonb_build_object('cena_id',rpg9.cena_atual(),'pode_agir_cena',
      case when p_sala.mestre_id=auth.uid() then rpg9.cena_atual() is null or exists(select from rpg9.cenas where id=rpg9.cena_atual() and estado='aberta'
          and sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)) else rpg9.participa_cena(p_sala.id,auth.uid()) end,
      'cenas',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'nome',c.nome,'estado',c.estado,'revisao',c.revisao,'sessao_id',c.sessao_id,
          'minha',exists(select from rpg9.elenco e join rpg9.fichas f on f.id=e.ficha_id where e.cena_id=c.id and e.participa and f.dono_id=auth.uid()),
          'fichas',case when p_sala.mestre_id=auth.uid() then array(select ficha_id from rpg9.elenco where cena_id=c.id and participa order by ficha_id) end)
          order by c.criada_em,c.id) from rpg9.cenas c where c.sala_id=p_sala.id and (c.estado<>'preparada' or p_sala.mestre_id=auth.uid())),'[]'::jsonb),
      'acoes_recentes',coalesce((select jsonb_agg(to_jsonb(i) order by i.criada_em desc) from (
          select a.id,a.personagem,a.nome,a.turno,a.custo,a.dados,a.consequencia,a.situacao,a.criada_em,a.alvos from rpg9.acoes_cartas a
          where a.sala_id=p_sala.id and a.cena_id is not distinct from rpg9.cena_atual()
          and a.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id) and (a.situacao='pendente' or a.id in (
            select u.id from rpg9.acoes_cartas u where u.sala_id=p_sala.id and u.cena_id is not distinct from rpg9.cena_atual()
              and u.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id) order by u.criada_em desc limit 15))
       ) i),'[]'::jsonb));
$$;
create function rpg9.turno_nomeado(p_sala uuid,p_acao text,p_dados jsonb) returns void language plpgsql set search_path='' as $$
declare c rpg9.cenas; vez_nova uuid:=(p_dados->>'vez')::uuid; ativo boolean:=(p_dados->>'ativo')::boolean;
begin
    select * into strict c from rpg9.cenas where id=rpg9.cena_atual() and sala_id=p_sala;
    if c.estado<>'aberta' then raise exception 'Libere a cena para jogar.'; end if;
    if p_acao<>'vez' and c.turno is distinct from (p_dados->>'turno')::int then raise exception 'O turno mudou. Atualize antes de prosseguir.'; end if;
    if vez_nova is not null and not rpg9.participa_cena(p_sala,vez_nova) then raise exception 'Escolha um integrante da cena.'; end if;
    if p_acao='modo_turnos' then
        if ativo is null or c.turnos_ativos is distinct from (p_dados->>'antes')::boolean then raise exception 'A contagem mudou.'; end if;
        update rpg9.cenas set turnos_ativos=ativo,vez=case when ativo then vez end where id=c.id;
    elsif p_acao='modo_preparo' then
        update rpg9.cenas set inicio_preparo=case when (p_dados->>'usar_turnos')::boolean then coalesce(inicio_preparo,turno) end where id=c.id;
    else
        update rpg9.cenas set vez=vez_nova,turno=turno+case when p_acao='avancar' then 1 else 0 end where id=c.id;
    end if;
    if (p_acao='modo_turnos' and not ativo) or (p_acao='modo_preparo' and not (p_dados->>'usar_turnos')::boolean) then
        update rpg9.vinculos set pronta_turno=0 where sala_id=p_sala and pronta_turno<>0 and rpg9.ficha_na_cena(p_sala,ficha_id);
    end if;
end;
$$;

create or replace function rpg9.efeito_ativo(p_efeito rpg9.efeitos,p_turno integer)
returns boolean language sql stable set search_path = '' as $$
    select not p_efeito.fim_manual and not p_efeito.instantaneo
        and coalesce(rpg9.restantes(p_efeito,p_turno)>0,true);
$$;

create or replace function rpg9.detalhes_do_efeito(p_efeito rpg9.efeitos,p_turno integer,p_mestre boolean)
returns jsonb language sql stable set search_path = '' as $$
    select (to_jsonb(p_efeito)-'sala_id') || jsonb_build_object(
        'ativo',rpg9.efeito_ativo(p_efeito,p_turno),
        'restam',rpg9.restantes(p_efeito,p_turno),
        'visivel_na_cena',rpg9.efeito_visivel_na_cena(p_efeito),
        'alvos',coalesce((
            select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome,'restam',greatest(0,a.expira_passo-f.passo)) order by lower(f.nome),f.id)
            from rpg9.efeitos_alvos a join rpg9.fichas f on f.sala_id=a.sala_id and f.id=a.ficha_id
            where a.efeito_id=p_efeito.id and (p_mestre or f.dono_id=auth.uid() or
                (p_efeito.publico and exists(select from rpg9.pinos_contexto(p_efeito.sala_id) p
                    where p.sala_id=a.sala_id and p.ficha_id=a.ficha_id and p.visivel)))
        ),'[]')
    );
$$;

create or replace function rpg9.efeito_visivel_na_cena(p_efeito rpg9.efeitos)
returns boolean language sql stable set search_path = '' as $$
    select p_efeito.publico and (
        (p_efeito.cena_id is not distinct from rpg9.cena_atual() and not exists(select from rpg9.efeitos_alvos a where a.efeito_id=p_efeito.id))
        or exists(select from rpg9.efeitos_alvos a join rpg9.pinos_contexto(p_efeito.sala_id) p
            on p.sala_id=a.sala_id and p.ficha_id=a.ficha_id and p.visivel where a.efeito_id=p_efeito.id)
    );
$$;

create or replace function rpg9.estado_efeitos(p_sala public.salas,p_turno integer,p_mestre boolean)
returns jsonb language sql stable set search_path = '' as $$
    with manuais as materialized (
        select e from rpg9.efeitos e
        where e.sala_id=p_sala.id and (e.cena_id is not distinct from rpg9.cena_atual() or exists(select from rpg9.efeitos_alvos a where a.efeito_id=e.id and rpg9.ficha_na_cena(p_sala.id,a.ficha_id))) and e.carta_id is null and rpg9.pode_ler_efeito(p_sala,e)
    ), equipados as (
        select distinct e as efeito
        from rpg9.vinculos v
        join rpg9.fichas f on f.sala_id=v.sala_id and f.id=v.ficha_id
        join rpg9.efeitos e on e.sala_id=v.sala_id and e.carta_id=v.carta_id and not e.fim_manual
        where v.sala_id=p_sala.id and f.tipo<>'modelo' and (p_mestre or f.dono_id=auth.uid())
            and not v.no_monte and v.pronta_turno<=f.passo and (v.empunhada or not coalesce((select (c.uso->>'empunhar')::boolean from rpg9.cartas c where c.id=v.carta_id),false))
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

create function rpg9.sem_ids_ocultos(p_sala uuid,p_ficha uuid,dados jsonb) returns jsonb language sql stable set search_path='' as $$
    select coalesce(dados,'{}')-array(select v.carta_id::text from rpg9.vinculos v
        where v.ficha_id=p_ficha and rpg9.monte_oculto(p_sala,p_ficha,v.carta_id));
$$;
revoke all on function rpg9.sem_ids_ocultos(uuid,uuid,jsonb) from public,anon,authenticated;

create or replace function rpg9.entregue(p_sala uuid,p_carta uuid)
returns boolean language sql stable set search_path = '' as $$
    select coalesce((
        select rpg9.ficha_tem_carta(p_sala,f.id,p_carta) and not rpg9.monte_oculto(p_sala,f.id,p_carta)
        from rpg9.fichas f where f.sala_id=p_sala and f.dono_id=auth.uid()
    ),exists(select from rpg9.cartas where sala_id=p_sala and id=p_carta and inicial));
$$;

create or replace function rpg9.carta_revelada(p_sala uuid,p_carta uuid)
returns boolean language sql stable set search_path = '' as $$
    select exists(select from rpg9.cartas_em_jogo j where j.sala_id=p_sala and j.carta_id=p_carta
        and j.cena_id is not distinct from rpg9.cena_atual() and (j.por_uso or exists(
           select from rpg9.pinos_contexto(p_sala) p where p.ficha_id=j.ficha_id and p.visivel)));
$$;

create or replace function rpg9.revelar_carta(p_sala uuid,p_acao text,p_dados jsonb)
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
        delete from rpg9.cartas_em_jogo where sala_id=p_sala and ficha_id=ficha and carta_id=carta and cena_id is not distinct from rpg9.cena_atual();
        return;
    end if;
    if not exists(select from rpg9.pinos_contexto(p_sala) where sala_id=p_sala and ficha_id=ficha and visivel) then
        raise exception 'Adicione primeiro o personagem à cena.';
    end if;
    if not exists(
        select from rpg9.cartas c where c.sala_id=p_sala and c.id=carta and (
            (c.basica and rpg9.pode_usar_basica(p_sala,ficha,carta)) or
            (not c.basica and exists(select from rpg9.vinculos v
                where v.sala_id=p_sala and v.ficha_id=ficha and v.carta_id=carta
                    and not v.no_monte and v.pronta_turno<=(select passo from rpg9.fichas where id=ficha)))
        )
    ) then raise exception 'Escolha uma ação básica habilitada ou uma carta pronta na Mão.'; end if;
    insert into rpg9.cartas_em_jogo(sala_id,ficha_id,carta_id,cena_id) values(p_sala,ficha,carta,rpg9.cena_atual()) on conflict do nothing;
end;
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
    v_mesa:=rpg9.mesa_da_cena(p_sala); v_sala.turno_usuario:=rpg9.vez_da_cena(v_sala);
    return rpg9.informacoes_cenas(v_sala)||jsonb_build_object(
        'modo', 'rpg9', 'administrador', rpg9.eh_administrador(), 'mestre', v_mestre, 'eu', auth.uid(), 'turno', v_mesa.turno,
        'turnos_ativos',v_mesa.turnos_ativos,'modo_monte',v_mesa.modo_monte,
        'pinos_visiveis',case when v_mestre then coalesce((
            select jsonb_agg(p.ficha_id order by p.ficha_id) from rpg9.pinos_contexto(p_sala) p where p.sala_id=p_sala and p.visivel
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
        'max_cartas_mao',v_mesa.max_cartas_mao,'max_equipadas',v_mesa.max_equipadas,'limites_mao',v_mesa.limites_mao, 'trocas_por_turno',v_mesa.turnos_ativos and v_mesa.inicio_turnos_cartas is not null,
        'sorteio_intervalo',v_mesa.sorteio_intervalo,
        'campanha', v_sala.nome, 'sessao_ativa_id', v_mesa.sessao_ativa_id,
        'sessoes', coalesce((
            select jsonb_agg(jsonb_build_object('id', id, 'titulo', titulo) order by created_at desc, id)
            from rpg9.sessoes sess where sala_id = p_sala and not exists(select from rpg9.cenas c where c.id=sess.id)
        ), '[]'::jsonb),
        'tarefas', case when v_mestre then coalesce((
            select jsonb_agg(to_jsonb(t) - 'sala_id' order by lower(t.titulo), t.id)
            from rpg9.tarefas t where t.sala_id = p_sala
        ), '[]'::jsonb) else '[]'::jsonb end,
        'jogadores', coalesce((
            select jsonb_agg(jsonb_build_object('id', p.usuario_id, 'nome', p.nome, 'mestre', p.usuario_id = v_sala.mestre_id,'na_cena',rpg9.participa_cena(p_sala,p.usuario_id)) order by lower(p.nome))
            from public.participantes p where p.sala_id = p_sala
        ), '[]'::jsonb),
        'fichas', coalesce((
            select jsonb_agg((to_jsonb(f) - 'sala_id') || jsonb_build_object(
                'cartas', rpg9.cartas_da_ficha(p_sala, f.id, v_mestre),
                'condicao',rpg9.condicao(p_sala,f.id),'na_cena',rpg9.ficha_na_cena(p_sala,f.id),
                'reacao',case when rpg9.cena_atual() is null then f.reacao else coalesce((select reacao from rpg9.elenco where cena_id=rpg9.cena_atual() and ficha_id=f.id),false) end,
                'usos_cartas_turno',case when v_mestre then f.usos_cartas_turno else rpg9.sem_ids_ocultos(p_sala,f.id,f.usos_cartas_turno) end,
                'usos_cartas_cena',case when v_mestre then case when rpg9.cena_atual() is null then f.usos_cartas_cena else coalesce((select usos from rpg9.elenco where cena_id=rpg9.cena_atual() and ficha_id=f.id),'{}') end else rpg9.sem_ids_ocultos(p_sala,f.id,case when rpg9.cena_atual() is null then f.usos_cartas_cena else coalesce((select usos from rpg9.elenco where cena_id=rpg9.cena_atual() and ficha_id=f.id),'{}') end) end,
                'ultima_troca_cartas',case when f.ultima_troca_cartas=f.passo then v_mesa.turno end,
                'descarte',array(select v.carta_id from rpg9.vinculos v where v.ficha_id=f.id and v.descartada order by v.carta_id),
                'monte_quantidade',(select count(*) from rpg9.vinculos v where v.ficha_id=f.id and v.no_monte and not v.descartada),
                'estoque',coalesce((select jsonb_object_agg(v.carta_id,jsonb_build_object('quantidade',v.quantidade,'empunhada',v.empunhada,'preparo',greatest(0,v.pronta_turno-f.passo),'estrutura',v.estrutura_atual,'desgaste',v.desgaste)) from rpg9.vinculos v
                    where v.ficha_id=f.id and (v_mestre or not rpg9.monte_oculto(p_sala,f.id,v.carta_id))),'{}'),
                'mao',coalesce((select jsonb_agg(v.carta_id order by v.carta_id)
                    from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
                    where v.sala_id=p_sala and v.ficha_id=f.id and not v.no_monte and not c.basica),'[]'::jsonb),
                'monte',coalesce((select jsonb_agg(v.carta_id order by v.carta_id)
                    from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
                    where v.sala_id=p_sala and v.ficha_id=f.id and v.no_monte and not v.descartada and not c.basica and (v_mestre or not rpg9.monte_oculto(p_sala,f.id,c.id))),'[]'::jsonb),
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
                    and (v_mestre or not rpg9.monte_oculto(p_sala,f.id,c.id)) and not exists(select from rpg9.bloqueios_cartas b where b.ficha_id=f.id and b.carta_id=c.id)),'[]'::jsonb)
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
                'uso',c.uso,'categoria_id', coalesce(c.categoria_id, rpg9.categoria_padrao(c.tipo)),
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
            where j.sala_id=p_sala and j.cena_id is not distinct from rpg9.cena_atual()
                and (j.por_uso or exists(select from rpg9.pinos_contexto(p_sala) p where p.ficha_id=j.ficha_id and p.visivel))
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
                where sala_id = p_sala and sessao_id is not distinct from rpg9.chat_atual(p_sala)
                  and (v_mestre or auth.uid() = any(jogadores) or auth.uid() = defensor_id)
                order by (situacao = 'aberto') desc, created_at desc
                limit 30
            ) t left join rpg9.fichas f on f.sala_id = p_sala and f.id = t.npc_id
        ), '[]'::jsonb)
    );
end;
$$;

create or replace function rpg9.ativar_sessao(p_sala uuid, p_acao text, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    v_sessao uuid := (p_dados->>'sessao_id')::uuid;
    v_titulo text := btrim(coalesce(p_dados->>'titulo', ''), E' \t\r\n');
begin
    if p_acao = 'criar_sessao' then
        if char_length(v_titulo) not between 1 and 120 then
            raise exception 'Digite um título para a sessão de até 120 caracteres.';
        end if;
        insert into rpg9.sessoes (sala_id, titulo) values (p_sala, v_titulo)
        returning id into v_sessao;
    elsif not (p_dados ? 'sessao_id') or (v_sessao is not null and not exists (
        select 1 from rpg9.sessoes where sala_id = p_sala and id = v_sessao and not exists(select from rpg9.cenas c where c.id=v_sessao)
    )) then
        raise exception 'Selecione uma sessão desta campanha.';
    end if;

    update rpg9.mesas set sessao_ativa_id = v_sessao where sala_id = p_sala;
    return v_sessao;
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
        'editar_condicao','ocorrencia','reembaralhar','criar_cena','editar_cena','reacao','resolver_acao','descanso','criar_teste', 'liberar', 'rolar_npc', 'fechar_etapa',
        'criar_sessao', 'ativar_sessao', 'preparar_tarefa', 'nova_cena_acoes', 'categoria', 'regras_formacao', 'regras_mao', 'modo_preparo', 'modo_turnos', 'liberar_saque', 'revelar_carta', 'ocultar_carta') then
        raise exception 'Esta ação é reservada ao mestre.';
    end if;
    v_sala.turno_usuario:=rpg9.vez_da_cena(v_sala);
    if p_acao in ('usar_cartas','rolar','propor','rolar_teste','rolar_npc','avancar','vez','criar_teste','fechar_etapa','liberar','resolver_acao','reacao','liberar_saque','descanso')
        and ((not v_mestre and not rpg9.participa_cena(p_sala,auth.uid())) or (rpg9.cena_atual() is not null and not exists(
            select from rpg9.cenas where id=rpg9.cena_atual() and estado='aberta' and sessao_id is not distinct from rpg9.sessao_ativa(p_sala)))) then
        raise exception 'Você está observando esta cena. Somente os participantes da cena aberta podem agir.'; end if;
    if p_acao='vinculo' and not v_mestre and (rpg9.cena_atual() is not null or exists(select from rpg9.cenas c where c.sala_id=p_sala and c.estado='aberta' and c.sessao_id is not distinct from rpg9.sessao_ativa(p_sala)))
        and not rpg9.participa_cena(p_sala,auth.uid()) then raise exception 'Abra sua cena para movimentar cartas.'; end if;
    if p_acao in ('criar_teste', 'rolar') and (p_dados ? 'sessao_id')
        and (p_dados->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(p_sala) then
        raise exception 'O mestre mudou a sessão. Abra o formulário novamente.';
    end if;
    if p_acao in ('usar_cartas','rolar') and exists (
        select from rpg9.fichas where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid
            and tipo='jogador' and not formacao_confirmada and (v_mestre or dono_id=auth.uid())
    ) then raise exception 'Confirme a formação antes de usar a ficha em jogadas.'; end if;
    if p_acao in ('vez','avancar','modo_preparo') and not exists(
        select from rpg9.mesa_da_cena(p_sala) m where m.turnos_ativos
    ) then raise exception 'A contagem de turnos está pausada.'; end if;
    case p_acao
        when 'criar_cena','editar_cena' then v_id:=rpg9.gerir_cena(p_sala,p_acao,p_dados);
        when 'editar_condicao','ocorrencia' then perform rpg9.revisar_condicao(p_sala,p_acao,p_dados);
        when 'reembaralhar' then
            if not exists(select from rpg9.fichas where id=(p_dados->>'ficha_id')::uuid and sala_id=p_sala and revisao=(p_dados->>'revisao')::int) then raise exception 'A ficha mudou. Reabra o descarte.'; end if;
            update rpg9.vinculos set descartada=false where sala_id=p_sala and ficha_id=(p_dados->>'ficha_id')::uuid and descartada and quantidade>0;
            update rpg9.fichas set revisao=revisao+1 where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid;
        when 'resolver_acao' then perform rpg9.aplicar_consequencia(p_sala,p_dados);
        when 'descanso' then
            if not rpg9.ficha_na_cena(p_sala,(p_dados->>'ficha_id')::uuid) or not exists(select from rpg9.fichas where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid and tipo<>'modelo') or coalesce(p_dados->>'reserva','') not in ('FV','FM','FE') or coalesce((p_dados->>'pontos')::int,0) not between 1 and 9999 then raise exception 'Escolha a ficha, a reserva e os pontos do descanso.'; end if;
            perform rpg9.controlar_efeito(p_sala,'efeito',jsonb_build_object('id',p_dados->'id','titulo','Descanso','alvos',jsonb_build_array(p_dados->'ficha_id'),
                'ajustes',jsonb_build_object('imediato',jsonb_build_object(p_dados->>'reserva',(p_dados->>'pontos')::int))));
        when 'reacao' then
            if not rpg9.ficha_na_cena(p_sala,(p_dados->>'ficha_id')::uuid) then raise exception 'Escolha uma ficha da cena.'; end if;
            if rpg9.cena_atual() is null then update rpg9.fichas set reacao=(p_dados->>'permitir')::boolean where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid;
            else update rpg9.elenco set reacao=(p_dados->>'permitir')::boolean where cena_id=rpg9.cena_atual() and ficha_id=(p_dados->>'ficha_id')::uuid; end if;
        when 'modo_turnos' then if rpg9.cena_atual() is null then perform rpg9.mudar_contagem(p_sala,p_dados); else perform rpg9.turno_nomeado(p_sala,p_acao,p_dados); end if;
        when 'liberar_saque' then v_id := rpg9.liberar_saque(p_sala,p_dados);
        when 'revelar_carta','ocultar_carta' then perform rpg9.revelar_carta(p_sala,p_acao,p_dados);
        when 'regras_mao' then perform rpg9.configurar_mao(p_sala,p_dados);
        when 'modo_preparo' then if rpg9.cena_atual() is null then perform rpg9.modo_preparo(p_sala,p_dados); else perform rpg9.turno_nomeado(p_sala,p_acao,p_dados); end if;
        when 'regras_formacao' then perform rpg9.configurar_formacao(p_sala,p_dados);
        when 'confirmar_formacao' then perform rpg9.confirmar_formacao(v_sala,p_dados);
        when 'ficha' then v_id := rpg9.salvar_ficha(v_sala, p_dados);
        when 'categoria' then perform rpg9.salvar_categoria(p_sala, p_dados);
        when 'carta' then v_id := rpg9.salvar_carta(p_sala, p_dados);
        when 'vinculo' then perform rpg9.vincular(v_sala, p_dados);
        when 'vez' then if rpg9.cena_atual() is null then perform rpg9.controlar_turno(p_sala,p_acao,p_dados); else perform rpg9.turno_nomeado(p_sala,p_acao,p_dados); end if;
        when 'avancar' then
            if rpg9.cena_atual() is null then perform rpg9.controlar_turno(p_sala,p_acao,p_dados); else perform rpg9.turno_nomeado(p_sala,p_acao,p_dados); end if;
            update rpg9.fichas set passo=passo+1,reacao=false where sala_id=p_sala and tipo<>'modelo' and rpg9.ficha_na_cena(p_sala,id);
            update rpg9.elenco set reacao=false where cena_id=rpg9.cena_atual() and reacao;
            perform rpg9.aplicar_efeitos_do_turno(p_sala,(p_dados->>'turno')::integer+1);
            perform rpg9.sortear_do_monte(p_sala);
            update rpg9.fichas
            set pa = pa_turno, usos_cartas_turno = '{}'::jsonb, usos_categorias_turno = '{}'::jsonb, revisao = revisao + 1
            where sala_id = p_sala and tipo <> 'modelo' and rpg9.ficha_na_cena(p_sala,id)
                and (pa <> pa_turno or usos_cartas_turno <> '{}'::jsonb or usos_categorias_turno <> '{}'::jsonb);
        when 'nova_cena_acoes' then
            if rpg9.cena_atual() is not null then raise exception 'Crie outra cena no menu Cenas.'; end if;
            update rpg9.mesas set cena_acoes = cena_acoes + 1,
                inicio_turnos_cartas=case when inicio_turnos_cartas is not null then turno end
            where sala_id = p_sala and cena_acoes = (p_dados->>'cena_acoes')::integer;
            if not found then raise exception 'O mestre já iniciou outra cena.'; end if;
            delete from rpg9.cartas_em_jogo where sala_id=p_sala and cena_id is null;
            update rpg9.fichas set usos_cartas_cena = '{}'::jsonb, revisao = revisao + 1
            where sala_id = p_sala and usos_cartas_cena <> '{}'::jsonb;
        when 'efeito', 'encerrar_efeito', 'visibilidade_efeito' then perform rpg9.controlar_efeito(p_sala, p_acao, p_dados);
        when 'criar_sessao', 'ativar_sessao' then
            v_id := rpg9.sessao_ativa(p_sala);
            if v_id is distinct from rpg9.ativar_sessao(p_sala, p_acao, p_dados) then
                delete from rpg9.cartas_em_jogo where sala_id=p_sala and cena_id is null;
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

create or replace function rpg9.estado_cena(p_sala uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
begin
    return jsonb_build_object(
        'revisao', (select cena_revisao from rpg9.mesas where sala_id = p_sala),
        'fundo', (select caminho from rpg9.midia where sala_id = p_sala and ficha_id is null and cena_id is not distinct from rpg9.cena_atual() and estado = 'ativa'),
        'pinos', coalesce((
            select jsonb_agg(jsonb_build_object(
                'id', f.id, 'nome', f.nome, 'tipo', f.tipo,
                'x', p.x, 'y', p.y, 'avatar', a.caminho,
                'fora',coalesce((condicao->>'fora')::boolean,false),
                'movel',not coalesce((condicao->>'fora')::boolean,false) and
                    (auth.uid()=v_sala.mestre_id or (coalesce(auth.uid()=f.dono_id,false) and (v_sala.modo<>'rpg9' or rpg9.participa_cena(p_sala,auth.uid()))))
            ) order by f.nome, f.id)
            from rpg9.pinos_contexto(p_sala) p
            join mesa.personagens f on f.sala_id = p.sala_id and f.id = p.ficha_id
            cross join lateral (select case when v_sala.modo='rpg9' then rpg9.condicao(p_sala,f.id) end condicao) saude
            left join rpg9.midia a on a.sala_id = p.sala_id and a.ficha_id = p.ficha_id and a.estado = 'ativa'
            where p.sala_id = p_sala and p.visivel
        ), '[]'::jsonb)
    );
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
    if v_sala.modo='rpg9' and p_acao='mover' then
        if (rpg9.condicao(p_sala,(p_dados->>'id')::uuid)->>'fora')::boolean then raise exception 'Fora de jogo. O pino está imóvel.'; end if;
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
$$;

create or replace function rpg9.notificar_cena(p_sala uuid, p_posicao jsonb default '{}'::jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
    v_revisao integer;
    v_evento jsonb;
begin
    update rpg9.mesas set cena_revisao = cena_revisao + 1 where sala_id = p_sala
    returning cena_revisao into v_revisao;
    if not found then return null; end if;
    v_evento := p_posicao || jsonb_build_object('revisao',v_revisao,'cena_id',rpg9.cena_atual());
    if exists(select from rpg9.cenas where id=rpg9.cena_atual() and estado='preparada') then return v_evento; end if;
    perform realtime.send(v_evento, 'rpg9_cena_alterada', 'mesa-' || p_sala::text, true);
    return v_evento;
end;
$$;

create or replace function public.rpg9_editar_midia_cena(p_usuario uuid, p_sala uuid, p_ficha uuid, p_acao text, p_id uuid,p_cena uuid)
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
    where id = p_sala and exists (
        select 1 from public.participantes where sala_id = p_sala and usuario_id = p_usuario
    ) for update;
    if not found then raise exception 'Você não pertence a esta sala.'; end if;
    if (p_ficha is null and v_sala.mestre_id <> p_usuario) or
       (p_ficha is not null and not exists (
        select 1 from mesa.personagens where id = p_ficha and sala_id = p_sala
          and tipo in ('jogador','npc') and (dono_id = p_usuario or v_sala.mestre_id = p_usuario)
    )) then
        raise exception 'Você não pode editar esta imagem.';
    end if;

    if p_cena is not null then
        if p_ficha is not null or v_sala.modo<>'rpg9' or not exists(select from rpg9.cenas where id=p_cena and sala_id=p_sala) then raise exception 'Cena inválida para esta imagem.'; end if;
        perform set_config('rpg9.cena',p_cena::text,true);
    end if;
    if p_acao = 'reservar' then
        update rpg9.midia set estado = 'excluir', apagar_depois = now()
        where sala_id = p_sala and ficha_id is not distinct from p_ficha and cena_id is not distinct from p_cena
          and estado = 'envio' and criada_em < now() - interval '10 minutes';
        if exists (select 1 from rpg9.midia where sala_id = p_sala
            and ficha_id is not distinct from p_ficha and cena_id is not distinct from p_cena and estado = 'envio') then
            raise exception 'Já existe um envio em andamento para esta imagem.';
        end if;
        insert into rpg9.midia(sala_id, ficha_id, editor_id,cena_id)
        values (p_sala, p_ficha, p_usuario,p_cena) returning * into v_arquivo;
        return jsonb_build_object('id', v_arquivo.id, 'caminho', v_arquivo.caminho);
    end if;

    if p_acao = 'confirmar' then
        select * into v_arquivo from rpg9.midia where id = p_id and sala_id = p_sala
            and ficha_id is not distinct from p_ficha and cena_id is not distinct from p_cena and editor_id = p_usuario and estado = 'envio'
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
        where sala_id = p_sala and ficha_id is not distinct from p_ficha and cena_id is not distinct from p_cena and estado = 'envio';
    end if;

    update rpg9.midia set estado = 'excluir', apagar_depois = now()
    where sala_id = p_sala and ficha_id is not distinct from p_ficha and cena_id is not distinct from p_cena and estado = 'ativa';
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

create or replace function public.rpg9_editar_midia(p_usuario uuid, p_sala uuid, p_ficha uuid, p_acao text, p_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin return public.rpg9_editar_midia_cena(p_usuario,p_sala,p_ficha,p_acao,p_id,null); end;
$$;

revoke all on function public.rpg9_editar_midia_cena(uuid,uuid,uuid,text,uuid,uuid) from public,anon,authenticated;
grant execute on function public.rpg9_editar_midia_cena(uuid,uuid,uuid,text,uuid,uuid) to service_role;

create or replace function rpg9.pode_ler_midia(p_caminho text)
returns boolean language sql stable security definer set search_path = '' as $$
    select exists (
        select 1 from rpg9.midia a
        join public.salas s on s.id = a.sala_id
        join public.participantes j on j.sala_id = s.id and j.usuario_id = auth.uid()
        left join mesa.personagens f on f.sala_id = a.sala_id and f.id = a.ficha_id
        left join rpg9.pinos p on p.sala_id = a.sala_id and p.ficha_id = a.ficha_id
        where a.caminho = p_caminho and a.estado = 'ativa'
          and (a.cena_id is null or s.mestre_id=j.usuario_id or exists(select from rpg9.cenas c where c.id=a.cena_id and c.estado<>'preparada'))
          and (a.ficha_id is null or exists(select from rpg9.elenco e join rpg9.cenas c on c.id=e.cena_id where e.ficha_id=a.ficha_id and e.visivel and e.participa and c.estado<>'preparada') or s.mestre_id = j.usuario_id or
               f.dono_id = j.usuario_id or p.visivel)
    );
$$;

create or replace function public.enviar_evento(p_sala uuid, p_tipo text, p_conteudo text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_usuario uuid := auth.uid();
    v_sala public.salas;
    v_p public.participantes;
    v_evento uuid;
    v_sessao uuid;
    v_modo text;
    v_autorizado boolean;
begin
    if v_usuario is null then raise exception 'Usuario nao identificado'; end if;
    if p_tipo is null or p_tipo not in ('chat','dado') then raise exception 'Tipo de evento invalido'; end if;
    if p_conteudo is null or char_length(trim(p_conteudo)) not between 1 and 1000 then
        raise exception 'Conteudo invalido';
    end if;
    select * into v_sala from public.salas where id = p_sala for share;
    if not found then raise exception 'Sala inexistente ou acesso nao autorizado'; end if;
    select * into v_p from public.participantes where sala_id = p_sala and usuario_id = v_usuario;
    if not found then raise exception 'Usuario nao pertence a esta sala'; end if;
    if p_tipo = 'dado' and v_sala.modo = 'rpg9' then
        raise exception 'Use o d10 da mesa RPG 9.';
    end if;
    if v_usuario <> v_sala.mestre_id then
        v_modo := case p_tipo when 'chat' then v_sala.chat_modo else v_sala.dado_modo end;
        v_autorizado := case p_tipo when 'chat' then v_p.chat_autorizado else v_p.dado_autorizado end;
        if v_modo = 'bloqueado' or (v_modo = 'individual' and not v_autorizado) then
            raise exception 'Acao bloqueada pelo mestre';
        end if;
    end if;
    if v_sala.modo='rpg9' and v_sala.mestre_id<>auth.uid() and not rpg9.participa_cena(p_sala,auth.uid()) then
        raise exception 'Você está observando a cena. Entre na sua cena para conversar.'; end if;
    v_sessao := rpg9.chat_atual(p_sala);
    insert into public.eventos (sala, jogador, tipo, conteudo, usuario_id, sessao_rpg9_id)
    values (p_sala::text, v_p.nome, p_tipo, trim(p_conteudo), v_usuario, v_sessao)
    returning id into v_evento;
    return v_evento;
end;
$$;

create or replace function public.mesa_enviar_evento(p_sala uuid,p_tipo text,p_conteudo text,p_sessao uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    evento uuid; anterior text:=current_setting('rpg9.cena',true);
begin
    if exists(select from rpg9.cenas where id=p_sessao and sala_id=p_sala) then
        perform rpg9.acesso(p_sala,true);
        perform rpg9.validar_contexto(p_sala,p_sessao,auth.uid());
        if not exists(select from rpg9.cenas where id=p_sessao and estado='aberta' and sessao_id is not distinct from rpg9.sessao_ativa(p_sala)) then raise exception 'O chat desta cena está em consulta.'; end if;
    end if;
    evento:=public.enviar_evento(p_sala,p_tipo,p_conteudo);
    if rpg9.chat_atual(p_sala) is distinct from p_sessao then raise exception 'A sessão mudou. Confira o chat antes de enviar.'; end if;
    perform set_config('rpg9.cena',coalesce(anterior,''),true);
    return evento;
end;
$$;

create or replace function public.mesa_historico_chat(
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

    if exists(select from rpg9.cenas c join public.salas s on s.id=c.sala_id where c.id=p_sessao and c.estado='preparada' and s.mestre_id<>auth.uid()) then raise exception 'Cena em preparação.'; end if;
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
            'usos_cartas_turno',case when mestre then f.usos_cartas_turno else rpg9.sem_ids_ocultos(p_sala,f.id,f.usos_cartas_turno) end,
            'usos_cartas_cena',case when mestre then f.usos_cartas_cena else rpg9.sem_ids_ocultos(p_sala,f.id,f.usos_cartas_cena) end,
            'posicoes_cartas',coalesce((select jsonb_agg(to_jsonb(v)-array['sala_id','ficha_id'] order by v.carta_id)
                from rpg9.vinculos v where v.sala_id=p_sala and v.ficha_id=f.id
                    and (mestre or (rpg9.ficha_tem_carta(p_sala,f.id,v.carta_id) and not rpg9.monte_oculto(p_sala,f.id,v.carta_id)))),'[]'::jsonb)) order by lower(f.nome),f.id),'[]'::jsonb) into fichas
        from rpg9.fichas f where sala_id=p_sala and (mestre or dono_id=auth.uid() or tipo='modelo');

        sistema := jsonb_build_object('cartas',coalesce((
            select jsonb_agg(to_jsonb(c)-'sala_id' - case when mestre then array[]::text[] else array['disponivel_para'] end
                order by lower(c.nome),c.id)
            from rpg9.cartas c where c.sala_id=p_sala and (mestre or (not c.basica and rpg9.entregue(p_sala,c.id)) or (c.basica and exists(select from rpg9.fichas f where f.sala_id=p_sala and f.dono_id=auth.uid() and rpg9.pode_usar_basica(p_sala,f.id,c.id))))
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
            from rpg9.sessoes s where s.sala_id=p_sala and not exists(select from rpg9.cenas c where c.id=s.id)),'[]'::jsonb),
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
        'cenas',case when sala.modo='rpg9' then rpg9.informacoes_cenas(sala)->'cenas' end,
        'elencos',case when mestre then (select coalesce(jsonb_agg(to_jsonb(e)),'[]') from rpg9.elenco e where e.sala_id=p_sala) end,
        'estado_cenas',case when mestre then (select coalesce(jsonb_agg(to_jsonb(c)),'[]') from rpg9.cenas c where c.sala_id=p_sala) end,
        'cartas_reveladas',case when mestre then (select coalesce(jsonb_agg(to_jsonb(j)),'[]') from rpg9.cartas_em_jogo j where j.sala_id=p_sala) end,
        'acoes_cartas',case when mestre then (select coalesce(jsonb_agg(to_jsonb(a)),'[]') from rpg9.acoes_cartas a where a.sala_id=p_sala) end,
        'midias',coalesce((select jsonb_agg(jsonb_build_object('caminho',a.caminho,'cena_id',a.cena_id,'ficha_id',a.ficha_id) order by a.caminho)
            from rpg9.midia a where a.sala_id=p_sala and a.estado='ativa' and (mestre or rpg9.pode_ler_midia(a.caminho))
        ),'[]'::jsonb)
    ) || sistema;
end;
$$;

create function rpg9.pedido_na_cena(p_sala uuid,p_cena uuid,p_pedido text,p_dados jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare s public.salas:=rpg9.acesso(p_sala,p_pedido in ('rpg9_operar','rpg9_alterar_cena')); resultado jsonb; anterior text:=current_setting('rpg9.cena',true);
begin
    if s.modo<>'rpg9' then raise exception 'Selecione uma mesa RPG 9.'; end if;
    perform rpg9.validar_contexto(p_sala,p_cena,auth.uid());
    case p_pedido
      when 'estado_da_mesa' then resultado:=rpg9.estado(p_sala);
      when 'rpg9_operar' then resultado:=rpg9.operar(p_sala,p_dados->>'p_acao',p_dados->'p_dados');
      when 'rpg9_cena' then resultado:=rpg9.estado_cena(p_sala);
      when 'rpg9_alterar_cena' then resultado:=rpg9.alterar_cena(p_sala,p_dados->>'p_acao',p_dados->'p_dados');
      when 'rpg9_carta' then resultado:=rpg9.ler_carta(p_sala,(p_dados->>'p_carta')::uuid);
      when 'rpg9_consultar_efeito' then resultado:=rpg9.consultar_efeito(p_sala,(p_dados->>'p_numero')::int);
      when 'rpg9_miniaturas_cena' then resultado:=rpg9.miniaturas_cena(p_sala,array(select value::uuid from jsonb_array_elements_text(p_dados->'p_cartas')));
      else raise exception 'Pedido de cena desconhecido.';
    end case;
    perform set_config('rpg9.cena',coalesce(anterior,''),true); return resultado;
end; $$;
create function public.rpg9_na_cena(p_sala uuid,p_cena uuid,p_pedido text,p_dados jsonb) returns jsonb
language sql security invoker set search_path='' as $$select rpg9.pedido_na_cena(p_sala,p_cena,p_pedido,p_dados);$$;

create or replace function rpg9.conferir_cartas(p_sala uuid,p_ficha uuid)
returns void language plpgsql set search_path = '' as $$
declare
    ficha rpg9.fichas;
    limite integer;
    custo bigint;
begin
    if exists(select from rpg9.mesas m where m.sala_id=p_sala and (
        (select count(*) from rpg9.vinculos v where v.ficha_id=p_ficha and not v.no_monte)>m.max_cartas_mao
        or (select count(*) from rpg9.vinculos v join rpg9.cartas c on c.id=v.carta_id where v.ficha_id=p_ficha and not v.no_monte
            and ((v.empunhada and coalesce((c.uso->>'empunhar')::boolean,false)) or (c.tipo='Proteção' and not coalesce((c.uso->>'empunhar')::boolean,false))))>m.max_equipadas)) then
        raise exception 'O limite de cartas na Mão ou de equipamentos em uso foi atingido.'; end if;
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
    update rpg9.mesas set limites_mao=limites,
        max_cartas_mao=case when p_dados?'max_cartas_mao' then (p_dados->>'max_cartas_mao')::int else max_cartas_mao end,
        max_equipadas=case when p_dados?'max_equipadas' then (p_dados->>'max_equipadas')::int else max_equipadas end, sorteio_intervalo=intervalo, modo_monte=v_modo,
        inicio_turnos_cartas=case when inicio_turnos_cartas is not null and (sorteio_intervalo is distinct from intervalo or modo_monte<>v_modo)
            then turno else inicio_turnos_cartas end
    where sala_id=p_sala;
    for ficha in select id from rpg9.fichas where sala_id=p_sala and tipo<>'modelo' loop
        perform rpg9.conferir_cartas(p_sala,ficha);
    end loop;
end;
$$;

create or replace function rpg9.mudar_contagem(p_sala uuid,p_dados jsonb)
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
        update rpg9.vinculos set pronta_turno=0 where sala_id=p_sala and rpg9.ficha_na_cena(p_sala,ficha_id) and pronta_turno>(select passo from rpg9.fichas where id=ficha_id);
    end if;
end;
$$;

create or replace function rpg9.modo_preparo(p_sala uuid,p_dados jsonb)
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
        update rpg9.vinculos set pronta_turno=0 where sala_id=p_sala and rpg9.ficha_na_cena(p_sala,ficha_id) and pronta_turno<>0;
    end if;
end;
$$;

revoke all on function rpg9.cena_atual(),
    rpg9.chat_atual(uuid),
    rpg9.mesa_da_cena(uuid),
    rpg9.vez_da_cena(public.salas),
    rpg9.ficha_na_cena(uuid,uuid),
    rpg9.participa_cena(uuid,uuid),
    rpg9.validar_contexto(uuid,uuid,uuid),
    rpg9.gerir_cena(uuid,text,jsonb),
    rpg9.validar_uso(jsonb),
    rpg9.condicao(uuid,uuid),
    rpg9.redutor(uuid,uuid),
    rpg9.nota_forcas(integer),
    rpg9.saldo_reserva(jsonb,text,integer),
    rpg9.aplicar_consequencia(uuid,jsonb),
    rpg9.parcela_carta(rpg9.fichas,integer,text,integer,boolean,integer,integer,boolean),
    rpg9.dados_da_carta(rpg9.cartas,rpg9.fichas,integer),
    rpg9.validar_grupo(jsonb),
    rpg9.revisar_condicao(uuid,text,jsonb),
    rpg9.pinos_contexto(uuid),
    rpg9.restantes(rpg9.efeitos,integer),
    rpg9.monte_oculto(uuid,uuid,uuid),
    rpg9.informacoes_cenas(public.salas),
    rpg9.turno_nomeado(uuid,text,jsonb),
    rpg9.pedido_na_cena(uuid,uuid,text,jsonb),public.rpg9_na_cena(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function rpg9.pedido_na_cena(uuid,uuid,text,jsonb),public.rpg9_na_cena(uuid,uuid,text,jsonb) to authenticated;

create or replace function rpg9.salvar_ficha(p_sala public.salas, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
    pos record;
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
    if p_dados?'posicoes_cartas' and (not v_mestre or not p_dados?'codigos_cartas' or jsonb_typeof(p_dados->'posicoes_cartas') is distinct from 'object') then
        raise exception 'O mestre pode restaurar as posições e quantidades dos IDs importados.'; end if;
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
    if p_dados?'posicoes_cartas' then
        for pos in select key as codigo,value as dados from jsonb_each(p_dados->'posicoes_cartas') loop
            select c.id into v_carta from rpg9.cartas c where c.sala_id=p_sala.id and c.codigo=pos.codigo and c.id=any(v_vinculos)
                and (coalesce(pos.dados->>'equipada','false')<>'true' or coalesce((c.uso->>'empunhar')::boolean,false));
            if not found or jsonb_typeof(pos.dados) is distinct from 'object' or pos.dados-array['zona','quantidade','preparo','equipada']<>'{}'
                or coalesce(pos.dados->>'zona','') not in ('mao','monte','descarte') or coalesce((pos.dados->'quantidade')::text,'1') !~ '^[0-9]{1,4}$'
                or coalesce((pos.dados->'preparo')::text,'0') !~ '^[0-9]{1,3}$' or coalesce(jsonb_typeof(pos.dados->'equipada'),'boolean')<>'boolean'
                or (coalesce((pos.dados->>'equipada')::boolean,false) and (pos.dados->>'zona'<>'mao' or coalesce((pos.dados->>'preparo')::int,0)>0))
                or (pos.dados->>'zona'<>'mao' and coalesce((pos.dados->>'preparo')::int,0)>0) then
                raise exception 'Confira a posição, o preparo e as quantidades de %.',pos.codigo; end if;
            update rpg9.vinculos v set no_monte=pos.dados->>'zona'<>'mao',descartada=pos.dados->>'zona'='descarte',
                quantidade=coalesce((pos.dados->>'quantidade')::int,v.quantidade),empunhada=coalesce((pos.dados->>'equipada')::boolean,false),
                pronta_turno=case when (pos.dados->>'preparo')::int>0 then (select passo from rpg9.fichas where id=v_id)+(pos.dados->>'preparo')::int else 0 end
            where v.ficha_id=v_id and v.carta_id=v_carta;
        end loop;
    end if;
    perform rpg9.conferir_cartas(p_sala.id,v_id);
    return v_id;
end;
$$;
