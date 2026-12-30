-- U08. Vínculo privado entre resultado no chat e grupo auditado, sem copiar o texto.
create table rpg9.chat_operacoes (
 evento uuid primary key references public.eventos(id) on delete cascade,
 grupo uuid not null
);
alter table rpg9.chat_operacoes enable row level security;
revoke all on rpg9.chat_operacoes from public,anon,authenticated;

-- Um teste dirigido opcional por tentativa. A regra continua sob decisão do mestre.
alter table rpg9.improvisos add column teste_u08 uuid;

-- Preservar as versões instaladas dos motores 43–49-B. Falhar se o trecho esperado mudou.
do $u08$
declare src text; antes text;
begin
 src:=pg_get_functiondef('rpg9.publicar_dado(uuid,text)'::regprocedure);
 antes:='perform rpg9.avisar_chat(p_sala,v_evento.sessao_rpg9_id);';
 if strpos(src,antes)=0 then raise exception 'Rever publicação'; end if;
 execute replace(src,antes,$patch$
    if nullif(current_setting('rpg9.grupo44',true),'') is not null then
      insert into rpg9.chat_operacoes values(v_evento.id,current_setting('rpg9.grupo44')::uuid);
    end if;
    perform rpg9.avisar_chat(p_sala,v_evento.sessao_rpg9_id);$patch$);

 src:=pg_get_functiondef('rpg9.improviso_operar(public.salas,jsonb)'::regprocedure);
 antes:=$patch$when mestre then to_jsonb(q)-'pedido'-'autor'$patch$;
 if strpos(src,antes)=0 then raise exception 'Rever projeção'; end if;
 src:=replace(src,antes,$patch$when mestre then (to_jsonb(q)-'pedido'-'autor')||jsonb_build_object(
     'sugestao',case when jsonb_typeof(q.pedido->'sugestao')='object' then q.pedido->'sugestao' end,
     'dirigido',(select jsonb_build_object('id',t.id,'cancelado',t.cancelado,'feito',t.resolvido_em is not null,
       'sucesso',t.resultado->'sucesso','total',t.resultado->'total','nd',t.nd) from rpg9.testes_direcionados t
       where t.sala_id=s.id and t.id=q.teste_u08 and t.ficha_id=q.ficha_id))$patch$);
 antes:=$patch$elsif ac='preparar' then$patch$;
 if strpos(src,antes)=0 then raise exception 'Rever preparação'; end if;
 src:=replace(src,antes,$patch$elsif ac='solicitar' then
  if p.origem<>'acao' or p.estado<>'proposta' or p.teste_u08 is not null then
   raise exception 'O teste já foi solicitado ou a proposta mudou.'; end if;
  k:=gen_random_uuid();
  res:=rpg9.intervencao_rapida(s,jsonb_build_object('pedido',k,'operacao','teste','ficha_id',p.ficha_id,
   'revisao',d->'revisao_ficha','cena_id',c,'sessao_id',sess,'cena_acoes',d->'cena_acoes','turno',d->'turno',
   'dados',jsonb_build_object('titulo',p.titulo,'atributo',d->'atributo','nd',d->'nd','bonus',d->'bonus','ajustes','{}'::jsonb)));
  select id into strict k from rpg9.testes_direcionados where sala_id=s.id and lote=k and ficha_id=p.ficha_id;
  update rpg9.improvisos set teste_u08=k,revisao=revisao+1 where sala_id=s.id and id=i;
 elsif p.teste_u08 is not null and ac in ('cancelar','preparar') and exists(
    select 1 from rpg9.testes_direcionados where sala_id=s.id and id=p.teste_u08 and not cancelado and resolvido_em is null)
   then raise exception 'Conclua ou cancele o teste dirigido na Cena primeiro.';
 elsif ac='preparar' then
  if p.teste_u08 is not null and exists(select 1 from rpg9.testes_direcionados
      where sala_id=s.id and id=p.teste_u08 and not cancelado)
    and (d#>>'{regra,modo}' is distinct from 'narrativa' or coalesce((d->>'ficha_id')::uuid,p.ficha_id)<>p.ficha_id)
    then raise exception 'Use o resultado do teste já realizado. Arbitre sem nova rolagem.'; end if;$patch$);
 execute src;

 src:=pg_get_functiondef('rpg9.historico(public.salas,jsonb)'::regprocedure);
 antes:=$patch$and (d->>'tipo' is null or o.tipo=d->>'tipo')$patch$;
 if strpos(src,antes)=0 then raise exception 'Rever histórico'; end if;
 src:=replace(src,antes,antes||$patch$
      and (d->>'recurso' is null or o.recurso=(d->>'recurso')::uuid)
      and (d->>'evento' is null or o.grupo=(select grupo from rpg9.chat_operacoes where evento=(d->>'evento')::uuid))$patch$);
 antes:=$patch$-- Apenas o vínculo ativo muda.$patch$;
 if strpos(src,antes)=0 then raise exception 'Rever vínculo'; end if;
 src:=replace(src,antes,$patch$alvos:=array[alvo,destino];
   -- Apenas o vínculo ativo muda.$patch$);
 execute src;
end $u08$;

-- Reaproveitar o plano de encerramento e a transferência atômica da 44.
-- Apenas restrições simples aplicadas diretamente ou por uma improvisação.
alter function rpg9.plano_correcao(rpg9.operacoes,jsonb,rpg9.mesas) rename to plano_44;
create function rpg9.plano_correcao(h rpg9.operacoes,d jsonb,m rpg9.mesas)
returns jsonb language plpgsql set search_path='' as $$
declare
 p jsonb; e rpg9.efeitos; f rpg9.fichas; a uuid; b uuid; x jsonb;
begin
 if d->>'modo' is distinct from 'transferir' then return rpg9.plano_44(h,d,m); end if;
 a:=(d->>'ficha')::uuid; b:=(d->>'destino')::uuid;
 if a is null or b is null or a=b or h.origem='legado' or
    not (h.tipo='efeitos_alvos' and h.antes is null or
         h.tipo='intervencao' and h.comando='aplicar') or not (a=any(h.fichas))
  then raise exception 'Escolha o registro de aplicação e um alvo diferente.'; end if;
 perform 1 from rpg9.fichas where sala_id=h.sala_id and id in (a,b) order by id for no key update;
 select * into f from rpg9.fichas where sala_id=h.sala_id and id=b and tipo in ('jogador','npc') and rpg9.ficha_na_cena(h.sala_id,id);
 if not found then raise exception 'Destino fora da cena.'; end if;
 p:=rpg9.plano_44(h,d||'{"modo":"encerrar"}',m);
 if p->>'bloqueio' is not null then return p; end if;
 x:=p->'efeito';
 select * into e from rpg9.efeitos where sala_id=h.sala_id and id=(x->>'id')::uuid;
 if not found or e.instantaneo or e.revisao_condicao<>1 or e.regra_gatilho is not null or e.vinculo_gatilho is not null
    or e.etiquetas<>'[]' or e.ajustes<>'{}' or e.restricoes='{}' or e.dados_ativacao ?| array['acao_origem','remover_condicao','origem_gatilho']
    or not exists(select 1 from rpg9.operacoes z where z.sala_id=h.sala_id and z.grupo=h.grupo and
       ((z.tipo='intervencao' and z.comando='aplicar' and z.recurso=e.id)
       or (z.tipo='improvisos' and z.recurso::text=e.dados_ativacao->>'evento_origem' and z.depois->>'estado'='executada')))
    or exists(select 1 from rpg9.efeitos_alvos where efeito_id=e.id and ficha_id<>a)
    or exists(select 1 from rpg9.recuperacoes_condicao where efeito_id=e.id)
    or exists(select 1 from rpg9.operacoes z where z.sala_id=h.sala_id and z.recurso=e.id and z.id>h.id and z.grupo<>h.grupo)
  then raise exception 'Só se transfere uma restrição simples, ativa e sem dependências. Confira o encerramento e arbitre separadamente.'; end if;
 x:=x||jsonb_build_object('para',b,'destino',f.nome,'expira',f.passo+(x->>'passos')::int,'revisao_destino',f.revisao);
 return p||jsonb_build_object('modo','transferir','efeito',x);
end $$;
revoke all on function rpg9.plano_correcao(rpg9.operacoes,jsonb,rpg9.mesas) from public,anon,authenticated;
