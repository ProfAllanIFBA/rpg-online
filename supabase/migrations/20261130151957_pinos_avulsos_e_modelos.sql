-- Modelos guardados são independentes da sala. IDs sem modelo só precisam existir enquanto usados.
create function rpg9.liberar_codigo() returns trigger language plpgsql set search_path = '' as $$
begin
    delete from rpg9.banco_cartas b where b.codigo=old.codigo and b.dados is null
        and not exists(select from rpg9.cartas c where c.codigo=b.codigo);
    return old;
end;
$$;
create index cartas_codigo_idx on rpg9.cartas(codigo);
create trigger liberar_codigo after delete on rpg9.cartas for each row execute function rpg9.liberar_codigo();
revoke execute on function rpg9.liberar_codigo() from public,anon,authenticated;

-- O pino avulso ganha uma ficha de texto. A inclusão preserva a seleção feita por outros controles.
create function public.mesa_criar_pino(p_sala uuid,p_id uuid,p_nome text,p_dono uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    s public.salas := rpg9.acesso(p_sala,true);
    ficha uuid;
    visiveis jsonb;
begin
    if s.modo<>'generico' or s.mestre_id<>auth.uid() then raise exception 'Apenas o mestre da mesa genérica pode criar este pino.'; end if;
    if p_id is null then raise exception 'O pino precisa de identificação.'; end if;
    if exists(select from mesa.fichas where sala_id=p_sala and id=p_id and nome=trim(p_nome) and dono_id is not distinct from p_dono)
        then return p_id; end if;
    ficha := mesa.salvar_ficha(s,jsonb_build_object('id',p_id,'dono_id',p_dono,'nome',p_nome));
    select coalesce(jsonb_agg(ficha_id),'[]'::jsonb)||to_jsonb(ficha) into visiveis from rpg9.pinos where sala_id=p_sala and visivel;
    perform rpg9.alterar_cena(p_sala,'pinos',jsonb_build_object('fichas',visiveis));
    perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||p_sala::text,true);
    return ficha;
end;
$$;
revoke execute on function public.mesa_criar_pino(uuid,uuid,text,uuid) from public,anon,authenticated;
grant execute on function public.mesa_criar_pino(uuid,uuid,text,uuid) to authenticated;

create or replace function rpg9.banco(p_sala uuid,p_acao text,p_dados jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    s public.salas := rpg9.acesso(p_sala,p_acao<>'listar');
    c rpg9.cartas;
    b rpg9.banco_cartas;
    linhas jsonb;
    pagina integer := greatest(0,coalesce((p_dados->>'pagina')::integer,0));
begin
    if s.modo<>'rpg9' or s.mestre_id<>auth.uid() then raise exception 'O banco de cartas é reservado ao mestre da mesa RPG 9.'; end if;
    if p_acao='listar' then
        select coalesce(jsonb_agg(to_jsonb(p)),'[]'::jsonb) into linhas from (
            select modelo.codigo,modelo.dados->>'nome' nome,modelo.dados->>'tipo' tipo,modelo.dono_id=auth.uid() minha,modelo.compartilhar,
                exists(select from rpg9.cartas local where local.sala_id=p_sala and local.codigo=modelo.codigo) na_sala
            from rpg9.banco_cartas modelo where modelo.dados is not null and (modelo.dono_id=auth.uid() or modelo.compartilhar)
                and (p_dados->>'busca' is null or strpos(lower(modelo.codigo || ' ' || (modelo.dados->>'nome')), left(lower(p_dados->>'busca'),80))>0)
            order by lower(modelo.dados->>'nome'),modelo.codigo limit 31 offset (pagina::bigint*30)
        ) p;
        return linhas;
    elsif p_acao='guardar' then
        select * into strict c from rpg9.cartas where sala_id=p_sala and id=(p_dados->>'id')::uuid;
        update rpg9.banco_cartas set dados=jsonb_build_object('nome',c.nome,'tipo',c.tipo,'texto',c.texto,'pa',c.pa,
                'faixas',c.faixas,'atributo',c.atributo,'imagem',c.imagem), compartilhar=coalesce((p_dados->>'compartilhar')::boolean,false)
        where codigo=c.codigo and dono_id=auth.uid();
        if not found then raise exception 'Somente o autor pode atualizar este modelo.'; end if;
    elsif p_acao='retirar' then
        update rpg9.banco_cartas set dados=null,compartilhar=false
            where codigo=p_dados->>'codigo' and dono_id=auth.uid();
        if not found then raise exception 'Somente o autor pode retirar este modelo do banco.'; end if;
        delete from rpg9.banco_cartas modelo where modelo.codigo=p_dados->>'codigo' and modelo.dados is null
            and not exists(select from rpg9.cartas existente where existente.codigo=modelo.codigo);
    elsif p_acao='usar' then
        select * into b from rpg9.banco_cartas where codigo=p_dados->>'codigo' and dados is not null and (dono_id=auth.uid() or compartilhar);
        if not found then raise exception 'Modelo indisponível.'; end if;
        insert into rpg9.cartas(sala_id,codigo,nome,tipo,texto,pa,faixas,atributo,imagem)
        values(p_sala,b.codigo,b.dados->>'nome',b.dados->>'tipo',b.dados->>'texto',(b.dados->>'pa')::int,
            case when jsonb_typeof(b.dados->'faixas')='array' then array(select value::int from jsonb_array_elements_text(b.dados->'faixas')) end,
            b.dados->>'atributo',b.dados->>'imagem')
        on conflict(sala_id,codigo) do nothing;
        if found then perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||p_sala::text,true); end if;
    else raise exception 'Operação de banco desconhecida.';
    end if;
    return null;
end;
$$;
