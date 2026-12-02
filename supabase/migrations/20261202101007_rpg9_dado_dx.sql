-- RPG 9: dado fundamental parametrizado; X = 20.
-- Testes já existentes preservam X=10, inclusive os abertos.
-- As chaves JSON d10_acerto/d10_efeito são mantidas por compatibilidade.
-- Nenhuma ND cadastrada ou ficha é recalibrada automaticamente.
create or replace function rpg9.dado_faces() returns integer
language sql immutable set search_path = '' as $$ select 20 $$;

create or replace function rpg9.rolar_dx(p_faces integer) returns integer
language sql volatile set search_path = '' as $$ select floor(random()*p_faces)::integer+1 $$;

create or replace function rpg9.faixa_dx(p_valor integer,p_faces integer) returns integer
language sql immutable set search_path = '' as $$
  select case when p_valor<=p_faces*3/10 then 1 when p_valor<=p_faces*7/10 then 2 else 3 end
$$;

revoke all on function rpg9.dado_faces(), rpg9.rolar_dx(integer), rpg9.faixa_dx(integer,integer) from public, anon, authenticated;

-- Não mudar o dado no meio de uma defesa antiga.
do $$ begin
  if exists(select from rpg9.acoes_cartas where situacao='pendente' and alvejado_id is not null and defesa is null) then
    raise exception 'Conclua os ataques pendentes antes da migração do dado.';
  end if;
end $$;

alter table rpg9.testes add column faces_dado integer not null default 10 check (faces_dado in (10,20));
alter table rpg9.testes alter column faces_dado set default rpg9.dado_faces();
alter table rpg9.testes_direcionados add column faces_dado integer not null default 10 check (faces_dado in (10,20));
alter table rpg9.testes_direcionados alter column faces_dado set default rpg9.dado_faces();
alter table rpg9.jogadas drop constraint jogadas_dado_check;
alter table rpg9.jogadas add constraint jogadas_dado_check check (dado between 1 and 20);

CREATE OR REPLACE FUNCTION rpg9.dados_ataques(p_sala salas)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
    select jsonb_build_object(
        'alvos_ataque',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome,'tipo',f.tipo) order by f.nome,f.id)
            from rpg9.fichas f where f.sala_id=p_sala.id and rpg9.alvo_de_ataque(p_sala,f.id)),'[]'),
        'defesas_pendentes',coalesce((select jsonb_agg(jsonb_build_object(
            'id',a.id,'atacante',a.personagem,'carta',a.nome,'acerto',a.dados->'acerto','faces_dado',coalesce((a.dados->>'faces_dado')::integer,10),
            'alvo_id',f.id,'alvo',f.nome,'atributo_defesa',a.atributo_defesa,
            'na_cena',rpg9.ficha_na_cena(p_sala.id,f.id),
            'minha',case when f.tipo='npc' then p_sala.mestre_id=auth.uid() else f.dono_id=auth.uid() end
        ) order by a.criada_em,a.id)
        from rpg9.acoes_cartas a join rpg9.fichas f on f.id=a.alvejado_id
        where a.sala_id=p_sala.id and a.cena_id is not distinct from rpg9.cena_atual()
            and a.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)
            and a.situacao='pendente' and a.defesa is null
            and (p_sala.mestre_id=auth.uid() or (f.dono_id=auth.uid() and rpg9.ficha_na_cena(p_sala.id,f.id)))),'[]')
    );
$function$;

CREATE OR REPLACE FUNCTION rpg9.dados_da_carta(p_carta rpg9.cartas, p_ficha rpg9.fichas, p_ajuste integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    faces integer := rpg9.dado_faces();
    dado_acerto integer;
    dado_efeito integer;
    base integer;
    rotulo text;
    resultado text := ''; acerto jsonb; efeito jsonb; redutor integer:=rpg9.redutor(p_ficha.sala_id,p_ficha.id); faixa integer;
begin
    if p_ajuste not between -9999 and 9999 or (not p_carta.rolar_acerto and p_carta.faixas is null) then
        raise exception 'Rolagem ou ajuste inválido para esta carta.';
    end if;
    if p_carta.rolar_acerto then
        dado_acerto := rpg9.rolar_dx(faces);
        acerto:=rpg9.parcela_carta(p_ficha,dado_acerto,p_carta.atributo_acerto,
            p_carta.bonus_acerto,p_carta.nivel_acerto,case when p_carta.faixas is null then p_ajuste else 0 end,redutor,false);
        resultado:=' · Acerto · d'||faces||': '||(acerto->>'texto');
    end if;
    if p_carta.faixas is not null then
        dado_efeito := rpg9.rolar_dx(faces);
        faixa:=greatest(1,dado_efeito+redutor*faces/10);
        base:=p_carta.faixas[rpg9.faixa_dx(faixa,faces)];
        efeito:=rpg9.parcela_carta(p_ficha,base,p_carta.atributo,p_carta.bonus_efeito,p_carta.nivel_efeito,p_ajuste,0,true);
        rotulo := case
            when p_carta.resultado_efeito='dano' then 'Dano'
            when p_carta.resultado_efeito='efeito' then 'Efeito'
            when p_carta.tipo='Arma' then 'Dano'
            else 'Potência' end;
        resultado := resultado || format(' · d'||faces||' %s: %s · %s%s: %s',
            case when rotulo='Dano' then 'de dano' else 'de efeito' end, dado_efeito::text || case when redutor<0 then rpg9.nota_forcas(redutor)||format(' (ajuste de faixa %s)',redutor*faces/10)||' → '||faixa else '' end, rotulo,
            case when p_carta.rolar_acerto then ' (se acertar)' else '' end,
            (efeito->>'texto'));
    end if;
    return jsonb_strip_nulls(jsonb_build_object('texto',resultado,'faces_dado',faces,'d10_acerto',dado_acerto,'acerto',acerto->'total','d10_efeito',dado_efeito,'faixa',faixa,'potencia',efeito->'total','redutor',redutor));
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.estado(p_sala uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_mesa rpg9.mesas;
begin
    if v_sala.modo <> 'rpg9' then
        return jsonb_build_object('modo', v_sala.modo);
    end if;
    v_mesa:=rpg9.mesa_da_cena(p_sala); v_sala.turno_usuario:=rpg9.vez_da_cena(v_sala);
    return rpg9.informacoes_cenas(v_sala)||jsonb_build_object('faces_dado',rpg9.dado_faces(),
        'modo', 'rpg9', 'administrador', rpg9.eh_administrador(), 'mestre', v_mestre, 'eu', auth.uid(), 'turno', v_mesa.turno,
        'turnos_ativos',v_mesa.turnos_ativos,'modo_monte',v_mesa.modo_monte,
        'pinos_visiveis',case when v_mestre then coalesce((
            select jsonb_agg(p.ficha_id order by p.ficha_id) from rpg9.pinos_contexto(p_sala) p where p.sala_id=p_sala and p.visivel
        ),'[]'::jsonb) end,
        'cena_acoes', v_mesa.cena_acoes, 'vez', v_sala.turno_usuario, 'dado_modo', v_sala.dado_modo,
        'dado_livre', v_mestre or v_sala.dado_modo = 'livre' or (
            v_sala.dado_modo = 'individual' and exists (
                select 1 from public.participantes p
                where p.sala_id = p_sala and p.usuario_id = auth.uid() and p.dado_autorizado
            )
        ),
        'categorias_cartas', coalesce((
            select jsonb_agg(jsonb_build_object('id',c.id,'nome',c.nome) order by lower(c.nome),c.id)
            from rpg9.categorias_cartas c where c.sala_id=p_sala
        ), '[]'::jsonb),
        'pontos_iniciais', v_mesa.pontos_iniciais, 'pa_cartas_iniciais', v_mesa.pa_cartas_iniciais,
        'max_cartas_mao',v_mesa.max_cartas_mao,'max_equipadas',v_mesa.max_equipadas,'limites_mao',v_mesa.limites_mao, 'trocas_por_turno',v_mesa.turnos_ativos and v_mesa.inicio_turnos_cartas is not null,
        'sorteio_intervalo',v_mesa.sorteio_intervalo,
        'campanha', v_sala.nome, 'sessao_ativa_id', v_mesa.sessao_ativa_id,
        'sessoes', coalesce((
            select jsonb_agg(jsonb_build_object('id', id, 'titulo', titulo) order by created_at desc, id)
            from rpg9.sessoes sess where sala_id = p_sala and not exists(select from rpg9.cenas c where c.id=sess.id)
        ), '[]'::jsonb),
        'tarefas', case when v_mestre then coalesce((
            select jsonb_agg(to_jsonb(t) - 'sala_id' order by lower(t.titulo), t.id)
            from rpg9.tarefas t where t.sala_id = p_sala
        ), '[]'::jsonb) else '[]'::jsonb end,
        'jogadores', coalesce((
            select jsonb_agg(jsonb_build_object('id', p.usuario_id, 'nome', p.nome, 'mestre', p.usuario_id = v_sala.mestre_id,'na_cena',rpg9.participa_cena(p_sala,p.usuario_id)) order by lower(p.nome))
            from public.participantes p where p.sala_id = p_sala
        ), '[]'::jsonb),
        'fichas', coalesce((
            select jsonb_agg((to_jsonb(f) - 'sala_id') || jsonb_build_object(
                'cartas', rpg9.cartas_da_ficha(p_sala, f.id, v_mestre),
                'condicao',rpg9.condicao(p_sala,f.id),'na_cena',rpg9.ficha_na_cena(p_sala,f.id),
                'reacao',case when rpg9.cena_atual() is null then f.reacao else coalesce((select reacao from rpg9.elenco where cena_id=rpg9.cena_atual() and ficha_id=f.id),false) end,
                'usos_cartas_turno',case when v_mestre then f.usos_cartas_turno else rpg9.sem_ids_ocultos(p_sala,f.id,f.usos_cartas_turno) end,
                'usos_cartas_cena',case when v_mestre then case when rpg9.cena_atual() is null then f.usos_cartas_cena else coalesce((select usos from rpg9.elenco where cena_id=rpg9.cena_atual() and ficha_id=f.id),'{}') end else rpg9.sem_ids_ocultos(p_sala,f.id,case when rpg9.cena_atual() is null then f.usos_cartas_cena else coalesce((select usos from rpg9.elenco where cena_id=rpg9.cena_atual() and ficha_id=f.id),'{}') end) end,
                'ultima_troca_cartas',case when f.ultima_troca_cartas=f.passo then v_mesa.turno end,
                'descarte',array(select v.carta_id from rpg9.vinculos v where v.ficha_id=f.id and v.descartada order by v.carta_id),
                'monte_quantidade',(select count(*) from rpg9.vinculos v where v.ficha_id=f.id and v.no_monte and not v.descartada),
                'estoque',coalesce((select jsonb_object_agg(v.carta_id,jsonb_build_object('quantidade',v.quantidade,'empunhada',v.empunhada,'preparo',greatest(0,v.pronta_turno-f.passo),'estrutura',v.estrutura_atual,'desgaste',v.desgaste)) from rpg9.vinculos v
                    where v.ficha_id=f.id and (v_mestre or not rpg9.monte_oculto(p_sala,f.id,v.carta_id))),'{}'),
                'mao',coalesce((select jsonb_agg(v.carta_id order by v.carta_id)
                    from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
                    where v.sala_id=p_sala and v.ficha_id=f.id and not v.no_monte and not c.basica),'[]'::jsonb),
                'monte',coalesce((select jsonb_agg(v.carta_id order by v.carta_id)
                    from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
                    where v.sala_id=p_sala and v.ficha_id=f.id and v.no_monte and not v.descartada and not c.basica and (v_mestre or not rpg9.monte_oculto(p_sala,f.id,c.id))),'[]'::jsonb),
                'limite_mao',case when f.tipo='jogador' then rpg9.limite_mao(p_sala,f.nivel) end,
                'custo_mao',rpg9.custo_cartas(p_sala,f.id,true),
                'pa_reservado', case when f.tipo <> 'modelo' and v_mesa.turnos_ativos then rpg9.pa_de_protecao(p_sala, f.id) else 0 end,
                'acoes_basicas', coalesce((select jsonb_agg(c.id order by lower(c.nome))
                    from rpg9.cartas c where c.sala_id = p_sala and c.basica and f.tipo <> 'modelo'
                        and rpg9.pode_usar_basica(p_sala, f.id, c.id)), '[]'::jsonb),
                'cartas_disponiveis',coalesce((select jsonb_agg(c.id order by c.id)
                   from rpg9.cartas c where c.sala_id=p_sala and not c.basica
                    and (exists(select from rpg9.destinos_carta d
                        where d.sala_id=p_sala and d.ficha_id=f.id and d.carta_id=c.id)
                        or (c.inicial and f.tipo='jogador' and not f.formacao_confirmada))
                    and (v_mestre or not rpg9.monte_oculto(p_sala,f.id,c.id)) and not exists(select from rpg9.bloqueios_cartas b where b.ficha_id=f.id and b.carta_id=c.id)),'[]'::jsonb)
            ) || rpg9.estado_dos_efeitos(p_sala,f.id) order by lower(f.nome),f.id)
            from rpg9.fichas f
            where f.sala_id = p_sala and (v_mestre or f.dono_id = auth.uid())
        ), '[]'::jsonb),
        'modelo_ficha',case when not v_mestre and not exists(
            select from rpg9.fichas where sala_id=p_sala and dono_id=auth.uid()
        ) then (
            select (to_jsonb(f)-array['sala_id','notas']) || jsonb_build_object('cartas','[]'::jsonb)
            from rpg9.fichas f where f.sala_id=p_sala and f.tipo='modelo' order by f.id limit 1
        ) end,
        'cartas', coalesce((
            select jsonb_agg(jsonb_build_object('id', c.id, 'codigo', c.codigo, 'nome', c.nome, 'tipo', c.tipo, 'pa', c.pa,
                'basica', c.basica, 'inicial', c.inicial, 'limite_uso', c.limite_uso,
                'uso',c.uso,'categoria_id', coalesce(c.categoria_id, rpg9.categoria_padrao(c.tipo)),
                'max_usos_turno', c.max_usos_turno, 'max_usos_cena', c.max_usos_cena, 'faixas', c.faixas, 'atributo', c.atributo,
                'rolar_acerto', c.rolar_acerto, 'atributo_acerto', c.atributo_acerto, 'bonus_acerto', c.bonus_acerto, 'nivel_acerto', c.nivel_acerto, 'bonus_efeito', c.bonus_efeito, 'nivel_efeito', c.nivel_efeito, 'resultado_efeito', c.resultado_efeito,
                'revisao', c.revisao, 'publica', c.publica) order by lower(c.nome))
            from rpg9.cartas c
            where c.sala_id = p_sala and (v_mestre or (not c.basica and rpg9.entregue(p_sala,c.id)) or (c.basica and exists (
            select from rpg9.fichas f where f.sala_id = p_sala and f.dono_id = auth.uid()
                and rpg9.pode_usar_basica(p_sala, f.id, c.id)
        )))
        ), '[]'::jsonb),
        'efeitos',rpg9.estado_efeitos(v_sala,v_mesa.turno,v_mestre),
        'cartas_em_jogo',coalesce((
            select jsonb_agg(jsonb_build_object('ficha_id',f.id,'personagem',f.nome,'carta_id',c.id,
                'nome',c.nome,'revisao',c.revisao,'tem_foto',c.imagem is not null)
                order by lower(f.nome),lower(c.nome),f.id,c.id)
            from rpg9.cartas_em_jogo j
            join rpg9.fichas f on f.sala_id=j.sala_id and f.id=j.ficha_id
            join rpg9.cartas c on c.sala_id=j.sala_id and c.id=j.carta_id
            where j.sala_id=p_sala and j.cena_id is not distinct from rpg9.cena_atual()
                and (j.por_uso or exists(select from rpg9.pinos_contexto(p_sala) p where p.ficha_id=j.ficha_id and p.visivel))
        ),'[]'::jsonb),
        'testes', coalesce((
            select jsonb_agg((to_jsonb(t) - case when v_mestre then array['sala_id']
                else array['sala_id', 'atributo_npc', 'bonus_npc'] end) || jsonb_build_object(
                'npc', f.nome, 'jogadas', coalesce((
                    select jsonb_agg(to_jsonb(j) - 'teste_id' order by j.lado, j.nome)
                    from rpg9.jogadas j where j.teste_id = t.id and j.etapa = t.etapa
                      and (v_mestre or j.usuario_id = auth.uid() or j.estado = 'rolada')
                ), '[]'::jsonb)
            ) order by (t.situacao = 'aberto') desc, t.created_at desc)
            from (
                select * from rpg9.testes
                where sala_id = p_sala and sessao_id is not distinct from rpg9.chat_atual(p_sala)
                  and (v_mestre or auth.uid() = any(jogadores) or auth.uid() = defensor_id)
                order by (situacao = 'aberto') desc, created_at desc
                limit 30
            ) t left join rpg9.fichas f on f.sala_id = p_sala and f.id = t.npc_id
        ), '[]'::jsonb)
    );
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.pendencias_direcionadas(p_sala salas)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
    select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'titulo',t.titulo,'nd',t.nd,'faces_dado',t.faces_dado,
        'instrucao',t.regra->>'instrucao','atributo',t.regra->>'atributo','bonus',t.regra->'bonus',
        'ficha_id',f.id,'personagem',f.nome,'tipo',f.tipo,
        'na_cena',rpg9.ficha_na_cena(p_sala.id,f.id),
        'pode_rolar',(case when f.tipo='npc' then p_sala.mestre_id=auth.uid() else f.dono_id=auth.uid() end)
            and rpg9.ficha_na_cena(p_sala.id,f.id))
        order by t.lancado_em,f.nome,t.id),'[]')
    from rpg9.testes_direcionados t join rpg9.fichas f on f.sala_id=t.sala_id and f.id=t.ficha_id
    where t.sala_id=p_sala.id and t.chat_id is not distinct from rpg9.chat_atual(p_sala.id) and t.resolvido_em is null
      and (p_sala.mestre_id=auth.uid() or (f.dono_id=auth.uid() and rpg9.ficha_na_cena(p_sala.id,f.id)));
$function$;

CREATE OR REPLACE FUNCTION rpg9.resolver_teste_direcionado(p_sala salas, p_acao text, p_dados jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    teste rpg9.testes_direcionados;
    ficha rpg9.fichas;
    mestre boolean := p_sala.mestre_id = auth.uid();
    atributo text;
    valor_atual integer;
    bonus integer;
    forcas integer;
    efeito record;
    dado integer;
    total bigint;
    passou boolean;
    desfecho text;
begin
    select * into teste from rpg9.testes_direcionados where sala_id = p_sala.id
        and id = (p_dados->>'id')::uuid and chat_id is not distinct from rpg9.chat_atual(p_sala.id) for update;
    if not found then raise exception 'Este teste não pertence à cena em exibição.'; end if;
    select * into strict ficha from rpg9.fichas where sala_id = p_sala.id and id = teste.ficha_id;

    if p_acao = 'cancelar_teste_direcionado' then
        if not mestre then raise exception 'Somente o mestre pode cancelar um teste.'; end if;
        if teste.resolvido_em is not null then return null; end if;
        update rpg9.testes_direcionados set cancelado = true, resolvido_em = now(), resolvido_por = auth.uid() where id = teste.id;
        return rpg9.publicar_dado(p_sala.id, format('Teste cancelado · %s · %s',teste.titulo,ficha.nome));
    end if;

    if (ficha.tipo = 'npc' and not mestre) or (ficha.tipo <> 'npc' and ficha.dono_id is distinct from auth.uid())
        or not rpg9.ficha_na_cena(p_sala.id,ficha.id) then
        raise exception 'Somente o jogador selecionado ou o mestre de um NPC pode rolar este teste.';
    end if;
    if teste.resolvido_em is not null then return null; end if;

    atributo := teste.regra->>'atributo';
    valor_atual := coalesce((ficha.atuais->>atributo)::integer, (ficha.atributos->>atributo)::integer);
    if valor_atual is null then raise exception 'Preencha o atributo % na ficha para fazer o teste.', atributo; end if;
    bonus := (teste.regra->>'bonus')::integer;
    forcas := rpg9.redutor(p_sala.id,ficha.id);
    select * into efeito from rpg9.ajuste_por_efeitos(p_sala.id,ficha.id,atributo);
    dado := rpg9.rolar_dx(teste.faces_dado);
    total := dado::bigint + valor_atual + bonus + efeito.delta + forcas;
    passou := total >= teste.nd;
    if passou then
        desfecho := coalesce(E'\n' || nullif(teste.regra->>'sucesso',''), '');
    else
        desfecho := rpg9.aplicar_falha_direcionada(p_sala.id,ficha,teste);
    end if;

    update rpg9.testes_direcionados set resolvido_em = now(), resolvido_por = auth.uid(),
        resultado = jsonb_build_object('dado',dado,'faces_dado',teste.faces_dado,'atributo',valor_atual,'bonus',bonus,'efeitos',efeito.numeros,
            'ajuste_efeitos',efeito.delta,'redutor',forcas,'total',total,'sucesso',passou,'consequencia',case when not passou then trim(desfecho) else '' end)
    where id = teste.id;

    return rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s · 1d'||teste.faces_dado||' → %s%s (%s atual)%s%s%s = %s · ND %s · %s',
        teste.titulo,ficha.nome,dado,rpg9.notacao_bonus(valor_atual),atributo,
        case when bonus <> 0 then rpg9.notacao_bonus(bonus) || ' (bônus do teste)' else '' end,
        rpg9.notacao_efeitos(efeito.delta,efeito.numeros),
        rpg9.nota_forcas(forcas),total,teste.nd,case when passou then 'Sucesso' else 'Falha' end) || desfecho);
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.responder_ataque(p_sala salas, p_dados jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    ataque rpg9.acoes_cartas;
    ficha rpg9.fichas;
    carta rpg9.cartas;
    mesa rpg9.mesas := rpg9.mesa_da_cena(p_sala.id);
    mestre boolean := p_sala.mestre_id=auth.uid();
    resposta text := p_dados->>'resposta';
    atributo text;
    valor integer;
    redutor integer;
    dado integer;
    faces integer;
    trecho text;
    detalhes jsonb;
    total bigint;
    acertou boolean;
    acerto bigint;
    efeito record;
begin
    select * into ataque from rpg9.acoes_cartas where id=(p_dados->>'id')::uuid
        and sala_id=p_sala.id and alvejado_id is not null and cena_id is not distinct from rpg9.cena_atual()
        and sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id) for update;
    if not found then raise exception 'Este ataque não pertence à cena em exibição.'; end if;
    select * into strict ficha from rpg9.fichas where sala_id=p_sala.id and id=ataque.alvejado_id;
    if coalesce(resposta,'') not in ('rolar','aparar','receber','assumir') then raise exception 'Escolha a resposta ao ataque.'; end if;
    if resposta='assumir' then
        if not mestre then raise exception 'O mestre confirma um acerto sem defesa.'; end if;
    elsif not rpg9.ficha_na_cena(p_sala.id,ficha.id) or
        (ficha.tipo='npc' and not mestre) or (ficha.tipo<>'npc' and ficha.dono_id is distinct from auth.uid()) then
        raise exception 'A resposta cabe a quem controla o alvo nesta cena.';
    end if;
    if ataque.situacao<>'pendente' or ataque.defesa is not null then return null; end if;
    faces := coalesce((ataque.dados->>'faces_dado')::integer,10);
    if resposta in ('rolar','aparar') then
        if not mestre and p_sala.dado_modo='bloqueado' then raise exception 'Os dados estão bloqueados pelo mestre.'; end if;
        redutor := rpg9.redutor(p_sala.id,ficha.id);
    end if;

    if resposta='aparar' and faces<>rpg9.dado_faces() then
        raise exception 'O dado do ataque mudou; use a defesa direta para manter a escala original.';
    end if;
    if resposta='aparar' then
        select * into carta from rpg9.cartas c where c.sala_id=p_sala.id and c.id=(p_dados->>'carta_id')::uuid and c.uso?'aparar';
        if not found then raise exception 'Escolha uma carta com defesa.'; end if;
        if coalesce(ficha.atuais->>(carta.uso->'aparar'->>'atributo'),ficha.atributos->>(carta.uso->'aparar'->>'atributo')) is null then
            raise exception 'Preencha o atributo de defesa na ficha.';
        end if;
        detalhes := rpg9.usar_cartas_interno(p_sala,jsonb_build_object(
            'ficha_id',ficha.id,'revisao',ficha.revisao,'turno',mesa.turno,'sessao_id',mesa.sessao_ativa_id,'reagir',true,
            'acoes',jsonb_build_array(jsonb_build_object('id',carta.id,'revisao',carta.revisao,'rolar',true))
        ),true);
        total := (detalhes->>'acerto')::bigint;
        trecho := 'Aparou com ' || carta.nome || (detalhes->>'texto');
        detalhes := detalhes || jsonb_build_object('carta_id',carta.id,'carta',carta.nome);
    elsif resposta='rolar' then
        atributo := ataque.atributo_defesa;
        valor := coalesce((ficha.atuais->>atributo)::integer,(ficha.atributos->>atributo)::integer);
        if atributo is not null and valor is null then raise exception 'Preencha % na ficha ou escolha uma carta de defesa.',atributo; end if;
        select * into efeito from rpg9.ajuste_por_efeitos(p_sala.id,ficha.id,atributo);
        dado := rpg9.rolar_dx(faces);
        total := dado::bigint + coalesce(valor,0) + efeito.delta + redutor;
        trecho := 'Defesa · 1d'||faces||' → ' || dado ||
            case when atributo is not null then rpg9.notacao_bonus(valor) || ' (' || atributo || ' atual)' else '' end
            || rpg9.notacao_efeitos(efeito.delta,efeito.numeros) || rpg9.nota_forcas(redutor) || ' = ' || total;
        detalhes := jsonb_build_object('dado',dado,'faces_dado',faces,'atributo',atributo,'redutor',redutor,'efeitos',efeito.numeros);
    else
        trecho := case when resposta='assumir' then 'Mestre confirmou o acerto sem defesa' else 'Recebeu o ataque sem defender' end;
        detalhes := '{}';
    end if;
    acerto := (ataque.dados->>'acerto')::bigint;
    acertou := total is null or acerto>total;
    update rpg9.acoes_cartas set defesa=detalhes||jsonb_build_object('modo',resposta,'total',total,'acertou',acertou,'por',auth.uid()),
        situacao=case when acertou then 'pendente' else 'dispensada' end,
        resolvida_em=case when not acertou then now() end,resolvida_por=case when not acertou then auth.uid() end
    where id=ataque.id;
    return rpg9.publicar_dado(p_sala.id,format('%s contra %s · %s · %s · Ataque %s · %s',
        ataque.personagem,ficha.nome,ataque.nome,trecho,acerto,
        case when acertou then 'Atingiu · Mestre confirma a consequência' else 'Defendeu' end));
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.rolar_avulso(p_sala salas, p_dados jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    v_dado integer; redutor integer;
    v_bonus integer := coalesce((p_dados->>'bonus')::integer, 0);
    v_ficha uuid := (p_dados->>'ficha_id')::uuid;
    v_carta_id uuid := (p_dados->>'carta_id')::uuid;
    v_carta rpg9.cartas;
    v_personagem rpg9.fichas;
    v_atributo text := nullif(p_dados->>'atributo', '');
    v_valor_atual integer;
    efeitos record;
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_texto text;
begin
    if not v_mestre and (p_sala.dado_modo = 'bloqueado' or
        (p_sala.dado_modo = 'individual' and not exists (
            select 1 from public.participantes where sala_id = p_sala.id
            and usuario_id = auth.uid() and dado_autorizado
        )) or (p_sala.turno_usuario is not null and p_sala.turno_usuario <> auth.uid())
    ) then
        raise exception 'Aguarde o mestre liberar o dado para você.';
    end if;
    if not v_mestre and v_ficha is null then select id into v_ficha from rpg9.fichas where sala_id=p_sala.id and dono_id=auth.uid(); end if;
    if not v_mestre and exists(select from rpg9.fichas where id=v_ficha and not formacao_confirmada and dono_id=auth.uid()) then raise exception 'Confirme a formação da ficha antes de jogar.'; end if;
    if v_ficha is not null and not rpg9.ficha_na_cena(p_sala.id,v_ficha) then raise exception 'Escolha uma ficha participante da cena.'; end if;
    if v_carta_id is not null then raise exception 'Use o botão Usar carta para rolar com uma carta.'; else
        if v_bonus not between -9999 and 9999 then
            raise exception 'Bônus fora do intervalo.';
        end if;
        if v_atributo is not null and v_atributo not in ('F','A','V','I','P','D','E','C','S') then
            raise exception 'Escolha um atributo válido.';
        end if;
        if v_ficha is not null or v_atributo is not null then
            select * into v_personagem from rpg9.fichas
            where id = v_ficha and sala_id = p_sala.id and tipo <> 'modelo'
                and (v_mestre or dono_id = auth.uid());
            if not found then
                raise exception 'Ficha indisponível para esta rolagem.';
            end if;
        end if;
        redutor:=rpg9.redutor(p_sala.id,v_ficha);
        v_dado := rpg9.rolar_dx(rpg9.dado_faces());
        if v_atributo is null then
            v_texto := format('🎲 %s1d'||rpg9.dado_faces()||' → %s%s = %s',
                coalesce(v_personagem.nome || ' · ', ''),
                v_dado, rpg9.notacao_bonus(v_bonus)||rpg9.nota_forcas(redutor), v_dado + v_bonus+redutor);
        else
            v_valor_atual := coalesce((v_personagem.atuais->>v_atributo)::integer,
                (v_personagem.atributos->>v_atributo)::integer);
            if v_valor_atual is null then
                raise exception 'O atributo escolhido está ausente na ficha.';
            end if;
            select * into efeitos from rpg9.ajuste_por_efeitos(p_sala.id,v_personagem.id,v_atributo);
            v_texto := format('🎲 %s · d'||rpg9.dado_faces()||': %s%s (%s atual)%s%s = %s',
                v_personagem.nome, v_dado, rpg9.notacao_bonus(v_valor_atual), v_atributo,
                case when v_bonus = 0 then '' else rpg9.notacao_bonus(v_bonus) || ' (ajuste)' end,
                rpg9.notacao_efeitos(efeitos.delta,efeitos.numeros)||rpg9.nota_forcas(redutor),
                v_dado::bigint + v_valor_atual + v_bonus + efeitos.delta+redutor);
        end if;
    end if;
    return rpg9.publicar_dado(p_sala.id, v_texto);
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.rolar_teste(p_sala salas, p_acao text, p_dados jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    v_teste rpg9.testes := rpg9.teste_aberto(p_sala.id, p_dados);
    v_lado text := rpg9.papel_no_teste(v_teste);
    v_mestre boolean := p_sala.mestre_id = auth.uid();
    v_dado integer := rpg9.rolar_dx(v_teste.faces_dado);
    v_jogada rpg9.jogadas;
    v_nome_npc text;
    v_carta_id uuid := (p_dados->>'carta_id')::uuid;
    v_habilidade text;
    v_ficha uuid;
    efeitos record; redutor integer; custo integer;
begin
    if p_acao = 'rolar_npc' then
        if not v_mestre or v_teste.npc_id is null then
            raise exception 'Somente o mestre pode rolar a defesa do NPC.';
        end if;
        v_ficha := v_teste.npc_id;
        select nome into strict v_nome_npc from rpg9.fichas where id = v_teste.npc_id;
        if v_carta_id is not null then
            select c.nome into v_habilidade
            from rpg9.vinculos v join rpg9.cartas c on c.sala_id = v.sala_id and c.id = v.carta_id
            where v.sala_id = p_sala.id and v.ficha_id = v_teste.npc_id and v.carta_id = v_carta_id
        and not v.no_monte and v.pronta_turno <= (select passo from rpg9.fichas where id=v.ficha_id);
            if not found then
                raise exception 'Escolha uma carta anexada ao NPC.';
            end if;
        end if;
        insert into rpg9.jogadas (teste_id, etapa, usuario_id, lado, nome, atributo, bonus, descricao, estado, dado)
        values (v_teste.id, v_teste.etapa, auth.uid(), 'passivo', v_nome_npc, p_dados->>'atributo',
            (p_dados->>'bonus')::integer, coalesce(v_habilidade, ''), 'rolada', v_dado)
        on conflict (teste_id, etapa, usuario_id, lado) do nothing
        returning * into v_jogada;
    else
        if v_lado = 'ativo' and not v_mestre and p_sala.turno_usuario is not null
           and p_sala.turno_usuario <> auth.uid() then
            raise exception 'Aguarde o mestre liberar a sua vez.';
        end if;
        update rpg9.jogadas set estado = 'rolada', dado = v_dado
        where teste_id = v_teste.id and etapa = v_teste.etapa and usuario_id = auth.uid()
          and lado = v_lado and estado = 'liberada'
        returning * into v_jogada;
    end if;
    if v_jogada.id is null then
        raise exception 'A jogada precisa ser liberada e pode ser rolada uma vez por etapa.';
    end if;
    if p_acao<>'rolar_npc' then
        select id into v_ficha from rpg9.fichas where sala_id=p_sala.id and dono_id=v_jogada.usuario_id;
    end if;
    if not v_mestre and exists(select from rpg9.fichas where id=v_ficha and not formacao_confirmada and dono_id=auth.uid()) then raise exception 'Confirme a formação da ficha antes de jogar.'; end if;
    if v_ficha is not null and not rpg9.ficha_na_cena(p_sala.id,v_ficha) then raise exception 'A ficha saiu desta cena.'; end if;
    redutor:=rpg9.redutor(p_sala.id,v_ficha);
    if v_jogada.lado='ativo' then
        if (select count(*) from rpg9.jogadas where teste_id=v_teste.id and lado='ativo' and dado is not null)>(v_teste.regras_grupo->>'maximo')::int then raise exception 'O grupo atingiu o máximo de jogadas.'; end if;
        custo:=(v_teste.regras_grupo->>'insistencia')::int;
        if custo>0 and exists(select from rpg9.jogadas where teste_id=v_teste.id and usuario_id=v_jogada.usuario_id and lado='ativo' and etapa<v_teste.etapa and dado is not null) then
            perform rpg9.saldo_reserva((select forcas from rpg9.fichas where id=v_ficha),'FM',custo);
            perform rpg9.alterar_atuais(p_sala.id,v_ficha,jsonb_build_object('FM',-custo));
        else custo:=0; end if;
    end if;
    if v_carta_id is not null and p_acao='rolar_npc' then
        insert into rpg9.cartas_em_jogo(sala_id,cena_id,ficha_id,carta_id,por_uso) values(p_sala.id,rpg9.cena_atual(),v_ficha,v_carta_id,true)
        on conflict(sala_id,cena_id,ficha_id,carta_id) do update set por_uso=true;
    end if;
    select * into efeitos from rpg9.ajuste_por_efeitos(p_sala.id,v_ficha,v_jogada.atributo);
    update rpg9.jogadas set redutor_forcas=redutor, ajuste_efeitos=efeitos.delta, efeitos_aplicados=efeitos.numeros where id=v_jogada.id;
    return rpg9.publicar_dado(p_sala.id, format('🎲 %s · %s (%s)%s · etapa %s · 1d'||v_teste.faces_dado||' → %s%s%s = %s',
        v_teste.titulo, v_jogada.nome, v_jogada.atributo,
        coalesce(' · ' || v_habilidade, ''), v_teste.etapa,
        v_dado, rpg9.notacao_bonus(v_jogada.bonus),rpg9.notacao_efeitos(efeitos.delta,efeitos.numeros)||rpg9.nota_forcas(redutor),
        v_dado::bigint + v_jogada.bonus + efeitos.delta+redutor)||case when custo>0 then format(' · Insistência: %s FM',custo) else '' end);
end;
$function$;

-- Testes de invariantes da migração; não alteram campanhas.
do $$
declare d integer; n integer; r integer;
begin
  if rpg9.dado_faces()<>20 then raise exception 'X incorreto'; end if;
  foreach d in array array[10,20] loop
    if (select count(*) from generate_series(1,d) i where rpg9.faixa_dx(i,d)=1)<>d*3/10
      or (select count(*) from generate_series(1,d) i where rpg9.faixa_dx(i,d)=2)<>d*4/10
      or (select count(*) from generate_series(1,d) i where rpg9.faixa_dx(i,d)=3)<>d*3/10 then
        raise exception 'Distribuição de faixas inválida para d%',d;
    end if;
    for n in 1..1000 loop
      r:=rpg9.rolar_dx(d);
      if r not between 1 and d then raise exception 'Resultado fora do dado'; end if;
    end loop;
  end loop;
end $$;
