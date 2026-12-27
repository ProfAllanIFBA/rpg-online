-- Etapa 38. Sala = campanha. A decisão é exclusiva e os efeitos são atribuições absolutas.
create table rpg9.mundo_decisoes (
 sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
 id uuid not null, nome text not null check(length(btrim(nome)) between 1 and 120),
 anterior uuid, exige text, opcoes jsonb not null, ativa boolean not null,
 resultado text, revisao int not null default 1, criada timestamptz not null default clock_timestamp(),
 primary key(sala_id,id), foreign key(sala_id,anterior) references rpg9.mundo_decisoes(sala_id,id),
 check((anterior is null)=(exige is null))
);
create index mundo_dependencias on rpg9.mundo_decisoes(sala_id,anterior);
create table rpg9.mundo_historico (
 sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade, id uuid not null,
 decisao uuid, nome text not null, anterior text, resultado text, aviso text,
 autor uuid not null, origem text not null, ficha uuid, motivo text, efeitos jsonb not null,
 pedido jsonb, em timestamptz not null default clock_timestamp(), primary key(sala_id,id)
);
create index mundo_cronologia on rpg9.mundo_historico(sala_id,em desc);
alter table rpg9.mundo_decisoes enable row level security;
alter table rpg9.mundo_historico enable row level security;
revoke all on rpg9.mundo_decisoes,rpg9.mundo_historico from public,anon,authenticated;

-- Bloqueio de trânsito independente do sigilo ou de descobertas individuais.
alter table rpg9.ambientes add column mundo_bloqueado boolean not null default false;
alter table rpg9.saidas add column mundo_bloqueado boolean not null default false;
alter table rpg9.rotas_mundi add column mundo_bloqueado boolean not null default false;
alter table rpg9.diario add column mundo_bloqueado boolean not null default false;

-- Catálogo privado: a mesma lista delimita alvos de edição, execução e auditoria.
create function rpg9.mundo_alvos(s uuid) returns jsonb language sql stable set search_path='' as $$
 select coalesce(jsonb_object_agg(chave,jsonb_build_object('nome',nome,'valor',valor)),'{}') from (
 select 'local:'||id chave,nome,descricao valor from rpg9.localidades where sala_id=s
 union all select 'mapa:'||id,nome,visivel::text from rpg9.localidades where sala_id=s
 union all select 'rota:'||id,nome,(visivel and not mundo_bloqueado)::text from rpg9.rotas_mundi where sala_id=s
 union all select 'ambiente:'||a.id||':'||c.id,c.nome||' · '||a.nome,(not a.mundo_bloqueado)::text
 from rpg9.ambientes a join rpg9.cenas c on c.id=a.cena_id where c.sala_id=s
 union all select 'saida:'||a.id||':'||c.id,c.nome||' · '||a.nome,
 ((a.visivel or exists(select from rpg9.segredos k where k.cena_id=c.id and k.saida_id=a.id)) and not a.mundo_bloqueado)::text
 from rpg9.saidas a join rpg9.cenas c on c.id=a.cena_id where c.sala_id=s
 union all select 'dialogo:'||d.id,c.nome||' · '||left(d.enunciado,100),(d.estado='aberto')::text
 from rpg9.dialogos d join rpg9.cenas c on c.id=d.cena_id where c.sala_id=s and d.estado in ('aberto','rascunho')
 union all select 'missao:'||id,titulo,(visivel and not mundo_bloqueado)::text from rpg9.diario where sala_id=s and meta is not null
 union all select 'descricao:'||id,titulo,descricao from rpg9.diario where sala_id=s and meta is not null
 union all select 'evento:'||id,nome,ativo::text from rpg9.eventos_preparados where sala_id=s
 union all select 'mercador:'||id,nome,visivel::text from rpg9.comercio_mercadores where sala_id=s
 union all select 'negociacao:'||id,nome,aprovar::text from rpg9.comercio_mercadores where sala_id=s
 union all select 'condicoes:'||id,nome,condicoes from rpg9.comercio_mercadores where sala_id=s
 union all select 'relacao:'||r.id,e.nome||' · '||coalesce(f.nome,'Coletivo')||' ('||e.minimo||' a '||e.maximo||')',r.valor::text
 from rpg9.reputacao_relacoes r join rpg9.reputacao_entidades e on e.sala_id=s and e.id=r.entidade_id
 left join rpg9.fichas f on f.sala_id=s and f.id=r.ficha_id where r.sala_id=s
 ) x
$$;

create function rpg9.mundo_fontes(s uuid) returns jsonb language sql stable set search_path='' as $$
 select coalesce(jsonb_object_agg(k,n),'{}') from (
 select 'dialogo:'||d.id||':'||(o->>'id')||':'||b::text k,c.nome||' · '||left(d.enunciado,65)||' → '||(o->>'nome') n
 from rpg9.dialogos d join rpg9.cenas c on c.id=d.cena_id cross join lateral jsonb_array_elements(d.opcoes)o
 cross join (values(true),(false)) v(b) where c.sala_id=s
 union all select 'objeto:'||id||'::'||b::text,nome from rpg9.objetos_cena cross join (values(true),(false)) v(b) where sala_id=s
 union all select 'missao:'||id||'::true',titulo from rpg9.diario where sala_id=s and meta is not null
 ) x where k is not null
$$;

create function rpg9.mundo_validar(s uuid,lista jsonb,alvos jsonb) returns void language plpgsql set search_path='' as $$
declare x jsonb; k text; v text; tipo text; vistos text[]:='{}';
begin
 if jsonb_typeof(lista) is distinct from 'array' or jsonb_array_length(lista)>40 then raise exception 'Lista de consequências inválida.'; end if;
 for x in select value from jsonb_array_elements(lista) loop
  k:=x->>'alvo'; v:=x->>'valor'; tipo:=split_part(k,':',1);
  if k is null or not alvos?k or k=any(vistos) or v is null then raise exception 'Alvo indisponível ou repetido.'; end if;
  vistos:=array_append(vistos,k);
  if tipo='relacao' then
   if not exists(select from rpg9.reputacao_relacoes r join rpg9.reputacao_entidades e on e.sala_id=s and e.id=r.entidade_id
     where r.sala_id=s and r.id=split_part(k,':',2)::uuid and v::int between e.minimo and e.maximo) then raise exception 'Reputação fora da escala.'; end if;
  elsif tipo in ('local','descricao','condicoes') then
   if length(v)>(case when tipo='condicoes' then 1000 else 2000 end) then raise exception 'Descrição muito longa.'; end if;
  elsif v not in ('true','false') then raise exception 'Selecione sim ou não.'; end if;
 end loop;
end $$;

create function rpg9.mundo_efeitos(s uuid,ev uuid,lista jsonb) returns jsonb language plpgsql set search_path='' as $$
declare antes jsonb:=rpg9.mundo_alvos(s); depois jsonb; x jsonb; k text; tipo text; a uuid; c uuid; b boolean; v text;
begin
 perform rpg9.mundo_validar(s,lista,antes);
 for x in select value from jsonb_array_elements(lista) loop
  k:=x->>'alvo'; tipo:=split_part(k,':',1); a:=split_part(k,':',2)::uuid; c:=nullif(split_part(k,':',3),'')::uuid;
  v:=x->>'valor'; b:=v='true';
  case tipo
   when 'local' then update rpg9.localidades set descricao=v where sala_id=s and id=a;
   when 'mapa' then update rpg9.localidades set visivel=b where sala_id=s and id=a;
   when 'rota' then update rpg9.rotas_mundi set visivel=b,mundo_bloqueado=not b where sala_id=s and id=a;
   when 'ambiente' then update rpg9.ambientes set mundo_bloqueado=not b where cena_id=c and id=a;
   when 'saida' then
    update rpg9.saidas set mundo_bloqueado=not b,visivel=case when exists(select from rpg9.segredos where cena_id=c and saida_id=a)
     then visivel else b end where cena_id=c and id=a;
   when 'dialogo' then update rpg9.dialogos set estado=case when b then 'aberto' else 'rascunho' end,revisao=revisao+1 where id=a and estado in ('aberto','rascunho');
   when 'missao' then update rpg9.diario set visivel=b,mundo_bloqueado=not b,revisao=revisao+1 where sala_id=s and id=a;
   when 'descricao' then update rpg9.diario set descricao=v,revisao=revisao+1 where sala_id=s and id=a;
   when 'evento' then update rpg9.eventos_preparados set ativo=b where sala_id=s and id=a;
   when 'mercador' then update rpg9.comercio_mercadores set visivel=b,revisao=revisao+1 where sala_id=s and id=a;
   when 'negociacao' then update rpg9.comercio_mercadores set aprovar=b,revisao=revisao+1 where sala_id=s and id=a;
   when 'condicoes' then update rpg9.comercio_mercadores set condicoes=v,revisao=revisao+1 where sala_id=s and id=a;
   when 'relacao' then perform rpg9.reputacao_mudar(s,a,null,'mundo',ev,v::int,true,'Decisão do mundo');
  end case;
  if not found then raise exception 'Destino alterado. Atualize o mundo.'; end if;
  if c is not null then update rpg9.exploracoes set revisao=revisao+1 where cena_id=c; end if;
  if tipo in ('local','mapa','rota') then update rpg9.posicoes_mundi set revisao=revisao+1 where sala_id=s; end if;
 end loop;
 depois:=rpg9.mundo_alvos(s);
 return coalesce((select jsonb_agg(jsonb_build_object('alvo',y,'nome',antes->y->>'nome','antes',antes->y->>'valor','depois',depois->y->>'valor'))
 from (select value->>'alvo' y from jsonb_array_elements(lista)) z),'[]');
end $$;

create function rpg9.mundo_resolver(d rpg9.mundo_decisoes,op jsonb,ev uuid,origem text,f uuid,pedido jsonb)
returns void language plpgsql set search_path='' as $$
declare efeitos jsonb; s uuid:=d.sala_id;
begin
 if d.anterior is not null and not exists(select from rpg9.mundo_decisoes where sala_id=s and id=d.anterior and resultado=d.exige)
 then raise exception 'Decisão anterior não satisfeita.'; end if;
 if d.resultado is distinct from (op->>'nome') and exists(select from rpg9.mundo_decisoes where sala_id=s and anterior=d.id and resultado is not null)
 then raise exception 'Há decisões posteriores já resolvidas. Corrija os efeitos diretamente.'; end if;
 efeitos:=rpg9.mundo_efeitos(s,ev,op->'efeitos');
 update rpg9.mundo_decisoes set resultado=op->>'nome',revisao=revisao+1 where sala_id=s and id=d.id and revisao=d.revisao;
 if not found then raise exception 'Decisão atualizada.'; end if;
 insert into rpg9.mundo_historico(sala_id,id,decisao,nome,anterior,resultado,aviso,autor,origem,ficha,motivo,efeitos,pedido)
 values(s,ev,d.id,d.nome,d.resultado,op->>'nome',nullif(btrim(op->>'aviso'),''),auth.uid(),origem,f,pedido->>'motivo',efeitos,pedido);
end $$;

create function rpg9.mundo_sinal(s uuid) returns void language plpgsql set search_path='' as $$
begin
 perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s::text,true);
 perform rpg9.sinalizar_diario(s);
 perform rpg9.notificar_cena(s);
end $$;

-- Sem RPC de confirmação pelo jogador. Apenas o motor emite este fato.
create function rpg9.mundo_evento(s uuid,t text,a uuid,o uuid,passou boolean,f uuid) returns void language plpgsql set search_path='' as $$
declare chave text:=t||':'||a||':'||coalesce(o::text,'')||':'||passou::text; r record; mudou boolean:=false;
begin
 if not exists(select from rpg9.mundo_decisoes where sala_id=s and ativa and resultado is null) then return; end if;
 perform 1 from public.salas where id=s for update;
 -- Conjunto elegível antes do evento. Nenhuma atribuição gera outro disparo.
 for r in select d as dec,x as op from rpg9.mundo_decisoes d cross join lateral jsonb_array_elements(d.opcoes)x
 where d.sala_id=s and d.ativa and d.resultado is null and x->>'fonte'=chave
 and (d.anterior is null or exists(select from rpg9.mundo_decisoes p where p.sala_id=s and p.id=d.anterior and p.resultado=d.exige))
 order by d.criada,d.id loop
  begin
   perform rpg9.mundo_resolver(r.dec,r.op,gen_random_uuid(),chave,f,null);
  exception when raise_exception then
   -- Um alvo editado/removido não deve paralisar a partida. Nunca enviar o diagnóstico ao jogador.
   update rpg9.mundo_decisoes set ativa=false,revisao=revisao+1 where sala_id=s and id=(r.dec).id;
   insert into rpg9.mundo_historico(sala_id,id,decisao,nome,autor,origem,ficha,motivo,efeitos)
    values(s,gen_random_uuid(),(r.dec).id,(r.dec).nome,auth.uid(),chave,f,'Automação suspensa · '||(r.op->>'nome')||' · '||sqlerrm,'[]');
  end;
  mudou:=true;
 end loop;
 if mudou then perform rpg9.mundo_sinal(s); end if;
end $$;

create function rpg9.mundo_operar(s uuid,acao text,p jsonb) returns void language plpgsql security definer set search_path='' as $$
declare sala public.salas:=rpg9.acesso(s,true); a uuid:=(p->>'id')::uuid; d rpg9.mundo_decisoes; ev uuid:=(p->>'pedido')::uuid;
 pai uuid:=(p->>'anterior')::uuid; req text:=p->>'exige'; op jsonb; h rpg9.mundo_historico; fontes jsonb; alvos jsonb;
 nomes text[]:='{}'; chaves text[]:='{}'; k text; n text; efeitos jsonb;
begin
 if sala.modo is distinct from 'rpg9' or sala.mestre_id is distinct from auth.uid() then raise insufficient_privilege using message='Somente o mestre RPG 9.'; end if;
 if pg_column_size(p)>200000 then raise exception 'Divida a decisão.'; end if;
 if acao in ('aplicar','ajuste') then
  if ev is null then raise exception 'Identifique o pedido.'; end if;
  select * into h from rpg9.mundo_historico where sala_id=s and id=ev;
  if found then
   if h.pedido=(p||jsonb_build_object('acao',acao)) then return; end if;
   raise exception 'Pedido reutilizado.';
  end if;
  p:=p||jsonb_build_object('acao',acao);
 end if;
 select * into d from rpg9.mundo_decisoes where sala_id=s and id=a for update;
 if acao<>'ajuste' and (a is null or coalesce(d.revisao,0) is distinct from (p->>'revisao')::int) then raise exception 'Atualize as decisões.'; end if;
 if acao='salvar' then
  if d.resultado is not null then raise exception 'Decisão já registrada.'; end if;
  if pai is not null then
   if not exists(select from rpg9.mundo_decisoes m,jsonb_array_elements(m.opcoes) x where m.sala_id=s and m.id=pai and x->>'nome'=req)
    then raise exception 'Requisito inválido.'; end if;
   if exists(with recursive caminho as (select id,anterior from rpg9.mundo_decisoes where sala_id=s and id=pai
    union select m.id,m.anterior from rpg9.mundo_decisoes m join caminho c on m.id=c.anterior where m.sala_id=s)
    select from caminho where id=a) then raise exception 'Dependência circular.'; end if;
  end if;
  if jsonb_typeof(p->'opcoes') is distinct from 'array' or jsonb_array_length(p->'opcoes') not between 1 and 16 then raise exception 'Use de 1 a 16 desfechos.'; end if;
  fontes:=rpg9.mundo_fontes(s); alvos:=rpg9.mundo_alvos(s);
  for op in select value from jsonb_array_elements(p->'opcoes') loop
   n:=op->>'nome'; k:=nullif(op->>'fonte','');
   if coalesce(length(btrim(n)),0) not between 1 and 100 or n=any(nomes) or length(op->>'aviso')>1000 then raise exception 'Confira nomes únicos e relatos.'; end if;
   if k is not null and (not fontes?k or k=any(chaves)) then raise exception 'Evento inexistente ou duplicado.'; end if;
   nomes:=array_append(nomes,n); chaves:=array_append(chaves,k);
   perform rpg9.mundo_validar(s,op->'efeitos',alvos);
  end loop;
  if exists(select from rpg9.mundo_decisoes where sala_id=s and anterior=a and not(exige=any(nomes))) then raise exception 'Há outro acontecimento que exige esse desfecho.'; end if;
  insert into rpg9.mundo_decisoes as m(sala_id,id,nome,anterior,exige,opcoes,ativa) values(s,a,p->>'nome',pai,req,p->'opcoes',(p->>'ativa')::boolean)
  on conflict(sala_id,id) do update set nome=excluded.nome,anterior=excluded.anterior,exige=excluded.exige,opcoes=excluded.opcoes,ativa=excluded.ativa,revisao=m.revisao+1;
 elsif acao='aplicar' and d.id is not null then
  select x into op from jsonb_array_elements(d.opcoes)x where x->>'nome'=p->>'resultado';
  if not found or (d.resultado is not null and coalesce(btrim(p->>'motivo'),'')='') then raise exception 'Selecione o resultado e justifique a correção.'; end if;
  perform rpg9.mundo_resolver(d,op,ev,'manual',null,p);
 elsif acao='ajuste' then
  if coalesce(btrim(p->>'motivo'),'')='' or jsonb_array_length(p->'efeitos')=0 then raise exception 'Informe motivo e consequências.'; end if;
  efeitos:=rpg9.mundo_efeitos(s,ev,p->'efeitos');
  insert into rpg9.mundo_historico(sala_id,id,nome,autor,origem,motivo,efeitos,pedido)
   values(s,ev,'Intervenção',auth.uid(),'manual',p->>'motivo',efeitos,p);
 else raise exception 'Ação indisponível.'; end if;
 perform rpg9.mundo_sinal(s);
end $$;

create function rpg9.mundo_consultar(s uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare sala public.salas:=rpg9.acesso(s);
begin
 if sala.modo is distinct from 'rpg9' then raise exception 'Selecione RPG 9.'; end if;
 if sala.mestre_id is distinct from auth.uid() then
  return jsonb_build_object('avisos',coalesce((select jsonb_agg(h.aviso order by h.em desc) from rpg9.mundo_historico h
    join rpg9.mundo_decisoes d on d.sala_id=s and d.id=h.decisao where h.sala_id=s and h.aviso is not null
    and h.id=(select z.id from rpg9.mundo_historico z where z.sala_id=s and z.decisao=d.id order by z.em desc,z.id desc limit 1)),'[]'));
 end if;
 return jsonb_build_object('alvos',rpg9.mundo_alvos(s),'fontes',rpg9.mundo_fontes(s),
  'decisoes',coalesce((select jsonb_agg(to_jsonb(d)-'sala_id' order by criada,id) from rpg9.mundo_decisoes d where sala_id=s),'[]'),
  'historico',coalesce((select jsonb_agg(to_jsonb(h)-array['sala_id','pedido'] order by em desc,id) from rpg9.mundo_historico h where sala_id=s),'[]'));
end $$;

create function public.rpg9_mundo(p_sala uuid) returns jsonb language sql stable security invoker set search_path='' as $$select rpg9.mundo_consultar(p_sala)$$;
create function public.rpg9_alterar_mundo(p_sala uuid,p_acao text,p_dados jsonb) returns void language sql security invoker set search_path='' as $$select rpg9.mundo_operar(p_sala,p_acao,p_dados)$$;
revoke all on function rpg9.mundo_alvos(uuid),rpg9.mundo_fontes(uuid),rpg9.mundo_validar(uuid,jsonb,jsonb),rpg9.mundo_efeitos(uuid,uuid,jsonb),
 rpg9.mundo_resolver(rpg9.mundo_decisoes,jsonb,uuid,text,uuid,jsonb),rpg9.mundo_sinal(uuid),rpg9.mundo_evento(uuid,text,uuid,uuid,boolean,uuid),
 rpg9.mundo_operar(uuid,text,jsonb),rpg9.mundo_consultar(uuid),public.rpg9_mundo(uuid),public.rpg9_alterar_mundo(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function rpg9.mundo_operar(uuid,text,jsonb),rpg9.mundo_consultar(uuid),public.rpg9_mundo(uuid),public.rpg9_alterar_mundo(uuid,text,jsonb) to authenticated;


-- Preservar as definições das etapas anteriores e falhar se algum ponto de integração mudou.
do $integrar$
declare r record; def text;
begin
 for r in select * from (values
 ('rpg9.reputacao_evento(uuid,text,uuid,uuid,boolean,uuid)','if mudou then perform realtime.send',
  'perform rpg9.mundo_evento(s,t,a,o,passou,f);
  if mudou then perform realtime.send'),
 ('rpg9.projetar_exploracao(uuid,boolean)','s.origem=e.atual and (',
  's.origem=e.atual and not s.mundo_bloqueado and not exists(select from rpg9.ambientes dest where dest.cena_id=c and dest.id=s.destino and dest.mundo_bloqueado) and ('),
 ('rpg9.explorar(public.salas,uuid,jsonb)','id=alvo and origem=e.atual','id=alvo and origem=e.atual and not mundo_bloqueado'),
 ('rpg9.explorar(public.salas,uuid,jsonb)','if destino_ is null then',
  'if destino_ is null or (acao<>''redirecionar'' and exists(select from rpg9.ambientes where cena_id=c and id=destino_ and mundo_bloqueado)) then'),
 ('rpg9.consultar_mapa_mundi(uuid,uuid,boolean)','rv.visivel and o.visivel','not rv.mundo_bloqueado and rv.visivel and o.visivel'),
 ('rpg9.consultar_mapa_mundi(uuid,uuid,boolean)','if r.id is null or','if r.id is null or r.mundo_bloqueado or'),
 ('rpg9.confirmar_viagem(uuid,jsonb)','if not coalesce(pos.local_id','if r.mundo_bloqueado or not coalesce(pos.local_id'),
 ('rpg9.projetar_diario(uuid,boolean,uuid)','(d.visivel and rpg9.reputacao_permite_conta','(not d.mundo_bloqueado and d.visivel and rpg9.reputacao_permite_conta'),
 ('rpg9.desfecho_diario(uuid,text,uuid,uuid,boolean,uuid)','and concluido_em is null and rpg9.reputacao_permite',
  'and concluido_em is null and not mundo_bloqueado and rpg9.reputacao_permite'),
 ('rpg9.publicar_conclusoes_diario(rpg9.diario)','and not visivel returning','and not mundo_bloqueado and not visivel returning'),
 ('public.mesa_exportar_campanha(uuid)','jsonb_build_object(''reputacao'',case','jsonb_build_object(''mundo'',rpg9.mundo_consultar(p_sala),''reputacao'',case')
 ) v(assinatura,antes,depois) loop
  def:=pg_get_functiondef(r.assinatura::regprocedure);
  if strpos(def,r.antes)=0 then raise exception 'Integração divergente em %',r.assinatura; end if;
  execute replace(def,r.antes,r.depois);
 end loop;
end $integrar$;
