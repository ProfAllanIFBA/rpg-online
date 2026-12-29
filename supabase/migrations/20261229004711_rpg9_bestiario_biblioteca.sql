-- Etapa 46: biblioteca sobre fichas/cartas existentes, sem novo motor de regras.
create table rpg9.bestiario_estruturas (
 carta_id uuid primary key references rpg9.cartas(id) on delete cascade,
 sala_id uuid not null,
 foreign key(sala_id,carta_id) references rpg9.cartas(sala_id,id) on delete cascade
);
alter table rpg9.bestiario_estruturas enable row level security;
revoke all on rpg9.bestiario_estruturas from public,anon,authenticated;
create table rpg9.bestiario_config (
 ficha_id uuid primary key references rpg9.fichas(id) on delete cascade,
 sala_id uuid not null,
 grupo text not null default '' check(length(grupo)<=80),
 imagem text check(octet_length(imagem)<=240000 and imagem ~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}$'),
 fases jsonb not null default '[]',
 automatica boolean not null default true,
 efeitos jsonb not null default '[]',
 foreign key(sala_id,ficha_id) references rpg9.fichas(sala_id,id) on delete cascade
);
create table rpg9.bestiario_lotes (
 sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
 pedido uuid not null, dados jsonb not null, resultado jsonb not null,
 primary key(sala_id,pedido)
);
create table rpg9.bestiario_instancias (
 ficha_id uuid primary key references rpg9.fichas(id) on delete cascade,
 sala_id uuid not null, modelo_id uuid not null, revisao_modelo integer not null,
 pedido uuid not null, imagem text,
 foreign key(sala_id,ficha_id) references rpg9.fichas(sala_id,id) on delete cascade
);
alter table rpg9.bestiario_config enable row level security;
alter table rpg9.bestiario_lotes enable row level security;
alter table rpg9.bestiario_instancias enable row level security;
revoke all on rpg9.bestiario_config,rpg9.bestiario_lotes,rpg9.bestiario_instancias from public,anon,authenticated;

-- Os modelos não participam do jogo: nenhum gatilho de vínculo ao montar uma ficha modelo.
do $$
declare d text;
begin
 d:=pg_get_functiondef('rpg9.gatilhos_estrutura()'::regprocedure);
 execute replace(d,'begin','begin
    if new.tipo=''modelo'' then return null; end if;');
 d:=pg_get_functiondef('rpg9.gatilho_equipamento()'::regprocedure);
 execute replace(d,'begin','begin
    if exists(select from rpg9.fichas where id=coalesce(new.ficha_id,old.ficha_id) and tipo=''modelo'') then return null; end if;');
 d:=pg_get_functiondef('rpg9.vincular_estrutura(uuid,uuid,jsonb)'::regprocedure);
 execute replace(d,'and tipo<>''modelo'' and revisao','and revisao');
 d:=pg_get_functiondef('rpg9.salvar_ficha(public.salas,jsonb)'::regprocedure);
 execute replace(d,'coalesce(v_ficha.tipo,v_tipo)<>''npc''','coalesce(v_ficha.tipo,v_tipo) not in (''npc'',''modelo'')');
 d:=pg_get_functiondef('rpg9.estruturas_visiveis(uuid,boolean)'::regprocedure);
 execute replace(d,'''estrutural'',m.estrutural','''estrutural'',m.estrutural,''bestiario_copia'',exists(select from rpg9.bestiario_estruturas b where b.carta_id=m.id)');
 d:=pg_get_functiondef('rpg9.salvar_estrutura(uuid,jsonb)'::regprocedure);
 execute replace(d,'begin','begin
    if exists(select from rpg9.bestiario_estruturas where sala_id=sala and carta_id in (carta,pai)) then
        raise exception ''Cópia estrutural de instância: duplique a carta no catálogo para criar uma nova regra.'';
    end if;');
end $$;

-- Gera IDs próprios para o modelo e suas ações. As regras completas e os passivos
-- usam a mesma representação que o motor já consulta. Cópias de lote ficam fora do catálogo.
create function rpg9.bestiario_clonar_estrutura(s uuid, raiz uuid, congelar boolean, nome_novo text default null)
returns jsonb language plpgsql set search_path='' as $$
declare a rpg9.cartas; h rpg9.cartas; novo uuid; idh uuid; m jsonb:='{}'; dados jsonb;
begin
 if raiz is null then return m; end if;
 select * into strict a from rpg9.cartas where sala_id=s and id=raiz and estrutural in ('raca','arquetipo');
 dados:=jsonb_build_object('estrutural',a.estrutural,'nome',coalesce(nome_novo,a.nome),'texto',a.texto,
 'uso',a.uso,'efeito_equipado',coalesce((select ajustes->'modificador' from rpg9.efeitos where sala_id=s and carta_id=a.id and not fim_manual),'{}'));
 novo:=rpg9.salvar_estrutura(s,dados);
 m:=jsonb_build_object(a.id::text,novo);
 for h in select * from rpg9.cartas where sala_id=s and origem_estrutural=a.id order by id loop
  dados:=(to_jsonb(h)-array['id','codigo','revisao','sala_id','origem_estrutural','bestiario_copia'])||jsonb_build_object('origem_estrutural',novo);
  idh:=rpg9.salvar_estrutura(s,dados);
  update rpg9.cartas set tatica=h.tatica,imagem=h.imagem,miniatura=h.miniatura where id=idh;
  if congelar then insert into rpg9.bestiario_estruturas values(idh,s); end if;
  insert into rpg9.regras_invocacao(sala_id,carta_id,modelo_id,especie,controle,unidade,quantidade,ativa,revisao)
   select sala_id,idh,modelo_id,especie,controle,unidade,quantidade,ativa,1 from rpg9.regras_invocacao where sala_id=s and carta_id=h.id;
  m:=m||jsonb_build_object(h.id::text,idh);
 end loop;
 update rpg9.cartas set imagem=a.imagem,miniatura=a.miniatura where id=novo;
 if congelar then insert into rpg9.bestiario_estruturas values(novo,s); end if;
 return m;
end $$;

create function rpg9.bestiario_remap(d jsonb,m jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare k text; v text; t text:=d::text;
begin
 for k,v in select key,value from jsonb_each_text(m) loop
   t:=replace(t,'"'||k||'"','"'||v||'"');
 end loop;
 return t::jsonb;
end $$;

-- Configuração de efeitos próprios, sem alvo ou origem fornecidos pelo cliente.
create function rpg9.bestiario_validar_efeitos(d jsonb) returns void language plpgsql set search_path='' as $$
declare e jsonb;
begin
 if jsonb_typeof(d) is distinct from 'array' or jsonb_array_length(d)>12 then raise exception 'Configure até 12 efeitos iniciais.'; end if;
 for e in select value from jsonb_array_elements(d) loop
  if jsonb_typeof(e) is distinct from 'object' or e-array['titulo','texto','duracao','duracao_unidade','publico','ajustes','restricoes','etiquetas']<>'{}'
     or coalesce(length(btrim(e->>'titulo')),0) not between 1 and 80 or coalesce(length(e->>'texto'),0)>2000
     or jsonb_typeof(e->'publico') is distinct from 'boolean' then raise exception 'Revise os campos do efeito inicial.'; end if;
  perform rpg9.validar_tempo_efeito(e);
  perform rpg9.validar_ajustes(coalesce(e->'ajustes','{}'),false);
  perform rpg9.validar_restricoes(coalesce(e->'restricoes','{}'));
  perform rpg9.validar_etiquetas(nullif(e->'etiquetas','[]'));
 end loop;
end $$;

create function rpg9.bestiario_operar(s public.salas,d jsonb) returns jsonb language plpgsql set search_path='' as $$
declare op text:=d->>'op'; f rpg9.fichas; cfg rpg9.bestiario_config; c rpg9.cenas; novo uuid;
   pedido uuid:=(d->>'pedido')::uuid; lote rpg9.bestiario_lotes;
   nomes jsonb:='[]'; ids jsonb:='[]'; mapa jsonb:='{}'; fases jsonb; efeito jsonb;
   n int; i int; nome text; ficha_nova rpg9.fichas; perfil rpg9.comportamentos_npc;
   a jsonb; x int; y int; pos int; tipo_novo text;
begin
 if s.modo<>'rpg9' or s.mestre_id is distinct from auth.uid() or auth.uid() is null then
   raise insufficient_privilege using message='Biblioteca reservada ao mestre RPG 9.';
 end if;
 if op='listar' then
   return jsonb_build_object('modelos',coalesce((select jsonb_agg(jsonb_build_object('ficha_id',f1.id,'grupo',coalesce(b.grupo,''),
     'tem_imagem',b.imagem is not null,'fases',coalesce(b.fases,'[]'),'automatica',coalesce(b.automatica,true),'efeitos',coalesce(b.efeitos,'[]'),
     'comportamento',(select to_jsonb(p)-'ficha_id' from rpg9.comportamentos_npc p where p.ficha_id=f1.id)) order by f1.nome,f1.id)
    from rpg9.fichas f1 left join rpg9.bestiario_config b on b.ficha_id=f1.id where f1.sala_id=s.id and f1.tipo='modelo'),'[]'));
 end if;
 if op='imagem' then
   return jsonb_build_object('imagem',coalesce((select imagem from rpg9.bestiario_config where sala_id=s.id and ficha_id=(d->>'ficha_id')::uuid),
      (select imagem from rpg9.bestiario_instancias where sala_id=s.id and ficha_id=(d->>'ficha_id')::uuid)));
 end if;
 if pedido is null then raise exception 'Identifique o pedido.'; end if;
 select * into lote from rpg9.bestiario_lotes where sala_id=s.id and bestiario_lotes.pedido=bestiario_operar.pedido;
 if found then
   if lote.dados<>d then raise exception 'Este pedido já foi utilizado com outros dados.'; end if;
   return lote.resultado||'{"reenvio":true}'::jsonb;
 end if;
 if op='duplicar_estrutura' then
   mapa:=rpg9.bestiario_clonar_estrutura(s.id,(d->>'estrutura_id')::uuid,false,nullif(btrim(d->>'nome'),''));
   if mapa='{}' then raise exception 'Escolha uma carta estrutural.'; end if;
   a:=jsonb_build_object('id',mapa->(d->>'estrutura_id'));
 else
  select * into f from rpg9.fichas where sala_id=s.id and id=(d->>'ficha_id')::uuid for update;
  if not found or f.revisao is distinct from (d->>'revisao')::int then raise exception 'A ficha mudou. Reabra a biblioteca.'; end if;
  select * into cfg from rpg9.bestiario_config where ficha_id=f.id;
  if op<>'capturar' and f.tipo<>'modelo' then raise exception 'Escolha um modelo da biblioteca.'; end if;
  if op='configurar' then
   fases:=coalesce(d->'fases',cfg.fases,'[]');
   if fases<>'[]' then perform rpg9.validar_fases(f,fases,coalesce(cfg.fases,'[]')); end if;
   perform rpg9.bestiario_validar_efeitos(coalesce(d->'efeitos',cfg.efeitos,'[]'));
   if d?'automatica' and jsonb_typeof(d->'automatica') is distinct from 'boolean' then raise exception 'Escolha a automação.'; end if;
   insert into rpg9.bestiario_config(ficha_id,sala_id,grupo,imagem,fases,automatica,efeitos)
   values(f.id,s.id,coalesce(d->>'grupo',cfg.grupo,''),case when d?'imagem' then d->>'imagem' else cfg.imagem end,
    fases,coalesce((d->>'automatica')::boolean,cfg.automatica,true),coalesce(d->'efeitos',cfg.efeitos,'[]'))
   on conflict(ficha_id) do update set grupo=excluded.grupo,imagem=excluded.imagem,fases=excluded.fases,automatica=excluded.automatica,efeitos=excluded.efeitos;
   if d?'comportamento' then
     perform rpg9.salvar_comportamento(f,(d->'comportamento')||jsonb_build_object('revisao',f.revisao));
   else update rpg9.fichas set revisao=revisao+1 where id=f.id; end if;
   a:='{}';
  elsif op in ('duplicar','capturar','inserir') then
   nome:=btrim(coalesce(d->>'nome',f.nome));
   if length(nome) not between 1 and 80 then raise exception 'Informe o nome (até 80 caracteres).'; end if;
   n:=case when op='inserir' then (d->>'quantidade')::int else 1 end;
   if n is null or n not between 1 and 20 then raise exception 'Insira de 1 a 20 exemplares.'; end if;
   if op='inserir' then
    if (d->>'cena_id')::uuid is distinct from rpg9.cena_atual() or (d->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(s.id) then raise exception 'A cena ou sessão mudou.'; end if;
    select * into c from rpg9.cenas where sala_id=s.id and id=rpg9.cena_atual() and estado='aberta'
     and sessao_id is not distinct from rpg9.sessao_ativa(s.id) for update;
    if not found then raise exception 'Abra uma cena ativa antes de inserir exemplares.'; end if;
    mapa:=rpg9.bestiario_clonar_estrutura(s.id,f.raca_id,true)||rpg9.bestiario_clonar_estrutura(s.id,f.arquetipo_id,true);
   end if;
   tipo_novo:=case when op='inserir' then 'npc' else 'modelo' end;
   select * into perfil from rpg9.comportamentos_npc where ficha_id=f.id;
   fases:=coalesce(cfg.fases,(select h.fases from rpg9.chefes h where h.ficha_id=f.id),'[]');
   for i in 1..n loop
    novo:=gen_random_uuid();
    insert into rpg9.fichas(id,sala_id,tipo,nome,nivel,atributos,atuais,forcas,pa,pa_turno,pa_turno_manual,
      formacao_confirmada,notas,itens_livres,raca_id,arquetipo_id,afinidades,anatomia,modelo_tipo,nome_mapa)
    values(novo,s.id,tipo_novo,case when n>1 then left(nome,76)||' '||i else nome end,
      f.nivel,f.atributos,f.atuais,f.forcas,f.pa,f.pa_turno,f.pa_turno_manual,true,f.notas,f.itens_livres,
      case when op<>'inserir' then f.raca_id end,case when op<>'inserir' then f.arquetipo_id end,
      f.afinidades,f.anatomia,case when f.tipo='modelo' then f.modelo_tipo when f.tipo='jogador' then 'jogador' else 'npc' end,
      case when tipo_novo='npc' and n=1 then f.nome_mapa end);
    if op='inserir' then
     -- posições distintas, sem deslocar o elenco existente.
     select p into pos from generate_series(0,399) p where not exists(select from rpg9.elenco e where e.cena_id=c.id
        and abs(e.x-(250+(p%20)*500))<150 and abs(e.y-(250+(p/20)*500))<150) order by p limit 1;
     if pos is null then raise exception 'Não há posição inicial livre; organize o elenco.'; end if;
     x:=250+(pos%20)*500; y:=250+(pos/20)*500;
     insert into rpg9.elenco(sala_id,cena_id,ficha_id,x,y,participa,visivel) values(s.id,c.id,novo,x,y,true,true);
    end if;
    insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte,pronta_turno,estrutura_atual,desgaste,descartada,empunhada,quantidade,vinculo_obrigatorio,excecao_equipamento)
     select s.id,novo,v.carta_id,v.no_monte,greatest(0,v.pronta_turno-f.passo+1),v.estrutura_atual,v.desgaste,v.descartada,v.empunhada,v.quantidade,v.vinculo_obrigatorio,v.excecao_equipamento
     from rpg9.vinculos v where v.sala_id=s.id and v.ficha_id=f.id;
    if op='inserir' then
     insert into rpg9.destinos_carta(sala_id,ficha_id,carta_id) select s.id,novo,v.carta_id from rpg9.vinculos v where v.ficha_id=novo on conflict do nothing;
    end if;
    if op='inserir' then
     update rpg9.fichas set raca_id=coalesce((mapa->>f.raca_id::text)::uuid,f.raca_id),arquetipo_id=coalesce((mapa->>f.arquetipo_id::text)::uuid,f.arquetipo_id)
      where id=novo;
    end if;
    if perfil.ficha_id is not null then
     insert into rpg9.comportamentos_npc(ficha_id,ativo,defesa,regras) values(novo,perfil.ativo,perfil.defesa,rpg9.bestiario_remap(perfil.regras,mapa));
    end if;
    insert into rpg9.espolios(ficha_id,sala_id,itens) select novo,s.id,e.itens from rpg9.espolios e where e.ficha_id=f.id and e.sala_id=s.id;
    perform rpg9.conferir_cartas(s.id,novo);
    if op='inserir' then
     insert into rpg9.bestiario_instancias(ficha_id,sala_id,modelo_id,revisao_modelo,pedido,imagem) values(novo,s.id,f.id,f.revisao,pedido,cfg.imagem);
     if fases<>'[]' then
      select * into ficha_nova from rpg9.fichas where id=novo;
      perform rpg9.validar_fases(ficha_nova,rpg9.bestiario_remap(fases,mapa),rpg9.bestiario_remap(fases,mapa));
      insert into rpg9.chefes(sala_id,cena_id,ficha_id,fases,atual,automatica,revisao)
       values(s.id,c.id,novo,rpg9.bestiario_remap(fases,mapa),1,coalesce(cfg.automatica,true),0);
      perform rpg9.aplicar_fase(novo,1,'configuração inicial',null,true);
     end if;
     for efeito in select value from jsonb_array_elements(coalesce(cfg.efeitos,'[]')) loop
      perform rpg9.controlar_efeito(s.id,'efeito',efeito||jsonb_build_object('alvos',jsonb_build_array(novo)));
     end loop;
    else
     insert into rpg9.bestiario_config(ficha_id,sala_id,grupo,imagem,fases,automatica,efeitos)
     values(novo,s.id,coalesce(cfg.grupo,''),coalesce(cfg.imagem,(select imagem from rpg9.bestiario_instancias where ficha_id=f.id)),
      fases,coalesce(cfg.automatica,(select automatica from rpg9.chefes where ficha_id=f.id),true),coalesce(cfg.efeitos,'[]'));
    end if;
    ids:=ids||jsonb_build_array(novo);
   end loop;
   if op='inserir' then update rpg9.cenas set revisao=revisao+1 where id=c.id; perform rpg9.notificar_cena(s.id); end if;
   a:=jsonb_build_object('ids',ids,'id',ids->0);
  else raise exception 'Operação de biblioteca desconhecida.'; end if;
 end if;
 insert into rpg9.bestiario_lotes values(s.id,pedido,d,a);
 perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true);
 return a;
end $$;

revoke all on function rpg9.bestiario_clonar_estrutura(uuid,uuid,boolean,text),
 rpg9.bestiario_remap(jsonb,jsonb),rpg9.bestiario_validar_efeitos(jsonb),rpg9.bestiario_operar(public.salas,jsonb) from public,anon,authenticated;

-- Mesmos limites de autorização, serialização e trilha de operações das etapas 43–45.
do $$
declare def text; trecho text:='if p_acao<>''improvisacao'' then';
begin
 def:=pg_get_functiondef('rpg9.operar(uuid,text,jsonb)'::regprocedure);
 if strpos(def,trecho)=0 then raise exception 'Motor 45 inesperado.'; end if;
 execute replace(def,trecho,$novo$if p_acao='bestiario' then
   s:=rpg9.acesso(p_sala,coalesce(p_dados->>'op','') not in ('listar','imagem'));
   if p_dados->>'op' not in ('listar','imagem') then
     perform pg_advisory_xact_lock(hashtextextended(p_sala::text,704));
     perform set_config('rpg9.grupo44',gen_random_uuid()::text,true);
     perform set_config('rpg9.comando44','bestiario',true);
   end if;
   res:=rpg9.bestiario_operar(s,p_dados);
   perform set_config('rpg9.grupo44','',true); perform set_config('rpg9.comando44','',true);
   return res;
 end if;
 if p_acao<>'improvisacao' then$novo$);
end $$;
