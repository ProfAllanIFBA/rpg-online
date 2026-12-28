-- Etapa 43: comandos do mestre na mesma transação/lock de rpg9.operar.
-- Registro privado, sem desfazer nem projeção de detalhes ao jogador.
create table rpg9.intervencoes_mestre (
 sala_id uuid not null references public.salas(id) on delete cascade,
 pedido uuid not null, sessao_id uuid, cena_id uuid, ficha_id uuid not null,
 mestre_id uuid not null, operacao text not null, dados jsonb not null,
 anterior jsonb not null, posterior jsonb not null, resultado jsonb not null,
 criada_em timestamptz not null default clock_timestamp(),
 primary key(sala_id,pedido)
);
create index intervencoes_mestre_alvo on rpg9.intervencoes_mestre(sala_id,ficha_id,criada_em desc);
alter table rpg9.intervencoes_mestre enable row level security;
revoke all on rpg9.intervencoes_mestre from public,anon,authenticated;

create function rpg9.intervencao_estado(s uuid,f uuid,e uuid) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('revisao',t.revisao,'forcas',t.forcas,'pa',t.pa,
  'atributos',t.atributos,'atuais',t.atuais,'raca_id',t.raca_id,'arquetipo_id',t.arquetipo_id,
  'usos_turno',t.usos_cartas_turno,'usos_cena',t.usos_cartas_cena,'usos_categorias',t.usos_categorias_turno,
  'inventario',coalesce((select jsonb_agg(to_jsonb(v) order by v.carta_id) from rpg9.vinculos v where v.sala_id=s and v.ficha_id=f),'[]'),
  'excecoes',coalesce((select jsonb_agg(to_jsonb(x) order by x.acao,x.carta_id) from rpg9.excecoes_condicao x where x.ficha_id=f),'[]'),
  'aquisicoes',coalesce((select jsonb_agg(a.no_id order by a.no_id) from rpg9.arvore_aquisicoes a where a.sala_id=s and a.ficha_id=f),'[]'),
  'efeito',(select to_jsonb(x)||jsonb_build_object('alvo',to_jsonb(a)) from rpg9.efeitos x
     join rpg9.efeitos_alvos a on a.efeito_id=x.id where x.sala_id=s and a.ficha_id=f and x.id=e))
 from rpg9.fichas t where t.sala_id=s and t.id=f
$$;

create function rpg9.intervencao_rapida(s public.salas,d jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
 p uuid:=(d->>'pedido')::uuid; alvo uuid:=(d->>'ficha_id')::uuid;
 op text:=d->>'operacao'; v jsonb:=d->'dados'; m rpg9.mesas;
 f rpg9.fichas; e rpg9.efeitos; k rpg9.cartas; vi rpg9.vinculos;
 eid uuid; reg rpg9.intervencoes_mestre; antes jsonb; depois jsonb;
 res jsonb:='{}'; alteracoes jsonb; item record; novo int; regra jsonb;
begin
 if auth.uid() is null or s.mestre_id is distinct from auth.uid() or s.modo<>'rpg9'
  or not (d ?& array['cena_id','sessao_id','cena_acoes','pedido','ficha_id','revisao','operacao','dados'])
  or (d->>'cena_id')::uuid is distinct from rpg9.cena_atual()
  or (d->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(s.id)
  or (rpg9.cena_atual() is not null and not exists(select from rpg9.cenas c where c.id=rpg9.cena_atual()
     and c.sala_id=s.id and c.estado='aberta' and c.sessao_id is not distinct from rpg9.sessao_ativa(s.id)))
  then raise insufficient_privilege using message='Intervenção exclusiva do mestre na cena ativa.'; end if;
 if p is null or alvo is null or jsonb_typeof(v) is distinct from 'object' then raise exception 'Pedido de intervenção inválido.'; end if;
 m:=rpg9.mesa_da_cena(s.id);
 if (d->>'cena_acoes')::int is distinct from m.cena_acoes then raise exception 'A rodada da cena mudou.'; end if;
 if op='historico' then
  if not exists(select from rpg9.fichas where sala_id=s.id and id=alvo and tipo<>'modelo' and rpg9.ficha_na_cena(s.id,id)) then
   raise exception 'Ficha indisponível nesta cena.'; end if;
  return jsonb_build_object('historico',coalesce((select jsonb_agg(to_jsonb(h) order by h.criada_em desc) from
    (select operacao,criada_em,mestre_id,pedido,anterior,posterior,dados->'dados' as dados
       from rpg9.intervencoes_mestre where sala_id=s.id and ficha_id=alvo
       and sessao_id is not distinct from m.sessao_ativa_id and cena_id is not distinct from rpg9.cena_atual()
       order by criada_em desc limit 20) h),'[]'));
 end if;
 select * into reg from rpg9.intervencoes_mestre where sala_id=s.id and pedido=p;
 if found then
  if reg.mestre_id is distinct from auth.uid() or reg.ficha_id<>alvo or reg.dados is distinct from d then
   raise exception 'Identificador de intervenção já utilizado em outro pedido.'; end if;
  return (reg.resultado-'evento') || '{"reenvio":true}'::jsonb;
 end if;
 select * into f from rpg9.fichas where sala_id=s.id and id=alvo and tipo in ('jogador','npc')
   and rpg9.ficha_na_cena(s.id,id) for no key update;
 if not found or f.revisao is distinct from (d->>'revisao')::int then
   raise exception 'A ficha mudou ou não participa desta cena. Reabra a intervenção.'; end if;
 if op='aplicar' then eid:=p;
 elsif op in ('editar','remover') then
  eid:=(v->>'id')::uuid;
  select x.* into e from rpg9.efeitos x join rpg9.efeitos_alvos a on a.efeito_id=x.id
   where x.id=eid and x.sala_id=s.id and a.ficha_id=alvo and not a.encerrado
     and x.carta_id is null and not x.instantaneo and not x.fim_manual
     and (rpg9.efeito_ativo(x,m.turno) or rpg9.pendente(x))
     and (a.expira_passo is null or a.expira_passo>f.passo)
   for update of x;
  if not found or e.revisao_condicao is distinct from (v->>'revisao')::int then
    raise exception 'A condição mudou ou já foi encerrada.'; end if;
 end if;
 antes:=rpg9.intervencao_estado(s.id,alvo,eid);
 case op
 when 'valores' then
  -- O editor canônico continua validando Base, Atual, reservas e PA. Nenhum contador é enviado.
  if v-array['pa','forcas','atuais','atributos']<>'{}' or v='{}' then raise exception 'Selecione valores para ajustar.'; end if;
  alteracoes:=f.forcas;
  if v?'forcas' then
   if jsonb_typeof(v->'forcas')<>'object' then raise exception 'Reservas inválidas.'; end if;
   for item in select key,value from jsonb_each(v->'forcas') loop
    if item.key not in ('FV','FM','FE') or jsonb_typeof(item.value)<>'number' then raise exception 'Reserva inválida.'; end if;
    novo:=item.value::text::int;
    alteracoes:=jsonb_set(alteracoes,array[item.key,'atual'],to_jsonb(novo));
   end loop;
  end if;
  if v?'pa' and jsonb_typeof(v->'pa') is distinct from 'number' then raise exception 'PA inválido.'; end if;
  foreach regra in array array[coalesce(v->'atuais','{}'),coalesce(v->'atributos','{}')] loop
   if jsonb_typeof(regra)<>'object' or regra-array['F','A','V','I','P','D','E','C','S']<>'{}' or
    exists(select from jsonb_each(regra) where jsonb_typeof(value) not in ('number','null')) then raise exception 'Atributos inválidos.'; end if;
  end loop;
  perform rpg9.salvar_ficha(s,jsonb_build_object('id',alvo,'revisao',f.revisao,'tipo',f.tipo,'nome',f.nome,
    'nivel',f.nivel,'notas',f.notas,'forcas',alteracoes,'pa',coalesce(v->'pa',to_jsonb(f.pa)),
    'atuais',f.atuais||coalesce(v->'atuais','{}'),'atributos',f.atributos||coalesce(v->'atributos','{}')));
 when 'aplicar' then
  if v-array['titulo','texto','duracao','duracao_unidade','latencia','ajustes','restricoes','etiquetas','publico','ignorar_protecao_condicao','remover_condicao','carta_modelo','revisao_carta']<>'{}'
    then raise exception 'Selecione somente os dados do efeito.'; end if;
  if v?'carta_modelo' and not exists(select from rpg9.cartas where sala_id=s.id and id=(v->>'carta_modelo')::uuid
    and revisao=(v->>'revisao_carta')::int) then raise exception 'A carta de referência mudou ou não pertence à mesa.'; end if;
  -- A consequência é arbitrada, não é uma jogada, não dispara o uso da carta.
  if exists(select from rpg9.efeitos where id=p) then raise exception 'Identificador de efeito já existente.'; end if;
  perform rpg9.controlar_efeito(s.id,'efeito',(v-array['carta_modelo','revisao_carta'])||
    jsonb_build_object('id',p,'alvos',jsonb_build_array(alvo),'carta_origem',v->'carta_modelo'));
  res:=jsonb_build_object('id',p,'aplicado',exists(select from rpg9.efeitos where id=p));
 when 'editar' then
  -- Mudanças de regra/duração são globais ao efeito; só editar se ele tiver um alvo remanescente.
  if not e.ativado or exists(select from rpg9.efeitos_alvos a where a.efeito_id=e.id and a.ficha_id<>alvo and not a.encerrado)
    then raise exception 'Edite somente efeito ativo de um alvo. Remova deste alvo e aplique novo efeito se compartilhado.'; end if;
  if v-array['id','revisao','duracao','renovar','ajustes','restricoes']<>'{}' then raise exception 'Dados de edição inválidos.'; end if;
  regra:=coalesce(v->'ajustes',e.ajustes-'imediato');
  if regra?'imediato' then raise exception 'Ajustes imediatos anteriores não são reaplicados.'; end if;
  perform rpg9.validar_ajustes(regra,false);
  perform rpg9.validar_restricoes(coalesce(v->'restricoes',e.restricoes));
  perform rpg9.revisar_condicao(s.id,'editar_condicao',jsonb_build_object('id',eid,'revisao',e.revisao_condicao,
   'alvos',jsonb_build_array(alvo),'duracao',v->'duracao','renovar',coalesce(v->'renovar','false')));
  update rpg9.efeitos set ajustes=regra||case when e.ajustes?'imediato' then jsonb_build_object('imediato',e.ajustes->'imediato') else '{}' end,
   restricoes=coalesce(v->'restricoes',e.restricoes) where id=eid;
 when 'remover' then
  if not rpg9.encerrar_condicao_alvo(e,alvo) then raise exception 'A condição não se encontra ativa neste alvo.'; end if;
  update rpg9.efeitos set revisao_condicao=revisao_condicao+1 where id=eid;
 when 'vinculos' then
  if exists(select from rpg9.cartas c join rpg9.arvore_nos n on n.carta_id=c.id
      where c.id in ((v->>'raca_id')::uuid,(v->>'arquetipo_id')::uuid)) then raise exception 'Use a árvore para adquirir este modelo.'; end if;
  perform rpg9.vincular_estrutura(s.id,alvo,v||jsonb_build_object('revisao',f.revisao));
 when 'conceder','retirar' then
  select * into k from rpg9.cartas where sala_id=s.id and id=(v->>'carta_id')::uuid and not basica and estrutural is null;
  if not found then raise exception 'Selecione uma carta comum desta mesa.'; end if;
  if op='conceder' then
   if not rpg9.receber_no_inventario(alvo,k,1) then raise exception 'Carta bloqueada ou quantidade incompatível.'; end if;
  else
   select * into vi from rpg9.vinculos where sala_id=s.id and ficha_id=alvo and carta_id=k.id for update;
   if not found or vi.quantidade=0 or coalesce(vi.vinculo_obrigatorio,'liberado')<>'liberado'
     or exists(select from rpg9.trabalhos t where t.ficha_id=alvo and t.equipamento_id=k.id and t.estado='pendente')
     or exists(select from rpg9.arvore_aquisicoes a join rpg9.arvore_nos n on n.id=a.no_id where a.ficha_id=alvo and n.carta_id=k.id)
    then raise exception 'Carta indisponível, vinculada, em reparação ou adquirida pela árvore.'; end if;
   -- Mesma representação de exemplar retirado utilizada na transferência de inventário.
   update rpg9.vinculos set quantidade=0,no_monte=true,descartada=true,empunhada=false,pronta_turno=0,excecao_equipamento=false
      where sala_id=s.id and ficha_id=alvo and carta_id=k.id;
  end if;
  perform rpg9.conferir_cartas(s.id,alvo);
  update rpg9.fichas set revisao=revisao+1 where id=alvo;
 when 'teste' then
  res:=rpg9.operar(s.id,'liberar_teste_direcionado',jsonb_build_object('cena_id',d->'cena_id','sessao_id',d->'sessao_id',
   'fichas',jsonb_build_array(alvo),'lote',p,'teste',v));
 when 'rolar' then
  res:=rpg9.operar(s.id,'rolar',jsonb_build_object('ficha_id',alvo,'sessao_id',d->'sessao_id',
   'atributo',v->'atributo','bonus',v->'bonus','faces_esperadas',v->'faces_esperadas'));
 when 'excecao' then
  perform rpg9.autorizar_excecao(s,v||jsonb_build_object('ficha_id',alvo,'cena_id',d->'cena_id','sessao_id',d->'sessao_id','turno',d->'turno'));
 when 'arvore' then
  res:=rpg9.operar(s.id,'adquirir_no_arvore',v||jsonb_build_object('ficha_id',alvo));
 when 'usar' then
  -- Encaminhamento intacto ao motor normal de cartas (inclusive automação e custos).
  if v->>'ficha_id' is distinct from alvo::text or (v->>'revisao')::int is distinct from f.revisao
    or (v->>'cena_id')::uuid is distinct from rpg9.cena_atual()
    or (v->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(s.id) then raise exception 'Contexto da carta divergente.'; end if;
  res:=rpg9.operar(s.id,'usar_cartas',v);
 else raise exception 'Intervenção desconhecida.';
 end case;
 depois:=rpg9.intervencao_estado(s.id,alvo,eid);
 insert into rpg9.intervencoes_mestre(sala_id,pedido,sessao_id,cena_id,ficha_id,mestre_id,operacao,dados,anterior,posterior,resultado)
 values(s.id,p,m.sessao_ativa_id,rpg9.cena_atual(),alvo,auth.uid(),op,d,antes,depois,res);
 perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true);
 return res;
end $$;

revoke all on function rpg9.intervencao_estado(uuid,uuid,uuid),rpg9.intervencao_rapida(public.salas,jsonb) from public,anon,authenticated;

-- Integrar no despachante instalado antes de qualquer caminho de automação.
do $$
declare src text; trecho text:='    v_sala.turno_usuario:=rpg9.vez_da_cena(v_sala);';
begin
 select pg_get_functiondef('rpg9.operar(uuid,text,jsonb)'::regprocedure) into src;
 if strpos(src,trecho)=0 or strpos(substr(src,strpos(src,trecho)+length(trecho)),trecho)>0 then raise exception 'Despachante divergente.'; end if;
 execute replace(src,trecho,$b$    if p_acao='intervencao_rapida' then return rpg9.intervencao_rapida(v_sala,p_dados); end if;
$b$||trecho);
end $$;
