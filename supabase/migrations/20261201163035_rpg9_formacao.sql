alter table rpg9.mesas
    add column pontos_iniciais integer not null default 6 check (pontos_iniciais between 0 and 9999),
    add column pa_cartas_iniciais integer not null default 4 check (pa_cartas_iniciais between 0 and 9999);

alter table rpg9.fichas
    add column formacao_confirmada boolean not null default false,
    add column pontos_evolucao integer not null default 0 check (pontos_evolucao >= 0),
    add column pa_turno_manual integer check (pa_turno_manual >= 0),
    add column itens_livres text not null default '' check (char_length(itens_livres) <= 4000);

-- As fichas existentes já passaram pela formação. Conserve ajustes manuais
-- reconhecíveis e o PA já gasto no turno em curso.
update rpg9.fichas
set formacao_confirmada = true,
    pa_turno_manual = case when pa_turno <> 2 + (nivel - 1) / 2 then pa_turno end,
    pa = case when pa_turno = 2 + (nivel - 1) / 2
              then greatest(-2147483648::bigint, pa::bigint + (nivel - 1) / 3 - (nivel - 1) / 2)::integer
              else pa end,
    pa_turno = case when pa_turno = 2 + (nivel - 1) / 2 then 2 + (nivel - 1) / 3 else pa_turno end,
    revisao = revisao + 1;

create function rpg9.configurar_formacao(p_sala uuid,p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    v_pontos integer := (p_dados->>'pontos_iniciais')::integer;
    v_cartas integer := (p_dados->>'pa_cartas_iniciais')::integer;
begin
    if not coalesce(v_pontos between 0 and 9999,false) or not coalesce(v_cartas between 0 and 9999,false) then
        raise exception 'Informe os dois orçamentos iniciais, de 0 a 9.999.';
    end if;
    update rpg9.mesas set pontos_iniciais=v_pontos, pa_cartas_iniciais=v_cartas where sala_id=p_sala;
end;
$$;

create function rpg9.confirmar_formacao(p_sala public.salas,p_dados jsonb)
returns void language plpgsql set search_path = '' as $$
declare
    v_ficha rpg9.fichas;
    v_mesa rpg9.mesas;
    v_custo bigint;
begin
    select * into v_ficha from rpg9.fichas
    where sala_id=p_sala.id and id=(p_dados->>'id')::uuid and tipo='jogador'
        and (dono_id=auth.uid() or p_sala.mestre_id=auth.uid());
    if not found or v_ficha.revisao is distinct from (p_dados->>'revisao')::integer then
        raise exception 'A ficha mudou ou está indisponível. Reabra a ficha antes de confirmar.';
    end if;
    if v_ficha.formacao_confirmada then raise exception 'A formação já foi confirmada.'; end if;
    select * into strict v_mesa from rpg9.mesas where sala_id=p_sala.id;
    if rpg9.pontos_gastos(v_ficha.atributos) > v_mesa.pontos_iniciais + v_ficha.nivel - 1 then
        raise exception 'Os atributos base ultrapassam os pontos disponíveis.';
    end if;
    select coalesce(sum(c.pa),0) into v_custo
    from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
    where v.sala_id=p_sala.id and v.ficha_id=v_ficha.id and not c.basica;
    if v_custo > v_mesa.pa_cartas_iniciais then
        raise exception 'As cartas iniciais somam % PA. O orçamento da mesa é % PA.', v_custo, v_mesa.pa_cartas_iniciais;
    end if;
    update rpg9.fichas set formacao_confirmada=true, revisao=revisao+1 where id=v_ficha.id;
end;
$$;

revoke all on function rpg9.configurar_formacao(uuid,jsonb),rpg9.confirmar_formacao(public.salas,jsonb)
    from public, anon, authenticated;

create or replace function rpg9.estado(p_sala uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_turno integer;
    v_cena integer;
    v_pontos_iniciais integer;
    v_pa_cartas_iniciais integer;
    v_sessao uuid;
begin
    if v_sala.modo <> 'rpg9' then
        return jsonb_build_object('modo', v_sala.modo);
    end if;
    select turno, cena_acoes, sessao_ativa_id, pontos_iniciais, pa_cartas_iniciais
        into strict v_turno, v_cena, v_sessao, v_pontos_iniciais, v_pa_cartas_iniciais from rpg9.mesas where sala_id = p_sala;
    return jsonb_build_object(
        'modo', 'rpg9', 'administrador', rpg9.eh_administrador(), 'mestre', v_mestre, 'eu', auth.uid(), 'turno', v_turno,
        'cena_acoes', v_cena, 'vez', v_sala.turno_usuario, 'dado_modo', v_sala.dado_modo,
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
        'pontos_iniciais', v_pontos_iniciais, 'pa_cartas_iniciais', v_pa_cartas_iniciais,
        'campanha', v_sala.nome, 'sessao_ativa_id', v_sessao,
        'sessoes', coalesce((
            select jsonb_agg(jsonb_build_object('id', id, 'titulo', titulo) order by created_at desc, id)
            from rpg9.sessoes where sala_id = p_sala
        ), '[]'::jsonb),
        'tarefas', case when v_mestre then coalesce((
            select jsonb_agg(to_jsonb(t) - 'sala_id' order by lower(t.titulo), t.id)
            from rpg9.tarefas t where t.sala_id = p_sala
        ), '[]'::jsonb) else '[]'::jsonb end,
        'jogadores', coalesce((
            select jsonb_agg(jsonb_build_object('id', p.usuario_id, 'nome', p.nome, 'mestre', p.usuario_id = v_sala.mestre_id) order by lower(p.nome))
            from public.participantes p where p.sala_id = p_sala
        ), '[]'::jsonb),
        'fichas', coalesce((
            select jsonb_agg((to_jsonb(f) - 'sala_id') || jsonb_build_object(
                'cartas', rpg9.cartas_da_ficha(p_sala, f.id, v_mestre),
                'pa_reservado', case when f.tipo <> 'modelo' then rpg9.pa_de_protecao(p_sala, f.id) else 0 end,
                'acoes_basicas', coalesce((select jsonb_agg(c.id order by lower(c.nome))
                    from rpg9.cartas c where c.sala_id = p_sala and c.basica and f.tipo <> 'modelo'
                        and rpg9.pode_usar_basica(p_sala, f.id, c.id)), '[]'::jsonb),
                'cartas_disponiveis',coalesce((select jsonb_agg(d.carta_id order by d.carta_id)
                   from rpg9.destinos_carta d join rpg9.cartas c on c.id = d.carta_id
                   where d.sala_id=p_sala and d.ficha_id=f.id and not c.basica),'[]'::jsonb)
            ) order by lower(f.nome))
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
                'basica', c.basica, 'limite_uso', c.limite_uso,
                'categoria_id', coalesce(c.categoria_id, rpg9.categoria_padrao(c.tipo)),
                'max_usos_turno', c.max_usos_turno, 'max_usos_cena', c.max_usos_cena, 'faixas', c.faixas, 'atributo', c.atributo, 'revisao', c.revisao, 'publica', c.publica) order by lower(c.nome))
            from rpg9.cartas c
            where c.sala_id = p_sala and (v_mestre or (not c.basica and rpg9.entregue(p_sala,c.id)) or (c.basica and exists (
            select from rpg9.fichas f where f.sala_id = p_sala and f.dono_id = auth.uid()
                and rpg9.pode_usar_basica(p_sala, f.id, c.id)
        )))
        ), '[]'::jsonb),
        'efeitos', coalesce((
            select jsonb_agg((to_jsonb(e) - 'sala_id') || jsonb_build_object(
                'restam', case when e.fim_manual then 0 else greatest(0, e.duracao - (v_turno - e.inicio)) end
            ) order by e.created_at desc)
            from (
                select * from rpg9.efeitos where sala_id = p_sala
                order by (not fim_manual and duracao > v_turno - inicio) desc, created_at desc
                limit 100
            ) e
        ), '[]'::jsonb),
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
                where sala_id = p_sala and sessao_id is not distinct from v_sessao
                  and (v_mestre or auth.uid() = any(jogadores) or auth.uid() = defensor_id)
                order by (situacao = 'aberto') desc, created_at desc
                limit 30
            ) t left join rpg9.fichas f on f.sala_id = p_sala and f.id = t.npc_id
        ), '[]'::jsonb)
    );
end;
$$;

create or replace function rpg9.salvar_ficha(p_sala public.salas, p_dados jsonb)
returns uuid language plpgsql set search_path = '' as $$
declare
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
        v_pendentes := greatest(0,v_pendentes + v_nivel - v_ficha.nivel);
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
                v_incremento := v_incremento + v_base - coalesce(v_antigo,0);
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
            pa_turno_manual=v_manual, pontos_evolucao=v_pendentes, revisao = revisao + 1
        where sala_id = p_sala.id and id = v_id and revisao = (p_dados->>'revisao')::integer
          and (p_sala.mestre_id = auth.uid() or dono_id = auth.uid());
        if not found then
            raise exception 'A ficha foi atualizada ou está indisponível. Reabra a ficha antes de salvar.';
        end if;
    end if;
    if p_dados ? 'codigos_cartas' then
        if jsonb_typeof(p_dados->'codigos_cartas') is distinct from 'array' then
            raise exception 'Lista de IDs inválida.';
        end if;
        if jsonb_array_length(p_dados->'codigos_cartas') > 100 then
            raise exception 'A ficha aceita até 100 IDs de cartas.';
        end if;
        for v_codigo in select lower(trim(value)) from jsonb_array_elements_text(p_dados->'codigos_cartas') loop
            select c.id into v_carta from rpg9.cartas c where c.sala_id = p_sala.id and c.codigo = v_codigo and not c.basica
              and (v_mestre or rpg9.ficha_tem_carta(p_sala.id,v_id,c.id));
            if not found then raise exception 'Carta % inexistente ou indisponível nesta sala.', v_codigo; end if;
            if v_carta = any(v_vinculos) then raise exception 'ID repetido na ficha: %.', v_codigo; end if;
            v_vinculos := array_append(v_vinculos, v_carta);
        end loop;
        delete from rpg9.vinculos v using rpg9.cartas c
        where v.ficha_id = v_id and v.sala_id = p_sala.id and c.id = v.carta_id
          and not (c.id = any(v_vinculos)) and (v_mestre or rpg9.ficha_tem_carta(p_sala.id,v_id,c.id));
        if v_mestre then
            insert into rpg9.destinos_carta (sala_id,ficha_id,carta_id)
            select p_sala.id,v_id,id from unnest(v_vinculos) id
            where exists(select from rpg9.fichas where sala_id=p_sala.id and id=v_id and tipo in ('jogador','npc'))
            on conflict do nothing;
        end if;
        insert into rpg9.vinculos (sala_id, ficha_id, carta_id)
        select p_sala.id, v_id, id from unnest(v_vinculos) id on conflict do nothing;
    end if;
    return v_id;
end;
$$;

create or replace function rpg9.operar(p_sala uuid, p_acao text, p_dados jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala public.salas := rpg9.acesso(p_sala, true);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_id uuid;
    v_evento jsonb;
begin
    if v_sala.modo <> 'rpg9' or jsonb_typeof(p_dados) is distinct from 'object' then
        raise exception 'Operação indisponível nesta sala.';
    end if;
    if not v_mestre and p_acao in ('carta', 'vez', 'avancar', 'efeito', 'encerrar_efeito',
        'criar_teste', 'liberar', 'rolar_npc', 'fechar_etapa',
        'criar_sessao', 'ativar_sessao', 'preparar_tarefa', 'nova_cena_acoes', 'categoria', 'regras_formacao') then
        raise exception 'Esta ação é reservada ao mestre.';
    end if;
    if p_acao in ('criar_teste', 'rolar') and (p_dados ? 'sessao_id')
        and (p_dados->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(p_sala) then
        raise exception 'O mestre mudou a sessão. Abra o formulário novamente.';
    end if;
    if p_acao in ('usar_cartas','rolar') and exists (
        select from rpg9.fichas where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid
            and tipo='jogador' and not formacao_confirmada and (v_mestre or dono_id=auth.uid())
    ) then raise exception 'Confirme a formação antes de usar a ficha em jogadas.'; end if;
    case p_acao
        when 'regras_formacao' then perform rpg9.configurar_formacao(p_sala,p_dados);
        when 'confirmar_formacao' then perform rpg9.confirmar_formacao(v_sala,p_dados);
        when 'ficha' then v_id := rpg9.salvar_ficha(v_sala, p_dados);
        when 'categoria' then perform rpg9.salvar_categoria(p_sala, p_dados);
        when 'carta' then v_id := rpg9.salvar_carta(p_sala, p_dados);
        when 'vinculo' then perform rpg9.vincular(v_sala, p_dados);
        when 'vez' then perform rpg9.controlar_turno(p_sala, p_acao, p_dados);
        when 'avancar' then
            perform rpg9.controlar_turno(p_sala, p_acao, p_dados);
            update rpg9.fichas
            set pa = pa_turno, usos_cartas_turno = '{}'::jsonb, usos_categorias_turno = '{}'::jsonb, revisao = revisao + 1
            where sala_id = p_sala and tipo <> 'modelo'
                and (pa <> pa_turno or usos_cartas_turno <> '{}'::jsonb or usos_categorias_turno <> '{}'::jsonb);
        when 'nova_cena_acoes' then
            update rpg9.mesas set cena_acoes = cena_acoes + 1
            where sala_id = p_sala and cena_acoes = (p_dados->>'cena_acoes')::integer;
            if not found then raise exception 'O mestre já iniciou outra cena.'; end if;
            update rpg9.fichas set usos_cartas_cena = '{}'::jsonb, revisao = revisao + 1
            where sala_id = p_sala and usos_cartas_cena <> '{}'::jsonb;
        when 'efeito', 'encerrar_efeito' then perform rpg9.controlar_efeito(p_sala, p_acao, p_dados);
        when 'criar_sessao', 'ativar_sessao' then v_id := rpg9.ativar_sessao(p_sala, p_acao, p_dados);
        when 'preparar_tarefa' then v_id := rpg9.preparar_tarefa(p_sala, p_dados);
        when 'criar_teste' then v_id := rpg9.criar_teste(p_sala, p_dados);
        when 'propor' then perform rpg9.propor_jogada(p_sala, p_dados);
        when 'liberar' then perform rpg9.liberar_jogada(p_sala, p_dados);
        when 'rolar_teste', 'rolar_npc' then v_evento := rpg9.rolar_teste(v_sala, p_acao, p_dados);
        when 'fechar_etapa' then perform rpg9.fechar_etapa(p_sala, p_dados);
        when 'usar_cartas' then v_evento := rpg9.usar_cartas(v_sala, p_dados);
        when 'rolar' then return jsonb_build_object('evento', rpg9.rolar_avulso(v_sala, p_dados));
        else raise exception 'Operação RPG 9 desconhecida.';
    end case;
    perform realtime.send('{}'::jsonb, 'rpg9_alterado', 'mesa-' || p_sala::text, true);
    return jsonb_build_object('id', v_id, 'evento', v_evento);
end;
$$;

create or replace function rpg9.criar_sala(p_nome_sala text, p_nome_jogador text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala jsonb := public.criar_sala(p_nome_sala, p_nome_jogador);
    v_id uuid := (v_sala->>'id')::uuid;
begin
    update public.salas set modo = 'rpg9' where id = v_id;
    insert into rpg9.mesas (sala_id) values (v_id) on conflict do nothing;

    insert into rpg9.cartas (sala_id, nome, tipo, texto, pa, faixas, atributo, publica)
    values
        (v_id, 'Espada de ronda', 'Arma', 'Ataque com A. Um acerto atinge a FV. Pode aparar um golpe físico compatível com F a 0 PA. Se igualar ou superar o ataque, detém o golpe. Num 1 natural ao aparar, reduza cada faixa em 1, até 0. A lâmina fica inutilizada se a faixa média chegar a 0.', 2, array[2,4,6], 'F', false),
        (v_id, 'Arco de caça', 'Arma', 'Dispare com A contra a defesa pertinente. Um acerto atinge a FV. O disparo exige um alvo ao alcance e gasta uma flecha.', 1, array[2,3,5], 'F', false),
        (v_id, 'Escudo de ferro', 'Proteção', 'Defenda com F + 2 contra um golpe físico que alcance o escudo. Se bloquear, o dano atinge a estrutura, que começa em 15. Ao chegar a 0, o escudo quebra e o excedente atinge a FV. Num 1 natural na defesa, reduza o bônus em 1, até 0.', 0, null, null, false),
        (v_id, 'Gazuas ressonantes', 'Item', 'Encoste as hastes num mecanismo que produza vibrações e use P + 1 para identificar os encaixes. Se decifrar a trava e ela for o único obstáculo, abra-a. É preciso alcançar o mecanismo e distinguir seu sinal.', 1, null, null, false),
        (v_id, 'Último clique', 'Técnica', 'Uma vez por cena, depois de rolar com gazuas e antes de aplicar o efeito, some +1 ao total se puder ficar em silêncio por um instante.', null, null, null, false),
        (v_id, 'Chave da corrente', 'Item', 'No cadeado da balsa, a chave solta a corrente sem teste. É preciso chegar ao cadeado e ter uma mão livre. Em turnos, girá-la custa 1 PA.', 1, null, null, false),
        (v_id, 'Dreno mágico', 'Magia', 'Toque uma criatura com FE e dispute E contra sua resposta. Um acerto atinge a FE. Se houver perda, uma marca retém os pontos drenados. Em lugar seguro, alguém com E pode gastar 1 PA para apagar a marca. Uma noite de repouso recupera os pontos retidos, até o máximo.', 2, array[1,2,4], 'E', false),
        (v_id, 'Atar', 'Magia', 'Use E contra uma defesa que possa impedir o laço. Após acertar, role a potência. Se superar a FV atual do alvo, prenda seus pés até o fim do seu próximo turno. Um aliado ao alcance pode soltá-lo por 1 PA. A FV fica intacta.', 2, array[1,3,5], 'A', false),
        (v_id, 'Porta da casa de medição', 'Outro', 'F contra ND 7 força a porta, faz barulho e racha a travessa. A trava vibrante pode ser aberta em silêncio com ND 9. O mestre anuncia o custo de insistir antes de uma nova tentativa.', null, null, null, false),
        (v_id, 'Juramento de vigia', 'Técnica', 'Quando pedirem a chave sob risco para a população, defenda com D. Na cena da balsa, o mestre pede +4 de margem acumulada. Empatar ou perder encerra a tentativa de quem tomou a iniciativa.', null, null, null, false),
        (v_id, 'Remo ferrado', 'Arma', 'Em alcance próximo, ataque com A. Um acerto atinge a FV. Um escudo pode interceptar o golpe.', 1, array[2,3,4], 'F', false),
        (v_id, 'Sopro de brasa', 'Técnica', 'Escolha um alvo visível ao alcance do sopro e ataque com E. Um acerto atinge a FV e acende material seco que o sopro atingir.', 2, array[4,6,8], null, false);

    insert into rpg9.fichas (sala_id, tipo, nome, nivel, atributos, forcas, pa, pa_turno, notas)
    select v_id, s.tipo, s.nome, s.nivel, s.atributos::jsonb, jsonb_build_object(
        'FV', jsonb_build_object('maximo', s.fv, 'atual', s.fv, 'limite', null),
        'FM', jsonb_build_object('maximo', s.fm, 'atual', s.fm, 'limite', null),
        'FE', jsonb_build_object('maximo', s.fe, 'atual', s.fe, 'limite', null)
    ), s.pa, s.pa, s.notas
    from (values
        ('modelo', 'Sophia', 1, '{"F":0,"A":3,"V":0,"I":1,"P":2,"D":-1,"E":-1,"C":1,"S":1}', 8, 6, 4, 2,
            'Ladra. Procura uma passagem seca para os vizinhos.'),
        ('npc', 'Ivo', 1, '{"F":1,"A":1,"V":1,"I":0,"P":1,"D":2,"E":0,"C":0,"S":0}', 8, 8, 2, 2,
            'Vigia. Guarda a chave da corrente da balsa.'),
        ('npc', 'Ogro do vau', 2, '{"F":3,"A":1,"V":2,"I":-1,"P":1,"D":0,"E":0,"C":-1,"S":0}', 16, 4, 2, 2,
            'Barqueiro. Segura a balsa com uma mão e o remo com a outra.'),
        ('npc', 'Dragão das telhas', 8, '{"F":7,"A":3,"V":5,"I":5,"P":4,"D":4,"E":6,"C":-2,"S":2}', 46, 42, 28, 4,
            'Coleciona os sinos de bronze das aldeias que o desafiaram.')
    ) as s(tipo, nome, nivel, atributos, fv, fm, fe, pa, notas);

    insert into rpg9.vinculos (sala_id, ficha_id, carta_id)
    select v_id, f.id, c.id
    from (values
        ('Sophia', 'Gazuas ressonantes'), ('Sophia', 'Último clique'),
        ('Ivo', 'Juramento de vigia'), ('Ivo', 'Chave da corrente'),
        ('Ogro do vau', 'Remo ferrado'), ('Dragão das telhas', 'Sopro de brasa')
    ) as kit(personagem, carta)
    join rpg9.fichas f on f.sala_id = v_id and f.nome = kit.personagem
    join rpg9.cartas c on c.sala_id = v_id and c.nome = kit.carta;

    update rpg9.cartas set limite_uso = 'livre' where sala_id = v_id and pa = 0;
    perform rpg9.criar_categorias_padrao(v_id);
    perform rpg9.incluir_golpe_desarmado(v_id);
    return v_sala || jsonb_build_object('modo', 'rpg9', 'papel', 'mestre');
end;
$$;
