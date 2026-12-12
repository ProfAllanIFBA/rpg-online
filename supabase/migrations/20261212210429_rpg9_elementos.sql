-- Etapa 28. O evento é o uso confirmado, mesmo quando há uma defesa por alvo.
alter table rpg9.mesas add column elementos_ativos boolean not null default false;
alter table rpg9.propostas_taticas add column area_confirmada jsonb;
create table rpg9.regras_elementais (
    id uuid primary key, sala_id uuid not null references public.salas on delete cascade,
    revisao int not null default 1, regra jsonb not null
);
create index regras_elementais_sala on rpg9.regras_elementais(sala_id);
create table rpg9.propriedades (
    id uuid primary key, sala_id uuid not null references public.salas on delete cascade,
    cena_id uuid references rpg9.cenas on delete cascade,
    sessao_id uuid references rpg9.sessoes on delete cascade,
    objeto_id uuid references rpg9.objetos_cena on delete cascade,
    regiao jsonb, etiqueta text not null check(etiqueta ~ '^[a-z0-9][a-z0-9-]{0,59}$'),
    publico boolean not null default false, revisao int not null default 1,
    check (objeto_id is null or regiao is null),
    unique nulls not distinct(sala_id,cena_id,sessao_id,objeto_id,regiao,etiqueta)
);
create table rpg9.reacoes_elementais (
    sala_id uuid not null references public.salas on delete cascade,
    acao_id uuid not null references rpg9.acoes_cartas on delete cascade,
    evento uuid not null, alvo uuid not null, regra_id uuid not null, passo jsonb not null,
    primary key(sala_id,evento,alvo,regra_id)
);
create index reacoes_por_acao on rpg9.reacoes_elementais(acao_id);
alter table rpg9.regras_elementais enable row level security;
alter table rpg9.propriedades enable row level security;
alter table rpg9.reacoes_elementais enable row level security;
revoke all on rpg9.regras_elementais,rpg9.propriedades,rpg9.reacoes_elementais from public,anon,authenticated;

create function rpg9.validar_elemental(r jsonb) returns void language plpgsql immutable set search_path='' as $$
declare campo text; desfecho jsonb;
begin
    if jsonb_typeof(r) is distinct from 'object' or octet_length(r::text)>16000 or
       r-array['nome','ativa','prioridade','etiquetas','condicao','propriedade','escopo','dano','efeito','transformar','emitir','grupo','publica']<>'{}'
       or jsonb_typeof(r->'nome') is distinct from 'string' or length(trim(r->>'nome')) not between 1 and 80
       or jsonb_typeof(r->'ativa') is distinct from 'boolean' or jsonb_typeof(r->'publica') is distinct from 'boolean'
       or coalesce((r->'prioridade')::text,'') !~ '^[0-9]{1,3}$' or not r?'etiquetas'
       or (r?'dano')::int+(r?'efeito')::int+(r?'transformar')::int<>1 then
        raise exception 'Informe nome, prioridade de 0 a 999, etiquetas e um resultado por regra.';
    end if;
    perform rpg9.validar_etiquetas(r->'etiquetas');
    foreach campo in array array['condicao','propriedade','transformar','emitir','grupo'] loop
        if r?campo then perform rpg9.validar_etiquetas(jsonb_build_array(r->campo)); end if;
    end loop;
    if r?'escopo' and (not r?'propriedade' or coalesce(r->>'escopo','') not in ('cena','objeto','regiao'))
        or r?'transformar' and (not r?'propriedade' or r?'condicao' or r->'transformar'=r->'propriedade')
        then raise exception 'Para transformar, escolha a propriedade de origem e outra de destino, sem condição pessoal.'; end if;
    if r?'dano' and (r->'dano')::text !~ '^-?[1-9][0-9]{0,3}$' then raise exception 'Use um ajuste inteiro, de -9999 a 9999, diferente de zero.'; end if;
    if r?'efeito' then
        perform rpg9.validar_independentes(jsonb_build_array(r->'efeito'));
        if r#>>'{efeito,alvo}'<>'atingidos' then raise exception 'Use o próprio alvo da interação.'; end if;
        foreach campo in array array['efeito','falha','sucesso'] loop
            desfecho:=r->'efeito'->campo;
            if desfecho?'remover_condicao' and desfecho?'latencia' then
                raise exception 'Remova a condição no desfecho, sem atraso de ativação.';
            end if;
        end loop;
        if r?'emitir' and (r->'efeito'?'resistencia' or r#>'{efeito,efeito,latencia}' is not null)
            then raise exception 'Só resultados imediatos podem emitir outra etiqueta.'; end if;
    end if;
end $$;

-- A visão do jogador não inclui nem identificadores nem revisões de itens privados.
create function rpg9.ambiente_elemental(s public.salas) returns jsonb language sql stable set search_path='' as $$
    select coalesce(jsonb_agg(jsonb_build_object('etiqueta',p.etiqueta,'regiao',p.regiao,
        'objeto',p.objeto_id,'nome',o.nome) || case when s.mestre_id=auth.uid() then
        jsonb_build_object('id',p.id,'revisao',p.revisao,'publico',p.publico) else '{}'::jsonb end
        order by p.etiqueta,p.id),'[]')
    from rpg9.propriedades p left join rpg9.objetos_cena o on o.id=p.objeto_id and o.sala_id=p.sala_id
    where p.sala_id=s.id and p.cena_id is not distinct from rpg9.cena_atual()
        and p.sessao_id is not distinct from rpg9.sessao_ativa(s.id)
        and (s.mestre_id=auth.uid() or (p.publico and rpg9.participa_cena(s.id,auth.uid())
            and (p.objeto_id is null or (rpg9.objeto_em_exibicao(p.cena_id,p.objeto_id)
                and rpg9.objeto_liberado(p.cena_id,p.objeto_id,true)))))
$$;

-- A área de um lançamento fica fixada no instante da confirmação tática.
create function rpg9.ponto_elemental(v jsonb,x int,y int) returns boolean
language sql immutable strict set search_path='' as $$
    with u as (select (v#>>'{escala,largura}')::float8/10000 ux, (v#>>'{escala,altura}')::float8/10000 uy,
        (v->>'ox')::int ox,(v->>'oy')::int oy)
    select rpg9.na_area(v->'regra',((v->>'x')::int-ox)*ux,((v->>'y')::int-oy)*uy,(x-ox)*ux,(y-oy)*uy) from u
$$;

create function rpg9.fontes_elementais(a rpg9.acoes_cartas, ids uuid[], objeto uuid)
returns jsonb language plpgsql stable set search_path='' as $$
declare
    area jsonb; fontes jsonb; escala jsonb;
begin
    if a.dados?'proposta_tatica' then
        select t.area_confirmada into area from rpg9.propostas_taticas t where t.id=(a.dados->>'proposta_tatica')::uuid
            and t.sala_id=a.sala_id and t.cena_id=a.cena_id and t.situacao='confirmada' and ids<@t.alvos;
        if not found then raise exception 'Confira os alvos confirmados desta área.'; end if;
    end if;
    select c.tatica into escala from rpg9.cenas c where c.id=a.cena_id and c.sala_id=a.sala_id;
    if objeto is not null and (a.dados?'proposta_tatica' or not exists(
        select from rpg9.objetos_cena o where o.id=objeto and o.sala_id=a.sala_id
        and o.cena_id is not distinct from a.cena_id and (a.cena_id is not null or o.sessao_id is not distinct from a.sessao_id)
        and rpg9.objeto_em_exibicao(a.cena_id,o.id))) then raise exception 'Objeto indisponível neste contexto.'; end if;
    with locais as (
        select p.*,o.nome,o.raio,o.x,o.y,o.revisao versao_objeto,
            case when p.objeto_id is not null then 'objeto' when p.regiao is not null then 'regiao' else 'cena' end escopo,
            case when p.objeto_id is null then p.publico else p.publico and rpg9.objeto_liberado(p.cena_id,p.objeto_id,true) end visivel
        from rpg9.propriedades p left join rpg9.objetos_cena o on o.id=p.objeto_id and o.sala_id=p.sala_id
        where p.sala_id=a.sala_id and p.cena_id is not distinct from a.cena_id and p.sessao_id is not distinct from a.sessao_id
            and (p.regiao is null or escala is not null)
            and (p.objeto_id is null or (o.cena_id is not distinct from a.cena_id and rpg9.objeto_em_exibicao(a.cena_id,o.id)))
    ), atingidos as (
        select l.*,array(select i from unnest(ids) i left join rpg9.pinos_contexto(a.sala_id) p on p.ficha_id=i and p.visivel
            where case l.escopo when 'cena' then true
                when 'objeto' then l.objeto_id=objeto or (l.raio>0 and (p.x-l.x)^2+(p.y-l.y)^2<=l.raio^2)
                    or (l.raio=0 and p.x=l.x and p.y=l.y)
                else p.x between (l.regiao->>0)::int and (l.regiao->>2)::int
                    and p.y between (l.regiao->>1)::int and (l.regiao->>3)::int end order by i) fichas
        from locais l
    )
    select coalesce(jsonb_agg(to_jsonb(t)-array['sala_id','sessao_id','cena_id'] order by t.id),'[]') into fontes
    from atingidos t where cardinality(t.fichas)>0 or rpg9.ponto_elemental(area,
        coalesce(t.x,((t.regiao->>0)::int+(t.regiao->>2)::int)/2),
        coalesce(t.y,((t.regiao->>1)::int+(t.regiao->>3)::int)/2));
    return fontes;
end $$;

-- Uma única fila, reavaliada após cada resultado. Cada regra entra no máximo
-- uma vez por alvo. Um sinal explícito pode habilitar outra regra no mesmo uso.
create function rpg9.fila_elemental(a rpg9.acoes_cartas, alvo uuid, localidade jsonb, fontes jsonb,
    regras jsonb, sinais jsonb, ignorar jsonb, bruto int)
returns jsonb language plpgsql stable set search_path='' as $$
declare
    ambiente boolean:=localidade is not null;
    vistos jsonb:='[]'; grupos jsonb:='[]'; passos jsonb:='[]'; tipos jsonb:='{}'; pendentes jsonb:='[]';
    nome text; visivel boolean; publico boolean; origem jsonb; r jsonb; e jsonb; tipo text; grupo text;
    chave text; bloqueio text; ajuste int:=0; afin record; dano int; painel jsonb:='{}';
    limite boolean:=false; achou boolean; pino jsonb;
begin
    select coalesce(jsonb_agg(h.regra_id),'[]') into vistos from rpg9.reacoes_elementais h
        where h.sala_id=a.sala_id and h.evento=coalesce((a.dados->>'proposta_tatica')::uuid,a.id) and h.alvo=fila_elemental.alvo;
    if ambiente then
        if vistos<>'[]' then return null; end if; -- transformação compartilhada entre defesas
        nome:=coalesce(localidade->>'nome',case localidade->>'escopo' when 'cena' then 'Cena' else 'Região' end);
        visivel:=(localidade->>'visivel')::boolean;
    else
        select f.nome,coalesce(p.visivel,false),jsonb_build_array(p.x,p.y,p.visivel)
            into nome,visivel,pino from rpg9.fichas f left join rpg9.pinos_contexto(a.sala_id) p on p.ficha_id=f.id
            where f.id=alvo and f.sala_id=a.sala_id;
        select coalesce(jsonb_object_agg(t.tipo,jsonb_build_object('id',t.id,'publico',t.publico)),'{}') into tipos
        from (select distinct on (c.restricoes->>'tipo_condicao') c.restricoes->>'tipo_condicao' tipo,c.id,rpg9.efeito_visivel_na_cena(c) publico
            from rpg9.efeitos_ativos_da_ficha(a.sala_id,alvo) c where c.carta_id is null
            and c.cena_id is not distinct from a.cena_id and c.restricoes?'tipo_condicao'
            and (a.cena_id is not null or c.sessao_origem is not distinct from a.sessao_id)
            order by c.restricoes->>'tipo_condicao',c.numero) t;
        select coalesce(jsonb_agg(c.restricoes->'tipo_condicao'),'[]') into pendentes
            from rpg9.efeitos c join rpg9.efeitos_alvos x on x.efeito_id=c.id
            where c.sala_id=a.sala_id and x.ficha_id=alvo and not x.encerrado and rpg9.pendente(c)
                and c.cena_id is not distinct from a.cena_id and c.restricoes?'tipo_condicao'
            and (a.cena_id is not null or c.sessao_origem is not distinct from a.sessao_id);
        if bruto is not null then
            select * into afin from rpg9.afinidades_por_tipo(a.sala_id,alvo,a.consequencia->'etiquetas_dano');
        end if;
    end if;
    loop
        achou:=false;
        for r in select value from jsonb_array_elements(regras) loop
            chave:=alvo::text||'/'||(r->>'id');
            if ambiente<>(r?'transformar') or vistos?(r->>'id') or ignorar?chave
                or not sinais @> (r->'etiquetas') or (r?'dano' and bruto is null)
                or (r?'condicao' and not tipos?(r->>'condicao')) then continue; end if;
            origem:=null;
            if r?'propriedade' then
                select i into origem from jsonb_array_elements(case when ambiente then jsonb_build_array(localidade) else fontes end) i
                where (ambiente or i->'fichas'?alvo::text) and i->'etiqueta'=r->'propriedade'
                    and (not r?'escopo' or i->'escopo'=r->'escopo') order by (i->>'visivel')::boolean desc,i->>'id' limit 1;
                if origem is null then continue; end if;
            end if;
            e:=r#>'{efeito,efeito}';
            tipo:=coalesce(e->>'remover_condicao',e#>>'{restricoes,tipo_condicao}');
            grupo:=case when r?'dano' then 'dano' when tipo is not null then 'tipo/'||tipo
                when ambiente then 'origem/'||(r->>'propriedade') else 'efeito/'||coalesce(e->>'titulo',r->>'id') end;
            if grupos?grupo or (r?'grupo' and grupos?('grupo/'||(r->>'grupo'))) then continue; end if;
            if jsonb_array_length(passos)>=8 then limite:=true; exit; end if;
            bloqueio:=null;
            if e?'remover_condicao' then
                if not tipos?tipo then continue; end if;
            elsif tipo is not null and (tipos?tipo or pendentes?tipo) then
                bloqueio:='Condição já ativa ou agendada';
            elsif e?'etiquetas' and not e?'latencia' and
                (select t.protege_condicao from rpg9.afinidades_por_tipo(a.sala_id,alvo,e->'etiquetas') t) then
                bloqueio:='Proteção contra a condição';
            elsif r?'dano' then
                if afin.imune then bloqueio:='Imunidade'; elsif bruto=0 then bloqueio:='Dano base zero'; end if;
            elsif ambiente and exists(select from rpg9.propriedades p where p.sala_id=a.sala_id
                and p.cena_id is not distinct from a.cena_id and p.sessao_id is not distinct from a.sessao_id
                and p.objeto_id is not distinct from (localidade->>'objeto_id')::uuid
                and p.regiao is not distinct from nullif(localidade->'regiao','null')
                and p.id<>alvo and p.etiqueta=r->>'transformar') then bloqueio:='Propriedade já presente';
            end if;
            publico:=visivel and r->'publica'='true' and coalesce(origem->'visivel'='true',true)
                and (not r?'condicao' or tipos->(r->>'condicao')->'publico'='true')
                and (not coalesce(e?'remover_condicao',false) or tipos->tipo->'publico'='true');
            passos:=passos||jsonb_build_array(jsonb_build_object('nome',nome,'ordem',jsonb_array_length(passos)+1,'chave',chave,'regra',r,'bloqueio',bloqueio,
                'publico',publico,'origem',origem->'nome','encerrar',case when e?'remover_condicao' then tipos->tipo->'id' end));
            vistos:=vistos||(r->'id');
            grupos:=grupos||to_jsonb(grupo);
            if r?'grupo' then grupos:=grupos||to_jsonb('grupo/'||(r->>'grupo')); end if;
            if bloqueio is null then
                if r?'dano' then ajuste:=(r->>'dano')::int;
                elsif ambiente then localidade:=jsonb_set(localidade,'{etiqueta}',r->'transformar');
                elsif e?'remover_condicao' then tipos:=tipos-tipo;
                elsif tipo is not null and not e?'latencia' then
                    tipos:=tipos||jsonb_build_object(tipo,jsonb_build_object('publico',publico and coalesce(e->'publico'='true',false)));
                end if;
                if r?'emitir' then
                    sinais:=sinais||(r->'emitir');
                    visivel:=visivel and publico;
                end if;
                if ambiente then visivel:=visivel and publico; end if;
            end if;
            achou:=true;
            exit;
        end loop;
        exit when not achou or limite;
    end loop;
    if passos='[]' then return null; end if;
    if not ambiente and bruto is not null then
        dano:=case when bruto=0 or afin.imune then 0 else
            least(2147483647,greatest(0,bruto-afin.reducao+least(0,ajuste))+afin.amplificacao+greatest(0,ajuste)) end;
        painel:=jsonb_build_object('base',bruto,'imune',afin.imune,'reducao',afin.reducao,'amplificacao',afin.amplificacao,
            'ajuste',ajuste,'dano',dano);
    end if;
    return painel||jsonb_build_object('alvo',alvo,'nome',nome,'ambiente',ambiente,'passos',passos,'limite',limite,'pino',pino);
end $$;

create function rpg9.plano_elemental(a rpg9.acoes_cartas, ids uuid[], d jsonb)
returns jsonb language plpgsql stable set search_path='' as $$
declare
    regras jsonb; sinais jsonb; fontes jsonb; t jsonb; f jsonb; i uuid; bruto int;
    itens jsonb:='[]'; ignorar jsonb:=coalesce(d->'ignorar','[]'); danos jsonb:='{}';
begin
    sinais:=coalesce(a.consequencia->'etiquetas_dano','[]')||coalesce(a.consequencia->'etiquetas','[]')
        ||coalesce(a.consequencia#>'{resistencia,etiquetas}','[]');
    if sinais='[]' or not exists(select from rpg9.mesas where sala_id=a.sala_id and elementos_ativos) then return null; end if;
    select jsonb_agg(regra||jsonb_build_object('id',id,'revisao',revisao) order by (regra->>'prioridade')::int desc,id)
        into regras from rpg9.regras_elementais where sala_id=a.sala_id and regra->'ativa'='true';
    if regras is null or not exists(select from jsonb_array_elements(regras) j where sinais @> (j->'etiquetas'))
        then return null; end if;
    if jsonb_typeof(ignorar)<>'array' or octet_length(ignorar::text)>65536 or cardinality(ids) not between 1 and 50
        or exists(select from unnest(ids) i1 where not exists(select from rpg9.fichas f1 where f1.id=i1 and f1.sala_id=a.sala_id
            and f1.tipo in ('npc','jogador') and rpg9.ficha_na_cena(a.sala_id,i1)))
        or (a.alvejado_id is not null and (ids is distinct from array[a.alvejado_id] or a.defesa->'acertou' is distinct from 'true'::jsonb))
        or (a.dados?'proposta_tatica' and exists(select from unnest(ids) i1 where not exists(
            select from rpg9.pinos_contexto(a.sala_id) p where p.ficha_id=i1 and p.visivel)))
        then raise exception 'Confira a defesa e os alvos da cena.'; end if;
    if a.consequencia?'reserva_dano' then
        bruto:=coalesce((a.dados->>'potencia')::int,(d->>'valor_manual')::int);
        if coalesce(bruto,-1) not between 0 and 9999 then raise exception 'Informe o dano antes da prévia.'; end if;
    end if;
    fontes:=rpg9.fontes_elementais(a,ids,(d->>'objeto_elemental')::uuid);
    for i in select distinct u from unnest(ids) u order by u loop
        t:=rpg9.fila_elemental(a,i,null,fontes,regras,sinais,ignorar,bruto);
        if t is not null then
            itens:=itens||t;
            if t?'dano' then danos:=danos||jsonb_build_object(i,t->'dano'); end if;
        end if;
    end loop;
    for f in select value from jsonb_array_elements(fontes) loop
        t:=rpg9.fila_elemental(a,(f->>'id')::uuid,f,fontes,regras,sinais,ignorar,null);
        if t is not null then itens:=itens||t; end if;
    end loop;
    return jsonb_build_object('itens',itens,'danos',danos,'faces',rpg9.faces_da_acao(a),
        'revisao',md5(jsonb_build_array(a.id,ids,sinais,bruto,fontes,itens,ignorar,d->'objeto_elemental',d->'protecao')::text));
end $$;

-- Uma reação que exige resistência usa a mesma pendência, bônus e dado da ação.
-- O anúncio do teste não contém o nome de uma condição ou da fonte privada.
create function rpg9.executar_elementos(a rpg9.acoes_cartas, plano jsonb)
returns void language plpgsql set search_path='' as $$
declare
    evento uuid:=coalesce((a.dados->>'proposta_tatica')::uuid,a.id);
    t jsonb; passo jsonb; r jsonb; item jsonb; efeito jsonb; alvo uuid; lote_elemental uuid;
    cond rpg9.efeitos; publico boolean; texto text; relato text[]:='{}'; copia rpg9.acoes_cartas;
begin
    if plano is null then return; end if;
    for t in select value from jsonb_array_elements(plano->'itens') loop
        alvo:=(t->>'alvo')::uuid;
        for passo in select value from jsonb_array_elements(t->'passos') loop
            r:=passo->'regra';
            insert into rpg9.reacoes_elementais values(a.sala_id,a.id,evento,alvo,(r->>'id')::uuid,passo)
                on conflict do nothing;
            if not found or passo->>'bloqueio' is not null then continue; end if;
            publico:=passo->'publico'='true';
            texto:=null;
            if r?'transformar' then
                update rpg9.propriedades set etiqueta=r->>'transformar',revisao=revisao+1
                    where id=alvo and sala_id=a.sala_id and cena_id is not distinct from a.cena_id
                        and sessao_id is not distinct from a.sessao_id and etiqueta=r->>'propriedade';
                if not found then raise exception 'O ambiente mudou. Revise as interações.'; end if;
                texto:=concat(r->>'propriedade',' → ',r->>'transformar');
            elsif r?'dano' then
                texto:=concat('Dano ',case when (r->>'dano')::int>0 then '+' end,r->>'dano',' antes da proteção');
            else
                item:=r->'efeito'; efeito:=item->'efeito';
                if item?'resistencia' then
                    lote_elemental:=gen_random_uuid();
                    perform rpg9.liberar_teste_direcionado(a.sala_id,jsonb_build_object(
                        'lote',lote_elemental,'fichas',jsonb_build_array(alvo),'teste',((item->'resistencia')-'etiquetas')
                            ||jsonb_build_object('titulo','Resistência elemental')),rpg9.faces_da_acao(a));
                    update rpg9.testes_direcionados set regra=regra||jsonb_build_object('acao_origem',a.id,
                        'consequencia_do_uso',item,'elemental',true) where sala_id=a.sala_id and lote=lote_elemental;
                    texto:='Resistência · 1d + '||(item#>>'{resistencia,atributo}')||' contra ND '||(item#>>'{resistencia,nd}');
                elsif efeito?'remover_condicao' then
                    select * into cond from rpg9.efeitos_ativos_da_ficha(a.sala_id,alvo) c
                        where c.id=(passo->>'encerrar')::uuid and c.cena_id is not distinct from a.cena_id;
                    if found then
                        if rpg9.encerrar_condicao_alvo(cond,alvo) then texto:='Encerrou '||cond.titulo; end if;
                    end if;
                else
                    -- Não duplica uma condição que o efeito principal acabou de aplicar.
                    if efeito#>'{restricoes,tipo_condicao}' is not null and exists(
                        select from rpg9.efeitos_ativos_da_ficha(a.sala_id,alvo) c
                        where c.cena_id is not distinct from a.cena_id and c.restricoes->'tipo_condicao'=efeito#>'{restricoes,tipo_condicao}')
                        then continue; end if;
                    copia:=a;
                    copia.consequencia:=jsonb_build_object('independentes',jsonb_build_array(item));
                    perform rpg9.consequencias_do_uso(copia,array[alvo],'{}');
                    texto:=case when efeito->'publico'='true' then
                        concat(case when efeito?'latencia' then 'Agendou ' else 'Aplicou ' end,efeito->>'titulo')
                        else 'Efeito reservado' end;
                end if;
            end if;
            if publico and texto is not null then
                relato:=array_append(relato,concat_ws(' · ',t->>'nome',r->>'nome',texto));
            end if;
        end loop;
    end loop;
    if cardinality(relato)>0 then
        texto:='Interações elementais' || E'\n' || array_to_string(relato,E'\n');
        perform rpg9.resumir_evento(rpg9.publicar_dado(a.sala_id,texto),texto);
    end if;
end $$;

create function rpg9.operar_elementos(s public.salas,cena uuid,d jsonb)
returns jsonb language plpgsql set search_path='' as $$
<<config>>
declare
    op text:=d->>'op'; chave uuid:=(d->>'id')::uuid; rev int:=coalesce((d->>'revisao')::int,0);
    sessao uuid:=rpg9.sessao_ativa(s.id); a rpg9.acoes_cartas; ids uuid[]; r jsonb;
    regiao jsonb:=d->'regiao'; objeto uuid:=(d->>'objeto')::uuid; publico boolean;
begin
    if s.mestre_id is distinct from auth.uid() then raise exception 'Interações reservadas ao mestre.'; end if;
    perform pg_advisory_xact_lock(hashtextextended(s.id::text,704));
    if cena is not null and not exists(select from rpg9.cenas where id=cena and sala_id=s.id
        and estado='aberta' and sessao_id is not distinct from sessao) then raise exception 'Abra uma cena ativa.'; end if;
    if op='listar' then
        return jsonb_build_object('ativa',(select elementos_ativos from rpg9.mesas where sala_id=s.id),
            'regras',coalesce((select jsonb_agg(regra||jsonb_build_object('id',id,'revisao',revisao)
                order by (regra->>'prioridade')::int desc,id) from rpg9.regras_elementais where sala_id=s.id),'[]'),
            'fontes',rpg9.ambiente_elemental(s));
    elsif op='previa' then
        select * into a from rpg9.acoes_cartas where id=chave and sala_id=s.id and situacao='pendente'
            and cena_id is not distinct from cena and sessao_id is not distinct from sessao;
        if not found then raise exception 'Ação indisponível nesta cena.'; end if;
        ids:=array(select distinct value::uuid from jsonb_array_elements_text(d->'alvos') order by 1);
        if a.dados?'alvos_taticos' and to_jsonb(ids)<>a.dados->'alvos_taticos' then
            raise exception 'Revise a lista completa de alvos confirmados.'; end if;
        if a.dados?'pessoa_recarga' and ids is distinct from array[(a.dados->>'pessoa_recarga')::uuid] then
            raise exception 'Confira a pessoa atendida.'; end if;
        return coalesce(rpg9.plano_elemental(a,ids,d),'{"itens":[]}');
    elsif op='automacao' and jsonb_typeof(d->'ativa')='boolean' then
        update rpg9.mesas set elementos_ativos=(d->>'ativa')::boolean where sala_id=s.id;
    elsif op='regra' then
        r:=d->'regra';
        perform rpg9.validar_elemental(r);
        if exists(select from jsonb_path_query(r,'$.efeito.*.restricoes.cartas[*]') ref
            where not exists(select from rpg9.cartas k where k.sala_id=s.id and k.id=(ref#>>'{}')::uuid))
            then raise exception 'Escolha cartas desta campanha.'; end if;
        if rev=0 then
            if (select count(*) from rpg9.regras_elementais where sala_id=s.id)>=64 then raise exception 'Limite de 64 regras por campanha.'; end if;
            insert into rpg9.regras_elementais(id,sala_id,regra) values(chave,s.id,r);
        else
            update rpg9.regras_elementais set regra=r,revisao=revisao+1 where sala_id=s.id and id=chave and revisao=rev;
            if not found then raise exception 'Reabra a regra atual da campanha.'; end if;
        end if;
    elsif op='retirar' then
        delete from rpg9.propriedades where id=chave and sala_id=s.id and cena_id is not distinct from cena
            and sessao_id is not distinct from sessao and revisao=rev;
        if not found then raise exception 'Reabra o ambiente atual.'; end if;
    elsif op='fonte' then
        perform rpg9.validar_etiquetas(jsonb_build_array(d->'etiqueta'));
        if objeto is not null and (regiao is not null or not exists(select from rpg9.objetos_cena o where o.id=objeto
            and o.sala_id=s.id and o.cena_id is not distinct from cena and (cena is not null or o.sessao_id is not distinct from sessao)))
            then raise exception 'Escolha um objeto desta cena.'; end if;
        if regiao is not null and (not exists(select from rpg9.cenas where id=cena and tatica is not null)
            or jsonb_typeof(regiao)<>'array' or jsonb_array_length(regiao)<>4 or exists(
                select from jsonb_array_elements(regiao) v where v::text !~ '^([0-9]{1,4}|10000)$')
            or (regiao->>0)::int>=(regiao->>2)::int or (regiao->>1)::int>=(regiao->>3)::int)
            then raise exception 'Delimite um retângulo válido no mapa tático.'; end if;
        publico:=coalesce(d->'publico'='true',false);
        if rev=0 then
            if (select count(*) from rpg9.propriedades where sala_id=s.id and cena_id is not distinct from cena
                and sessao_id is not distinct from sessao)>=64 then raise exception 'Limite de 64 propriedades por cena.'; end if;
            insert into rpg9.propriedades(id,sala_id,cena_id,sessao_id,objeto_id,regiao,etiqueta,publico)
                values(chave,s.id,cena,sessao,objeto,regiao,d->>'etiqueta',publico);
        else
            update rpg9.propriedades set objeto_id=objeto,regiao=config.regiao,etiqueta=d->>'etiqueta',
                publico=config.publico,revisao=revisao+1 where id=chave and sala_id=s.id and cena_id is not distinct from cena
                and sessao_id is not distinct from sessao and revisao=rev;
            if not found then raise exception 'Reabra a propriedade atual.'; end if;
        end if;
    else raise exception 'Operação elemental inválida.'; end if;
    perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true);
    return jsonb_build_object('id',chave);
end $$;

-- Inserções pontuais nos motores das etapas 02/06/27. A migração falha se um
-- ponto de integração mudou, em vez de instalar uma versão parcial.
do $integrar$
declare
    alvo regprocedure; codigo text; antes text; depois text;
begin
    for alvo,antes,depois in values
    ('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure,
        $a$in ('rpg9_tatica',$a$, $b$in ('rpg9_elementos','rpg9_tatica',$b$),
    ('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure,
        $a$when 'rpg9_tatica' then$a$, $b$when 'rpg9_elementos' then resultado:=rpg9.operar_elementos(s,p_cena,p_dados);
      when 'rpg9_tatica' then$b$),
    ('rpg9.informacoes_cenas(public.salas)'::regprocedure,
        $a$then to_jsonb(i)$a$, $b$then to_jsonb(i)||jsonb_build_object('interacoes',(
            select jsonb_agg(jsonb_build_object('nome',h.passo#>>'{regra,nome}','alvo',h.passo->'nome',
                'bloqueio',h.passo->'bloqueio','passo',h.passo->'ordem') order by h.alvo,(h.passo->>'ordem')::int)
            from rpg9.reacoes_elementais h where h.acao_id=i.id and h.sala_id=p_sala.id))$b$),
    ('rpg9.operar(uuid,text,jsonb)'::regprocedure,
        $a$if not found then raise exception 'O mestre já iniciou outra cena.'; end if;$a$,
        $b$if not found then raise exception 'O mestre já iniciou outra cena.'; end if;
            delete from rpg9.propriedades where sala_id=p_sala and cena_id is null
                and sessao_id is not distinct from rpg9.sessao_ativa(p_sala);$b$),
    ('rpg9.estado(uuid)'::regprocedure,
        $a$return rpg9.informacoes_cenas(v_sala)||$a$, $b$return jsonb_build_object('ambiente_elemental',rpg9.ambiente_elemental(v_sala),
        'elementos_ativos',v_mestre and (select elementos_ativos from rpg9.mesas where sala_id=p_sala))
        ||rpg9.informacoes_cenas(v_sala)||$b$),
    ('rpg9.operar_tatica(public.salas,uuid,jsonb)'::regprocedure,
        $a$set situacao='confirmada',alvos=ids$a$, $b$set area_confirmada=v-array['opcoes','custos'],situacao='confirmada',alvos=ids$b$),
    ('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure,
        $a$retardado boolean;$a$, $b$retardado boolean; plano jsonb;$b$),
    ('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure,
        $a$select distinct value::uuid from jsonb_array_elements_text(p_dados->'alvos')$a$,
        $b$select distinct value::uuid from jsonb_array_elements_text(p_dados->'alvos') order by 1$b$),
    ('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure,
        $a$-- O mestre confirmou a exposição$a$,
        $b$if p_dados->'manual_elemental' is distinct from 'true'::jsonb then
            plano:=rpg9.plano_elemental(a,ids,p_dados);
            if (p_dados?'revisao_elemental' or plano->'itens'<>'[]') and
                p_dados->>'revisao_elemental' is distinct from plano->>'revisao' then
                raise exception 'Revise as interações elementais e confirme a prévia atual.';
            end if;
        end if;
        -- O mestre confirmou a exposição$b$),
    ('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure,
        $a$dano_tipificado := retardado or$a$, $b$dano_tipificado := coalesce(plano->'danos'<>'{}',false) or retardado or$b$),
    ('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure,
        $a$delta := rpg9.dano_por_tipo(p_sala,ids[1],a.consequencia->'etiquetas_dano',bruto);$a$,
        $b$delta := coalesce((plano->'danos'->>ids[1]::text)::int,rpg9.dano_por_tipo(p_sala,ids[1],a.consequencia->'etiquetas_dano',bruto));$b$),
    ('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure,
        $a$else rpg9.dano_por_tipo(p_sala,alvo,a.consequencia->'etiquetas_dano',bruto) end;$a$,
        $b$else coalesce((plano->'danos'->>alvo::text)::int,rpg9.dano_por_tipo(p_sala,alvo,a.consequencia->'etiquetas_dano',bruto)) end;$b$),
    ('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure,
        $a$perform rpg9.consequencias_do_uso(a,ids,p_dados);$a$,
        $b$perform rpg9.consequencias_do_uso(a,ids,p_dados);
        perform rpg9.executar_elementos(a,plano);$b$),
    -- O dano retardado já dispara receber_dano em aplicar_ajustes_do_efeito.
    ('rpg9.gatilhos_acao()'::regprocedure,
        $a$if coalesce((new.dados->'dano_por_alvo'$a$,
        $b$if not (new.dados?'elemental_agendado') and coalesce((new.dados->'dano_por_alvo'$b$),
    ('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure,
        $a$perform rpg9.controlar_efeito(p_sala,'dano_agendado'$a$,
        $b$if plano->'itens'<>'[]' then a.dados:=a.dados||'{"elemental_agendado":true}'; end if;
                    perform rpg9.controlar_efeito(p_sala,'dano_agendado'$b$),
    ('rpg9.desfecho_do_uso(uuid,rpg9.testes_direcionados,boolean)'::regprocedure,
        $a$if regra is null then$a$, $b$if teste.regra?'elemental' and regra?'remover_condicao' then
        perform rpg9.encerrar_condicao_alvo(c,teste.ficha_id)
        from rpg9.efeitos_ativos_da_ficha(sala,teste.ficha_id) c
        where c.id=(select x.id from rpg9.efeitos_ativos_da_ficha(sala,teste.ficha_id) x
            where x.carta_id is null and x.cena_id is not distinct from rpg9.cena_atual()
                and (x.cena_id is not null or x.sessao_origem is not distinct from rpg9.sessao_ativa(sala))
                and x.restricoes->'tipo_condicao'=regra->'remover_condicao' order by x.numero limit 1);
        return '';
    end if;
    if teste.regra?'elemental' and regra#>'{restricoes,tipo_condicao}' is not null and exists(
        select from rpg9.efeitos_ativos_da_ficha(sala,teste.ficha_id) c where c.cena_id is not distinct from rpg9.cena_atual()
            and c.restricoes->'tipo_condicao'=regra#>'{restricoes,tipo_condicao}') then return ''; end if;
    if regra is null then$b$),
    ('rpg9.desfecho_do_uso(uuid,rpg9.testes_direcionados,boolean)'::regprocedure,
        $a$select e.numero into numero$a$, $b$if teste.regra?'elemental' and regra->'publico' is distinct from 'true'::jsonb then return ''; end if;
    select e.numero into numero$b$)
    loop
        codigo:=pg_get_functiondef(alvo);
        if strpos(codigo,antes)=0 then raise exception 'Confira o motor % em %',alvo,antes; end if;
        execute replace(codigo,antes,depois);
    end loop;
end $integrar$;
revoke all on function rpg9.validar_elemental(jsonb),rpg9.ambiente_elemental(public.salas),
    rpg9.ponto_elemental(jsonb,int,int),rpg9.fontes_elementais(rpg9.acoes_cartas,uuid[],uuid),
    rpg9.fila_elemental(rpg9.acoes_cartas,uuid,jsonb,jsonb,jsonb,jsonb,jsonb,int),
    rpg9.plano_elemental(rpg9.acoes_cartas,uuid[],jsonb),rpg9.executar_elementos(rpg9.acoes_cartas,jsonb),
    rpg9.operar_elementos(public.salas,uuid,jsonb) from public,anon,authenticated;
