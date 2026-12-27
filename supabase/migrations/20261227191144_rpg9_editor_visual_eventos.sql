-- Etapa 39. Modelos versionados, execução privada e entregas independentes do caminho.
create table rpg9.fluxos (
 sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
 cena_id uuid references rpg9.cenas(id) on delete cascade, sessao_id uuid,
 id uuid not null, nome text not null check(length(trim(nome)) between 1 and 100),
 grafo jsonb not null, erro text, fonte text, ativo boolean not null default false,
 revisao int not null default 1, primary key(sala_id,id)
);
create index fluxos_fonte on rpg9.fluxos(sala_id,fonte,cena_id) where ativo;
create index fluxos_cena on rpg9.fluxos(cena_id);
create table rpg9.fluxo_execucoes (
 sala_id uuid not null, id uuid not null, modelo uuid not null, versao int not null,
 ficha uuid not null, nome text not null, grafo jsonb not null, origem text,
 faces int not null, atual text not null, situacao text not null default 'aberta',
 passos jsonb not null default '[]', retorno jsonb not null default '{}',
 revisao int not null default 1, criada timestamptz not null default clock_timestamp(),
 primary key(sala_id,id), foreign key(sala_id,modelo) references rpg9.fluxos(sala_id,id) on delete cascade,
 unique(sala_id,modelo,origem)
);
create index fluxo_ficha on rpg9.fluxo_execucoes(sala_id,ficha,criada desc);
create table rpg9.fluxo_premios (
 sala_id uuid not null, modelo uuid not null, chave text not null, execucao uuid not null,
 ficha uuid not null, carta uuid not null, quantidade int not null, primary key(sala_id,modelo,chave),
 foreign key(sala_id,execucao) references rpg9.fluxo_execucoes(sala_id,id) on delete cascade
);
create index fluxo_entregas on rpg9.fluxo_premios(sala_id,execucao);
alter table rpg9.fluxos enable row level security;
alter table rpg9.fluxo_execucoes enable row level security;
alter table rpg9.fluxo_premios enable row level security;
revoke all on rpg9.fluxos,rpg9.fluxo_execucoes,rpg9.fluxo_premios from public,anon,authenticated;

-- O editor e o validador usam o mesmo recorte de referências.
create function rpg9.fluxo_catalogo(s uuid,c uuid) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object(
 'fontes',coalesce((select jsonb_object_agg(key,value) from jsonb_each(rpg9.mundo_fontes(s))
  where key like 'missao:%' or (key like 'objeto:%' and exists(select from rpg9.objetos_cena o
   where o.sala_id=s and o.id=split_part(key,':',2)::uuid and o.cena_id is not distinct from c and o.sessao_id is not distinct from rpg9.sessao_ativa(s)))
  or (key like 'dialogo:%' and exists(select from rpg9.dialogos d where d.cena_id=c and d.id=split_part(key,':',2)::uuid))),'{}'),
 'alvos',coalesce((select jsonb_object_agg(key,value) from jsonb_each(rpg9.mundo_alvos(s))
  where case split_part(key,':',1)
   when 'saida' then split_part(key,':',3)=c::text
   when 'ambiente' then split_part(key,':',3)=c::text
   when 'dialogo' then exists(select from rpg9.dialogos d where d.cena_id=c and d.id=split_part(key,':',2)::uuid)
   else true end),'{}'),
 'segredos',coalesce((select jsonb_object_agg(id,tipo||' · '||nome||' · '||publico) from rpg9.segredos where cena_id=c),'{}'),
 'cenas',coalesce((select jsonb_object_agg(id,nome) from rpg9.cenas where sala_id=s and estado='preparada'
  and sessao_id is not distinct from rpg9.sessao_ativa(s)),'{}'),
 'cartas',coalesce((select jsonb_object_agg(id,nome) from rpg9.cartas where sala_id=s and not basica and estrutural is null),'{}'),
 'fichas',coalesce((select jsonb_object_agg(id,nome) from rpg9.fichas where sala_id=s and
   (tipo='npc' or (tipo='jogador' and formacao_confirmada)) and rpg9.ficha_na_cena(s,id)),'{}'))
$$;

create function rpg9.fluxo_validar(s uuid,c uuid,g jsonb) returns jsonb language plpgsql set search_path='' as $$
declare
 b jsonb; t text; k text; a text; inicio jsonb; ids text[]:='{}'; vistos text[]:='{}';
 catalogo jsonb:=rpg9.fluxo_catalogo(s,c); lista jsonb:=g->'blocos'; anterior int;
begin
 if g->>'formato' is distinct from '1' or jsonb_typeof(lista) is distinct from 'array'
  or jsonb_array_length(lista) not between 2 and 80 or length(g::text)>120000 then
  raise exception 'Use de 2 a 80 blocos no formato 1.'; end if;
 for b in select value from jsonb_array_elements(lista) loop
  t:=b->>'tipo'; k:=b->>'id'; a:=b->>'alvo';
  if coalesce(k,'')!~'^[a-zA-Z0-9_-]{1,48}$' or k=any(ids) or jsonb_typeof(b->'id')<>'string'
    or coalesce(t,'') not in ('inicio','item','reserva','estado','teste','escolha','mensagem','revelar','premio','recurso','condicao','remover','mundo','cena','fim')
    then raise exception 'Identificador ausente, repetido ou tipo inválido (%).',k; end if;
  ids:=array_append(ids,k);
  if t='inicio' then
   if inicio is not null then raise exception 'Use apenas um início.'; end if;
   inicio:=b;
   if b->>'fonte' is distinct from 'manual' and not coalesce((catalogo->'fontes')?(b->>'fonte'),false)
    then raise exception 'Gatilho inexistente nesta cena.'; end if;
  end if;
  if t in ('teste','mensagem','escolha','condicao','remover') and
   coalesce(length(trim(b->>'texto')),0) not between 1 and (case when t='mensagem' then 1200 else 80 end)
   then raise exception 'Revise o texto do bloco %.',k; end if;
  if t='escolha' and (coalesce(length(trim(b->>'positivo')),0) not between 1 and 80 or
   coalesce(length(trim(b->>'negativo')),0) not between 1 and 80 or b->>'positivo'=b->>'negativo')
   then raise exception 'Dê dois rótulos distintos à escolha %.',k; end if;
  if t in ('item','premio','revelar','cena') and not coalesce((catalogo->(case t when 'revelar' then 'segredos'
   when 'cena' then 'cenas' else 'cartas' end))?a,false) then raise exception 'Referência inexistente nesta cena ou campanha em %.',k; end if;
  if t='premio' then
   if coalesce(length(trim(b->>'chave')),0) not between 1 and 60 then raise exception 'Identifique a entrega em %.',k; end if;
   perform rpg9.validar_lista_recompensas(s,jsonb_build_array(jsonb_build_object('carta_id',a,'quantidade',b->'quantidade')));
  elsif t in ('estado','mundo') then
   perform rpg9.mundo_validar(s,jsonb_build_array(jsonb_build_object('alvo',a,'valor',b->>'valor')),catalogo->'alvos');
  elsif t='teste' then
   perform rpg9.validar_solucao_objeto(s,jsonb_build_object('nome',b->>'texto','atributo',b->>'atributo','nd',b->'nd'));
   if b->>'atributo' is null or not coalesce((b->>'pa')::int between 0 and 9999,false) then raise exception 'Confira atributo e PA em %.',k; end if;
  elsif t in ('reserva','recurso') then
   if coalesce(a,'') not in ('FV','FM','FE') or not coalesce((b->>'valor')::int between -9999 and 9999,false)
    or (t='recurso' and (b->>'valor')::int=0) then raise exception 'Revise reserva e valor em %.',k; end if;
  elsif t='condicao' then
   if coalesce(a,'') not in ('movimento','recuperacao','teste','usar','reagir','defender')
    or not coalesce((b->>'turnos')::int between 1 and 9999,false) then raise exception 'Revise a restrição e os turnos em %.',k; end if;
  end if;
  if (t='fim' and b?'sim') or (t not in ('item','reserva','estado','teste','escolha') and b?'nao')
   then raise exception 'Saída indevida em %.',k; end if;
 end loop;
 if inicio is null then raise exception 'Falta o início.'; end if;
 for b in select value from jsonb_array_elements(lista) where value->>'tipo'<>'fim' loop
  if not coalesce(b->>'sim'=any(ids),false) or (b->>'tipo' in ('item','reserva','estado','teste','escolha') and not coalesce(b->>'nao'=any(ids),false))
   then raise exception 'Saída sem continuidade ou destino inválido em %.',b->>'id'; end if;
 end loop;
 -- Eliminação topológica. Não enumera todos os caminhos possíveis em diamantes.
 loop
  anterior:=cardinality(vistos);
  for b in select value from jsonb_array_elements(lista) where not(value->>'id'=any(vistos)) loop
   k:=b->>'id';
   if not exists(select from jsonb_array_elements(lista) p where k in (p->>'sim',p->>'nao') and not(p->>'id'=any(vistos))) then
    if b<>inicio and not exists(select from jsonb_array_elements(lista) p where k in (p->>'sim',p->>'nao'))
     then raise exception 'Bloco desconectado: %.',k; end if;
    vistos:=array_append(vistos,k);
   end if;
  end loop;
  exit when anterior=cardinality(vistos);
 end loop;
 if cardinality(vistos)<>cardinality(ids) then raise exception 'Ciclo no fluxo. Confira %.',
  (select string_agg(id,', ') from unnest(ids) id where not(id=any(vistos))); end if;
 return inicio;
end $$;

-- Um avanço consome no máximo uma resposta. Até a próxima interação todos os
-- blocos, o cursor, o teste e o recibo de entrega integram a mesma transação.
create function rpg9.fluxo_avancar(s public.salas, x rpg9.fluxo_execucoes, comando text, resposta text)
returns void language plpgsql set search_path='' as $$
declare
 f rpg9.fichas; b jsonb; t text; a text; ramo text; registro jsonb; teste jsonb; custo int;
 dado int; mestre boolean:=s.mestre_id=auth.uid(); efeito rpg9.efeitos; destino rpg9.cenas; v jsonb;
 unico boolean:=comando='passo'; c uuid:=rpg9.cena_atual(); anterior int:=x.revisao;
begin
 if x.situacao not in ('aberta','pausada') then raise exception 'Execução encerrada.'; end if;
 if comando in ('pausar','cancelar','retomar','passo','arbitrar') and not mestre then raise exception 'Apenas o mestre.'; end if;
 if comando in ('pausar','cancelar') then
  x.situacao:=case when comando='cancelar' then 'cancelada' else 'pausada' end;
  x.passos:=x.passos||jsonb_build_object('controle',comando,'em',clock_timestamp(),'autor',auth.uid());
 else
  if x.situacao='pausada' and comando not in ('retomar','passo','arbitrar') then raise exception 'Fluxo em pausa.'; end if;
  x.situacao:='aberta';
  if comando in ('responder','arbitrar') then x.retorno:='{}'; end if;
  if comando='retomar' then x.passos:=x.passos||jsonb_build_object('controle',comando,'em',clock_timestamp(),'autor',auth.uid()); end if;
  for i in 1..81 loop
   select value into strict b from jsonb_array_elements(x.grafo->'blocos') where value->>'id'=x.atual;
   if i>80 or exists(select from jsonb_array_elements(x.passos) p where p->>'id'=x.atual) then raise exception 'Ciclo interrompido.'; end if;
   t:=b->>'tipo'; a:=b->>'alvo'; ramo:='sim';
   registro:=jsonb_build_object('id',x.atual,'tipo',t,'em',clock_timestamp(),'autor',auth.uid());
   select * into strict f from rpg9.fichas where sala_id=s.id and id=x.ficha for update;
   if not rpg9.ficha_na_cena(s.id,f.id) or not (f.tipo='npc' or (f.tipo='jogador' and f.formacao_confirmada and
    exists(select from public.participantes where sala_id=s.id and usuario_id=f.dono_id))) then raise exception 'Ficha indisponível.'; end if;
   if comando='arbitrar' then
    if coalesce(resposta,'') not in ('sim','nao') or b->>resposta is null then raise exception 'Saída não disponível.'; end if;
    ramo:=resposta;
    registro:=registro||'{"manual":true}'::jsonb;
   elsif t in ('mensagem','escolha','teste') then
    if comando<>'responder' then exit; end if;
    if t='mensagem' then
     if resposta is distinct from 'continuar' then raise exception 'Confirme a mensagem.'; end if;
    elsif t='escolha' then
     if coalesce(resposta,'') not in ('sim','nao') then raise exception 'Escolha uma resposta.'; end if;
     ramo:=resposta;
    else
     if resposta is distinct from 'rolar' then raise exception 'Confirme o teste.'; end if;
     if not mestre and (s.dado_modo='bloqueado' or (s.dado_modo='individual' and not exists(
       select from public.participantes where sala_id=s.id and usuario_id=auth.uid() and dado_autorizado))
       or coalesce(rpg9.vez_da_cena(s),auth.uid())<>auth.uid()) then raise exception 'Aguarde autorização para rolar.'; end if;
     f:=rpg9.conferir_ficha_dialogo(s,x.ficha,mestre,'{}');
     custo:=rpg9.cobrar_dialogo(f,b);
     dado:=rpg9.rolar_dx(x.faces);
     teste:=rpg9.rolar_investigacao(s.id,f,b->>'atributo',x.faces,dado);
     if (teste->>'total')::bigint<(b->>'nd')::int then ramo:='nao'; end if;
     teste:=teste||jsonb_build_object('pa',custo,'nd',(b->>'nd')::int,'sucesso',ramo='sim');
     perform rpg9.disparar_gatilhos(s.id,'natural','fluxo/'||x.id||'/'||x.atual,f.id,null,null,dado,x.faces);
     registro:=registro||jsonb_build_object('teste',teste);
     x.retorno:=jsonb_build_object('teste',teste);
    end if;
   elsif comando='responder' then raise exception 'Nenhuma resposta solicitada.';
   elsif t='item' then
    if not exists(select from rpg9.cartas where sala_id=s.id and id=a::uuid) then raise exception 'Item removido.'; end if;
    if not rpg9.requisito_segredo(s.id,f.id,a::uuid) then ramo:='nao'; end if;
   elsif t='reserva' then
    if not coalesce((f.forcas->a->>'atual')::int>=(b->>'valor')::int,false) then ramo:='nao'; end if;
   elsif t in ('estado','mundo') then
    v:=rpg9.fluxo_catalogo(s.id,c)->'alvos'->a;
    if v is null then raise exception 'Alvo do mundo indisponível.'; end if;
    if t='estado' then
     if v->>'valor' is distinct from b->>'valor' then ramo:='nao'; end if;
    else
     v:=rpg9.mundo_efeitos(s.id,gen_random_uuid(),jsonb_build_array(jsonb_build_object('alvo',a,'valor',b->>'valor')));
     registro:=registro||jsonb_build_object('alteracoes',v);
     perform rpg9.sinalizar_diario(s.id);
    end if;
   elsif t='revelar' then
    select rpg9.conceder_descoberta(c,k.id,case when k.publico='individual' then f.id end)
      into strict v from rpg9.segredos k where k.cena_id=c and k.id=a::uuid;
    registro:=registro||jsonb_build_object('descoberta',v);
   elsif t='premio' then
    insert into rpg9.fluxo_premios(sala_id,modelo,chave,execucao,ficha,carta,quantidade)
     values(s.id,x.modelo,trim(b->>'chave'),x.id,f.id,a::uuid,(b->>'quantidade')::int) on conflict do nothing;
    if found then
     perform rpg9.entregar_recompensa(s.id,'entregar_recompensa',jsonb_build_object('destino',f.id,'revisao',f.revisao,
      'itens',jsonb_build_array(jsonb_build_object('carta_id',a,'quantidade',b->'quantidade'))));
     registro:=registro||'{"entregue":true}'::jsonb;
     x.retorno:=x.retorno||'{"premio":"Recompensa entregue ao inventário."}'::jsonb;
    else
     registro:=registro||'{"entregue":false}'::jsonb;
     x.retorno:=x.retorno||'{"premio":"Recompensa já entregue."}'::jsonb;
    end if;
   elsif t='recurso' then
    perform rpg9.alterar_atuais_interno(s.id,f.id,jsonb_build_object(a,(b->>'valor')::int),false);
    registro:=registro||jsonb_build_object('antes',f.forcas->a->'atual','depois',(select forcas->a->'atual' from rpg9.fichas where id=f.id));
   elsif t='condicao' then
    perform rpg9.controlar_efeito(s.id,'efeito',jsonb_build_object('titulo',b->>'texto','duracao',(b->>'turnos')::int,
     'alvos',jsonb_build_array(f.id),'publico',false,'restricoes',case when a in ('movimento','recuperacao')
     then jsonb_build_object(a,true) else jsonb_build_object('acoes',jsonb_build_array(a)) end));
   elsif t='remover' then
    for efeito in select * from rpg9.efeitos_ativos_da_ficha(s.id,f.id) e where e.cena_id is not distinct from c
     and e.carta_id is null and e.restricoes<>'{}' and e.titulo=b->>'texto' loop
     perform rpg9.encerrar_condicao_alvo(efeito,f.id);
    end loop;
   elsif t='cena' then
    -- Abrir conserva o elenco preparado. Não desloca personagens nem fecha a cena de origem.
    select * into strict destino from rpg9.cenas where sala_id=s.id and id=a::uuid and estado='preparada'
     and sessao_id is not distinct from rpg9.sessao_ativa(s.id) for update;
    perform rpg9.gerir_cena(s.id,'editar_cena',jsonb_build_object('id',destino.id,'nome',destino.nome,
     'revisao',destino.revisao,'estado','aberta','fichas',array(select ficha_id from rpg9.elenco where cena_id=destino.id and participa)));
   elsif t='fim' then x.situacao:='concluida';
   elsif t<>'inicio' then raise exception 'Bloco desconhecido.';
   end if;
   x.passos:=x.passos||(registro||jsonb_build_object('ramo',ramo));
   exit when x.situacao='concluida';
   x.atual:=b->>ramo;
   if unico then x.situacao:='pausada'; exit; end if;
   comando:='seguir';
  end loop;
 end if;
 update rpg9.fluxo_execucoes set atual=x.atual,passos=x.passos,situacao=x.situacao,retorno=x.retorno,revisao=revisao+1
  where sala_id=s.id and id=x.id and revisao=anterior;
 if not found then raise exception 'Execução já atualizada.'; end if;
end $$;

create function rpg9.fluxo_iniciar(s public.salas,m rpg9.fluxos,f uuid,pedido uuid,origem_ text,passo boolean)
returns void language plpgsql set search_path='' as $$
declare inicio jsonb; x rpg9.fluxo_execucoes;
begin
 if exists(select from rpg9.fluxo_execucoes where sala_id=s.id and (id=pedido or (modelo=m.id and origem=origem_))) then return; end if;
 inicio:=rpg9.fluxo_validar(s.id,m.cena_id,m.grafo);
 insert into rpg9.fluxo_execucoes(sala_id,id,modelo,versao,ficha,nome,grafo,origem,faces,atual)
 values(s.id,pedido,m.id,m.revisao,f,m.nome,m.grafo,origem_,rpg9.dado_faces(s.id),inicio->>'id') returning * into x;
 perform rpg9.fluxo_avancar(s,x,case when passo then 'passo' else 'seguir' end,null);
end $$;

-- Mesmo ponto de confirmação das Etapas 21/37/38. Uma revisão da fonte é uma ocorrência.
create function rpg9.fluxo_evento(s uuid,t text,a uuid,o uuid,passou boolean,f uuid)
returns void language plpgsql set search_path='' as $$
declare chave text:=t||':'||a||':'||coalesce(o::text,'')||':'||passou::text;
 m rpg9.fluxos; sala public.salas; rev int; c uuid:=rpg9.cena_atual();
begin
 if f is null or not exists(select from rpg9.fluxos where sala_id=s and ativo and fonte=chave) then return; end if;
 select * into strict sala from public.salas where id=s for update;
 if not rpg9.ficha_na_cena(s,f) then return; end if;
 rev:=case t when 'objeto' then (select revisao from rpg9.objetos_cena where sala_id=s and id=a)
  when 'dialogo' then (select revisao from rpg9.dialogos where cena_id=c and id=a)
  when 'missao' then (select revisao from rpg9.diario where sala_id=s and id=a) end;
 if rev is null then return; end if;
 for m in select * from rpg9.fluxos where sala_id=s and ativo and fonte=chave and cena_id is not distinct from c
   and sessao_id is not distinct from rpg9.sessao_ativa(s) order by id loop
  begin
   perform rpg9.fluxo_iniciar(sala,m,f,gen_random_uuid(),chave||'/'||rev,false);
  exception when others then
   update rpg9.fluxos set ativo=false,revisao=revisao+1,erro=left(sqlerrm,300) where sala_id=s and id=m.id;
  end;
  perform rpg9.notificar_cena(s);
 end loop;
end $$;

create function rpg9.fluxo_painel(s uuid,c uuid,mestre boolean) returns jsonb language plpgsql stable set search_path='' as $$
declare base jsonb:='{}'; lista jsonb;
begin
 if mestre then
  base:=rpg9.fluxo_catalogo(s,c)||jsonb_build_object('modelos',coalesce((select jsonb_agg(to_jsonb(m)-'sala_id' order by nome,id)
   from rpg9.fluxos m where sala_id=s and cena_id is not distinct from c and sessao_id is not distinct from rpg9.sessao_ativa(s)),'[]'));
 end if;
 select jsonb_agg(case when mestre then to_jsonb(q)-'sala_id' else
   jsonb_build_object('id',q.id,'revisao',q.revisao,'situacao',q.situacao,'retorno',q.retorno,
    'pedido',case when q.situacao='aberta' then (select
     jsonb_build_object('tipo',b->>'tipo','texto',b->>'texto')||
     case b->>'tipo' when 'teste' then jsonb_build_object('faces',q.faces,'atributo',b->>'atributo','nd',(b->>'nd')::int,'pa',(b->>'pa')::int)
      when 'escolha' then jsonb_build_object('positivo',b->>'positivo','negativo',b->>'negativo') else '{}' end
     from jsonb_array_elements(q.grafo->'blocos') b where b->>'id'=q.atual and b->>'tipo' in ('escolha','teste','mensagem')) end)
   end order by q.criada desc) into lista from (
   select x.*,row_number() over(partition by x.situacao order by x.criada desc) pos
   from rpg9.fluxo_execucoes x join rpg9.fluxos m on m.sala_id=x.sala_id and m.id=x.modelo
   where x.sala_id=s and m.cena_id is not distinct from c and m.sessao_id is not distinct from rpg9.sessao_ativa(s)
    and (mestre or (x.situacao<>'cancelada' and exists(select from rpg9.fichas f where f.sala_id=s and f.id=x.ficha
     and f.dono_id=auth.uid() and f.formacao_confirmada and rpg9.ficha_na_cena(s,f.id))))
 ) q where q.situacao in ('aberta','pausada') or q.pos<=case when mestre then 20 else 3 end;
 return base||jsonb_build_object('execucoes',coalesce(lista,'[]'));
end $$;

create function rpg9.fluxo_operar(s uuid,c uuid,acao text,d jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 sala public.salas:=rpg9.acesso(s,acao is distinct from 'consultar'); mestre boolean:=sala.mestre_id=auth.uid();
 sessao uuid:=rpg9.sessao_ativa(s); anterior text:=current_setting('rpg9.cena',true);
 m rpg9.fluxos; x rpg9.fluxo_execucoes; chave uuid:=(d->>'id')::uuid; rev int:=(d->>'revisao')::int;
 inicio jsonb; saida jsonb; g jsonb:=d->'grafo'; pedido uuid;
begin
 if sala.modo is distinct from 'rpg9' or acao is null or (not mestre and acao not in ('consultar','responder')) then
  raise exception 'Ação não autorizada.'; end if;
 perform rpg9.validar_contexto(s,c,auth.uid());
 if (c is not null and not exists(select from rpg9.cenas where sala_id=s and id=c and estado='aberta' and sessao_id is not distinct from sessao))
  or (not mestre and not rpg9.participa_cena(s,auth.uid())) then raise exception 'Selecione a cena ativa do personagem.'; end if;
 if acao='validar' then
  perform rpg9.fluxo_validar(s,c,g);
 elsif acao in ('salvar','ativar','desativar','iniciar') then
  select * into m from rpg9.fluxos where sala_id=s and id=chave and cena_id is not distinct from c and sessao_id is not distinct from sessao for update;
  if rev is distinct from coalesce(m.revisao,0) or chave is null then raise exception 'Modelo alterado. Atualize os eventos.'; end if;
  if acao='salvar' then
   -- Permite rascunhos incompletos, nunca os executa.
   if jsonb_typeof(g->'blocos') is distinct from 'array' or jsonb_array_length(g->'blocos')>80 or length(g::text)>120000
    or coalesce(length(trim(d->>'nome')),0) not between 1 and 100 then raise exception 'Confira nome e tamanho do modelo.'; end if;
   if m.id is null then
    insert into rpg9.fluxos(sala_id,id,cena_id,sessao_id,nome,grafo) values(s,chave,c,sessao,trim(d->>'nome'),g);
   else
    update rpg9.fluxos set nome=trim(d->>'nome'),grafo=g,ativo=false,fonte=null,erro=null,revisao=revisao+1 where sala_id=s and id=m.id;
   end if;
  elsif m.id is null then raise exception 'Modelo não encontrado.';
  elsif acao='iniciar' then
   pedido:=(d->>'pedido')::uuid;
   if not m.ativo or pedido is null then raise exception 'Ative o modelo e confirme o pedido.'; end if;
   perform rpg9.fluxo_iniciar(sala,m,(d->>'ficha')::uuid,pedido,null,coalesce((d->>'passo')::boolean,false));
  else
   if acao='ativar' then inicio:=rpg9.fluxo_validar(s,c,m.grafo); end if;
   update rpg9.fluxos set ativo=acao='ativar',fonte=inicio->>'fonte',erro=null,revisao=revisao+1 where sala_id=s and id=m.id;
  end if;
 elsif acao in ('pausar','cancelar','retomar','responder','arbitrar','passo') then
  select e.* into x from rpg9.fluxo_execucoes e join rpg9.fluxos z on z.sala_id=s and z.id=e.modelo
   where e.sala_id=s and e.id=chave and z.cena_id is not distinct from c and z.sessao_id is not distinct from sessao
    and (mestre or exists(select from rpg9.fichas f where f.sala_id=s and f.id=e.ficha and f.dono_id=auth.uid()
       and f.formacao_confirmada and f.tipo='jogador' and rpg9.ficha_na_cena(s,f.id))) for update of e;
  if x.id is null or x.revisao is distinct from rev then raise exception 'Resposta indisponível. Atualize os eventos.'; end if;
  begin
   perform rpg9.fluxo_avancar(sala,x,acao,d->>'resposta');
  exception when others then
   if mestre then raise; end if;
   if sqlerrm in ('Sem PA suficiente para esta opção.','Aguarde autorização para rolar.','Fluxo em pausa.') then raise; end if;
   raise exception 'Não foi possível continuar. Peça ao mestre que confira o evento.';
  end;
 elsif acao<>'consultar' then raise exception 'Comando de fluxo inválido.';
 end if;
 if acao not in ('consultar','validar','ativar','desativar','salvar') then
  perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s::text,true);
  perform rpg9.notificar_cena(s);
 end if;
 saida:=case when acao='validar' then '{"valido":true}'::jsonb else rpg9.fluxo_painel(s,c,mestre) end;
 perform set_config('rpg9.cena',coalesce(anterior,''),true);
 return saida;
end $$;

create function public.rpg9_fluxos(p_sala uuid,p_cena uuid,p_acao text,p_dados jsonb)
returns jsonb language sql security invoker set search_path='' as $$
 select rpg9.fluxo_operar(p_sala,p_cena,p_acao,p_dados)
$$;
revoke all on function rpg9.fluxo_catalogo(uuid,uuid),rpg9.fluxo_validar(uuid,uuid,jsonb),
 rpg9.fluxo_avancar(public.salas,rpg9.fluxo_execucoes,text,text),rpg9.fluxo_iniciar(public.salas,rpg9.fluxos,uuid,uuid,text,boolean),
 rpg9.fluxo_evento(uuid,text,uuid,uuid,boolean,uuid),rpg9.fluxo_painel(uuid,uuid,boolean),
 rpg9.fluxo_operar(uuid,uuid,text,jsonb),public.rpg9_fluxos(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function rpg9.fluxo_operar(uuid,uuid,text,jsonb),public.rpg9_fluxos(uuid,uuid,text,jsonb) to authenticated;

do $integrar$
declare fn text; trecho text:='perform rpg9.mundo_evento(s,t,a,o,passou,f);';
begin
 fn:=pg_get_functiondef('rpg9.reputacao_evento(uuid,text,uuid,uuid,boolean,uuid)'::regprocedure);
 if strpos(fn,trecho)=0 then raise exception 'Revise o ponto de confirmação.'; end if;
 execute replace(fn,trecho,trecho||' perform rpg9.fluxo_evento(s,t,a,o,passou,f);');
 fn:=pg_get_functiondef('public.mesa_exportar_campanha(uuid)'::regprocedure);
 trecho:='jsonb_build_object(''mundo'',rpg9.mundo_consultar(p_sala),';
 if strpos(fn,trecho)=0 then raise exception 'Revise a exportação.'; end if;
 execute replace(fn,trecho,trecho||$backup$
  'eventos_visuais',case when exists(select from public.salas where id=p_sala and mestre_id=auth.uid()) then jsonb_build_object(
   'modelos',(select coalesce(jsonb_agg(m),'[]') from rpg9.fluxos m where sala_id=p_sala),
   'execucoes',(select coalesce(jsonb_agg(x),'[]') from rpg9.fluxo_execucoes x where sala_id=p_sala),
   'premios',(select coalesce(jsonb_agg(p),'[]') from rpg9.fluxo_premios p where sala_id=p_sala)) end,$backup$);
end $integrar$;
