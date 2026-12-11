-- Use o mesmo recorte por papel e cena das respostas do chat.
create or replace function rpg9.dados_ataques(p_sala public.salas)
returns jsonb language sql stable set search_path = '' as $$
    select jsonb_build_object(
        'alvos_ataque', coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome,'tipo',f.tipo) order by f.nome,f.id)
            from rpg9.fichas f where f.sala_id=p_sala.id and rpg9.alvo_de_ataque(p_sala,f.id)), '[]'),
        'defesas_pendentes', coalesce((select jsonb_agg(jsonb_build_object(
            'id',a.id,'atacante_id',a.ficha_id,'atacante',a.personagem,'carta',a.nome,
            'acerto',a.dados->'acerto','faces_dado',rpg9.faces_da_acao(a),
            'avulsa',a.avulsa,'alvo_id',f.id,'alvo',f.nome,'atributo_defesa',a.atributo_defesa,
            'na_cena',rpg9.ficha_na_cena(p_sala.id,f.id),
            'minha',case when f.tipo='npc' then p_sala.mestre_id=auth.uid() else f.dono_id=auth.uid() end
        ) order by a.criada_em,a.id)
        from rpg9.acoes_cartas a join rpg9.fichas f on f.id=a.alvejado_id
        where a.sala_id=p_sala.id and a.cena_id is not distinct from rpg9.cena_atual()
            and a.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)
            and a.situacao='pendente' and a.defesa is null
            and (p_sala.mestre_id=auth.uid() or (f.dono_id=auth.uid() and rpg9.ficha_na_cena(p_sala.id,f.id)))), '[]')
    );
$$;

create or replace function rpg9.pendencias_direcionadas(p_sala public.salas)
returns jsonb language sql stable set search_path = '' as $$
    select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'titulo',t.titulo,'nd',t.nd,'faces_dado',t.faces_dado,
        'instrucao',t.regra->>'instrucao','atributo',t.regra->>'atributo','bonus',t.regra->'bonus',
        'avulsa',t.avulsa,'resistencia',(t.regra?'acao_origem' or (a.id is not null and a.consequencia?'resistencia')),
        'origem_id',a.ficha_id,'origem_nome',a.personagem,'ficha_id',f.id,'personagem',f.nome,'tipo',f.tipo,
        'na_cena',rpg9.ficha_na_cena(p_sala.id,f.id),
        'pode_rolar',(case when f.tipo='npc' then p_sala.mestre_id=auth.uid() else f.dono_id=auth.uid() end)
            and rpg9.ficha_na_cena(p_sala.id,f.id))
        order by t.lancado_em,f.nome,t.id),'[]')
    from rpg9.testes_direcionados t join rpg9.fichas f on f.sala_id=t.sala_id and f.id=t.ficha_id
    left join rpg9.acoes_cartas a on a.sala_id=t.sala_id
        and a.id=coalesce((t.regra->>'acao_origem')::uuid,t.lote)
        and a.cena_id is not distinct from rpg9.cena_atual()
        and a.sessao_id is not distinct from rpg9.sessao_ativa(p_sala.id)
    where t.sala_id=p_sala.id and t.chat_id is not distinct from rpg9.chat_atual(p_sala.id) and t.resolvido_em is null
      and (p_sala.mestre_id=auth.uid() or (f.dono_id=auth.uid() and rpg9.ficha_na_cena(p_sala.id,f.id)));
$$;

-- O retrato também está disponível quando o mestre consulta uma ficha sem pino.
-- A projeção abaixo é exclusivamente do mestre e do dono da ficha.
do $$
declare
    def text:=pg_get_functiondef('rpg9.estado(uuid)'::regprocedure);
    antes text:=$p$'cartas', rpg9.cartas_da_ficha(p_sala, f.id, v_mestre),$p$;
begin
    if length(def)-length(replace(def,antes,''))<>length(antes) then
        raise exception 'Local da projeção de fichas do RPG 9 mudou.';
    end if;
    execute replace(def,antes,antes||$p$
                'avatar_ficha',(select m.caminho from rpg9.midia m
                    where m.sala_id=f.sala_id and m.ficha_id=f.id and m.estado='ativa'),$p$);
end $$;
