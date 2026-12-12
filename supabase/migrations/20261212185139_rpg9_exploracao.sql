-- Etapa 24. O grupo ocupa um ambiente por cena. Só o mestre recebe o grafo.
create table rpg9.ambientes (
    cena_id uuid references rpg9.cenas on delete cascade,
    id uuid default gen_random_uuid(),
    nome text not null check (length(nome) between 1 and 90),
    descricao text not null default '' check (length(descricao)<=3000),
    fundo text not null default 'nenhum' check (fundo in ('nenhum','arco','galeria','cripta')),
    primary key(cena_id,id)
);
create table rpg9.exploracoes (
    cena_id uuid primary key references rpg9.cenas on delete cascade,
    entrada uuid,
    atual uuid,
    revisao bigint not null default 0,
    foreign key(cena_id,entrada) references rpg9.ambientes,
    foreign key(cena_id,atual) references rpg9.ambientes
);
create table rpg9.saidas (
    cena_id uuid,
    id uuid default gen_random_uuid(),
    origem uuid not null,
    destino uuid not null check (destino<>origem),
    nome text not null check (length(nome) between 1 and 90),
    visivel boolean not null default false,
    primary key(cena_id,id),
    foreign key(cena_id,origem) references rpg9.ambientes on delete cascade,
    foreign key(cena_id,destino) references rpg9.ambientes on delete cascade
);
create table rpg9.inspecoes (
    cena_id uuid,
    id uuid default gen_random_uuid(),
    ambiente uuid not null,
    nome text not null check (length(nome) between 1 and 90),
    descricao text not null check (length(descricao) between 1 and 1500),
    x int not null check (x between 5 and 95),
    y int not null check (y between 5 and 95),
    objeto_id uuid unique references rpg9.objetos_cena on delete set null,
    primary key(cena_id,id),
    foreign key(cena_id,ambiente) references rpg9.ambientes on delete cascade
);
alter table rpg9.ambientes enable row level security;
alter table rpg9.exploracoes enable row level security;
alter table rpg9.saidas enable row level security;
alter table rpg9.inspecoes enable row level security;
revoke all on rpg9.ambientes,rpg9.exploracoes,rpg9.saidas,rpg9.inspecoes from public,anon,authenticated;

alter table rpg9.ambientacoes drop constraint ambientacoes_modo_check,
    add constraint ambientacoes_modo_check check (modo in ('mapa','ilustracao','exploracao'));
alter table rpg9.ambientacao_arquivos drop constraint ambientacao_arquivos_slot_check,
    add constraint ambientacao_arquivos_slot_check check (slot in ('ilustracao','audio')
        or slot ~ '^retrato-[1-6]$' or slot ~ '^vista-[0-9a-f-]{36}$');

-- Uma imagem de ambiente nunca faz parte da galeria da cena.
create function rpg9.midia_em_exibicao(c uuid, chave text)
returns boolean language sql stable set search_path='' as $$
    select exists(select from rpg9.ambientacoes a left join rpg9.exploracoes e using(cena_id)
        where a.cena_id=c and (
          (a.modo='ilustracao' and chave not like 'vista-%') or
          (a.modo='exploracao' and (chave='vista-'||e.atual or chave='audio' or chave like 'retrato-%'))
        ))
$$;

create function rpg9.objeto_em_exibicao(c uuid, objeto uuid)
returns boolean language sql stable set search_path='' as $$
    select not exists(select from rpg9.inspecoes i left join rpg9.exploracoes e using(cena_id)
        where i.objeto_id=objeto and (i.cena_id is distinct from c or i.ambiente is distinct from e.atual))
$$;

create function rpg9.projetar_exploracao(c uuid, mestre boolean)
returns jsonb language sql stable set search_path='' as $$
    select jsonb_build_object('revisao',coalesce(e.revisao,0),'atual',e.atual,
        'ambientes',coalesce((select jsonb_agg((to_jsonb(a)-'cena_id') ||
            case when mestre and m.id is not null then jsonb_build_object('imagem',
                jsonb_build_object('id',m.id,'visivel',m.visivel)) else '{}' end order by a.nome,a.id)
            from rpg9.ambientes a left join rpg9.ambientacao_arquivos m
              on m.cena_id=c and m.slot='vista-'||a.id and m.estado='ativa'
            where a.cena_id=c and (mestre or a.id=e.atual)),'[]'),
        'saidas',coalesce((select jsonb_agg(case when mestre then to_jsonb(s)-'cena_id'
            else jsonb_build_object('id',s.id,'nome',s.nome) end order by s.nome,s.id)
            from rpg9.saidas s where s.cena_id=c and (mestre or (s.origem=e.atual and s.visivel))),'[]'),
        'pontos',coalesce((select jsonb_agg(to_jsonb(i)-'cena_id' order by i.nome,i.id)
            from rpg9.inspecoes i where i.cena_id=c and (mestre or i.ambiente=e.atual)),'[]'))
        || case when mestre then jsonb_build_object('entrada',e.entrada) else '{}' end
    from (values(c)) v(id) left join rpg9.exploracoes e on e.cena_id=v.id
    where mestre or exists(select from rpg9.ambientacoes where cena_id=c and modo='exploracao')
$$;

-- pedido_na_cena bloqueia a sala antes de validar o elenco e a sessão.
create function rpg9.explorar(s public.salas,c uuid,d jsonb)
returns jsonb language plpgsql set search_path='' as $$
declare
    e rpg9.exploracoes;
    mestre boolean:=s.mestre_id=auth.uid();
    acao text:=d->>'acao';
    alvo uuid:=(d->>'id')::uuid;
    nome_ text:=trim(d->>'nome');
    destino_ uuid;
    objeto uuid:=(d->>'objeto_id')::uuid;
    ativo boolean;
begin
    if c is null or not exists(select from rpg9.cenas where id=c and sala_id=s.id and estado<>'encerrada'
        and sessao_id is not distinct from rpg9.sessao_ativa(s.id)) then
        raise exception 'Escolha uma cena da sessão atual.';
    end if;
    if not mestre and acao not in ('entrar','seguir') then
        raise insufficient_privilege using message='Somente o mestre configura a exploração.';
    end if;
    insert into rpg9.exploracoes(cena_id) values(c) on conflict do nothing;
    select * into strict e from rpg9.exploracoes where cena_id=c for update;
    if e.revisao is distinct from (d->>'revisao')::bigint then
        raise exception 'A exploração mudou. Confira a posição do grupo.';
    end if;
    ativo:=exists(select from rpg9.ambientacoes where cena_id=c and modo='exploracao');
    case acao
    when 'ambiente' then
        insert into rpg9.ambientes(cena_id,id,nome,descricao,fundo)
        values(c,alvo,nome_,trim(d->>'descricao'),coalesce(d->>'fundo','nenhum'))
        on conflict(cena_id,id) do update set nome=excluded.nome,descricao=excluded.descricao,fundo=excluded.fundo;
        e.entrada:=coalesce(e.entrada,alvo);
    when 'entrada' then
        if alvo is null then raise exception 'Escolha a entrada.'; end if;
        e.entrada:=alvo;
    when 'saida' then
        insert into rpg9.saidas(cena_id,id,origem,destino,nome,visivel)
        values(c,alvo,(d->>'de')::uuid,(d->>'para')::uuid,nome_,coalesce((d->>'visivel')::boolean,false))
        on conflict(cena_id,id) do update set origem=excluded.origem,destino=excluded.destino,
            nome=excluded.nome,visivel=excluded.visivel;
    when 'revelar' then
        update rpg9.saidas set visivel=(d->>'visivel')::boolean where cena_id=c and id=alvo;
        if not found then raise exception 'Saída indisponível.'; end if;
    when 'ponto' then
        if objeto is not null and not exists(select from rpg9.objetos_cena
            where sala_id=s.id and cena_id=c and id=objeto) then raise exception 'Escolha um objeto desta cena.'; end if;
        insert into rpg9.inspecoes(cena_id,id,ambiente,nome,descricao,x,y,objeto_id)
        values(c,alvo,(d->>'ambiente')::uuid,nome_,trim(d->>'descricao'),(d->>'x')::int,(d->>'y')::int,objeto)
        on conflict(cena_id,id) do update set ambiente=excluded.ambiente,nome=excluded.nome,
            descricao=excluded.descricao,x=excluded.x,y=excluded.y,objeto_id=excluded.objeto_id;
    when 'remover_ponto' then
        delete from rpg9.inspecoes where cena_id=c and id=alvo;
    when 'remover_saida' then
        delete from rpg9.saidas where cena_id=c and id=alvo;
    when 'ativar' then
        if e.entrada is null then raise exception 'Prepare o ambiente de entrada.'; end if;
        insert into rpg9.ambientacoes(cena_id,modo) values(c,'exploracao')
            on conflict(cena_id) do update set modo=excluded.modo;
    when 'entrar','seguir','redirecionar' then
        if not ativo or not (d?'origem') or e.atual is distinct from (d->>'origem')::uuid then
            raise exception 'A posição do grupo mudou.';
        end if;
        if acao='redirecionar' then
            destino_:=alvo;
        elsif acao='entrar' and e.atual is null then
            destino_:=e.entrada;
        elsif acao='seguir' then
            select destino into destino_ from rpg9.saidas
                where cena_id=c and id=alvo and origem=e.atual and visivel;
        end if;
        if destino_ is null then raise exception 'Caminho indisponível.'; end if;
        e.atual:=destino_;
    else raise exception 'Comando de exploração desconhecido.';
    end case;
    update rpg9.exploracoes set entrada=e.entrada,atual=e.atual,revisao=revisao+1 where cena_id=c;
    perform rpg9.notificar_cena(s.id);
    return jsonb_build_object('revisao',e.revisao+1);
end $$;

revoke all on function rpg9.explorar(public.salas,uuid,jsonb),rpg9.projetar_exploracao(uuid,boolean),
    rpg9.midia_em_exibicao(uuid,text),rpg9.objeto_em_exibicao(uuid,uuid) from public,anon,authenticated;

-- Integrações pontuais com as definições vigentes. Abortar se a função divergir.
do $migration$
declare
    ajuste record;
    definicao text;
begin
    for ajuste in select * from (values
        ('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure,
            $old$'rpg9_alterar_cena','rpg9_ambientar'$old$,
            $new$'rpg9_alterar_cena','rpg9_ambientar','rpg9_explorar'$new$),
        ('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure,
            $old$when 'rpg9_ambientar' then$old$,
            $new$when 'rpg9_explorar' then resultado := rpg9.explorar(s,p_cena,p_dados);
      when 'rpg9_ambientar' then$new$),
        ('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure,
            $old$'dialogos', rpg9.projetar_dialogos$old$,
            $new$'exploracao', rpg9.projetar_exploracao(p_cena,s.mestre_id=auth.uid()),
                  'dialogos', rpg9.projetar_dialogos$new$),
        ('rpg9.alterar_ambientacao(uuid,uuid,jsonb)'::regprocedure,
            $old$when 'modo' then$old$,
            $new$when 'modo' then
            update rpg9.exploracoes set revisao=revisao+1 where cena_id=p_cena;$new$),
        ('rpg9.projetar_ambientacao(uuid,boolean)'::regprocedure,
            $old$(p_mestre or (a.modo = 'ilustracao' and m.visivel))$old$,
            $new$((p_mestre and m.slot not like 'vista-%') or
                ((p_mestre or m.visivel) and rpg9.midia_em_exibicao(p_cena,m.slot)))$new$),
        ('public.rpg9_arquivo_ambientacao(uuid,uuid,uuid,text,text,uuid,text)'::regprocedure,
            $old$visivel and exists (
                select 1 from rpg9.ambientacoes where cena_id = p_cena and modo = 'ilustracao'
            )$old$,
            $new$visivel and rpg9.midia_em_exibicao(p_cena,slot)$new$),
        ('public.rpg9_arquivo_ambientacao(uuid,uuid,uuid,text,text,uuid,text)'::regprocedure,
            $old$and p_slot !~ '^retrato-[1-6]$')$old$,
            $new$and p_slot !~ '^retrato-[1-6]$'
        and not exists(select from rpg9.ambientes where cena_id=p_cena and p_slot='vista-'||id))$new$),
        ('rpg9.objetos_do_tabuleiro(public.salas)'::regprocedure,
            $old$where o.sala_id=s.id$old$,
            $new$where o.sala_id=s.id
        and (s.mestre_id=auth.uid() or rpg9.objeto_em_exibicao(o.cena_id,o.id))$new$),
        ('rpg9.interagir_objeto(public.salas,text,jsonb)'::regprocedure,
            $old$if not found or o.revisao$old$,
            $new$if not found or not rpg9.objeto_em_exibicao(o.cena_id,o.id) or o.revisao$new$),
        ('rpg9.consultar_mapa_mundi(uuid,uuid,boolean)'::regprocedure,
            $old$'localidades',locais,$old$,
            $new$'localidades',locais,
        'exploracao_id',(select c.id from rpg9.localidades l
            join rpg9.cenas c on c.sala_id=l.sala_id and c.id=l.cena_id
            join rpg9.ambientacoes a on a.cena_id=c.id and a.modo='exploracao'
            where l.sala_id=sala and l.id=pos.local_id and c.estado<>'encerrada'
              and c.sessao_id is not distinct from rpg9.sessao_ativa(sala)
              and (mestre or (l.visivel and c.estado='aberta' and exists(
                select from rpg9.elenco e join rpg9.fichas f on f.id=e.ficha_id
                where e.cena_id=c.id and e.participa and f.dono_id=auth.uid())))),$new$)
    ) a(funcao,antes,depois) loop
        definicao:=pg_get_functiondef(ajuste.funcao);
        if length(definicao)-length(replace(definicao,ajuste.antes,''))<>length(ajuste.antes) then
            raise exception 'Integração de exploração inesperada: %',ajuste.funcao;
        end if;
        execute replace(definicao,ajuste.antes,ajuste.depois);
    end loop;
end $migration$;
