-- Etapa 34. Recursos inteiros configuráveis; sem moeda padrão.
create table rpg9.comercio_moedas (
 sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
 id uuid not null, nome text not null check(length(btrim(nome)) between 1 and 80),
 ativa boolean not null default true, revisao integer not null default 1,
 primary key(sala_id,id), unique(sala_id,nome)
);
create table rpg9.comercio_mercadores (
 sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
 id uuid not null, nome text not null check(length(btrim(nome)) between 1 and 80),
 condicoes text not null default '' check(length(condicoes)<=1000),
 visivel boolean not null default false, aprovar boolean not null default false,
 revisao integer not null default 1, primary key(sala_id,id)
);
create table rpg9.comercio_estoques (
 sala_id uuid not null, mercador_id uuid not null, carta_id uuid not null, moeda_id uuid not null,
 quantidade integer not null check(quantidade between 0 and 9999),
 compra integer check(compra between 0 and 1000000000),
 venda integer check(venda between 0 and 1000000000),
 ativo boolean not null default true, revisao integer not null default 1,
 primary key(sala_id,mercador_id,carta_id),
 foreign key(sala_id,mercador_id) references rpg9.comercio_mercadores(sala_id,id) on delete cascade,
 foreign key(sala_id,moeda_id) references rpg9.comercio_moedas(sala_id,id) on delete cascade,
 foreign key(sala_id,carta_id) references rpg9.cartas(sala_id,id) on delete cascade
);
create table rpg9.comercio_saldos (
 sala_id uuid not null, ficha_id uuid not null, moeda_id uuid not null,
 saldo integer not null check(saldo between 0 and 1000000000),
 primary key(sala_id,ficha_id,moeda_id),
 foreign key(sala_id,ficha_id) references rpg9.fichas(sala_id,id) on delete cascade,
 foreign key(sala_id,moeda_id) references rpg9.comercio_moedas(sala_id,id) on delete cascade
);
-- Histórico e propostas: nomes preservados mesmo após retirada de produto/ficha.
create table rpg9.comercio_transacoes (
 sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
 id uuid not null, ficha_id uuid not null, moeda_id uuid not null,
 mercador_id uuid, carta_id uuid, autor uuid not null, decidido_por uuid,
 ficha_nome text not null, moeda_nome text not null, mercador_nome text, carta_nome text,
 tipo text not null check(tipo in ('compra','venda','ajuste')),
 estado text not null check(estado in ('pendente','concluida','recusada','cancelada')),
 preco integer not null, saldo_anterior integer, saldo_atual integer,
 motivo text not null default '' check(length(motivo)<=500),
 pedido jsonb not null, criada_em timestamptz not null default clock_timestamp(), decidida_em timestamptz,
 primary key(sala_id,id)
);
create index comercio_transacoes_ficha on rpg9.comercio_transacoes(sala_id,ficha_id,criada_em desc);
create index comercio_estoques_moeda on rpg9.comercio_estoques(sala_id,moeda_id);
create index comercio_estoques_carta on rpg9.comercio_estoques(sala_id,carta_id);
create index comercio_saldos_moeda on rpg9.comercio_saldos(sala_id,moeda_id);
alter table rpg9.comercio_moedas enable row level security;
alter table rpg9.comercio_mercadores enable row level security;
alter table rpg9.comercio_estoques enable row level security;
alter table rpg9.comercio_saldos enable row level security;
alter table rpg9.comercio_transacoes enable row level security;
revoke all on rpg9.comercio_moedas,rpg9.comercio_mercadores,rpg9.comercio_estoques,
 rpg9.comercio_saldos,rpg9.comercio_transacoes from public,anon,authenticated;

create function rpg9.comercio_resumo(s uuid,f uuid) returns jsonb
language sql stable set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'nome',m.nome,'ativa',m.ativa,'saldo',coalesce(x.saldo,0)) order by m.nome),'[]')
 from rpg9.comercio_moedas m left join rpg9.comercio_saldos x on x.sala_id=m.sala_id and x.moeda_id=m.id and x.ficha_id=f
 where m.sala_id=s and (m.ativa or x.saldo>0)
$$;

-- Ponto único de preço, pronto para critérios futuros, sem reputação/facções nesta etapa.
create function rpg9.comercio_preco(e rpg9.comercio_estoques,f rpg9.fichas,tipo text) returns integer
language sql stable set search_path='' as $$select case when tipo='compra' then e.compra when tipo='venda' then e.venda end$$;

create function rpg9.comercio_vendavel(f rpg9.fichas,c rpg9.cartas,v rpg9.vinculos) returns boolean
language sql stable set search_path='' as $$
 select coalesce(not c.basica and c.estrutural is null and v.quantidade>0 and v.no_monte and not v.descartada
   and not v.empunhada and not v.excecao_equipamento and v.pronta_turno<=f.passo
   and (v.vinculo_obrigatorio is null or v.vinculo_obrigatorio='liberado')
   and v.desgaste=0 and (not(c.uso?'estrutura') or coalesce(v.estrutura_atual,(c.uso->>'estrutura')::int)=(c.uso->>'estrutura')::int)
   and not exists(select from rpg9.trabalhos t where t.ficha_id=f.id and t.equipamento_id=c.id and t.estado='pendente')
   and not exists(select from rpg9.acoes_cartas a where a.ficha_id=f.id and a.carta_id=c.id and a.situacao='pendente')
   and not exists(select from rpg9.bloqueios_cartas b where b.ficha_id=f.id and b.carta_id=c.id),false)
$$;

-- Chamado somente após acesso(s,true), bloqueio partilhado por todas as mutações.
create function rpg9.comercio_finalizar(s uuid, tid uuid) returns void
language plpgsql set search_path='' as $$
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
end $$;

create function rpg9.comercio_operar(s uuid,acao text,d jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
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
   select * into f from rpg9.fichas where sala_id=s and id=(d->>'ficha_id')::uuid and tipo='jogador' and formacao_confirmada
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
end $$;

create function rpg9.comercio_consultar(s uuid,ficha uuid default null,completo boolean default false) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare sala public.salas:=rpg9.acesso(s); mestre boolean:=sala.mestre_id=auth.uid();
begin
 if sala.modo<>'rpg9' then raise exception 'Selecione uma mesa RPG 9.'; end if;
 if ficha is not null and not exists(select from rpg9.fichas f where f.sala_id=s and f.id=ficha and f.tipo='jogador'
     and f.formacao_confirmada and (mestre or f.dono_id=auth.uid())) then raise exception 'Ficha formada indisponível.'; end if;
 return jsonb_build_object(
 'moedas',coalesce((select jsonb_agg(to_jsonb(m)-'sala_id' order by m.nome) from rpg9.comercio_moedas m
    where m.sala_id=s and (mestre or m.ativa)),'[]'),
 'fichas',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome,'nivel',f.nivel,'saldos',rpg9.comercio_resumo(s,f.id),
    'vendaveis',coalesce((select jsonb_agg(v.carta_id) from rpg9.vinculos v join rpg9.cartas c on c.sala_id=s and c.id=v.carta_id
       where v.sala_id=s and v.ficha_id=f.id and rpg9.comercio_vendavel(f,c,v)),'[]')) order by f.nome)
   from rpg9.fichas f where f.sala_id=s and f.tipo='jogador' and f.formacao_confirmada and (mestre or f.dono_id=auth.uid())),'[]'),
 'mercadores',coalesce((select jsonb_agg((to_jsonb(m)-'sala_id')||jsonb_build_object('produtos',coalesce((
   select jsonb_agg((to_jsonb(e)-'sala_id')||jsonb_build_object('nome',c.nome,'tipo',c.tipo,'texto',c.texto,
     'nivel',rpg9.nivel_carta(c.uso),'moeda',mo.nome,'moeda_ativa',mo.ativa) order by c.nome)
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
end $$;
create function public.rpg9_comercio(p_sala uuid,p_ficha uuid default null) returns jsonb
language sql stable security invoker set search_path='' as $$select rpg9.comercio_consultar(p_sala,p_ficha)$$;
create function public.rpg9_alterar_comercio(p_sala uuid,p_acao text,p_dados jsonb) returns jsonb
language sql security invoker set search_path='' as $$select rpg9.comercio_operar(p_sala,p_acao,p_dados)$$;
revoke all on function rpg9.comercio_resumo(uuid,uuid),rpg9.comercio_preco(rpg9.comercio_estoques,rpg9.fichas,text),
 rpg9.comercio_vendavel(rpg9.fichas,rpg9.cartas,rpg9.vinculos),rpg9.comercio_finalizar(uuid,uuid),
 rpg9.comercio_operar(uuid,text,jsonb),rpg9.comercio_consultar(uuid,uuid,boolean),
 public.rpg9_comercio(uuid,uuid),public.rpg9_alterar_comercio(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function rpg9.comercio_operar(uuid,text,jsonb),rpg9.comercio_consultar(uuid,uuid,boolean),
 public.rpg9_comercio(uuid,uuid),public.rpg9_alterar_comercio(uuid,text,jsonb) to authenticated;
-- Somente fichas formadas e autorizadas recebem os saldos na projeção.
do $mig$
declare def text:=pg_get_functiondef('rpg9.estado(uuid)'::regprocedure);
 antigo text:='''xp_progressao'',case when f.tipo=''jogador''';
 novo text:='''comercio_saldos'',case when f.tipo=''jogador'' and f.formacao_confirmada and (v_mestre or f.dono_id=auth.uid()) then rpg9.comercio_resumo(p_sala,f.id) end, ''xp_progressao'',case when f.tipo=''jogador''';
begin
 if strpos(def,antigo)=0 then raise exception 'Projeção divergiu da Etapa 33.'; end if;
 execute replace(def,antigo,novo);
end $mig$;
do $mig$
declare def text:=pg_get_functiondef('public.mesa_exportar_campanha(uuid)'::regprocedure);
 antigo text:='''experiencia'',rpg9.xp_exportar(p_sala,mestre)';
 novo text:='''experiencia'',rpg9.xp_exportar(p_sala,mestre),''comercio'',rpg9.comercio_consultar(p_sala,null,true)';
begin
 if strpos(def,antigo)=0 then raise exception 'Exportação divergiu da Etapa 33.'; end if;
 execute replace(def,antigo,novo);
end $mig$;
