-- Etapa 37: escalas locais, relações e critérios opcionais.
create table rpg9.reputacao_entidades (
 sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
 id uuid not null, tipo text not null check(tipo in ('faccao','npc','localidade')),
 alvo_id uuid, nome text not null check(length(btrim(nome)) between 1 and 100),
 minimo int not null, maximo int not null, inicial int not null,
 categorias jsonb not null default '[]', visivel boolean not null default false,
 revisao int not null default 1, primary key(sala_id,id),
 unique(sala_id,tipo,alvo_id), check((tipo='faccao')=(alvo_id is null)),
 check(minimo>=-1000000 and maximo<=1000000 and minimo<maximo and inicial between minimo and maximo),
 check(jsonb_typeof(categorias)='array')
);
create table rpg9.reputacao_relacoes (
 sala_id uuid not null, id uuid not null, entidade_id uuid not null, ficha_id uuid,
 valor int not null, visibilidade text not null check(visibilidade in ('oculta','categoria','valor')),
 revisao int not null default 1, primary key(sala_id,id),
 unique nulls not distinct(sala_id,entidade_id,ficha_id),
 foreign key(sala_id,entidade_id) references rpg9.reputacao_entidades(sala_id,id) on delete cascade,
 foreign key(sala_id,ficha_id) references rpg9.fichas(sala_id,id) on delete cascade
);
create table rpg9.reputacao_regras (
 sala_id uuid not null, id uuid not null, entidade_id uuid not null,
 tipo text not null check(tipo in ('dialogo','missao','preco','evento_dialogo','evento_objeto','evento_missao')),
 alvo_id uuid not null, opcao_id uuid, minimo int, maximo int,
 compra_pct int not null default 100 check(compra_pct between 0 and 1000),
 venda_pct int not null default 100 check(venda_pct between 0 and 1000),
 prioridade int not null default 0, delta int, destinatario_id uuid, coletivo boolean not null default false,
 sucesso boolean not null default true, ativa boolean not null default true,
 revisao int not null default 1, primary key(sala_id,id),
 foreign key(sala_id,entidade_id) references rpg9.reputacao_entidades(sala_id,id) on delete cascade,
 check(minimo is null or maximo is null or minimo<=maximo),
 check((tipo like 'evento_%')=(delta is not null)),
 check(delta is null or (delta<>0 and delta between -2000000 and 2000000))
);
create index reputacao_regras_alvo on rpg9.reputacao_regras(sala_id,tipo,alvo_id) where ativa;
create table rpg9.reputacao_historico (
 sala_id uuid not null, id uuid not null, relacao_id uuid not null,
 regra_id uuid, fonte_tipo text not null, fonte_id uuid not null,
 anterior int not null, atual int not null, motivo text not null,
 autor uuid, pedido jsonb, criado_em timestamptz not null default clock_timestamp(),
 primary key(sala_id,id),
 foreign key(sala_id,relacao_id) references rpg9.reputacao_relacoes(sala_id,id) on delete cascade,
 unique nulls not distinct(sala_id,relacao_id,regra_id,fonte_tipo,fonte_id)
);
create index reputacao_historico_relacao on rpg9.reputacao_historico(sala_id,relacao_id,criado_em desc);
alter table rpg9.reputacao_entidades enable row level security;
alter table rpg9.reputacao_relacoes enable row level security;
alter table rpg9.reputacao_regras enable row level security;
alter table rpg9.reputacao_historico enable row level security;
revoke all on rpg9.reputacao_entidades,rpg9.reputacao_relacoes,rpg9.reputacao_regras,rpg9.reputacao_historico from public,anon,authenticated;

create function rpg9.reputacao_valor(s uuid,e uuid,f uuid) returns int language sql stable set search_path='' as $$
 select coalesce((select r.valor from rpg9.reputacao_relacoes r where r.sala_id=s and r.entidade_id=e and (r.ficha_id=f or r.ficha_id is null)
 order by (r.ficha_id is not null) desc limit 1), (select inicial from rpg9.reputacao_entidades where sala_id=s and id=e))
$$;
create function rpg9.reputacao_categoria(e rpg9.reputacao_entidades,v int) returns jsonb language sql immutable set search_path='' as $$
 select c from jsonb_array_elements(e.categorias) c where v between (c->>'min')::int and (c->>'max')::int limit 1
$$;
-- Todos os critérios ativos de acesso devem ser satisfeitos. Sem critério, comportamento legado.
create function rpg9.reputacao_permite(s uuid,t text,a uuid,o uuid,f uuid) returns boolean language sql stable set search_path='' as $$
 select not exists(select from rpg9.reputacao_regras r where r.sala_id=s and r.tipo=t and r.alvo_id=a and r.ativa
 and (r.opcao_id is null or r.opcao_id=o)
 and not coalesce(rpg9.reputacao_valor(s,r.entidade_id,f) between coalesce(r.minimo,-1000000) and coalesce(r.maximo,1000000),false))
$$;
create function rpg9.reputacao_permite_conta(s uuid,t text,a uuid,o uuid,cena boolean default false) returns boolean language sql stable set search_path='' as $$
 select not exists(select from rpg9.reputacao_regras r where r.sala_id=s and r.tipo=t and r.alvo_id=a and r.ativa and (r.opcao_id is null or r.opcao_id=o))
 or exists(select from rpg9.fichas f where f.sala_id=s and f.dono_id=auth.uid() and f.tipo='jogador' and f.formacao_confirmada
 and (not cena or rpg9.ficha_na_cena(s,f.id)) and rpg9.reputacao_permite(s,t,a,o,f.id))
$$;
create function rpg9.reputacao_mudar(s uuid,rid uuid,regra uuid,ft text,fonte uuid,delta int,absoluto boolean,motivo text)
returns boolean language plpgsql set search_path='' as $$
declare r rpg9.reputacao_relacoes; e rpg9.reputacao_entidades; novo int;
begin
 select * into strict r from rpg9.reputacao_relacoes where sala_id=s and id=rid for update;
 select * into strict e from rpg9.reputacao_entidades where sala_id=s and id=r.entidade_id;
 novo:=least(e.maximo,greatest(e.minimo,case when absoluto then delta else r.valor+delta end));
 insert into rpg9.reputacao_historico(sala_id,id,relacao_id,regra_id,fonte_tipo,fonte_id,anterior,atual,motivo,autor)
 values(s,gen_random_uuid(),rid,regra,ft,fonte,r.valor,novo,motivo,auth.uid()) on conflict do nothing;
 if not found then return false; end if;
 update rpg9.reputacao_relacoes set valor=novo,revisao=revisao+1 where sala_id=s and id=rid;
 return true;
end $$;
-- Evento confirmado pelo motor; nunca exposto como RPC. Um crédito por fonte/regra/relação.
create function rpg9.reputacao_evento(s uuid,t text,a uuid,o uuid,passou boolean,f uuid) returns void language plpgsql set search_path='' as $$
declare g rpg9.reputacao_regras; rid uuid; mudou boolean:=false; e rpg9.reputacao_entidades; sujeito uuid;
begin
 for g in select * from rpg9.reputacao_regras where sala_id=s and tipo='evento_'||t and alvo_id=a and ativa
 and sucesso=passou and (opcao_id is null or opcao_id=o) order by prioridade desc,id loop
   sujeito:=case when g.coletivo then null else coalesce(g.destinatario_id,f) end;
   if not g.coletivo and not exists(select from rpg9.fichas where sala_id=s and id=sujeito and tipo='jogador' and formacao_confirmada) then continue; end if;
   select * into strict e from rpg9.reputacao_entidades where sala_id=s and id=g.entidade_id;
   insert into rpg9.reputacao_relacoes(sala_id,id,entidade_id,ficha_id,valor,visibilidade)
    values(s,gen_random_uuid(),e.id,sujeito,rpg9.reputacao_valor(s,e.id,sujeito),'oculta') on conflict(sala_id,entidade_id,ficha_id) do nothing;
   select id into strict rid from rpg9.reputacao_relacoes where sala_id=s and entidade_id=e.id and ficha_id is not distinct from sujeito;
   mudou:=rpg9.reputacao_mudar(s,rid,g.id,t,a,g.delta,false,'Desfecho confirmado') or mudou;
 end loop;
 if mudou then perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s::text,true); perform rpg9.sinalizar_diario(s); end if;
end $$;

create function rpg9.reputacao_operar(s uuid,acao text,d jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare sala public.salas:=rpg9.acesso(s,true); idp uuid:=(d->>'id')::uuid; rev int:=coalesce((d->>'revisao')::int,0);
 e rpg9.reputacao_entidades; r rpg9.reputacao_relacoes; g rpg9.reputacao_regras; cat jsonb; ant jsonb;
 tipo text:=d->>'tipo'; alvo uuid:=(d->>'alvo_id')::uuid; op uuid:=(d->>'opcao_id')::uuid; ficha uuid:=(d->>'ficha_id')::uuid;
 nom text; mn int; mx int; ini int; v int; motivo text; h rpg9.reputacao_historico; ev uuid;
begin
 if sala.modo<>'rpg9' or sala.mestre_id<>auth.uid() then raise insufficient_privilege using message='Somente o mestre RPG 9.'; end if;
 if idp is null then raise exception 'Identificador obrigatório.'; end if;
 if acao='entidade' then
  mn:=(d->>'minimo')::int; mx:=(d->>'maximo')::int; ini:=(d->>'inicial')::int;
  if mn is null or mx is null or ini is null or mn>=mx or ini not between mn and mx or mn< -1000000 or mx>1000000 then raise exception 'Escala inválida.'; end if;
  nom:=btrim(d->>'nome');
  if tipo='npc' then select nome into nom from rpg9.fichas where sala_id=s and id=alvo and rpg9.fichas.tipo='npc';
  elsif tipo='localidade' then select nome into nom from rpg9.localidades where sala_id=s and id=alvo;
  elsif tipo<>'faccao' or alvo is not null then raise exception 'Tipo de entidade inválido.'; end if;
  if nom is null or length(nom) not between 1 and 100 then raise exception 'Entidade indisponível.'; end if;
  if jsonb_typeof(d->'categorias') is distinct from 'array' or jsonb_array_length(d->'categorias')>30 then raise exception 'Categorias inválidas.'; end if;
  for cat in select value from jsonb_array_elements(d->'categorias') loop
   if coalesce(length(btrim(cat->>'nome')),0) not between 1 and 80 or coalesce((cat->>'min')::int between mn and mx,false)=false
    or coalesce((cat->>'max')::int between (cat->>'min')::int and mx,false)=false
    or coalesce(cat->>'disposicao','') not in ('hostil','cautelosa','neutra','receptiva','aliada') then raise exception 'Categoria inválida.'; end if;
  end loop;
  if exists(select from jsonb_array_elements(d->'categorias') with ordinality a(x,i),jsonb_array_elements(d->'categorias') with ordinality b(y,j)
    where i<j and (x->>'min')::int <= (y->>'max')::int and (y->>'min')::int <= (x->>'max')::int) then raise exception 'Categorias sobrepostas.'; end if;
  if exists(select from rpg9.reputacao_relacoes where sala_id=s and entidade_id=idp and valor not between mn and mx) then raise exception 'Corrija os valores antes de estreitar a escala.'; end if;
  insert into rpg9.reputacao_entidades as x(sala_id,id,tipo,alvo_id,nome,minimo,maximo,inicial,categorias,visivel)
  values(s,idp,tipo,alvo,nom,mn,mx,ini,d->'categorias',coalesce((d->>'visivel')::boolean,false))
  on conflict(sala_id,id) do update set nome=excluded.nome,minimo=excluded.minimo,maximo=excluded.maximo,inicial=excluded.inicial,categorias=excluded.categorias,visivel=excluded.visivel,revisao=x.revisao+1
   where x.revisao=rev and x.tipo=excluded.tipo and x.alvo_id is not distinct from excluded.alvo_id;
  if not found then raise exception 'Entidade alterada; atualize.'; end if;
 elsif acao='relacao' then
  select * into e from rpg9.reputacao_entidades where sala_id=s and id=(d->>'entidade_id')::uuid;
  if not found or (ficha is not null and not exists(select from rpg9.fichas where sala_id=s and id=ficha and rpg9.fichas.tipo='jogador' and formacao_confirmada)) then raise exception 'Entidade ou ficha indisponível.'; end if;
  insert into rpg9.reputacao_relacoes as x(sala_id,id,entidade_id,ficha_id,valor,visibilidade)
   values(s,idp,e.id,ficha,rpg9.reputacao_valor(s,e.id,ficha),d->>'visibilidade')
  on conflict(sala_id,id) do update set visibilidade=excluded.visibilidade,revisao=x.revisao+1
   where x.revisao=rev and x.entidade_id=excluded.entidade_id and x.ficha_id is not distinct from excluded.ficha_id;
  if not found then raise exception 'Relação alterada; atualize.'; end if;
 elsif acao='ajuste' then
  ev:=(d->>'evento_id')::uuid; v:=(d->>'valor')::int; motivo:=btrim(d->>'motivo');
  if ev is null or v is null or abs(v::bigint)>2000000 or coalesce(length(motivo),0) not between 1 and 500 or d->>'modo' not in ('delta','fixar') then raise exception 'Informe valor, modo e motivo.'; end if;
  select * into r from rpg9.reputacao_relacoes where sala_id=s and id=idp;
  if not found then raise exception 'Relação indisponível.'; end if;
  select * into h from rpg9.reputacao_historico where sala_id=s and relacao_id=idp and fonte_tipo='manual' and fonte_id=ev;
  if found then
   if h.pedido is distinct from d then raise exception 'Identificador já utilizado com outros dados.'; end if;
   return jsonb_build_object('id',idp,'duplicado',true);
  end if;
  if r.revisao<>rev then raise exception 'Relação alterada; atualize.'; end if;
  perform rpg9.reputacao_mudar(s,idp,null,'manual',ev,v,d->>'modo'='fixar',motivo);
  update rpg9.reputacao_historico set pedido=d where sala_id=s and relacao_id=idp and fonte_tipo='manual' and fonte_id=ev;
 elsif acao='regra' then
  select * into e from rpg9.reputacao_entidades where sala_id=s and id=(d->>'entidade_id')::uuid;
  if not found then raise exception 'Entidade indisponível.'; end if;
  if tipo in ('dialogo','evento_dialogo') then
    if not exists(select from rpg9.dialogos a join rpg9.cenas c on c.id=a.cena_id where c.sala_id=s and a.id=alvo
      and (op is null or exists(select from jsonb_array_elements(a.opcoes) k where k->>'id'=op::text))) then raise exception 'Diálogo/opção indisponível.'; end if;
  elsif tipo in ('missao','evento_missao') then
    if op is not null or not exists(select from rpg9.diario where sala_id=s and id=alvo and meta is not null) then raise exception 'Missão indisponível.'; end if;
  elsif tipo='preco' then
    if op is not null or not exists(select from rpg9.comercio_mercadores where sala_id=s and id=alvo) then raise exception 'Mercador indisponível.'; end if;
  elsif tipo='evento_objeto' then
    if op is not null or not exists(select from rpg9.objetos_cena where sala_id=s and id=alvo) then raise exception 'Objeto indisponível.'; end if;
  else raise exception 'Tipo de regra inválido.'; end if;
  ficha:=(d->>'destinatario_id')::uuid;
  if ficha is not null and (tipo not like 'evento_%' or coalesce((d->>'coletivo')::boolean,false) or not exists(select from rpg9.fichas where sala_id=s and id=ficha and rpg9.fichas.tipo='jogador' and formacao_confirmada)) then raise exception 'Destinatário inválido.'; end if;
  mn:=(d->>'minimo')::int; mx:=(d->>'maximo')::int;
  if (mn is not null and mn not between e.minimo and e.maximo) or (mx is not null and mx not between e.minimo and e.maximo) or (mn>mx) then raise exception 'Limites fora da escala.'; end if;
  insert into rpg9.reputacao_regras as x(sala_id,id,entidade_id,tipo,alvo_id,opcao_id,minimo,maximo,compra_pct,venda_pct,prioridade,delta,destinatario_id,coletivo,sucesso,ativa)
   values(s,idp,e.id,tipo,alvo,op,mn,mx,coalesce((d->>'compra_pct')::int,100),coalesce((d->>'venda_pct')::int,100),coalesce((d->>'prioridade')::int,0),
    (d->>'delta')::int,ficha,coalesce((d->>'coletivo')::boolean,false),coalesce((d->>'sucesso')::boolean,true),coalesce((d->>'ativa')::boolean,true))
  on conflict(sala_id,id) do update set entidade_id=excluded.entidade_id,tipo=excluded.tipo,alvo_id=excluded.alvo_id,opcao_id=excluded.opcao_id,minimo=excluded.minimo,maximo=excluded.maximo,
    compra_pct=excluded.compra_pct,venda_pct=excluded.venda_pct,prioridade=excluded.prioridade,delta=excluded.delta,destinatario_id=excluded.destinatario_id,coletivo=excluded.coletivo,sucesso=excluded.sucesso,ativa=excluded.ativa,revisao=x.revisao+1
    where x.revisao=rev;
  if not found then raise exception 'Regra alterada; atualize.'; end if;
 else raise exception 'Ação inválida.'; end if;
 perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s::text,true);
 perform rpg9.sinalizar_diario(s);
 return jsonb_build_object('id',idp);
end $$;

create function rpg9.reputacao_consultar(s uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare sala public.salas:=rpg9.acesso(s); mestre boolean:=sala.mestre_id=auth.uid();
begin
 if sala.modo<>'rpg9' then raise exception 'Selecione uma mesa RPG 9.'; end if;
 return jsonb_build_object(
 'entidades',case when mestre then coalesce((select jsonb_agg(to_jsonb(e)-'sala_id' order by nome) from rpg9.reputacao_entidades e where sala_id=s),'[]') else '[]' end,
 'relacoes',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'entidade_id',e.id,'nome',e.nome,'tipo',e.tipo,'ficha_id',r.ficha_id,'ficha',f.nome,
  'valor',case when mestre or r.visibilidade='valor' then r.valor end,'categoria',case when mestre or r.visibilidade<>'oculta' then rpg9.reputacao_categoria(e,r.valor)->>'nome' end,
  'disposicao',case when mestre or r.visibilidade<>'oculta' then rpg9.reputacao_categoria(e,r.valor)->>'disposicao' end,
  'visibilidade',r.visibilidade,'revisao',case when mestre then r.revisao end,
  'historico',case when mestre or r.visibilidade='valor' then coalesce((select jsonb_agg(case when mestre then to_jsonb(h)-array['sala_id','autor'] else jsonb_build_object('anterior',h.anterior,'atual',h.atual,'criado_em',h.criado_em) end order by h.criado_em desc,h.id)
     from (select * from rpg9.reputacao_historico where sala_id=s and relacao_id=r.id order by criado_em desc,id limit 100) h),'[]') else '[]' end)
  order by e.nome,f.nome nulls first)
  from rpg9.reputacao_relacoes r join rpg9.reputacao_entidades e on e.sala_id=r.sala_id and e.id=r.entidade_id
  left join rpg9.fichas f on f.sala_id=r.sala_id and f.id=r.ficha_id
  where r.sala_id=s and (mestre or (e.visivel and r.visibilidade<>'oculta' and (r.ficha_id is null or f.dono_id=auth.uid())
   and (e.tipo<>'localidade' or exists(select from rpg9.localidades l where l.sala_id=s and l.id=e.alvo_id and l.visivel))))),'[]'),
 'regras',case when mestre then coalesce((select jsonb_agg(to_jsonb(r)-'sala_id' order by tipo,prioridade desc,id) from rpg9.reputacao_regras r where sala_id=s),'[]') else '[]' end,
 'fichas',case when mestre then coalesce((select jsonb_agg(jsonb_build_object('id',id,'nome',nome) order by nome) from rpg9.fichas where sala_id=s and tipo='jogador' and formacao_confirmada),'[]') else '[]' end,
 'npcs',case when mestre then coalesce((select jsonb_agg(jsonb_build_object('id',id,'nome',nome) order by nome) from rpg9.fichas where sala_id=s and tipo='npc'),'[]') else '[]' end,
 'localidades',case when mestre then coalesce((select jsonb_agg(jsonb_build_object('id',id,'nome',nome) order by nome) from rpg9.localidades where sala_id=s),'[]') else '[]' end,
 'mercadores',case when mestre then coalesce((select jsonb_agg(jsonb_build_object('id',id,'nome',nome) order by nome) from rpg9.comercio_mercadores where sala_id=s),'[]') else '[]' end,
 'missoes',case when mestre then coalesce((select jsonb_agg(jsonb_build_object('id',id,'nome',titulo) order by titulo) from rpg9.diario where sala_id=s and meta is not null),'[]') else '[]' end,
 'dialogos',case when mestre then coalesce((select jsonb_agg(jsonb_build_object('id',d.id,'nome',d.interlocutor||' · '||left(d.enunciado,100),'opcoes',(select jsonb_agg(jsonb_build_object('id',o->>'id','nome',o->>'nome')) from jsonb_array_elements(d.opcoes) o)) order by d.criado_em) from rpg9.dialogos d join rpg9.cenas c on c.id=d.cena_id where c.sala_id=s),'[]') else '[]' end,
 'objetos',case when mestre then coalesce((select jsonb_agg(jsonb_build_object('id',id,'nome',nome) order by nome) from rpg9.objetos_cena where sala_id=s),'[]') else '[]' end);
end $$;

create function public.rpg9_reputacao(p_sala uuid) returns jsonb language sql stable security invoker set search_path='' as $$select rpg9.reputacao_consultar(p_sala)$$;
create function public.rpg9_alterar_reputacao(p_sala uuid,p_acao text,p_dados jsonb) returns jsonb language sql security invoker set search_path='' as $$select rpg9.reputacao_operar(p_sala,p_acao,p_dados)$$;
revoke all on function rpg9.reputacao_valor(uuid,uuid,uuid),rpg9.reputacao_categoria(rpg9.reputacao_entidades,int),
 rpg9.reputacao_permite(uuid,text,uuid,uuid,uuid),rpg9.reputacao_permite_conta(uuid,text,uuid,uuid,boolean),
 rpg9.reputacao_mudar(uuid,uuid,uuid,text,uuid,int,boolean,text),rpg9.reputacao_evento(uuid,text,uuid,uuid,boolean,uuid),
 rpg9.reputacao_operar(uuid,text,jsonb),rpg9.reputacao_consultar(uuid),public.rpg9_reputacao(uuid),public.rpg9_alterar_reputacao(uuid,text,jsonb)
 from public,anon,authenticated;
grant execute on function rpg9.reputacao_operar(uuid,text,jsonb),rpg9.reputacao_consultar(uuid),public.rpg9_reputacao(uuid),public.rpg9_alterar_reputacao(uuid,text,jsonb) to authenticated;

-- Compatibilidade com o motor; maior prioridade vence, desempate estável por UUID.
create or replace function rpg9.comercio_preco(e rpg9.comercio_estoques,f rpg9.fichas,tipo text) returns integer
language sql stable set search_path='' as $$
 select least(1000000000,round((case when tipo='compra' then e.compra when tipo='venda' then e.venda end)::numeric*
 coalesce((select case when $3='compra' then r.compra_pct else r.venda_pct end from rpg9.reputacao_regras r
   where r.sala_id=e.sala_id and r.tipo='preco' and r.alvo_id=e.mercador_id and r.ativa
   and rpg9.reputacao_valor(e.sala_id,r.entidade_id,f.id) between coalesce(r.minimo,-1000000) and coalesce(r.maximo,1000000)
   order by r.prioridade desc,r.id limit 1),100)/100))::int
 where case when tipo='compra' then e.compra when tipo='venda' then e.venda end is not null
$$;
-- Validação no ponto onde a escolha é gravada; o mestre pode arbitrar exceções.
create function rpg9.reputacao_conferir_dialogo() returns trigger language plpgsql set search_path='' as $$
declare s uuid;
begin
 if old.estado='aberto' and new.decisao is distinct from old.decisao and new.decisao is not null then
  select sala_id into strict s from rpg9.cenas where id=new.cena_id;
  if not exists(select from public.salas where id=s and mestre_id=auth.uid()) and
   not rpg9.reputacao_permite(s,'dialogo',new.id,(new.decisao->>'id')::uuid,new.ficha_id) then raise exception 'Opção indisponível.'; end if;
 end if;
 return new;
end $$;
create trigger reputacao_conferir_dialogo before update of decisao on rpg9.dialogos for each row execute function rpg9.reputacao_conferir_dialogo();
revoke all on function rpg9.reputacao_conferir_dialogo() from public,anon,authenticated;

CREATE OR REPLACE FUNCTION rpg9.projetar_dialogos(s salas, cena uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
    select coalesce(jsonb_agg(
        jsonb_build_object('id',d.id,'interlocutor',d.interlocutor,'enunciado',d.enunciado,
            'estado',d.estado,'revisao',d.revisao,
            'resultado',case when priv.mestre then d.resultado else d.resultado - 'reservado' end,
            'proposta',case when priv.mestre or d.autor_proposta=auth.uid() then d.proposta end,
            'personagem',case when priv.mestre or d.autor_proposta=auth.uid() then f.nome end,
            'opcoes',case when priv.mestre then d.opcoes else coalesce((
                select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                    'id',o->'id','nome',o->'nome','pa',o->'pa','requisito',o->'requisito',
                    'item',carta.nome,'atributo',o->'atributo',
                    'nd',case when not (o->>'nd_reservada')::boolean then o->'nd' end
                )) order by pos)
                from jsonb_array_elements(d.opcoes) with ordinality a(o,pos)
                left join rpg9.cartas carta on carta.sala_id=s.id and carta.id=(o->>'carta_id')::uuid
                where (o->>'visivel')::boolean and rpg9.reputacao_permite_conta(s.id,'dialogo',d.id,(o->>'id')::uuid,true)
            ),'[]'::jsonb) end,
            'teste',case when d.estado='teste' and (priv.mestre or f.dono_id=auth.uid()) then
                jsonb_build_object('id',t.id,'ficha',f.nome,'atributo',t.regra->>'atributo',
                    'faces',t.faces_dado,'nd',case when priv.mestre or not (t.regra?'nd_dialogo_reservada') then t.nd end,
                    'pode_rolar',case when f.tipo='npc' then priv.mestre else f.dono_id=auth.uid() end)
            end
        ) || case when priv.mestre then jsonb_build_object('npc_id',d.npc_id) else '{}'::jsonb end
        order by d.criado_em,d.id), '[]'::jsonb)
    from rpg9.dialogos d join rpg9.cenas c on c.id=d.cena_id and c.sala_id=s.id
    left join rpg9.fichas f on f.id=d.ficha_id
    left join rpg9.testes_direcionados t on t.id=d.teste_id
    cross join lateral (select s.mestre_id=auth.uid() mestre) priv
    where d.cena_id=cena and (priv.mestre or (d.estado not in ('rascunho','arquivado') and rpg9.participa_cena(s.id,auth.uid())))
$function$;

CREATE OR REPLACE FUNCTION rpg9.projetar_diario(sala uuid, mestre boolean, entrada uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
    select coalesce(jsonb_agg(
        jsonb_build_object('id',d.id,'tipo',d.tipo,'titulo',d.titulo,'descricao',d.descricao,
            'meta',d.meta,'progresso',d.progresso,'concluido_em',d.concluido_em,'entregue_em',d.entregue_em,
            'historico',coalesce((select jsonb_agg(jsonb_build_object('progresso',h.progresso,
                'conclusao',h.conclusao,'registrado_em',h.registrado_em) order by h.registrado_em,h.id)
                from rpg9.diario_historico h where h.sala_id=d.sala_id and h.entrada_id=d.id),'[]'),
            'recompensas',coalesce((select jsonb_agg(jsonb_build_object('nome',c.nome,'quantidade',i.item->'quantidade')
                order by i.ordem)
                from jsonb_array_elements(d.itens) with ordinality i(item,ordem)
                join rpg9.cartas c on c.sala_id=d.sala_id and c.id=(i.item->>'carta_id')::uuid
                where mestre or (d.entregue_em is not null and (c.publica or auth.uid()=any(c.disponivel_para)))),'[]'))
        || case when mestre then to_jsonb(d)-'sala_id' else '{}'::jsonb end
        order by d.criado_em,d.id),'[]')
    from rpg9.diario d where d.sala_id=sala and (entrada is null or d.id=entrada) and (mestre or (d.visivel and rpg9.reputacao_permite_conta(sala,'missao',d.id,null)))
$function$;

CREATE OR REPLACE FUNCTION rpg9.desfecho_diario(sala uuid, tipo_fonte text, fonte uuid, opcao uuid, sucesso boolean, ficha uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    entrada uuid;
    d rpg9.diario;
    mudou boolean:=false;
begin
    perform rpg9.reputacao_evento(sala,tipo_fonte,fonte,opcao,sucesso,ficha);
    for entrada in select id from rpg9.diario
        where sala_id=sala and fonte_tipo=tipo_fonte and fonte_id=fonte and desfecho=sucesso
            and (opcao_id is null or opcao_id=opcao) and concluido_em is null and rpg9.reputacao_permite(sala,'missao',id,null,ficha)
        order by id
    loop
        select * into strict d from rpg9.diario where sala_id=sala and id=entrada;
        if rpg9.registrar_progresso_diario(d,fonte,least(d.meta,d.progresso+coalesce(d.avanco,d.meta)),ficha) then
            mudou:=mudou or d.visivel;
        end if;
    end loop;
    if mudou then perform rpg9.sinalizar_diario(sala); end if;
end $function$;

CREATE OR REPLACE FUNCTION rpg9.registrar_progresso_diario(d rpg9.diario, marco uuid, valor integer, ficha uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
    if d.meta is null or d.concluido_em is not null or valor=d.progresso then return false; end if;
    insert into rpg9.diario_historico(sala_id,entrada_id,id,progresso,conclusao)
    values(d.sala_id,d.id,marco,valor,valor=d.meta) on conflict do nothing;
    if not found then return false; end if;

    update rpg9.diario set progresso=valor,revisao=revisao+1,
        concluido_em=case when valor=meta then clock_timestamp() end,
        destino_id=case when valor=meta and itens<>'[]' then coalesce(destino_id,ficha) else destino_id end
    where sala_id=d.sala_id and id=d.id returning * into d;
    if d.concluido_em is not null then perform rpg9.reputacao_evento(d.sala_id,'missao',d.id,null,true,coalesce(ficha,d.destino_id)); end if;
    perform rpg9.publicar_conclusoes_diario(d);
    return true;
end $function$;

CREATE OR REPLACE FUNCTION rpg9.comercio_consultar(s uuid, ficha uuid DEFAULT NULL::uuid, completo boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare sala public.salas:=rpg9.acesso(s); mestre boolean:=sala.mestre_id=auth.uid(); comprador rpg9.fichas;
begin
 if sala.modo<>'rpg9' then raise exception 'Selecione uma mesa RPG 9.'; end if;
 if ficha is not null and not exists(select from rpg9.fichas f where f.sala_id=s and f.id=ficha and f.tipo='jogador'
     and f.formacao_confirmada and (mestre or f.dono_id=auth.uid())) then raise exception 'Ficha formada indisponível.'; end if;
 select * into comprador from rpg9.fichas f where f.sala_id=s and f.tipo='jogador' and f.formacao_confirmada and (mestre or f.dono_id=auth.uid()) and (f.id=ficha or (ficha is null and not mestre)) order by f.id limit 1;
 return jsonb_build_object(
 'moedas',coalesce((select jsonb_agg(to_jsonb(m)-'sala_id' order by m.nome) from rpg9.comercio_moedas m
    where m.sala_id=s and (mestre or m.ativa)),'[]'),
 'fichas',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome,'nivel',f.nivel,'saldos',rpg9.comercio_resumo(s,f.id),
    'vendaveis',coalesce((select jsonb_agg(v.carta_id) from rpg9.vinculos v join rpg9.cartas c on c.sala_id=s and c.id=v.carta_id
       where v.sala_id=s and v.ficha_id=f.id and rpg9.comercio_vendavel(f,c,v)),'[]')) order by f.nome)
   from rpg9.fichas f where f.sala_id=s and f.tipo='jogador' and f.formacao_confirmada and (mestre or f.dono_id=auth.uid())),'[]'),
 'mercadores',coalesce((select jsonb_agg((to_jsonb(m)-'sala_id')||jsonb_build_object('produtos',coalesce((
   select jsonb_agg(rpg9.projetar_item(s,c.id,(to_jsonb(e)-'sala_id')||jsonb_build_object('nome',c.nome,'tipo',c.tipo,'texto',c.texto,
     'nivel',rpg9.nivel_carta(c.uso),'moeda',mo.nome,'moeda_ativa',mo.ativa) || case when comprador.id is null then '{}'::jsonb else jsonb_build_object('compra_efetiva',rpg9.comercio_preco(e,comprador,'compra'),'venda_efetiva',rpg9.comercio_preco(e,comprador,'venda')) || case when mestre then '{}'::jsonb else jsonb_build_object('compra',rpg9.comercio_preco(e,comprador,'compra'),'venda',rpg9.comercio_preco(e,comprador,'venda')) end end,mestre,ficha) order by c.nome)
   from rpg9.comercio_estoques e join rpg9.cartas c on c.sala_id=s and c.id=e.carta_id and not c.basica and c.estrutural is null
   join rpg9.comercio_moedas mo on mo.sala_id=s and mo.id=e.moeda_id
   where e.sala_id=s and e.mercador_id=m.id and (mestre or (e.ativo and mo.ativa))),'[]')) order by m.nome)
   from rpg9.comercio_mercadores m where m.sala_id=s and (mestre or m.visivel)),'[]'),
 'catalogo',case when mestre then coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'nome',c.nome) order by c.nome)
   from rpg9.cartas c where c.sala_id=s and not c.basica and c.estrutural is null),'[]') else '[]'::jsonb end,
 'historico',coalesce((select jsonb_agg(to_jsonb(t)-array['sala_id','autor','decidido_por','pedido'] order by (t.estado='pendente') desc,t.criada_em desc,t.id)
   from (select t.* from rpg9.comercio_transacoes t where t.sala_id=s and (ficha is null or ficha=t.ficha_id)
     and (mestre or exists(select from rpg9.fichas f where f.sala_id=s and f.id=t.ficha_id and f.dono_id=auth.uid()))
     order by (t.estado='pendente') desc,t.criada_em desc,t.id limit case when completo then null else 100 end) t),'[]'));
end $function$;

CREATE OR REPLACE FUNCTION rpg9.comercio_operar(s uuid, acao text, d jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare sala public.salas:=rpg9.acesso(s,true); mestre boolean:=sala.mestre_id=auth.uid();
 idp uuid:=(d->>'id')::uuid; f rpg9.fichas; c rpg9.cartas; e rpg9.comercio_estoques;
 m rpg9.comercio_mercadores; moeda rpg9.comercio_moedas; t rpg9.comercio_transacoes;
 tipo text; preco int; base int; rev int:=(d->>'revisao')::int; negociado boolean;
begin
 if sala.modo<>'rpg9' then raise exception 'Selecione uma mesa RPG 9.'; end if;
 if idp is null then raise exception 'Identificador obrigatório.'; end if;
 if acao in ('moeda','mercador','produto','ajuste','aprovar','recusar') and not mestre then
   raise insufficient_privilege using message='Ação reservada ao mestre.'; end if;
 if acao='moeda' then
   insert into rpg9.comercio_moedas as x(sala_id,id,nome,ativa) values(s,idp,btrim(d->>'nome'),(d->>'ativa')::boolean)
   on conflict(sala_id,id) do update set nome=excluded.nome,ativa=excluded.ativa,revisao=x.revisao+1 where x.revisao=rev;
   if not found then raise exception 'Recurso alterado. Atualize.'; end if;
 elsif acao='mercador' then
   insert into rpg9.comercio_mercadores as x(sala_id,id,nome,condicoes,visivel,aprovar)
    values(s,idp,btrim(d->>'nome'),coalesce(d->>'condicoes',''),(d->>'visivel')::boolean,(d->>'aprovar')::boolean)
   on conflict(sala_id,id) do update set nome=excluded.nome,condicoes=excluded.condicoes,visivel=excluded.visivel,
     aprovar=excluded.aprovar,revisao=x.revisao+1 where x.revisao=rev;
   if not found then raise exception 'Mercador alterado. Atualize.'; end if;
 elsif acao='produto' then
   select * into c from rpg9.cartas where sala_id=s and id=idp and not basica and estrutural is null;
   if not found then raise exception 'Escolha uma carta comum.'; end if;
   insert into rpg9.comercio_estoques as x(sala_id,mercador_id,carta_id,moeda_id,quantidade,compra,venda,ativo)
    values(s,(d->>'mercador_id')::uuid,idp,(d->>'moeda_id')::uuid,(d->>'quantidade')::int,
      (d->>'compra')::int,(d->>'venda')::int,(d->>'ativo')::boolean)
   on conflict(sala_id,mercador_id,carta_id) do update set moeda_id=excluded.moeda_id,quantidade=excluded.quantidade,
      compra=excluded.compra,venda=excluded.venda,ativo=excluded.ativo,revisao=x.revisao+1 where x.revisao=rev;
   if not found then raise exception 'Produto alterado. Atualize.'; end if;
 elsif acao in ('ajuste','comprar','vender','negociar') then
   select * into f from rpg9.fichas where sala_id=s and id=(d->>'ficha_id')::uuid and rpg9.fichas.tipo='jogador' and formacao_confirmada
     and (mestre or dono_id=auth.uid()) for update;
   if not found then raise exception 'Ficha formada indisponível.'; end if;
   select * into t from rpg9.comercio_transacoes where sala_id=s and id=idp;
   if found then
     if t.autor<>auth.uid() or t.pedido is distinct from jsonb_build_object('acao',acao,'dados',d) then
       raise exception 'Identificador já utilizado com outros dados.'; end if;
     return jsonb_build_object('id',t.id,'estado',t.estado);
   end if;
   if acao='ajuste' then
     tipo:='ajuste'; preco:=(d->>'delta')::int;
     if preco is null or preco=0 or abs(preco::bigint)>1000000000 or coalesce(length(btrim(d->>'motivo')),0)=0 then
       raise exception 'Informe ajuste e justificativa.'; end if;
     select * into moeda from rpg9.comercio_moedas where sala_id=s and id=(d->>'moeda_id')::uuid;
     if not found then raise exception 'Recurso de troca indisponível.'; end if;
   else
     tipo:=case acao when 'comprar' then 'compra' when 'vender' then 'venda' else d->>'tipo' end;
     if tipo is null or tipo not in ('compra','venda') then raise exception 'Modalidade inválida.'; end if;
     select * into m from rpg9.comercio_mercadores where sala_id=s and id=(d->>'mercador_id')::uuid and visivel;
     if not found then raise exception 'Mercador indisponível.'; end if;
     select * into e from rpg9.comercio_estoques where sala_id=s and mercador_id=m.id and carta_id=(d->>'carta_id')::uuid and ativo;
     if not found then raise exception 'Produto indisponível.'; end if;
     select * into moeda from rpg9.comercio_moedas where sala_id=s and id=e.moeda_id and ativa;
     if not found then raise exception 'Recurso de troca indisponível.'; end if;
     select * into c from rpg9.cartas where sala_id=s and id=e.carta_id and not basica and estrutural is null;
     if not found then raise exception 'Carta indisponível.'; end if;
     base:=rpg9.comercio_preco(e,f,tipo);
     if base is null then raise exception 'Modalidade indisponível.'; end if;
     if rev is distinct from e.revisao or (d->>'revisao_mercador')::int is distinct from m.revisao then raise exception 'Oferta alterada. Atualize.'; end if;
     if (d?'preco_cotado' or exists(select from rpg9.reputacao_regras rr where rr.sala_id=s and rr.tipo='preco' and rr.alvo_id=m.id and rr.ativa)) and (d->>'preco_cotado')::int is distinct from base then raise exception 'Preço alterado. Atualize a oferta.'; end if;
     preco:=case when acao='negociar' then (d->>'preco')::int else base end;
     if preco is null or preco not between 0 and 1000000000 then raise exception 'Preço inválido.'; end if;
     if tipo='compra' and e.quantidade=0 then raise exception 'Estoque esgotado.'; end if;
     if tipo='venda' and not exists(select from rpg9.vinculos v where v.ficha_id=f.id and v.carta_id=c.id and rpg9.comercio_vendavel(f,c,v))
        then raise exception 'Venda indevida: carta não disponível para venda.'; end if;
     if exists(select from rpg9.bloqueios_cartas b where b.ficha_id=f.id and b.carta_id=c.id) then raise exception 'Carta bloqueada para esta ficha.'; end if;
     negociado:=acao='negociar' or m.aprovar;
   end if;
   insert into rpg9.comercio_transacoes(sala_id,id,ficha_id,moeda_id,mercador_id,carta_id,autor,ficha_nome,moeda_nome,
       mercador_nome,carta_nome,tipo,estado,preco,motivo,pedido)
    values(s,idp,f.id,moeda.id,m.id,c.id,auth.uid(),f.nome,moeda.nome,m.nome,c.nome,tipo,'pendente',preco,
      coalesce(d->>'motivo',''),jsonb_build_object('acao',acao,'dados',d));
   if not coalesce(negociado,false) then perform rpg9.comercio_finalizar(s,idp); end if;
 elsif acao in ('aprovar','recusar','cancelar') then
   select * into t from rpg9.comercio_transacoes where sala_id=s and id=idp;
   if not found or (not mestre and (t.autor<>auth.uid() or not exists(select from rpg9.fichas where sala_id=s and id=t.ficha_id and dono_id=auth.uid()))) then
      raise exception 'Negociação indisponível.'; end if;
   if t.estado<>'pendente' then
      if (acao='aprovar' and t.estado='concluida') or (acao='recusar' and t.estado='recusada') or (acao='cancelar' and t.estado='cancelada')
      then return jsonb_build_object('id',t.id,'estado',t.estado); end if;
      raise exception 'Negociação já decidida.';
   end if;
   if acao='aprovar' then perform rpg9.comercio_finalizar(s,idp);
   else update rpg9.comercio_transacoes set estado=case when acao='recusar' then 'recusada' else 'cancelada' end,
       decidido_por=auth.uid(),decidida_em=clock_timestamp() where sala_id=s and id=idp; end if;
 else raise exception 'Ação comercial inválida.'; end if;
 perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s::text,true);
 return jsonb_build_object('id',idp,'estado',(select estado from rpg9.comercio_transacoes where sala_id=s and id=idp));
end $function$;

CREATE OR REPLACE FUNCTION rpg9.comercio_finalizar(s uuid, tid uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 t rpg9.comercio_transacoes; f rpg9.fichas; c rpg9.cartas; v rpg9.vinculos;
 e rpg9.comercio_estoques; m rpg9.comercio_mercadores; moeda rpg9.comercio_moedas;
 antes int; depois bigint;
begin
 select * into strict t from rpg9.comercio_transacoes where sala_id=s and id=tid for update;
 if t.estado<>'pendente' then raise exception 'Negociação já decidida.'; end if;
 select * into f from rpg9.fichas where sala_id=s and id=t.ficha_id and tipo='jogador' and formacao_confirmada for update;
 if not found then raise exception 'Ficha formada indisponível.'; end if;
 select * into moeda from rpg9.comercio_moedas where sala_id=s and id=t.moeda_id;
 if not found or (not moeda.ativa and t.tipo<>'ajuste') then raise exception 'Recurso de troca indisponível.'; end if;
 select coalesce((select saldo from rpg9.comercio_saldos where sala_id=s and ficha_id=f.id and moeda_id=moeda.id),0) into antes;
 depois:=antes::bigint+case when t.tipo='compra' then -t.preco else t.preco end;
 if depois not between 0 and 1000000000 then raise exception 'Saldo insuficiente ou acima do limite.'; end if;
 if t.tipo<>'ajuste' then
   select * into m from rpg9.comercio_mercadores where sala_id=s and id=t.mercador_id and visivel;
   if not found then raise exception 'Mercador indisponível.'; end if;
   select * into e from rpg9.comercio_estoques where sala_id=s and mercador_id=m.id and carta_id=t.carta_id and ativo for update;
   if not found or e.moeda_id<>moeda.id then raise exception 'Produto indisponível ou recurso alterado.'; end if;
   select * into c from rpg9.cartas where sala_id=s and id=e.carta_id and not basica and estrutural is null;
   if not found or rpg9.comercio_preco(e,f,t.tipo) is null then raise exception 'Carta ou modalidade indisponível.'; end if;
   if t.pedido->>'acao'<>'negociar' and ((t.pedido->'dados')?'preco_cotado' or exists(select from rpg9.reputacao_regras where sala_id=s and tipo='preco' and alvo_id=m.id)) and t.preco is distinct from rpg9.comercio_preco(e,f,t.tipo) then raise exception 'Preço alterado; recuse e solicite nova oferta, ou negocie explicitamente.'; end if;
   if exists(select from rpg9.bloqueios_cartas where sala_id=s and ficha_id=f.id and carta_id=c.id) then
      raise exception 'Carta bloqueada para esta ficha.'; end if;
   if t.tipo='compra' then
     if e.quantidade<1 then raise exception 'Estoque esgotado.'; end if;
     -- Aquisição não equipa nem prepara; requisitos de nível continuam no motor.
     if not rpg9.receber_no_inventario(f.id,c,1) then raise exception 'A ficha não pode receber outro exemplar.'; end if;
     update rpg9.comercio_estoques set quantidade=quantidade-1,revisao=revisao+1 where sala_id=s and mercador_id=m.id and carta_id=c.id;
   else
     select * into v from rpg9.vinculos where sala_id=s and ficha_id=f.id and carta_id=c.id for update;
     if not found or not rpg9.comercio_vendavel(f,c,v) then raise exception 'Venda indevida: guarde a carta, libere vínculos e confira o estado do exemplar.'; end if;
     if e.quantidade>=9999 then raise exception 'Estoque cheio.'; end if;
     -- Última unidade permanece como vínculo esgotado, tal como transferência da Etapa 09.
     update rpg9.vinculos set quantidade=quantidade-1,descartada=(quantidade=1),
       pronta_turno=case when quantidade=1 then 0 else pronta_turno end,
       excecao_equipamento=false where ficha_id=f.id and carta_id=c.id;
     update rpg9.comercio_estoques set quantidade=quantidade+1,revisao=revisao+1 where sala_id=s and mercador_id=m.id and carta_id=c.id;
   end if;
   perform rpg9.conferir_cartas(s,f.id);
 end if;
 insert into rpg9.comercio_saldos(sala_id,ficha_id,moeda_id,saldo) values(s,f.id,moeda.id,depois)
 on conflict(sala_id,ficha_id,moeda_id) do update set saldo=excluded.saldo;
 update rpg9.fichas set revisao=revisao+1 where id=f.id;
 update rpg9.comercio_transacoes set estado='concluida',saldo_anterior=antes,saldo_atual=depois,
   decidido_por=auth.uid(),decidida_em=clock_timestamp() where sala_id=s and id=tid;
end $function$;
