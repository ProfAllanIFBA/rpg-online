-- Revisão 00-C: ganho de PE configurável, padrão max(2, floor(nível/2)).
-- Sem concessão retroativa; saldos e maior nível alcançado permanecem intactos.
alter table rpg9.mesas
 add column pe_modo text not null default 'proporcional' check (pe_modo in ('fixo','proporcional')),
 add column pe_minimo integer not null default 2 check (pe_minimo between 1 and 999),
 add column pe_divisor integer not null default 2 check (pe_divisor between 1 and 999);

create or replace function rpg9.pe_entre_niveis(p_de integer,p_ate integer,p_modo text,p_minimo integer,p_divisor integer)
returns integer language sql immutable strict set search_path='' as $$
 select coalesce(sum(case when p_modo='fixo' then p_minimo else greatest(p_minimo,n/p_divisor) end),0)::integer
 from generate_series(greatest(2,p_de+1),p_ate) n
$$;
revoke all on function rpg9.pe_entre_niveis(integer,integer,text,integer,integer) from public,anon,authenticated;

CREATE OR REPLACE FUNCTION rpg9.configurar_formacao(p_sala uuid, p_dados jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    v_pontos integer := (p_dados->>'pontos_iniciais')::integer;
    v_cartas integer := (p_dados->>'pa_cartas_iniciais')::integer;
    v_modo text := p_dados->>'pe_modo';
    v_minimo integer := (p_dados->>'pe_minimo')::integer;
    v_divisor integer := (p_dados->>'pe_divisor')::integer;
begin
    if not coalesce(v_pontos between 0 and 9999,false) or not coalesce(v_cartas between 0 and 9999,false) then
        raise exception 'Informe os dois orçamentos iniciais, de 0 a 9.999.';
    end if;
    if (p_dados?'pe_modo' and not coalesce(v_modo in ('fixo','proporcional'),false)) or (p_dados?'pe_minimo' and not coalesce(v_minimo between 1 and 999,false)) or (p_dados?'pe_divisor' and not coalesce(v_divisor between 1 and 999,false)) then
        raise exception 'Informe modo de PE válido, ganho mínimo/fixo e divisor inteiros de 1 a 999.';
    end if;
    update rpg9.mesas set pontos_iniciais=v_pontos, pa_cartas_iniciais=v_cartas,
        pe_modo=coalesce(v_modo,pe_modo), pe_minimo=coalesce(v_minimo,pe_minimo), pe_divisor=coalesce(v_divisor,pe_divisor) where sala_id=p_sala;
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
    v_orcamento integer;
begin
    select * into v_ficha from rpg9.fichas
    where sala_id=p_sala.id and id=(p_dados->>'id')::uuid and tipo='jogador'
        and (dono_id=auth.uid() or p_sala.mestre_id=auth.uid()) for update;
    if not found or v_ficha.revisao is distinct from (p_dados->>'revisao')::integer then
        raise exception 'A ficha mudou ou está indisponível. Reabra a ficha antes de confirmar.';
    end if;
    if v_ficha.formacao_confirmada then raise exception 'A formação já foi confirmada.'; end if;
    select * into strict v_mesa from rpg9.mesas where sala_id=p_sala.id;
    v_orcamento:=v_mesa.pontos_iniciais+rpg9.pe_entre_niveis(1,v_ficha.nivel,v_mesa.pe_modo,v_mesa.pe_minimo,v_mesa.pe_divisor);
    if rpg9.pontos_gastos(v_ficha.atributos) > v_orcamento then
        raise exception 'Os atributos base ultrapassam os pontos disponíveis.';
    end if;
    select coalesce(sum(c.pa),0) into v_custo
    from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
    where v.sala_id=p_sala.id and v.ficha_id=v_ficha.id and not c.basica;
    if v_custo > v_mesa.pa_cartas_iniciais then
        raise exception 'As cartas iniciais somam % PA. O orçamento da mesa é % PA.', v_custo, v_mesa.pa_cartas_iniciais;
    end if;
    update rpg9.fichas set formacao_confirmada=true, pontos_evolucao=v_orcamento-rpg9.pontos_gastos(v_ficha.atributos), nivel_evolucao_maximo=v_ficha.nivel, revisao=revisao+1 where id=v_ficha.id;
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
        'pe_modo',v_mesa.pe_modo,'pe_minimo',v_mesa.pe_minimo,'pe_divisor',v_mesa.pe_divisor,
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
    v_regra_pe rpg9.mesas;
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
        select * into strict v_regra_pe from rpg9.mesas where sala_id=p_sala.id;
        v_pendentes := v_pendentes + rpg9.pe_entre_niveis(v_ficha.nivel_evolucao_maximo,v_nivel,v_regra_pe.pe_modo,v_regra_pe.pe_minimo,v_regra_pe.pe_divisor);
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

do $$ begin
 if rpg9.pe_entre_niveis(1,10,'proporcional',2,2)<>27
 or rpg9.pe_entre_niveis(5,10,'proporcional',2,2)<>19
 or rpg9.pe_entre_niveis(9,10,'proporcional',2,2)<>5
 or rpg9.pe_entre_niveis(10,9,'proporcional',2,2)<>0
 or rpg9.pe_entre_niveis(10,10,'proporcional',2,2)<>0
 or rpg9.pe_entre_niveis(1,10,'fixo',2,2)<>18
 or rpg9.pe_entre_niveis(1,10,'proporcional',1,3)<>16
 then raise exception 'Falha nas invariantes de PE'; end if;
end $$;
