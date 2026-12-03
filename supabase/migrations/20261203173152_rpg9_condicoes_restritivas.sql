alter table rpg9.efeitos add column restricoes jsonb not null default '{}';

create table rpg9.excecoes_condicao (
    ficha_id uuid not null references rpg9.fichas(id) on delete cascade,
    acao text not null,
    carta_id uuid references rpg9.cartas(id) on delete cascade,
    cena_id uuid,
    sessao_id uuid,
    cena_acoes integer not null,
    passo integer not null,
    efeitos uuid[] not null,
    usada boolean not null default false,
    unique nulls not distinct (ficha_id, acao, carta_id)
);
alter table rpg9.excecoes_condicao enable row level security;
revoke all on rpg9.excecoes_condicao from public, anon, authenticated;

create function rpg9.validar_restricoes(regra jsonb) returns void
language plpgsql immutable set search_path='' as $$
declare chave text;
begin
    if jsonb_typeof(regra) is distinct from 'object'
        or regra-array['cartas','categorias','acoes','movimento','recuperacao','pa']<>'{}'
        or (regra?'pa' and (regra->'pa')::text !~ '^-?[1-9][0-9]{0,3}$')
        or exists(select from jsonb_each(regra) where key in ('movimento','recuperacao') and value <> 'true'::jsonb) then
        raise exception 'Revise os bloqueios e informe um ajuste de PA inteiro de −9.999 a +9.999.';
    end if;
    foreach chave in array array['cartas','categorias','acoes'] loop
        if not regra ? chave then continue; end if;
        if jsonb_typeof(regra->chave) is distinct from 'array' or jsonb_array_length(regra->chave) not between 1 and 30 then
            raise exception 'Selecione de 1 a 30 opções por tipo de bloqueio.';
        end if;
        if exists(select from jsonb_array_elements(regra->chave) v where jsonb_typeof(v)<>'string'
            or (chave='acoes' and (v #>> '{}') not in ('usar','reagir','defender','teste'))
            or (chave='cartas' and (v #>> '{}') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
            or (chave='categorias' and (v #>> '{}') !~ '^[a-z0-9-]{1,60}$')) then
            raise exception 'Selecione cartas, categorias ou ações válidas.';
        end if;
    end loop;
end $$;

create function rpg9.ajuste_pa_condicoes(sala uuid, ficha uuid) returns bigint
language sql stable set search_path='' as $$
    select coalesce(sum((e.restricoes->>'pa')::integer),0)
    from rpg9.efeitos_ativos_da_ficha(sala,ficha) e where e.restricoes?'pa';
$$;

create function rpg9.bloqueios_condicao(sala uuid, ficha uuid, acao text, carta rpg9.cartas default null,
    aparo boolean default false) returns setof rpg9.efeitos
language sql stable set search_path='' as $$
    select e.* from rpg9.efeitos_ativos_da_ficha(sala,ficha) e
    where e.restricoes<>'{}' and (
        (acao in ('movimento','recuperacao') and e.restricoes ? acao)
        or e.restricoes->'acoes' ? acao
        or e.restricoes->'cartas' ? carta.id::text
        or (carta.id is not null and e.restricoes->'categorias' ? coalesce(carta.categoria_id,rpg9.categoria_padrao(carta.tipo)))
        or (aparo and e.restricoes->'categorias' ? 'defesa')
    );
$$;

create function rpg9.excecoes_ativas(sala uuid, ficha uuid) returns setof rpg9.excecoes_condicao
language sql stable set search_path='' as $$
    select x.* from rpg9.excecoes_condicao x
    join rpg9.fichas f on f.id=x.ficha_id and f.sala_id=sala and f.passo=x.passo
    cross join rpg9.mesa_da_cena(sala) m
    where x.ficha_id=ficha and not x.usada and x.cena_id is not distinct from rpg9.cena_atual()
        and x.sessao_id is not distinct from m.sessao_ativa_id and x.cena_acoes=m.cena_acoes;
$$;

create function rpg9.motivo_condicao(sala uuid, ficha uuid, acao text, carta rpg9.cartas default null,
    aparo boolean default false) returns text
language sql stable set search_path='' as $$
    select string_agg(distinct coalesce(e.titulo,'Condição ativa'),', ' order by coalesce(e.titulo,'Condição ativa'))
    from rpg9.bloqueios_condicao(sala,ficha,acao,carta,aparo) e
    where not exists(select from rpg9.excecoes_ativas(sala,ficha) x where x.acao=acao
        and x.carta_id is not distinct from carta.id and e.id=any(x.efeitos));
$$;

-- As rotas de escrita já serializam ações da sala com rpg9.acesso(..., true).
-- A exceção é consumida na mesma transação e restaurada se a jogada falhar.
create function rpg9.conferir_condicao(sala uuid, ficha uuid, operacao text, carta rpg9.cartas default null,
    aparo boolean default false) returns void
language plpgsql set search_path='' as $$
declare motivo text; bloqueios uuid[];
begin
    select array_agg(e.id) into bloqueios from rpg9.bloqueios_condicao(sala,ficha,operacao,carta,aparo) e;
    if bloqueios is null then return; end if;
    select rpg9.motivo_condicao(sala,ficha,operacao,carta,aparo) into motivo;
    if motivo is not null then raise exception 'Bloqueado por %.', motivo; end if;
    update rpg9.excecoes_condicao x set usada=true
    where x.ficha_id=ficha and x.acao=operacao and x.carta_id is not distinct from carta.id and not x.usada;
end $$;

create function rpg9.autorizar_excecao(sala public.salas, dados jsonb) returns void
language plpgsql set search_path='' as $$
declare
    ficha rpg9.fichas;
    carta rpg9.cartas;
    operacao text := dados->>'acao';
    mesa rpg9.mesas := rpg9.mesa_da_cena(sala.id);
    bloqueios uuid[];
begin
    if sala.mestre_id is distinct from auth.uid() then raise exception 'Esta ação é reservada ao mestre.'; end if;
    if (dados->>'cena_id')::uuid is distinct from rpg9.cena_atual()
        or (dados->>'sessao_id')::uuid is distinct from mesa.sessao_ativa_id
        or (dados->>'turno')::int is distinct from mesa.turno then
        raise exception 'A cena, a sessão ou o turno mudou. Abra a ficha novamente.';
    end if;
    select * into ficha from rpg9.fichas f where f.sala_id=sala.id and f.id=(dados->>'ficha_id')::uuid
        and f.tipo<>'modelo' and rpg9.ficha_na_cena(sala.id,f.id);
    if not found then raise exception 'Escolha uma ficha desta cena.'; end if;
    if coalesce(operacao,'') not in ('usar','reagir','defender','teste','movimento','recuperacao')
        or (operacao in ('usar','reagir') and dados->>'carta_id' is null)
        or (operacao in ('movimento','recuperacao','teste') and dados->>'carta_id' is not null) then
        raise exception 'Escolha uma ação específica para autorizar.';
    end if;
    if dados->>'carta_id' is not null then
        select * into carta from rpg9.cartas c where c.sala_id=sala.id and c.id=(dados->>'carta_id')::uuid
            and ((c.estrutural='habilidade' and c.origem_estrutural in (ficha.raca_id,ficha.arquetipo_id))
                or (c.basica and rpg9.pode_usar_basica(sala.id,ficha.id,c.id))
                or exists(select from rpg9.vinculos v where v.ficha_id=ficha.id and v.carta_id=c.id and v.quantidade>0));
        if not found then raise exception 'Escolha uma carta ou habilidade da ficha.'; end if;
    end if;
    select array_agg(e.id) into bloqueios from rpg9.bloqueios_condicao(sala.id,ficha.id,operacao,carta,
        operacao in ('reagir','defender') and carta.uso?'aparar') e;
    if bloqueios is null then raise exception 'Esta ação não está bloqueada por condição.'; end if;
    insert into rpg9.excecoes_condicao(ficha_id,acao,carta_id,cena_id,sessao_id,cena_acoes,passo,efeitos)
        values(ficha.id,operacao,carta.id,rpg9.cena_atual(),mesa.sessao_ativa_id,mesa.cena_acoes,ficha.passo,bloqueios)
    on conflict(ficha_id,acao,carta_id) do update set cena_id=excluded.cena_id,sessao_id=excluded.sessao_id,
        cena_acoes=excluded.cena_acoes,passo=excluded.passo,efeitos=excluded.efeitos,usada=false;
end $$;

revoke all on function rpg9.validar_restricoes(jsonb), rpg9.ajuste_pa_condicoes(uuid,uuid),
    rpg9.bloqueios_condicao(uuid,uuid,text,rpg9.cartas,boolean), rpg9.excecoes_ativas(uuid,uuid),
    rpg9.motivo_condicao(uuid,uuid,text,rpg9.cartas,boolean), rpg9.conferir_condicao(uuid,uuid,text,rpg9.cartas,boolean),
    rpg9.autorizar_excecao(public.salas,jsonb) from public, anon, authenticated;

-- Modifica os pontos de integração da migração anterior sem duplicar o motor de jogo.
create function pg_temp.rpg9_integrar(rotina regprocedure, antes text, depois text) returns void
language plpgsql as $$
declare definicao text := pg_get_functiondef(rotina);
begin
    if array_length(string_to_array(definicao,antes),1) is distinct from 2 then
        raise exception 'Ponto de integração da Etapa 04 divergente em %',rotina;
    end if;
    execute replace(definicao,antes,depois);
end $$;

select pg_temp.rpg9_integrar('rpg9.validar_independentes(jsonb)',
$antes$'duracao','ajustes','publico'$antes$,
$depois$'duracao','ajustes','publico','restricoes'$depois$);
select pg_temp.rpg9_integrar('rpg9.validar_independentes(jsonb)',
$antes$and not (efeito->'ajustes' ?| array['por_turno','modificador']))$antes$,
$depois$and not (efeito->'ajustes' ?| array['por_turno','modificador'])
                    and coalesce(efeito->'restricoes','{}')='{}')$depois$);
select pg_temp.rpg9_integrar('rpg9.validar_independentes(jsonb)',
$antes$            perform rpg9.validar_ajustes$antes$,
$depois$            perform rpg9.validar_restricoes(coalesce(efeito->'restricoes','{}'));
            perform rpg9.validar_ajustes$depois$);

select pg_temp.rpg9_integrar('rpg9.controlar_efeito(uuid,text,jsonb)',
$antes$    instante boolean;$antes$,
$depois$    restricoes_efeito jsonb := coalesce(p_dados->'restricoes','{}');
    ajustes_alvo jsonb;
    reserva_dano text;
    instante boolean;$depois$);
select pg_temp.rpg9_integrar('rpg9.controlar_efeito(uuid,text,jsonb)',
$antes$    if ajustes_efeito<>'{}'$antes$,
$depois$    perform rpg9.validar_restricoes(restricoes_efeito);
    if restricoes_efeito<>'{}' and (titulo_efeito is null or cardinality(alvos)=0) then
        raise exception 'Dê um nome à condição restritiva e selecione pelo menos um alvo.';
    end if;
    if ajustes_efeito<>'{}'$depois$);
select pg_temp.rpg9_integrar('rpg9.controlar_efeito(uuid,text,jsonb)',
$antes$    instante := ajustes_efeito ? 'imediato' and not (ajustes_efeito ?| array['modificador','por_turno']);$antes$,
$depois$    instante := restricoes_efeito='{}'
        and (ajustes_efeito ? 'imediato' or (p_acao='consequencia_carta' and p_dados?'recuperacao_com_dano'))
        and not (ajustes_efeito ?| array['modificador','por_turno']);$depois$);
select pg_temp.rpg9_integrar('rpg9.controlar_efeito(uuid,text,jsonb)',
$antes$instantaneo,ajustes,cena_id)
    values(id_efeito,p_sala,rpg9.proximo_efeito(p_sala),titulo_efeito,texto_efeito,mesa.turno,duracao_efeito,visivel,instante,ajustes_efeito,rpg9.cena_atual());$antes$,
$depois$instantaneo,ajustes,cena_id,restricoes)
    values(id_efeito,p_sala,rpg9.proximo_efeito(p_sala),titulo_efeito,texto_efeito,mesa.turno,duracao_efeito,visivel,instante,ajustes_efeito,rpg9.cena_atual(),restricoes_efeito);$depois$);
select pg_temp.rpg9_integrar('rpg9.controlar_efeito(uuid,text,jsonb)',
$antes$    if ajustes_efeito ? 'imediato' then
        foreach alvo in array alvos loop
            perform rpg9.alterar_atuais(p_sala,alvo,ajustes_efeito->'imediato');
        end loop;
    end if;$antes$,
$depois$    if ajustes_efeito ? 'imediato' or p_acao='consequencia_carta' then
        foreach alvo in array alvos loop
            ajustes_alvo:=coalesce(ajustes_efeito->'imediato','{}');
            if p_acao='consequencia_carta' and p_dados?'recuperacao_com_dano'
                and exists(select from rpg9.bloqueios_condicao(p_sala,alvo,'recuperacao')) then
                reserva_dano:=p_dados->'recuperacao_com_dano'->>'reserva';
                ajustes_alvo:=ajustes_alvo||jsonb_build_object(reserva_dano,p_dados->'recuperacao_com_dano'->'dano');
            end if;
            perform rpg9.alterar_atuais_interno(p_sala,alvo,ajustes_alvo,p_acao='descanso');
        end loop;
    end if;$depois$);

-- Mantém as chamadas antigas e trata recuperação manual e automática no mesmo aplicador.
create function rpg9.alterar_atuais_interno(p_sala uuid, p_ficha uuid, p_ajustes jsonb, descanso boolean)
returns void language plpgsql set search_path='' as $$
declare
    ficha rpg9.fichas;
    ajuste record;
    novos_atuais jsonb;
    novas_forcas jsonb;
    atual bigint;
    novo bigint;
    impedir_recuperacao boolean;
begin
    select * into strict ficha from rpg9.fichas where sala_id=p_sala and id=p_ficha;
    novos_atuais := ficha.atuais;
    novas_forcas := ficha.forcas;
    impedir_recuperacao := exists(select from jsonb_each_text(p_ajustes) n where n.key in ('FV','FM','FE') and n.value::bigint>0)
        and exists(select from rpg9.bloqueios_condicao(p_sala,p_ficha,'recuperacao'));
    if descanso and impedir_recuperacao then
        perform rpg9.conferir_condicao(p_sala,p_ficha,'recuperacao');
        impedir_recuperacao:=false;
    end if;
    for ajuste in select * from jsonb_each_text(p_ajustes) loop
        if ajuste.key in ('FV','FM','FE') then
            if impedir_recuperacao and ajuste.value::bigint>0 then continue; end if;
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
    where f.sala_id=p_sala and f.id=p_ficha and (f.atuais,f.forcas) is distinct from (novos_atuais,novas_forcas);
end $$;
revoke all on function rpg9.alterar_atuais_interno(uuid,uuid,jsonb,boolean) from public,anon,authenticated;

create or replace function rpg9.alterar_atuais(p_sala uuid, p_ficha uuid, p_ajustes jsonb)
returns void language sql set search_path='' as $$
    select rpg9.alterar_atuais_interno(p_sala,p_ficha,p_ajustes,false);
$$;

select pg_temp.rpg9_integrar('rpg9.aplicar_efeitos_do_turno(uuid,integer)',
$antes$            group by a.ficha_id,n.key$antes$,
$depois$              and (n.key not in ('FV','FM','FE') or n.value::int<=0
                or not exists(select from rpg9.bloqueios_condicao(p_sala,f.id,'recuperacao')))
            group by a.ficha_id,n.key$depois$);

select pg_temp.rpg9_integrar('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$absorvido integer;$antes$,
$depois$absorvido integer; recuperacao_com_dano jsonb;$depois$);
select pg_temp.rpg9_integrar('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$                if estrutura<=0 then raise exception$antes$,
$depois$                perform rpg9.conferir_condicao(p_sala,ids[1],'defender',protecao,protecao.uso?'aparar');
                if estrutura<=0 then raise exception$depois$);
select pg_temp.rpg9_integrar('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$            delta:=coalesce((ajustes->'imediato'->>reserva)::int,0)-delta;$antes$,
$depois$            if delta>0 and (ajustes->'imediato'->>reserva)::int>0
                and exists(select from unnest(ids) i(id)
                    cross join lateral rpg9.bloqueios_condicao(p_sala,i.id,'recuperacao')) then
                recuperacao_com_dano:=jsonb_build_object('reserva',reserva,'dano',-delta);
            end if;
            delta:=coalesce((ajustes->'imediato'->>reserva)::int,0)-delta;$depois$);
select pg_temp.rpg9_integrar('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$        if ajustes<>'{}' or a.consequencia?'titulo'$antes$,
$depois$        if ajustes<>'{}' or recuperacao_com_dano is not null or a.consequencia?'titulo'$depois$);
select pg_temp.rpg9_integrar('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$            perform rpg9.controlar_efeito(p_sala,'efeito',(a.consequencia-array['reserva_dano','reaplicar'])||jsonb_build_object('id',e,
                'titulo',coalesce(nullif(a.consequencia->>'titulo',''),a.nome),'ajustes',ajustes,'alvos',to_jsonb(ids)));$antes$,
$depois$            perform rpg9.controlar_efeito(p_sala,'consequencia_carta',(a.consequencia-array['reserva_dano','reaplicar'])||jsonb_build_object('id',e,
                'titulo',coalesce(nullif(a.consequencia->>'titulo',''),a.nome),'ajustes',ajustes,'alvos',to_jsonb(ids))
                || case when recuperacao_com_dano is not null then jsonb_build_object('recuperacao_com_dano',recuperacao_com_dano) else '{}'::jsonb end);$depois$);

select pg_temp.rpg9_integrar('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)',
$antes$    v_disponivel := greatest(0, v_ficha.pa - v_reservado);$antes$,
$depois$    v_disponivel := 0;$depois$);
select pg_temp.rpg9_integrar('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)',
$antes$        if v_aparar then
            v_carta.pa:=$antes$,
$depois$        perform rpg9.conferir_condicao(p_sala.id,v_ficha.id,
            case when p_defesa_dir then 'defender' when v_reacao then 'reagir' else 'usar' end,v_carta,v_aparar);
        if v_aparar then
            v_carta.pa:=$depois$);
select pg_temp.rpg9_integrar('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)',
$antes$            v_custo := v_custo + v_custo_carta;$antes$,
$depois$            v_disponivel := greatest(0,v_ficha.pa::bigint
                +rpg9.ajuste_pa_condicoes(p_sala.id,v_ficha.id)-v_reservado);
            v_custo := v_custo + v_custo_carta;$depois$);
select pg_temp.rpg9_integrar('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)',
$antes$v_custo, v_disponivel - v_custo, v_ficha.pa_turno,$antes$,
$depois$v_custo, greatest(0,v_ficha.pa::bigint-v_custo-v_reservado
            +rpg9.ajuste_pa_condicoes(p_sala.id,v_ficha.id)),
        greatest(0,v_ficha.pa_turno::bigint+rpg9.ajuste_pa_condicoes(p_sala.id,v_ficha.id)),$depois$);

select pg_temp.rpg9_integrar('rpg9.responder_ataque(public.salas,jsonb)',
$antes$    elsif resposta='rolar' then
        atributo$antes$,
$depois$    elsif resposta='rolar' then
        perform rpg9.conferir_condicao(p_sala.id,ficha.id,'defender');
        atributo$depois$);
select pg_temp.rpg9_integrar('rpg9.rolar_teste(public.salas,text,jsonb)',
$antes$    efeitos record; redutor integer; custo integer;$antes$,
$depois$    efeitos record; redutor integer; custo integer; carta_rpg9 rpg9.cartas;$depois$);
select pg_temp.rpg9_integrar('rpg9.rolar_teste(public.salas,text,jsonb)',
$antes$    redutor:=rpg9.redutor$antes$,
$depois$    if p_acao='rolar_npc' and v_carta_id is not null then
        select * into carta_rpg9 from rpg9.cartas where sala_id=p_sala.id and id=v_carta_id;
    end if;
    if v_ficha is not null then
        perform rpg9.conferir_condicao(p_sala.id,v_ficha,case when v_jogada.lado='passivo' then 'defender' else 'teste' end,carta_rpg9);
    end if;
    redutor:=rpg9.redutor$depois$);
select pg_temp.rpg9_integrar('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)',
$antes$    atributo := teste.regra$antes$,
$depois$    perform rpg9.conferir_condicao(p_sala.id,ficha.id,'teste');
    atributo := teste.regra$depois$);

select pg_temp.rpg9_integrar('rpg9.operar(uuid,text,jsonb)',
$antes$    if not v_mestre and p_acao in ('estrutura'$antes$,
$depois$    if not v_mestre and p_acao in ('autorizar_excecao','estrutura'$depois$);
select pg_temp.rpg9_integrar('rpg9.operar(uuid,text,jsonb)',
$antes$    if p_acao in ('responder_ataque','usar_cartas','rolar'$antes$,
$depois$    if p_acao in ('autorizar_excecao','responder_ataque','usar_cartas','rolar'$depois$);
select pg_temp.rpg9_integrar('rpg9.operar(uuid,text,jsonb)',
$antes$        when 'descanso' then$antes$,
$depois$        when 'autorizar_excecao' then perform rpg9.autorizar_excecao(v_sala,p_dados);
        when 'descanso' then$depois$);
select pg_temp.rpg9_integrar('rpg9.operar(uuid,text,jsonb)',
$antes$perform rpg9.controlar_efeito(p_sala,'efeito',jsonb_build_object('id',p_dados->'id','titulo','Descanso'$antes$,
$depois$perform rpg9.controlar_efeito(p_sala,'descanso',jsonb_build_object('id',p_dados->'id','titulo','Descanso'$depois$);
select pg_temp.rpg9_integrar('rpg9.salvar_ficha(public.salas,jsonb)',
$antes$        v_forcas := v_forcas || jsonb_build_object(v_forca,$antes$,
$depois$        if not v_mestre and v_ficha.formacao_confirmada
            and v_atual>coalesce((v_ficha.forcas->v_forca->>'atual')::integer,v_atual)
            and exists(select from rpg9.bloqueios_condicao(p_sala.id,v_ficha.id,'recuperacao')) then
            raise exception 'Recuperação bloqueada por condição. O mestre pode autorizar um descanso.';
        end if;
        v_forcas := v_forcas || jsonb_build_object(v_forca,$depois$);

select pg_temp.rpg9_integrar('rpg9.alterar_cena(uuid,text,jsonb)',
$antes$    v_revelados integer;$antes$,
$depois$    v_revelados integer;
    consumo_excecao boolean;$depois$);
select pg_temp.rpg9_integrar('rpg9.alterar_cena(uuid,text,jsonb)',
$antes$        if rpg9.cena_atual() is not null then
            update rpg9.elenco set x=v_x,y=v_y$antes$,
$depois$        if v_sala.modo='rpg9' and exists(select from rpg9.pinos_contexto(p_sala) p
            where p.ficha_id=v_id and (p.x,p.y)<>(v_x,v_y)) then
            consumo_excecao:=exists(select from rpg9.excecoes_ativas(p_sala,v_id) x where x.acao='movimento');
            perform rpg9.conferir_condicao(p_sala,v_id,'movimento');
            if consumo_excecao then
                perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||p_sala::text,true);
            end if;
        end if;
        if rpg9.cena_atual() is not null then
            update rpg9.elenco set x=v_x,y=v_y$depois$);

select pg_temp.rpg9_integrar('rpg9.estado_cena(uuid)',
$antes$                'movel',not coalesce((condicao->>'fora')::boolean,false) and$antes$,
$depois$                'motivo_movimento',case when motivo is not null then 'Movimento bloqueado por '||motivo end,
                'movel',motivo is null and not coalesce((condicao->>'fora')::boolean,false) and$depois$);
select pg_temp.rpg9_integrar('rpg9.estado_cena(uuid)',
$antes$            left join rpg9.midia a$antes$,
$depois$            cross join lateral (select case when v_sala.modo='rpg9'
                and (v_sala.mestre_id=auth.uid() or f.dono_id=auth.uid())
                then rpg9.motivo_condicao(p_sala,f.id,'movimento') end motivo) movimento
            left join rpg9.midia a$depois$);

select pg_temp.rpg9_integrar('rpg9.estado_dos_efeitos(uuid,uuid)',
$antes$        select a.numero,a.ajustes$antes$,
$depois$        select a.id,a.numero,a.titulo,a.ajustes,a.restricoes$depois$);
select pg_temp.rpg9_integrar('rpg9.estado_dos_efeitos(uuid,uuid)',
$antes$        'efeitos_ativos',$antes$,
$depois$        'restricoes_ativas',coalesce((select jsonb_agg(jsonb_build_object('id',id,'titulo',titulo,'regra',restricoes) order by numero)
            from ativos where restricoes<>'{}'),'[]'),
        'excecoes_condicao',coalesce((select jsonb_agg(jsonb_build_object('acao',x.acao,'carta_id',x.carta_id,'efeitos',x.efeitos)
            order by x.acao,x.carta_id) from rpg9.excecoes_ativas(p_sala,p_ficha) x),'[]'),
        'pa_ajuste',coalesce((select sum((restricoes->>'pa')::int) from ativos),0),
        'efeitos_ativos',$depois$);

-- A rolagem livre só sincroniza a ficha se um gatilho aplicou uma condição.
select pg_temp.rpg9_integrar('rpg9.rolar_avulso(public.salas,jsonb)',
$antes$'natural',gen_random_uuid()::text,v_ficha$antes$,
$depois$'natural','avulso/'||gen_random_uuid()::text,v_ficha$depois$);
select pg_temp.rpg9_integrar('rpg9.disparar_gatilhos(uuid,text,text,uuid,uuid,uuid,integer,integer)',
$antes$    avisos text[] := '{}';$antes$,
$depois$    avisos text[] := '{}';
    mudou_ficha boolean := false;$depois$);
select pg_temp.rpg9_integrar('rpg9.disparar_gatilhos(uuid,text,text,uuid,uuid,uuid,integer,integer)',
$antes$            jsonb_build_object('id',efeito,'alvos',jsonb_build_array(alvo)));$antes$,
$depois$            jsonb_build_object('id',efeito,'alvos',jsonb_build_array(alvo)));
        mudou_ficha:=true;$depois$);
select pg_temp.rpg9_integrar('rpg9.disparar_gatilhos(uuid,text,text,uuid,uuid,uuid,integer,integer)',
$antes$    end loop;
    return avisos;$antes$,
$depois$    end loop;
    if mudou_ficha and origem like 'avulso/%' then
        perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||sala::text,true);
    end if;
    return avisos;$depois$);

drop function pg_temp.rpg9_integrar(regprocedure,text,text);
