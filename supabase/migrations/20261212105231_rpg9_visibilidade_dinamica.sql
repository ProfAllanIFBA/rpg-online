-- Etapa 15. As concessões são do elenco desta cena, nunca da ficha global.
create table rpg9.visibilidade (
    sala_id uuid not null references public.salas on delete cascade,
    cena_id uuid references rpg9.cenas on delete cascade,
    ficha_id uuid not null references rpg9.fichas on delete cascade,
    opcoes jsonb not null,
    revisao integer not null,
    unique nulls not distinct(sala_id,cena_id,ficha_id)
);
alter table rpg9.visibilidade enable row level security;
revoke all on rpg9.visibilidade from public,anon,authenticated;

create function rpg9.opcoes_visuais(s uuid, f uuid) returns jsonb
language sql stable set search_path='' as $$
    select '{"geral":true,"reservas":false,"atributos":false,"estruturas":false,"usos":true,"revisao":0}'::jsonb ||
        coalesce((select opcoes||jsonb_build_object('revisao',revisao) from rpg9.visibilidade
            where sala_id=s and ficha_id=f and cena_id is not distinct from rpg9.cena_atual()),'{}');
$$;

create function rpg9.mudar_visibilidade(s uuid,d jsonb) returns void
language plpgsql set search_path='' as $$
declare
    f uuid:=(d->>'ficha_id')::uuid;
    campo text:=d->>'campo';
    v jsonb:=rpg9.opcoes_visuais(s,f);
    c uuid:=rpg9.cena_atual();
begin
    if not exists(select from public.salas where id=s and mestre_id=auth.uid())
        or not exists(select from rpg9.fichas where sala_id=s and id=f and tipo<>'modelo')
        or not rpg9.ficha_na_cena(s,f)
        or (c is not null and not exists(select from rpg9.cenas where id=c and sala_id=s and estado='aberta'))
        or (d->>'cena_id')::uuid is distinct from c
        or (d->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(s)
        or (d->>'cena_acoes')::integer is distinct from (select cena_acoes from rpg9.mesas where sala_id=s)
        or d->'revisao' is distinct from v->'revisao' then
        raise exception 'A visibilidade ou a cena mudou. Atualize a ficha.';
    end if;
    if campo is null or campo not in ('geral','reservas','atributos','estruturas','usos')
        or jsonb_typeof(d->'mostrar') is distinct from 'boolean' then
        raise exception 'Escolha um campo e sua visibilidade.';
    end if;
    insert into rpg9.visibilidade(sala_id,cena_id,ficha_id,opcoes,revisao)
    values(s,c,f,(v-'revisao')||jsonb_build_object(campo,d->'mostrar'),(v->>'revisao')::int+1)
    on conflict(sala_id,cena_id,ficha_id) do update set opcoes=excluded.opcoes,revisao=excluded.revisao;
end;
$$;

create function rpg9.ficha_publica(s uuid,f uuid) returns boolean
language sql stable set search_path='' as $$
    select rpg9.participa_cena(s,auth.uid()) and rpg9.ficha_na_cena(s,f) and exists(
        select from rpg9.pinos_contexto(s) p where p.sala_id=s and p.ficha_id=f and p.visivel);
$$;

-- Somente dados de leitura. A ficha de terceiros nunca entra em fichas, estoque ou Mão.
create function rpg9.consultas_visuais(s uuid,mestre boolean) returns jsonb
language sql stable set search_path='' as $$
    with elenco as materialized (
        select f.*,rpg9.opcoes_visuais(s,f.id) v from rpg9.fichas f
        where f.sala_id=s and f.tipo<>'modelo' and rpg9.ficha_na_cena(s,f.id)
          and (mestre or (f.dono_id is distinct from auth.uid() and rpg9.ficha_publica(s,f.id)))
    )
    select coalesce(jsonb_object_agg(f.id,case when mestre then f.v else
        jsonb_build_object('id',f.id) ||
        case when (v->>'geral')::boolean then jsonb_strip_nulls(jsonb_build_object('estado',case
            when exists(select from rpg9.efeitos_ativos_da_ficha(s,f.id) e where e.publico and e.carta_id is null
                and e.cena_id is not distinct from rpg9.cena_atual() and e.restricoes @> '{"movimento":true}')
                then 'Imobilizado'
            when (f.forcas#>>'{FV,atual}')::int < (f.forcas#>>'{FV,maximo}')::int then 'Ferido'
            end)) else '{}' end ||
        case when (v->>'reservas')::boolean then jsonb_build_object('forcas',(
            select jsonb_object_agg(k,jsonb_build_object('atual',(f.forcas->k->>'atual')::bigint+a.delta,
                'maximo',f.forcas->k->'maximo')) from unnest(array['FV','FM','FE']) k
            cross join lateral rpg9.ajuste_por_efeitos(s,f.id,k) a)) else '{}' end ||
        case when (v->>'atributos')::boolean then jsonb_build_object('atributos',f.atributos,'atuais',f.atuais) else '{}' end ||
        case when (v->>'estruturas')::boolean then jsonb_build_object('raca_id',f.raca_id,'arquetipo_id',f.arquetipo_id)
            else '{}' end end),'{}') from elenco f;
$$;

create function rpg9.estrutura_conhecida(s uuid,m uuid) returns boolean
language sql stable set search_path='' as $$
    select exists(select from rpg9.fichas f where f.sala_id=s and m in (f.raca_id,f.arquetipo_id)
        and (f.dono_id=auth.uid() or (rpg9.ficha_publica(s,f.id) and (rpg9.opcoes_visuais(s,f.id)->>'estruturas')::boolean)));
$$;

create function rpg9.em_exibicao(s uuid,f uuid,c uuid) returns boolean
language sql stable set search_path='' as $$
    select exists(select from rpg9.cartas_em_jogo j where j.sala_id=s and j.ficha_id=f and j.carta_id=c
        and j.cena_id is not distinct from rpg9.cena_atual() and rpg9.ficha_publica(s,f));
$$;

create or replace function rpg9.carta_revelada(p_sala uuid,p_carta uuid) returns boolean
language sql stable set search_path='' as $$
    select exists(select from rpg9.cartas_em_jogo j where j.sala_id=p_sala and j.carta_id=p_carta
        and j.cena_id is not distinct from rpg9.cena_atual() and rpg9.ficha_publica(p_sala,j.ficha_id));
$$;

-- O mesmo filtro vale para uso normal, defesa, proteção e habilidades vinculadas.
create function rpg9.filtrar_revelacao() returns trigger language plpgsql set search_path='' as $$
begin
    if new.por_uso and not (rpg9.opcoes_visuais(new.sala_id,new.ficha_id)->>'usos')::boolean then
        return null;
    end if;
    return new;
end;
$$;
create trigger filtrar_revelacao before insert on rpg9.cartas_em_jogo
    for each row execute function rpg9.filtrar_revelacao();

revoke all on function rpg9.opcoes_visuais(uuid,uuid),rpg9.mudar_visibilidade(uuid,jsonb),
    rpg9.ficha_publica(uuid,uuid),rpg9.consultas_visuais(uuid,boolean),rpg9.estrutura_conhecida(uuid,uuid),
    rpg9.em_exibicao(uuid,uuid,uuid),rpg9.filtrar_revelacao() from public,anon,authenticated;

-- Alterar apenas as expressões previstas nas funções vigentes (Etapas 12–14).
create function pg_temp.ajustar15(alvo regprocedure,de text,para text,n int default 1)
returns void language plpgsql as $$
declare corpo text:=pg_get_functiondef(alvo);
begin
    if (length(corpo)-length(replace(corpo,de,'')))/length(de)<>n then
        raise exception 'Etapa 15: versão inesperada de % em %',alvo,de;
    end if;
    execute replace(corpo,de,para);
end;
$$;
select pg_temp.ajustar15('rpg9.operar(uuid,text,jsonb)', $a$'salvar_espolios','entregar_espolios'$a$,
    $b$'visibilidade_ficha','salvar_espolios','entregar_espolios'$b$);
select pg_temp.ajustar15('rpg9.operar(uuid,text,jsonb)', $a$case p_acao$a$,
    $b$case p_acao
        when 'visibilidade_ficha' then perform rpg9.mudar_visibilidade(p_sala,p_dados);$b$);
select pg_temp.ajustar15('rpg9.operar(uuid,text,jsonb)',
    'delete from rpg9.cartas_em_jogo where sala_id=p_sala and cena_id is null;',
    'delete from rpg9.visibilidade where sala_id=p_sala and cena_id is null;
            delete from rpg9.cartas_em_jogo where sala_id=p_sala and cena_id is null;',2);
select pg_temp.ajustar15('rpg9.estado(uuid)', $a$'estruturas',rpg9.estruturas_visiveis$a$,
    $b$'consultas',rpg9.consultas_visuais(p_sala,v_mestre),'estruturas',rpg9.estruturas_visiveis$b$);
select pg_temp.ajustar15('rpg9.estado(uuid)',
    'and (j.por_uso or exists(select from rpg9.pinos_contexto(p_sala) p where p.ficha_id=j.ficha_id and p.visivel))',
    'and (v_mestre or rpg9.ficha_publica(p_sala,j.ficha_id))');
select pg_temp.ajustar15('rpg9.referencias_cartas_chat(uuid,uuid)',
    'and (j.por_uso or exists (
                      select from rpg9.pinos_contexto(p_sala) p where p.ficha_id=j.ficha_id and p.visivel))',
    'and (rpg9.ficha_publica(p_sala,j.ficha_id) or exists(select from public.salas where id=p_sala and mestre_id=auth.uid()))');
select pg_temp.ajustar15('rpg9.pode_consultar_carta(uuid,uuid,boolean,boolean)',
    'select p_mestre or', 'select p_mestre or exists(select from rpg9.cartas c where c.sala_id=p_sala and c.id=p_carta
        and c.estrutural is not null and rpg9.estrutura_conhecida(p_sala,coalesce(c.origem_estrutural,c.id))) or');
select pg_temp.ajustar15('rpg9.estruturas_visiveis(uuid,boolean)',
    'exists(select from rpg9.fichas f where f.sala_id=sala and f.dono_id=auth.uid()
            and m.id in (f.raca_id,f.arquetipo_id))','rpg9.estrutura_conhecida(sala,m.id)');
select pg_temp.ajustar15('rpg9.estruturas_visiveis(uuid,boolean)',
    $a$|| case when h.uso?$a$,$b$|| jsonb_build_object('tem_foto',h.miniatura is not null) || case when h.uso?$b$);
select pg_temp.ajustar15('rpg9.estado_cena(uuid)',
    $a$then rpg9.condicao(p_sala,f.id)$a$,
    $b$and (v_sala.mestre_id=auth.uid() or f.dono_id=auth.uid()) then rpg9.condicao(p_sala,f.id)$b$);
select pg_temp.ajustar15('rpg9.estado_cena(uuid)','where p.sala_id = p_sala and p.visivel',
    $b$where p.sala_id = p_sala and p.visivel and (v_sala.modo<>'rpg9' or v_sala.mestre_id=auth.uid()
                or rpg9.ficha_publica(p_sala,f.id))$b$);
select pg_temp.ajustar15('rpg9.alterar_cena(uuid,text,jsonb)',
    $a$if (rpg9.condicao(p_sala,$a$,$b$if (v_mestre or exists(select from rpg9.fichas where sala_id=p_sala and id=(p_dados->>'id')::uuid and dono_id=auth.uid())) and (rpg9.condicao(p_sala,$b$);


-- Cada consulta de cena nomeada requer a presença no elenco. A mesa principal
-- continua disponível para administração, chat e leitura da própria ficha.
select pg_temp.ajustar15('rpg9.validar_contexto(uuid,uuid,uuid)',
    $a$s.mestre_id=p_usuario or c.estado<>'preparada'$a$,
    $b$s.mestre_id=p_usuario or (c.estado='aberta' and c.sessao_id is not distinct from rpg9.sessao_ativa(p_sala)
            and exists(select from rpg9.elenco e join rpg9.fichas f on f.id=e.ficha_id
                where e.cena_id=c.id and e.participa and f.dono_id=p_usuario))$b$);
select pg_temp.ajustar15('rpg9.informacoes_cenas(public.salas)',
    $a$c.estado<>'preparada' or p_sala.mestre_id=auth.uid()$a$,
    $b$p_sala.mestre_id=auth.uid() or (c.estado='aberta' and c.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)
        and exists(select from rpg9.elenco e join rpg9.fichas f on f.id=e.ficha_id where e.cena_id=c.id and e.participa and f.dono_id=auth.uid()))$b$);
select pg_temp.ajustar15('rpg9.informacoes_cenas(public.salas)',
    $a$select a.id,a.personagem$a$,$b$select a.ficha_id,a.id,a.personagem$b$);
select pg_temp.ajustar15('rpg9.informacoes_cenas(public.salas)',
    'jsonb_agg(to_jsonb(i) order by i.criada_em desc)',
    $b$jsonb_agg(case when p_sala.mestre_id=auth.uid() then to_jsonb(i)
        else jsonb_build_object('id',i.id,'personagem',i.personagem,'nome',i.nome,'turno',i.turno,
            'situacao',i.situacao,'dados','{}'::jsonb) end order by i.criada_em desc)$b$);
select pg_temp.ajustar15('rpg9.informacoes_cenas(public.salas)',
    'where a.sala_id=p_sala.id and a.cena_id',
    'where (p_sala.mestre_id=auth.uid() or rpg9.em_exibicao(p_sala.id,a.ficha_id,a.carta_id))
          and a.sala_id=p_sala.id and a.cena_id');
select pg_temp.ajustar15('rpg9.dados_ataques(public.salas)',
    $a$'atacante_id',a.ficha_id,'atacante',a.personagem,'carta',a.nome$a$,
    $b$'atacante_id',case when p_sala.mestre_id=auth.uid() or rpg9.ficha_publica(p_sala.id,a.ficha_id) then a.ficha_id end,
            'atacante',case when p_sala.mestre_id=auth.uid() or rpg9.ficha_publica(p_sala.id,a.ficha_id) then a.personagem else 'Origem reservada' end,
            'carta',case when p_sala.mestre_id=auth.uid() or rpg9.em_exibicao(p_sala.id,a.ficha_id,a.carta_id) then a.nome else 'Ação reservada' end$b$);
select pg_temp.ajustar15('rpg9.pendencias_direcionadas(public.salas)',
    'where t.sala_id=p_sala.id',
    $b$cross join lateral (select p_sala.mestre_id<>auth.uid() and (a.id is not null or t.regra?'acao_origem')
        and not rpg9.em_exibicao(p_sala.id,a.ficha_id,a.carta_id) sigilo) priv
    where t.sala_id=p_sala.id$b$);
select pg_temp.ajustar15('rpg9.pendencias_direcionadas(public.salas)',
    $a$'titulo',t.titulo$a$,$b$'titulo',case when sigilo then 'Resistência' else t.titulo end$b$);
select pg_temp.ajustar15('rpg9.pendencias_direcionadas(public.salas)',
    $a$'instrucao',t.regra->>'instrucao'$a$,$b$'instrucao',case when not sigilo then t.regra->>'instrucao' end$b$);
select pg_temp.ajustar15('rpg9.pendencias_direcionadas(public.salas)',
    $a$'origem_id',a.ficha_id,'origem_nome',a.personagem$a$,
    $b$'origem_id',case when not sigilo then a.ficha_id end,'origem_nome',case when not sigilo then a.personagem end$b$);
select pg_temp.ajustar15('rpg9.estado(uuid)',
    $a$'jogadas', coalesce(($a$,$b$'registros',case when v_mestre then t.registros else '[]'::jsonb end,'jogadas', coalesce(($b$);
select pg_temp.ajustar15('rpg9.estado(uuid)',
    $a$or j.estado = 'rolada'$a$,'');
select pg_temp.ajustar15('rpg9.estado(uuid)',
    $a$'npc', f.nome$a$,$b$'npc', case when v_mestre or rpg9.ficha_publica(p_sala,f.id) then f.nome end$b$);

-- Nem efeitos encerrados, nem alvos expirados, nem a origem privada de um gatilho
-- devem reaparecer por número de efeito.
select pg_temp.ajustar15('rpg9.efeito_visivel_na_cena(rpg9.efeitos)',
    'select p_efeito.publico and (',
    'select p_efeito.publico and p_efeito.carta_id is null
        and p_efeito.cena_id is not distinct from rpg9.cena_atual()
        and rpg9.efeito_ativo(p_efeito,(rpg9.mesa_da_cena(p_efeito.sala_id)).turno) and (');
select pg_temp.ajustar15('rpg9.efeito_visivel_na_cena(rpg9.efeitos)',
    'p.visivel where a.efeito_id=p_efeito.id',
    'p.visivel join rpg9.fichas f on f.id=a.ficha_id where a.efeito_id=p_efeito.id
            and not a.encerrado and (a.expira_passo is null or f.passo<a.expira_passo)');
select pg_temp.ajustar15('rpg9.pode_ler_efeito(public.salas,rpg9.efeitos)',
    'or rpg9.efeito_visivel_na_cena(p_efeito)',
    'or (rpg9.participa_cena(p_sala.id,auth.uid()) and rpg9.efeito_visivel_na_cena(p_efeito))');
select pg_temp.ajustar15('rpg9.detalhes_do_efeito(rpg9.efeitos,integer,boolean)',
    $a$'rodada_cena_origem'])$a$,$b$'rodada_cena_origem'] -
        case when p_mestre then array[]::text[] else array['vinculo_gatilho','regra_gatilho','cena_id'] end)$b$);
select pg_temp.ajustar15('rpg9.detalhes_do_efeito(rpg9.efeitos,integer,boolean)',
    'p_efeito.publico and exists(select from rpg9.pinos_contexto',
    'rpg9.efeito_visivel_na_cena(p_efeito) and rpg9.participa_cena(p_efeito.sala_id,auth.uid())
                    and not a.encerrado and (a.expira_passo is null or f.passo<a.expira_passo)
                    and exists(select from rpg9.pinos_contexto');
select pg_temp.ajustar15('rpg9.consultar_efeito(uuid,integer)',
    'select m.turno into turno from rpg9.mesas m where m.sala_id=p_sala;',
    'turno:=(rpg9.mesa_da_cena(p_sala)).turno;');
select pg_temp.ajustar15('rpg9.controlar_efeito(uuid,text,jsonb)',
    'and (t.ativado or rpg9.origem_pendente_na_cena(t));',
    'and (t.cena_id is not distinct from rpg9.cena_atual() or rpg9.origem_pendente_na_cena(t))
            and (t.ativado or rpg9.origem_pendente_na_cena(t));');

-- Não usar o texto integral de terceiros como resposta à defesa.
select pg_temp.ajustar15('rpg9.responder_ataque(public.salas,jsonb)',
    'ataque.personagem,ficha.nome,ataque.nome,trecho,acerto,',
    $b$case when p_sala.mestre_id=auth.uid() then ataque.personagem else 'Ataque' end,ficha.nome,
        case when p_sala.mestre_id=auth.uid() then ataque.nome else 'Resposta' end,trecho,acerto,$b$);
select pg_temp.ajustar15('rpg9.resistencia_avulsa(public.salas,text,jsonb)',
    $a$titulo:=ataque.personagem||' · '||ataque.nome;$a$,
    $b$titulo:=case when mestre then ataque.personagem||' · '||ataque.nome else 'Ataque' end;$b$);
select pg_temp.ajustar15('rpg9.resistencia_avulsa(public.salas,text,jsonb)',
    'titulo:=teste.titulo;', $b$titulo:=case when mestre then teste.titulo else 'Resistência' end;$b$);
select pg_temp.ajustar15('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)',
    'teste.titulo,ficha.nome,dado', $b$case when mestre then teste.titulo else 'Teste' end,ficha.nome,dado$b$);

-- Histórico bruto (inclui detalhes legados sem metadados) é privativo do mestre.
-- A política permissiva de participação na sala continua necessária. O mesmo
-- filtro protege SELECT e a assinatura Postgres Changes, inclusive para chat livre.
create function rpg9.pode_ver_evento(s text,chat uuid,t text) returns boolean
language sql stable security definer set search_path='' as $$
    select auth.uid() is not null and not exists(
        select from public.salas m where m.id::text=s and m.modo='rpg9' and m.mestre_id<>auth.uid()
        and (t='dado' or exists(select from rpg9.cenas c where c.id=chat and c.sala_id=m.id
            and (c.estado='preparada' or not exists(select from rpg9.elenco e join rpg9.fichas f on f.id=e.ficha_id
                 where e.cena_id=c.id and e.participa and f.dono_id=auth.uid())))));
$$;
revoke all on function rpg9.pode_ver_evento(text,uuid,text) from public,anon;
grant execute on function rpg9.pode_ver_evento(text,uuid,text) to authenticated;
create policy rpg9_leitura_contextual on public.eventos as restrictive for select to authenticated
    using (rpg9.pode_ver_evento(sala,sessao_rpg9_id,tipo));

create table rpg9.resumos_chat (
    evento_id uuid primary key references public.eventos(id) on delete cascade,
    resumo text not null,
    propria uuid
);
alter table rpg9.resumos_chat enable row level security;
revoke all on rpg9.resumos_chat from public,anon,authenticated;

-- Resumos montados com resultados estruturados, sem extrair campos de texto livre.
create function rpg9.resumir_evento(evento jsonb,resumo text,propria uuid default null)
returns jsonb language plpgsql set search_path='' as $$
begin
    insert into rpg9.resumos_chat values((evento->>'id')::uuid,resumo,propria);
    return evento;
end;
$$;
revoke all on function rpg9.resumir_evento(jsonb,text,uuid) from public,anon,authenticated;

select pg_temp.ajustar15('rpg9.rolar_avulso(public.salas,jsonb)',
    'if v_atributo is null then','if v_atributo is null then
            select 0::bigint as delta into efeitos;');
select pg_temp.ajustar15('rpg9.rolar_avulso(public.salas,jsonb)',
    'return rpg9.publicar_dado(p_sala.id, v_texto);',
    $b$return rpg9.resumir_evento(rpg9.publicar_dado(p_sala.id,v_texto),
        format('🎲 d%s · Resultado %s',faces,v_dado::bigint+coalesce(v_valor_atual,0)+v_bonus+redutor+
            efeitos.delta),v_personagem.dono_id);$b$);
select pg_temp.ajustar15('rpg9.rolar_teste(public.salas,text,jsonb)',
    $a$return rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s (%s)%s · etapa %s · 1d'||v_teste.faces_dado||' → %s%s%s = %s',
        v_teste.titulo, v_jogada.nome, v_jogada.atributo,
        coalesce(' · ' || v_habilidade, ''), v_teste.etapa,
        v_dado, rpg9.notacao_bonus(v_jogada.bonus),rpg9.notacao_efeitos(efeitos.delta,efeitos.numeros)||rpg9.nota_forcas(redutor),
        v_dado::bigint + v_jogada.bonus + efeitos.delta+redutor)||case when custo>0 then format(' · Insistência: %s FM',custo) else '' end);$a$,
    $b$return rpg9.resumir_evento(rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s (%s)%s · etapa %s · 1d'||v_teste.faces_dado||' → %s%s%s = %s',
        v_teste.titulo, v_jogada.nome, v_jogada.atributo,
        coalesce(' · ' || v_habilidade, ''), v_teste.etapa,
        v_dado, rpg9.notacao_bonus(v_jogada.bonus),rpg9.notacao_efeitos(efeitos.delta,efeitos.numeros)||rpg9.nota_forcas(redutor),
        v_dado::bigint + v_jogada.bonus + efeitos.delta+redutor)||case when custo>0 then format(' · Insistência: %s FM',custo) else '' end),
        format('🎲 Teste · Resultado %s',v_dado::bigint+v_jogada.bonus+efeitos.delta+redutor),v_jogada.usuario_id);$b$);
select pg_temp.ajustar15('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)',
    $a$return rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s · 1d'||teste.faces_dado||' → %s%s (%s atual)%s%s%s%s = %s · ND %s · %s',
        case when mestre then teste.titulo else 'Teste' end,ficha.nome,dado,rpg9.notacao_bonus(valor_atual),atributo,
        case when bonus <> 0 then rpg9.notacao_bonus(bonus) || ' (bônus do teste)' else '' end,
        case when ajuste_tipo <> 0 then format(' %s (resistência por tipo)',
            case when ajuste_tipo>0 then '+'||ajuste_tipo else ajuste_tipo::text end) else '' end,
        rpg9.notacao_efeitos(efeito.delta,efeito.numeros),
        rpg9.nota_forcas(forcas),total,teste.nd,case when passou then 'Sucesso' else 'Falha' end) || desfecho);$a$,
    $b$return rpg9.resumir_evento(rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s · 1d'||teste.faces_dado||' → %s%s (%s atual)%s%s%s%s = %s · ND %s · %s',
        case when mestre then teste.titulo else 'Teste' end,ficha.nome,dado,rpg9.notacao_bonus(valor_atual),atributo,
        case when bonus <> 0 then rpg9.notacao_bonus(bonus) || ' (bônus do teste)' else '' end,
        case when ajuste_tipo <> 0 then format(' %s (resistência por tipo)',
            case when ajuste_tipo>0 then '+'||ajuste_tipo else ajuste_tipo::text end) else '' end,
        rpg9.notacao_efeitos(efeito.delta,efeito.numeros),
        rpg9.nota_forcas(forcas),total,teste.nd,case when passou then 'Sucesso' else 'Falha' end) || desfecho),format('🎲 Teste · Resultado %s · %s',total,case when passou then 'Sucesso' else 'Falha' end));$b$);
select pg_temp.ajustar15('rpg9.responder_ataque(public.salas,jsonb)',
    $a$return rpg9.publicar_dado(p_sala.id,format('%s contra %s · %s · %s · Ataque %s · %s',
        case when p_sala.mestre_id=auth.uid() then ataque.personagem else 'Ataque' end,ficha.nome,
        case when p_sala.mestre_id=auth.uid() then ataque.nome else 'Resposta' end,trecho,acerto,
        case when acertou then 'Atingiu · Mestre confirma a consequência' else concat_ws(' · ','Defendeu',nullif(array_to_string(avisos,', '),'')) end));$a$,
    $b$return rpg9.resumir_evento(rpg9.publicar_dado(p_sala.id,format('%s contra %s · %s · %s · Ataque %s · %s',
        case when p_sala.mestre_id=auth.uid() then ataque.personagem else 'Ataque' end,ficha.nome,
        case when p_sala.mestre_id=auth.uid() then ataque.nome else 'Resposta' end,trecho,acerto,
        case when acertou then 'Atingiu · Mestre confirma a consequência' else concat_ws(' · ','Defendeu',nullif(array_to_string(avisos,', '),'')) end)),case when acertou then 'Atingiu · Mestre confirma a consequência' else 'Defendeu' end);$b$);

-- A notificação não leva o conteúdo. Reaproveitar o canal privado e agrupar
-- todos os registros de um mesmo chat na mesma transação.
create function rpg9.avisar_chat(s uuid,c uuid) returns void language plpgsql set search_path='' as $$
declare chave text:='rpg9.aviso_'||replace(coalesce(c,s)::text,'-','');
begin
    if current_setting(chave,true) is distinct from '1' then
        perform set_config(chave,'1',true);
        perform realtime.send(jsonb_build_object('jogada',true,'sessao_id',c),'chat_alterado','mesa-'||s::text,true);
    end if;
end;
$$;
revoke all on function rpg9.avisar_chat(uuid,uuid) from public,anon,authenticated;
select pg_temp.ajustar15('rpg9.publicar_dado(uuid,text)','return to_jsonb(v_evento);',
    'perform rpg9.avisar_chat(p_sala,v_evento.sessao_rpg9_id);
    return to_jsonb(v_evento);');
select pg_temp.ajustar15('rpg9.publicar_tempo(uuid,uuid,text)',
    'p.usuario_id=auth.uid();','p.usuario_id=auth.uid();
    select rpg9.avisar_chat(sala,chat);');

select pg_temp.ajustar15('public.mesa_historico_chat(uuid,uuid,boolean,timestamptz,uuid)',
    'perform rpg9.acesso(p_sala);',
    $b$perform rpg9.acesso(p_sala);
    if not rpg9.pode_ver_evento(p_sala::text,p_sessao,'chat') then raise exception 'Chat indisponível.'; end if;$b$);
select pg_temp.ajustar15('public.mesa_historico_chat(uuid,uuid,boolean,timestamptz,uuid)',
    'e.tipo,e.conteudo,e.created_at,e.sessao_rpg9_id
        from public.eventos e',
    $b$e.tipo,case
            when e.tipo<>'dado' or rpg9.pode_ver_evento(e.sala,e.sessao_rpg9_id,e.tipo) then e.conteudo
            when e.usuario_id=auth.uid() and (r.propria=auth.uid() or f.dono_id=auth.uid()) then e.conteudo
            when cc.evento_id is not null then 'Jogada de carta'
            else coalesce(r.resumo,'Registro da mesa · detalhes reservados') end conteudo,
            e.created_at,e.sessao_rpg9_id
        from public.eventos e
        left join rpg9.resumos_chat r on r.evento_id=e.id
        left join rpg9.cartas_no_chat cc on cc.evento_id=e.id and cc.sala_id=p_sala
        left join rpg9.fichas f on f.id=cc.ficha_id and f.sala_id=p_sala$b$);


-- Só vincular uma habilidade à sua origem quando a estrutura também for conhecida.
select pg_temp.ajustar15('rpg9.ler_carta(uuid,uuid)',
    $a$v_carta := v_carta - 'disponivel_para';$a$,
    $b$v_carta := v_carta - 'disponivel_para';
        if v_carta->>'origem_estrutural' is not null and not rpg9.estrutura_conhecida(p_sala,(v_carta->>'origem_estrutural')::uuid) then
            v_carta:=v_carta-'origem_estrutural';
        end if;$b$);
select pg_temp.ajustar15('rpg9.recuperar_condicao(public.salas,text,jsonb)',
    $a$return rpg9.publicar_dado(sala.id,mensagem||format(' · %s PA',custo));$a$,
    $b$return rpg9.resumir_evento(rpg9.publicar_dado(sala.id,mensagem||format(' · %s PA',custo)),
        case when efeito.publico then (case when escapando then 'Escape · ' else 'Ajuda · ' end)||desfecho
            else 'Registro da mesa · detalhes reservados' end);$b$);
select pg_temp.ajustar15('rpg9.alvo_de_ataque(public.salas,uuid)',
    'or exists(
                select from rpg9.pinos_contexto(p_sala.id) p where p.ficha_id=f.id and p.visivel
            )','or rpg9.ficha_publica(p_sala.id,f.id)');

-- Arquivos de mapa e retratos compartilhados somente com o elenco autorizado.
select pg_temp.ajustar15('rpg9.pode_ler_midia(text)',
    $a$c.estado<>'preparada'$a$,
    $b$(s.modo<>'rpg9' and c.estado<>'preparada' or c.estado='aberta'
        and c.sessao_id is not distinct from rpg9.sessao_ativa(s.id)
        and exists(select from rpg9.elenco x join rpg9.fichas y on y.id=x.ficha_id
            where x.cena_id=c.id and x.participa and y.dono_id=j.usuario_id))$b$,2);
select pg_temp.ajustar15('rpg9.pode_ler_midia(text)',
    'or p.visivel)', $b$or (p.visivel and (s.modo<>'rpg9' or
        (rpg9.cena_atual() is null and rpg9.ficha_publica(s.id,a.ficha_id)))))$b$);
