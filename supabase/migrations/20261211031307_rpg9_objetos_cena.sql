-- Um objeto pertence ao tabuleiro de uma cena ou ao tabuleiro geral da sessão.
create table rpg9.objetos_cena (
    id uuid primary key,
    sala_id uuid not null references public.salas(id) on delete cascade,
    cena_id uuid references rpg9.cenas(id) on delete cascade,
    sessao_id uuid references rpg9.sessoes(id) on delete cascade,
    nome text not null check (length(trim(nome)) between 1 and 80),
    tipo text not null check (tipo in ('porta','bau','armadilha')),
    x integer not null check (x between 0 and 10000),
    y integer not null check (y between 0 and 10000),
    raio integer not null check (raio between 0 and 10000),
    solucoes jsonb not null,
    sucesso jsonb not null,
    falha jsonb not null,
    itens jsonb not null,
    revisao integer not null default 1,
    resolvido boolean not null default false,
    ultimo_resultado text,
    teste_id uuid unique references rpg9.testes_direcionados(id) on delete set null,
    tentativa jsonb
);
create index objetos_cena_contexto on rpg9.objetos_cena(sala_id,cena_id,sessao_id);
alter table rpg9.objetos_cena enable row level security;
revoke all on rpg9.objetos_cena from public,anon,authenticated;

create function rpg9.objetos_do_tabuleiro(s public.salas) returns jsonb language sql stable set search_path='' as $$
    select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'nome',o.nome,'tipo',o.tipo,'x',o.x,'y',o.y,
        'raio',o.raio,'revisao',o.revisao,'resolvido',o.resolvido,'pendente',o.teste_id is not null,
        'ultimo_resultado',o.ultimo_resultado,'solucoes',o.solucoes) ||
        case when s.mestre_id=auth.uid() then jsonb_build_object('sucesso',o.sucesso,'falha',o.falha,'itens',o.itens)
            else '{}'::jsonb end order by o.nome,o.id),'[]')
    from rpg9.objetos_cena o where o.sala_id=s.id and o.cena_id is not distinct from rpg9.cena_atual()
        and (o.cena_id is not null or o.sessao_id is not distinct from rpg9.sessao_ativa(s.id))
$$;

create function rpg9.validar_solucao_objeto(sala uuid, regra jsonb) returns void language plpgsql set search_path='' as $$
begin
    if jsonb_typeof(regra) is distinct from 'object' or regra-array['nome','carta_id','atributo','nd']<>'{}'
        or coalesce(length(trim(regra->>'nome')),0) not between 1 and 80 then
        raise exception 'Informe o nome e os requisitos da solução.';
    end if;
    if regra->>'carta_id' is not null and not exists(select from rpg9.cartas c
        where c.sala_id=sala and c.id=(regra->>'carta_id')::uuid and not c.basica and c.estrutural is null) then
        raise exception 'Escolha uma carta de inventário desta mesa.';
    end if;
    if regra->>'atributo' is not null or regra->>'nd' is not null then
        perform rpg9.validar_teste_direcionado(regra||jsonb_build_object('titulo',regra->>'nome'));
    end if;
end $$;

create function rpg9.salvar_objeto(s public.salas,d jsonb) returns uuid language plpgsql set search_path='' as $$
declare
    ident uuid:=(d->>'id')::uuid;
    regra jsonb;
    desfecho jsonb;
begin
    if s.mestre_id is distinct from auth.uid() then raise exception 'Somente o mestre configura objetos.'; end if;
    if jsonb_typeof(d->'solucoes') is distinct from 'array' or jsonb_array_length(d->'solucoes') not between 1 and 12 then
        raise exception 'Informe de 1 a 12 soluções.';
    end if;
    for regra in select value from jsonb_array_elements(d->'solucoes') loop
        perform rpg9.validar_solucao_objeto(s.id,regra);
    end loop;
    foreach desfecho in array array[d->'sucesso',d->'falha'] loop
        if jsonb_typeof(desfecho) is distinct from 'object' or desfecho-array['narrativa','ajustes','duracao']<>'{}' then
            raise exception 'Confira as consequências de sucesso e falha.';
        end if;
        perform rpg9.validar_teste_direcionado(desfecho||'{"titulo":"Objeto","nd":1,"atributo":"A"}');
    end loop;
    perform rpg9.validar_lista_recompensas(s.id,d->'itens');
    if d->>'revisao' is null then
        insert into rpg9.objetos_cena(id,sala_id,cena_id,sessao_id,nome,tipo,x,y,raio,solucoes,sucesso,falha,itens)
        values(ident,s.id,rpg9.cena_atual(),rpg9.sessao_ativa(s.id),trim(d->>'nome'),d->>'tipo',
            (d->>'x')::int,(d->>'y')::int,(d->>'raio')::int,d->'solucoes',d->'sucesso',d->'falha',d->'itens');
    else
        update rpg9.objetos_cena set nome=trim(d->>'nome'),tipo=d->>'tipo',x=(d->>'x')::int,y=(d->>'y')::int,
            raio=(d->>'raio')::int,solucoes=d->'solucoes',sucesso=d->'sucesso',falha=d->'falha',itens=d->'itens',revisao=revisao+1
        where id=ident and sala_id=s.id and cena_id is not distinct from rpg9.cena_atual()
            and sessao_id is not distinct from rpg9.sessao_ativa(s.id) and revisao=(d->>'revisao')::int
            and not resolvido and teste_id is null;
        if not found then raise exception 'O objeto mudou ou tem um teste pendente. Reabra a cena.'; end if;
    end if;
    perform rpg9.notificar_cena(s.id);
    return ident;
end $$;

create function rpg9.conferir_interacao(s public.salas,o rpg9.objetos_cena,f rpg9.fichas,regra jsonb)
returns void language plpgsql set search_path='' as $$
begin
    if f.id is null or f.sala_id<>s.id or f.tipo not in ('npc','jogador') or not rpg9.ficha_na_cena(s.id,f.id)
        or (f.tipo='jogador' and (not f.formacao_confirmada or not exists(
            select from public.participantes p where p.sala_id=s.id and p.usuario_id=f.dono_id)))
        or (s.mestre_id<>auth.uid() and (f.dono_id is distinct from auth.uid() or not rpg9.participa_cena(s.id,auth.uid()))) then
        raise exception 'Escolha um personagem autorizado que participe da cena.';
    end if;
    if coalesce((rpg9.condicao(s.id,f.id)->>'fora')::boolean,false) then raise exception 'Personagem fora de jogo.'; end if;
    if o.raio>0 and not exists(select from rpg9.pinos_contexto(s.id) p where p.ficha_id=f.id and p.visivel
        and (p.x-o.x)^2+(p.y-o.y)^2<=o.raio^2) then raise exception 'Aproxime o pino do personagem deste objeto.'; end if;
    if regra->>'carta_id' is not null and not exists(select from rpg9.vinculos v where v.sala_id=s.id and v.ficha_id=f.id
        and v.carta_id=(regra->>'carta_id')::uuid and v.quantidade>0 and not v.descartada
        and rpg9.ficha_tem_carta(s.id,f.id,v.carta_id)) then raise exception 'Falta a carta ou o item exigido por esta solução.'; end if;
end $$;

create function rpg9.finalizar_objeto(o rpg9.objetos_cena, f rpg9.fichas, regra jsonb, passou boolean)
returns void language plpgsql set search_path='' as $$
declare
    consequencia jsonb:=case when passou then o.sucesso else o.falha end;
    minutos int:=coalesce((regra->>'minutos')::int,0);
    relato text:=format('%s · %s · %s · %s',o.nome,f.nome,regra->>'nome',case when passou then 'Sucesso' else 'Falha' end);
begin
    if minutos>0 then
        perform rpg9.avancar_relogio(o.sala_id,jsonb_build_object('unidade','minutos','quantidade',minutos,
            'minuto',(select minuto_narrativo from rpg9.mesas where sala_id=o.sala_id)));
    end if;
    if coalesce(consequencia->'ajustes','{}')<>'{}' then
        perform rpg9.controlar_efeito(o.sala_id,'efeito',jsonb_build_object('id',gen_random_uuid(),
            'titulo',left(o.nome,63)||case when passou then ' · Sucesso' else ' · Falha' end,'texto',consequencia->>'narrativa',
            'alvos',jsonb_build_array(f.id),'ajustes',consequencia->'ajustes','duracao',consequencia->'duracao','publico',true));
    end if;
    if passou and o.itens<>'[]' then
        perform rpg9.entregar_recompensa(o.sala_id,'entregar_recompensa',jsonb_build_object('destino',f.id,
            'revisao',(select revisao from rpg9.fichas where id=f.id),'itens',o.itens));
    end if;
    relato:=concat_ws(' · ',relato,nullif(consequencia->>'narrativa',''),
        case when minutos>0 then minutos||' min' end);
    update rpg9.objetos_cena set resolvido=passou,ultimo_resultado=relato,revisao=revisao+1,teste_id=null,tentativa=null where id=o.id;
    perform rpg9.publicar_dado(o.sala_id,relato);
    perform rpg9.notificar_cena(o.sala_id);
end $$;

create function rpg9.interagir_objeto(s public.salas,acao text,d jsonb) returns uuid language plpgsql set search_path='' as $$
declare
    o rpg9.objetos_cena; f rpg9.fichas;
    regra jsonb; indice int; lote_novo uuid:=gen_random_uuid(); teste uuid;
begin
    if (d->>'cena_id')::uuid is distinct from rpg9.cena_atual() or (d->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(s.id)
        or (rpg9.cena_atual() is not null and not exists(select from rpg9.cenas c where c.id=rpg9.cena_atual() and c.sala_id=s.id
            and c.sessao_id is not distinct from rpg9.sessao_ativa(s.id) and (c.estado='aberta' or (acao='salvar_objeto' and c.estado='preparada'))))
        then raise exception 'Reabra a cena da sessão atual.'; end if;
    if acao='salvar_objeto' then return rpg9.salvar_objeto(s,d); end if;
    select * into o from rpg9.objetos_cena where sala_id=s.id and id=(d->>'id')::uuid
        and cena_id is not distinct from rpg9.cena_atual() and sessao_id is not distinct from rpg9.sessao_ativa(s.id) for update;
    if not found or o.revisao is distinct from (d->>'revisao')::int or o.resolvido or o.teste_id is not null then
        raise exception 'O objeto mudou, já foi resolvido ou aguarda um teste. Reabra a cena.';
    end if;
    select * into f from rpg9.fichas where sala_id=s.id and id=(d->>'ficha_id')::uuid;
    if acao='improvisar_objeto' then
        if s.mestre_id is distinct from auth.uid() then raise exception 'Somente o mestre arbitra uma tentativa.'; end if;
        regra:=d->'improviso';
        perform rpg9.validar_solucao_objeto(s.id,regra);
        if regra->>'carta_id' is not null or coalesce(d->>'minutos','0') !~ '^[0-9]{1,4}$'
            or coalesce(d->>'desfecho','') not in ('teste','sucesso','falha')
            or ((d->>'desfecho'='teste')<>(regra->>'atributo' is not null)) then raise exception 'Confira o teste, o tempo e o desfecho arbitrados.'; end if;
        regra:=regra||jsonb_build_object('minutos',coalesce((d->>'minutos')::int,0));
    else
        indice:=(d->>'solucao')::int;
        if indice is null or indice not between 0 and jsonb_array_length(o.solucoes)-1 then raise exception 'Escolha uma solução do objeto.'; end if;
        regra:=o.solucoes->indice;
    end if;
    perform rpg9.conferir_interacao(s,o,f,regra);
    if regra->>'atributo' is null then
        perform rpg9.finalizar_objeto(o,f,regra,acao<>'improvisar_objeto' or d->>'desfecho'='sucesso');
    else
        perform rpg9.liberar_teste_direcionado(s.id,jsonb_build_object('lote',lote_novo,'fichas',jsonb_build_array(f.id),
            'teste',jsonb_build_object('titulo',o.nome||' · '||(regra->>'nome'),'atributo',regra->>'atributo',
                'nd',regra->'nd','instrucao',case when regra?'minutos' then 'Tempo da tentativa: '||(regra->>'minutos')||' min.' else '' end)));
        select id into strict teste from rpg9.testes_direcionados where sala_id=s.id and lote=lote_novo;
        update rpg9.objetos_cena set teste_id=teste,tentativa=regra,revisao=revisao+1 where id=o.id;
        perform rpg9.notificar_cena(s.id);
    end if;
    return o.id;
end $$;

-- O mesmo botão do chat continua resolvendo testes comuns, de resistência e de cenário.
create function rpg9.resolver_teste_objeto(s public.salas,acao text,d jsonb) returns jsonb language plpgsql set search_path='' as $$
declare
    o rpg9.objetos_cena; t rpg9.testes_direcionados; f rpg9.fichas; evento jsonb;
begin
    select * into o from rpg9.objetos_cena where sala_id=s.id and teste_id=(d->>'id')::uuid for update;
    if not found then return rpg9.resolver_teste_direcionado(s,acao,d); end if;
    if o.cena_id is distinct from rpg9.cena_atual() or o.sessao_id is distinct from rpg9.sessao_ativa(s.id) then
        raise exception 'Abra a cena do objeto.';
    end if;
    select * into strict t from rpg9.testes_direcionados where id=o.teste_id;
    select * into f from rpg9.fichas where id=t.ficha_id and sala_id=s.id;
    if acao='rolar_teste_direcionado' then perform rpg9.conferir_interacao(s,o,f,o.tentativa); end if;
    evento:=rpg9.resolver_teste_direcionado(s,acao,d);
    if acao='cancelar_teste_direcionado' then
        update rpg9.objetos_cena set teste_id=null,tentativa=null,revisao=revisao+1 where id=o.id;
        perform rpg9.notificar_cena(s.id);
    else
        select * into strict t from rpg9.testes_direcionados where id=o.teste_id;
        perform rpg9.finalizar_objeto(o,f,o.tentativa,(t.resultado->>'sucesso')::boolean);
    end if;
    return evento;
end $$;

revoke all on function rpg9.objetos_do_tabuleiro(public.salas),rpg9.validar_solucao_objeto(uuid,jsonb),
    rpg9.salvar_objeto(public.salas,jsonb),rpg9.conferir_interacao(public.salas,rpg9.objetos_cena,rpg9.fichas,jsonb),
    rpg9.finalizar_objeto(rpg9.objetos_cena,rpg9.fichas,jsonb,boolean),rpg9.interagir_objeto(public.salas,text,jsonb),
    rpg9.resolver_teste_objeto(public.salas,text,jsonb) from public,anon,authenticated;

do $$
declare
    mudanca record; def text;
begin
    for mudanca in select * from (values
        ('rpg9.estado_cena(uuid)'::regprocedure,'''pinos'', coalesce', $a$'objetos',case when v_sala.modo='rpg9' then rpg9.objetos_do_tabuleiro(v_sala) end,
        'pinos', coalesce$a$),
        ('rpg9.operar(uuid,text,jsonb)'::regprocedure,'    case p_acao', $a$    case p_acao
        when 'salvar_objeto','interagir_objeto','improvisar_objeto' then v_id:=rpg9.interagir_objeto(v_sala,p_acao,p_dados);$a$),
        ('rpg9.operar(uuid,text,jsonb)'::regprocedure,'v_evento := rpg9.resolver_teste_direcionado(v_sala,p_acao,p_dados)',
            'v_evento := rpg9.resolver_teste_objeto(v_sala,p_acao,p_dados)')
    ) t(proc,antes,depois) loop
        def:=pg_get_functiondef(mudanca.proc);
        if (length(def)-length(replace(def,mudanca.antes,'')))<>length(mudanca.antes) then raise exception 'Integração inesperada: %',mudanca.proc; end if;
        execute replace(def,mudanca.antes,mudanca.depois);
    end loop;
end $$;
