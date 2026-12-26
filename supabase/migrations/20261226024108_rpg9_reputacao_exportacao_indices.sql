-- Índices para FKs e exportação autorizada do estado persistente.
create index reputacao_relacoes_ficha on rpg9.reputacao_relacoes(sala_id,ficha_id) where ficha_id is not null;
create index reputacao_regras_entidade on rpg9.reputacao_regras(sala_id,entidade_id);
CREATE OR REPLACE FUNCTION public.mesa_exportar_campanha(p_sala uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
    sala public.salas := rpg9.acesso(p_sala);
    mestre boolean := sala.mestre_id=auth.uid();
    fichas jsonb;
    sistema jsonb := '{}'::jsonb;
begin
    if sala.modo='rpg9' then
        select coalesce(jsonb_agg(to_jsonb(f)-'sala_id'
        - case when not mestre and f.tipo='modelo' then array['notas'] else array[]::text[] end || jsonb_build_object(
            'cartas',rpg9.cartas_da_ficha(p_sala,f.id,mestre),
            'usos_cartas_turno',case when mestre then f.usos_cartas_turno else rpg9.sem_ids_ocultos(p_sala,f.id,f.usos_cartas_turno) end,
            'usos_cartas_cena',case when mestre then f.usos_cartas_cena else rpg9.sem_ids_ocultos(p_sala,f.id,f.usos_cartas_cena) end,
            'posicoes_cartas',coalesce((select jsonb_agg(to_jsonb(v)-array['sala_id','ficha_id'] order by v.carta_id)
                from rpg9.vinculos v where v.sala_id=p_sala and v.ficha_id=f.id
                    and (mestre or (rpg9.ficha_tem_carta(p_sala,f.id,v.carta_id) and not rpg9.monte_oculto(p_sala,f.id,v.carta_id)))),'[]'::jsonb)) order by lower(f.nome),f.id),'[]'::jsonb) into fichas
        from rpg9.fichas f where sala_id=p_sala and (mestre or dono_id=auth.uid() or (f.tipo='modelo' and f.modelo_tipo='jogador'));

        sistema := jsonb_build_object('cartas',coalesce((
            select jsonb_agg(rpg9.projetar_item(p_sala,c.id,to_jsonb(c)-'sala_id' - case when mestre then array[]::text[] else array['disponivel_para'] end,mestre)
                order by lower(c.nome),c.id)
            from rpg9.cartas c where c.sala_id=p_sala and (mestre or (not c.basica and rpg9.entregue(p_sala,c.id)) or (c.basica and exists(select from rpg9.fichas f where f.sala_id=p_sala and f.dono_id=auth.uid() and rpg9.pode_usar_basica(p_sala,f.id,c.id))))
        ),'[]'::jsonb));
        if mestre then
            sistema := sistema || jsonb_build_object(
                'comportamentos_npc',coalesce((select jsonb_agg(to_jsonb(b) order by b.ficha_id)
                    from rpg9.comportamentos_npc b join rpg9.fichas f on f.id=b.ficha_id where f.sala_id=p_sala),'[]'::jsonb),
                'espolios',coalesce((select jsonb_agg(to_jsonb(e)-'sala_id' order by e.ficha_id)
                    from rpg9.espolios e where e.sala_id=p_sala),'[]'::jsonb),
                'tarefas',coalesce((select jsonb_agg(to_jsonb(t)-'sala_id' order by t.titulo,t.id) from rpg9.tarefas t where t.sala_id=p_sala),'[]'::jsonb),
                'testes',coalesce((select jsonb_agg((to_jsonb(t)-'sala_id') || jsonb_build_object(
                    'jogadas',coalesce((select jsonb_agg(to_jsonb(j)-'teste_id' order by j.etapa,j.lado,j.id)
                        from rpg9.jogadas j where j.teste_id=t.id),'[]'::jsonb)) order by t.created_at,t.id)
                    from rpg9.testes t where t.sala_id=p_sala),'[]'::jsonb),
                'testes_direcionados',coalesce((select jsonb_agg(to_jsonb(d)-'sala_id' order by d.lancado_em,d.id)
                    from rpg9.testes_direcionados d where d.sala_id=p_sala),'[]'::jsonb),
                'bloqueios_cartas',coalesce((select jsonb_agg(to_jsonb(b)-'sala_id' order by b.carta_id,b.ficha_id)
                    from rpg9.bloqueios_cartas b where b.sala_id=p_sala),'[]'::jsonb),
                'entregas',coalesce((select jsonb_agg(to_jsonb(d)-'sala_id' order by d.carta_id,d.ficha_id)
                    from rpg9.destinos_carta d where d.sala_id=p_sala),'[]'::jsonb)
            );
        end if;
    else
        if sala.modo='gurps' then
            select coalesce(jsonb_agg(to_jsonb(f)-'sala_id' order by f.dados->>'nome',f.id),'[]'::jsonb)
            into fichas from gurps.fichas f where sala_id=p_sala and (mestre or dono_id=auth.uid());
        else
            select coalesce(jsonb_agg(to_jsonb(f)-'sala_id' order by lower(f.nome),f.id),'[]'::jsonb)
            into fichas from mesa.fichas f where sala_id=p_sala and (mestre or dono_id=auth.uid());
        end if;
        sistema := jsonb_build_object('acoes',coalesce((
            select jsonb_agg(to_jsonb(a)-'sala_id' order by a.criada_em,a.id) from mesa.acoes a
            where a.sala_id=p_sala and (mestre or (not a.modelo and auth.uid()=any(a.jogadores)))
        ),'[]'::jsonb));
    end if;

    return jsonb_build_object(
        'formato','rpg-online.campanha','versao',1,'exportado_em',statement_timestamp(), 'acesso',case when mestre then 'mestre' else 'jogador' end,
        'sala',to_jsonb(sala)-'codigo_convite',
        'mesa',(select to_jsonb(m)-'sala_id' from rpg9.mesas m where m.sala_id=p_sala),
        'sessoes',coalesce((select jsonb_agg(to_jsonb(s)-'sala_id' order by s.created_at,s.id)
            from rpg9.sessoes s where s.sala_id=p_sala and not exists(select from rpg9.cenas c where c.id=s.id)),'[]'::jsonb),
        'participantes',coalesce((select jsonb_agg(to_jsonb(p)-'sala_id' order by p.nome)
            from public.participantes p where p.sala_id=p_sala and (mestre or p.usuario_id=auth.uid())),'[]'::jsonb),
        'efeitos',coalesce((select jsonb_agg(to_jsonb(e)-'sala_id' order by e.created_at,e.id)
            from rpg9.efeitos e where e.sala_id=p_sala and (sala.modo<>'rpg9' or rpg9.pode_ler_efeito(sala,e))),'[]'::jsonb),
        'efeitos_alvos',coalesce((select jsonb_agg(to_jsonb(a)-'sala_id' order by a.efeito_id,a.ficha_id)
            from rpg9.efeitos_alvos a join rpg9.efeitos e on e.sala_id=a.sala_id and e.id=a.efeito_id
            join rpg9.fichas f on f.sala_id=a.sala_id and f.id=a.ficha_id
            where a.sala_id=p_sala and (mestre or (f.dono_id=auth.uid() and not rpg9.identificacao_oculta_passivo(p_sala,e.carta_id)))), '[]'::jsonb),
        'fichas',fichas,
        'pinos',case when mestre then coalesce((
            select jsonb_agg(to_jsonb(p)-'sala_id' order by p.ficha_id) from rpg9.pinos p where p.sala_id=p_sala
        ),'[]'::jsonb) else rpg9.estado_cena(p_sala)->'pinos' end,
        'cenas',case when sala.modo='rpg9' then rpg9.informacoes_cenas(sala)->'cenas' end,
        'elencos',case when mestre then (select coalesce(jsonb_agg(to_jsonb(e)),'[]') from rpg9.elenco e where e.sala_id=p_sala) end,
        'estado_cenas',case when mestre then (select coalesce(jsonb_agg(to_jsonb(c)),'[]') from rpg9.cenas c where c.sala_id=p_sala) end,
        'cartas_reveladas',case when mestre then (select coalesce(jsonb_agg(to_jsonb(j)),'[]') from rpg9.cartas_em_jogo j where j.sala_id=p_sala) end,
        'acoes_cartas',case when mestre then (select coalesce(jsonb_agg(to_jsonb(a)),'[]') from rpg9.acoes_cartas a where a.sala_id=p_sala) end,
        'midias',coalesce((select jsonb_agg(jsonb_build_object('caminho',a.caminho,'cena_id',a.cena_id,'ficha_id',a.ficha_id) order by a.caminho)
            from rpg9.midia a where a.sala_id=p_sala and a.estado='ativa' and (mestre or rpg9.pode_ler_midia(a.caminho))
        ),'[]'::jsonb)
    ) || sistema || case when sala.modo='rpg9' then
        jsonb_build_object('reputacao',case when mestre then jsonb_build_object(
 'entidades',coalesce((select jsonb_agg(to_jsonb(e)-'sala_id') from rpg9.reputacao_entidades e where e.sala_id=p_sala),'[]'),
 'relacoes',coalesce((select jsonb_agg(to_jsonb(r)-'sala_id') from rpg9.reputacao_relacoes r where r.sala_id=p_sala),'[]'),
 'regras',coalesce((select jsonb_agg(to_jsonb(g)-'sala_id') from rpg9.reputacao_regras g where g.sala_id=p_sala),'[]'),
 'historico',coalesce((select jsonb_agg(to_jsonb(h)-array['sala_id','autor'] order by criado_em,id) from rpg9.reputacao_historico h where h.sala_id=p_sala),'[]')) else rpg9.reputacao_consultar(p_sala) end,
 'diario',rpg9.projetar_diario(p_sala,mestre,null),'experiencia',rpg9.xp_exportar(p_sala,mestre),'comercio',rpg9.comercio_consultar(p_sala,null,true),
        'identificacao_itens',case when mestre then coalesce((select jsonb_agg(to_jsonb(i)-'sala_id') from rpg9.identificacao_itens i where i.sala_id=p_sala),'[]') end,
        'raridades_itens',case when mestre then coalesce((select jsonb_agg(to_jsonb(i)-'sala_id') from rpg9.raridades_itens i where i.sala_id=p_sala),'[]') end,
        'conhecimentos_itens',coalesce((select jsonb_agg(to_jsonb(i)-'sala_id') from rpg9.identificacao_conhecimentos i join rpg9.fichas f on f.sala_id=i.sala_id and f.id=i.ficha_id where i.sala_id=p_sala and (mestre or f.dono_id=auth.uid())),'[]'),
        'tentativas_itens',coalesce((select jsonb_agg(to_jsonb(i)-'sala_id') from rpg9.identificacao_tentativas i join rpg9.fichas f on f.sala_id=i.sala_id and f.id=i.ficha_id where i.sala_id=p_sala and (mestre or f.dono_id=auth.uid())),'[]')) else '{}'::jsonb end;
end;
$function$;
