-- U07. Somente referências de condução. A mesma leitura de estado e as mesmas
-- operações de confirmação. Não anexar este campo à projeção do jogador.
create or replace function rpg9.pendencias_direcao(s uuid, c uuid, sess uuid)
returns jsonb language sql stable security invoker set search_path = '' as $$
 select coalesce(jsonb_agg(to_jsonb(p) order by p.tipo, p.nome, p.id),'[]'::jsonb)
 from (
   select 'improviso'::text tipo, i.id, i.titulo nome, i.ficha_id ficha, i.estado, null::integer prazo
     from rpg9.improvisos i where i.sala_id=s and i.cena_id is not distinct from c
       and i.sessao_id is not distinct from sess and i.estado in ('proposta','preparada')
   union all
   select 'encontro', e.id, coalesce(e.evento->>'nome',e.sorteado), null, e.estado, null
     from rpg9.propostas_encontros e where e.sala_id=s and e.sessao_id is not distinct from sess
       and (e.cena_id=c or e.cena_id is null) and e.estado='pendente'
   union all
   select 'fluxo', x.id,x.nome,x.ficha,x.situacao,null
     from rpg9.fluxo_execucoes x join rpg9.fluxos f on f.sala_id=x.sala_id and f.id=x.modelo
     where x.sala_id=s and f.cena_id=c and f.sessao_id is not distinct from sess and x.situacao in ('aberta','pausada')
   union all
   select 'comercio', t.id,concat_ws(' · ',t.mercador_nome,t.carta_nome),t.ficha_id,t.estado,null
     from rpg9.comercio_transacoes t where t.sala_id=s and t.estado='pendente' and exists
       (select from rpg9.elenco a where a.sala_id=s and a.cena_id=c and a.ficha_id=t.ficha_id and a.participa)
   union all
   select 'recompensa', d.id,d.titulo,d.destino_id,'entrega',null
     from rpg9.diario d where d.sala_id=s and d.visivel and d.concluido_em is not null
       and not d.mundo_bloqueado and d.entregue_em is null and jsonb_array_length(d.itens)>0
   union all
   select 'acampamento', a.id,a.nome,a.ficha_id,a.estado,a.prazo
     from rpg9.acampamento_tarefas a where a.sala_id=s and a.cena_id=c and a.estado='andamento'
   union all
   select 'oficina', w.id,w.nome,w.ficha_id,w.estado,w.prazo from rpg9.trabalhos w
     where w.sala_id=s and w.chat_id=c and w.estado in ('pendente','pronto')
       and not exists(select from rpg9.acampamento_tarefas a where a.sala_id=s and a.trabalho_id=w.id)
 ) p
 where exists(select from public.salas r where r.id=s and r.modo='rpg9' and r.mestre_id=auth.uid())
$$;
revoke all on function rpg9.pendencias_direcao(uuid,uuid,uuid) from public,anon,authenticated;
do $u07$
declare antes text:=pg_get_functiondef('rpg9.estado(uuid)'::regprocedure);
 chave text:=$k$'automacao',rpg9.auto_painel(p_sala),$k$;
begin
 if strpos(antes,chave)=0 or strpos(antes,'pendencias_direcao')>0 then raise exception 'Revisar projeção do mestre'; end if;
 execute replace(antes,chave,chave||$k$
 'direcao',rpg9.pendencias_direcao(p_sala,rpg9.cena_atual(),v_mesa.sessao_ativa_id),$k$);
end $u07$;
