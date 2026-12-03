-- Etapa 03. Os produtores abaixo são transições autoritativas da RPC da mesa.
-- Um efeito é terminal: atualizar reservas/modificadores jamais publica um ataque ou dano.
alter table rpg9.efeitos add column regra_gatilho uuid, add column vinculo_gatilho uuid;
create unique index efeitos_gatilho_corrente on rpg9.efeitos(regra_gatilho)
    where regra_gatilho is not null and not fim_manual and not instantaneo;
create index efeitos_gatilho_vinculado on rpg9.efeitos(vinculo_gatilho)
    where vinculo_gatilho is not null and not fim_manual;
create index cartas_com_gatilhos on rpg9.cartas(sala_id) where uso ? 'gatilhos';

create function rpg9.validar_gatilhos(lista jsonb) returns void
language plpgsql immutable set search_path='' as $$
declare g jsonb;
begin
    if jsonb_typeof(lista) is distinct from 'array' or jsonb_array_length(lista) not between 1 and 12 then
        raise exception 'Configure de 1 a 12 gatilhos por carta.';
    end if;
    for g in select value from jsonb_array_elements(lista) loop
        if jsonb_typeof(g)<>'object' or g-array['evento','alvo','natural','escuta','efeito']<>'{}'
            or coalesce(g->>'evento','') not in ('equipar','desequipar','vincular','desvincular','usar',
                'acertar','errar','defender','receber_dano','avancar_turno','natural')
            or coalesce(g->>'alvo','') not in ('portador','oponente')
            or (g->>'alvo'='oponente' and g->>'evento' in ('equipar','desequipar','vincular','desvincular','avancar_turno'))
            or (g?'escuta' and coalesce(g->>'escuta','') not in ('carta','portador'))
            or (g->>'evento' in ('avancar_turno','receber_dano') and g->>'escuta'='carta')
            or (g->>'evento'='natural') is distinct from (g?'natural')
            or (g?'natural' and coalesce((g->'natural')::text,'') !~ '^[1-9][0-9]{0,3}$' and g->'natural' is distinct from '"maximo"'::jsonb)
        then raise exception 'Revise evento, alvo e resultado natural do gatilho.'; end if;
        perform rpg9.validar_independentes(jsonb_build_array(jsonb_build_object('alvo','usuario','efeito',g->'efeito')));
    end loop;
end $$;

create function rpg9.disparar_gatilhos(sala uuid, evento text, origem text, portador uuid,
    carta uuid default null, oponente uuid default null, natural_dx integer default null, faces integer default null)
returns text[] language plpgsql set search_path='' as $$
declare
    avisos text[] := '{}';
    numero_efeito integer;
    item record;
    alvo uuid;
    efeito uuid;
    regra uuid;
    vinculo uuid;
    transicao boolean := evento in ('equipar','desequipar','vincular','desvincular');
    padrao text := case when evento in ('receber_dano','avancar_turno','natural') then 'portador' else 'carta' end;
begin
    if portador is null then return avisos; end if;
    if transicao then
        vinculo := md5(concat_ws('/',sala,portador,carta))::uuid;
        if evento in ('desequipar','desvincular') then
            update rpg9.efeitos set fim_manual=true where vinculo_gatilho=vinculo and not fim_manual;
        end if;
    end if;
    if not rpg9.ficha_na_cena(sala,portador) then return avisos; end if;
    for item in
        select c.id, g.value as config, g.ordinality as pos
        from rpg9.cartas c
        join rpg9.fichas f on f.sala_id=c.sala_id and f.id=portador and f.tipo<>'modelo'
            and (f.tipo='npc' or f.formacao_confirmada)
        cross join lateral jsonb_array_elements(c.uso->'gatilhos') with ordinality g
        where c.sala_id=sala and c.uso?'gatilhos' and g.value->>'evento'=evento
            and (not exists(select from rpg9.bloqueios_cartas b where b.sala_id=sala and b.ficha_id=f.id and b.carta_id=c.id))
            and (f.tipo='npc' or f.nivel>=rpg9.nivel_carta(c.uso))
            and (evento<>'natural' or natural_dx=case when g.value->>'natural'='maximo' then faces else (g.value->>'natural')::int end)
            and (c.id=carta or (evento in ('vincular','desvincular') and c.origem_estrutural=carta)
                or (not transicao and coalesce(g.value->>'escuta',padrao)='portador' and (
                    c.id in (f.raca_id,f.arquetipo_id) or c.origem_estrutural in (f.raca_id,f.arquetipo_id)
                    or exists(select from rpg9.vinculos v where v.sala_id=sala and v.ficha_id=f.id and v.carta_id=c.id
                        and not v.no_monte and not v.descartada and v.quantidade>0 and v.pronta_turno<=f.passo
                        and (not coalesce((c.uso->>'empunhar')::boolean,false) or v.empunhada)))))
        order by c.id,g.ordinality
    loop
        alvo := case item.config->>'alvo' when 'portador' then portador else oponente end;
        if alvo is null or not rpg9.ficha_na_cena(sala,alvo) then continue; end if;
        -- Uma origem estável por transição e por dado, inclusive ao repetir uma confirmação.
        regra := md5(concat_ws('/',sala,portador,item.id,item.pos,evento,alvo))::uuid;
        efeito := md5(concat_ws('/',origem,regra))::uuid;
        if exists(select from rpg9.efeitos e where e.id=efeito) then continue; end if;
        update rpg9.efeitos set fim_manual=true where regra_gatilho=regra and not fim_manual and not instantaneo;
        perform rpg9.controlar_efeito(sala,'efeito',(item.config->'efeito') ||
            jsonb_build_object('id',efeito,'alvos',jsonb_build_array(alvo)));
        update rpg9.efeitos set regra_gatilho=regra,
            vinculo_gatilho=case when evento in ('equipar','vincular') and not instantaneo then vinculo end
            where id=efeito returning numero into numero_efeito;
        if item.config->'efeito'->'publico'='true'::jsonb then
            avisos:=array_append(avisos,format('%s (E%s)',item.config->'efeito'->>'titulo',numero_efeito));
        end if;
    end loop;
    return avisos;
end $$;

-- Usos e defesas com equipamento compartilham o histórico de ações. A rolagem
-- de aparo já está no uso da carta; a resposta do ataque só publica a defesa direta.
create function rpg9.gatilhos_acao() returns trigger language plpgsql set search_path='' as $$
declare
    origem text := new.id::text;
    alvo uuid;
begin
    if tg_op='INSERT' then
        alvo := coalesce(new.alvejado_id,(new.dados->>'atacante_aparo')::uuid);
        perform rpg9.disparar_gatilhos(new.sala_id,'usar',origem,new.ficha_id,new.carta_id,alvo);
        if new.dados?'d10_acerto' then
            perform rpg9.disparar_gatilhos(new.sala_id,'natural',origem||'/acerto',new.ficha_id,new.carta_id,alvo,
                (new.dados->>'d10_acerto')::int,(new.dados->>'faces_dado')::int);
        end if;
        if new.dados?'d10_efeito' then
            perform rpg9.disparar_gatilhos(new.sala_id,'natural',origem||'/efeito',new.ficha_id,new.carta_id,alvo,
                (new.dados->>'d10_efeito')::int,(new.dados->>'faces_dado')::int);
        end if;
    elsif old.defesa is null and new.defesa is not null then
        if new.defesa->>'modo'='rolar' then
            perform rpg9.disparar_gatilhos(new.sala_id,'natural',origem||'/defesa',new.alvejado_id,null,new.ficha_id,
                (new.defesa->>'dado')::int,(new.defesa->>'faces_dado')::int);
        end if;
        if new.defesa->'acertou'='false'::jsonb then
            perform rpg9.disparar_gatilhos(new.sala_id,'errar',origem,new.ficha_id,new.carta_id,new.alvejado_id);
        end if;
    elsif new.situacao='aplicada' and old.situacao='pendente' then
        foreach alvo in array new.alvos loop
            if new.dados?'acerto' then
                perform rpg9.disparar_gatilhos(new.sala_id,'acertar',origem,new.ficha_id,new.carta_id,alvo);
            end if;
            if (new.dados->>'dano_recebido')::int>0 then
                perform rpg9.disparar_gatilhos(new.sala_id,'receber_dano',origem,alvo,null,new.ficha_id);
            end if;
        end loop;
    end if;
    return null;
end $$;
create trigger gatilhos_acao after insert or update of defesa,situacao on rpg9.acoes_cartas
    for each row execute function rpg9.gatilhos_acao();

create function rpg9.gatilho_equipamento() returns trigger language plpgsql set search_path='' as $$
declare
    antes boolean := case when tg_op<>'INSERT' then old.empunhada else false end;
    depois boolean := case when tg_op<>'DELETE' then new.empunhada else false end;
begin
    if antes is distinct from depois then
        perform rpg9.disparar_gatilhos(coalesce(new.sala_id,old.sala_id),case when depois then 'equipar' else 'desequipar' end,
            gen_random_uuid()::text,coalesce(new.ficha_id,old.ficha_id),coalesce(new.carta_id,old.carta_id));
    end if;
    return null;
end $$;
create trigger gatilho_equipamento after insert or update of empunhada or delete on rpg9.vinculos
    for each row execute function rpg9.gatilho_equipamento();

create function rpg9.gatilhos_estrutura() returns trigger language plpgsql set search_path='' as $$
declare carta uuid;
begin
    foreach carta in array array[old.raca_id,old.arquetipo_id] loop
        if carta is not null and carta is distinct from new.raca_id and carta is distinct from new.arquetipo_id then
            perform rpg9.disparar_gatilhos(new.sala_id,'desvincular',gen_random_uuid()::text,new.id,carta);
        end if;
    end loop;
    foreach carta in array array[new.raca_id,new.arquetipo_id] loop
        if carta is not null and carta is distinct from old.raca_id and carta is distinct from old.arquetipo_id then
            perform rpg9.disparar_gatilhos(new.sala_id,'vincular',gen_random_uuid()::text,new.id,carta);
        end if;
    end loop;
    return null;
end $$;
create trigger gatilhos_estrutura after update of raca_id,arquetipo_id on rpg9.fichas for each row
    when ((old.raca_id,old.arquetipo_id) is distinct from (new.raca_id,new.arquetipo_id))
    execute function rpg9.gatilhos_estrutura();

revoke all on function rpg9.validar_gatilhos(jsonb), rpg9.disparar_gatilhos(uuid,text,text,uuid,uuid,uuid,integer,integer),
    rpg9.gatilhos_acao(),rpg9.gatilho_equipamento(),rpg9.gatilhos_estrutura() from public,anon,authenticated;

-- Preserva as rotas já publicadas e falha atomicamente se um ponto de integração mudar.
create function pg_temp.rpg9_integrar(rotina regprocedure, antes text, depois text) returns void
language plpgsql as $$
declare definicao text := pg_get_functiondef(rotina);
begin
    if array_length(string_to_array(definicao,antes),1) is distinct from 2 then
        raise exception 'Ponto de integração da Etapa 03 divergente em %',rotina;
    end if;
    execute replace(definicao,antes,depois);
end $$;

select pg_temp.rpg9_integrar('rpg9.validar_uso(jsonb)',
$antes$'desgaste','nivel_minimo','vinculo_obrigatorio'$antes$,
$depois$'desgaste','nivel_minimo','vinculo_obrigatorio','gatilhos'$depois$);

select pg_temp.rpg9_integrar('rpg9.validar_uso(jsonb)',
$antes$    if p ? 'vinculo_obrigatorio'$antes$,
$depois$    if p ? 'gatilhos' then perform rpg9.validar_gatilhos(p->'gatilhos'); end if;
    if p ? 'vinculo_obrigatorio'$depois$);

select pg_temp.rpg9_integrar('rpg9.salvar_estrutura(uuid,jsonb)',
$antes$coalesce(dados->'efeito_equipado','{}'));$antes$,
$depois$coalesce(dados->'efeito_equipado','{}'))
            || case when dados ? 'uso' then jsonb_build_object('uso',case when dados->'uso' ? 'gatilhos'
                then jsonb_build_object('gatilhos',dados->'uso'->'gatilhos') else '{}'::jsonb end) else '{}'::jsonb end;$depois$);

select pg_temp.rpg9_integrar('rpg9.estruturas_visiveis(uuid,boolean)',
$antes$'estrutural',m.estrutural,'revisao'$antes$,
$depois$'estrutural',m.estrutural,'uso',m.uso,'revisao'$depois$);

select pg_temp.rpg9_integrar('rpg9.responder_ataque(public.salas,jsonb)',
$antes$'reagir',true,$antes$,
$depois$'reagir',true,'atacante_aparo',ataque.ficha_id,$depois$);

select pg_temp.rpg9_integrar('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)',
$antes$v_dados||jsonb_build_object('reacao',v_reacao),v_consequencia$antes$,
$depois$v_dados||jsonb_build_object('reacao',v_reacao)||case when p_defesa_dir then jsonb_build_object('atacante_aparo',p_dados->'atacante_aparo') else '{}'::jsonb end,v_consequencia$depois$);

select pg_temp.rpg9_integrar('rpg9.aplicar_consequencia(uuid,jsonb)',
$antes$            delta:=coalesce((ajustes->'imediato'$antes$,
$depois$            a.dados:=a.dados||jsonb_build_object('dano_recebido',delta);
            delta:=coalesce((ajustes->'imediato'$depois$);

select pg_temp.rpg9_integrar('rpg9.rolar_avulso(public.salas,jsonb)',
$antes$    return rpg9.publicar_dado$antes$,
$depois$    perform rpg9.disparar_gatilhos(p_sala.id,'natural',gen_random_uuid()::text,v_ficha,null,null,v_dado,rpg9.dado_faces());
    return rpg9.publicar_dado$depois$);

select pg_temp.rpg9_integrar('rpg9.rolar_teste(public.salas,text,jsonb)',
$antes$    return rpg9.publicar_dado$antes$,
$depois$    perform rpg9.disparar_gatilhos(p_sala.id,'natural',v_jogada.id::text,v_ficha,
        case when p_acao='rolar_npc' then v_carta_id end,null,v_dado,v_teste.faces_dado);
    return rpg9.publicar_dado$depois$);

select pg_temp.rpg9_integrar('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)',
$antes$    where id = teste.id;

    return$antes$,
$depois$    where id = teste.id;
    perform rpg9.disparar_gatilhos(p_sala.id,'natural',teste.id::text,ficha.id,null,null,dado,teste.faces_dado);

    return$depois$);

select pg_temp.rpg9_integrar('rpg9.aplicar_efeitos_do_turno(uuid,integer)',
$antes$    end loop;
end;$antes$,
$depois$    end loop;
    if exists(select from rpg9.cartas where sala_id=p_sala and uso?'gatilhos'
        and uso->'gatilhos' @> '[{"evento":"avancar_turno"}]') then
        for registro in select id,passo from rpg9.fichas where sala_id=p_sala and tipo<>'modelo' and rpg9.ficha_na_cena(p_sala,id) order by id loop
            perform rpg9.disparar_gatilhos(p_sala,'avancar_turno',concat_ws('/',p_sala,rpg9.cena_atual(),p_turno,registro.passo),registro.id);
        end loop;
    end if;
end;$depois$);

-- A defesa encerra o ataque nesta RPC. Apenas condições públicas entram no chat da cena.
select pg_temp.rpg9_integrar('rpg9.responder_ataque(public.salas,jsonb)',
$antes$    efeito record;$antes$,
$depois$    efeito record;
    avisos text[];$depois$);

select pg_temp.rpg9_integrar('rpg9.responder_ataque(public.salas,jsonb)',
$antes$    where id=ataque.id;
    return rpg9.publicar_dado$antes$,
$depois$    where id=ataque.id;
    if not acertou then
        avisos:=rpg9.disparar_gatilhos(p_sala.id,'defender',ataque.id::text,ficha.id,carta.id,ataque.ficha_id);
    end if;
    return rpg9.publicar_dado$depois$);

select pg_temp.rpg9_integrar('rpg9.responder_ataque(public.salas,jsonb)',
$antes$else 'Defendeu' end));$antes$,
$depois$else concat_ws(' · ','Defendeu',nullif(array_to_string(avisos,', '),'')) end));$depois$);

drop function pg_temp.rpg9_integrar(regprocedure,text,text);
