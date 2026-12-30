-- U05. O nome da linha é sempre público, inclusive no chat. A anotação interna
-- e os dois WebP ficam na mesma revisão do objeto, sem URL pública ou órfãos.
create function rpg9.zona_valida(z jsonb) returns boolean language sql immutable strict set search_path='' as $$
 select coalesce(jsonb_typeof(z)='object' and z-array['x','y','largura','altura','ordem','forma','destaque']='{}'
    and jsonb_typeof(z->'x')='number' and jsonb_typeof(z->'y')='number' and jsonb_typeof(z->'ordem')='number'
    and jsonb_typeof(z->'largura')='number' and jsonb_typeof(z->'altura')='number'
    and z->>'forma' in ('retangulo','elipse') and jsonb_typeof(z->'destaque')='boolean'
    and (z->>'x')::int between 0 and 10000 and (z->>'y')::int between 0 and 10000
    and (z->>'largura')::int between 1 and 10000 and (z->>'altura')::int between 1 and 10000
    and (z->>'ordem')::int between 0 and 9,false)
$$;
create function rpg9.webp_objeto(v jsonb) returns boolean language sql immutable strict set search_path='' as $$
 select jsonb_typeof(v)='string' and length(v#>>'{}') between 32 and 131072
    and (v#>>'{}') ~ '^UklGR[A-Za-z0-9+/]+={0,2}$' and substring(decode(v#>>'{}','base64') from 9 for 4)='WEBP'::bytea
$$;
create function rpg9.visual_valido(v jsonb) returns boolean language sql immutable strict set search_path='' as $$
 select coalesce(jsonb_typeof(v)='object' and not v ?| array['x','y']
    and rpg9.zona_valida((v-array['modo','rotulo','interno','descricao','ajustar','imagem','final'])||'{"x":0,"y":0}')
    and v->>'rotulo' in ('sempre','consulta','nenhum')
    and jsonb_typeof(v->'descricao')='string' and length(v->>'descricao')<=600
    and jsonb_typeof(v->'interno')='string' and length(v->>'interno')<=80
    and jsonb_typeof(v->'ajustar')='boolean'
    and case when v->>'modo'='imagem' then rpg9.webp_objeto(v->'imagem') and (not v?'final' or rpg9.webp_objeto(v->'final'))
        else v->>'modo' in ('marcador','regiao') and not v ?| array['imagem','final'] end,false)
$$;
revoke all on function rpg9.zona_valida(jsonb),rpg9.webp_objeto(jsonb),rpg9.visual_valido(jsonb) from public,anon,authenticated;
alter table rpg9.objetos_cena add column visual jsonb check (rpg9.visual_valido(visual));
alter table rpg9.saidas add column zona jsonb check (rpg9.zona_valida(zona));
alter table rpg9.inspecoes add column zona jsonb check (rpg9.zona_valida(zona));

CREATE OR REPLACE FUNCTION rpg9.salvar_objeto(s public.salas, d jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
    if d?'visual' then
        update rpg9.objetos_cena set visual=nullif(d->'visual','null'::jsonb) where id=ident and sala_id=s.id;
    end if;
    if jsonb_typeof(d->'segredo')='object' then
        perform rpg9.salvar_segredo(s,rpg9.cena_atual(),ident,'objeto',d->'segredo');
    end if;
    perform rpg9.notificar_cena(s.id);
    return ident;
end $function$;

CREATE OR REPLACE FUNCTION rpg9.objetos_do_tabuleiro(s public.salas)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
    select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'nome',o.nome,'tipo',case when s.mestre_id=auth.uid() or o.visual is null then o.tipo else 'objeto' end,'x',o.x,'y',o.y,
        'raio',o.raio,'revisao',o.revisao,'resolvido',o.resolvido,'pendente',o.teste_id is not null,
        'somente_consulta',not rpg9.objeto_liberado(o.cena_id,o.id,true),
        'ultimo_resultado',case when s.mestre_id=auth.uid() or rpg9.objeto_liberado(o.cena_id,o.id,true) then o.ultimo_resultado end,
        'solucoes',case when s.mestre_id=auth.uid() or rpg9.objeto_liberado(o.cena_id,o.id,true) then o.solucoes else '[]'::jsonb end) ||
        case when o.visual is null then '{}'::jsonb else jsonb_build_object('visual',
            (o.visual-array['imagem','final','interno']) ||
            case when s.mestre_id=auth.uid() then jsonb_build_object('interno',o.visual->'interno') else '{}'::jsonb end) end ||
        case when s.mestre_id=auth.uid() then jsonb_build_object('sucesso',o.sucesso,'falha',o.falha,'itens',o.itens)
            else '{}'::jsonb end order by o.nome,o.id),'[]')
    from rpg9.objetos_cena o where o.sala_id=s.id
        and (s.mestre_id=auth.uid() or (rpg9.objeto_em_exibicao(o.cena_id,o.id)
            and rpg9.objeto_liberado(o.cena_id,o.id,false))) and o.cena_id is not distinct from rpg9.cena_atual()
        and (o.cena_id is not null or o.sessao_id is not distinct from rpg9.sessao_ativa(s.id))
$function$;

CREATE OR REPLACE FUNCTION rpg9.explorar(s public.salas, c uuid, d jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
        if exists(select from rpg9.segredos where cena_id=c and saida_id=alvo) then
            raise exception 'Use Segredos da cena para revelar esta saída.';
        end if;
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
                where cena_id=c and id=alvo and origem=e.atual and not mundo_bloqueado
                  and case when exists(select from rpg9.segredos where cena_id=c and saida_id=alvo)
                      then rpg9.segredo_visivel(c,alvo,true) else visivel end;
        end if;
        if destino_ is null or (acao<>'redirecionar' and exists(select from rpg9.ambientes where cena_id=c and id=destino_ and mundo_bloqueado)) then raise exception 'Caminho indisponível.'; end if;
        e.atual:=destino_;
    else raise exception 'Comando de exploração desconhecido.';
    end case;
    if acao='saida' and d?'zona' then
        update rpg9.saidas set zona=nullif(d->'zona','null'::jsonb) where cena_id=c and id=alvo;
    elsif acao='ponto' and d?'zona' then
        update rpg9.inspecoes set zona=nullif(d->'zona','null'::jsonb) where cena_id=c and id=alvo;
    end if;
    if acao in ('saida','ponto') and jsonb_typeof(d->'segredo')='object' then
        if acao='ponto' and objeto is not null
            and exists(select from rpg9.objetos_cena where id=objeto and (teste_id is not null or ultimo_resultado is not null))
            and not exists(select from rpg9.segredos where cena_id=c and ponto_id=alvo) then
            raise exception 'Configure o ponto secreto antes da primeira interação com seu objeto.';
        end if;
        perform rpg9.salvar_segredo(s,c,alvo,acao,d->'segredo');
    end if;
    update rpg9.exploracoes set entrada=e.entrada,atual=e.atual,revisao=revisao+1 where cena_id=c;
    perform rpg9.notificar_cena(s.id);
    return jsonb_build_object('revisao',e.revisao+1);
end $function$;

CREATE OR REPLACE FUNCTION rpg9.projetar_exploracao(c uuid, mestre boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
    select jsonb_build_object('revisao',coalesce(e.revisao,0),'atual',e.atual,
        'ambientes',coalesce((select jsonb_agg((to_jsonb(a)-'cena_id') ||
            case when mestre and m.id is not null then jsonb_build_object('imagem',
                jsonb_build_object('id',m.id,'visivel',m.visivel)) else '{}' end order by a.nome,a.id)
            from rpg9.ambientes a left join rpg9.ambientacao_arquivos m
              on m.cena_id=c and m.slot='vista-'||a.id and m.estado='ativa'
            where a.cena_id=c and (mestre or a.id=e.atual)),'[]'),
        'saidas',coalesce((select jsonb_agg(case when mestre then to_jsonb(s)-'cena_id'
            else jsonb_build_object('id',s.id,'nome',s.nome,'zona',s.zona,
                'particular',k.id is not null and not rpg9.segredo_visivel(c,s.id,true)) end order by s.nome,s.id)
            from rpg9.saidas s left join rpg9.segredos k on k.cena_id=s.cena_id and k.saida_id=s.id
            where s.cena_id=c and (mestre or (s.origem=e.atual and not s.mundo_bloqueado and not exists(select from rpg9.ambientes dest where dest.cena_id=c and dest.id=s.destino and dest.mundo_bloqueado) and (
                (k.id is null and s.visivel) or (k.id is not null and rpg9.segredo_visivel(c,s.id,false)))))), '[]'),
        'pontos',coalesce((select jsonb_agg(to_jsonb(i)-'cena_id' order by i.nome,i.id)
            from rpg9.inspecoes i where i.cena_id=c and (mestre or (i.ambiente=e.atual
                and rpg9.segredo_visivel(c,i.id,false)
                and (i.objeto_id is null or rpg9.objeto_liberado(c,i.objeto_id,false))))),'[]'))
        || case when mestre then jsonb_build_object('entrada',e.entrada) else '{}' end
    from (values(c)) v(id) left join rpg9.exploracoes e on e.cena_id=v.id
    where mestre or rpg9.exploracao_em_uso(c)
$function$;

-- Uma leitura em lote para as imagens ausentes do cache. Mesmo contexto e
-- predicados do tabuleiro. Somente o editor pode pedir as duas variantes.
create function rpg9.ler_visuais(p_sala uuid,p_cena uuid,p_ids uuid[],p_editar boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare s public.salas:=rpg9.acesso(p_sala,false);
begin
 if s.modo<>'rpg9' or cardinality(p_ids)>100 then raise insufficient_privilege; end if;
 perform rpg9.validar_contexto(s.id,p_cena,auth.uid());
 return (select coalesce(jsonb_object_agg(o.id,
     case when p_editar and s.mestre_id=auth.uid() then jsonb_build_object('imagem',o.visual->'imagem','final',o.visual->'final')
     else jsonb_build_object('imagem',case when o.resolvido and o.visual?'final' then o.visual->'final' else o.visual->'imagem' end) end
     || jsonb_build_object('revisao',o.revisao)),'{}')
   from rpg9.objetos_cena o where o.sala_id=s.id and o.cena_id is not distinct from p_cena
     and (p_cena is not null or o.sessao_id is not distinct from rpg9.sessao_ativa(s.id))
     and o.id=any(p_ids) and o.visual->>'modo'='imagem'
     and (s.mestre_id=auth.uid() or (rpg9.objeto_em_exibicao(o.cena_id,o.id) and rpg9.objeto_liberado(o.cena_id,o.id,false))));
end $$;
create function public.rpg9_visuais(p_sala uuid,p_cena uuid,p_ids uuid[],p_editar boolean default false)
returns jsonb language sql security invoker set search_path='' as $$
 select rpg9.ler_visuais(p_sala,p_cena,p_ids,p_editar)
$$;
revoke all on function rpg9.ler_visuais(uuid,uuid,uuid[],boolean),public.rpg9_visuais(uuid,uuid,uuid[],boolean) from public,anon,authenticated;
grant execute on function rpg9.ler_visuais(uuid,uuid,uuid[],boolean),public.rpg9_visuais(uuid,uuid,uuid[],boolean) to authenticated;

-- Manter as demais coleções e o remapeamento de IDs da biblioteca vigente.
do $$
declare v text:=pg_get_viewdef('rpg9.aventura_origens'::regclass);
begin
 v:=replace(v,'''itens'', a.itens) AS dados'||chr(10)||'   FROM rpg9.objetos_cena',
   '''itens'', a.itens, ''visual'', a.visual) AS dados'||chr(10)||'   FROM rpg9.objetos_cena');
 v:=replace(v,'''origem'', a.origem, ''destino'', a.destino, ''nome'', a.nome, ''visivel'', a.visivel, ''mundo_bloqueado''',
   '''origem'', a.origem, ''destino'', a.destino, ''nome'', a.nome, ''visivel'', a.visivel, ''zona'', a.zona, ''mundo_bloqueado''');
 v:=replace(v,'''ambiente'', a.ambiente, ''nome'', a.nome, ''descricao'', a.descricao, ''x'', a.x',
   '''ambiente'', a.ambiente, ''nome'', a.nome, ''descricao'', a.descricao, ''zona'', a.zona, ''x'', a.x');
 if position('a.visual' in v)=0 or regexp_count(v,'a[.]zona')<>2 then raise exception 'Revise a projeção da biblioteca'; end if;
 execute 'create or replace view rpg9.aventura_origens as '||v;
end $$;
