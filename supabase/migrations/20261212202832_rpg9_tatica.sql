-- Etapa 27. Só cenas nomeadas com escala e ações configuradas entram no fluxo.
alter table rpg9.cenas add column tatica jsonb;
alter table rpg9.cartas add column tatica jsonb;
create table rpg9.propostas_taticas (
    id uuid primary key,
    sala_id uuid not null references public.salas on delete cascade,
    cena_id uuid not null references rpg9.cenas on delete cascade,
    autor uuid not null,
    uso jsonb not null,
    x integer not null check (x between 0 and 10000),
    y integer not null check (y between 0 and 10000),
    faces integer not null,
    situacao text not null default 'pendente' check (situacao in ('pendente','cancelada','confirmada')),
    alvos uuid[], excecao boolean, pa integer, criada_em timestamptz not null default now()
);
alter table rpg9.propostas_taticas enable row level security;
revoke all on rpg9.propostas_taticas from public,anon,authenticated;
create index propostas_taticas_cena on rpg9.propostas_taticas(cena_id,criada_em) where situacao='pendente';

-- Vetores em unidades da cena. A mira fixa o centro ou a direção, nunca o tamanho.
create function rpg9.na_area(regra jsonb, mx float8, my float8, dx float8, dy float8)
returns boolean language sql immutable strict set search_path='' as $$
    with v as (select sqrt(mx*mx+my*my) d, sqrt(dx*dx+dy*dy) r,
        mx*dx+my*dy produto, (regra->>'alcance')::float8 alcance,
        (regra->>'medida')::float8 medida, 1e-8::float8 margem)
    select case regra->>'forma'
        when 'ponto' then sqrt((dx-mx)^2+(dy-my)^2)<=margem
        when 'circulo' then sqrt((dx-mx)^2+(dy-my)^2)<=medida+margem
        when 'linha' then d>0 and produto>=-margem and produto<=(alcance+margem)*d
            and abs(mx*dy-my*dx)<=(medida/2+margem)*d
        when 'cone' then d>0 and r<=alcance+margem and produto+margem>=d*r*cosd(medida/2)
        else false end from v
$$;

-- Somente pinos já públicos. A lista nunca transporta reservas, condições ou fichas.
create function rpg9.previa_tatica(s public.salas, p rpg9.propostas_taticas)
returns jsonb language plpgsql stable set search_path='' as $$
declare
    escala jsonb;
    regra jsonb;
    origem uuid:=(p.uso->>'ficha_id')::uuid;
    o rpg9.pinos;
    ux float8; uy float8; mx float8; my float8; d float8;
    previa jsonb;
begin
    select c.tatica,k.tatica into escala,regra from rpg9.cenas c
        join rpg9.cartas k on k.sala_id=c.sala_id and k.id=(p.uso#>>'{acoes,0,id}')::uuid
        where c.id=p.cena_id and c.sala_id=s.id and c.id=rpg9.cena_atual();
    if escala is null or regra is null then raise exception 'A configuração tática mudou. Prepare outro uso.'; end if;
    select * into o from rpg9.pinos_contexto(s.id) where ficha_id=origem and visivel;
    if o.ficha_id is null or not rpg9.alvo_de_ataque(s,origem) then raise exception 'A origem precisa de um pino visível na cena.'; end if;
    ux:=(escala->>'largura')::float8/10000;
    uy:=(escala->>'altura')::float8/10000;
    mx:=(p.x-o.x)*ux; my:=(p.y-o.y)*uy; d:=sqrt(mx*mx+my*my);
    if d=0 and regra->>'forma' in ('linha','cone') then raise exception 'Indique uma direção a partir da origem.'; end if;
    select jsonb_build_object('id',p.id,'origem',origem,'ox',o.x,'oy',o.y,'x',p.x,'y',p.y,
        'escala',escala,'regra',regra,'faces',p.faces,'pa',p.pa,
        'custos',(select uso->'custo' from rpg9.cartas where id=(p.uso#>>'{acoes,0,id}')::uuid),'distancia',d,
        'fora',d>(regra->>'alcance')::float8+1e-8,
        'opcoes',coalesce(jsonb_agg(jsonb_build_object('id',q.ficha_id,'x',q.x,'y',q.y,'nome',f.nome,
            'dentro',rpg9.na_area(regra,mx,my,(q.x-o.x)*ux,(q.y-o.y)*uy)) order by q.ficha_id),'[]'))
    into previa from rpg9.pinos_contexto(s.id) q join rpg9.fichas f on f.sala_id=s.id and f.id=q.ficha_id
    where q.visivel and q.ficha_id<>origem and rpg9.alvo_de_ataque(s,q.ficha_id);
    return previa||jsonb_build_object('revisao',md5(previa::text));
end $$;

-- Estende o único motor por parâmetros internos. O cliente nunca fornece o autor
-- nem a lista final ao caminho antigo. O uso normal delega com parâmetros nulos.
do $motor$
declare
    motor text:=pg_get_functiondef('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)'::regprocedure);
    gatilho text:=pg_get_functiondef('rpg9.gatilhos_acao()'::regprocedure);
    pos text:='        destino:=case when v_aparar';
    fim text:='    if p_defesa_dir then return v_dados; end if;';
begin
    if strpos(motor,pos)=0 or strpos(motor,fim)=0 or strpos(motor,'previa boolean)')=0
        or strpos(gatilho,'if tg_op=''INSERT'' then')=0 then raise exception 'Confira o motor de ações.'; end if;
    motor:=replace(motor,'previa boolean)','previa boolean, autor_uso uuid, proposta uuid, destinos uuid[])');
    motor:=replace(motor,'auth.uid()','autor_uso');
    motor:=replace(motor,'        insert into rpg9.acoes_cartas', $antes$
        if proposta is not null then
            v_dados:=v_dados||jsonb_build_object('proposta_tatica',proposta);
            if alvo is null then v_dados:=v_dados||jsonb_build_object('alvos_taticos',destinos); end if;
        end if;
        insert into rpg9.acoes_cartas$antes$);
    motor:=replace(motor,pos,$depois$
        -- Mesma rolagem. Cada defesa tem sua própria resolução, sem novo uso.
        if proposta is not null and alvo is not null then
            insert into rpg9.acoes_cartas(sala_id,cena_id,sessao_id,turno,ficha_id,carta_id,personagem,nome,
                custo,dados,consequencia,situacao,alvejado_id,atributo_defesa)
            select p_sala.id,rpg9.cena_atual(),v_mesa.sessao_ativa_id,v_mesa.turno,v_ficha.id,v_carta.id,
                v_ficha.nome,v_carta.nome,'{}',v_dados||jsonb_build_object('reacao',false,'desdobramento',true,
                'alvo_direcionado',f.nome),v_consequencia,'pendente',f.id,atributo_defesa
            from rpg9.fichas f where f.sala_id=p_sala.id and f.id=any(destinos) and f.id<>alvo;
        end if;
$depois$||pos);
    motor:=replace(motor,fim,fim||$chat$
    if proposta is not null then
        return rpg9.publicar_cartas(p_sala.id,v_ficha.id,p_dados->'acoes',
            format('%s · %s · %s%s',v_ficha.nome,v_carta.nome,
                (select string_agg(f.nome,', ' order by f.nome) from rpg9.fichas f where f.id=any(destinos)),
                case when alvo is not null then ' · Acerto '||(v_dados->>'acerto')||' · Aguardando defesa'
                     when v_consequencia<>'{}' then ' · Consequência pendente' else ' · Uso registrado' end));
    end if;
$chat$);
    execute motor;
    execute replace(gatilho,'if tg_op=''INSERT'' then',$g$if tg_op='INSERT' then
        if new.dados?'desdobramento' then return null; end if;$g$);
end $motor$;

create or replace function rpg9.usar_cartas_interno(p_sala public.salas,p_dados jsonb,p_defesa_dir boolean,p_faces integer,previa boolean)
returns jsonb language plpgsql set search_path='' as $$
begin
    if not p_defesa_dir and not previa and exists(
        select from rpg9.cenas c join rpg9.cartas k on k.sala_id=c.sala_id
        join jsonb_array_elements(p_dados->'acoes') a on k.id=(a->>'id')::uuid
        where c.sala_id=p_sala.id and c.id=rpg9.cena_atual() and c.tatica is not null and k.tatica is not null)
    then raise exception 'Abra a prévia tática para esta ação.'; end if;
    return rpg9.usar_cartas_interno(p_sala,p_dados,p_defesa_dir,p_faces,previa,auth.uid(),null,null);
end $$;

-- Mantém o destino confirmado para ações sem ataque. Só um acerto aplica
-- consequências de uso único (usuário / escolha), mesmo com várias defesas.
do $efeitos$
declare
    aplicar text:=pg_get_functiondef('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure);
    responder text:=pg_get_functiondef('rpg9.responder_ataque(public.salas,jsonb)'::regprocedure);
    partes text:=pg_get_functiondef('rpg9.consequencias_do_uso(rpg9.acoes_cartas,uuid[],jsonb)'::regprocedure);
begin
    execute replace(aplicar,'if a.dados?''pessoa_recarga''',$a$
        if a.dados?'alvos_taticos' and (not ids @> array(select value::uuid from jsonb_array_elements_text(a.dados->'alvos_taticos'))
            or not ids <@ array(select value::uuid from jsonb_array_elements_text(a.dados->'alvos_taticos'))) then
            raise exception 'Use a lista confirmada pelo mestre.';
        end if;
        if a.dados?'proposta_tatica' and exists(select from unnest(ids) i where not exists(
            select from rpg9.pinos_contexto(p_sala) p where p.ficha_id=i and p.visivel)) then
            raise exception 'O alvo não está mais visível. Revele o pino ou dispense a consequência.';
        end if;
        if a.dados?'pessoa_recarga'$a$);
    responder:=replace(responder,'then ataque.personagem else', $n$and (not ataque.dados?'proposta_tatica'
        or exists(select from rpg9.pinos_contexto(p_sala.id) p where p.ficha_id=ataque.ficha_id and p.visivel))
        then ataque.personagem else$n$);
    execute replace(responder,'if resposta=''assumir'' then',$r$
    if ataque.dados?'proposta_tatica' and not exists(select from rpg9.pinos_contexto(p_sala.id) p
        where p.ficha_id=ficha.id and p.visivel) then raise exception 'Alvo indisponível.'; end if;
    if resposta='assumir' then$r$);
    execute replace(partes,'item := parte.value;',$i$item := parte.value;
        if acao.dados?'proposta_tatica' and item->>'alvo'<>'atingidos' and exists(
            select from rpg9.acoes_cartas outra where outra.sala_id=acao.sala_id and outra.id<>acao.id
            and outra.dados->>'proposta_tatica'=acao.dados->>'proposta_tatica' and outra.situacao='aplicada'
        ) then continue; end if;
        if acao.dados?'proposta_tatica' and item->>'alvo'='escolher' and exists(
            select from jsonb_array_elements_text(pedido->'alvos_independentes'->(parte.ordinality::text)) i
            where not exists(select from rpg9.pinos_contexto(acao.sala_id) p where p.visivel and p.ficha_id=i::uuid)
        ) then raise exception 'Escolha pinos visíveis para esta consequência.'; end if;$i$);
end $efeitos$;
create function rpg9.operar_tatica(s public.salas, cena uuid, d jsonb)
returns jsonb language plpgsql set search_path='' as $$
declare
    op text:=d->>'op';
    mestre boolean:=s.mestre_id=auth.uid();
    m rpg9.mesas:=rpg9.mesa_da_cena(s.id);
    p rpg9.propostas_taticas;
    k rpg9.cartas;
    a jsonb; r jsonb; v jsonb; acao jsonb;
    ids uuid[]; sugeridos uuid[]; elegiveis uuid[];
    id_pedido uuid:=(d->>'id')::uuid;
    medida numeric; alcance numeric;
    resultado jsonb:='{}';
    contra boolean;
begin
    perform pg_advisory_xact_lock(hashtextextended(s.id::text,704));
    if cena is null or not exists(select from rpg9.cenas where id=cena and sala_id=s.id
        and sessao_id is not distinct from m.sessao_ativa_id and estado='aberta')
        or (not mestre and not rpg9.participa_cena(s.id,auth.uid())) then raise exception 'Abra uma cena ativa da sessão.'; end if;
    if op is null then raise exception 'Escolha uma operação.'; end if;
    if not mestre and op not in ('propor','cancelar') then raise exception 'Controle reservado ao mestre.'; end if;
    if op='escala' then
        if d->'ativa'='true' then
            if coalesce((d->>'largura')::int,0) not between 1 and 200 or coalesce((d->>'altura')::int,0) not between 1 and 200
                then raise exception 'Use dimensões entre 1 e 200 unidades.'; end if;
            r:=jsonb_build_object('largura',(d->>'largura')::int,'altura',(d->>'altura')::int,'grade',coalesce(d->'grade'='true',false));
        end if;
        update rpg9.cenas set tatica=r where id=cena;
        update rpg9.propostas_taticas set situacao='cancelada' where cena_id=cena and situacao='pendente';
    elsif op='regra' then
        if d->>'forma'<>'nenhuma' then
            medida:=(d->>'medida')::numeric; alcance:=(d->>'alcance')::numeric;
            if d->>'forma' not in ('ponto','circulo','linha','cone') or coalesce(alcance,0) not between 0.01 and 300
                or (d->>'forma'<>'ponto' and coalesce(medida,0) not between 0.01 and
                    case when d->>'forma'='cone' then 180 else 300 end) then raise exception 'Confira forma, alcance e medida.'; end if;
            r:=jsonb_build_object('forma',d->>'forma','alcance',alcance,'medida',case when d->>'forma'='ponto' then 0 else medida end);
        end if;
        update rpg9.cartas set tatica=r,revisao=revisao+1 where sala_id=s.id and id=(d->>'carta')::uuid
            and (estrutural is null or estrutural='habilidade') and revisao=(d->>'revisao')::int;
        if not found then raise exception 'Confira a carta ou habilidade atual.'; end if;
    elsif op in ('propor','revisar','confirmar','cancelar') then
        select * into p from rpg9.propostas_taticas where sala_id=s.id and cena_id=cena and id=id_pedido
            and (autor=auth.uid() or mestre) for update;
        if found then
            if op='propor' or p.situacao<>'pendente' then return jsonb_build_object('id',p.id,'situacao',p.situacao); end if;
        elsif op='propor' then
            p.id:=id_pedido; p.autor:=auth.uid(); p.sala_id:=s.id; p.cena_id:=cena; p.faces:=m.faces_dado;
            p.x:=(d->>'x')::int; p.y:=(d->>'y')::int;
            if p.id is null or coalesce(p.x,-1) not between 0 and 10000 or coalesce(p.y,-1) not between 0 and 10000
                or jsonb_typeof(d#>'{uso,acoes}') is distinct from 'array' or jsonb_array_length(d#>'{uso,acoes}')<>1
                or (d#>>'{uso,cena_id}')::uuid is distinct from cena or d->'uso'?'reagir'
                then raise exception 'Escolha uma ação e uma mira válida nesta cena.'; end if;
            if octet_length((d->'uso')::text)>4096 then raise exception 'Confira os dados da ação.'; end if;
            p.uso:=d->'uso';
        else raise exception 'Proposta indisponível.'; end if;
        if op='cancelar' then
            update rpg9.propostas_taticas set situacao='cancelada' where id=p.id;
            resultado:=jsonb_build_object('situacao','cancelada');
        else
            a:=p.uso#>'{acoes,0}';
            s.turno_usuario:=rpg9.vez_da_cena(s);
            if not exists(select from public.participantes where sala_id=s.id and usuario_id=p.autor)
                or (p.autor<>s.mestre_id and not rpg9.participa_cena(s.id,p.autor))
                or not exists(select from rpg9.fichas where sala_id=s.id and id=(p.uso->>'ficha_id')::uuid
                    and (tipo='npc' or formacao_confirmada) and (p.autor=s.mestre_id or dono_id=p.autor))
                then raise exception 'Participação indisponível.'; end if;
            if p.autor<>s.mestre_id and exists(select from rpg9.testes_direcionados t join rpg9.fichas f on f.id=t.ficha_id
                where t.sala_id=s.id and t.chat_id is not distinct from rpg9.chat_atual(s.id) and t.resolvido_em is null
                and f.dono_id=p.autor and f.tipo='jogador' and rpg9.ficha_na_cena(s.id,f.id) and not (t.regra?'teste_dialogo'))
                then raise exception 'Resolva primeiro o teste pendente no chat.'; end if;
            select * into k from rpg9.cartas where sala_id=s.id and id=(a->>'id')::uuid and tatica is not null
                and revisao=(a->>'revisao')::int and (p.autor=s.mestre_id
                    or (estrutural='habilidade' and exists(select from rpg9.fichas f where f.id=(p.uso->>'ficha_id')::uuid
                        and origem_estrutural in (f.raca_id,f.arquetipo_id)))
                    or (basica and rpg9.pode_usar_basica(s.id,(p.uso->>'ficha_id')::uuid,id))
                    or exists(select from rpg9.vinculos b where b.ficha_id=(p.uso->>'ficha_id')::uuid and b.carta_id=(a->>'id')::uuid
                        and not b.no_monte and not b.descartada and rpg9.ficha_tem_carta(s.id,b.ficha_id,b.carta_id)));
            if not found then raise exception 'Ação indisponível. Confira a carta.'; end if;
            contra:=k.rolar_acerto and coalesce(k.uso->'consequencia','{}')<>'{}';
            v:=rpg9.previa_tatica(s,p);
            select array_agg((i->>'id')::uuid),array_agg((i->>'id')::uuid) filter(where i->'dentro'='true')
                into elegiveis,sugeridos from jsonb_array_elements(v->'opcoes') i;
            if op='revisar' then return v; end if;
            if op='confirmar' then
                if d->>'revisao' is distinct from v->>'revisao' then return v||'{"rever":true}'; end if;
                ids:=array(select distinct value::uuid from jsonb_array_elements_text(d->'alvos') order by 1);
                if cardinality(ids)=0 or elegiveis is null or not ids <@ elegiveis or array_position(ids,null) is not null
                    or (k.tatica->>'forma'='ponto' and cardinality(ids)<>1)
                    then raise exception 'Selecione alvos visíveis e elegíveis.'; end if;
                p.excecao:=v->'fora'='true' or not ids <@ coalesce(sugeridos,'{}');
                if p.excecao and d->'excecao' is distinct from 'true'::jsonb then raise exception 'Autorize a exceção de alcance ou área.'; end if;
            else
                if v->'fora'='true' and not mestre then raise exception 'Mira fora do alcance.'; end if;
                ids:=coalesce(sugeridos,elegiveis);
                if ids is null then raise exception 'Sem outros pinos visíveis para esta ação.'; end if;
            end if;
            if k.uso->>'recarga'='pessoa_dia' then
                if not coalesce((a->>'pessoa_recarga')::uuid=any(elegiveis),false) or
                    (op='confirmar' and ids is distinct from array[(a->>'pessoa_recarga')::uuid]) then
                    raise exception 'Selecione somente a pessoa atendida.'; end if;
                ids:=array[(a->>'pessoa_recarga')::uuid];
            end if;
            acao:=(a-'alvo_id')||jsonb_build_object('rolar',k.rolar_acerto or k.faixas is not null)
                ||case when contra then jsonb_build_object('alvo_id',ids[1],'atributo_defesa',
                    coalesce(k.defesa_estrutural,k.uso->>'defesa_alvo',a->>'atributo_defesa','A')) else '{}' end;
            if contra and acao->>'atributo_defesa' not in ('F','A','V','I','P','D','E','C','S') then raise exception 'Defesa inválida.'; end if;
            acao:=jsonb_set(p.uso,'{acoes,0}',acao);
            if op='propor' then
                -- Desfaz até o consumo de uma exceção de condição durante a conferência.
                begin
                    p.pa:=(rpg9.usar_cartas_interno(s,acao,false,p.faces,true,p.autor,p.id,ids)->>'pa')::integer;
                    raise sqlstate 'Z0027';
                exception when sqlstate 'Z0027' then null; end;
                insert into rpg9.propostas_taticas(id,sala_id,cena_id,autor,uso,x,y,faces,pa)
                    values(p.id,s.id,cena,p.autor,p.uso,p.x,p.y,p.faces,p.pa);
                resultado:=jsonb_build_object('id',p.id,'situacao','pendente');
            else
                perform rpg9.usar_cartas_interno(s,acao,false,p.faces,false,p.autor,p.id,ids);
                update rpg9.propostas_taticas set situacao='confirmada',alvos=ids,excecao=p.excecao where id=p.id;
                resultado:=jsonb_build_object('id',p.id,'situacao','confirmada');
            end if;
        end if;
    else raise exception 'Operação tática inválida.'; end if;
    perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true);
    return resultado;
end $$;

-- A projeção da fila só expõe nome, origem e identificador ao autor e ao mestre.
create function rpg9.fila_tatica(s public.salas,cena uuid)
returns jsonb language sql stable set search_path='' as $$
    select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'nome',k.nome,'personagem',f.nome,
        'bonus',p.uso#>>'{acoes,0,bonus}') order by p.criada_em),'[]')
    from rpg9.propostas_taticas p join rpg9.fichas f on f.id=(p.uso->>'ficha_id')::uuid
    join rpg9.cartas k on k.id=(p.uso#>>'{acoes,0,id}')::uuid
    where p.sala_id=s.id and p.cena_id=cena and p.situacao='pendente' and (s.mestre_id=auth.uid() or p.autor=auth.uid())
$$;
do $contexto$
declare
    pedido text:=pg_get_functiondef('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure);
    estado text:=pg_get_functiondef('rpg9.estado(uuid)'::regprocedure);
begin
    pedido:=replace(pedido,'''rpg9_operar'',''rpg9_alterar_cena''','''rpg9_tatica'',''rpg9_operar'',''rpg9_alterar_cena''');
    pedido:=replace(pedido,'when ''rpg9_operar'' then',$p$when 'rpg9_tatica' then resultado:=rpg9.operar_tatica(s,p_cena,p_dados);
      when 'rpg9_operar' then$p$);
    pedido:=replace(pedido,'''investigacao'',',$p$'tatica',(select tatica from rpg9.cenas where id=p_cena),
                  'propostas_taticas',rpg9.fila_tatica(s,p_cena),'investigacao',$p$);
    execute pedido;
    execute replace(estado,'''uso'',c.uso,''tem_foto''','''tatica'',c.tatica,''uso'',c.uso,''tem_foto''');
end $contexto$;
revoke all on function rpg9.na_area(jsonb,float8,float8,float8,float8), rpg9.previa_tatica(public.salas,rpg9.propostas_taticas),
    rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean,uuid,uuid,uuid[]),
    rpg9.operar_tatica(public.salas,uuid,jsonb), rpg9.fila_tatica(public.salas,uuid) from public,anon,authenticated;
