-- RPG 9: pontos de evolução (PE) e nível mínimo das cartas.
-- Fichas confirmadas e saldos existentes são preservados.
-- Cartas legadas sem uso.nivel_minimo têm requisito 1.
alter table rpg9.fichas add column nivel_evolucao_maximo integer not null default 1 check(nivel_evolucao_maximo between 1 and 999);
update rpg9.fichas set nivel_evolucao_maximo=nivel where nivel<>1;

create or replace function rpg9.custo_evolucao(p_de integer,p_para integer) returns integer
language sql immutable set search_path='' as $$
 select case when p_para<=p_de then 0 else
  greatest(0,least(p_para,0)-p_de)
  + (greatest(0,p_para)*(greatest(0,p_para)+1)-greatest(0,p_de)*(greatest(0,p_de)+1))/2
 end
$$;

create or replace function rpg9.nivel_carta(p_uso jsonb) returns integer
language sql immutable set search_path='' as $$
 select coalesce((p_uso->>'nivel_minimo')::integer,1)
$$;

revoke all on function rpg9.custo_evolucao(integer,integer), rpg9.nivel_carta(jsonb) from public,anon,authenticated;

CREATE OR REPLACE FUNCTION rpg9.conferir_cartas(p_sala uuid, p_ficha uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    ficha rpg9.fichas;
    limite integer;
    custo bigint;
begin
    if exists(select from rpg9.mesas m where m.sala_id=p_sala and (
        (select count(*) from rpg9.vinculos v where v.ficha_id=p_ficha and not v.no_monte)>m.max_cartas_mao
        or (select count(*) from rpg9.vinculos v join rpg9.cartas c on c.id=v.carta_id where v.ficha_id=p_ficha and not v.no_monte
            and ((v.empunhada and coalesce((c.uso->>'empunhar')::boolean,false)) or (c.tipo='Proteção' and not coalesce((c.uso->>'empunhar')::boolean,false))))>m.max_equipadas)) then
        raise exception 'O limite de cartas na Mão ou de equipamentos em uso foi atingido.'; end if;
    select * into ficha from rpg9.fichas where sala_id=p_sala and id=p_ficha and tipo='jogador';
    if not found then return; end if;
    if exists(select from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id where v.sala_id=p_sala and v.ficha_id=p_ficha and not v.no_monte and not c.basica and ficha.nivel<rpg9.nivel_carta(c.uso)) then
        raise exception 'Nível insuficiente para uma carta na Mão. Guarde a carta no Monte antes de alterar seu requisito ou nível.';
    end if;
    limite := rpg9.limite_mao(p_sala,ficha.nivel);
    custo := rpg9.custo_cartas(p_sala,p_ficha,true);
    if custo > limite then
        raise exception 'A mão de % soma % PA e o limite é % PA. Guarde uma carta no monte primeiro.',ficha.nome,custo,limite;
    end if;
    if not ficha.formacao_confirmada then
        select pa_cartas_iniciais into limite from rpg9.mesas where sala_id=p_sala;
        custo := rpg9.custo_cartas(p_sala,p_ficha,false);
        if custo > limite then
            raise exception 'As cartas iniciais somam % PA e o orçamento é % PA. Retire uma escolha primeiro.',custo,limite;
        end if;
    end if;
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.confirmar_formacao(p_sala salas, p_dados jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    v_ficha rpg9.fichas;
    v_mesa rpg9.mesas;
    v_custo bigint;
begin
    select * into v_ficha from rpg9.fichas
    where sala_id=p_sala.id and id=(p_dados->>'id')::uuid and tipo='jogador'
        and (dono_id=auth.uid() or p_sala.mestre_id=auth.uid()) for update;
    if not found or v_ficha.revisao is distinct from (p_dados->>'revisao')::integer then
        raise exception 'A ficha mudou ou está indisponível. Reabra a ficha antes de confirmar.';
    end if;
    if v_ficha.formacao_confirmada then raise exception 'A formação já foi confirmada.'; end if;
    select * into strict v_mesa from rpg9.mesas where sala_id=p_sala.id;
    if rpg9.pontos_gastos(v_ficha.atributos) > v_mesa.pontos_iniciais + 2*(v_ficha.nivel - 1) then
        raise exception 'Os atributos base ultrapassam os pontos disponíveis.';
    end if;
    select coalesce(sum(c.pa),0) into v_custo
    from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
    where v.sala_id=p_sala.id and v.ficha_id=v_ficha.id and not c.basica;
    if v_custo > v_mesa.pa_cartas_iniciais then
        raise exception 'As cartas iniciais somam % PA. O orçamento da mesa é % PA.', v_custo, v_mesa.pa_cartas_iniciais;
    end if;
    update rpg9.fichas set formacao_confirmada=true, pontos_evolucao=v_mesa.pontos_iniciais+2*(v_ficha.nivel-1)-rpg9.pontos_gastos(v_ficha.atributos), nivel_evolucao_maximo=v_ficha.nivel, revisao=revisao+1 where id=v_ficha.id;
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.pontos_gastos(p_atributos jsonb)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
    select coalesce(sum(rpg9.custo_evolucao(0,greatest(0,valor))),0)::int - least(4,coalesce(sum(greatest(0,-valor)),0))::int
    from (select value::integer valor from jsonb_each_text(p_atributos)) x;
$function$;

CREATE OR REPLACE FUNCTION rpg9.puxar_do_monte(p_sala uuid, p_ficha uuid, p_movimento integer, p_pronta integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    ficha rpg9.fichas;
    carta uuid;
    espaco bigint;
begin
    select * into ficha from rpg9.fichas where sala_id=p_sala and id=p_ficha
        and (tipo='npc' or (tipo='jogador' and formacao_confirmada));
    if not found or (select count(*) from rpg9.vinculos v where v.ficha_id=p_ficha and not v.no_monte)>=(select max_cartas_mao from rpg9.mesas where sala_id=p_sala) or (p_movimento is not null and ficha.ultima_troca_cartas=p_movimento) then return null; end if;
    if ficha.tipo='jogador' then
        espaco := rpg9.limite_mao(p_sala,ficha.nivel)-rpg9.custo_cartas(p_sala,ficha.id,true);
    end if;
    select c.id into carta from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
    where v.sala_id=p_sala and v.ficha_id=ficha.id and v.no_monte and not v.descartada and v.quantidade>0 and not c.basica
        and (ficha.tipo<>'jogador' or ficha.nivel>=rpg9.nivel_carta(c.uso))
        and (espaco is null or coalesce(c.pa,0)<=espaco)
        and (c.tipo<>'Proteção' or coalesce((c.uso->>'empunhar')::boolean,false) or coalesce((select m.max_equipadas>(
            select count(*) from rpg9.vinculos e join rpg9.cartas t on t.id=e.carta_id where e.ficha_id=p_ficha and not e.no_monte
            and ((e.empunhada and coalesce((t.uso->>'empunhar')::boolean,false)) or (t.tipo='Proteção' and not coalesce((t.uso->>'empunhar')::boolean,false)))) from rpg9.mesas m where m.sala_id=p_sala),true))
    order by random() limit 1;
    if carta is not null then
        update rpg9.vinculos set no_monte=false,pronta_turno=p_pronta where ficha_id=ficha.id and carta_id=carta;
        update rpg9.fichas set ultima_troca_cartas=coalesce(p_movimento,ultima_troca_cartas),revisao=revisao+1
        where id=ficha.id;
    end if;
    return carta;
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.salvar_ficha(p_sala salas, p_dados jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    pos record;
    v_id uuid := (p_dados->>'id')::uuid;
    v_tipo text := coalesce(p_dados->>'tipo', 'jogador');
    v_nivel integer := (p_dados->>'nivel')::integer;
    v_atributos jsonb := '{}';
    v_atuais jsonb := '{}';
    v_forcas jsonb := '{}';
    v_atributo text;
    v_base integer;
    v_atual integer;
    v_forca text;
    v_maximo integer;
    v_limite integer;
    v_pa integer := (p_dados->>'pa')::integer;
    v_pa_turno integer := (p_dados->>'pa_turno')::integer;
    v_nome text := trim(p_dados->>'nome');
    v_codigo text;
    v_vinculos uuid[] := array[]::uuid[];
    v_carta uuid;
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_notas text := coalesce(p_dados->>'notas', '');
    v_itens text;
    v_confirmado boolean;
    v_no_monte boolean;
    v_ficha rpg9.fichas;
    v_pendentes integer := 0;
    v_incremento integer := 0;
    v_antigo integer;
    v_manual integer := v_pa_turno;
    v_evoluir boolean := coalesce((p_dados->>'evoluir')::boolean,false);
begin
    if v_nivel is null or v_nivel not between 1 and 999 then
        raise exception 'Informe um nível entre 1 e 999.';
    end if;
    if v_id is not null then
        select * into v_ficha from rpg9.fichas
        where sala_id=p_sala.id and id=v_id and (v_mestre or dono_id=auth.uid())
            and revisao=(p_dados->>'revisao')::integer;
        if not found then raise exception 'A ficha foi atualizada ou está indisponível. Reabra a ficha antes de salvar.'; end if;
        v_pendentes := v_ficha.pontos_evolucao;
        if not (p_dados ? 'pa_turno') then v_manual := v_ficha.pa_turno_manual; end if;
    end if;
    if v_evoluir and (v_ficha.tipo is distinct from 'jogador' or not v_ficha.formacao_confirmada
        or v_pendentes = 0 or v_nivel is distinct from v_ficha.nivel) then
        raise exception 'Esta ficha não tem pontos de evolução disponíveis.';
    end if;
    if not v_mestre or v_evoluir then
        if v_nivel is distinct from coalesce(v_ficha.nivel,1) then
            raise exception 'Somente o mestre pode aprovar mudanças de nível.';
        end if;
        v_manual := v_ficha.pa_turno_manual;
        v_pa := v_ficha.pa;
    elsif v_ficha.tipo='jogador' and v_ficha.formacao_confirmada then
        v_pendentes := v_pendentes + 2*greatest(0,v_nivel-v_ficha.nivel_evolucao_maximo);
    end if;
    v_itens := case when p_dados ? 'itens_livres' then coalesce(p_dados->>'itens_livres','')
                    else coalesce(v_ficha.itens_livres,'') end;
    v_pa_turno := coalesce(v_manual,2+(v_nivel-1)/3);
    v_pa := coalesce(v_pa, case when v_id is not null
        then greatest(-2147483648::bigint,least(2147483647::bigint,
            v_ficha.pa::bigint + v_pa_turno - v_ficha.pa_turno))::integer else v_pa_turno end);

    foreach v_atributo in array array['F','A','V','I','P','D','E','C','S'] loop
        v_base := (p_dados->'atributos'->>v_atributo)::integer;
        v_atual := (p_dados->'atuais'->>v_atributo)::integer;
        if not coalesce(v_base between -9999 and 9999, true) or
           not coalesce(v_atual between -9999 and 9999, true) then
            raise exception 'Valor de atributo fora do intervalo.';
        end if;
        if v_ficha.tipo='jogador' and v_ficha.formacao_confirmada and (not v_mestre or v_evoluir) then
            v_antigo := (v_ficha.atributos->>v_atributo)::integer;
            if v_base is distinct from v_antigo then
                if not v_evoluir or v_base is null or v_base <= coalesce(v_antigo,0) then
                    raise exception 'Os atributos Base estão travados. Use apenas os novos pontos de evolução.';
                end if;
                v_incremento := v_incremento + rpg9.custo_evolucao(coalesce(v_antigo,0),v_base);
            end if;
        end if;
        v_atributos := v_atributos || jsonb_build_object(v_atributo, v_base);
        v_atuais := v_atuais || jsonb_build_object(v_atributo, v_atual);
    end loop;

    if v_evoluir then
        if v_incremento < 1 or v_incremento > v_pendentes then
            raise exception 'Distribua de 1 a % ponto(s) de evolução disponíveis.', v_pendentes;
        end if;
        v_pendentes := v_pendentes - v_incremento;
    end if;

    for v_forca, v_maximo in
        select f, case when count(valor) = 3 then greatest(1, 2 * (sum(valor)::integer + v_nivel)) end
        from (values ('FV', 'F'), ('FV', 'A'), ('FV', 'V'),
                     ('FM', 'I'), ('FM', 'P'), ('FM', 'D'),
                     ('FE', 'E'), ('FE', 'C'), ('FE', 'S')) as grupo(f, a)
        cross join lateral (select (v_atributos->>a)::integer as valor) x
        group by f
    loop
        v_limite := case when not v_mestre or v_evoluir then (v_ficha.forcas->v_forca->>'limite')::integer
                         else (p_dados->'forcas'->v_forca->>'limite')::integer end;
        v_maximo := coalesce(v_limite, v_maximo);
        if v_maximo < 1 then
            raise exception 'Uma Força existente tem máximo de pelo menos 1.';
        end if;
        v_atual := coalesce((p_dados->'forcas'->v_forca->>'atual')::integer, v_maximo);
        v_forcas := v_forcas || jsonb_build_object(v_forca,
            jsonb_build_object('maximo', v_maximo, 'atual', v_atual, 'limite', v_limite));
    end loop;

    if v_id is null then
        if v_tipo not in ('jogador', 'npc') or (v_tipo = 'npc' and p_sala.mestre_id <> auth.uid()) then
            raise exception 'Somente o mestre pode cadastrar NPCs.';
        end if;
        insert into rpg9.fichas (sala_id, dono_id, tipo, nome, nivel, atributos, atuais, forcas,
            pa, pa_turno, notas, itens_livres, pa_turno_manual, formacao_confirmada)
        values (p_sala.id, case when v_tipo = 'jogador' then auth.uid() end,
            v_tipo, v_nome, v_nivel, v_atributos, v_atuais, v_forcas, v_pa, v_pa_turno, v_notas, v_itens, v_manual, v_tipo <> 'jogador')
        on conflict (sala_id, dono_id) do nothing
        returning id into v_id;
        if not found then
            raise exception 'Você já tem uma ficha nesta sala. Abra a ficha existente para editá-la.';
        end if;
    else
        update rpg9.fichas
        set nome = v_nome, nivel = v_nivel, atributos = v_atributos, atuais = v_atuais, forcas = v_forcas,
            pa = v_pa, pa_turno = v_pa_turno, notas = v_notas, itens_livres=v_itens,
            pa_turno_manual=v_manual, pontos_evolucao=v_pendentes, nivel_evolucao_maximo=greatest(v_ficha.nivel_evolucao_maximo,v_nivel), revisao = revisao + 1
        where sala_id = p_sala.id and id = v_id and revisao = (p_dados->>'revisao')::integer
          and (p_sala.mestre_id = auth.uid() or dono_id = auth.uid());
        if not found then
            raise exception 'A ficha foi atualizada ou está indisponível. Reabra a ficha antes de salvar.';
        end if;
    end if;
    select tipo,formacao_confirmada into v_tipo,v_confirmado from rpg9.fichas where id=v_id;
    if p_dados?'posicoes_cartas' and (not v_mestre or not p_dados?'codigos_cartas' or jsonb_typeof(p_dados->'posicoes_cartas') is distinct from 'object') then
        raise exception 'O mestre pode restaurar as posições e quantidades dos IDs importados.'; end if;
    if p_dados ? 'codigos_cartas' then
        v_no_monte := (v_tipo='jogador' and v_confirmado)
            or (v_tipo='npc' and exists(select from rpg9.mesas where sala_id=p_sala.id
                and (modo_monte<>'escolha' or (turnos_ativos and inicio_turnos_cartas is not null))));
        if jsonb_typeof(p_dados->'codigos_cartas') is distinct from 'array' then
            raise exception 'Lista de IDs inválida.';
        end if;
        if jsonb_array_length(p_dados->'codigos_cartas') > 100 then
            raise exception 'A ficha aceita até 100 IDs de cartas.';
        end if;
        for v_codigo in select lower(trim(value)) from jsonb_array_elements_text(p_dados->'codigos_cartas') loop
            select c.id into v_carta from rpg9.cartas c where c.sala_id = p_sala.id and c.codigo = v_codigo and not c.basica
              and not exists(select from rpg9.bloqueios_cartas where ficha_id=v_id and carta_id=c.id)
              and (v_mestre or rpg9.ficha_tem_carta(p_sala.id,v_id,c.id));
            if not found then raise exception 'Carta % inexistente ou indisponível nesta sala.', v_codigo; end if;
            if v_carta = any(v_vinculos) then raise exception 'ID repetido na ficha: %.', v_codigo; end if;
            v_vinculos := array_append(v_vinculos, v_carta);
        end loop;
        if not v_no_monte then
            delete from rpg9.vinculos v using rpg9.cartas c
        where v.ficha_id = v_id and v.sala_id = p_sala.id and c.id = v.carta_id
          and not (c.id = any(v_vinculos)) and (v_mestre or rpg9.ficha_tem_carta(p_sala.id,v_id,c.id));
        end if;
        if v_mestre then
            insert into rpg9.destinos_carta (sala_id,ficha_id,carta_id)
            select p_sala.id,v_id,id from unnest(v_vinculos) id
            where exists(select from rpg9.fichas where sala_id=p_sala.id and id=v_id and tipo in ('jogador','npc'))
            on conflict do nothing;
        end if;
        insert into rpg9.vinculos (sala_id, ficha_id, carta_id, no_monte)
        select p_sala.id, v_id, id, v_no_monte from unnest(v_vinculos) id on conflict do nothing;
    end if;
    if p_dados?'posicoes_cartas' then
        for pos in select key as codigo,value as dados from jsonb_each(p_dados->'posicoes_cartas') loop
            select c.id into v_carta from rpg9.cartas c where c.sala_id=p_sala.id and c.codigo=pos.codigo and c.id=any(v_vinculos)
                and (coalesce(pos.dados->>'equipada','false')<>'true' or coalesce((c.uso->>'empunhar')::boolean,false));
            if not found or jsonb_typeof(pos.dados) is distinct from 'object' or pos.dados-array['zona','quantidade','preparo','equipada']<>'{}'
                or coalesce(pos.dados->>'zona','') not in ('mao','monte','descarte') or coalesce((pos.dados->'quantidade')::text,'1') !~ '^[0-9]{1,4}$'
                or coalesce((pos.dados->'preparo')::text,'0') !~ '^[0-9]{1,3}$' or coalesce(jsonb_typeof(pos.dados->'equipada'),'boolean')<>'boolean'
                or (coalesce((pos.dados->>'equipada')::boolean,false) and (pos.dados->>'zona'<>'mao' or coalesce((pos.dados->>'preparo')::int,0)>0))
                or (pos.dados->>'zona'<>'mao' and coalesce((pos.dados->>'preparo')::int,0)>0) then
                raise exception 'Confira a posição, o preparo e as quantidades de %.',pos.codigo; end if;
            update rpg9.vinculos v set no_monte=pos.dados->>'zona'<>'mao',descartada=pos.dados->>'zona'='descarte',
                quantidade=coalesce((pos.dados->>'quantidade')::int,v.quantidade),empunhada=coalesce((pos.dados->>'equipada')::boolean,false),
                pronta_turno=case when (pos.dados->>'preparo')::int>0 then (select passo from rpg9.fichas where id=v_id)+(pos.dados->>'preparo')::int else 0 end
            where v.ficha_id=v_id and v.carta_id=v_carta;
        end loop;
    end if;
    perform rpg9.conferir_cartas(p_sala.id,v_id);
    return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.usar_cartas_interno(p_sala salas, p_dados jsonb, p_defesa_dir boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_ficha rpg9.fichas;
    v_mesa rpg9.mesas;
    v_carta rpg9.cartas;
    v_acao jsonb;
    v_categoria text;
    v_usos_categoria bigint;
    v_categorias_turno jsonb;
    v_custo bigint := 0;
    v_reservado bigint;
    v_disponivel bigint;
    v_custo_carta bigint;
    v_usos integer;
    v_usos_cena integer;
    v_usos_por_carta jsonb;
    v_usos_na_cena jsonb;
    v_linhas text[] := '{}';
    v_linha text;
    v_resumo text;
    v_reacao boolean:=coalesce((p_dados->>'reagir')::boolean,false);
    v_aparar boolean; v_dados jsonb; v_consequencia jsonb; v_custos jsonb:='{}'; v_vez uuid;
    alvo uuid; atributo_defesa text; nome_alvo text; equipamento rpg9.vinculos; parcela record; total integer; q integer; destino text; autorizada boolean;
begin
    v_vez:=p_sala.turno_usuario;
    if not v_mestre and (p_sala.dado_modo = 'bloqueado' or
        (not v_reacao and p_sala.dado_modo = 'individual' and not exists (
            select 1 from public.participantes where sala_id = p_sala.id
                and usuario_id = auth.uid() and dado_autorizado
        )) or (not v_reacao and v_vez is not null and v_vez <> auth.uid())) then
        raise exception 'Aguarde o mestre liberar a ação para você.';
    end if;
    v_mesa:=rpg9.mesa_da_cena(p_sala.id);
    if v_mesa.turno is distinct from (p_dados->>'turno')::integer
        or v_mesa.sessao_ativa_id is distinct from (p_dados->>'sessao_id')::uuid then
        raise exception 'O turno ou a sessão mudou. Abra o seletor novamente.';
    end if;
    if p_dados ? 'turnos_ativos' and v_mesa.turnos_ativos is distinct from (p_dados->>'turnos_ativos')::boolean then
        raise exception 'A contagem mudou. Abra o seletor novamente.';
    end if;
    if p_dados ? 'cena_acoes' and v_mesa.cena_acoes is distinct from (p_dados->>'cena_acoes')::integer then
        raise exception 'O mestre iniciou outra cena. Abra o seletor novamente.';
    end if;
    select * into v_ficha from rpg9.fichas
    where sala_id = p_sala.id and id = (p_dados->>'ficha_id')::uuid and tipo <> 'modelo'
        and (v_mestre or dono_id = auth.uid());
    if not found then
        raise exception 'Ficha indisponível para esta ação.';
    end if;
    if v_ficha.revisao is distinct from (p_dados->>'revisao')::integer then
        raise exception 'A ficha mudou. Confira o saldo de PA antes de enviar novamente.';
    end if;
    if jsonb_typeof(p_dados->'acoes') is distinct from 'array' then
        raise exception 'Selecione as cartas que quer usar.';
    end if;
    if jsonb_array_length(p_dados->'acoes') not between 1 and 100 then
        raise exception 'Selecione de 1 a 100 ações.';
    end if;

    perform rpg9.redutor(p_sala.id,v_ficha.id);
    if not rpg9.ficha_na_cena(p_sala.id,v_ficha.id) then raise exception 'Escolha quem participa desta cena.'; end if;
    if v_reacao and not v_mestre and not p_defesa_dir then
        autorizada:=case when rpg9.cena_atual() is null then v_ficha.reacao else
            (select e.reacao from rpg9.elenco e where e.cena_id=rpg9.cena_atual() and e.ficha_id=v_ficha.id and e.participa) end;
        if not coalesce(autorizada,false) then raise exception 'Aguarde autorização para reagir.'; end if;
    end if;
    if v_reacao and jsonb_array_length(p_dados->'acoes')<>1 then raise exception 'Escolha uma carta para a reação.'; end if;
    v_reservado := case when v_mesa.turnos_ativos then rpg9.pa_de_protecao(p_sala.id, v_ficha.id) else 0 end;
    v_disponivel := greatest(0, v_ficha.pa - v_reservado);
    v_usos_por_carta := v_ficha.usos_cartas_turno;
    v_usos_na_cena := case when rpg9.cena_atual() is null then v_ficha.usos_cartas_cena else
        (select usos from rpg9.elenco where cena_id=rpg9.cena_atual() and ficha_id=v_ficha.id) end;
    v_categorias_turno := v_ficha.usos_categorias_turno;
    for v_acao in select a.value from jsonb_array_elements(p_dados->'acoes') with ordinality a order by a.ordinality loop
        select c.* into v_carta from rpg9.cartas c
        where c.sala_id = p_sala.id and c.id = (v_acao->>'id')::uuid and (
            (c.basica and rpg9.pode_usar_basica(p_sala.id, v_ficha.id, c.id))
            or (not c.basica and exists (select from rpg9.vinculos v where v.sala_id = c.sala_id
                and v.carta_id = c.id and v.ficha_id = v_ficha.id
                and not v.no_monte and v.pronta_turno <= v_ficha.passo and v.quantidade>0 and (not coalesce((c.uso->>'empunhar')::boolean,false) or v.empunhada))
                and (v_mestre or rpg9.ficha_tem_carta(p_sala.id, v_ficha.id, c.id)))
        );
        if not found or (v_mesa.turnos_ativos and v_carta.pa is null and not(v_reacao and v_carta.uso?'aparar')) then
            raise exception 'Selecione ações disponíveis com custo em PA definido.';
        end if;
        if v_ficha.tipo='jogador' and not v_carta.basica and v_ficha.nivel<rpg9.nivel_carta(v_carta.uso) then
            raise exception '% exige nível %.',v_carta.nome,rpg9.nivel_carta(v_carta.uso);
        end if;
        if v_carta.revisao is distinct from (v_acao->>'revisao')::integer then
            raise exception 'Uma carta selecionada mudou. Abra o seletor novamente.';
        end if;
        select * into equipamento from rpg9.vinculos where ficha_id=v_ficha.id and carta_id=v_carta.id;
        if coalesce(equipamento.estrutura_atual,(v_carta.uso->>'estrutura')::int)=0 then raise exception '% está sem estrutura.',v_carta.nome; end if;
        if v_carta.uso->>'desgaste'='faixas' and coalesce(equipamento.desgaste,0)>0 then
            v_carta.faixas:=array(select greatest(0,valor-equipamento.desgaste) from unnest(v_carta.faixas) with ordinality f(valor,n) order by n);
            if v_carta.faixas[2]=0 then raise exception '% precisa de reparo.',v_carta.nome; end if;
        end if;
        v_aparar:=v_reacao and v_carta.uso?'aparar';
        if v_reacao and not v_aparar and not coalesce((v_carta.uso->>'reacao')::boolean,false) then raise exception 'Esta carta não possui reação.'; end if;
        if v_aparar then
            v_carta.pa:=coalesce((v_carta.uso->'aparar'->>'pa')::int,0); v_carta.faixas:=null;
            v_carta.rolar_acerto:=true; v_carta.atributo_acerto:=v_carta.uso->'aparar'->>'atributo';
            v_carta.bonus_acerto:=coalesce((v_carta.uso->'aparar'->>'bonus')::int,0); v_carta.nivel_acerto:=false;
            if v_carta.uso->>'desgaste'='defesa' and coalesce(equipamento.desgaste,0)>0 then
                v_carta.bonus_acerto:=greatest(0,v_carta.bonus_acerto-equipamento.desgaste); end if;
            v_carta.categoria_id:='defesa'; v_carta.limite_uso:='livre';
        end if;
        if not v_reacao and v_carta.tipo = 'Proteção' and v_carta.pa > 0 then
            raise exception '% já está equipada e reserva % PA por turno.', v_carta.nome, v_carta.pa;
        end if;
        v_usos := case when v_mesa.turnos_ativos then coalesce((v_usos_por_carta->>v_carta.id::text)::integer, 0) else 0 end;
        if v_carta.limite_uso = 'turno' and v_usos > 0 then
            raise exception '% já foi usada neste turno.', v_carta.nome;
        end if;
        -- Cenas abertas antes desta migração guardavam apenas se a carta havia sido usada.
        v_usos_cena := coalesce(
            nullif(v_usos_na_cena->>v_carta.id::text, 'true')::integer,
            case when v_usos_na_cena ? v_carta.id::text then greatest(1, v_usos) else 0 end
        );
        if v_carta.limite_uso = 'cena' and v_usos_cena > 0 then
            raise exception '% já foi usada nesta cena.', v_carta.nome;
        end if;
        if v_mesa.turnos_ativos and v_usos >= v_carta.max_usos_turno then
            raise exception '% atingiu o limite de % usos neste turno.', v_carta.nome, v_carta.max_usos_turno;
        end if;
        if v_usos_cena >= v_carta.max_usos_cena then
            raise exception '% atingiu o limite de % usos nesta cena.', v_carta.nome, v_carta.max_usos_cena;
        end if;
        if v_mesa.turnos_ativos then
            v_categoria := coalesce(v_carta.categoria_id, rpg9.categoria_padrao(v_carta.tipo));
            v_usos_categoria := coalesce((v_categorias_turno->>v_categoria)::bigint, 0);
            v_custo_carta := v_carta.pa;
            if v_carta.limite_uso <> 'livre' and v_usos_categoria > 0 then
                -- O menor custo inicial para calcular a repetição é 1 PA.
                v_custo_carta := greatest(1, v_carta.pa)::bigint * (1::bigint << least(v_usos_categoria, 31)::integer);
            end if;
            v_custo := v_custo + v_custo_carta;
            if v_custo > v_disponivel then
                raise exception 'PA insuficiente para as ações selecionadas. % custa % PA no %º uso deste turno.',
                    v_carta.nome, v_custo_carta, v_usos + 1;
            end if;
            v_categorias_turno := v_categorias_turno || jsonb_build_object(v_categoria, v_usos_categoria + 1);
            v_usos_por_carta := jsonb_set(v_usos_por_carta, array[v_carta.id::text], to_jsonb(v_usos + 1));
        end if;
        v_usos_na_cena := v_usos_na_cena || jsonb_build_object(v_carta.id::text, v_usos_cena + 1);

        alvo := (v_acao->>'alvo_id')::uuid;
        atributo_defesa := nullif(v_acao->>'atributo_defesa','');
        if alvo is not null then
            if v_reacao or not v_carta.rolar_acerto or not coalesce((v_acao->>'rolar')::boolean,false)
                or coalesce(v_carta.uso->'consequencia','{}')='{}' then
                raise exception 'Para direcionar o ataque, use a rolagem de acerto de uma carta com consequência.';
            end if;
            if alvo=v_ficha.id or not rpg9.alvo_de_ataque(p_sala,alvo) then
                raise exception 'Escolha outro personagem disponível nesta cena.';
            end if;
            select nome into nome_alvo from rpg9.fichas where sala_id=p_sala.id and id=alvo;
        end if;
        v_dados:='{}'; v_consequencia:=case when v_aparar then '{}'::jsonb else coalesce(v_carta.uso->'consequencia','{}') end;
        for parcela in select * from jsonb_each_text(case when v_aparar then '{}'::jsonb else coalesce(v_carta.uso->'custo','{}') end) loop
            total:=coalesce((v_custos->>parcela.key)::int,0)+parcela.value::int;
            perform rpg9.saldo_reserva(v_ficha.forcas,parcela.key,total);
            v_custos:=v_custos||jsonb_build_object(parcela.key,total);
        end loop;
        v_resumo := regexp_replace(trim(v_carta.texto), '[[:space:]]+', ' ', 'g');
        if char_length(v_resumo) > 160 then
            v_resumo := left(v_resumo, 157) || '…';
        end if;
        v_linha := case when v_mesa.turnos_ativos then format('• %s (%s PA%s) · %s', v_carta.nome, v_custo_carta,
            case when v_usos > 0 then format(' · %sº uso', v_usos + 1) else '' end, v_resumo)
            else format('• %s · %s',v_carta.nome,v_resumo) end;
        if coalesce((v_acao->>'rolar')::boolean, false) then
            alvo := (v_acao->>'alvo_id')::uuid;
        atributo_defesa := nullif(v_acao->>'atributo_defesa','');
        if alvo is not null then
            if v_reacao or not v_carta.rolar_acerto or not coalesce((v_acao->>'rolar')::boolean,false)
                or coalesce(v_carta.uso->'consequencia','{}')='{}' then
                raise exception 'Para direcionar o ataque, use a rolagem de acerto de uma carta com consequência.';
            end if;
            if alvo=v_ficha.id or not rpg9.alvo_de_ataque(p_sala,alvo) then
                raise exception 'Escolha outro personagem disponível nesta cena.';
            end if;
            select nome into nome_alvo from rpg9.fichas where sala_id=p_sala.id and id=alvo;
        end if;
        v_dados:=rpg9.dados_da_carta(v_carta,v_ficha,coalesce((v_acao->>'bonus')::integer,0));
            v_linha:=v_linha||(v_dados->>'texto');
            if v_aparar and v_carta.uso?'desgaste' and (v_dados->>'d10_acerto')::int=1 and equipamento.carta_id is not null then
                update rpg9.vinculos set desgaste=least(9999,desgaste+1) where ficha_id=v_ficha.id and carta_id=v_carta.id returning desgaste into q;
                alvo := (v_acao->>'alvo_id')::uuid;
        atributo_defesa := nullif(v_acao->>'atributo_defesa','');
        if alvo is not null then
            if v_reacao or not v_carta.rolar_acerto or not coalesce((v_acao->>'rolar')::boolean,false)
                or coalesce(v_carta.uso->'consequencia','{}')='{}' then
                raise exception 'Para direcionar o ataque, use a rolagem de acerto de uma carta com consequência.';
            end if;
            if alvo=v_ficha.id or not rpg9.alvo_de_ataque(p_sala,alvo) then
                raise exception 'Escolha outro personagem disponível nesta cena.';
            end if;
            select nome into nome_alvo from rpg9.fichas where sala_id=p_sala.id and id=alvo;
        end if;
        v_dados:=v_dados||jsonb_build_object('desgaste',q); v_linha:=v_linha||' · Desgaste do equipamento: '||q;
            end if;
        end if;
        if alvo is not null then
            if v_dados->>'acerto' is null then raise exception 'A carta precisa gerar uma rolagem de acerto.'; end if;
            v_dados := v_dados||jsonb_build_object('alvo_direcionado',nome_alvo);
            v_linha := v_linha || ' · Alvo: ' || nome_alvo || ' · Aguardando defesa';
        end if;
        if v_reacao then v_linha:=v_linha||case when v_aparar then ' · Aparar' else ' · Reação' end; end if;
        insert into rpg9.cartas_em_jogo(sala_id,cena_id,ficha_id,carta_id,por_uso) values(p_sala.id,rpg9.cena_atual(),v_ficha.id,v_carta.id,true)
            on conflict(sala_id,cena_id,ficha_id,carta_id) do update set por_uso=true;
        insert into rpg9.acoes_cartas(sala_id,cena_id,sessao_id,turno,ficha_id,carta_id,personagem,nome,custo,dados,consequencia,situacao,alvejado_id,atributo_defesa)
            values(p_sala.id,rpg9.cena_atual(),v_mesa.sessao_ativa_id,v_mesa.turno,v_ficha.id,v_carta.id,v_ficha.nome,v_carta.nome,
            jsonb_build_object('PA',coalesce(v_custo_carta,0))||case when v_aparar then '{}'::jsonb else coalesce(v_carta.uso->'custo','{}') end,
            v_dados||jsonb_build_object('reacao',v_reacao),v_consequencia,case when v_consequencia='{}' then 'registrada' else 'pendente' end,alvo,case when alvo is not null then atributo_defesa end);
        destino:=case when v_aparar then 'mao' else coalesce(v_carta.uso->>'destino','mao') end;
        if not v_carta.basica then
            if destino='consumir' or (not v_aparar and coalesce((v_carta.uso->>'cargas')::boolean,false)) then
                update rpg9.vinculos set quantidade=quantidade-1 where ficha_id=v_ficha.id and carta_id=v_carta.id and quantidade>0 returning quantidade into q;
                if not found then raise exception 'Sem doses ou cargas de %.',v_carta.nome; end if;
                v_linha:=v_linha||format(' · Restam %s carga(s)',q);
                if q=0 and destino='consumir' then destino:='descarte'; end if;
            end if;
            if destino in ('monte','descarte') then
                update rpg9.vinculos set no_monte=true,descartada=(destino='descarte'),empunhada=false,pronta_turno=0
                where ficha_id=v_ficha.id and carta_id=v_carta.id;
            end if;
        end if;
        v_linhas := array_append(v_linhas, v_linha);
    end loop;

    if v_custos<>'{}' then
        perform rpg9.alterar_atuais(p_sala.id,v_ficha.id,(select jsonb_object_agg(key,-value::int) from jsonb_each_text(v_custos)));
        v_linhas:=array_append(v_linhas,'Custo ao usar · '||(select string_agg(value||' '||key,', ' order by key) from jsonb_each_text(v_custos)));
    end if;
    if rpg9.cena_atual() is not null then update rpg9.elenco set usos=v_usos_na_cena,reacao=case when v_reacao and not p_defesa_dir then false else reacao end
        where cena_id=rpg9.cena_atual() and ficha_id=v_ficha.id; end if;
    update rpg9.fichas
    set reacao=case when v_reacao and not p_defesa_dir and rpg9.cena_atual() is null then false else reacao end,pa = pa - v_custo, usos_cartas_turno = v_usos_por_carta, usos_cartas_cena = case when rpg9.cena_atual() is null then v_usos_na_cena else usos_cartas_cena end,
        usos_categorias_turno = v_categorias_turno, revisao = revisao + 1
    where sala_id = p_sala.id and id = v_ficha.id;
    if p_defesa_dir then return v_dados; end if;
    if not v_mesa.turnos_ativos then
        return rpg9.publicar_dado(p_sala.id,format(E'%s\n%s',v_ficha.nome,array_to_string(v_linhas,E'\n')));
    end if;
    return rpg9.publicar_dado(p_sala.id, format(
        E'%s · Turno %s\n%s\nNesta ação: %s PA · Restam %s/%s PA%s',
        v_ficha.nome, v_mesa.turno, array_to_string(v_linhas, E'\n'),
        v_custo, v_disponivel - v_custo, v_ficha.pa_turno,
        case when v_reservado > 0 then format(' · Proteções: %s PA reservados', v_reservado) else '' end));
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.validar_uso(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare n record; a jsonb:=p->'consequencia'; defesa jsonb:=p->'aparar';
begin
    if jsonb_typeof(p) is distinct from 'object' or p-array['custo','empunhar','reacao','destino','consequencia','aparar','cargas','estrutura','desgaste','nivel_minimo']<>'{}'
        or octet_length(p::text)>10000 then raise exception 'Configuração de uso inválida.'; end if;
    if p?'nivel_minimo' and coalesce((p->'nivel_minimo')::text,'') !~ '^[1-9][0-9]{0,2}
        if jsonb_typeof(p->'custo')<>'object' then raise exception 'Informe o custo em reservas.'; end if;
        for n in select * from jsonb_each(p->'custo') loop
            if n.key not in ('FV','FM','FE') or n.value::text !~ '^[1-9][0-9]{0,3}$' then raise exception 'Informe um custo inteiro positivo em FV, FM ou FE.'; end if;
        end loop;
    end if;
    if exists(select from jsonb_each(p) kv where key in ('empunhar','reacao','cargas') and jsonb_typeof(value)<>'boolean')
        or (p?'destino' and coalesce(p->>'destino','') not in ('mao','monte','descarte','consumir')) then raise exception 'Revise as opções de uso da carta.'; end if;
    if (p?'estrutura' and coalesce((p->'estrutura')::text,'') !~ '^[1-9][0-9]{0,3}$')
        or (p?'desgaste' and (coalesce(p->>'desgaste','') not in ('faixas','defesa') or defesa is null)) then
        raise exception 'Informe estrutura positiva e configure a defesa para usar desgaste.'; end if;
    if defesa is not null and (jsonb_typeof(defesa)<>'object' or coalesce(defesa->>'atributo','') not in ('F','A','V','I','P','D','E','C','S')
        or coalesce((defesa->'bonus')::text,'0') !~ '^-?[0-9]{1,4}$' or coalesce((defesa->'pa')::text,'0') !~ '^[0-9]{1,4}$') then raise exception 'Revise o atributo, bônus e PA da defesa.'; end if;
    if a is not null then
        if jsonb_typeof(a)<>'object' or a-array['titulo','texto','ajustes','duracao','reserva_dano','publico','reaplicar','resistencia']<>'{}'
            or coalesce(length(a->>'titulo'),0)>80 or coalesce(length(a->>'texto'),0)>2000
            or (a?'reserva_dano' and coalesce(a->>'reserva_dano','') not in ('FV','FM','FE'))
            or (a?'duracao' and coalesce((a->'duracao')::text,'') !~ '^[1-9][0-9]{0,3}$')
            or (a?'publico' and jsonb_typeof(a->'publico')<>'boolean') or (a?'reaplicar' and coalesce(a->>'reaplicar','') not in ('somar','renovar')) then raise exception 'Revise a consequência da carta.'; end if;
        perform rpg9.validar_ajustes(coalesce(a->'ajustes','{}'),false);
        if a ? 'resistencia' then
            if jsonb_typeof(a->'resistencia') is distinct from 'object'
                or (a->'resistencia')-array['atributo','nd','bonus','sucesso'] <> '{}'
                or coalesce(a->'resistencia'->>'atributo','') not in ('F','A','V','I','P','D','E','C','S')
                or coalesce((a->'resistencia'->'nd')::text,'') !~ '^[1-9][0-9]{0,3}$'
                or coalesce((a->'resistencia'->'bonus')::text,'0') !~ '^-?[0-9]{1,4}$'
                or (a->'resistencia' ? 'sucesso' and jsonb_typeof(a->'resistencia'->'sucesso') is distinct from 'string')
                or coalesce(length(a->'resistencia'->>'sucesso'),0)>400
                or a ? 'reserva_dano'
                or (a ? 'duracao' and not coalesce(a->'ajustes','{}') ?| array['modificador','por_turno'])
            then raise exception 'Revise atributo, ND, bônus e consequência da resistência. Use ajustes fixos, não dano da rolagem.'; end if;
        end if;
    end if;
    return p;
end;
$function$
 then raise exception 'Informe nível mínimo inteiro de 1 a 999.'; end if;
    if p?'custo' then
        if jsonb_typeof(p->'custo')<>'object' then raise exception 'Informe o custo em reservas.'; end if;
        for n in select * from jsonb_each(p->'custo') loop
            if n.key not in ('FV','FM','FE') or n.value::text !~ '^[1-9][0-9]{0,3}$' then raise exception 'Informe um custo inteiro positivo em FV, FM ou FE.'; end if;
        end loop;
    end if;
    if exists(select from jsonb_each(p) kv where key in ('empunhar','reacao','cargas') and jsonb_typeof(value)<>'boolean')
        or (p?'destino' and coalesce(p->>'destino','') not in ('mao','monte','descarte','consumir')) then raise exception 'Revise as opções de uso da carta.'; end if;
    if (p?'estrutura' and coalesce((p->'estrutura')::text,'') !~ '^[1-9][0-9]{0,3}$')
        or (p?'desgaste' and (coalesce(p->>'desgaste','') not in ('faixas','defesa') or defesa is null)) then
        raise exception 'Informe estrutura positiva e configure a defesa para usar desgaste.'; end if;
    if defesa is not null and (jsonb_typeof(defesa)<>'object' or coalesce(defesa->>'atributo','') not in ('F','A','V','I','P','D','E','C','S')
        or coalesce((defesa->'bonus')::text,'0') !~ '^-?[0-9]{1,4}$' or coalesce((defesa->'pa')::text,'0') !~ '^[0-9]{1,4}$') then raise exception 'Revise o atributo, bônus e PA da defesa.'; end if;
    if a is not null then
        if jsonb_typeof(a)<>'object' or a-array['titulo','texto','ajustes','duracao','reserva_dano','publico','reaplicar','resistencia']<>'{}'
            or coalesce(length(a->>'titulo'),0)>80 or coalesce(length(a->>'texto'),0)>2000
            or (a?'reserva_dano' and coalesce(a->>'reserva_dano','') not in ('FV','FM','FE'))
            or (a?'duracao' and coalesce((a->'duracao')::text,'') !~ '^[1-9][0-9]{0,3}$')
            or (a?'publico' and jsonb_typeof(a->'publico')<>'boolean') or (a?'reaplicar' and coalesce(a->>'reaplicar','') not in ('somar','renovar')) then raise exception 'Revise a consequência da carta.'; end if;
        perform rpg9.validar_ajustes(coalesce(a->'ajustes','{}'),false);
        if a ? 'resistencia' then
            if jsonb_typeof(a->'resistencia') is distinct from 'object'
                or (a->'resistencia')-array['atributo','nd','bonus','sucesso'] <> '{}'
                or coalesce(a->'resistencia'->>'atributo','') not in ('F','A','V','I','P','D','E','C','S')
                or coalesce((a->'resistencia'->'nd')::text,'') !~ '^[1-9][0-9]{0,3}$'
                or coalesce((a->'resistencia'->'bonus')::text,'0') !~ '^-?[0-9]{1,4}$'
                or (a->'resistencia' ? 'sucesso' and jsonb_typeof(a->'resistencia'->'sucesso') is distinct from 'string')
                or coalesce(length(a->'resistencia'->>'sucesso'),0)>400
                or a ? 'reserva_dano'
                or (a ? 'duracao' and not coalesce(a->'ajustes','{}') ?| array['modificador','por_turno'])
            then raise exception 'Revise atributo, ND, bônus e consequência da resistência. Use ajustes fixos, não dano da rolagem.'; end if;
        end if;
    end if;
    return p;
end;
$function$;

-- Protege toda entrada na Mão, inclusive importação, transferência e sorteio.
-- Possuir no Monte não exige nível; NPCs/modelos e ações básicas são isentos.
create or replace function rpg9.verificar_nivel_vinculo() returns trigger
language plpgsql set search_path='' as $$
declare f rpg9.fichas; c rpg9.cartas;
begin
 if new.no_monte then return new; end if;
 select * into strict f from rpg9.fichas where id=new.ficha_id and sala_id=new.sala_id;
 if f.tipo<>'jogador' then return new; end if;
 select * into strict c from rpg9.cartas where id=new.carta_id and sala_id=new.sala_id;
 if not c.basica and f.nivel<rpg9.nivel_carta(c.uso) then
  raise exception '% exige nível %. Guarde-a no Monte até atingir o requisito.',c.nome,rpg9.nivel_carta(c.uso);
 end if;
 return new;
end $$;
revoke all on function rpg9.verificar_nivel_vinculo() from public,anon,authenticated;
create trigger verificar_nivel_vinculo before insert or update of no_monte,empunhada,ficha_id,carta_id on rpg9.vinculos for each row execute function rpg9.verificar_nivel_vinculo();

-- Testes puros do custo, sem modificar fichas reais.
do $$ begin
 if rpg9.custo_evolucao(4,5)<>5 or rpg9.custo_evolucao(5,6)<>6
  or rpg9.custo_evolucao(2,5)<>12 or rpg9.custo_evolucao(-2,1)<>3
  or rpg9.custo_evolucao(0,3)<>6 or rpg9.custo_evolucao(5,5)<>0
  or rpg9.nivel_carta('{}')<>1 or rpg9.nivel_carta('{"nivel_minimo":3}')<>3
 then raise exception 'Falha no teste de custo ou nível'; end if;
 perform rpg9.validar_uso('{"nivel_minimo":3}');
 begin
  perform rpg9.validar_uso('{"nivel_minimo":0}');
  raise exception 'Requisito zero indevidamente aceito' using errcode='XX000';
 exception when raise_exception then null; end;
end $$;
