-- Etapa 45: proposta narrativa, arbitragem e regra reutilizável. Sem custo até executar.
create table rpg9.improvisos (
 sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
 id uuid not null, cena_id uuid, sessao_id uuid, ficha_id uuid not null,
 autor uuid not null, titulo text not null, descricao text not null,
 origem text not null check(origem in ('acao','defesa','resistencia')),
 pendencia uuid, estado text not null default 'proposta' check(estado in ('proposta','preparada','executada','cancelada')),
 regra jsonb, resultado jsonb, revisao int not null default 1,
 auto_revisao int, nivel text, turno int, rodada int, faces int, objeto_revisao int, modelo boolean not null default false,
 carta_id uuid, evento_id uuid, pedido jsonb not null,
 criada timestamptz not null default clock_timestamp(),
 primary key(sala_id,id)
);
create index improvisos_contexto on rpg9.improvisos(sala_id,sessao_id,cena_id,criada desc);
alter table rpg9.improvisos enable row level security;
revoke all on rpg9.improvisos from public,anon,authenticated;

-- A pendência é conferida novamente antes de qualquer cobrança ou rolagem.
create function rpg9.improviso_pendencia(s uuid,f uuid,o text,i uuid) returns jsonb
language plpgsql set search_path='' as $$
declare a rpg9.acoes_cartas; t rpg9.testes_direcionados;
begin
 if o='acao' then return '{}'::jsonb; end if;
 if o='defesa' then
  select * into a from rpg9.acoes_cartas where sala_id=s and id=i and alvejado_id=f and situacao='pendente'
   and defesa is null and avulsa is null and cena_id is not distinct from rpg9.cena_atual()
   and sessao_id is not distinct from rpg9.sessao_ativa(s) for update;
  if not found then raise exception 'Defesa já respondida, em revisão ou fora da cena.'; end if;
  return jsonb_build_object('faces',rpg9.faces_da_acao(a),'nd',a.dados->'acerto','etiquetas',
   coalesce(a.consequencia->'etiquetas_dano','[]')||coalesce(a.consequencia->'etiquetas','[]'),'atacante',a.ficha_id);
 elsif o='resistencia' then
  select * into t from rpg9.testes_direcionados where sala_id=s and id=i and ficha_id=f
   and chat_id is not distinct from rpg9.chat_atual(s) and resolvido_em is null and not cancelado and avulsa is null
   and (regra?'acao_origem' or exists(select from rpg9.acoes_cartas a where a.id=t.lote and a.sala_id=s and a.consequencia?'resistencia')) for update;
  if not found then raise exception 'Resistência já respondida, em revisão ou fora da cena.'; end if;
  return jsonb_build_object('faces',t.faces_dado,'nd',t.nd,'bonus',coalesce((t.regra->>'bonus')::int,0),
   'etiquetas',coalesce(t.regra#>'{consequencia_do_uso,resistencia,etiquetas}',t.regra->'etiquetas_resistencia','[]'));
 end if;
 raise exception 'Origem inválida.';
end $$;

create function rpg9.improviso_validar(s uuid,p rpg9.improvisos,r jsonb) returns void
language plpgsql set search_path='' as $$
declare x jsonb; k record; alvo uuid; o rpg9.objetos_cena; modo text:=r->>'modo'; alvos uuid[];
begin
 if jsonb_typeof(r) is distinct from 'object' or pg_column_size(r)>16000 or
  r-array['modo','atributo','nd','oponente','atributo_oponente','bonus','pa','custos','minutos','esforco','alvos','sucesso','falha','objeto','carta_ref','narrativa_sucesso']<>'{}'
  or coalesce(modo,'') not in ('teste','disputa','narrativa')
  or not coalesce((r->>'pa')::int between 0 and 9999,false)
  or not coalesce((r->>'minutos')::int between 0 and 9999,false)
  or not coalesce((r->>'bonus')::int between -9999 and 9999,false)
  or length(coalesce(r->>'esforco',''))>240 then raise exception 'Confira modo, PA, modificador, tempo e esforço.'; end if;
 if modo<>'narrativa' and coalesce(r->>'atributo','') not in ('F','A','V','I','P','D','E','C','S') then raise exception 'Escolha um atributo.'; end if;
 if p.origem<>'acao' and modo='disputa' then raise exception 'A reação usa a meta da pendência original.'; end if;
 if modo='teste' and p.origem='acao' and not coalesce((r->>'nd')::int between 1 and 9999,false) then raise exception 'Informe a ND.'; end if;
 if modo='narrativa' and jsonb_typeof(r->'narrativa_sucesso') is distinct from 'boolean' then raise exception 'Arbitre sucesso ou falha.'; end if;
 if jsonb_typeof(r->'alvos') is distinct from 'array' or jsonb_array_length(r->'alvos') not between 1 and 20 then raise exception 'Selecione de 1 a 20 alvos.'; end if;
 alvos:=array(select distinct value::uuid from jsonb_array_elements_text(r->'alvos'));
 if cardinality(alvos)<>jsonb_array_length(r->'alvos') or exists(select from unnest(alvos) a where not exists(
   select from rpg9.fichas f where f.sala_id=s and f.id=a and f.tipo in ('jogador','npc') and rpg9.ficha_na_cena(s,f.id)
 )) then raise exception 'Há alvos repetidos ou fora da cena.'; end if;
 if modo='disputa' and (not coalesce((r->>'oponente')::uuid=any(alvos),false) or (r->>'oponente')::uuid=p.ficha_id
 or coalesce(r->>'atributo_oponente','') not in ('F','A','V','I','P','D','E','C','S')) then raise exception 'Escolha o oponente entre os alvos e seu atributo.'; end if;
 if jsonb_typeof(r->'custos') is distinct from 'object' or (r->'custos')-array['FV','FM','FE']<>'{}' then raise exception 'Custos inválidos.'; end if;
 for k in select * from jsonb_each(r->'custos') loop
  if not coalesce(k.value::text::int between 0 and 9999,false) then raise exception 'Custo inválido.'; end if;
 end loop;
 foreach x in array array[r->'sucesso',r->'falha'] loop
  if jsonb_typeof(x) is distinct from 'object' or x-array['texto','reserva','delta','condicao','turnos']<>'{}'
   or length(coalesce(x->>'texto',''))>500 or coalesce(x->>'reserva','') not in ('','FV','FM','FE')
   or not coalesce((x->>'delta')::int between -9999 and 9999,false)
   or ((x->>'delta')::int<>0 and coalesce(x->>'reserva','')='')
   or coalesce(x->>'condicao','') not in ('','movimento','recuperacao','teste','usar','reagir','defender')
   or not coalesce((x->>'turnos')::int between 1 and 9999,false) then raise exception 'Confira os desfechos.'; end if;
 end loop;
 if r->>'carta_ref' is not null and not exists(select from rpg9.cartas where sala_id=s and id=(r->>'carta_ref')::uuid) then raise exception 'Carta de referência indisponível.'; end if;
 if r->>'objeto' is not null then
  select * into o from rpg9.objetos_cena where sala_id=s and id=(r->>'objeto')::uuid and cena_id is not distinct from rpg9.cena_atual()
   and sessao_id is not distinct from rpg9.sessao_ativa(s) and not resolvido and teste_id is null for update;
  if not found then raise exception 'Objeto indisponível ou com teste pendente.'; end if;
 end if;
end $$;

-- Usar o motor de efeitos, reservas, objeto, relógio, gatilhos e validação da resposta aberta.
create function rpg9.improviso_executar(s public.salas,p rpg9.improvisos) returns jsonb
language plpgsql set search_path='' as $$
declare r jsonb:=p.regra; m rpg9.mesas:=rpg9.mesa_da_cena(s.id);
 f rpg9.fichas; oponente rpg9.fichas; o rpg9.objetos_cena; t rpg9.testes_direcionados;
 pend jsonb; teste jsonb; rival jsonb; tentativa jsonb; x jsonb; res jsonb; evt jsonb; preco jsonb:='{}';
 faces int; dado int; meta bigint; total bigint; passou boolean; custo int; item record; alvo uuid;
 referencia uuid:=(r->>'carta_ref')::uuid; ajuste record; v int; af bigint:=0; desfecho text;
 marcador text:=current_setting('rpg9.auto42',true);
begin
 if p.estado<>'preparada' or p.turno is distinct from m.turno or p.rodada is distinct from m.cena_acoes
  then raise exception 'A preparação não pertence ao turno atual. Prepare outra vez.'; end if;
 f:=rpg9.conferir_ficha_dialogo(s,p.ficha_id,true,'{}');
 perform rpg9.improviso_validar(s.id,p,r);
 pend:=rpg9.improviso_pendencia(s.id,f.id,p.origem,p.pendencia);
 if r->>'objeto' is not null then
  select * into strict o from rpg9.objetos_cena where id=(r->>'objeto')::uuid and sala_id=s.id for update;
  if o.revisao is distinct from p.objeto_revisao then raise exception 'O objeto mudou. Prepare a regra novamente.'; end if;
  perform rpg9.conferir_interacao(s,o,f,'{}');
 end if;
 if r->>'modo'<>'narrativa' then
  perform rpg9.conferir_condicao(s.id,f.id,case when p.origem='defesa' then 'defender' else 'teste' end);
 else
  -- Narrativa não inventa resultado de dado; arbitragem continua possível.
  passou:=(r->>'narrativa_sucesso')::boolean;
 end if;
 for item in select key,value from jsonb_each_text(r->'custos') loop
  if item.value::int>0 then
   if not coalesce((f.forcas->item.key->>'atual')::int>=item.value::int,false) then raise exception 'Reserva insuficiente (%).',item.key; end if;
   preco:=preco||jsonb_build_object(item.key,-item.value::int);
  end if;
 end loop;
 custo:=rpg9.cobrar_dialogo(f,r);
 if preco<>'{}' then perform rpg9.alterar_atuais_interno(s.id,f.id,preco,false); end if;
 faces:=coalesce((pend->>'faces')::int,p.faces);
 perform set_config('rpg9.auto42',p.auto_revisao::text,true);
 if r->>'modo'<>'narrativa' then
  dado:=rpg9.rolar_dx(faces);
  if p.origem='defesa' then
   v:=coalesce((f.atuais->>(r->>'atributo'))::int,(f.atributos->>(r->>'atributo'))::int);
   if v is null then raise exception 'Atributo não preenchido.'; end if;
   select * into ajuste from rpg9.ajuste_por_efeitos(s.id,f.id,r->>'atributo');
   teste:=jsonb_build_object('dado',dado,'faces',faces,'atributo',r->>'atributo','valor',v,'ajuste',ajuste.delta,
    'redutor',rpg9.redutor(s.id,f.id),'total',dado::bigint+v+ajuste.delta+rpg9.redutor(s.id,f.id));
  else teste:=rpg9.rolar_investigacao(s.id,f,r->>'atributo',faces,dado); end if;
  if p.origem<>'acao' then
   select a.resistencia into af from rpg9.afinidades_por_tipo(s.id,f.id,pend->'etiquetas') a;
   meta:=(pend->>'nd')::bigint;
  elsif r->>'modo'='disputa' then
   select * into strict oponente from rpg9.fichas where sala_id=s.id and id=(r->>'oponente')::uuid for update;
   rival:=rpg9.rolar_investigacao(s.id,oponente,r->>'atributo_oponente',faces,rpg9.rolar_dx(faces));
   meta:=(rival->>'total')::bigint;
  else meta:=(r->>'nd')::bigint; end if;
  total:=(teste->>'total')::bigint+(r->>'bonus')::int+coalesce(af,0)+coalesce((pend->>'bonus')::int,0);
  passou:=total>=meta;
  teste:=teste||jsonb_build_object('total',total,'nd',meta,'bonus_mestre',r->'bonus','afinidade',af,'rival',rival);
 end if;
 if p.origem<>'acao' then
  if r->>'modo'<>'narrativa' then
   tentativa:=teste||jsonb_build_object('estado','revisao','versao',gen_random_uuid(),'faces_dado',faces,
    'descricao',p.descricao,'proposta',r->'bonus','carta_id',null,'improviso',p.id);
   if p.origem='defesa' then update rpg9.acoes_cartas set avulsa=tentativa where id=p.pendencia;
   else update rpg9.testes_direcionados set avulsa=tentativa where sala_id=s.id and id=p.pendencia; end if;
   -- O motor original decide e dispara a reação, sem segundo dado nem segunda cobrança.
   perform rpg9.resistencia_avulsa(s,'validar_avulsa',jsonb_build_object('origem',p.origem,'id',p.pendencia,
    'versao',tentativa->'versao','cena_id',p.cena_id,'sessao_id',p.sessao_id));
  elsif p.origem='defesa' then
   update rpg9.acoes_cartas set defesa=jsonb_build_object('modo','improvisacao_narrativa','acertou',not passou,'por',auth.uid(),'improviso',p.id),
    situacao=case when passou then 'dispensada' else 'pendente' end,
    resolvida_em=case when passou then now() end,resolvida_por=case when passou then auth.uid() end where id=p.pendencia;
   if passou then perform rpg9.disparar_gatilhos(s.id,'defender',p.pendencia::text,f.id,null,(pend->>'atacante')::uuid); end if;
  else
   select * into strict t from rpg9.testes_direcionados where sala_id=s.id and id=p.pendencia for update;
   if t.regra?'consequencia_do_uso' then desfecho:=rpg9.desfecho_do_uso(s.id,t,passou);
   elsif passou then desfecho:=t.regra->>'sucesso';
   else desfecho:=rpg9.aplicar_falha_direcionada(s.id,f,t); end if;
   update rpg9.testes_direcionados set resolvido_em=now(),resolvido_por=auth.uid(),
    resultado=jsonb_build_object('narrativa',true,'sucesso',passou,'consequencia',desfecho,'improviso',p.id)
    where sala_id=s.id and id=p.pendencia;
  end if;
 elsif dado is not null then
  perform rpg9.disparar_gatilhos(s.id,'natural','improviso/'||p.id,f.id,null,null,dado,faces);
 end if;
 x:=case when passou then r->'sucesso' else r->'falha' end;
 for alvo in select value::uuid from jsonb_array_elements_text(r->'alvos') loop
  if (x->>'delta')::int<>0 then
   perform rpg9.controlar_efeito(s.id,'efeito',jsonb_build_object('titulo',left(p.titulo,65)||' · efeito',
    'alvos',jsonb_build_array(alvo),'publico',false,'evento_origem',p.id,'ajustes',jsonb_build_object('imediato',jsonb_build_object(x->>'reserva',(x->>'delta')::int))));
  end if;
  if coalesce(x->>'condicao','')<>'' then
   perform rpg9.controlar_efeito(s.id,'efeito',jsonb_build_object('titulo',left(p.titulo,65)||' · condição',
    'alvos',jsonb_build_array(alvo),'publico',false,'evento_origem',p.id,'duracao',x->'turnos',
    'restricoes',case when x->>'condicao' in ('movimento','recuperacao') then jsonb_build_object(x->>'condicao',true)
     else jsonb_build_object('acoes',jsonb_build_array(x->>'condicao')) end));
  end if;
 end loop;
 if o.id is not null then
  -- Os desfechos nativos do objeto (inclusive recompensas) são próprios, além da regra improvisada.
  perform rpg9.finalizar_objeto(o,f,jsonb_build_object('nome',left(p.titulo,80)),passou);
 end if;
 if (r->>'minutos')::int>0 then
  perform rpg9.avancar_relogio(s.id,jsonb_build_object('unidade','minutos','quantidade',r->'minutos',
   'minuto',(select minuto_narrativo from rpg9.mesas where sala_id=s.id)));
 end if;
 perform set_config('rpg9.auto42',coalesce(marcador,''),true);
 res:=jsonb_build_object('sucesso',passou,'teste',teste,'narrativa',r->>'modo'='narrativa','pa',custo,
  'custos',preco,'minutos',r->'minutos','desfecho',x,'pendencia',p.pendencia);
 update rpg9.improvisos set estado='executada',resultado=res,revisao=revisao+1 where sala_id=s.id and id=p.id;
 evt:=rpg9.resumir_evento(rpg9.publicar_dado(s.id,format('Improvisação · %s · %s · %s%s',
  p.titulo,case when passou then 'Sucesso' else 'Falha' end,case when dado is null then 'Arbitragem narrativa' else format('d%s → %s · Total %s / %s',faces,dado,total,meta) end,
  case when coalesce(x->>'texto','')<>'' then ' · '||(x->>'texto') else '' end)),
  'Improvisação · '||case when passou then 'Sucesso' else 'Falha' end,f.dono_id);
 return res||jsonb_build_object('evento',evt);
end $$;

create function rpg9.improviso_texto(p rpg9.improvisos) returns text language sql stable set search_path='' as $$
 select format(E'%s\nResolução: %s · %s\nPA: %s (quando há turnos); reservas: %s; tempo: %s min; esforço: %s.\nSucesso: %s. Falha: %s.\nO campo PA da carta de referência é zero; cobre somente o custo da regra acima. Mestre escolhe executor e alvos. Origem: %s. Objeto associado: %s (também aplica seus desfechos próprios). Referência: %s, sem uso automático. Execute pela Cena > Improvisações, não como uma segunda ação de carta.',
 p.descricao,p.regra->>'modo',case p.regra->>'modo' when 'teste' then format('1d + %s + %s vs %s',p.regra->>'atributo',p.regra->>'bonus',case when p.origem='acao' then 'ND '||(p.regra->>'nd') else 'meta e dado da pendência original' end)
 when 'disputa' then format('1d + %s + %s vs 1d + %s',p.regra->>'atributo',p.regra->>'bonus',p.regra->>'atributo_oponente') else 'Arbitragem narrativa' end,
 p.regra->>'pa',p.regra->>'custos',p.regra->>'minutos',p.regra->>'esforco',p.regra->>'sucesso',p.regra->>'falha',p.origem,coalesce((select nome from rpg9.objetos_cena where id=(p.regra->>'objeto')::uuid and sala_id=p.sala_id),'nenhum'),coalesce((select nome from rpg9.cartas where id=(p.regra->>'carta_ref')::uuid and sala_id=p.sala_id),'nenhuma'))
$$;

create function rpg9.improviso_operar(s public.salas,d jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare m rpg9.mesas:=rpg9.mesa_da_cena(s.id); mestre boolean:=s.mestre_id=auth.uid();
 c uuid:=rpg9.cena_atual(); sess uuid:=rpg9.sessao_ativa(s.id); ac text:=d->>'acao'; i uuid:=(d->>'id')::uuid;
 p rpg9.improvisos; base rpg9.improvisos; f rpg9.fichas; r jsonb; res jsonb; k uuid; x jsonb; ramo text; b jsonb; grafo jsonb;
 origem_ text:=coalesce(d->>'origem','acao'); origem_id uuid:=(d->>'pendencia')::uuid;
begin
 if auth.uid() is null or s.modo<>'rpg9' or not(d?&array['cena_id','sessao_id'])
  or (d->>'cena_id')::uuid is distinct from c or (d->>'sessao_id')::uuid is distinct from sess
  or (c is not null and not exists(select from rpg9.cenas where sala_id=s.id and id=c and estado='aberta' and sessao_id is not distinct from sess))
  or (not mestre and not rpg9.participa_cena(s.id,auth.uid())) then raise insufficient_privilege using message='Abra uma cena autorizada.'; end if;
 if ac='listar' then
  return jsonb_build_object('itens',coalesce((select jsonb_agg(case when mestre then to_jsonb(q)-'pedido'-'autor'
   else jsonb_build_object('id',q.id,'ficha_id',q.ficha_id,'titulo',q.titulo,'descricao',q.descricao,'origem',q.origem,'estado',q.estado,
    'resultado',case when q.estado='executada' then jsonb_build_object('sucesso',q.resultado->'sucesso','narrativa',q.resultado->'narrativa') end) end order by q.criada desc)
   from (select * from rpg9.improvisos where sala_id=s.id and cena_id is not distinct from c and sessao_id is not distinct from sess
    and (mestre or (autor=auth.uid() and exists(select from rpg9.fichas ff where ff.id=ficha_id and ff.sala_id=s.id and ff.dono_id=auth.uid())))
    order by (estado in ('proposta','preparada')) desc,criada desc limit 100) q),'[]'),
   'modelos',case when mestre then coalesce((select jsonb_agg(to_jsonb(z)-'pedido'-'autor' order by criada desc)
    from (select * from rpg9.improvisos z0 where z0.sala_id=s.id and z0.modelo and z0.estado='executada'
     and ((z0.cena_id is not distinct from c and z0.sessao_id is not distinct from sess)
      or exists(select from rpg9.cartas k0 where k0.sala_id=s.id and k0.id=z0.carta_id)) order by criada desc limit 100) z),'[]') else '[]'::jsonb end);
 end if;
 if ac is null or i is null or pg_column_size(d)>30000 then raise exception 'Pedido inválido.'; end if;
 select * into p from rpg9.improvisos where sala_id=s.id and id=i and cena_id is not distinct from c and sessao_id is not distinct from sess for update;
 if ac='propor' then
  if p.id is not null then
   if p.autor=auth.uid() and p.pedido=d then return jsonb_build_object('id',i,'reenvio',true); end if;
   raise exception 'Identificador já utilizado.';
  end if;
  if not mestre and (select count(*) from rpg9.improvisos where sala_id=s.id and autor=auth.uid() and estado in ('proposta','preparada') and cena_id is not distinct from c and sessao_id is not distinct from sess)>=20 then raise exception 'Há muitas propostas em aberto. Aguarde arbitragem.'; end if;
  f:=rpg9.conferir_ficha_dialogo(s,(d->>'ficha_id')::uuid,mestre,'{}');
  if origem_ not in ('acao','defesa','resistencia') or (origem_='acao')<>(origem_id is null)
   or coalesce(length(trim(d->>'titulo')),0) not between 1 and 80 or coalesce(length(trim(d->>'descricao')),0) not between 1 and 1000
   then raise exception 'Informe descrição e tipo de proposta.'; end if;
  perform rpg9.improviso_pendencia(s.id,f.id,origem_,origem_id);
  if d->>'modelo' is not null then
   if not mestre then raise insufficient_privilege; end if;
   select * into base from rpg9.improvisos where sala_id=s.id and id=(d->>'modelo')::uuid and modelo and estado='executada'
    and ((cena_id is not distinct from c and sessao_id is not distinct from sess) or exists(select from rpg9.cartas k0 where k0.sala_id=s.id and k0.id=improvisos.carta_id));
   if not found or origem_ is distinct from base.origem then raise exception 'Modelo indisponível.'; end if;
  end if;
  insert into rpg9.improvisos(sala_id,id,cena_id,sessao_id,ficha_id,autor,titulo,descricao,origem,pendencia,regra,pedido)
   values(s.id,i,c,sess,f.id,auth.uid(),trim(d->>'titulo'),trim(d->>'descricao'),origem_,origem_id,base.regra,d) returning * into p;
 elsif not mestre then raise insufficient_privilege using message='Arbitragem exclusiva do mestre.';
 elsif p.id is null then raise exception 'Proposta não encontrada nesta cena.';
 elsif ac='executar' and p.estado='executada' and (d->>'revisao')::int=p.revisao-1 then
  return p.resultado||jsonb_build_object('id',i,'reenvio',true);
 elsif (d->>'revisao')::int is distinct from p.revisao then raise exception 'A proposta mudou. Atualize.';
 elsif ac='preparar' then
  if p.estado not in ('proposta','preparada') then raise exception 'Proposta encerrada.'; end if;
  r:=d->'regra';
  if d->>'ficha_id' is not null and p.origem='acao' then p.ficha_id:=(d->>'ficha_id')::uuid; end if;
  f:=rpg9.conferir_ficha_dialogo(s,p.ficha_id,true,'{}');
  perform rpg9.improviso_validar(s.id,p,r);
  perform rpg9.improviso_pendencia(s.id,p.ficha_id,p.origem,p.pendencia);
  update rpg9.improvisos set ficha_id=p.ficha_id,regra=r,estado='preparada',auto_revisao=rpg9.auto_revisao(s.id),
   nivel=rpg9.auto_nivel(s.id,'fluxo',(r->>'carta_ref')::uuid),turno=m.turno,rodada=m.cena_acoes,faces=rpg9.dado_faces(s.id),objeto_revisao=(select revisao from rpg9.objetos_cena where sala_id=s.id and id=(r->>'objeto')::uuid),revisao=revisao+1
   where sala_id=s.id and id=i returning * into p;
  if coalesce((d->>'executar_agora')::boolean,false) and p.nivel='maximo' then
   perform set_config('rpg9.improviso_auto45','sim',true);
   res:=rpg9.improviso_executar(s,p);
   perform set_config('rpg9.improviso_auto45','',true);
  end if;
 elsif ac='executar' then res:=rpg9.improviso_executar(s,p);
 elsif ac='cancelar' then
  if p.estado not in ('proposta','preparada') then raise exception 'Proposta encerrada.'; end if;
  update rpg9.improvisos set estado='cancelada',revisao=revisao+1 where sala_id=s.id and id=i;
 elsif ac in ('salvar','carta','evento') then
  if p.estado<>'executada' then raise exception 'Execute a regra antes de salvá-la.'; end if;
  if ac='carta' and p.carta_id is null then
   -- Carta de regra autossuficiente (referência física); sua execução digital é uma nova proposta.
   k:=rpg9.salvar_carta(s.id,jsonb_build_object('nome',p.titulo,'tipo','Outro','texto',rpg9.improviso_texto(p),
    'pa',0,'basica',false,'limite_uso','livre','subtitulo','Regra de improvisação — arbitragem do mestre'));
   update rpg9.improvisos set carta_id=k where sala_id=s.id and id=i;
  elsif ac='evento' and p.evento_id is null then
   r:=p.regra;
   -- O editor 39 representa testes simples, PA, recurso e condição do executor.
   -- Não converter silenciosamente campos que o grafo não representa.
   if p.origem<>'acao' or r->>'modo'<>'teste' or r->>'bonus'<>'0' or r->>'minutos'<>'0'
    or coalesce(r->>'esforco','')<>'' or r->>'objeto' is not null or r->>'carta_ref' is not null or r->'alvos'<>jsonb_build_array(p.ficha_id)
    or exists(select from jsonb_each_text(r->'custos') where value::int<>0)
    then raise exception 'Este modelo exige a regra de improvisação; o editor de eventos não representa todos os campos.'; end if;
   b:=jsonb_build_array(jsonb_build_object('id','inicio','tipo','inicio','fonte','manual','sim','teste'),
    jsonb_build_object('id','teste','tipo','teste','texto',p.titulo,'atributo',r->>'atributo','nd',r->'nd','pa',r->'pa','sim','sucesso','nao','falha'));
   foreach ramo in array array['sucesso','falha'] loop
    x:=r->ramo;
    b:=b||jsonb_build_object('id',ramo,'tipo','mensagem','texto',coalesce(nullif(x->>'texto',''),ramo),'sim',ramo||'recurso');
    if (x->>'delta')::int<>0 then
     b:=b||jsonb_build_object('id',ramo||'recurso','tipo','recurso','alvo',x->>'reserva','valor',x->'delta','sim',ramo||'condicao');
    else b:=b||jsonb_build_object('id',ramo||'recurso','tipo','mensagem','texto','Sem ajuste de reserva','sim',ramo||'condicao'); end if;
    if coalesce(x->>'condicao','')<>'' then
     b:=b||jsonb_build_object('id',ramo||'condicao','tipo','condicao','texto',left(p.titulo,65)||' · condição','alvo',x->>'condicao','turnos',x->'turnos','sim','fim');
    else b:=b||jsonb_build_object('id',ramo||'condicao','tipo','mensagem','texto','Sem condição','sim','fim'); end if;
   end loop;
   grafo:=jsonb_build_object('formato',1,'blocos',b||jsonb_build_object('id','fim','tipo','fim'));
   perform rpg9.fluxo_validar(s.id,c,grafo);
   k:=gen_random_uuid();
   insert into rpg9.fluxos(sala_id,cena_id,sessao_id,id,nome,grafo,fonte,ativo) values(s.id,c,sess,k,p.titulo,grafo,'manual',true);
   update rpg9.improvisos set evento_id=k where sala_id=s.id and id=i;
  end if;
  update rpg9.improvisos set modelo=true,revisao=revisao+1 where sala_id=s.id and id=i;
 else raise exception 'Comando de improvisação inválido.'; end if;
 perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true);
 return coalesce(res,'{}')||jsonb_build_object('id',i);
end $$;

do $$
declare src text:=pg_get_functiondef('rpg9.auditar_operacao()'::regprocedure); trecho text:=$t$elsif t='cartas' then$t$;
begin
 if strpos(src,trecho)=0 then raise exception 'Histórico divergente.'; end if;
 src:=replace(src,$t$automatico boolean:=pg_trigger_depth()>1$t$,$t$automatico boolean:=coalesce(current_setting('rpg9.improviso_auto45',true)='sim',false) or pg_trigger_depth()>1$t$);
 execute replace(src,trecho,$t$elsif t='improvisos' then
  ids:=array(select distinct v from unnest(ids||coalesce(array(select value::uuid from jsonb_array_elements_text(x#>'{regra,alvos}')),'{}')) v);
  rotulo:='Improvisação · '||rotulo||' · '||(x->>'estado');
  a:=a-'pedido'; b:=b-'pedido';
 elsif t='cartas' then$t$);
end $$;
create trigger historico44 after insert or update or delete on rpg9.improvisos
 for each row execute function rpg9.auditar_operacao();

-- Preserva o despachante anterior e seu OID, o contexto de grupo e a autorização existente.
do $$
declare src text:=pg_get_functiondef('rpg9.operar(uuid,text,jsonb)'::regprocedure);
begin
 if strpos(src,'rpg9.motor_43')=0 or strpos(src,'rpg9.historico(s,p_dados)')=0 then raise exception 'Motor 44 divergente.'; end if;
 execute replace(src,'FUNCTION rpg9.operar(','FUNCTION rpg9.motor_44(');
end $$;
create or replace function rpg9.operar(p_sala uuid,p_acao text,p_dados jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare s public.salas; res jsonb;
begin
 if p_acao<>'improvisacao' then return rpg9.motor_44(p_sala,p_acao,p_dados); end if;
 s:=rpg9.acesso(p_sala,p_dados->>'acao' is distinct from 'listar');
 if p_dados->>'acao' is distinct from 'listar' then
  perform pg_advisory_xact_lock(hashtextextended(p_sala::text,704));
  perform set_config('rpg9.grupo44',gen_random_uuid()::text,true);
  perform set_config('rpg9.comando44','improvisacao',true);
 end if;
 res:=rpg9.improviso_operar(s,p_dados);
 perform set_config('rpg9.grupo44','',true); perform set_config('rpg9.comando44','',true);
 return res;
end $$;
revoke all on function rpg9.motor_44(uuid,text,jsonb),rpg9.improviso_pendencia(uuid,uuid,text,uuid),
 rpg9.improviso_validar(uuid,rpg9.improvisos,jsonb),rpg9.improviso_executar(public.salas,rpg9.improvisos),
 rpg9.improviso_operar(public.salas,jsonb),rpg9.improviso_texto(rpg9.improvisos) from public,anon,authenticated;

-- Arquivo autorizado da campanha: regras, propostas e desfechos sem ampliar projeção de jogadores.
do $$
declare src text:=pg_get_functiondef('public.mesa_exportar_campanha(uuid)'::regprocedure);
 trecho text:=$t$'eventos_visuais',case when$t$;
begin
 if strpos(src,trecho)=0 then raise exception 'Exportação divergente.'; end if;
 execute replace(src,trecho,$t$'improvisacoes',case when exists(select from public.salas where id=p_sala and mestre_id=auth.uid())
  then (select coalesce(jsonb_agg(to_jsonb(i)-'pedido'),'[]') from rpg9.improvisos i where sala_id=p_sala) end,
  'eventos_visuais',case when$t$);
end $$;

