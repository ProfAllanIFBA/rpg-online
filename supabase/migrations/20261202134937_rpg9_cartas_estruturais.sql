-- 01-A. Null on historical sheets. All writes go through the room-locked dispatcher.
alter table rpg9.cartas
    add column estrutural text check (estrutural in ('raca','arquetipo','habilidade')),
    add column origem_estrutural uuid,
    add column defesa_estrutural text check (defesa_estrutural in ('F','A','V','I','P','D','E','C','S')),
    add foreign key (sala_id,origem_estrutural) references rpg9.cartas(sala_id,id) on delete cascade,
    add check ((origem_estrutural is not null) = (coalesce(estrutural,'')='habilidade')),
    add check (estrutural is null or (not basica and not inicial and not publica));
create index cartas_estruturais_sala on rpg9.cartas(sala_id,origem_estrutural) where estrutural is not null;
alter table rpg9.fichas add column raca_id uuid, add column arquetipo_id uuid,
    add foreign key (sala_id,raca_id) references rpg9.cartas(sala_id,id),
    add foreign key (sala_id,arquetipo_id) references rpg9.cartas(sala_id,id);

-- Last line of protection, including Excel and future delivery paths.
create function rpg9.proteger_inventario_estrutural() returns trigger
language plpgsql set search_path='' as $$
begin
    if exists(select from rpg9.cartas where id=new.carta_id and estrutural is not null) then
        raise exception 'Cartas estruturais ficam vinculadas à ficha, fora do inventário.';
    end if;
    return new;
end $$;
create trigger proteger_inventario before insert or update of carta_id on rpg9.vinculos
for each row execute function rpg9.proteger_inventario_estrutural();

create function rpg9.vincular_estrutura(sala uuid,ficha uuid,dados jsonb) returns void
language plpgsql set search_path='' as $$
declare
    raca uuid := (dados->>'raca_id')::uuid;
    arquetipo uuid := (dados->>'arquetipo_id')::uuid;
begin
    if not (dados ?& array['raca_id','arquetipo_id']) or
        (raca is not null and not exists(select from rpg9.cartas where sala_id=sala and id=raca and estrutural='raca')) or
        (arquetipo is not null and not exists(select from rpg9.cartas where sala_id=sala and id=arquetipo and estrutural='arquetipo')) then
        raise exception 'Selecione raça e arquétipo desta sala.';
    end if;
    update rpg9.fichas set raca_id=raca, arquetipo_id=arquetipo, revisao=revisao+1
    where id=ficha and sala_id=sala and tipo<>'modelo' and revisao=(dados->>'revisao')::int;
    if not found then raise exception 'A ficha mudou ou está indisponível. Reabra a ficha.'; end if;
end $$;

create function rpg9.salvar_estrutura(sala uuid,dados jsonb) returns uuid
language plpgsql set search_path='' as $$
declare
    especie text := dados->>'estrutural';
    pai uuid := (dados->>'origem_estrutural')::uuid;
    carta uuid := (dados->>'id')::uuid;
begin
    if especie is null or especie not in ('raca','arquetipo','habilidade') or
        (carta is not null and not exists(select from rpg9.cartas where sala_id=sala and id=carta
            and estrutural=especie and origem_estrutural is not distinct from pai)) then
        raise exception 'Modelo estrutural indisponível.';
    end if;
    -- Access comes only from the master-approved sheet links.
    dados := dados - array['fichas_acesso','fichas_remover','fichas_adicionar','bloqueios_basicas','imagem','miniatura']
        || '{"basica":false,"inicial":false,"fichas_acesso":[]}'::jsonb;
    if especie='habilidade' then
        if not exists(select from rpg9.cartas where id=pai and sala_id=sala and estrutural in ('raca','arquetipo')) or
            dados->>'pa' is null or dados->>'tipo'='Proteção' or
            (coalesce(dados->'uso','{}') ?| array['empunhar','destino','estrutura','desgaste','cargas','aparar','reacao']) then
            raise exception 'Informe o modelo e o custo da habilidade direta, sem equipamento ou reação.';
        end if;
        if dados->>'defesa_estrutural' is not null and
            (not coalesce((dados->>'rolar_acerto')::boolean,false) or coalesce(dados->'uso'->'consequencia','{}')='{}') then
            raise exception 'Uma defesa direcionada exige acerto e consequência.';
        end if;
        dados := dados - 'efeito_equipado';
    else
        if pai is not null then raise exception 'Raça e arquétipo são modelos independentes.'; end if;
        dados := jsonb_build_object('id',carta,'revisao',dados->'revisao','nome',dados->'nome','tipo','Outro',
            'texto',dados->'texto','efeito_equipado',coalesce(dados->'efeito_equipado','{}'));
    end if;
    carta := rpg9.salvar_carta(sala,dados);
    update rpg9.cartas set estrutural=especie, origem_estrutural=pai, defesa_estrutural=dados->>'defesa_estrutural' where id=carta;
    return carta;
end $$;

-- Return a model once even when several sheets use it. Omit private delivery and media fields.
create function rpg9.estruturas_visiveis(sala uuid,mestre boolean) returns jsonb
language sql stable set search_path='' as $$
    select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'nome',m.nome,'texto',m.texto,
        'estrutural',m.estrutural,'revisao',m.revisao,'efeito_equipado',coalesce(e.ajustes->'modificador','{}'),
        'habilidades',coalesce((select jsonb_agg(to_jsonb(h)-array['imagem','miniatura','sala_id','disponivel_para']
            order by h.nome,h.id) from rpg9.cartas h where h.sala_id=sala and h.origem_estrutural=m.id),'[]'))
        order by m.nome,m.id),'[]')
    from rpg9.cartas m left join rpg9.efeitos e on e.sala_id=sala and e.carta_id=m.id and not e.fim_manual
    where m.sala_id=sala and m.estrutural in ('raca','arquetipo')
        and (mestre or exists(select from rpg9.fichas f where f.sala_id=sala and f.dono_id=auth.uid()
            and m.id in (f.raca_id,f.arquetipo_id)));
$$;
revoke all on function rpg9.proteger_inventario_estrutural(),rpg9.vincular_estrutura(uuid,uuid,jsonb),
    rpg9.salvar_estrutura(uuid,jsonb),rpg9.estruturas_visiveis(uuid,boolean) from public,anon,authenticated;

do $migration$
declare
    item record;
    definicao text;
begin
    for item in select * from (values
        ('rpg9.estado(uuid)'::regprocedure, $old$'categorias_cartas', coalesce(($old$, $new$'estruturas',rpg9.estruturas_visiveis(p_sala,v_mestre), 'categorias_cartas', coalesce(($new$),
        ('rpg9.estado(uuid)'::regprocedure, $old$where c.sala_id = p_sala and (v_mestre or (not c.basica$old$, $new$where c.sala_id = p_sala and c.estrutural is null and (v_mestre or (not c.basica$new$),
        ('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)'::regprocedure, $old$(c.basica and rpg9.pode_usar_basica$old$, $new$(c.estrutural='habilidade' and c.origem_estrutural in (v_ficha.raca_id,v_ficha.arquetipo_id))
            or (c.basica and rpg9.pode_usar_basica$new$),
        ('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)'::regprocedure, $old$if v_carta.revisao is distinct$old$, $new$if v_carta.defesa_estrutural is not null and
            (v_acao->>'alvo_id' is null or v_acao->>'atributo_defesa' is distinct from v_carta.defesa_estrutural
             or not coalesce((v_acao->>'rolar')::boolean,false)) then
            raise exception 'Escolha um alvo e use a defesa indicada na habilidade.';
        end if;
        if v_carta.revisao is distinct$new$),
        ('rpg9.efeitos_ativos_da_ficha(uuid,uuid)'::regprocedure, $old$or v.empunhada);$old$, $new$or v.empunhada)
    union all
    select e.* from rpg9.fichas f join rpg9.efeitos e on e.sala_id=f.sala_id
        and e.carta_id in (f.raca_id,f.arquetipo_id) and not e.fim_manual
    where f.sala_id=p_sala and f.id=p_ficha;$new$),
        ('rpg9.pode_ler_efeito(public.salas,rpg9.efeitos)'::regprocedure, $old$or rpg9.efeito_visivel_na_cena$old$, $new$or exists(select from rpg9.fichas f where f.sala_id=p_sala.id and f.dono_id=auth.uid()
            and p_efeito.carta_id in (f.raca_id,f.arquetipo_id))
        or rpg9.efeito_visivel_na_cena$new$),
        ('rpg9.vincular(public.salas,jsonb)'::regprocedure, $old$and not c.basica;$old$, $new$and not c.basica and c.estrutural is null;$new$),
        ('rpg9.operar(uuid,text,jsonb)'::regprocedure, $old$if not v_mestre and p_acao in ('carta',$old$, $new$if not v_mestre and p_acao in ('estrutura','vinculo_estrutural','carta',$new$),
        ('rpg9.operar(uuid,text,jsonb)'::regprocedure, $old$when 'carta' then v_id := rpg9.salvar_carta(p_sala, p_dados);$old$, $new$when 'estrutura' then v_id := rpg9.salvar_estrutura(p_sala,p_dados);
        when 'vinculo_estrutural' then perform rpg9.vincular_estrutura(p_sala,(p_dados->>'ficha_id')::uuid,p_dados);
        when 'carta' then
            if exists(select from rpg9.cartas where sala_id=p_sala and id=(p_dados->>'id')::uuid and estrutural is not null)
                then raise exception 'Edite este modelo em Cartas estruturais.'; end if;
            v_id := rpg9.salvar_carta(p_sala,p_dados);$new$),
        ('rpg9.operar(uuid,text,jsonb)'::regprocedure, $old$v_id := rpg9.salvar_ficha(v_sala, p_dados);$old$, $new$v_id := rpg9.salvar_ficha(v_sala, p_dados);
            if p_dados ? 'estruturas' then
                if not v_mestre or p_dados->>'id' is not null then raise exception 'Somente o mestre atribui modelos na criação.'; end if;
                perform rpg9.vincular_estrutura(p_sala,v_id,(p_dados->'estruturas') ||
                    jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=v_id)));
            end if;$new$)
    ) as mudancas(funcao, trecho, substituto) loop
        definicao := pg_get_functiondef(item.funcao);
        if (length(definicao)-length(replace(definicao,item.trecho,''))) <> length(item.trecho) then
            raise exception 'Definição inesperada em %', item.funcao;
        end if;
        execute replace(definicao,item.trecho,item.substituto);
    end loop;
end $migration$;
