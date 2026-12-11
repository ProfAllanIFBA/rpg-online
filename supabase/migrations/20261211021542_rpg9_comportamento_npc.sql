-- Regras privadas do mestre. Um NPC sem registro continua inteiramente manual.
create table rpg9.comportamentos_npc (
    ficha_id uuid primary key references rpg9.fichas(id) on delete cascade,
    ativo boolean not null,
    defesa boolean not null,
    regras jsonb not null
);
alter table rpg9.comportamentos_npc enable row level security;
revoke all on rpg9.comportamentos_npc from public, anon, authenticated;

-- A prévia passa pelas mesmas verificações até a primeira rolagem. O argumento
-- interno é independente do JSON recebido do navegador. A assinatura anterior
-- continua executando a ação completa para todos os chamadores existentes.
do $$
declare
    motor regprocedure:='rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer)'::regprocedure;
    def text:=pg_get_functiondef(motor);
    assinatura text:='p_defesa_dir boolean, p_faces integer)';
    recarga text:='perform rpg9.usar_recarga(p_sala.id,v_carta,v_ficha.id,pessoa_recarga);';
    antes_de_rolar text:='        v_resumo := regexp_replace';
begin
    if strpos(def,assinatura)=0 or strpos(def,recarga)=0 or strpos(def,antes_de_rolar)=0 then
        raise exception 'Definição inesperada do motor de cartas';
    end if;
    def:=replace(def,assinatura,'p_defesa_dir boolean, p_faces integer, previa boolean)');
    def:=replace(def,recarga,$trecho$
        if not previa then
            perform rpg9.usar_recarga(p_sala.id,v_carta,v_ficha.id,pessoa_recarga);
        elsif exists(select from rpg9.recargas_narrativas r where r.sala_id=p_sala.id and r.carta_id=v_carta.id
            and r.tipo=v_carta.uso->>'recarga' and r.ficha_id=coalesce(pessoa_recarga,v_ficha.id)) then
            raise exception '% está em recarga.',v_carta.nome;
        end if;$trecho$);
    def:=replace(def,antes_de_rolar,$trecho$        if previa then
            if not v_carta.basica and (v_carta.uso?'consumo' or v_carta.uso->>'destino'='consumir'
                or v_carta.uso->'cargas'='true'::jsonb)
                and coalesce(equipamento.quantidade,0)<coalesce((v_carta.uso->>'consumo')::int,1) then
                raise exception 'Doses ou cargas insuficientes de %.',v_carta.nome;
            end if;
            return jsonb_build_object('pa',v_custo);
        end if;
$trecho$||antes_de_rolar);
    execute def;
end $$;
create or replace function rpg9.usar_cartas_interno(p_sala public.salas,p_dados jsonb,p_defesa_dir boolean,p_faces integer)
returns jsonb language sql set search_path='' as $$
    select rpg9.usar_cartas_interno(p_sala,p_dados,p_defesa_dir,p_faces,false)
$$;
revoke all on function rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean) from public,anon,authenticated;

create function rpg9.salvar_comportamento(f rpg9.fichas,d jsonb) returns void language plpgsql set search_path='' as $$
declare
    regra jsonb;
    regras jsonb:=d->'regras';
begin
    if f.revisao is distinct from (d->>'revisao')::int then raise exception 'A ficha mudou. Reabra a configuração.'; end if;
    if jsonb_typeof(regras) is distinct from 'array' or jsonb_typeof(d->'ativo') is distinct from 'boolean'
        or jsonb_typeof(d->'defesa') is distinct from 'boolean' then raise exception 'Configuração de NPC inválida.'; end if;
    if jsonb_array_length(regras)>30 or (select count(distinct value->>'carta_id') from jsonb_array_elements(regras))<>jsonb_array_length(regras)
        then raise exception 'Escolha até 30 cartas distintas.'; end if;
    for regra in select value from jsonb_array_elements(regras) loop
        if not exists(select from rpg9.cartas c where c.sala_id=f.sala_id and c.id=(regra->>'carta_id')::uuid
            and (c.estrutural is null or (c.estrutural='habilidade' and c.origem_estrutural in (f.arquetipo_id,f.raca_id)))) then
            raise exception 'Escolha uma carta da mesa ou habilidade vinculada ao NPC.';
        end if;
        if regra-array['carta_id','reserva','comparacao','limiar']<>'{}' or
            (regra ?| array['reserva','comparacao','limiar'] and (
                coalesce(regra->>'reserva','') not in ('FV','FM','FE') or coalesce(regra->>'comparacao','') not in ('abaixo','acima')
                or coalesce(regra->>'limiar','') !~ '^-?[0-9]{1,5}$')) then raise exception 'Condição de reserva inválida.'; end if;
    end loop;
    insert into rpg9.comportamentos_npc values(f.id,(d->>'ativo')::boolean,(d->>'defesa')::boolean,regras)
        on conflict(ficha_id) do update set ativo=excluded.ativo,defesa=excluded.defesa,regras=excluded.regras;
    update rpg9.fichas set revisao=revisao+1 where id=f.id;
end $$;

create function rpg9.acao_do_npc(c rpg9.cartas,alvo uuid) returns jsonb language sql immutable set search_path='' as $$
    select jsonb_build_object('id',c.id,'revisao',c.revisao,'rolar',c.rolar_acerto or c.faixas is not null)
        || case when c.rolar_acerto and coalesce(c.uso->'consequencia','{}')<>'{}' then
            jsonb_build_object('alvo_id',alvo,'atributo_defesa',coalesce(c.defesa_estrutural,'A')) else '{}'::jsonb end
        || case when c.uso->>'recarga'='pessoa_dia' then jsonb_build_object('pessoa_recarga',alvo) else '{}'::jsonb end
$$;

create function rpg9.opcao_do_npc(s public.salas,f rpg9.fichas,contexto jsonb,regra jsonb)
returns jsonb language plpgsql set search_path='' as $$
declare
    c rpg9.cartas;
    reserva text:=regra->>'reserva';
    atual int:=(f.forcas->reserva->>'atual')::int;
    limiar int:=(regra->>'limiar')::int;
    ataque boolean;
    por_pessoa boolean;
    alvos jsonb:='[]';
    previa jsonb;
begin
    if reserva is not null and not coalesce(case regra->>'comparacao' when 'abaixo' then atual<limiar else atual>limiar end,false) then
        raise exception 'O limiar de % não foi atingido.',reserva;
    end if;
    select * into c from rpg9.cartas where sala_id=s.id and id=(regra->>'carta_id')::uuid;
    if not found then raise exception 'A carta deixou de existir.'; end if;
    ataque:=c.rolar_acerto and coalesce(c.uso->'consequencia','{}')<>'{}';
    por_pessoa:=coalesce(c.uso->>'recarga'='pessoa_dia',false);
    if ataque or por_pessoa then
        select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'nome',a.nome,'revisao',a.revisao) order by a.nome,a.id),'[]')
        into alvos from rpg9.fichas a where a.sala_id=s.id and (not ataque or a.id<>f.id)
            and rpg9.alvo_de_ataque(s,a.id) and (not por_pessoa or not exists(
                select from rpg9.recargas_narrativas r where r.sala_id=s.id and r.carta_id=c.id and r.ficha_id=a.id and r.tipo='pessoa_dia'));
        if alvos='[]' then raise exception 'Nenhum alvo elegível na cena.'; end if;
    end if;
    -- A conferência de condições pode consumir uma exceção do mestre. Reverta
    -- qualquer alteração da prévia, preservando o custo calculado na variável.
    begin
        previa:=rpg9.usar_cartas_interno(s,contexto||jsonb_build_object('acoes',
            jsonb_build_array(rpg9.acao_do_npc(c,(alvos->0->>'id')::uuid))),false,null,true);
        raise sqlstate 'N0010';
    exception when sqlstate 'N0010' then null;
    end;
    return previa||jsonb_build_object('carta_id',c.id,'revisao',c.revisao,'nome',c.nome,'alvos',alvos,'regra',regra);
end $$;

create function rpg9.comportamento_npc(s public.salas,acao text,d jsonb) returns jsonb language plpgsql set search_path='' as $$
declare
    f rpg9.fichas;
    m rpg9.mesas:=rpg9.mesa_da_cena(s.id);
    perfil rpg9.comportamentos_npc;
    contexto jsonb;
    regra jsonb;
    opcao jsonb;
    opcoes jsonb:='[]';
    recusas jsonb:='[]';
    alvo jsonb;
    c rpg9.cartas;
begin
    if s.mestre_id is distinct from auth.uid() or auth.uid() is null then raise exception 'Esta ação é reservada ao mestre.'; end if;
    select * into f from rpg9.fichas where sala_id=s.id and id=(d->>'ficha_id')::uuid and tipo='npc' for no key update;
    if not found or not rpg9.ficha_na_cena(s.id,f.id) then raise exception 'Escolha um NPC desta cena.'; end if;
    if (d->>'cena_id')::uuid is distinct from rpg9.cena_atual() or (d->>'sessao_id')::uuid is distinct from m.sessao_ativa_id or
        (rpg9.cena_atual() is not null and not exists(select from rpg9.cenas where sala_id=s.id and id=rpg9.cena_atual()
            and estado='aberta' and sessao_id is not distinct from m.sessao_ativa_id)) then raise exception 'Abra a cena ativa do NPC.'; end if;
    if acao='configurar_npc' then perform rpg9.salvar_comportamento(f,d); return '{}'; end if;
    select * into perfil from rpg9.comportamentos_npc where ficha_id=f.id;
    if not coalesce(perfil.ativo,false) then raise exception 'Comportamento desativado.'; end if;
    contexto:=jsonb_build_object('ficha_id',f.id,'revisao',f.revisao,'cena_id',rpg9.cena_atual(),'sessao_id',m.sessao_ativa_id,
        'turno',m.turno,'turnos_ativos',m.turnos_ativos,'cena_acoes',m.cena_acoes,'faces',m.faces_dado,'forcas',f.forcas);
    if acao='sugerir_npc' then
        -- Regras condicionais satisfeitas têm prioridade. Sorteia entre as de mesma prioridade.
        for regra in select value from jsonb_array_elements(perfil.regras) order by (value?'reserva') desc,random() loop
            begin
                opcao:=rpg9.opcao_do_npc(s,f,contexto,regra);
                opcoes:=opcoes||jsonb_build_array(opcao);
            exception when raise_exception then
                recusas:=recusas||jsonb_build_array(jsonb_build_object('carta_id',regra->>'carta_id','motivo',sqlerrm));
            end;
        end loop;
        return jsonb_build_object('contexto',contexto,'opcoes',opcoes,'recusas',recusas);
    end if;
    if acao='defesa_npc' then
        if not perfil.defesa or f.revisao is distinct from (d->>'revisao')::int or m.turno is distinct from (d->>'turno')::int or
            not exists(select from rpg9.acoes_cartas a where a.sala_id=s.id and a.id=(d->>'id')::uuid and a.alvejado_id=f.id
                and a.defesa is null and a.situacao='pendente') then raise exception 'A sugestão de defesa mudou.'; end if;
        return rpg9.operar(s.id,'responder_ataque',d||jsonb_build_object('resposta','rolar'));
    end if;
    if contexto is distinct from d->'contexto' then raise exception 'A sugestão mudou. Consulte novamente o NPC.'; end if;
    select value into regra from jsonb_array_elements(perfil.regras) where value->>'carta_id'=d->>'carta_id';
    if regra is null then raise exception 'A ação não está configurada.'; end if;
    opcao:=rpg9.opcao_do_npc(s,f,contexto,regra);
    if opcao->'pa' is distinct from d->'pa' or opcao->'revisao' is distinct from d->'revisao_carta' then
        raise exception 'A carta ou o custo mudou. Consulte novamente o NPC.';
    end if;
    if opcao->'alvos'<>'[]' then
        select value into alvo from jsonb_array_elements(opcao->'alvos') where value->>'id'=d->>'alvo_id';
        if alvo is null or alvo->'revisao' is distinct from d->'revisao_alvo' then raise exception 'O alvo mudou. Escolha um alvo elegível da cena.'; end if;
    elsif d->>'alvo_id' is not null then raise exception 'Esta ação não aceita um alvo direcionado.'; end if;
    select * into strict c from rpg9.cartas where sala_id=s.id and id=(regra->>'carta_id')::uuid;
    return rpg9.operar(s.id,'usar_cartas',contexto||jsonb_build_object('acoes',jsonb_build_array(rpg9.acao_do_npc(c,(alvo->>'id')::uuid))));
end $$;
revoke all on function rpg9.salvar_comportamento(rpg9.fichas,jsonb),rpg9.acao_do_npc(rpg9.cartas,uuid),
    rpg9.opcao_do_npc(public.salas,rpg9.fichas,jsonb,jsonb),rpg9.comportamento_npc(public.salas,text,jsonb) from public,anon,authenticated;

do $$
declare r record; def text;
begin
    for r in select * from (values
        ('rpg9.operar(uuid,text,jsonb)'::regprocedure,'        when ''salvar_espolios'' then',
         $novo$        when 'configurar_npc','sugerir_npc','confirmar_npc','defesa_npc' then return rpg9.comportamento_npc(v_sala,p_acao,p_dados);
        when 'salvar_espolios' then$novo$),
        ('rpg9.estado(uuid)'::regprocedure,'                ''espolios'',case',
         $novo$                'comportamento',case when v_mestre and f.tipo='npc' then
                    (select to_jsonb(b)-'ficha_id' from rpg9.comportamentos_npc b where b.ficha_id=f.id) end,
                'espolios',case$novo$),
        ('public.mesa_exportar_campanha(uuid)'::regprocedure,'                ''espolios'',coalesce',
         $novo$                'comportamentos_npc',coalesce((select jsonb_agg(to_jsonb(b) order by b.ficha_id)
                    from rpg9.comportamentos_npc b join rpg9.fichas f on f.id=b.ficha_id where f.sala_id=p_sala),'[]'::jsonb),
                'espolios',coalesce$novo$)
    ) m(funcao,antigo,novo) loop
        def:=pg_get_functiondef(r.funcao);
        if strpos(def,r.antigo)=0 then raise exception 'Definição inesperada de %',r.funcao; end if;
        execute replace(def,r.antigo,r.novo);
    end loop;
end $$;
