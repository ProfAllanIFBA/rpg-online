-- Etapa 35. A identidade aparente continua na carta canônica; os segredos
-- nunca entram em nomes de ações, históricos, banco compartilhado ou regras públicas.
create table rpg9.raridades_itens (
 sala_id uuid not null references rpg9.mesas on delete cascade,
 id uuid not null default gen_random_uuid(),
 nome text not null check(length(trim(nome)) between 1 and 80),
 ordem integer not null default 0 check(ordem between 0 and 9999),
 revisao integer not null default 1,
 primary key(sala_id,id), unique(sala_id,nome)
);
create table rpg9.identificacao_itens (
 sala_id uuid not null, carta_id uuid not null,
 raridade_id uuid,
 nome_real text not null check(length(trim(nome_real)) between 1 and 80),
 parcial text not null check(length(trim(parcial)) between 1 and 4000),
 completo text not null check(length(trim(completo)) between 1 and 4000),
 atributo text not null check(atributo in ('F','A','V','I','P','D','E','C','S')),
 nd_parcial integer check(nd_parcial between -99999 and 99999),
 nd_completo integer check(nd_completo between -99999 and 99999),
 ocultar_vinculo boolean not null default true,
 ocultar_passivo boolean not null default true,
 revisao integer not null default 1,
 primary key(sala_id,carta_id),
 foreign key(sala_id,carta_id) references rpg9.cartas(sala_id,id) on delete cascade,
 foreign key(sala_id,raridade_id) references rpg9.raridades_itens(sala_id,id)
);
create table rpg9.identificacao_conhecimentos (
 sala_id uuid not null, carta_id uuid not null, ficha_id uuid not null,
 nivel integer not null check(nivel in (1,2)),
 atualizado_em timestamptz not null default clock_timestamp(),
 primary key(sala_id,carta_id,ficha_id),
 foreign key(sala_id,carta_id) references rpg9.identificacao_itens(sala_id,carta_id) on delete cascade,
 foreign key(sala_id,ficha_id) references rpg9.fichas(sala_id,id) on delete cascade
);
create table rpg9.identificacao_tentativas (
 sala_id uuid not null, id uuid not null, carta_id uuid not null, ficha_id uuid not null,
 nivel integer not null check(nivel in (1,2)), revisao integer not null,
 resultado jsonb not null, reaberta boolean not null default false, criada_em timestamptz not null default clock_timestamp(),
 primary key(sala_id,id),
 foreign key(sala_id,carta_id) references rpg9.identificacao_itens(sala_id,carta_id) on delete cascade,
 foreign key(sala_id,ficha_id) references rpg9.fichas(sala_id,id) on delete cascade
);
create index identificacao_tentativas_ficha on rpg9.identificacao_tentativas(sala_id,ficha_id,carta_id,nivel,revisao);
create index identificacao_conhecimentos_ficha on rpg9.identificacao_conhecimentos(sala_id,ficha_id);
alter table rpg9.raridades_itens enable row level security;
alter table rpg9.identificacao_itens enable row level security;
alter table rpg9.identificacao_conhecimentos enable row level security;
alter table rpg9.identificacao_tentativas enable row level security;
revoke all on rpg9.raridades_itens,rpg9.identificacao_itens,rpg9.identificacao_conhecimentos,rpg9.identificacao_tentativas from public,anon,authenticated;

-- Sem contexto explícito, conhecimento do controlador da ficha (não do portador
-- exibido). Com múltiplas fichas controladas, usar o menor nível entre elas.
create function rpg9.nivel_identificacao(s uuid,k uuid,ficha uuid default null) returns integer
language sql stable set search_path='' as $$
 select coalesce(min(coalesce(i.nivel,0)),0) from rpg9.fichas f
 left join rpg9.identificacao_conhecimentos i on i.sala_id=s and i.carta_id=k and i.ficha_id=f.id
 where f.sala_id=s and f.tipo<>'modelo' and (ficha is null or f.id=ficha)
   and (f.dono_id=auth.uid() or rpg9.delegada(s,f.id,auth.uid()))
   and (ficha is not null or i.nivel is not null or exists(select from rpg9.vinculos v where v.sala_id=s and v.ficha_id=f.id and v.carta_id=k and v.quantidade>0 and not v.descartada));
$$;
create function rpg9.identificacao_oculta_passivo(s uuid,k uuid, ficha uuid default null) returns boolean
language sql stable set search_path='' as $$
 select exists(select from rpg9.identificacao_itens i where i.sala_id=s and i.carta_id=k and i.ocultar_passivo
  and not exists(select from public.salas x where x.id=s and x.mestre_id=auth.uid())
  and rpg9.nivel_identificacao(s,k,ficha)<2);
$$;
-- Projeção reutilizada em estado, consulta, comércio, árvore e exportação.
-- A carta continua contendo os custos, as regras de uso e os slots conhecidos.
create function rpg9.projetar_item(s uuid,k uuid, dados jsonb, mestre boolean, ficha uuid default null) returns jsonb
language plpgsql stable set search_path='' as $$
declare i rpg9.identificacao_itens; n int; raridade text;
begin
 select * into i from rpg9.identificacao_itens where sala_id=s and carta_id=k;
 if not found then return dados; end if;
 select nome into raridade from rpg9.raridades_itens where sala_id=s and id=i.raridade_id;
 if mestre then return dados||jsonb_build_object('identificacao',to_jsonb(i)-'sala_id'||jsonb_build_object('raridade',raridade)); end if;
 n:=rpg9.nivel_identificacao(s,k,ficha);
 dados:=dados||jsonb_build_object('identificacao',jsonb_strip_nulls(jsonb_build_object('nivel',n,'revisao',i.revisao,
  'raridade',case when n>=1 then raridade end,'atributo',i.atributo,
  'teste_parcial',i.nd_parcial is not null,'teste_completo',i.nd_completo is not null)));
 if n<2 then
   dados:=dados-array['imagem','miniatura','subtitulo']||jsonb_build_object('tem_foto',false);
   if dados?'codigo' then dados:=dados||jsonb_build_object('codigo','item-'||left(k::text,8)); end if;
   if i.ocultar_vinculo and dados?'uso' then dados:=jsonb_set(dados,'{uso}',coalesce(dados->'uso','{}')-'vinculo_obrigatorio'); end if;
   if i.ocultar_passivo then dados:=dados-'efeito_equipado'; end if;
 end if;
 if n>=1 and dados?'texto' then dados:=dados||jsonb_build_object('texto',coalesce(dados->>'texto','')||E'\n\nIdentificação parcial: '||i.parcial); end if;
 if n=2 then
   if dados?'nome' then dados:=dados||jsonb_build_object('nome',i.nome_real); end if;
   if dados?'texto' then dados:=dados||jsonb_build_object('texto',dados->>'texto'||E'\n\nIdentificação completa: '||i.completo); end if;
 end if;
 return dados;
end $$;

-- Catálogo do mestre; para jogadores, somente os itens possuídos e o estágio
-- autorizado da ficha selecionada, mesmo se o cliente adulterar os parâmetros.
create function public.rpg9_identificacao(p_sala uuid,p_ficha uuid default null) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare s public.salas:=rpg9.acesso(p_sala); mestre boolean:=s.mestre_id=auth.uid();
begin
 if s.modo<>'rpg9' then raise exception 'Selecione uma mesa RPG 9.'; end if;
 if p_ficha is not null and not exists(select from rpg9.fichas f where f.sala_id=s.id and f.id=p_ficha and f.tipo<>'modelo'
   and (mestre or f.dono_id=auth.uid() or rpg9.delegada(s.id,f.id,auth.uid()))) then raise exception 'Ficha indisponível.'; end if;
 if not mestre and p_ficha is null then raise exception 'Selecione sua ficha.'; end if;
 return jsonb_build_object(
 'raridades',case when mestre then coalesce((select jsonb_agg(to_jsonb(r)-'sala_id' order by r.ordem,r.nome) from rpg9.raridades_itens r where r.sala_id=s.id),'[]') else '[]' end,
 'catalogo',case when mestre then coalesce((select jsonb_agg(rpg9.projetar_item(s.id,c.id,jsonb_build_object('id',c.id,'nome',c.nome,'texto',c.texto,'tipo',c.tipo),true) order by c.nome)
   from rpg9.cartas c where c.sala_id=s.id and not c.basica and c.estrutural is null),'[]') else '[]' end,
 'fichas',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome) order by f.nome) from rpg9.fichas f where f.sala_id=s.id and f.tipo<>'modelo'
   and (mestre or f.dono_id=auth.uid() or rpg9.delegada(s.id,f.id,auth.uid()))),'[]'),
 'itens',coalesce((select jsonb_agg(rpg9.projetar_item(s.id,c.id,(to_jsonb(c)-array['sala_id','disponivel_para','imagem','miniatura'])
   ||jsonb_build_object('efeito_equipado',(select e.ajustes->'modificador' from rpg9.efeitos e where e.sala_id=s.id and e.carta_id=c.id and not e.fim_manual limit 1),
       'nivel_conhecido',coalesce(j.nivel,0),
       'possuida',exists(select from rpg9.vinculos v where v.sala_id=s.id and v.ficha_id=f.id and v.carta_id=c.id and v.quantidade>0 and not v.descartada and (mestre or not rpg9.monte_oculto(s.id,f.id,c.id))),
       'tentou',exists(select from rpg9.identificacao_tentativas t where t.sala_id=s.id and t.ficha_id=f.id and t.carta_id=c.id and t.revisao=i.revisao and not t.reaberta and t.nivel=coalesce(j.nivel,0)+1),
       'ultima_tentativa',(select t.resultado from rpg9.identificacao_tentativas t where t.sala_id=s.id and t.carta_id=c.id and t.ficha_id=f.id order by t.criada_em desc limit 1)),mestre,f.id) order by c.nome)
   from rpg9.identificacao_itens i join rpg9.cartas c on c.sala_id=i.sala_id and c.id=i.carta_id
   join rpg9.fichas f on f.sala_id=s.id and f.id=p_ficha
   left join rpg9.identificacao_conhecimentos j on j.sala_id=s.id and j.carta_id=c.id and j.ficha_id=f.id
   where i.sala_id=s.id and (j.nivel is not null or exists(select from rpg9.vinculos v where v.sala_id=s.id and v.ficha_id=f.id and v.carta_id=c.id
     and v.quantidade>0 and not v.descartada and (mestre or not rpg9.monte_oculto(s.id,f.id,c.id))))),'[]')
 );
end $$;

create function public.rpg9_alterar_identificacao(p_sala uuid,p_acao text,p_dados jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare s public.salas:=rpg9.acesso(p_sala,true); mestre boolean:=s.mestre_id=auth.uid();
 d jsonb:=p_dados; k uuid:=(d->>'carta_id')::uuid; f rpg9.fichas; i rpg9.identificacao_itens;
 rid uuid:=(d->>'id')::uuid; n int; atual int; nd int; faces int; r jsonb; passou boolean; t rpg9.identificacao_tentativas;
begin
 if s.modo<>'rpg9' then raise exception 'Selecione uma mesa RPG 9.'; end if;
 if p_acao in ('raridade','configurar','revelar','reabrir') and not mestre then raise insufficient_privilege using message='Operação reservada ao mestre.'; end if;
 if p_acao='raridade' then
   if rid is null then raise exception 'Informe a raridade.'; end if;
   if coalesce((d->>'revisao')::int,0)=0 then
     insert into rpg9.raridades_itens(sala_id,id,nome,ordem) values(s.id,rid,trim(d->>'nome'),(d->>'ordem')::int);
   else
     update rpg9.raridades_itens set nome=trim(d->>'nome'),ordem=(d->>'ordem')::int,revisao=revisao+1
       where sala_id=s.id and id=rid and revisao=(d->>'revisao')::int;
     if not found then raise exception 'Raridade atualizada; recarregue.'; end if;
   end if;
 elsif p_acao='configurar' then
   if not exists(select from rpg9.cartas where sala_id=s.id and id=k and not basica and estrutural is null) then raise exception 'Escolha uma carta comum.'; end if;
   if exists(select from rpg9.cartas c join rpg9.banco_cartas b on b.codigo=c.codigo where c.sala_id=s.id and c.id=k and b.dados is not null and b.compartilhar) then
      raise exception 'Use uma carta independente: o modelo já está compartilhado no banco.';
   end if;
   select * into i from rpg9.identificacao_itens where sala_id=s.id and carta_id=k for update;
   if coalesce(i.revisao,0) is distinct from (d->>'revisao')::int then raise exception 'Identificação atualizada; recarregue.'; end if;
   insert into rpg9.identificacao_itens(sala_id,carta_id,raridade_id,nome_real,parcial,completo,atributo,nd_parcial,nd_completo,ocultar_vinculo,ocultar_passivo)
     values(s.id,k,(d->>'raridade_id')::uuid,trim(d->>'nome_real'),trim(d->>'parcial'),trim(d->>'completo'),d->>'atributo',
      (d->>'nd_parcial')::int,(d->>'nd_completo')::int,coalesce((d->>'ocultar_vinculo')::boolean,true),coalesce((d->>'ocultar_passivo')::boolean,true))
   on conflict(sala_id,carta_id) do update set raridade_id=excluded.raridade_id,nome_real=excluded.nome_real,parcial=excluded.parcial,
     completo=excluded.completo,atributo=excluded.atributo,nd_parcial=excluded.nd_parcial,nd_completo=excluded.nd_completo,
     ocultar_vinculo=excluded.ocultar_vinculo,ocultar_passivo=excluded.ocultar_passivo,revisao=rpg9.identificacao_itens.revisao+1;
 elsif p_acao in ('testar','revelar','reabrir') then
   select * into f from rpg9.fichas where sala_id=s.id and id=(d->>'ficha_id')::uuid and tipo<>'modelo'
      and (mestre or dono_id=auth.uid() or rpg9.delegada(s.id,id,auth.uid())) for update;
   if not found then raise exception 'Ficha indisponível.'; end if;
   select * into i from rpg9.identificacao_itens where sala_id=s.id and carta_id=k;
   if not found then raise exception 'Identificação indisponível.'; end if;
   select coalesce((select nivel from rpg9.identificacao_conhecimentos where sala_id=s.id and carta_id=k and ficha_id=f.id),0) into atual;
   if p_acao='testar' then
     if rid is null then raise exception 'Solicitação inválida.'; end if;
     select * into t from rpg9.identificacao_tentativas where sala_id=s.id and id=rid;
     if found then
       if t.ficha_id<>f.id or t.carta_id<>k then raise exception 'Solicitação inválida.'; end if;
       return t.resultado;
     end if;
     if not exists(select from rpg9.vinculos v where v.sala_id=s.id and v.ficha_id=f.id and v.carta_id=k and v.quantidade>0 and not v.descartada
       and (mestre or not rpg9.monte_oculto(s.id,f.id,k))) then raise exception 'A ficha precisa possuir e poder consultar o item.'; end if;
     n:=atual+1;
     if n>2 then raise exception 'O item já foi identificado completamente.'; end if;
     if exists(select from rpg9.identificacao_tentativas a where a.sala_id=s.id and a.carta_id=k and a.ficha_id=f.id and a.nivel=n and a.revisao=i.revisao and not a.reaberta)
       then raise exception 'Já houve uma tentativa. Peça ao mestre uma nova oportunidade.'; end if;
     nd:=case when n=1 then i.nd_parcial else i.nd_completo end;
     if nd is null then raise exception 'Este estágio depende de revelação pelo mestre.'; end if;
     faces:=rpg9.dado_faces(s.id);
     r:=rpg9.rolar_investigacao(s.id,f,i.atributo,faces,rpg9.rolar_dx(faces));
     passou:=(r->>'total')::bigint>=nd;
     r:=r||jsonb_build_object('sucesso',passou,'nivel',case when passou then n else atual end);
     insert into rpg9.identificacao_tentativas(sala_id,id,carta_id,ficha_id,nivel,revisao,resultado) values(s.id,rid,k,f.id,n,i.revisao,r);
     if not passou then perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true); return r; end if;
   elsif p_acao='reabrir' then
     -- Nova oportunidade apenas para esta ficha, sem apagar o histórico.
     update rpg9.identificacao_tentativas set reaberta=true where sala_id=s.id and carta_id=k and ficha_id=f.id and nivel=atual+1 and revisao=i.revisao;
     r:=jsonb_build_object('reaberto',true);
   else
     n:=(d->>'nivel')::int;
     if n is null or n not in (1,2) then raise exception 'Escolha identificação parcial ou completa.'; end if;
     n:=greatest(n,atual);
     r:=jsonb_build_object('nivel',n,'sucesso',true);
   end if;
   if p_acao<>'reabrir' then
   insert into rpg9.identificacao_conhecimentos(sala_id,carta_id,ficha_id,nivel) values(s.id,k,f.id,n)
   on conflict(sala_id,carta_id,ficha_id) do update set nivel=greatest(rpg9.identificacao_conhecimentos.nivel,excluded.nivel),atualizado_em=clock_timestamp();
   end if;
 else raise exception 'Operação de identificação desconhecida.'; end if;
 perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true);
 return coalesce(r,'{}'::jsonb);
end $$;
revoke all on function rpg9.nivel_identificacao(uuid,uuid,uuid),rpg9.identificacao_oculta_passivo(uuid,uuid,uuid),rpg9.projetar_item(uuid,uuid,jsonb,boolean,uuid),
 public.rpg9_identificacao(uuid,uuid),public.rpg9_alterar_identificacao(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.rpg9_identificacao(uuid,uuid),public.rpg9_alterar_identificacao(uuid,text,jsonb) to authenticated;

-- Alterar as projeções vigentes sem alterar os cálculos do motor.
create function pg_temp.etapa35(alvo regprocedure,patches jsonb)
returns void language plpgsql as $$
declare corpo text:=pg_get_functiondef(alvo); p jsonb; de text; para text; n int;
begin
 for p in select value from jsonb_array_elements(patches) loop
   de:=p->>'de'; para:=p->>'para'; n:=(p->>'n')::int;
   if (length(corpo)-length(replace(corpo,de,'')))/length(de)<>n then
     raise exception 'Etapa 35: versão inesperada de % (%).',alvo,de;
   end if;
   corpo:=replace(corpo,de,para);
 end loop;
 execute corpo;
end $$;
select pg_temp.etapa35('rpg9.estado(uuid)', $patch$[{"de": "select jsonb_agg(jsonb_build_object('id', c.id, 'codigo', c.codigo, 'nome', c.nome", "para": "select jsonb_agg(rpg9.projetar_item(p_sala,c.id,jsonb_build_object('id', c.id, 'codigo', c.codigo, 'nome', c.nome", "n": 1}, {"de": "'revisao', c.revisao, 'publica', c.publica) order by lower(c.nome))", "para": "'revisao', c.revisao, 'publica', c.publica),v_mestre) order by lower(c.nome))", "n": 1}, {"de": "select jsonb_agg(jsonb_build_object('ficha_id',f.id,'personagem',f.nome,'carta_id',c.id,", "para": "select jsonb_agg(rpg9.projetar_item(p_sala,c.id,jsonb_build_object('ficha_id',f.id,'personagem',f.nome,'carta_id',c.id,", "n": 1}, {"de": "'nome',c.nome,'revisao',c.revisao,'tipo',c.tipo,'tem_foto',c.miniatura is not null)", "para": "'nome',c.nome,'revisao',c.revisao,'tipo',c.tipo,'tem_foto',c.miniatura is not null),v_mestre)", "n": 1}]$patch$::jsonb);
select pg_temp.etapa35('rpg9.ler_carta(uuid,uuid)', $patch$[{"de": "return v_carta;", "para": "return rpg9.projetar_item(p_sala,p_carta,v_carta,v_mestre);", "n": 1}]$patch$::jsonb);
select pg_temp.etapa35('rpg9.comercio_consultar(uuid,uuid,boolean)', $patch$[{"de": "select jsonb_agg((to_jsonb(e)-'sala_id')||jsonb_build_object('nome',c.nome,'tipo',c.tipo,'texto',c.texto,", "para": "select jsonb_agg(rpg9.projetar_item(s,c.id,(to_jsonb(e)-'sala_id')||jsonb_build_object('nome',c.nome,'tipo',c.tipo,'texto',c.texto,", "n": 1}, {"de": "'nivel',rpg9.nivel_carta(c.uso),'moeda',mo.nome,'moeda_ativa',mo.ativa) order by c.nome)", "para": "'nivel',rpg9.nivel_carta(c.uso),'moeda',mo.nome,'moeda_ativa',mo.ativa),mestre,ficha) order by c.nome)", "n": 1}]$patch$::jsonb);
select pg_temp.etapa35('rpg9.miniaturas_cena(uuid,uuid[])', $patch$[{"de": "and rpg9.pode_consultar_carta(p_sala,c.id,c.basica,sala.mestre_id=auth.uid())", "para": "and rpg9.pode_consultar_carta(p_sala,c.id,c.basica,sala.mestre_id=auth.uid()) and (sala.mestre_id=auth.uid() or not exists(select from rpg9.identificacao_itens i where i.sala_id=p_sala and i.carta_id=c.id) or rpg9.nivel_identificacao(p_sala,c.id)>=2)", "n": 1}]$patch$::jsonb);
select pg_temp.etapa35('rpg9.pode_ler_efeito(public.salas,rpg9.efeitos)', $patch$[{"de": "select p_efeito.sala_id=p_sala.id and", "para": "select not rpg9.identificacao_oculta_passivo(p_sala.id,p_efeito.carta_id) and p_efeito.sala_id=p_sala.id and", "n": 1}]$patch$::jsonb);
select pg_temp.etapa35('rpg9.estado_efeitos(public.salas,integer,boolean)', $patch$[{"de": "where v.sala_id=p_sala.id and f.tipo<>'modelo'", "para": "where v.sala_id=p_sala.id and not rpg9.identificacao_oculta_passivo(p_sala.id,v.carta_id) and f.tipo<>'modelo'", "n": 1}]$patch$::jsonb);
select pg_temp.etapa35('public.mesa_exportar_campanha(uuid)', $patch$[{"de": "select jsonb_agg(to_jsonb(c)-'sala_id' - case when mestre then array[]::text[] else array['disponivel_para'] end", "para": "select jsonb_agg(rpg9.projetar_item(p_sala,c.id,to_jsonb(c)-'sala_id' - case when mestre then array[]::text[] else array['disponivel_para'] end,mestre)", "n": 1}, {"de": "'comercio',rpg9.comercio_consultar(p_sala,null,true))", "para": "'comercio',rpg9.comercio_consultar(p_sala,null,true),\n        'identificacao_itens',case when mestre then coalesce((select jsonb_agg(to_jsonb(i)-'sala_id') from rpg9.identificacao_itens i where i.sala_id=p_sala),'[]') end,\n        'raridades_itens',case when mestre then coalesce((select jsonb_agg(to_jsonb(i)-'sala_id') from rpg9.raridades_itens i where i.sala_id=p_sala),'[]') end,\n        'conhecimentos_itens',coalesce((select jsonb_agg(to_jsonb(i)-'sala_id') from rpg9.identificacao_conhecimentos i join rpg9.fichas f on f.sala_id=i.sala_id and f.id=i.ficha_id where i.sala_id=p_sala and (mestre or f.dono_id=auth.uid())),'[]'),\n        'tentativas_itens',coalesce((select jsonb_agg(to_jsonb(i)-'sala_id') from rpg9.identificacao_tentativas i join rpg9.fichas f on f.sala_id=i.sala_id and f.id=i.ficha_id where i.sala_id=p_sala and (mestre or f.dono_id=auth.uid())),'[]'))", "n": 1}, {"de": "where a.sala_id=p_sala and (mestre or f.dono_id=auth.uid())), '[]'::jsonb)", "para": "where a.sala_id=p_sala and (mestre or (f.dono_id=auth.uid() and not rpg9.identificacao_oculta_passivo(p_sala,e.carta_id)))), '[]'::jsonb)", "n": 1}]$patch$::jsonb);
select pg_temp.etapa35('rpg9.arvore_estado(uuid,uuid)', $patch$[{"de": "'carta',(to_jsonb(c)-array['sala_id','disponivel_para','imagem','miniatura'])||jsonb_build_object(", "para": "'carta',rpg9.projetar_item(s.id,c.id,(to_jsonb(c)-array['sala_id','disponivel_para','imagem','miniatura'])||jsonb_build_object(", "n": 1}, {"de": "where h.sala_id=s.id and h.origem_estrutural=c.id),'[]')))", "para": "where h.sala_id=s.id and h.origem_estrutural=c.id),'[]')),mestre,f.id))", "n": 1}]$patch$::jsonb);
select pg_temp.etapa35('rpg9.banco(uuid,text,jsonb)', $patch$[{"de": "select * into strict c from rpg9.cartas where sala_id=p_sala and id=(p_dados->>'id')::uuid;", "para": "select * into strict c from rpg9.cartas where sala_id=p_sala and id=(p_dados->>'id')::uuid;\n        if exists(select from rpg9.identificacao_itens i where i.sala_id=p_sala and i.carta_id=c.id) then\n            raise exception 'Esta carta contém identidade reservada. Use a exportação autorizada da campanha.';\n        end if;", "n": 1}]$patch$::jsonb);

create function rpg9.proteger_item_identificavel() returns trigger language plpgsql set search_path='' as $$
begin
 if (new.basica or new.estrutural is not null) and exists(select from rpg9.identificacao_itens i where i.sala_id=new.sala_id and i.carta_id=new.id) then
   raise exception 'Carta identificável deve permanecer comum.';
 end if;
 return new;
end $$;
create trigger proteger_item_identificavel before update of basica,estrutural on rpg9.cartas
for each row execute function rpg9.proteger_item_identificavel();
revoke all on function rpg9.proteger_item_identificavel() from public,anon,authenticated;
