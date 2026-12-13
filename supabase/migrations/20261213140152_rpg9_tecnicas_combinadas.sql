-- Etapa 29. O bloqueio da sala em acesso(..., true) serializa as decisões
-- com mudanças de turno, elenco e controle feitas pelos RPCs da mesa.
create table rpg9.tecnicas (
    id uuid primary key, sala_id uuid not null references public.salas on delete cascade,
    nome text not null, resumo text not null, ativa boolean not null, revisao int not null,
    cartas uuid[] not null, adicionais jsonb not null
);
create index tecnicas_sala on rpg9.tecnicas(sala_id);
create table rpg9.duplas (
    id uuid primary key, sala_id uuid not null references public.salas on delete cascade,
    cena_id uuid not null references rpg9.cenas on delete cascade, sessao_id uuid,
    tecnica uuid not null references rpg9.tecnicas on delete cascade, autor uuid not null,
    fichas uuid[] not null, mira uuid not null, faces int not null, turno int not null,
    conta boolean not null, rodada_cena int not null, situacao text not null default 'pendente',
    revisao int not null default 1, versoes int[] not null default '{1,1}',
    aceites jsonb not null default '{}', criada_em timestamptz not null default now()
);
create index duplas_pendentes on rpg9.duplas(cena_id,criada_em) where situacao='pendente';
alter table rpg9.tecnicas enable row level security;
alter table rpg9.duplas enable row level security;
revoke all on rpg9.tecnicas,rpg9.duplas from public,anon,authenticated;

-- Um único corpo para os usos normais, táticos e combinados. O parâmetro
-- adicional é privado e construído a partir da técnica armazenada no servidor.
do $motor$
declare
    motor text:=pg_get_functiondef('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,int,boolean,uuid,uuid,uuid[])'::regprocedure);
    antes text; depois text;
begin
    for antes,depois in values
      ('destinos uuid[])','destinos uuid[], dupla jsonb)'),
      ('    v_reservado :=', $m$
        if dupla is not null then
            v_custos:=dupla->'reservas';
            for parcela in select * from jsonb_each_text(v_custos) loop
                perform rpg9.saldo_reserva(v_ficha.forcas,parcela.key,parcela.value::int);
            end loop;
            if v_mesa.turnos_ativos then v_custo:=(dupla->>'pa')::int; end if;
        end if;
        v_reservado :=$m$),
      ($a$return jsonb_build_object('pa',v_custo);$a$,$b$if dupla is null then return jsonb_build_object('pa',v_custo); end if;
            return jsonb_build_object('pa',v_custo,'reservas',v_custos);$b$),
      ('        v_resumo := regexp_replace', $m$
        if dupla->'apoio'='true' then
            perform rpg9.disparar_gatilhos(p_sala.id,'usar',proposta::text||'/apoio',v_ficha.id,v_carta.id,destinos[1]);
        else
        v_resumo := regexp_replace$m$),
      ('        destino:=case when v_aparar', $m$
        end if;
        destino:=case when v_aparar$m$),
      ($a$v_ficha.nome,v_carta.nome,$a$,$b$v_ficha.nome,coalesce(dupla->>'nome',v_carta.nome),$b$),
      ($a$jsonb_build_object('PA',coalesce(v_custo_carta,0))||case when v_aparar$a$,
       $b$jsonb_build_object('PA',coalesce(case when dupla is not null then v_custo else v_custo_carta end,0))||case when dupla is not null then v_custos when v_aparar$b$),
      ('    if p_defesa_dir then return v_dados;', $m$
        if dupla is not null then return jsonb_build_object('pa',v_custo,'reservas',v_custos); end if;
        if p_defesa_dir then return v_dados;$m$)
    loop
        if strpos(motor,antes)=0 then raise exception 'Confira a integração de técnicas com o motor: %',antes; end if;
        motor:=replace(motor,antes,depois);
    end loop;
    execute motor;
end $motor$;
create or replace function rpg9.usar_cartas_interno(p_sala public.salas,p_dados jsonb,p_defesa_dir boolean,p_faces int,
    previa boolean,autor_uso uuid,proposta uuid,destinos uuid[]) returns jsonb language sql set search_path='' as $$
    select rpg9.usar_cartas_interno(p_sala,p_dados,p_defesa_dir,p_faces,previa,autor_uso,proposta,destinos,null)
$$;

-- Reutiliza a mesma geometria inclusive para propriedades elementais na
-- interseção de duas áreas. Áreas táticas anteriores têm uma única forma.
do $area$
declare
    corpo text:=pg_get_functiondef('rpg9.ponto_elemental(jsonb,int,int)'::regprocedure);
    trecho text:='(y-oy)*uy) from u';
begin
    if strpos(corpo,trecho)=0 then raise exception 'Confira a geometria elemental.'; end if;
    execute replace(corpo,trecho,$a$(y-oy)*uy) and not exists(
        select from jsonb_array_elements(v->'limites_dupla') j where not rpg9.ponto_elemental(j,x,y)) from u$a$);
end $area$;

create function rpg9.controlador_dupla(s public.salas,f uuid) returns uuid language sql stable set search_path='' as $$
    select case when k.tipo='npc' then s.mestre_id else k.dono_id end
    from rpg9.fichas k where k.id=f and k.sala_id=s.id and k.tipo in ('npc','jogador')
$$;

create function rpg9.salvar_tecnica(s public.salas,d jsonb) returns void language plpgsql set search_path='' as $$
declare
    id_ uuid:=(d->>'id')::uuid; nome_ text:=trim(d->>'nome'); resumo_ text:=trim(d->>'resumo');
    cartas_ uuid[]:=array(select value::uuid from jsonb_array_elements_text(d->'cartas'));
    adicionais_ jsonb:=d->'adicionais'; custo jsonb;
begin
    if s.mestre_id is distinct from auth.uid() then raise exception 'Somente o mestre edita técnicas.'; end if;
    if coalesce(length(nome_),0) not between 1 and 80 or coalesce(length(resumo_),0) not between 1 and 500
        or cardinality(cartas_)<>2 or exists(select from unnest(cartas_) i where not exists(
            select from rpg9.cartas k where k.sala_id=s.id and k.id=i and (k.estrutural is null or k.estrutural='habilidade')))
        or jsonb_typeof(adicionais_) is distinct from 'array' or jsonb_array_length(adicionais_)<>2
        then raise exception 'Informe nome, desfecho e as duas contribuições.'; end if;
    for custo in select value from jsonb_array_elements(adicionais_) loop
        if jsonb_typeof(custo) is distinct from 'object' or exists(select from jsonb_each_text(custo)
            where key not in ('PA','FV','FM','FE') or value is null or value !~ '^[0-9]{1,3}$')
            then raise exception 'Adicionais devem ser inteiros de 0 a 999.'; end if;
    end loop;
    if (d->>'revisao')::int=0 then
        insert into rpg9.tecnicas values(id_,s.id,nome_,resumo_,d->'ativa'='true',1,cartas_,adicionais_);
    else
        update rpg9.tecnicas set nome=nome_,resumo=resumo_,ativa=d->'ativa'='true',cartas=cartas_,
            adicionais=adicionais_,revisao=revisao+1 where id=id_ and sala_id=s.id and revisao=(d->>'revisao')::int;
        if not found then raise exception 'Reabra a técnica atual.'; end if;
        update rpg9.duplas set aceites='{}',revisao=revisao+1 where tecnica=id_ and situacao='pendente';
    end if;
end $$;

-- Todos os pinos citados na proposta devem ser públicos no contexto atual.
-- Cada geometria parte da ficha que contribui com aquela carta.
create function rpg9.mira_dupla(s public.salas,p rpg9.duplas,t rpg9.tecnicas) returns jsonb
language plpgsql stable set search_path='' as $$
declare
    candidatos uuid[]; dentro uuid[]; area jsonb; areas jsonb:='[]'; v jsonb;
    tat rpg9.propostas_taticas; regra jsonb; i int;
begin
    if not t.ativa then raise exception 'Técnica desativada.'; end if;
    if exists(select from unnest(p.fichas||p.mira) id where not exists(select from rpg9.pinos_contexto(s.id) q
        where q.ficha_id=id and q.visivel and rpg9.alvo_de_ataque(s,id))) then
        raise exception 'Participante ou alvo indisponível nesta cena.'; end if;
    select q.x,q.y into strict tat.x,tat.y from rpg9.pinos_contexto(s.id) q where q.ficha_id=p.mira;
    tat.cena_id:=p.cena_id; tat.faces:=p.faces; tat.id:=p.id;
    for i in 1..2 loop
        select k.tatica into regra from rpg9.cartas k join rpg9.cenas c on c.id=p.cena_id and c.tatica is not null
            where k.id=t.cartas[i] and k.sala_id=s.id;
        if regra is null then continue; end if;
        tat.uso:=jsonb_build_object('ficha_id',p.fichas[i],'acoes',jsonb_build_array(jsonb_build_object('id',t.cartas[i])));
        v:=rpg9.previa_tatica(s,tat);
        if v->'fora'='true' then raise exception 'Mira fora do alcance da contribuição.'; end if;
        select array(select (j->>'id')::uuid from jsonb_array_elements(v->'opcoes') j
            where j->'dentro'='true' and not (j->>'id')::uuid=any(p.fichas)
            and (regra->>'forma'<>'ponto' or j->>'id'=p.mira::text) order by 1) into dentro;
        candidatos:=case when candidatos is null then dentro else array(select unnest(candidatos) intersect select unnest(dentro) order by 1) end;
        area:=v-array['custos','opcoes','revisao','pa'];
        areas:=areas||jsonb_build_array(area);
    end loop;
    candidatos:=coalesce(candidatos,array[p.mira]);
    if cardinality(candidatos)=0 then raise exception 'Nenhum alvo elegível na área conjunta.'; end if;
    return jsonb_build_object('alvos',to_jsonb(candidatos),'areas',areas);
end $$;

-- A prévia roda numa subtransação desfeita pelo chamador, inclusive exceções
-- de condição consumidas pelo motor. Nenhum parâmetro de custo vem do jogador.
create function rpg9.contribuir(s public.salas,p rpg9.duplas,t rpg9.tecnicas,i int,geometria jsonb,reagir boolean,previa boolean)
returns jsonb language plpgsql set search_path='' as $$
declare
    f rpg9.fichas; k rpg9.cartas; ator uuid; uso jsonb; a jsonb; custo jsonb; resultado jsonb;
    ids uuid[]:=array(select value::uuid from jsonb_array_elements_text(geometria->'alvos'));
begin
    select * into strict f from rpg9.fichas where id=p.fichas[i] and sala_id=s.id for no key update;
    select * into strict k from rpg9.cartas where id=t.cartas[i] and sala_id=s.id for share;
    ator:=rpg9.controlador_dupla(s,f.id);
    if ator is null or not exists(select from public.participantes where sala_id=s.id and usuario_id=ator)
        or (f.tipo='jogador' and (not f.formacao_confirmada or not rpg9.participa_cena(s.id,ator)))
        then raise exception 'Controlador ou ficha indisponível.'; end if;
    if ator<>s.mestre_id and exists(select from rpg9.testes_direcionados td join rpg9.fichas j on j.id=td.ficha_id
        where td.sala_id=s.id and td.chat_id is not distinct from rpg9.chat_atual(s.id) and td.resolvido_em is null
        and j.dono_id=ator and j.tipo='jogador' and rpg9.ficha_na_cena(s.id,j.id) and not td.regra?'teste_dialogo')
        then raise exception 'Resolva primeiro o teste pendente no chat.'; end if;
    a:=jsonb_build_object('id',k.id,'revisao',k.revisao,'rolar',k.rolar_acerto or k.faixas is not null);
    if k.uso->>'recarga'='pessoa_dia' then
        if cardinality(ids)<>1 then raise exception 'A recarga por pessoa exige um único alvo.'; end if;
        a:=a||jsonb_build_object('pessoa_recarga',ids[1]);
    end if;
    if (i=1 or k.defesa_estrutural is not null) and k.rolar_acerto and coalesce(k.uso->'consequencia','{}')<>'{}' then
        a:=a||jsonb_build_object('alvo_id',ids[1],'atributo_defesa',coalesce(k.defesa_estrutural,k.uso->>'defesa_alvo','A'));
    end if;
    uso:=jsonb_build_object('ficha_id',f.id,'revisao',f.revisao,'turno',p.turno,'sessao_id',p.sessao_id,
        'turnos_ativos',p.conta,'cena_acoes',p.rodada_cena,'acoes',jsonb_build_array(a),'reagir',reagir);
    custo:=t.adicionais->(i-1);
    s.turno_usuario:=rpg9.vez_da_cena(s);
    resultado:=rpg9.usar_cartas_interno(s,uso,false,p.faces,previa,ator,p.id,ids,
        jsonb_build_object('apoio',i=2,'nome',t.nome,'pa',coalesce((custo->>'PA')::int,0),'reservas',custo-'PA'));
    return resultado||jsonb_build_object('carta',k.nome,'versao_carta',k.revisao,'reagir',reagir,'controlador',ator);
end $$;

create function rpg9.cotar_dupla(s public.salas,p rpg9.duplas,t rpg9.tecnicas,i int,g jsonb,reagir boolean)
returns jsonb language plpgsql set search_path='' as $$
declare v jsonb;
begin
    begin
        v:=rpg9.contribuir(s,p,t,i,g,reagir,true);
        raise sqlstate 'Z0029';
    exception when sqlstate 'Z0029' then null; end;
    return v;
end $$;

create function rpg9.painel_duplas(s public.salas,cena uuid) returns jsonb language sql stable set search_path='' as $$
    select jsonb_build_object(
        'tecnicas',coalesce((select jsonb_agg(jsonb_build_object('id',t.id,'nome',t.nome,'resumo',t.resumo)
            ||case when s.mestre_id=auth.uid() then to_jsonb(t)-'sala_id' else '{}'::jsonb end order by t.nome,t.id)
            from rpg9.tecnicas t where t.sala_id=s.id and (s.mestre_id=auth.uid() or t.ativa)),'[]'),
        'propostas',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'nome',t.nome,'revisao',p.revisao,
            'aceites',jsonb_build_array(p.aceites?'1',p.aceites?'2'),'faces',p.faces,
            'pode_editar',s.mestre_id=auth.uid() or p.autor=auth.uid(),'versoes',p.versoes,
            'papeis',array(select i from generate_series(1,2) i where rpg9.controlador_dupla(s,p.fichas[i])=auth.uid()))
            order by p.criada_em) from rpg9.duplas p join rpg9.tecnicas t on t.id=p.tecnica where p.sala_id=s.id
            and p.cena_id=cena and p.situacao='pendente' and (s.mestre_id=auth.uid()
            or auth.uid() in (rpg9.controlador_dupla(s,p.fichas[1]),rpg9.controlador_dupla(s,p.fichas[2])))),'[]'))
$$;

alter table rpg9.duplas add column escolhidos uuid[];

create function rpg9.operar_dupla(s public.salas,cena uuid,d jsonb) returns jsonb language plpgsql set search_path='' as $$
declare
    op text:=d->>'op'; mestre boolean:=s.mestre_id=auth.uid(); chave uuid:=(d->>'id')::uuid;
    p rpg9.duplas; t rpg9.tecnicas; m rpg9.mesas:=rpg9.mesa_da_cena(s.id); c rpg9.cenas;
    i int; papel int:=(d->>'papel')::int; g jsonb; base jsonb; custo jsonb; recibo jsonb; assinatura text;
    ids uuid[]; todos uuid[]; nomes jsonb; cotacoes jsonb:='{}'; retorno jsonb; alterou boolean:=false;
    reagir boolean:=coalesce((d->>'reagir')::boolean,false);
begin
    select * into c from rpg9.cenas where id=cena and sala_id=s.id and estado='aberta'
        and sessao_id is not distinct from rpg9.sessao_ativa(s.id) for share;
    if not found or (not mestre and not rpg9.participa_cena(s.id,auth.uid())) then raise exception 'Abra uma cena ativa da sessão.'; end if;
    if op='salvar' then
        perform rpg9.salvar_tecnica(s,d);
    else
        select * into p from rpg9.duplas where sala_id=s.id and cena_id=cena and id=chave for update;
        if found then
            if not mestre and auth.uid() is distinct from rpg9.controlador_dupla(s,p.fichas[1])
                and auth.uid() is distinct from rpg9.controlador_dupla(s,p.fichas[2]) then raise exception 'Proposta indisponível.'; end if;
            if op='propor' or p.situacao<>'pendente' then return jsonb_build_object('situacao',p.situacao); end if;
            if p.revisao is distinct from (d->>'revisao')::int then raise exception 'A proposta mudou. Reabra a revisão.'; end if;
        elsif op='propor' then
            p.id:=chave; p.sala_id:=s.id; p.cena_id:=cena; p.sessao_id:=m.sessao_ativa_id; p.autor:=auth.uid();
            p.faces:=m.faces_dado; p.turno:=m.turno; p.conta:=m.turnos_ativos; p.rodada_cena:=m.cena_acoes;
            p.revisao:=1;
        else raise exception 'Proposta indisponível.'; end if;
        if op in ('recusar','cancelar','retirar') then
            if op='cancelar' and not mestre and p.autor<>auth.uid() then raise exception 'Somente o proponente ou mestre cancela.'; end if;
            if op in ('recusar','retirar') and (coalesce(papel,0) not between 1 and 2
                or rpg9.controlador_dupla(s,p.fichas[papel]) is distinct from auth.uid()) then raise exception 'Responda pela própria ficha.'; end if;
            if op='retirar' then
                if p.versoes[papel] is distinct from (d->>'versao')::int then raise exception 'Reabra a contribuição atual.'; end if;
                update rpg9.duplas set aceites=aceites-papel::text,versoes[papel]=versoes[papel]+1 where id=p.id;
            else
                update rpg9.duplas set situacao=case when op='recusar' then 'recusada' else 'cancelada' end where id=p.id;
            end if;
        else
            if p.turno<>m.turno or p.conta<>m.turnos_ativos or p.rodada_cena<>m.cena_acoes
                or p.sessao_id is distinct from m.sessao_ativa_id then raise exception 'Turno, cena ou sessão mudou. Cancele e proponha novamente.'; end if;
            if op in ('propor','editar') then
                if op='editar' and not mestre and p.autor<>auth.uid() then raise exception 'Somente o proponente ou mestre altera a proposta.'; end if;
                p.fichas:=array(select value::uuid from jsonb_array_elements_text(d->'fichas'));
                p.mira:=(d->>'mira')::uuid; p.tecnica:=(d->>'tecnica')::uuid;
                p.escolhidos:=case when d?'alvos' then array(select distinct value::uuid from jsonb_array_elements_text(d->'alvos') order by 1) end;
                if cardinality(p.fichas)<>2 or p.fichas[1]=p.fichas[2] or p.mira=any(p.fichas)
                    or array_position(p.fichas,null) is not null or p.mira is null then raise exception 'Escolha duas fichas diferentes e outro alvo.'; end if;
                if not mestre and auth.uid() is distinct from rpg9.controlador_dupla(s,p.fichas[1])
                    and auth.uid() is distinct from rpg9.controlador_dupla(s,p.fichas[2]) then raise exception 'Inclua sua própria ficha.'; end if;
            end if;
            select * into strict t from rpg9.tecnicas where id=p.tecnica and sala_id=s.id and (ativa or mestre);
            g:=rpg9.mira_dupla(s,p,t);
            todos:=array(select value::uuid from jsonb_array_elements_text(g->'alvos'));
            ids:=coalesce(p.escolhidos,todos);
            if cardinality(ids)=0 or array_position(ids,null) is not null or not ids<@todos then raise exception 'Reveja os alvos disponíveis.'; end if;
            g:=jsonb_set(g,'{alvos}',to_jsonb(ids));
            select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome) order by f.nome,f.id) into nomes
                from rpg9.fichas f where f.id=any(ids);
            base:=jsonb_build_object('id',p.id,'revisao',p.revisao,'tecnica',t.id,'versao',t.revisao,'fichas',p.fichas,
                'mira',p.mira,'geometria',g,'faces',p.faces,'controladores',jsonb_build_array(
                    rpg9.controlador_dupla(s,p.fichas[1]),rpg9.controlador_dupla(s,p.fichas[2])),
                'cartas',array(select k.revisao from unnest(t.cartas) with ordinality u(id,n) join rpg9.cartas k on k.id=u.id order by n));
            assinatura:=md5(base::text);
            if op='propor' then
                insert into rpg9.duplas(id,sala_id,cena_id,sessao_id,tecnica,autor,fichas,mira,faces,turno,conta,rodada_cena,escolhidos)
                    values(p.id,s.id,cena,p.sessao_id,t.id,p.autor,p.fichas,p.mira,p.faces,p.turno,p.conta,p.rodada_cena,p.escolhidos);
            elsif op='editar' then
                update rpg9.duplas set fichas=p.fichas,mira=p.mira,tecnica=t.id,escolhidos=p.escolhidos,revisao=revisao+1,aceites='{}' where id=p.id;
            elsif op='inspecionar' then
                return jsonb_build_object('tecnica',t.id,'resumo',t.resumo,'fichas',p.fichas,'mira',p.mira,'alvos',nomes,
                    'participantes',array(select f.nome from unnest(p.fichas) with ordinality u(id,n)
                        join rpg9.fichas f on f.id=u.id order by n),'faces',p.faces);
            elsif op in ('ver','aceitar') then
                if coalesce(papel,0) not between 1 and 2 or rpg9.controlador_dupla(s,p.fichas[papel]) is distinct from auth.uid()
                    then raise exception 'Responda pela própria ficha.'; end if;
                if op='aceitar' and p.versoes[papel] is distinct from (d->>'versao')::int then
                    if p.aceites->papel::text->>'token'=d->>'token' then return '{"situacao":"aceita"}'; end if;
                    raise exception 'Reabra a contribuição atual.'; end if;
                custo:=rpg9.cotar_dupla(s,p,t,papel,g,reagir);
                recibo:=jsonb_build_object('custo',custo,'base',assinatura,'token',md5(assinatura||custo::text||p.versoes[papel]::text));
                if op='ver' then
                    return (custo-'controlador')||jsonb_build_object('token',recibo->'token','versao',p.versoes[papel],
                        'ficha',(select nome from rpg9.fichas where id=p.fichas[papel]),'alvos',nomes,'resumo',t.resumo,'faces',p.faces);
                end if;
                if recibo->>'token' is distinct from d->>'token' then raise exception 'Custo ou proposta mudou. Revise e confirme novamente.'; end if;
                if exists(select from jsonb_each(p.aceites) where value->>'base'<>assinatura
                    or (key=papel::text and value->'custo'<>custo)) then
                    update rpg9.duplas set aceites='{}',revisao=revisao+1 where id=p.id;
                    retorno:='{"rever":true}';
                else
                    update rpg9.duplas set aceites=aceites||jsonb_build_object(papel::text,recibo),
                        versoes[papel]=versoes[papel]+1 where id=p.id;
                end if;
            elsif op='executar' then
                if not mestre then raise exception 'Somente o mestre executa a técnica.'; end if;
                for i in 1..2 loop
                    recibo:=p.aceites->i::text;
                    if recibo is null then raise exception 'Aguardando os dois aceites.'; end if;
                    custo:=rpg9.cotar_dupla(s,p,t,i,g,(recibo#>>'{custo,reagir}')::boolean);
                    cotacoes:=cotacoes||jsonb_build_object(i::text,custo);
                    alterou:=alterou or recibo->>'base'<>assinatura or custo<>recibo->'custo';
                end loop;
                if alterou then
                    update rpg9.duplas set aceites='{}',revisao=revisao+1 where id=p.id;
                    retorno:='{"rever":true}';
                else
                    -- Mesmo registro tático utilizado pelas consequências e fontes elementais.
                    insert into rpg9.propostas_taticas(id,sala_id,cena_id,autor,uso,x,y,faces,situacao,alvos,area_confirmada)
                        select p.id,s.id,cena,p.autor,jsonb_build_object('ficha_id',p.fichas[1]),q.x,q.y,p.faces,'confirmada',ids,(g#>'{areas,0}')||jsonb_build_object('limites_dupla',(g->'areas')-0)
                        from rpg9.pinos_contexto(s.id) q where q.ficha_id=p.mira;
                    for i in reverse 2..1 loop
                        custo:=rpg9.contribuir(s,p,t,i,g,(cotacoes->i::text->>'reagir')::boolean,false);
                        if custo<>cotacoes->i::text then raise exception 'O custo mudou durante a ação. Revise a proposta.'; end if;
                    end loop;
                    perform rpg9.publicar_dado(s.id,format('%s · %s e %s · %s · d%s',t.nome,
                        (select nome from rpg9.fichas where id=p.fichas[1]),(select nome from rpg9.fichas where id=p.fichas[2]),
                        (select string_agg(j->>'nome',', ') from jsonb_array_elements(nomes) j),p.faces));
                    update rpg9.duplas set situacao='executada' where id=p.id;
                    retorno:='{"situacao":"executada"}';
                end if;
            else raise exception 'Operação de técnica desconhecida.'; end if;
        end if;
    end if;
    perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true);
    return coalesce(retorno,'{}');
end $$;

do $integrar$
declare
    codigo text:=pg_get_functiondef('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure);
    antes text; depois text;
begin
    for antes,depois in values
      ($a$in ('rpg9_elementos',$a$,$b$in ('rpg9_dupla','rpg9_elementos',$b$),
      ($a$when 'rpg9_elementos' then$a$,$b$when 'rpg9_dupla' then resultado:=rpg9.operar_dupla(s,p_cena,p_dados);
      when 'rpg9_elementos' then$b$),
      ($a$'propostas_taticas',rpg9.fila_tatica(s,p_cena),$a$,$b$'duplas',rpg9.painel_duplas(s,p_cena),
                  'propostas_taticas',rpg9.fila_tatica(s,p_cena),$b$)
    loop
        if strpos(codigo,antes)=0 then raise exception 'Confira a integração de cena.'; end if;
        codigo:=replace(codigo,antes,depois);
    end loop;
    execute codigo;
end $integrar$;
revoke all on function rpg9.usar_cartas_interno(public.salas,jsonb,boolean,int,boolean,uuid,uuid,uuid[],jsonb),
    rpg9.controlador_dupla(public.salas,uuid),rpg9.salvar_tecnica(public.salas,jsonb),
    rpg9.mira_dupla(public.salas,rpg9.duplas,rpg9.tecnicas),rpg9.contribuir(public.salas,rpg9.duplas,rpg9.tecnicas,int,jsonb,boolean,boolean),
    rpg9.cotar_dupla(public.salas,rpg9.duplas,rpg9.tecnicas,int,jsonb,boolean),
    rpg9.painel_duplas(public.salas,uuid),rpg9.operar_dupla(public.salas,uuid,jsonb) from public,anon,authenticated;
