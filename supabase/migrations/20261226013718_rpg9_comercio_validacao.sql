create or replace function rpg9.comercio_operar(s uuid,acao text,d jsonb) returns jsonb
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

