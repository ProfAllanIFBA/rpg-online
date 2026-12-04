create table rpg9.receitas (
    id uuid primary key default gen_random_uuid(),
    sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
    nome text not null,
    regra jsonb not null,
    disponivel boolean not null,
    revisao integer not null default 0
);
create index receitas_da_mesa on rpg9.receitas(sala_id,nome,id);

create table rpg9.trabalhos (
    id uuid primary key,
    sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
    receita_id uuid not null references rpg9.receitas(id) on delete cascade,
    ficha_id uuid not null references rpg9.fichas(id) on delete cascade,
    autor_id uuid not null,
    chat_id uuid,
    nome text not null,
    regra jsonb not null,
    equipamento_id uuid,
    inicio bigint not null,
    prazo bigint not null,
    estado text not null default 'pendente' check (estado in ('pendente','pronto','concluido','falhou')),
    teste_aprovado boolean not null,
    teste_resumo text not null,
    desfecho text
);
create index trabalhos_no_relogio on rpg9.trabalhos(sala_id,prazo,id) where estado='pendente';
create index trabalhos_da_mesa on rpg9.trabalhos(sala_id,inicio desc,id);
create index trabalhos_da_ficha on rpg9.trabalhos(ficha_id);
create index trabalhos_da_receita on rpg9.trabalhos(receita_id);
create unique index reparo_em_andamento on rpg9.trabalhos(ficha_id,equipamento_id)
    where equipamento_id is not null and estado='pendente';

alter table rpg9.receitas enable row level security;
alter table rpg9.trabalhos enable row level security;
revoke all on rpg9.receitas,rpg9.trabalhos from public, anon, authenticated;

alter table rpg9.cartas add constraint consumo_por_exemplar check (
    not (uso ?| array['consumo','destino_esgotado']) or (not basica and estrutural is null)
);

create function rpg9.salvar_receita(sala uuid, pedido jsonb) returns uuid
language plpgsql set search_path='' as $$
declare
    receita uuid := (pedido->>'id')::uuid;
    nome_receita text := trim(pedido->>'nome');
    regra jsonb := pedido->'regra';
    ingredientes jsonb := regra->'ingredientes';
    entrada jsonb;
    teste jsonb := regra->'teste';
    disponivel boolean := coalesce((pedido->>'disponivel')::boolean,false);
begin
    if coalesce(length(nome_receita),0) not between 1 and 100 or jsonb_typeof(regra) is distinct from 'object'
        or regra-array['tipo','ingredientes','duracao','unidade','teste','resultado_id','quantidade','estrutura']<>'{}'
        or coalesce(regra->>'tipo','') not in ('fabricar','reparar')
        or coalesce((regra->'duracao')::text,'') !~ '^(0|[1-9][0-9]{0,3})$'
        or rpg9.minutos_por_unidade(regra->>'unidade') is null
        or jsonb_typeof(ingredientes) is distinct from 'array' or octet_length(regra::text)>8000 then
        raise exception 'Revise o nome, a duração e a regra da receita.';
    end if;
    if jsonb_array_length(ingredientes)>20 or (regra->>'tipo'='fabricar' and jsonb_array_length(ingredientes)=0) then
        raise exception 'Use até 20 ingredientes. Fabricação exige ao menos um ingrediente.';
    end if;
    for entrada in select value from jsonb_array_elements(ingredientes) loop
        if jsonb_typeof(entrada) is distinct from 'object' or entrada-array['carta_id','quantidade']<>'{}'
            or coalesce((entrada->'quantidade')::text,'') !~ '^[1-9][0-9]{0,3}$'
            or not exists (select from rpg9.cartas c where c.sala_id=sala and c.id=(entrada->>'carta_id')::uuid
                and not c.basica and c.estrutural is null and not c.uso?'estrutura') then
            raise exception 'Escolha uma carta comum de ingrediente e uma quantidade inteira de 1 a 9.999.';
        end if;
    end loop;
    if (select count(distinct (i->>'carta_id')::uuid) from jsonb_array_elements(ingredientes) i)<>jsonb_array_length(ingredientes) then
        raise exception 'Informe a quantidade total de cada ingrediente em uma única linha.';
    end if;
    if teste is not null and (jsonb_typeof(teste) is distinct from 'object' or teste-array['atributo','nd']<>'{}'
        or coalesce(teste->>'atributo','') not in ('F','A','V','I','P','D','E','C','S')
        or coalesce((teste->'nd')::text,'') !~ '^[1-9][0-9]{0,3}$') then
        raise exception 'Escolha um atributo e uma ND inteira de 1 a 9.999.';
    end if;
    if regra->>'tipo'='fabricar' then
        if regra?'estrutura' or coalesce((regra->'quantidade')::text,'') !~ '^[1-9][0-9]{0,3}$'
            or not exists (select from rpg9.cartas c where c.sala_id=sala and c.id=(regra->>'resultado_id')::uuid
                and not c.basica and c.estrutural is null and (not c.uso?'estrutura' or regra->>'quantidade'='1'))
            or exists (select from jsonb_array_elements(ingredientes) i where (i->>'carta_id')::uuid=(regra->>'resultado_id')::uuid) then
            raise exception 'Escolha uma carta comum de resultado, distinta dos ingredientes, e uma quantidade válida.';
        end if;
    elsif regra ?| array['resultado_id','quantidade'] or coalesce((regra->'estrutura')::text,'') !~ '^[1-9][0-9]{0,3}$' then
        raise exception 'Informe quantos pontos de Estrutura a receita restaura.';
    end if;
    if receita is null then
        insert into rpg9.receitas(sala_id,nome,regra,disponivel) values(sala,nome_receita,regra,disponivel) returning id into receita;
    else
        update rpg9.receitas r set nome=nome_receita,regra=salvar_receita.regra,disponivel=salvar_receita.disponivel,revisao=r.revisao+1
        where r.id=receita and r.sala_id=sala and r.revisao=(pedido->>'revisao')::int;
        if not found then raise exception 'A receita mudou. Abra o editor novamente.'; end if;
    end if;
    return receita;
end $$;

create function rpg9.entregar_trabalho(trabalho rpg9.trabalhos) returns text
language plpgsql set search_path='' as $$
declare
    carta rpg9.cartas;
    anterior integer;
    atual integer;
    unidades_entregues integer := (trabalho.regra->>'quantidade')::int;
begin
    select c.* into carta from rpg9.cartas c where c.sala_id=trabalho.sala_id
        and c.id=coalesce(trabalho.equipamento_id,(trabalho.regra->>'resultado_id')::uuid)
        and not c.basica and c.estrutural is null;
    if not found then return null; end if;
    perform from rpg9.fichas f where f.id=trabalho.ficha_id for no key update;
    if trabalho.equipamento_id is not null then
        select coalesce(v.estrutura_atual,(carta.uso->>'estrutura')::int) into anterior from rpg9.vinculos v
        where v.ficha_id=trabalho.ficha_id and v.carta_id=carta.id and v.quantidade>0 and not v.descartada for update;
        if not found or not carta.uso?'estrutura' or carta.tipo not in ('Arma','Proteção') then return null; end if;
        atual:=least((carta.uso->>'estrutura')::int,anterior+(trabalho.regra->>'estrutura')::int);
        update rpg9.vinculos set estrutura_atual=atual where ficha_id=trabalho.ficha_id and carta_id=carta.id;
    else
        if exists (select from rpg9.bloqueios_cartas b where b.ficha_id=trabalho.ficha_id and b.carta_id=carta.id)
            or exists (select from rpg9.vinculos v where v.ficha_id=trabalho.ficha_id and v.carta_id=carta.id
                and (v.quantidade+unidades_entregues>9999 or (carta.uso?'estrutura' and v.quantidade>0))) then
            return null;
        end if;
        insert into rpg9.destinos_carta(sala_id,ficha_id,carta_id)
        values(trabalho.sala_id,trabalho.ficha_id,carta.id) on conflict do nothing;
        insert into rpg9.vinculos as v (sala_id,ficha_id,carta_id,no_monte,quantidade)
        values(trabalho.sala_id,trabalho.ficha_id,carta.id,true,unidades_entregues)
        on conflict(ficha_id,carta_id) do update set
            quantidade=v.quantidade+excluded.quantidade,
            descartada=false,
            vinculo_obrigatorio=case when v.quantidade=0 and v.descartada then excluded.vinculo_obrigatorio
                else v.vinculo_obrigatorio end,
            estrutura_atual=case when v.quantidade>0 then v.estrutura_atual end,
            desgaste=case when v.quantidade>0 then v.desgaste else 0 end;
    end if;
    update rpg9.fichas set revisao=revisao+1 where id=trabalho.ficha_id;
    if trabalho.equipamento_id is not null then
        return format('%s · Estrutura %s → %s/%s.',carta.nome,anterior,atual,carta.uso->>'estrutura');
    end if;
    return format('%s × %s entregue(s) ao inventário.',unidades_entregues,carta.nome);
end $$;

create function rpg9.concluir_trabalhos(sala uuid, marco bigint) returns void
language plpgsql set search_path='' as $$
declare
    trabalho rpg9.trabalhos;
    ficha rpg9.fichas;
    resultado text;
    estado_final text;
begin
    for trabalho in select t.* from rpg9.trabalhos t where t.sala_id=sala and t.estado='pendente'
        and t.prazo=marco order by t.id for update
    loop
        select f.* into strict ficha from rpg9.fichas f where f.id=trabalho.ficha_id for no key update;
        estado_final:='concluido';
        if not trabalho.teste_aprovado then
            estado_final:='falhou';
            resultado:='Falha. Os ingredientes usados não são recuperados.';
        else
            resultado:=rpg9.entregar_trabalho(trabalho);
            if resultado is null then
                estado_final:=case when trabalho.equipamento_id is null then 'pronto' else 'falhou' end;
                resultado:=case when estado_final='pronto' then 'Resultado pronto para recolher quando o inventário permitir.'
                    else 'O equipamento ficou indisponível para a reparação.' end;
            end if;
        end if;
        update rpg9.trabalhos set estado=estado_final,desfecho=trabalho.teste_resumo||resultado where id=trabalho.id;
        perform rpg9.publicar_tempo(sala,trabalho.chat_id,format('Oficina · %s · %s · %s%s',
            ficha.nome,trabalho.nome,trabalho.teste_resumo,resultado));
    end loop;
end $$;

create function rpg9.iniciar_trabalho(sala public.salas, pedido jsonb) returns uuid
language plpgsql set search_path='' as $$
declare
    trabalho uuid := (pedido->>'id')::uuid;
    ficha rpg9.fichas;
    receita rpg9.receitas;
    equipamento uuid := (pedido->>'equipamento_id')::uuid;
    equipamento_nome text;
    ingrediente record;
    teste jsonb;
    resumo text:='';
    aprovado boolean:=true;
    redutor integer;
    faces integer;
    dado integer;
    parcela jsonb;
    agora bigint := rpg9.minuto_da_mesa(sala.id);
    prazo bigint;
    mestre boolean := sala.mestre_id=auth.uid();
begin
    select f.* into ficha from rpg9.fichas f where f.sala_id=sala.id and f.id=(pedido->>'ficha_id')::uuid
        and (mestre or f.dono_id=auth.uid()) and (f.tipo='npc' or (f.tipo='jogador' and f.formacao_confirmada))
        and rpg9.ficha_na_cena(sala.id,f.id) for no key update;
    if not found then raise exception 'Escolha uma ficha formada que você controla nesta cena.'; end if;
    if trabalho is null then raise exception 'Reabra o pedido de oficina.'; end if;
    if exists (select from rpg9.trabalhos t where t.id=trabalho and t.sala_id=sala.id and t.ficha_id=ficha.id
        and t.autor_id=auth.uid() and t.receita_id=(pedido->>'receita_id')::uuid and t.equipamento_id is not distinct from equipamento) then
        return trabalho;
    end if;
    if ficha.revisao is distinct from (pedido->>'ficha_revisao')::int then
        raise exception 'A ficha mudou. Confira o inventário e reabra o pedido.';
    end if;
    select * into receita from rpg9.receitas r where r.sala_id=sala.id and r.id=(pedido->>'receita_id')::uuid
        and (mestre or r.disponivel) and r.revisao=(pedido->>'receita_revisao')::int;
    if not found then raise exception 'Receita indisponível ou alterada. Reabra a oficina.'; end if;
    perform rpg9.conferir_condicao(sala.id,ficha.id,'usar');
    redutor:=rpg9.redutor(sala.id,ficha.id);
    if not mestre and receita.regra?'teste' and rpg9.pendencias_direcionadas(sala) @> '[{"pode_rolar":true}]'::jsonb then
        raise exception 'Realize o teste pendente no chat antes de iniciar esta receita.';
    end if;
    if receita.regra->>'tipo'='reparar' then
        select c.nome into equipamento_nome from rpg9.cartas c join rpg9.vinculos v on v.sala_id=c.sala_id and v.carta_id=c.id
        where c.sala_id=sala.id and c.id=equipamento and v.ficha_id=ficha.id and v.quantidade>0 and not v.descartada
            and not c.basica and c.estrutural is null and c.tipo in ('Arma','Proteção') and c.uso?'estrutura'
            and v.estrutura_atual < (c.uso->>'estrutura')::int;
        if not found then raise exception 'Escolha uma arma ou proteção danificada no inventário.'; end if;
        if exists(select from rpg9.trabalhos t where t.ficha_id=ficha.id and t.equipamento_id=equipamento and t.estado='pendente') then
            raise exception 'Este equipamento já está em reparação.';
        end if;
    else
        if equipamento is not null then raise exception 'A fabricação entrega uma carta, sem equipamento para reparar.'; end if;
        if not exists(select from rpg9.cartas c where c.sala_id=sala.id and c.id=(receita.regra->>'resultado_id')::uuid
            and not c.basica and c.estrutural is null and not exists (
                select from rpg9.bloqueios_cartas b where b.ficha_id=ficha.id and b.carta_id=c.id)) then
            raise exception 'A ficha não pode receber o resultado desta receita.';
        end if;
    end if;

    for ingrediente in
        select (i->>'carta_id')::uuid id,(i->>'quantidade')::int quantidade,c.nome
        from jsonb_array_elements(receita.regra->'ingredientes') i
        left join rpg9.cartas c on c.sala_id=sala.id and c.id=(i->>'carta_id')::uuid
            and not c.basica and c.estrutural is null and not c.uso?'estrutura'
        order by 1
    loop
        update rpg9.vinculos v set quantidade=v.quantidade-ingrediente.quantidade,
            no_monte=v.no_monte or v.quantidade=ingrediente.quantidade,
            descartada=v.quantidade=ingrediente.quantidade,
            empunhada=v.empunhada and v.quantidade>ingrediente.quantidade,
            pronta_turno=case when v.quantidade=ingrediente.quantidade then 0 else v.pronta_turno end
        where v.sala_id=sala.id and v.ficha_id=ficha.id and v.carta_id=ingrediente.id
            and ingrediente.nome is not null and v.quantidade>=ingrediente.quantidade
            and not v.descartada and coalesce(v.vinculo_obrigatorio,'liberado')='liberado'
            and not exists(select from rpg9.bloqueios_cartas b where b.ficha_id=ficha.id and b.carta_id=v.carta_id);
        if not found then
            raise exception 'Ingredientes insuficientes ou indisponíveis: % × %.',ingrediente.quantidade,coalesce(ingrediente.nome,'carta removida');
        end if;
    end loop;
    teste:=receita.regra->'teste';
    if teste is not null then
        faces:=rpg9.dado_faces();
        dado:=rpg9.rolar_dx(faces);
        parcela:=rpg9.parcela_carta(ficha,dado,teste->>'atributo',0,false,0,redutor,false);
        aprovado:=(parcela->>'total')::bigint>=(teste->>'nd')::int;
        resumo:=format('1d%s → %s contra ND %s. ',faces,parcela->>'texto',teste->>'nd');
    end if;
    prazo:=agora+(receita.regra->>'duracao')::bigint*rpg9.minutos_por_unidade(receita.regra->>'unidade');
    insert into rpg9.trabalhos(id,sala_id,receita_id,ficha_id,autor_id,chat_id,nome,regra,equipamento_id,inicio,prazo,teste_aprovado,teste_resumo)
    values(trabalho,sala.id,receita.id,ficha.id,auth.uid(),coalesce(rpg9.cena_atual(),rpg9.sessao_ativa(sala.id)),
        receita.nome,receita.regra,equipamento,agora,prazo,aprovado,resumo);
    update rpg9.fichas set revisao=revisao+1 where id=ficha.id;
    perform rpg9.publicar_dado(sala.id,format('Oficina · %s iniciou %s%s. %s Conclusão no dia %s, %sh%s.',
        ficha.nome,receita.nome,coalesce(' · '||equipamento_nome,''),
        case when jsonb_array_length(receita.regra->'ingredientes')>0 then 'Ingredientes consumidos.' else '' end,
        prazo/1440+1,lpad((prazo%1440/60)::text,2,'0'),lpad((prazo%60)::text,2,'0')));
    if prazo=agora then perform rpg9.concluir_trabalhos(sala.id,agora); end if;
    return trabalho;
end $$;

create function rpg9.recolher_trabalho(sala public.salas, pedido jsonb) returns uuid
language plpgsql set search_path='' as $$
declare
    trabalho rpg9.trabalhos;
    resultado text;
begin
    select t.* into trabalho from rpg9.trabalhos t join rpg9.fichas f on f.id=t.ficha_id
    where t.sala_id=sala.id and t.id=(pedido->>'id')::uuid and rpg9.ficha_na_cena(sala.id,f.id)
        and (sala.mestre_id=auth.uid() or f.dono_id=auth.uid()) for update of t;
    if not found then raise exception 'Trabalho indisponível para esta ficha.'; end if;
    if trabalho.estado='concluido' then return trabalho.id; end if;
    if trabalho.estado<>'pronto' then raise exception 'O resultado ainda não está disponível.'; end if;
    resultado:=rpg9.entregar_trabalho(trabalho);
    if resultado is null then raise exception 'O inventário ainda não pode receber o resultado.'; end if;
    update rpg9.trabalhos set estado='concluido',desfecho=trabalho.teste_resumo||resultado where id=trabalho.id;
    perform rpg9.publicar_tempo(sala.id,trabalho.chat_id,format('Oficina · %s · %s',trabalho.nome,resultado));
    return trabalho.id;
end $$;

create function rpg9.estado_oficina(sala public.salas) returns jsonb
language sql stable set search_path='' as $$
    select jsonb_build_object(
        'receitas',coalesce((select jsonb_agg(
            (to_jsonb(r)-'sala_id') || jsonb_build_object('resultado_nome',c.nome,'ingredientes',
                (select coalesce(jsonb_agg(i.valor || jsonb_build_object('nome',item.nome) order by i.pos),'[]')
                from jsonb_array_elements(r.regra->'ingredientes') with ordinality i(valor,pos)
                left join rpg9.cartas item on item.sala_id=r.sala_id and item.id=(i.valor->>'carta_id')::uuid))
            order by r.nome,r.id)
            from rpg9.receitas r left join rpg9.cartas c on c.sala_id=r.sala_id and c.id=(r.regra->>'resultado_id')::uuid
            where r.sala_id=sala.id and (sala.mestre_id=auth.uid() or r.disponivel)),'[]'),
        'trabalhos',coalesce((
            with visiveis as (
                select t.id,t.inicio,t.nome,f.nome ficha,f.id ficha_id,t.prazo,t.estado,t.desfecho
                from rpg9.trabalhos t join rpg9.fichas f on f.id=t.ficha_id
                where t.sala_id=sala.id and (sala.mestre_id=auth.uid() or f.dono_id=auth.uid())
            ), em_exibicao as (
                select * from visiveis where estado in ('pendente','pronto')
                union all
                (select * from visiveis where estado in ('concluido','falhou') order by inicio desc,id limit 25)
            )
            select jsonb_agg(to_jsonb(t)-'inicio' order by (t.estado in ('pendente','pronto')) desc,t.inicio desc,t.id)
            from em_exibicao t
        ),'[]'));
$$;

revoke execute on function rpg9.salvar_receita(uuid,jsonb),rpg9.entregar_trabalho(rpg9.trabalhos),
    rpg9.concluir_trabalhos(uuid,bigint),rpg9.iniciar_trabalho(public.salas,jsonb),
    rpg9.recolher_trabalho(public.salas,jsonb),rpg9.estado_oficina(public.salas) from public,anon,authenticated;

-- Integrar com o despacho autorizado, o relógio e o uso de cartas, preservando seus controles.
create function pg_temp.rpg9_integrar_oficina(rotina regprocedure, antes text, depois text) returns void
language plpgsql set search_path='' as $$
declare fonte text := pg_get_functiondef(rotina);
begin
    if length(fonte)-length(replace(fonte,antes,''))<>length(antes) then
        raise exception 'Confira a integração da oficina em %.',rotina;
    end if;
    execute replace(fonte,antes,depois);
end $$;

select pg_temp.rpg9_integrar_oficina('rpg9.operar(uuid,text,jsonb)',
$antes$if not v_mestre and p_acao in ('avancar_relogio'$antes$,
$depois$if not v_mestre and p_acao in ('salvar_receita','avancar_relogio'$depois$);
select pg_temp.rpg9_integrar_oficina('rpg9.operar(uuid,text,jsonb)',
$antes$if (p_acao in ('avancar_relogio'$antes$,
$depois$if (p_acao in ('iniciar_trabalho','recolher_trabalho','avancar_relogio'$depois$);
select pg_temp.rpg9_integrar_oficina('rpg9.operar(uuid,text,jsonb)',
$antes$if p_acao in ('avancar_relogio'$antes$,
$depois$if p_acao in ('iniciar_trabalho','recolher_trabalho','avancar_relogio'$depois$);
select pg_temp.rpg9_integrar_oficina('rpg9.operar(uuid,text,jsonb)',
$antes$        when 'avancar_relogio' then$antes$,
$depois$        when 'salvar_receita' then v_id:=rpg9.salvar_receita(p_sala,p_dados);
        when 'iniciar_trabalho' then v_id:=rpg9.iniciar_trabalho(v_sala,p_dados);
        when 'recolher_trabalho' then v_id:=rpg9.recolher_trabalho(v_sala,p_dados);
        when 'avancar_relogio' then$depois$);

select pg_temp.rpg9_integrar_oficina('rpg9.estado(uuid)',
$antes$'minuto_narrativo',v_mesa.minuto_narrativo,$antes$,
$depois$'minuto_narrativo',v_mesa.minuto_narrativo,'oficina',rpg9.estado_oficina(v_sala),$depois$);

select pg_temp.rpg9_integrar_oficina('rpg9.avancar_relogio(uuid,jsonb)',
$antes$        ) v;$antes$,
$depois$            union all
            select min(t.prazo) from rpg9.trabalhos t where t.sala_id=sala and t.estado='pendente'
                and t.prazo>atual and t.prazo<=destino
        ) v;$depois$);
select pg_temp.rpg9_integrar_oficina('rpg9.avancar_relogio(uuid,jsonb)',
$antes$        atual:=marco;$antes$,
$depois$        perform rpg9.concluir_trabalhos(sala,marco);
        atual:=marco;$depois$);

select pg_temp.rpg9_integrar_oficina('rpg9.validar_uso(jsonb)',
$antes$'afinidades','recarga']$antes$,
$depois$'afinidades','recarga','consumo','destino_esgotado']$depois$);
select pg_temp.rpg9_integrar_oficina('rpg9.validar_uso(jsonb)',
$antes$    if p?'recarga'$antes$,
$depois$    if (p?'consumo' and (p->'consumo')::text !~ '^[1-9][0-9]{0,3}$')
        or (p?'destino_esgotado' and (coalesce(p->>'destino_esgotado','') not in ('mao','monte','descarte')
            or (p?'consumo' or p->'cargas'='true'::jsonb or p->>'destino'='consumir') is not true)) then
        raise exception 'Informe o consumo inteiro e um destino válido ao esgotar.';
    end if;
    if p?'recarga'$depois$);

select pg_temp.rpg9_integrar_oficina('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)',
$antes$ q integer; destino text;$antes$,
$depois$ q integer; consumo integer; destino text;$depois$);
select pg_temp.rpg9_integrar_oficina('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)',
$antes$            if destino='consumir' or (not v_aparar and coalesce((v_carta.uso->>'cargas')::boolean,false)) then
                update rpg9.vinculos set quantidade=quantidade-1 where ficha_id=v_ficha.id and carta_id=v_carta.id and quantidade>0 returning quantidade into q;
                if not found then raise exception 'Sem doses ou cargas de %.',v_carta.nome; end if;
                v_linha:=v_linha||format(' · Restam %s carga(s)',q);
                if q=0 and destino='consumir' then destino:='descarte'; end if;
            end if;$antes$,
$depois$            if not v_aparar and (v_carta.uso?'consumo' or destino='consumir' or v_carta.uso->'cargas'='true'::jsonb) then
                consumo:=coalesce((v_carta.uso->>'consumo')::int,1);
                update rpg9.vinculos set quantidade=quantidade-consumo
                where ficha_id=v_ficha.id and carta_id=v_carta.id and quantidade>=consumo returning quantidade into q;
                if not found then raise exception 'Doses ou cargas insuficientes de % (uso exige %).',v_carta.nome,consumo; end if;
                v_linha:=v_linha||format(' · Gastou %s dose(s)/carga(s) · Restam %s',consumo,q);
                if q=0 then
                    destino:=coalesce(v_carta.uso->>'destino_esgotado',case when destino='consumir' then 'descarte' else destino end);
                end if;
            end if;$depois$);

select pg_temp.rpg9_integrar_oficina('rpg9.vincular(public.salas,jsonb)',
$antes$    elsif acao='transferir' then
        if not mestre or$antes$,
$depois$    elsif acao='transferir' then
        if exists(select from rpg9.trabalhos t where t.ficha_id=ficha.id and t.equipamento_id=carta.id and t.estado='pendente') then
            raise exception 'Aguarde a reparação antes de transferir este equipamento.';
        end if;
        if not mestre or$depois$);

select pg_temp.rpg9_integrar_oficina('rpg9.vincular(public.salas,jsonb)',
$antes$    if acao='reparar' then
        if not mestre or$antes$,
$depois$    if acao='reparar' then
        if p_dados?'revisao' and ficha.revisao is distinct from (p_dados->>'revisao')::int then
            raise exception 'A ficha mudou. Confira a Estrutura antes de editar.';
        end if;
        if not mestre or$depois$);

select pg_temp.rpg9_integrar_oficina('rpg9.vincular(public.salas,jsonb)',
$antes$    elsif acao='quantidade' then
        if not mestre or$antes$,
$depois$    elsif acao='quantidade' then
        if p_dados?'revisao' and ficha.revisao is distinct from (p_dados->>'revisao')::int then
            raise exception 'A ficha mudou. Confira o saldo antes de editar.';
        end if;
        if not mestre or$depois$);
