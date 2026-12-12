-- Etapa 25. Configuração, avaliações e concessões ficam fora das projeções legadas.
create table rpg9.segredos (
    cena_id uuid references rpg9.cenas on delete cascade,
    id uuid,
    tipo text not null check (tipo in ('saida','ponto','objeto','informacao')),
    saida_id uuid,
    ponto_id uuid,
    objeto_id uuid references rpg9.objetos_cena on delete cascade,
    ambiente_id uuid,
    nome text,
    descricao text,
    metodo text not null check (metodo in ('manual','percepcao','conhecimento')),
    publico text not null check (publico in ('individual','grupo')),
    atributo text,
    nd integer,
    carta_id uuid,
    revisao integer not null default 1,
    primary key (cena_id,id),
    foreign key (cena_id,saida_id) references rpg9.saidas on delete cascade,
    foreign key (cena_id,ponto_id) references rpg9.inspecoes on delete cascade,
    foreign key (cena_id,ambiente_id) references rpg9.ambientes on delete cascade,
    check (
        (tipo='saida' and saida_id is not null and id=saida_id and ponto_id is null and objeto_id is null)
        or (tipo='ponto' and ponto_id is not null and id=ponto_id and saida_id is null and objeto_id is null)
        or (tipo='objeto' and objeto_id is not null and id=objeto_id and saida_id is null and ponto_id is null)
        or (tipo='informacao' and saida_id is null and ponto_id is null and objeto_id is null
            and nome is not null and descricao is not null)
    )
);

create table rpg9.descobertas (
    cena_id uuid,
    segredo_id uuid,
    ficha_id uuid references rpg9.fichas on delete cascade,
    criada_em timestamptz not null default now(),
    foreign key (cena_id,segredo_id) references rpg9.segredos on delete cascade,
    unique nulls not distinct (cena_id,segredo_id,ficha_id)
);

create table rpg9.investigacoes (
    cena_id uuid references rpg9.cenas on delete cascade,
    id uuid,
    ficha_id uuid not null references rpg9.fichas on delete cascade,
    segredo_id uuid,
    ambiente_id uuid,
    em_exploracao boolean not null,
    metodo text not null check (metodo in ('percepcao','conhecimento')),
    estado text not null check (estado in ('proposta','teste','resolvida','encerrada')),
    proposta text not null default '',
    atributo text,
    nd integer,
    faces integer,
    resultado jsonb,
    avaliacoes jsonb,
    versao_regra integer,
    criada_em timestamptz not null default clock_timestamp(),
    primary key (cena_id,id),
    foreign key (cena_id,segredo_id) references rpg9.segredos on delete cascade
);
create index investigacoes_contexto on rpg9.investigacoes(cena_id,ficha_id,criada_em desc);
create unique index investigacao_teste_pendente on rpg9.investigacoes(cena_id,ficha_id,segredo_id) where estado='teste';
create unique index investigacao_proposta_pendente on rpg9.investigacoes(cena_id,ficha_id) where estado='proposta';

create table rpg9.avaliacoes_segredo (
    cena_id uuid,
    segredo_id uuid,
    revisao integer,
    ficha_id uuid references rpg9.fichas on delete cascade,
    primary key (cena_id,segredo_id,revisao,ficha_id),
    foreign key (cena_id,segredo_id) references rpg9.segredos on delete cascade
);

alter table rpg9.segredos enable row level security;
alter table rpg9.descobertas enable row level security;
alter table rpg9.investigacoes enable row level security;
alter table rpg9.avaliacoes_segredo enable row level security;
revoke all on rpg9.segredos,rpg9.descobertas,rpg9.investigacoes,rpg9.avaliacoes_segredo
    from public,anon,authenticated;

create function rpg9.ficha_de_investigacao(c uuid,f uuid) returns boolean
language sql stable set search_path='' as $$
    select exists(select from rpg9.cenas ce
        join rpg9.elenco e on e.cena_id=ce.id and e.participa
        join rpg9.fichas p on p.id=e.ficha_id and p.sala_id=ce.sala_id
        where ce.id=c and p.id=f and (p.tipo='npc' or (p.tipo='jogador' and p.formacao_confirmada
            and exists(select from public.participantes m where m.sala_id=ce.sala_id and m.usuario_id=p.dono_id))))
$$;

create function rpg9.controla_investigacao(c uuid,f uuid) returns boolean
language sql stable set search_path='' as $$
    select exists(select from rpg9.fichas p join public.salas s on s.id=p.sala_id
        where p.id=f and rpg9.ficha_de_investigacao(c,f)
          and ((p.tipo='npc' and s.mestre_id=auth.uid()) or (p.tipo='jogador' and p.dono_id=auth.uid())))
$$;

create function rpg9.segredo_visivel(c uuid,k uuid,somente_grupo boolean default false) returns boolean
language sql stable set search_path='' as $$
    select not exists(select from rpg9.segredos where cena_id=c and id=k)
        or exists(select from rpg9.descobertas d where d.cena_id=c and d.segredo_id=k
            and (d.ficha_id is null or (not somente_grupo and rpg9.controla_investigacao(c,d.ficha_id))))
$$;

create function rpg9.objeto_liberado(c uuid,o uuid,somente_grupo boolean) returns boolean
language sql stable set search_path='' as $$
    select rpg9.segredo_visivel(c,o,somente_grupo)
        and not exists(select from rpg9.inspecoes p where p.cena_id=c and p.objeto_id=o
            and not rpg9.segredo_visivel(c,p.id,somente_grupo))
        and (somente_grupo or not exists (
            select from rpg9.segredos k
            where k.cena_id=c and k.objeto_id=o and not rpg9.segredo_visivel(c,o,true)
            and exists(select from rpg9.inspecoes p where p.cena_id=c and p.objeto_id=o
              and not rpg9.segredo_visivel(c,p.id,true))
            and not exists(select from rpg9.descobertas a join rpg9.descobertas b using(cena_id,ficha_id)
                join rpg9.inspecoes p on p.cena_id=b.cena_id and p.id=b.segredo_id
                where a.cena_id=c and a.segredo_id=o and p.objeto_id=o
                    and rpg9.controla_investigacao(c,a.ficha_id))))
$$;

create function rpg9.salvar_segredo(s public.salas,c uuid,k uuid,t text,d jsonb)
returns void language plpgsql set search_path='' as $$
declare
    metodo_ text:=d->>'metodo';
    publico_ text:=d->>'publico';
    carta uuid:=(d->>'carta_id')::uuid;
    hab text:=d->>'atributo';
    alvo_nd int:=(d->>'nd')::int;
    local_ uuid:=(d->>'ambiente_id')::uuid;
    titulo text:=trim(d->>'nome');
    relato text:=trim(d->>'descricao');
begin
    if s.mestre_id is distinct from auth.uid() then raise insufficient_privilege; end if;
    if not exists(select from rpg9.cenas where id=c and sala_id=s.id and estado<>'encerrada'
        and sessao_id is not distinct from rpg9.sessao_ativa(s.id)) then raise exception 'Abra a cena da sessão atual.'; end if;

    if metodo_ is null or metodo_ not in ('manual','percepcao','conhecimento') or publico_ is null
        or publico_ not in ('individual','grupo') or (hab is null)<>(alvo_nd is null)
        or (metodo_='manual' and (hab is not null or carta is not null))
        or (metodo_<>'manual' and hab is null and carta is null) then
        raise exception 'Confira método, público e requisitos da descoberta.';
    end if;
    perform rpg9.validar_solucao_objeto(s.id,jsonb_build_object('nome','Descoberta','carta_id',carta,'atributo',hab,'nd',alvo_nd));
    if t='informacao' then
        if coalesce(length(titulo),0) not between 1 and 90 or coalesce(length(relato),0) not between 1 and 3000 then
            raise exception 'Preencha o título e a informação.';
        end if;
    elsif t='objeto' then
        if not exists(select from rpg9.objetos_cena o where o.id=k and o.cena_id=c and o.sala_id=s.id
            and o.teste_id is null and o.ultimo_resultado is null)
            and not exists(select from rpg9.segredos where cena_id=c and id=k and tipo=t) then
            raise exception 'Configure o segredo antes da primeira interação com o objeto.';
        end if;
    end if;

    insert into rpg9.segredos(cena_id,id,tipo,saida_id,ponto_id,objeto_id,ambiente_id,nome,descricao,metodo,publico,atributo,nd,carta_id)
    values(c,k,t,case when t='saida' then k end,case when t='ponto' then k end,case when t='objeto' then k end,
        case when t='informacao' then local_ end,titulo,relato,metodo_,publico_,hab,alvo_nd,carta)
    on conflict (cena_id,id) do update set
        ambiente_id=excluded.ambiente_id,nome=excluded.nome,descricao=excluded.descricao,
        metodo=excluded.metodo,publico=excluded.publico,atributo=excluded.atributo,nd=excluded.nd,carta_id=excluded.carta_id,
        revisao=rpg9.segredos.revisao+1
    where rpg9.segredos.tipo=excluded.tipo and (rpg9.segredos.ambiente_id,rpg9.segredos.nome,rpg9.segredos.descricao,
        rpg9.segredos.metodo,rpg9.segredos.publico,rpg9.segredos.atributo,rpg9.segredos.nd,rpg9.segredos.carta_id)
        is distinct from (excluded.ambiente_id,excluded.nome,excluded.descricao,excluded.metodo,excluded.publico,
            excluded.atributo,excluded.nd,excluded.carta_id);
end $$;

create function rpg9.posicao_investigacao(c uuid) returns uuid
language sql stable set search_path='' as $$
    select e.atual from rpg9.exploracoes e join rpg9.ambientacoes a using(cena_id)
    where e.cena_id=c and a.modo='exploracao'
$$;

create function rpg9.exploracao_em_uso(c uuid) returns boolean
language sql stable set search_path='' as $$
    select exists(select from rpg9.ambientacoes where cena_id=c and modo='exploracao')
$$;

create function rpg9.pode_investigar(s public.salas,k rpg9.segredos,f uuid) returns boolean
language sql stable set search_path='' as $$
    select case k.tipo
        when 'saida' then exists(select from rpg9.saidas where cena_id=k.cena_id and id=k.saida_id
            and origem=rpg9.posicao_investigacao(k.cena_id))
        when 'ponto' then exists(select from rpg9.inspecoes where cena_id=k.cena_id and id=k.ponto_id
            and ambiente=rpg9.posicao_investigacao(k.cena_id))
        when 'objeto' then exists(select from rpg9.objetos_cena o where o.id=k.objeto_id and o.cena_id=k.cena_id
            and not exists (select from rpg9.inspecoes i where i.cena_id=k.cena_id and i.objeto_id=o.id
                and i.ambiente is distinct from rpg9.posicao_investigacao(k.cena_id))
            and (o.raio=0 or exists(select from rpg9.pinos_contexto(s.id) p where p.ficha_id=f and p.visivel
                and (p.x-o.x)^2+(p.y-o.y)^2<=o.raio^2)))
        when 'informacao' then k.ambiente_id is null or k.ambiente_id=rpg9.posicao_investigacao(k.cena_id)
    end
$$;

create function rpg9.requisito_segredo(s uuid,f uuid,carta uuid) returns boolean
language sql stable set search_path='' as $$
    select carta is null or (rpg9.ficha_tem_carta(s,f,carta) and exists(
        select from rpg9.vinculos v where v.sala_id=s and v.ficha_id=f and v.carta_id=carta
            and v.quantidade>0 and not v.descartada))
$$;

create function rpg9.rolar_investigacao(s uuid,f rpg9.fichas,hab text,faces int,dado_ int) returns jsonb
language plpgsql set search_path='' as $$
declare
    valor int:=coalesce((f.atuais->>hab)::int,(f.atributos->>hab)::int);
    forcas int;
    efeito record;
begin
    perform rpg9.conferir_condicao(s,f.id,'teste');
    if valor is null then raise exception 'Preencha o atributo % antes de investigar.',hab; end if;
    forcas:=rpg9.redutor(s,f.id);
    select * into efeito from rpg9.ajuste_por_efeitos(s,f.id,hab);
    return jsonb_build_object('dado',dado_,'faces',faces,'atributo',hab,'valor',valor,
        'ajuste',efeito.delta,'redutor',forcas,'total',dado_::bigint+valor+efeito.delta+forcas);
end $$;

create function rpg9.conceder_descoberta(c uuid,k uuid,f uuid) returns boolean
language plpgsql set search_path='' as $$
begin
    insert into rpg9.descobertas(cena_id,segredo_id,ficha_id) values(c,k,f) on conflict do nothing;
    return found;
end $$;

create function rpg9.projetar_segredos(s public.salas,c uuid,incluir_elementos boolean) returns jsonb
language sql stable set search_path='' as $$
    select jsonb_build_object(
        'origem',rpg9.posicao_investigacao(c),'em_exploracao',rpg9.exploracao_em_uso(c),
        'elementos',case when incluir_elementos then coalesce((
            select jsonb_agg(case when s.mestre_id=auth.uid() then
                (to_jsonb(k)-'cena_id') || jsonb_build_object(
                    'nome',coalesce(k.nome,a.nome,p.nome,o.nome),
                    'ambiente_id',coalesce(k.ambiente_id,a.origem,p.ambiente,i.ambiente),
                    'grupo',rpg9.segredo_visivel(c,k.id,true),
                    'fichas',coalesce((select jsonb_agg(d.ficha_id order by d.ficha_id) from rpg9.descobertas d
                        where d.cena_id=c and d.segredo_id=k.id and d.ficha_id is not null),'[]'))
            else jsonb_build_object('id',k.id,'tipo',k.tipo,'nome',k.nome,'descricao',k.descricao,
                'grupo',rpg9.segredo_visivel(c,k.id,true),
                'fichas',coalesce((select jsonb_agg(d.ficha_id order by d.ficha_id) from rpg9.descobertas d
                    where d.cena_id=c and d.segredo_id=k.id and rpg9.controla_investigacao(c,d.ficha_id)),'[]'))
            end order by coalesce(k.nome,a.nome,p.nome,o.nome),k.id)
            from rpg9.segredos k
            left join rpg9.saidas a on a.cena_id=c and a.id=k.saida_id
            left join rpg9.inspecoes p on p.cena_id=c and p.id=k.ponto_id
            left join rpg9.objetos_cena o on o.cena_id=c and o.id=k.objeto_id
            left join rpg9.inspecoes i on i.cena_id=c and i.objeto_id=o.id
            where k.cena_id=c and (s.mestre_id=auth.uid() or (k.tipo='informacao'
                and rpg9.segredo_visivel(c,k.id,false)
                and (k.ambiente_id is null or k.ambiente_id=rpg9.posicao_investigacao(c))))),'[]') end,
        'investigacoes',coalesce((
            select jsonb_agg(v.dados order by v.criada_em desc,v.id) from (
                select h.id,h.criada_em,
                    jsonb_build_object('id',h.id,'ficha_id',h.ficha_id,'personagem',f.nome,'estado',h.estado,
                        'metodo',h.metodo,'proposta',h.proposta,'atributo',h.atributo,'faces',h.faces,'resultado',h.resultado,
                        'pode_rolar',rpg9.controla_investigacao(c,h.ficha_id))
                    || case when s.mestre_id=auth.uid() then jsonb_build_object('segredo_id',h.segredo_id,'nd',h.nd,'avaliacoes',h.avaliacoes)
                        else '{}' end as dados
                from rpg9.investigacoes h join rpg9.fichas f on f.id=h.ficha_id
                where h.cena_id=c and (s.mestre_id=auth.uid() or rpg9.controla_investigacao(c,h.ficha_id))
                order by (h.estado in ('proposta','teste')) desc,h.criada_em desc,h.id limit 30
            ) v),'[]'))
$$;

create function rpg9.investigar(s public.salas,c uuid,d jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
    acao text:=d->>'acao';
    mestre boolean:=s.mestre_id=auth.uid();
    pedido uuid:=(d->>'id')::uuid;
    alvo uuid:=(d->>'segredo_id')::uuid;
    personagem uuid:=(d->>'ficha_id')::uuid;
    metodo_ text:=d->>'metodo';
    ativo boolean:=rpg9.exploracao_em_uso(c);
    local_ uuid:=rpg9.posicao_investigacao(c);
    texto text:=trim(coalesce(d->>'proposta',''));
    hab text;
    alvo_nd int;
    h rpg9.investigacoes;
    anterior rpg9.investigacoes;
    f rpg9.fichas;
    k rpg9.segredos;
    faces_ int;
    dado_ int;
    rolagem jsonb;
    avaliacoes_ jsonb:='[]';
    encontrou boolean:=false;
    publicou boolean:=false;
    mudou boolean;
    passou boolean;
begin
    if pedido is null or not exists(select from rpg9.cenas where id=c and sala_id=s.id
        and (estado='aberta' or (mestre and acao in ('salvar_informacao','atualizar_regra') and estado='preparada'))
        and sessao_id is not distinct from rpg9.sessao_ativa(s.id)) then raise exception 'Abra a cena da sessão atual.'; end if;

    if acao not in ('buscar','propor','rolar') and not mestre then raise insufficient_privilege; end if;
    if acao='salvar_informacao' then
        perform rpg9.salvar_segredo(s,c,pedido,'informacao',d);
        perform rpg9.notificar_cena(s.id);
        return '{}'::jsonb;
    end if;

    if acao in ('atualizar_regra','dirigir','revelar_ficha','revelar_grupo') or (acao='arbitrar' and alvo is not null) then
        select * into k from rpg9.segredos where cena_id=c and id=alvo;
        if not found then raise exception 'Escolha um segredo desta cena.'; end if;
        if acao='atualizar_regra' then
            perform rpg9.salvar_segredo(s,c,k.id,k.tipo,d);
            perform rpg9.notificar_cena(s.id);
            return '{}'::jsonb;
        end if;
        if acao='revelar_grupo' then
            if rpg9.conceder_descoberta(c,k.id,null) then
                update rpg9.exploracoes set revisao=revisao+1 where cena_id=c;
                perform rpg9.notificar_cena(s.id);
            end if;
            return '{}'::jsonb;
        end if;
    end if;

    select * into h from rpg9.investigacoes where cena_id=c and id=pedido;
    if acao='encerrar' then
        update rpg9.investigacoes set estado='encerrada' where cena_id=c and id=pedido and estado in ('proposta','teste');
        if found then perform rpg9.notificar_cena(s.id); end if;
        return '{}'::jsonb;
    end if;
    if acao in ('rolar','arbitrar') then personagem:=h.ficha_id; end if;
    if not rpg9.ficha_de_investigacao(c,personagem)
        or (not mestre and not rpg9.controla_investigacao(c,personagem)) then
        raise insufficient_privilege using message='Tentativa indisponível para este personagem.';
    end if;
    if h.id is not null then
        if h.ficha_id is distinct from personagem
            or (acao='rolar' and not rpg9.controla_investigacao(c,personagem)) then
            raise insufficient_privilege using message='Tentativa indisponível para este personagem.';
        end if;
        if acao not in ('rolar','arbitrar') or h.estado='resolvida' then return '{}'::jsonb; end if;
    end if;
    if acao='revelar_ficha' then
        if rpg9.conceder_descoberta(c,k.id,personagem) then perform rpg9.notificar_cena(s.id); end if;
        return '{}'::jsonb;
    end if;

    select * into strict f from rpg9.fichas where id=personagem and sala_id=s.id;
    if coalesce((rpg9.condicao(s.id,f.id)->>'fora')::boolean,false) then raise exception 'Personagem fora de jogo.'; end if;

    case acao
    when 'propor','buscar' then
        if coalesce(metodo_,'') not in ('percepcao','conhecimento') then raise exception 'Escolha a forma de investigação.'; end if;
        if (d->>'em_exploracao')::boolean is distinct from ativo
            or (d->>'origem')::uuid is distinct from local_ then
            raise exception 'A posição do grupo mudou. Abra a ação novamente.';
        end if;
        if ativo and local_ is null then raise exception 'Entre com o grupo antes de investigar.'; end if;
        if acao='propor' then
            if length(texto) not between 1 and 500 then raise exception 'Descreva a tentativa em até 500 caracteres.'; end if;
            insert into rpg9.investigacoes(cena_id,id,ficha_id,ambiente_id,em_exploracao,metodo,estado,proposta)
            values(c,pedido,f.id,local_,ativo,metodo_,'proposta',texto)
            on conflict (cena_id,ficha_id) where estado='proposta' do nothing;
            if not found then raise exception 'Este personagem já aguarda a decisão do mestre.'; end if;
            perform rpg9.notificar_cena(s.id);
            return '{}'::jsonb;
        end if;

        faces_:=rpg9.dado_faces(s.id);
        for k in select * from rpg9.segredos g where g.cena_id=c and g.metodo=metodo_
            and rpg9.pode_investigar(s,g,f.id) and rpg9.requisito_segredo(s.id,f.id,g.carta_id)
            and not exists(select from rpg9.descobertas b where b.cena_id=c and b.segredo_id=g.id
                and (b.ficha_id is null or (g.publico='individual' and b.ficha_id=f.id)))
            and not exists(select from rpg9.avaliacoes_segredo a where a.cena_id=c and a.segredo_id=g.id
                and a.revisao=g.revisao and a.ficha_id=f.id)
            order by g.id
        loop
            if k.atributo is not null then
                -- Um dado por busca, com os ajustes efetivos de cada atributo exigido.
                dado_:=coalesce(dado_,rpg9.rolar_dx(faces_));
                rolagem:=rpg9.rolar_investigacao(s.id,f,k.atributo,faces_,dado_);
            else
                rolagem:=null;
            end if;
            insert into rpg9.avaliacoes_segredo values(c,k.id,k.revisao,f.id);
            passou:=k.atributo is null or (rolagem->>'total')::bigint>=k.nd;
            avaliacoes_:=avaliacoes_||jsonb_build_array(jsonb_build_object('segredo_id',k.id,
                'rolagem',rolagem,'nd',k.nd,'sucesso',passou));
            if passou then
                mudou:=rpg9.conceder_descoberta(c,k.id,case when k.publico='individual' then f.id end);
                encontrou:=encontrou or mudou;
                publicou:=publicou or (mudou and k.publico='grupo');
            end if;
        end loop;
        insert into rpg9.investigacoes(cena_id,id,ficha_id,ambiente_id,em_exploracao,metodo,estado,resultado,avaliacoes)
        values(c,pedido,f.id,local_,ativo,metodo_,'resolvida',jsonb_build_object('encontrou',encontrou),avaliacoes_);
    when 'dirigir' then
        if d->>'proposta_id' is not null then
            select * into anterior from rpg9.investigacoes where cena_id=c and id=(d->>'proposta_id')::uuid
                and ficha_id=f.id and estado='proposta';
            if not found or anterior.ambiente_id is distinct from local_ or anterior.em_exploracao is distinct from ativo then
                raise exception 'A posição da tentativa mudou. Peça uma nova proposta.';
            end if;
        end if;
        hab:=coalesce(d->>'atributo',k.atributo);
        alvo_nd:=coalesce((d->>'nd')::int,k.nd);
        if coalesce(metodo_,k.metodo) not in ('percepcao','conhecimento') then raise exception 'Escolha a forma de investigação.'; end if;
        perform rpg9.validar_solucao_objeto(s.id,jsonb_build_object('nome','Investigação',
            'carta_id',k.carta_id,'atributo',hab,'nd',alvo_nd));
        if hab is null or rpg9.pode_investigar(s,k,f.id) is not true then
            raise exception 'Confira o teste e a posição do personagem.';
        end if;
        if not rpg9.requisito_segredo(s.id,f.id,k.carta_id) then
            raise exception 'O personagem não possui a carta ou o item exigido.';
        end if;
        insert into rpg9.investigacoes(cena_id,id,ficha_id,segredo_id,ambiente_id,em_exploracao,metodo,estado,
            atributo,nd,faces,versao_regra)
        values(c,pedido,f.id,k.id,local_,ativo,coalesce(metodo_,k.metodo),'teste',hab,alvo_nd,rpg9.dado_faces(s.id),k.revisao)
        on conflict (cena_id,ficha_id,segredo_id) where estado='teste' do nothing;
        if not found then raise exception 'Já há um teste pendente para este personagem.'; end if;
        if anterior.id is not null then
            update rpg9.investigacoes set estado='encerrada' where cena_id=c and id=anterior.id;
        end if;
        perform rpg9.notificar_cena(s.id);
    when 'arbitrar' then
        if h.estado is distinct from 'proposta' or h.ambiente_id is distinct from local_
            or h.em_exploracao is distinct from ativo then
            raise exception 'A posição da tentativa mudou. Peça uma nova proposta.';
        end if;
        if length(texto)>500 or (alvo is not null and rpg9.pode_investigar(s,k,f.id) is not true) then
            raise exception 'Confira a posição da tentativa e o relato.';
        end if;
        if alvo is not null then
            encontrou:=rpg9.conceder_descoberta(c,k.id,case when k.publico='individual' then f.id end);
            publicou:=encontrou and k.publico='grupo';
        end if;
        update rpg9.investigacoes set estado='resolvida',
            resultado=jsonb_build_object('encontrou',encontrou,'parecer',nullif(texto,''))
            where cena_id=c and id=h.id;
        if not publicou then perform rpg9.notificar_cena(s.id); end if;
    when 'rolar' then
        if h.estado<>'teste' or h.ambiente_id is distinct from local_ or h.em_exploracao is distinct from ativo then
            raise exception 'Tentativa indisponível na posição atual.';
        end if;
        select * into strict k from rpg9.segredos where cena_id=c and id=h.segredo_id;
        if h.versao_regra<>k.revisao or rpg9.pode_investigar(s,k,f.id) is not true
            or not rpg9.requisito_segredo(s.id,f.id,k.carta_id) then
            raise exception 'A tentativa não está disponível. Consulte o mestre.';
        end if;
        rolagem:=rpg9.rolar_investigacao(s.id,f,h.atributo,h.faces,rpg9.rolar_dx(h.faces));
        passou:=(rolagem->>'total')::bigint>=h.nd;
        if passou then
            encontrou:=rpg9.conceder_descoberta(c,k.id,case when k.publico='individual' then f.id end);
            publicou:=encontrou and k.publico='grupo';
        end if;
        update rpg9.investigacoes set estado='resolvida',resultado=rolagem||jsonb_build_object('encontrou',encontrou)
            where cena_id=c and id=h.id;
    else raise exception 'Comando de investigação desconhecido.';
    end case;
    if publicou then
        update rpg9.exploracoes set revisao=revisao+1 where cena_id=c;
        perform rpg9.notificar_cena(s.id);
    end if;
    return '{}'::jsonb;
end $$;

revoke all on function rpg9.ficha_de_investigacao(uuid,uuid),rpg9.controla_investigacao(uuid,uuid),
    rpg9.segredo_visivel(uuid,uuid,boolean),rpg9.objeto_liberado(uuid,uuid,boolean),
    rpg9.salvar_segredo(public.salas,uuid,uuid,text,jsonb),rpg9.posicao_investigacao(uuid),rpg9.exploracao_em_uso(uuid),
    rpg9.pode_investigar(public.salas,rpg9.segredos,uuid),rpg9.requisito_segredo(uuid,uuid,uuid),
    rpg9.rolar_investigacao(uuid,rpg9.fichas,text,int,int),rpg9.conceder_descoberta(uuid,uuid,uuid),
    rpg9.projetar_segredos(public.salas,uuid,boolean),rpg9.investigar(public.salas,uuid,jsonb)
    from public,anon,authenticated;

create or replace function rpg9.projetar_exploracao(c uuid, mestre boolean)
returns jsonb language sql stable set search_path='' as $$
    select jsonb_build_object('revisao',coalesce(e.revisao,0),'atual',e.atual,
        'ambientes',coalesce((select jsonb_agg((to_jsonb(a)-'cena_id') ||
            case when mestre and m.id is not null then jsonb_build_object('imagem',
                jsonb_build_object('id',m.id,'visivel',m.visivel)) else '{}' end order by a.nome,a.id)
            from rpg9.ambientes a left join rpg9.ambientacao_arquivos m
              on m.cena_id=c and m.slot='vista-'||a.id and m.estado='ativa'
            where a.cena_id=c and (mestre or a.id=e.atual)),'[]'),
        'saidas',coalesce((select jsonb_agg(case when mestre then to_jsonb(s)-'cena_id'
            else jsonb_build_object('id',s.id,'nome',s.nome,
                'particular',k.id is not null and not rpg9.segredo_visivel(c,s.id,true)) end order by s.nome,s.id)
            from rpg9.saidas s left join rpg9.segredos k on k.cena_id=s.cena_id and k.saida_id=s.id
            where s.cena_id=c and (mestre or (s.origem=e.atual and (
                (k.id is null and s.visivel) or (k.id is not null and rpg9.segredo_visivel(c,s.id,false)))))), '[]'),
        'pontos',coalesce((select jsonb_agg(to_jsonb(i)-'cena_id' order by i.nome,i.id)
            from rpg9.inspecoes i where i.cena_id=c and (mestre or (i.ambiente=e.atual
                and rpg9.segredo_visivel(c,i.id,false)
                and (i.objeto_id is null or rpg9.objeto_liberado(c,i.objeto_id,false))))),'[]'))
        || case when mestre then jsonb_build_object('entrada',e.entrada) else '{}' end
    from (values(c)) v(id) left join rpg9.exploracoes e on e.cena_id=v.id
    where mestre or rpg9.exploracao_em_uso(c)
$$;

-- Aplicar apenas sobre o contrato auditado da Etapa 24.
do $migration$
declare
    ajuste record;
    definicao text;
begin
    for ajuste in select * from (values
        ('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure,
            $old$'rpg9_ambientar','rpg9_explorar'$old$,
            $new$'rpg9_ambientar','rpg9_explorar','rpg9_investigar'$new$),
        ('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure,
            $old$when 'rpg9_explorar' then$old$,
            $new$when 'rpg9_investigar' then resultado := rpg9.investigar(s,p_cena,p_dados);
      when 'rpg9_explorar' then$new$),
        ('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure,
            $old$'dialogos', rpg9.projetar_dialogos(s,p_cena)$old$,
            $new$'dialogos', rpg9.projetar_dialogos(s,p_cena),
                  'segredos', rpg9.projetar_segredos(s,p_cena,true)$new$),
        ('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure,
            $old$when 'estado_da_mesa' then resultado := rpg9.estado(p_sala);$old$,
            $new$when 'estado_da_mesa' then
          resultado := rpg9.estado(p_sala);
          if p_cena is not null then
              resultado := resultado || jsonb_build_object('investigacao',
                  rpg9.projetar_segredos(s,p_cena,false) - 'elementos');
          end if;$new$),
        ('rpg9.explorar(public.salas,uuid,jsonb)'::regprocedure,
            $old$when 'revelar' then
        update rpg9.saidas$old$,
            $new$when 'revelar' then
        if exists(select from rpg9.segredos where cena_id=c and saida_id=alvo) then
            raise exception 'Use Segredos da cena para revelar esta saída.';
        end if;
        update rpg9.saidas$new$),
        ('rpg9.explorar(public.salas,uuid,jsonb)'::regprocedure,
            $old$where cena_id=c and id=alvo and origem=e.atual and visivel;$old$,
            $new$where cena_id=c and id=alvo and origem=e.atual
                  and case when exists(select from rpg9.segredos where cena_id=c and saida_id=alvo)
                      then rpg9.segredo_visivel(c,alvo,true) else visivel end;$new$),
        ('rpg9.explorar(public.salas,uuid,jsonb)'::regprocedure,
            $old$    update rpg9.exploracoes set entrada=e.entrada$old$,
            $new$    if acao in ('saida','ponto') and jsonb_typeof(d->'segredo')='object' then
        if acao='ponto' and objeto is not null
            and exists(select from rpg9.objetos_cena where id=objeto and (teste_id is not null or ultimo_resultado is not null))
            and not exists(select from rpg9.segredos where cena_id=c and ponto_id=alvo) then
            raise exception 'Configure o ponto secreto antes da primeira interação com seu objeto.';
        end if;
        perform rpg9.salvar_segredo(s,c,alvo,acao,d->'segredo');
    end if;
    update rpg9.exploracoes set entrada=e.entrada$new$),
        ('rpg9.salvar_objeto(public.salas,jsonb)'::regprocedure,
            $old$    perform rpg9.notificar_cena(s.id);$old$,
            $new$    if jsonb_typeof(d->'segredo')='object' then
        perform rpg9.salvar_segredo(s,rpg9.cena_atual(),ident,'objeto',d->'segredo');
    end if;
    perform rpg9.notificar_cena(s.id);$new$),
        ('rpg9.objetos_do_tabuleiro(public.salas)'::regprocedure,
            $old$and (s.mestre_id=auth.uid() or rpg9.objeto_em_exibicao(o.cena_id,o.id))$old$,
            $new$and (s.mestre_id=auth.uid() or (rpg9.objeto_em_exibicao(o.cena_id,o.id)
            and rpg9.objeto_liberado(o.cena_id,o.id,false)))$new$),
        ('rpg9.objetos_do_tabuleiro(public.salas)'::regprocedure,
            $old$'ultimo_resultado',o.ultimo_resultado,'solucoes',o.solucoes$old$,
            $new$'somente_consulta',not rpg9.objeto_liberado(o.cena_id,o.id,true),
        'ultimo_resultado',case when s.mestre_id=auth.uid() or rpg9.objeto_liberado(o.cena_id,o.id,true) then o.ultimo_resultado end,
        'solucoes',case when s.mestre_id=auth.uid() or rpg9.objeto_liberado(o.cena_id,o.id,true) then o.solucoes else '[]'::jsonb end$new$),
        ('rpg9.interagir_objeto(public.salas,text,jsonb)'::regprocedure,
            $old$if not found or not rpg9.objeto_em_exibicao(o.cena_id,o.id) or o.revisao$old$,
            $new$if not found or not rpg9.objeto_em_exibicao(o.cena_id,o.id)
        or not rpg9.objeto_liberado(o.cena_id,o.id,true) or o.revisao$new$),
        ('rpg9.resolver_teste_objeto(public.salas,text,jsonb)'::regprocedure,
            $old$if acao='rolar_teste_direcionado' then perform rpg9.conferir_interacao(s,o,f,o.tentativa); end if;$old$,
            $new$if acao='rolar_teste_direcionado' then
        if not rpg9.objeto_em_exibicao(o.cena_id,o.id) or not rpg9.objeto_liberado(o.cena_id,o.id,true) then
            raise exception 'O objeto não está disponível na posição atual.';
        end if;
        perform rpg9.conferir_interacao(s,o,f,o.tentativa);
    end if;$new$)
    ) a(funcao,antes,depois) loop
        definicao:=pg_get_functiondef(ajuste.funcao);
        if length(definicao)-length(replace(definicao,ajuste.antes,''))<>length(ajuste.antes) then
            raise exception 'Integração de segredos inesperada: %',ajuste.funcao;
        end if;
        execute replace(definicao,ajuste.antes,ajuste.depois);
    end loop;
end $migration$;
