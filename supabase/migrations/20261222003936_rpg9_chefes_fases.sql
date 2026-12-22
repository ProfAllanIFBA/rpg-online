-- Etapa 31: fases privadas por instância permanente, nunca por modelo.
create table rpg9.chefes (
    sala_id uuid not null references public.salas on delete cascade,
    cena_id uuid not null references rpg9.cenas on delete cascade,
    ficha_id uuid primary key,
    fases jsonb not null,
    atual int not null check(atual between 1 and 12),
    automatica boolean not null default true,
    efeito_id uuid references rpg9.efeitos on delete set null,
    revisao int not null default 1,
    foreign key(sala_id,ficha_id) references rpg9.fichas(sala_id,id) on delete cascade
);
create index chefes_cena on rpg9.chefes(sala_id,cena_id);
create table rpg9.chefes_historico (
    ficha_id uuid not null references rpg9.chefes on delete cascade,
    revisao int not null, anterior int, atual int not null, motivo text not null,
    origem text, criado_em timestamptz not null default now(), primary key(ficha_id,revisao)
);
create unique index chefes_origem on rpg9.chefes_historico(ficha_id,origem) where origem is not null;
alter table rpg9.chefes enable row level security;
alter table rpg9.chefes_historico enable row level security;
revoke all on rpg9.chefes,rpg9.chefes_historico from public,anon,authenticated;

create function rpg9.cartas_fases(fases jsonb,ate int default 12) returns setof uuid
language sql immutable set search_path='' as $$
    select distinct k::uuid from jsonb_array_elements(fases) with ordinality p(fase,n)
    cross join lateral jsonb_array_elements_text(p.fase->'cartas') k where p.n<=ate
$$;
create function rpg9.carta_bloqueada_fase(s uuid,f uuid,k uuid) returns boolean
language sql stable set search_path='' as $$
    select exists(select from rpg9.chefes h where h.sala_id=s and h.ficha_id=f
      and k in(select rpg9.cartas_fases(h.fases)) and k not in(select rpg9.cartas_fases(h.fases,h.atual)))
$$;
create function rpg9.validar_fases(f rpg9.fichas,fases jsonb,anteriores jsonb) returns void
language plpgsql set search_path='' as $$
declare p jsonb; g jsonb; n int:=0; k uuid;
begin
    if jsonb_typeof(fases) is distinct from 'array' or jsonb_array_length(fases) not between 2 and 12 then
        raise exception 'Configure de 2 a 12 fases ordenadas.'; end if;
    for p in select value from jsonb_array_elements(fases) loop
        n:=n+1;
        if jsonb_typeof(p) is distinct from 'object'
            or p-array['nome','gatilhos','cartas','bonus','sugestoes','publica','visual','cor']<>'{}'
            or coalesce(length(trim(p->>'nome')),0) not between 1 and 60 or coalesce(length(p->>'visual'),0)>180
            or coalesce(p->>'cor','') not in ('neutra','ouro','vermelho','azul','roxo','verde')
            or jsonb_typeof(p->'publica') is distinct from 'boolean'
            or jsonb_typeof(p->'gatilhos') is distinct from 'array' or jsonb_array_length(p->'gatilhos')>8
            or (n=1 and p->'gatilhos'<>'[]')
            or jsonb_typeof(p->'cartas') is distinct from 'array' or jsonb_array_length(p->'cartas')>20
            or jsonb_typeof(p->'sugestoes') is distinct from 'array' or jsonb_array_length(p->'sugestoes')>30
            or jsonb_typeof(p->'bonus') is distinct from 'object' then raise exception 'Revise os campos da fase %.',n; end if;
        for g in select value from jsonb_array_elements(p->'gatilhos') loop
            if jsonb_typeof(g) is distinct from 'object' or not coalesce(
                (g->>'tipo'='reserva' and g-array['tipo','reserva','limiar']='{}'
                 and g->>'reserva' in ('FV','FM','FE') and g->>'limiar' ~ '^-?[0-9]{1,7}$')
                or (g->>'tipo'='evento' and g-array['tipo','evento']='{}' and g->>'evento' in
                  ('acao_aplicada','acao_recebida','teste_sucesso','teste_falha','acertar','errar','receber_dano','defender','avancar_turno')),false)
            then raise exception 'Gatilho inválido na fase %.',n; end if;
        end loop;
        if p->'bonus'<>'{}' then
            perform rpg9.validar_ajustes(jsonb_build_object('modificador',p->'bonus'),true);
            if p->'bonus' ?| array['FV','FM','FE'] then raise exception 'Bônus de fase deve ser de atributo.'; end if;
        end if;
        for k in select value::uuid from jsonb_array_elements_text(p->'cartas') loop
            if not exists(select from rpg9.vinculos v join rpg9.cartas c on c.id=v.carta_id
                where v.sala_id=f.sala_id and v.ficha_id=f.id and c.id=k and not c.basica and c.estrutural is null
                and c.tipo<>'Proteção' and not coalesce((c.uso->>'empunhar')::boolean,false)
                and not c.uso?'local_equipamento' and not v.empunhada
                and not exists(select from rpg9.efeitos e where e.carta_id=c.id and not e.fim_manual)
                and (not v.no_monte or k in(select rpg9.cartas_fases(anteriores)))) then
                raise exception 'Escolha cartas comuns da Mão, sem equipamento ou passivo.'; end if;
        end loop;
        if (select count(distinct value) from jsonb_array_elements_text(p->'sugestoes'))<>jsonb_array_length(p->'sugestoes')
            then raise exception 'Não repita cartas nas sugestões.'; end if;
        for k in select value::uuid from jsonb_array_elements_text(p->'sugestoes') loop
            if not exists(select from rpg9.cartas c where c.id=k and c.sala_id=f.sala_id and
                ((c.estrutural is null and (c.basica or exists(select from rpg9.vinculos v where v.ficha_id=f.id and v.carta_id=k)))
                 or (c.estrutural='habilidade' and c.origem_estrutural in(f.raca_id,f.arquetipo_id)))) then
                raise exception 'Escolha sugestões da ficha do chefe.'; end if;
            if k in(select rpg9.cartas_fases(fases)) and k not in(select rpg9.cartas_fases(fases,n)) then
                raise exception 'A carta sugerida ainda está bloqueada nesta fase.'; end if;
        end loop;
    end loop;
end $$;

create function rpg9.chefe_no_contexto(s uuid,c uuid,f uuid) returns boolean
language sql stable set search_path='' as $$
    select c is not null and c=rpg9.cena_atual() and auth.uid() is not null
    and exists(select from public.salas x join public.participantes p on p.sala_id=x.id
        where x.id=s and x.modo='rpg9' and p.usuario_id=auth.uid()
        and (x.mestre_id=auth.uid() or rpg9.participa_cena(s,auth.uid())))
    and exists(select from rpg9.cenas a join rpg9.elenco e on e.cena_id=a.id and e.sala_id=a.sala_id
        join rpg9.fichas v on v.id=e.ficha_id and v.sala_id=a.sala_id
        where a.id=c and a.sala_id=s and a.estado='aberta' and a.sessao_id is not distinct from rpg9.sessao_ativa(s)
        and e.ficha_id=f and e.participa and v.tipo='npc')
$$;

-- Uma única projeção mecânica: efeito modificador permanente, substituído
-- ao mudar; perfil NPC vigente; disponibilidade cumulativa das cartas.
create function rpg9.aplicar_fase(f uuid,destino int,motivo text,p_origem text,edicao boolean default false)
returns void language plpgsql set search_path='' as $$
declare h rpg9.chefes; ficha rpg9.fichas; p jsonb; velho int; eid uuid; regras jsonb; texto text;
begin
    select * into strict h from rpg9.chefes where ficha_id=f for update;
    if not rpg9.chefe_no_contexto(h.sala_id,h.cena_id,f) then return; end if;
    if destino is null or destino not between 1 and jsonb_array_length(h.fases) then raise exception 'Fase inexistente.'; end if;
    if p_origem is not null and exists(select from rpg9.chefes_historico x where x.ficha_id=f and x.origem=p_origem) then return; end if;
    velho:=h.atual;
    if destino=velho and not edicao then return; end if;
    p:=h.fases->(destino-1);
    if h.efeito_id is not null then update rpg9.efeitos set fim_manual=true where id=h.efeito_id; end if;
    if p->'bonus'<>'{}' then
        eid:=gen_random_uuid();
        perform rpg9.controlar_efeito(h.sala_id,'efeito',jsonb_build_object('id',eid,'titulo','Bônus de fase',
            'publico',false,'alvos',jsonb_build_array(f),'ajustes',jsonb_build_object('modificador',p->'bonus')));
    end if;
    select * into strict ficha from rpg9.fichas where id=f and sala_id=h.sala_id;
    select coalesce(jsonb_agg(jsonb_build_object('carta_id',k)),'[]') into regras from jsonb_array_elements_text(p->'sugestoes') k
        where exists(select from rpg9.cartas where sala_id=h.sala_id and id=k::uuid);
    insert into rpg9.comportamentos_npc(ficha_id,ativo,defesa,regras) values(f,regras<>'[]',false,regras)
        on conflict(ficha_id) do update set ativo=excluded.ativo,regras=excluded.regras;
    update rpg9.chefes set atual=destino,efeito_id=eid,revisao=revisao+1 where ficha_id=f returning * into h;
    -- Invalida ações preparadas antes da troca, sem alterar os custos ou contadores.
    update rpg9.fichas set revisao=revisao+1 where id=f;
    insert into rpg9.chefes_historico(ficha_id,revisao,anterior,atual,motivo,origem)
        values(f,h.revisao,case when motivo='configuração inicial' then null else velho end,destino,motivo,p_origem);
    if (destino<>velho or motivo='configuração inicial') and (p->>'publica')::boolean
        and exists(select from rpg9.elenco where cena_id=h.cena_id and ficha_id=f and participa and visivel) then
        texto:=format('%s · %s%s',ficha.nome,p->>'nome',case when coalesce(p->>'visual','')<>'' then ' · '||(p->>'visual') else '' end);
        perform rpg9.resumir_evento(rpg9.publicar_dado(h.sala_id,texto),texto);
    end if;
    perform rpg9.notificar_cena(h.sala_id);
    perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||h.sala_id::text,true);
end $$;

create function rpg9.avaliar_fase(s uuid,f uuid,antes jsonb,depois jsonb,evento text,p_origem text)
returns void language plpgsql set search_path='' as $$
declare h rpg9.chefes; alvo int;
begin
    select * into h from rpg9.chefes where ficha_id=f and sala_id=s and automatica and cena_id=rpg9.cena_atual() for update;
    if not found or not rpg9.chefe_no_contexto(s,h.cena_id,f) then return; end if;
    if p_origem is not null and exists(select from rpg9.chefes_historico x where x.ficha_id=f and x.origem=p_origem) then return; end if;
    select max(n)::int into alvo from jsonb_array_elements(h.fases) with ordinality p(fase,n)
      cross join lateral jsonb_array_elements(p.fase->'gatilhos') g
      where n>h.atual and ((evento is null and g->>'tipo'='reserva'
        and (antes->(g->>'reserva')->>'atual')::int>(g->>'limiar')::int
        and (depois->(g->>'reserva')->>'atual')::int<=(g->>'limiar')::int)
        or (evento is not null and n=h.atual+1 and g->>'tipo'='evento' and g->>'evento'=evento));
    if alvo is not null then perform rpg9.aplicar_fase(f,alvo,coalesce(evento,'limiar de reserva'),p_origem); end if;
end $$;
create function rpg9.gatilho_chefe_reserva() returns trigger language plpgsql set search_path='' as $$
begin
    perform rpg9.avaliar_fase(new.sala_id,new.id,old.forcas,new.forcas,null,null); return null;
end $$;
create trigger chefe_reserva after update of forcas on rpg9.fichas for each row
    when(new.tipo='npc' and old.forcas is distinct from new.forcas) execute function rpg9.gatilho_chefe_reserva();
create function rpg9.gatilho_chefe_evento() returns trigger language plpgsql set search_path='' as $$
declare f uuid; ev text;
begin
    if tg_table_name='acoes_cartas' then
        if new.cena_id is distinct from rpg9.cena_atual() or new.sessao_id is distinct from rpg9.sessao_ativa(new.sala_id) then return null; end if;
        perform rpg9.avaliar_fase(new.sala_id,new.ficha_id,null,null,'acao_aplicada','acao/'||new.id);
        foreach f in array coalesce(new.alvos,'{}'::uuid[]) loop
            if f<>new.ficha_id then perform rpg9.avaliar_fase(new.sala_id,f,null,null,'acao_recebida','acao/'||new.id); end if;
        end loop;
    else
        if new.cancelado or new.chat_id is distinct from rpg9.cena_atual() then return null; end if;
        ev:=case new.resultado->'sucesso' when 'true'::jsonb then 'teste_sucesso' when 'false'::jsonb then 'teste_falha' end;
        if ev is not null then perform rpg9.avaliar_fase(new.sala_id,new.ficha_id,null,null,ev,'teste/'||new.id); end if;
    end if;
    return null;
end $$;
create trigger chefe_evento_acao after update of situacao on rpg9.acoes_cartas for each row
    when(old.situacao='pendente' and new.situacao='aplicada') execute function rpg9.gatilho_chefe_evento();
create trigger chefe_evento_teste after update of resolvido_em on rpg9.testes_direcionados for each row
    when(old.resolvido_em is null and new.resolvido_em is not null) execute function rpg9.gatilho_chefe_evento();

create function rpg9.operar_chefe(s public.salas,c uuid,d jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare f rpg9.fichas; h rpg9.chefes; destino int; op text:=d->>'op'; rev int:=(d->>'revisao')::int;
begin
    if s.mestre_id is distinct from auth.uid() or (d->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(s.id)
       or not rpg9.chefe_no_contexto(s.id,c,(d->>'ficha_id')::uuid) then
        raise exception 'Somente o mestre pode configurar fases de um NPC da cena e sessão ativas.'; end if;
    select * into strict f from rpg9.fichas where id=(d->>'ficha_id')::uuid and sala_id=s.id and tipo='npc' for update;
    if exists(select from rpg9.invocacoes where ficha_id=f.id) then raise exception 'Configure uma instância permanente de NPC ou criatura.'; end if;
    select * into h from rpg9.chefes where ficha_id=f.id for update;
    if rev is distinct from coalesce(h.revisao,0) then raise exception 'As fases mudaram. Reabra o painel.'; end if;
    if h.ficha_id is not null and h.cena_id<>c and (op<>'salvar' or exists(
        select from rpg9.cenas a join rpg9.elenco e on e.cena_id=a.id
        where a.id=h.cena_id and a.estado='aberta' and e.ficha_id=f.id and e.participa
          and a.sessao_id is not distinct from rpg9.sessao_ativa(s.id))) then
        raise exception 'Este chefe está configurado em outra cena. Edite as fases após transferir o NPC.'; end if;
    if op='salvar' then
        perform rpg9.validar_fases(f,d->'fases',coalesce(h.fases,'[]'));
        if h.ficha_id is null then
            insert into rpg9.chefes(sala_id,cena_id,ficha_id,fases,atual,automatica,revisao)
                values(s.id,c,f.id,d->'fases',1,true,0);
            perform rpg9.aplicar_fase(f.id,1,'configuração inicial',null,true);
        else
            if h.atual>jsonb_array_length(d->'fases') then raise exception 'Corrija a fase antes de remover as fases atuais.'; end if;
            if h.fases=d->'fases' and h.cena_id=c then return '{}'; end if;
            update rpg9.chefes set fases=d->'fases',cena_id=c where ficha_id=f.id;
            perform rpg9.aplicar_fase(f.id,h.atual,'configuração editada',null,true);
        end if;
    elsif h.ficha_id is null then raise exception 'Configure primeiro as fases.';
    elsif op='automacao' then
        if jsonb_typeof(d->'automatica') is distinct from 'boolean' then raise exception 'Escolha ativar ou desativar.'; end if;
        if h.automatica=(d->>'automatica')::boolean then return '{}'; end if;
        update rpg9.chefes set automatica=(d->>'automatica')::boolean,revisao=revisao+1 where ficha_id=f.id returning * into h;
        insert into rpg9.chefes_historico(ficha_id,revisao,anterior,atual,motivo)
            values(f.id,h.revisao,h.atual,h.atual,case when h.automatica then 'automação ativada' else 'automação desativada' end);
    elsif op in('mudar','corrigir') then
        destino:=(d->>'fase')::int;
        if destino is null or destino not between 1 and jsonb_array_length(h.fases)
            or (op='mudar' and destino<=h.atual) then raise exception 'Escolha uma fase válida. Para retroceder, use Corrigir.'; end if;
        if destino=h.atual then return '{}'; end if;
        if op='corrigir' then update rpg9.chefes set automatica=false where ficha_id=f.id; end if;
        perform rpg9.aplicar_fase(f.id,destino,case op when 'corrigir' then 'correção manual' else 'mudança manual' end,null);
    else raise exception 'Comando de fases inválido.'; end if;
    perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true); return '{}';
end $$;
create function rpg9.painel_chefes(s public.salas,c uuid) returns jsonb
language sql stable set search_path='' as $$
    select coalesce(jsonb_agg(case when s.mestre_id=auth.uid() then
        (to_jsonb(h)-array['sala_id','cena_id','efeito_id'])||jsonb_build_object('nome',f.nome,
            'historico',coalesce((select jsonb_agg(to_jsonb(x)-'ficha_id' order by x.revisao desc)
                from (select * from rpg9.chefes_historico where ficha_id=h.ficha_id order by revisao desc limit 30) x),'[]'))
        else jsonb_build_object('ficha_id',h.ficha_id,'nome',f.nome,'fase',p->>'nome','visual',p->>'visual','cor',p->>'cor') end
        order by f.nome),'[]')
    from rpg9.chefes h join rpg9.fichas f on f.id=h.ficha_id cross join lateral(select h.fases->(h.atual-1) p) v
    where h.sala_id=s.id and (h.cena_id=c or s.mestre_id=auth.uid()) and rpg9.ficha_na_cena(s.id,f.id)
      and (s.mestre_id=auth.uid() or ((p->>'publica')::boolean and rpg9.ficha_publica(s.id,f.id)))
$$;
revoke execute on function rpg9.cartas_fases(jsonb,int),rpg9.carta_bloqueada_fase(uuid,uuid,uuid),
    rpg9.validar_fases(rpg9.fichas,jsonb,jsonb),rpg9.chefe_no_contexto(uuid,uuid,uuid),
    rpg9.aplicar_fase(uuid,int,text,text,boolean),rpg9.avaliar_fase(uuid,uuid,jsonb,jsonb,text,text),
    rpg9.gatilho_chefe_reserva(),rpg9.gatilho_chefe_evento(),rpg9.operar_chefe(public.salas,uuid,jsonb),
    rpg9.painel_chefes(public.salas,uuid) from public,anon,authenticated;

-- Alterações pontuais na versão real da Etapa 30. A Mão e inventário
-- permanecem, o mesmo motor de uso e prévia aplica a indisponibilidade.
create function pg_temp.integrar31(alvo regprocedure,de text,para text) returns void
language plpgsql as $$
declare fonte text:=pg_get_functiondef(alvo);
begin
    if strpos(fonte,de)=0 then raise exception 'Integração da fase divergente em %',alvo; end if;
    execute replace(fonte,de,para);
end $$;
select pg_temp.integrar31('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)',
    $a$p_pedido in ('rpg9_invocacao'$a$,$b$p_pedido in ('rpg9_chefe','rpg9_invocacao'$b$);
select pg_temp.integrar31('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)',
    $a$when 'rpg9_invocacao' then$a$,$b$when 'rpg9_chefe' then resultado:=rpg9.operar_chefe(s,p_cena,p_dados);
      when 'rpg9_invocacao' then$b$);
select pg_temp.integrar31('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)',
    $a$'invocacoes',rpg9.painel_invocacoes$a$,$b$'chefes',rpg9.painel_chefes(s,p_cena),'invocacoes',rpg9.painel_invocacoes$b$);
select pg_temp.integrar31('rpg9.cartas_da_ficha(uuid,uuid,boolean)',
    'and (p_mestre or rpg9.ficha_tem_carta(p_sala,p_ficha,c.id))',
    'and not rpg9.carta_bloqueada_fase(p_sala,p_ficha,c.id) and (p_mestre or rpg9.ficha_tem_carta(p_sala,p_ficha,c.id))');
select pg_temp.integrar31('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean,uuid,uuid,uuid[],jsonb)',
    'and (v_mestre or rpg9.ficha_tem_carta(p_sala.id, v_ficha.id, c.id))',
    'and not rpg9.carta_bloqueada_fase(p_sala.id,v_ficha.id,c.id) and (v_mestre or rpg9.ficha_tem_carta(p_sala.id, v_ficha.id, c.id))');
select pg_temp.integrar31('rpg9.disparar_gatilhos(uuid,text,text,uuid,uuid,uuid,integer,integer)',
    'and (not exists(select from rpg9.bloqueios_cartas',
    'and not rpg9.carta_bloqueada_fase(sala,portador,c.id) and (not exists(select from rpg9.bloqueios_cartas');
select pg_temp.integrar31('rpg9.disparar_gatilhos(uuid,text,text,uuid,uuid,uuid,integer,integer)',
    '    return avisos;',
    $b$    if evento in ('acertar','errar','receber_dano','defender','avancar_turno') then
        perform rpg9.avaliar_fase(sala,portador,null,null,evento,'gatilho/'||evento||'/'||origem);
    end if;
    return avisos;$b$);
