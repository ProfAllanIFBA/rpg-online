-- Etapa 47: edições imutáveis de conteúdo privado, com instalação por campanha.
create table rpg9.conjuntos (
 autor uuid not null references auth.users(id) on delete cascade,
 conjunto uuid not null, versao int not null check(versao between 1 and 9999),
 pacote jsonb not null, selo text not null,
 primary key(autor,conjunto,versao)
);
create table rpg9.conjunto_selos (selo text primary key);
create table rpg9.conjunto_campanhas (
 sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
 conjunto uuid not null, versao int not null, selo text not null,
 ativo boolean not null default true, mapa jsonb not null, revisao int not null default 1,
 primary key(sala_id,conjunto,versao)
);
create unique index conjunto_uma_edicao_ativa on rpg9.conjunto_campanhas(sala_id,conjunto) where ativo;
create table rpg9.conjunto_componentes (
 sala_id uuid not null, conjunto uuid not null, versao int not null,
 componente uuid not null, tipo text not null check(tipo in ('cartas','fichas')),
 primary key(sala_id,conjunto,versao,componente),
 foreign key(sala_id,conjunto,versao) references rpg9.conjunto_campanhas on delete cascade
);
create index conjunto_componente on rpg9.conjunto_componentes(sala_id,componente);
alter table rpg9.conjuntos enable row level security;
alter table rpg9.conjunto_selos enable row level security;
alter table rpg9.conjunto_campanhas enable row level security;
alter table rpg9.conjunto_componentes enable row level security;
revoke all on rpg9.conjuntos,rpg9.conjunto_selos,rpg9.conjunto_campanhas,rpg9.conjunto_componentes from public,anon,authenticated;

-- Usa a projeção portátil da Etapa 40, mas somente conteúdo de biblioteca.
-- Adiciona modelos completos da Etapa 46, retratos, efeitos de equipamento e configurações.
create view rpg9.conjunto_origens with (security_invoker=true) as
select o.sala,o.tipo,o.chave,o.pai,o.titulo,o.dados
from rpg9.aventura_origens o
where o.tipo in ('categorias_cartas','raridades_itens','identificacao_itens','arvore_nos','basicas','cartas','vinculos','comportamentos_npc','espolios','regras_invocacao')
and (o.tipo not in ('cartas','basicas') or not exists(select from rpg9.bestiario_estruturas b where b.carta_id::text=o.chave and b.sala_id=o.sala))
and (o.tipo not in ('vinculos','comportamentos_npc','espolios') or exists(select from rpg9.fichas f where f.id::text=o.pai and f.sala_id=o.sala and f.tipo='modelo'))
union all
select f.sala_id,'fichas',f.id::text,null,f.nome,
 jsonb_build_object('id',f.id,'tipo','modelo','nome',f.nome,'nivel',f.nivel,'atributos',f.atributos,
 'forcas',(select jsonb_object_agg(key,value-'atual') from jsonb_each(f.forcas)),
 'pa_turno',f.pa_turno,'notas',f.notas,'formacao_confirmada',true,'pa_turno_manual',f.pa_turno_manual,
 'itens_livres',f.itens_livres,'raca_id',f.raca_id,'arquetipo_id',f.arquetipo_id,
 'afinidades',f.afinidades,'anatomia',f.anatomia,'modelo_tipo',f.modelo_tipo,'nome_mapa',null)
from rpg9.fichas f where f.tipo='modelo'
union all
select b.sala_id,'bestiario_config',null,b.ficha_id::text,null,to_jsonb(b)-'sala_id'
from rpg9.bestiario_config b join rpg9.fichas f on f.id=b.ficha_id and f.tipo='modelo'
union all
select e.sala_id,'passivos',null,e.carta_id::text,null,
 jsonb_build_object('carta_id',e.carta_id,'modificador',e.ajustes->'modificador')
from rpg9.efeitos e where e.carta_id is not null and not e.fim_manual
 and e.ajustes?'modificador';
revoke all on rpg9.conjunto_origens from public,anon,authenticated;

create function rpg9.conjunto_capturar(s uuid, selecao jsonb) returns jsonb
language plpgsql stable set search_path='' as $$
declare partes jsonb; falta text; ids text[];
begin
 if jsonb_typeof(selecao) is distinct from 'array' or jsonb_array_length(selecao) not between 1 and 500
 or exists(select from jsonb_array_elements_text(selecao) x where not exists(
  select from rpg9.conjunto_origens o where o.sala=s and o.chave=x and o.tipo in ('cartas','fichas') and o.pai is null))
 then raise exception 'Selecione de 1 a 500 cartas comuns, raças, arquétipos ou modelos desta campanha.'; end if;
 with recursive origens as materialized (
    select *,coalesce(chave,pai) no_id from rpg9.conjunto_origens where sala=s
 ), arestas as (
    select pai de,chave para from origens where pai is not null and chave is not null
    union all select no_id,ref from origens cross join lateral jsonb_array_elements_text(rpg9.aventura_ids(dados)) x(ref)
 ), obter(id) as (
    select value from jsonb_array_elements_text(selecao)
    union select para from arestas join obter on de=obter.id
 ), escolhidos as materialized (
    select tipo,dados,chave from origens join obter on no_id=obter.id
 ), definidos as (select chave id from escolhidos where chave is not null)
 select (select jsonb_agg(jsonb_build_object('tipo',tipo,'dados',dados) order by tipo,chave,dados::text) from escolhidos),
    (select id from obter where not exists(select from definidos d where d.id=obter.id) limit 1),
    array(select id from definidos order by id)
 into partes,falta,ids;
 if falta is not null or partes is null then raise exception 'Dependência ausente ou fora da biblioteca (%).',falta; end if;
 if cardinality(ids)<>(select count(distinct x) from unnest(ids)x) then raise exception 'Referências ambíguas.'; end if;
 if jsonb_array_length(partes)>2000 then raise exception 'Divida o conjunto em módulos menores.'; end if;
 return jsonb_build_object('partes',partes,'ids',ids,'selecao',(select jsonb_agg(distinct x order by x) from jsonb_array_elements(selecao)x));
end $$;

create function rpg9.conjunto_meta(m jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare k text;
begin
 if jsonb_typeof(m) is distinct from 'object' or m-array['nome','descricao','autoria','categoria','tema','licenca','direitos_imagens']<>'{}' then raise exception 'Metadados inválidos.'; end if;
 foreach k in array array['nome','descricao','autoria','categoria','tema','licenca','direitos_imagens'] loop
  if jsonb_typeof(m->k) is distinct from 'string' or length(m->>k)>(case when k in ('descricao','direitos_imagens','licenca') then 2000 else 100 end) then
   raise exception 'Confira o campo %.',k;
  end if;
 end loop;
 if length(btrim(m->>'nome'))=0 or length(btrim(m->>'autoria'))=0 or length(btrim(m->>'licenca'))=0
 or length(btrim(m->>'direitos_imagens'))=0 then raise exception 'Informe nome, autoria, licença e direitos das imagens (mesmo que não haja imagens).'; end if;
 return m;
end $$;

create function rpg9.conjunto_disponivel(s uuid,k uuid) returns boolean
language sql stable set search_path='' as $$
 select not exists(select from rpg9.conjunto_componentes where sala_id=s and componente=k)
 or exists(select from rpg9.conjunto_componentes c join rpg9.conjunto_campanhas i using(sala_id,conjunto,versao)
 where c.sala_id=s and c.componente=k and i.ativo)
$$;

-- Versões novas são cópias independentes; primeira instalação pode reconhecer o
-- conjunto integralmente igual na campanha de origem. Nunca sobrescreve uma linha.
create function rpg9.conjunto_instalar(s uuid,p jsonb,aproveitar boolean) returns jsonb
language plpgsql set search_path='' as $$
declare mapa jsonb; a jsonb; b jsonb; partes jsonb; prefixo text;
begin
 if aproveitar then
  select jsonb_object_agg(x,x) into mapa from jsonb_array_elements_text(p->'ids') x;
  return mapa;
 end if;
 prefixo:='47-'||left(p->>'conjunto',8)||'-v'||(p->>'edicao');
 -- Deixe espaço para o prefixo em todos os campos sujeitos a limite de nome.
 select jsonb_agg(case when x->>'tipo' in ('cartas','fichas','categorias_cartas','raridades_itens')
  then jsonb_set(x,'{dados,nome}',to_jsonb(left(x#>>'{dados,nome}',(case when x->>'tipo'='categorias_cartas' then 60 else 80 end)-length(prefixo)-3)))
  else x end order by ord) into partes
 from jsonb_array_elements(p->'partes') with ordinality t(x,ord)
 where x->>'tipo' not in ('passivos','bestiario_config');
 mapa:=rpg9.aventura_instalar(s,p||jsonb_build_object('partes',partes),prefixo);
 for a in select x->'dados' from jsonb_array_elements(p->'partes')x where x->>'tipo'='passivos' loop
  b:=rpg9.aventura_ids(a,mapa);
  perform rpg9.efeito_do_equipamento(s,(b->>'carta_id')::uuid,b->'modificador');
 end loop;
 for a in select x->'dados' from jsonb_array_elements(p->'partes')x where x->>'tipo'='bestiario_config' loop
  b:=rpg9.aventura_ids(a,mapa);
  perform rpg9.bestiario_validar_efeitos(b->'efeitos');
  insert into rpg9.bestiario_config(ficha_id,sala_id,grupo,imagem,fases,automatica,efeitos)
  values((b->>'ficha_id')::uuid,s,b->>'grupo',b->>'imagem',b->'fases',(b->>'automatica')::boolean,b->'efeitos');
 end loop;
 return mapa;
end $$;

create function rpg9.conjunto_operar(s public.salas,d jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare op text:=d->>'op'; u uuid:=auth.uid(); k uuid:=(d->>'conjunto')::uuid; v int:=(d->>'edicao')::int;
 p jsonb; corpo jsonb; selo text; atual int; c rpg9.conjuntos; i rpg9.conjunto_campanhas; mapa jsonb;
 a jsonb; previa text; aproveitar boolean:=false; estado jsonb; conflito boolean:=false; x jsonb;
begin
 if s.modo is distinct from 'rpg9' or u is null or s.mestre_id is distinct from u then
  raise insufficient_privilege using message='Conjuntos reservados ao mestre RPG 9.'; end if;
 if octet_length(d::text)>10485760 then raise exception 'Limite de 10 MiB por conjunto.'; end if;
 if op='catalogo' then return coalesce((select jsonb_agg(jsonb_build_object('id',chave,'tipo',tipo,'nome',titulo,'especie',dados->>'estrutural','modelo_tipo',dados->>'modelo_tipo') order by tipo,titulo)
 from rpg9.conjunto_origens where sala=s.id and tipo in ('cartas','fichas') and pai is null),'[]'); end if;
 if op='listar' then return coalesce((select jsonb_agg(jsonb_build_object('conjunto',c1.conjunto,'edicao',c1.versao,'meta',c1.pacote->'meta','resumo',rpg9.aventura_resumo(c1.pacote),
  'selo',c1.selo,'estado',case when i1.ativo then 'ativa' when i1.ativo=false then 'inativa' else 'não instalada' end,'revisao',i1.revisao)
  order by c1.pacote#>>'{meta,nome}',c1.versao desc) from rpg9.conjuntos c1 left join rpg9.conjunto_campanhas i1
  on i1.sala_id=s.id and i1.conjunto=c1.conjunto and i1.versao=c1.versao where c1.autor=u),'[]'); end if;
 -- Serializa biblioteca por autor e campanha. O mesmo bloqueio de sala do motor 46
 -- é adquirido pelo despachante antes desta função.
 perform pg_advisory_xact_lock(hashtextextended(u::text,47));
 if op in ('preparar','salvar') then
  if k is null or v is null or v not between 1 and 9999 then raise exception 'Identifique o conjunto e a edição.'; end if;
  if d?'selecao' then corpo:=rpg9.conjunto_capturar(s.id,d->'selecao');
  else
   select pacote-array['meta','conjunto','edicao','formato','versao'] into corpo from rpg9.conjuntos
    where autor=u and conjunto=(d->>'origem')::uuid and versao=(d->>'origem_edicao')::int;
   if corpo is null then raise exception 'Selecione o conteúdo de origem.'; end if;
  end if;
  p:=corpo||jsonb_build_object('formato','rpg9.conjunto','versao',1,'conjunto',k,'edicao',v,'meta',rpg9.conjunto_meta(d->'meta'));
  selo:=rpg9.aventura_selo(p);
 elsif op in ('previa_importar','importar') then
  p:=d#>'{arquivo,conteudo}'; selo:=rpg9.aventura_selo(p);
  if p->>'formato' is distinct from 'rpg9.conjunto' or p->'versao' is distinct from '1'::jsonb
   or selo is distinct from d#>>'{arquivo,selo}' or not exists(select from rpg9.conjunto_selos where conjunto_selos.selo=conjunto_operar.selo)
   then raise exception 'Arquivo alterado, formato incompatível ou não emitido por esta plataforma.'; end if;
  k:=(p->>'conjunto')::uuid; v:=(p->>'edicao')::int;
 else
  select * into c from rpg9.conjuntos where autor=u and conjunto=k and versao=v;
  if not found then raise exception 'Edição indisponível.'; end if;
  p:=c.pacote; selo:=c.selo;
 end if;
 if octet_length(p::text)>10000000 then raise exception 'Divida o conjunto (máximo 10 MB).'; end if;
 if op='exportar' then return jsonb_build_object('conteudo',p,'selo',selo); end if;
 if op='consultar' then return jsonb_build_object('meta',p->'meta','selecao',p->'selecao','itens',
  (select jsonb_agg(jsonb_build_object('tipo',x->>'tipo','nome',x#>>'{dados,nome}','id',x#>>'{dados,id}','pai',x#>>'{dados,origem_estrutural}'))
   from jsonb_array_elements(p->'partes')x where x#>>'{dados,nome}' is not null)); end if;
 if op in ('preparar','salvar','previa_importar','importar') then
  select coalesce(max(versao),0) into atual from rpg9.conjuntos where autor=u and conjunto=k;
  select * into c from rpg9.conjuntos where autor=u and conjunto=k and versao=v;
  conflito:=c.selo is not null and c.selo<>selo;
  if op in ('preparar','salvar') and c.selo is null and v<>atual+1 then raise exception 'A próxima edição deve ser %.',atual+1; end if;
  previa:=rpg9.aventura_selo(jsonb_build_array(s.id,u,selo,atual,c.selo));
  if op in ('preparar','previa_importar') then return jsonb_build_object('previa',previa,'conflito',conflito,'existente',c.selo=selo,
    'meta',p->'meta','edicao',v,'resumo',rpg9.aventura_resumo(p),
    'itens',(select jsonb_agg(x#>>'{dados,nome}' order by x#>>'{dados,nome}') from jsonb_array_elements(p->'partes') x where x#>>'{dados,nome}' is not null)); end if;
  if conflito then raise exception 'Conflito: esta edição tem outro conteúdo. Crie nova edição ou duplique o conjunto.'; end if;
  if c.selo=selo then return jsonb_build_object('reenvio',true,'conjunto',k,'edicao',v); end if;
  if d->>'previa' is distinct from previa then raise exception 'A prévia mudou. Confira novamente.'; end if;
  insert into rpg9.conjunto_selos values(selo) on conflict do nothing;
  insert into rpg9.conjuntos values(u,k,v,p,selo);
  return jsonb_build_object('conjunto',k,'edicao',v,'selo',selo);
 end if;
 select * into i from rpg9.conjunto_campanhas where sala_id=s.id and conjunto=k and versao=v;
 if i.selo is not null and i.selo<>selo then raise exception 'Edição conflitante já instalada nesta campanha.'; end if;
 if op='desativar' then
  if i.revisao is distinct from (d->>'revisao')::int or i.ativo is distinct from true then raise exception 'A seleção da campanha mudou.'; end if;
  update rpg9.conjunto_campanhas set ativo=false,revisao=revisao+1 where sala_id=s.id and conjunto=k and versao=v;
 elsif op in ('previa_ativar','ativar') then
  if i.selo is null and not exists(select from rpg9.conjunto_campanhas where sala_id=s.id and conjunto=k) then
   begin
    aproveitar:=(rpg9.conjunto_capturar(s.id,p->'selecao')=p-array['formato','versao','conjunto','edicao','meta']);
   exception when raise_exception then aproveitar:=false; end;
  end if;
  select coalesce(jsonb_agg(to_jsonb(ic) order by ic.versao),'[]') into estado from rpg9.conjunto_campanhas ic where ic.sala_id=s.id and ic.conjunto=k;
  previa:=rpg9.aventura_selo(jsonb_build_array(s.id,selo,estado,aproveitar));
  if op='previa_ativar' then
   if i.selo is null and not aproveitar then
    begin perform rpg9.conjunto_instalar(s.id,p,false); raise sqlstate 'Y0047';
    exception when sqlstate 'Y0047' then null; end;
   end if;
   return jsonb_build_object('previa',previa,'ja_instalada',i.selo is not null,'reutilizar',aproveitar,'ativa',coalesce(i.ativo,false),
     'resumo',rpg9.aventura_resumo(p),'edicoes_ativas',(select coalesce(jsonb_agg(versao),'[]') from rpg9.conjunto_campanhas where sala_id=s.id and conjunto=k and ativo));
  end if;
  if i.ativo then return jsonb_build_object('reenvio',true,'edicao',v); end if;
  if d->>'previa' is distinct from previa then raise exception 'A campanha mudou. Confira a prévia novamente.'; end if;
  update rpg9.conjunto_campanhas set ativo=false,revisao=revisao+1 where sala_id=s.id and conjunto=k and ativo;
  if i.selo is not null then
   update rpg9.conjunto_campanhas set ativo=true,revisao=revisao+1 where sala_id=s.id and conjunto=k and versao=v;
  else
   mapa:=rpg9.conjunto_instalar(s.id,p,aproveitar);
   insert into rpg9.conjunto_campanhas(sala_id,conjunto,versao,selo,mapa) values(s.id,k,v,selo,mapa);
   insert into rpg9.conjunto_componentes
    select s.id,k,v,(mapa->>(x#>>'{dados,id}'))::uuid,x->>'tipo' from jsonb_array_elements(p->'partes') x where x->>'tipo' in ('cartas','fichas');
  end if;
 else raise exception 'Operação de conjuntos desconhecida.'; end if;
 perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true);
 return jsonb_build_object('edicao',v,'ativo',op='ativar');
end $$;

-- Gating conservador: novos vínculos estruturais, novas liberações explícitas e
-- inclusão pelo Bestiário são bloqueados. Estoques, cartas já liberadas, uso,
-- recompensas preparadas e invocações em curso ficam intocados.
do $$
declare def text; trecho text;
begin
 def:=pg_get_functiondef('rpg9.operar(uuid,text,jsonb)'::regprocedure);
 trecho:='if p_acao=''bestiario'' then';
 if strpos(def,trecho)=0 then raise exception 'Motor 46 inesperado.'; end if;
 execute replace(def,trecho,$novo$if p_acao='conjuntos' then
   s:=rpg9.acesso(p_sala,false);
   perform pg_advisory_xact_lock(hashtextextended(p_sala::text,704));
   return rpg9.conjunto_operar(s,p_dados);
 end if;
 if p_acao='bestiario' then$novo$);
 def:=pg_get_functiondef('rpg9.bestiario_operar(public.salas,jsonb)'::regprocedure);
 trecho:='if op=''inserir'' then';
 if strpos(def,trecho)=0 then raise exception 'Bestiário inesperado.'; end if;
 -- Somente modelo de origem, não fichas já inseridas. Substituição global é segura
 -- porque todas as ocorrências pertencem à mesma operação.
 execute replace(def,trecho,$novo$if op='inserir' then
    if not rpg9.conjunto_disponivel(s.id,f.id) then raise exception 'Modelo de expansão desabilitada. Habilite sua edição.'; end if;$novo$);
 def:=pg_get_functiondef('rpg9.vincular_estrutura(uuid,uuid,jsonb)'::regprocedure);
 trecho:='update rpg9.fichas set raca_id=raca, arquetipo_id=arquetipo';
 if strpos(def,trecho)=0 then raise exception 'Vínculo inesperado.'; end if;
 execute replace(def,trecho,$novo$if exists(select from rpg9.fichas f where f.sala_id=sala and f.id=ficha and
   ((raca is distinct from f.raca_id and not rpg9.conjunto_disponivel(sala,raca)) or
    (arquetipo is distinct from f.arquetipo_id and not rpg9.conjunto_disponivel(sala,arquetipo)))) then
   raise exception 'Raça ou arquétipo de expansão desabilitada.'; end if;
   update rpg9.fichas set raca_id=raca, arquetipo_id=arquetipo$novo$);
 def:=pg_get_functiondef('rpg9.definir_acesso_carta(uuid,uuid,jsonb)'::regprocedure);
 trecho:='if estado in (''bloqueada'',''automatico'') then';
 if strpos(def,trecho)=0 then raise exception 'Acesso inesperado.'; end if;
 execute replace(def,trecho,$novo$if estado in ('disponivel','equipada') and not rpg9.conjunto_disponivel(p_sala,p_carta)
  and not rpg9.ficha_tem_carta(p_sala,ficha,p_carta) then raise exception 'Carta de expansão desabilitada.'; end if;
  if estado in ('bloqueada','automatico') then$novo$);
 def:=pg_get_functiondef('rpg9.salvar_ficha(public.salas,jsonb)'::regprocedure);
 trecho:='if p_dados->>''modelo_id'' is not null then';
 if strpos(def,trecho)=0 then raise exception 'Cadastro de ficha inesperado.'; end if;
 def:=replace(def,trecho,$novo$if p_dados->>'modelo_id' is not null then
  if not rpg9.conjunto_disponivel(p_sala.id,(p_dados->>'modelo_id')::uuid) then raise exception 'Modelo de expansão desabilitada.'; end if;$novo$);
 trecho:='if v_carta = any(v_vinculos) then';
 if strpos(def,trecho)=0 then raise exception 'Cadastro de cartas na ficha inesperado.'; end if;
 execute replace(def,trecho,$novo$if not rpg9.conjunto_disponivel(p_sala.id,v_carta) and not rpg9.ficha_tem_carta(p_sala.id,v_id,v_carta) then
   raise exception 'Carta de expansão desabilitada.'; end if;
   if v_carta = any(v_vinculos) then$novo$);
 def:=pg_get_functiondef('rpg9.vincular(public.salas,jsonb)'::regprocedure);
 trecho:='if acao in (''vincular_obrigatorio'',''liberar_vinculo'') then';
 if strpos(def,trecho)=0 then raise exception 'Movimento de inventário inesperado.'; end if;
 execute replace(def,trecho,$novo$if vinculo.carta_id is null and acao in ('receber','preparar') and
   not rpg9.conjunto_disponivel(p_sala.id,carta.id) and not rpg9.ficha_tem_carta(p_sala.id,ficha.id,carta.id) then
    raise exception 'Carta de expansão desabilitada.'; end if;
 if acao in ('vincular_obrigatorio','liberar_vinculo') then$novo$);
 def:=pg_get_functiondef('rpg9.ficha_tem_carta(uuid,uuid,uuid)'::regprocedure);
 trecho:='and c.inicial';
 if strpos(def,trecho)=0 then raise exception 'Formação inesperada.'; end if;
 execute replace(def,trecho,'and c.inicial and rpg9.conjunto_disponivel(p_sala,p_carta)');
 def:=pg_get_functiondef('rpg9.entregue(uuid,uuid)'::regprocedure);
 trecho:='id=p_carta and inicial';
 if strpos(def,trecho)=0 then raise exception 'Visibilidade inesperada.'; end if;
 execute replace(def,trecho,'id=p_carta and inicial and rpg9.conjunto_disponivel(p_sala,p_carta)');
end $$;
revoke all on function rpg9.conjunto_capturar(uuid,jsonb),rpg9.conjunto_meta(jsonb),rpg9.conjunto_disponivel(uuid,uuid),
 rpg9.conjunto_instalar(uuid,jsonb,boolean),rpg9.conjunto_operar(public.salas,jsonb) from public,anon,authenticated;
