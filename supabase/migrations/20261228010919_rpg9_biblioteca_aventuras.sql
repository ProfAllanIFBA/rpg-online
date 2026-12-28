-- Etapa 40. Uma biblioteca privada por mestre, independente da vida das salas.
create table rpg9.aventuras (
 id uuid primary key default gen_random_uuid(),
 autor uuid not null references auth.users on delete cascade,
 nome text not null check(length(btrim(nome)) between 1 and 100),
 pasta text not null check(length(pasta)<=60),
 revisao integer not null default 1,
 conteudo jsonb not null, resumo jsonb not null, selo text not null
);
create index aventuras_autor on rpg9.aventuras(autor,pasta,nome);
-- O registro preserva a validade das exportações antigas sem guardar outra cópia.
create table rpg9.aventura_edicoes (selo text primary key);
create table rpg9.aventura_instancias (
 sala_id uuid references rpg9.mesas on delete cascade, pedido uuid not null,
 selo text not null, prefixo text not null, mapa jsonb not null,
 criada timestamptz not null default now(), primary key(sala_id,pedido),
 unique(sala_id,selo,prefixo)
);
create table rpg9.aventura_arquivos (
 id uuid primary key, sala_id uuid not null references rpg9.mesas on delete cascade,
 dados text not null
);
create index aventura_arquivos_sala on rpg9.aventura_arquivos(sala_id);
alter table rpg9.aventuras enable row level security;
alter table rpg9.aventura_edicoes enable row level security;
alter table rpg9.aventura_instancias enable row level security;
alter table rpg9.aventura_arquivos enable row level security;
revoke all on rpg9.aventuras,rpg9.aventura_edicoes,rpg9.aventura_instancias,rpg9.aventura_arquivos from public,anon,authenticated;

-- Projeção explícita. Os campos de execução voltam aos defaults das tabelas.
-- "pai" inclui componentes inseparáveis quando se seleciona o proprietário.
create view rpg9.aventura_origens(sala,tipo,chave,pai,titulo,dados) with (security_invoker=true) as
select a.sala_id,'categorias_cartas',a.id::text,null::text,a.nome::text,
 jsonb_build_object('id',a.id,'nome',a.nome)
 from rpg9.categorias_cartas a
union all
select a.sala_id,case when a.basica then 'basicas' else 'cartas' end,a.id::text,a.origem_estrutural::text,a.nome::text,
 jsonb_build_object('id',a.id,'nome',a.nome,'tipo',a.tipo,'texto',a.texto,
   'pa',a.pa,'faixas',a.faixas,'atributo',a.atributo,'imagem',a.imagem,
   'limite_uso',a.limite_uso,'max_usos_turno',a.max_usos_turno,'max_usos_cena',a.max_usos_cena,'categoria_id',a.categoria_id,
   'subtitulo',a.subtitulo,'alvo',a.alvo,'duracao',a.duracao,'rolar_acerto',a.rolar_acerto,
   'atributo_acerto',a.atributo_acerto,'bonus_acerto',a.bonus_acerto,'nivel_acerto',a.nivel_acerto,'bonus_efeito',a.bonus_efeito,
   'nivel_efeito',a.nivel_efeito,'resultado_efeito',a.resultado_efeito,'miniatura',a.miniatura,'uso',a.uso,
   'inicial',a.inicial,'estrutural',a.estrutural,'origem_estrutural',a.origem_estrutural,'defesa_estrutural',a.defesa_estrutural,'tatica',a.tatica)
 from rpg9.cartas a
union all
select a.sala_id,'raridades_itens',a.id::text,null::text,a.nome::text,
 jsonb_build_object('id',a.id,'nome',a.nome,'ordem',a.ordem)
 from rpg9.raridades_itens a
union all
select a.sala_id,'identificacao_itens',null::text,a.carta_id::text,null::text,
 jsonb_build_object('carta_id',a.carta_id,'raridade_id',a.raridade_id,'nome_real',a.nome_real,'parcial',a.parcial,
   'completo',a.completo,'atributo',a.atributo,'nd_parcial',a.nd_parcial,'nd_completo',a.nd_completo,
   'ocultar_vinculo',a.ocultar_vinculo,'ocultar_passivo',a.ocultar_passivo)
 from rpg9.identificacao_itens a
union all
select a.sala_id,'arvore_nos',a.id::text,a.carta_id::text,null::text,
 jsonb_build_object('id',a.id,'carta_id',a.carta_id,'arvore',a.arvore,'ramo',a.ramo,
   'ordem',a.ordem,'nivel',a.nivel,'atributos',a.atributos,'dependencias',a.dependencias,
   'cartas',a.cartas,'ativa',a.ativa)
 from rpg9.arvore_nos a
union all
select a.sala_id,'fichas',a.id::text,null::text,a.nome::text,
 jsonb_build_object('id',a.id,'tipo',a.tipo,'nome',a.nome,'nivel',a.nivel,
   'atributos',a.atributos,'forcas',(select jsonb_object_agg(key,value-'atual') from jsonb_each(a.forcas)),'pa_turno',a.pa_turno,'notas',a.notas,
   'formacao_confirmada',a.formacao_confirmada,'pa_turno_manual',a.pa_turno_manual,'itens_livres',a.itens_livres,'raca_id',a.raca_id,
   'arquetipo_id',a.arquetipo_id,'afinidades',a.afinidades,'anatomia',a.anatomia,'modelo_tipo',a.modelo_tipo,
   'nome_mapa',a.nome_mapa)
 from rpg9.fichas a where (a.tipo='npc' or (a.tipo='modelo' and a.modelo_tipo<>'jogador')) and not exists(select from rpg9.invocacoes i where i.ficha_id=a.id)
union all
select a.sala_id,'vinculos',null::text,a.ficha_id::text,null::text,
 jsonb_build_object('ficha_id',a.ficha_id,'carta_id',a.carta_id,'no_monte',a.no_monte,'empunhada',a.empunhada,
   'quantidade',a.quantidade,'vinculo_obrigatorio',a.vinculo_obrigatorio,'excecao_equipamento',a.excecao_equipamento)
 from rpg9.vinculos a where a.quantidade>0
union all
select b.sala_id,'comportamentos_npc',null::text,a.ficha_id::text,null::text,
 jsonb_build_object('ficha_id',a.ficha_id,'ativo',a.ativo,'defesa',a.defesa,'regras',a.regras)
 from rpg9.comportamentos_npc a join rpg9.fichas b on b.id=a.ficha_id
union all
select a.sala_id,'espolios',null::text,a.ficha_id::text,null::text,
 jsonb_build_object('ficha_id',a.ficha_id,'itens',a.itens)
 from rpg9.espolios a
union all
select a.sala_id,'cenas',a.id::text,null::text,a.nome::text,
 jsonb_build_object('id',a.id,'nome',a.nome,'tatica',a.tatica,'turnos_ativos',a.turnos_ativos)
 from rpg9.cenas a
union all
select a.sala_id,'elenco',null::text,a.cena_id::text,null::text,
 jsonb_build_object('cena_id',a.cena_id,'ficha_id',a.ficha_id,'participa',a.participa,'visivel',a.visivel,
   'x',a.x,'y',a.y)
 from rpg9.elenco a where a.participa and exists(select from rpg9.fichas f where f.id=a.ficha_id and f.tipo='npc') and not exists(select from rpg9.invocacoes i where i.ficha_id=a.ficha_id)
union all
select a.sala_id,'chefes',null::text,a.cena_id::text,null::text,
 jsonb_build_object('cena_id',a.cena_id,'ficha_id',a.ficha_id,'fases',a.fases,'automatica',a.automatica)
 from rpg9.chefes a
union all
select b.sala_id,'ambientacoes',null::text,a.cena_id::text,null::text,
 jsonb_build_object('cena_id',a.cena_id,'modo',a.modo,'descricao',a.descricao,'descricao_visivel',a.descricao_visivel)
 from rpg9.ambientacoes a join rpg9.cenas b on b.id=a.cena_id
union all
select b.sala_id,'ambientes',a.id::text,a.cena_id::text,a.nome::text,
 jsonb_build_object('id',a.id,'cena_id',a.cena_id,'nome',a.nome,'descricao',a.descricao,
   'fundo',a.fundo,'mundo_bloqueado',a.mundo_bloqueado)
 from rpg9.ambientes a join rpg9.cenas b on b.id=a.cena_id
union all
select b.sala_id,'exploracoes',null::text,a.cena_id::text,null::text,
 jsonb_build_object('cena_id',a.cena_id,'entrada',a.entrada)
 from rpg9.exploracoes a join rpg9.cenas b on b.id=a.cena_id
union all
select b.sala_id,'saidas',a.id::text,a.cena_id::text,a.nome::text,
 jsonb_build_object('id',a.id,'cena_id',a.cena_id,'origem',a.origem,'destino',a.destino,
   'nome',a.nome,'visivel',a.visivel,'mundo_bloqueado',a.mundo_bloqueado)
 from rpg9.saidas a join rpg9.cenas b on b.id=a.cena_id
union all
select a.sala_id,'objetos_cena',a.id::text,a.cena_id::text,a.nome::text,
 jsonb_build_object('id',a.id,'cena_id',a.cena_id,'nome',a.nome,'tipo',a.tipo,
   'x',a.x,'y',a.y,'raio',a.raio,'solucoes',a.solucoes,
   'sucesso',a.sucesso,'falha',a.falha,'itens',a.itens)
 from rpg9.objetos_cena a where a.cena_id is not null
union all
select a.sala_id,'propriedades',a.id::text,a.cena_id::text,null::text,
 jsonb_build_object('id',a.id,'cena_id',a.cena_id,'objeto_id',a.objeto_id,'regiao',a.regiao,
   'etiqueta',a.etiqueta,'publico',a.publico)
 from rpg9.propriedades a where a.cena_id is not null
union all
select b.sala_id,'inspecoes',a.id::text,a.cena_id::text,a.nome::text,
 jsonb_build_object('id',a.id,'cena_id',a.cena_id,'ambiente',a.ambiente,'nome',a.nome,
   'descricao',a.descricao,'x',a.x,'y',a.y,'objeto_id',a.objeto_id)
 from rpg9.inspecoes a join rpg9.cenas b on b.id=a.cena_id
union all
select b.sala_id,'segredos',a.id::text,a.cena_id::text,a.nome::text,
 jsonb_build_object('id',a.id,'cena_id',a.cena_id,'tipo',a.tipo,'saida_id',a.saida_id,
   'ponto_id',a.ponto_id,'objeto_id',a.objeto_id,'ambiente_id',a.ambiente_id,'nome',a.nome,
   'descricao',a.descricao,'metodo',a.metodo,'publico',a.publico,'atributo',a.atributo,
   'nd',a.nd,'carta_id',a.carta_id)
 from rpg9.segredos a join rpg9.cenas b on b.id=a.cena_id
union all
select b.sala_id,'dialogos',a.id::text,a.cena_id::text,left(a.enunciado,70)::text,
 jsonb_build_object('id',a.id,'cena_id',a.cena_id,'npc_id',a.npc_id,'interlocutor',a.interlocutor,
   'enunciado',a.enunciado,'opcoes',a.opcoes)
 from rpg9.dialogos a join rpg9.cenas b on b.id=a.cena_id
union all
select a.sala_id,'localidades',a.id::text,null::text,a.nome::text,
 jsonb_build_object('id',a.id,'nome',a.nome,'descricao',a.descricao,'x',a.x,
   'y',a.y,'cena_id',a.cena_id)
 from rpg9.localidades a
union all
select a.sala_id,'rotas_mundi',a.id::text,null::text,a.nome::text,
 jsonb_build_object('id',a.id,'nome',a.nome,'origem_id',a.origem_id,'destino_id',a.destino_id,
   'duracao',a.duracao,'unidade',a.unidade,'ida_e_volta',a.ida_e_volta,'itens',a.itens,
   'encontro_id',a.encontro_id,'mundo_bloqueado',a.mundo_bloqueado)
 from rpg9.rotas_mundi a
union all
select a.sala_id,'diario',a.id::text,null::text,a.titulo::text,
 jsonb_build_object('id',a.id,'tipo',a.tipo,'titulo',a.titulo,'descricao',a.descricao,
   'requisitos',a.requisitos,'meta',a.meta,'proximo_id',a.proximo_id,'fonte_tipo',a.fonte_tipo,
   'fonte_id',a.fonte_id,'opcao_id',a.opcao_id,'desfecho',a.desfecho,'avanco',a.avanco,
   'itens',a.itens,'mundo_bloqueado',a.mundo_bloqueado)
 from rpg9.diario a
union all
select a.sala_id,'eventos_preparados',a.id::text,null::text,a.nome::text,
 jsonb_build_object('id',a.id,'nome',a.nome,'notas',a.notas,'relato',a.relato,
   'elenco',a.elenco,'ativo',a.ativo)
 from rpg9.eventos_preparados a
union all
select a.sala_id,'tabelas_encontros',a.id::text,a.local_id::text,a.nome::text,
 jsonb_build_object('id',a.id,'local_id',a.local_id,'nome',a.nome,'inicio',a.inicio,
   'fim',a.fim,'intervalo',a.intervalo,'relogio',a.relogio,'viagem',a.viagem,
   'ativa',a.ativa,'entradas',a.entradas)
 from rpg9.tabelas_encontros a
union all
select a.sala_id,'reputacao_entidades',a.id::text,null::text,a.nome::text,
 jsonb_build_object('id',a.id,'tipo',a.tipo,'alvo_id',a.alvo_id,'nome',a.nome,
   'minimo',a.minimo,'maximo',a.maximo,'inicial',a.inicial,'categorias',a.categorias)
 from rpg9.reputacao_entidades a
union all
select a.sala_id,'reputacao_relacoes',a.id::text,a.entidade_id::text,null::text,
 jsonb_build_object('id',a.id,'entidade_id',a.entidade_id,'valor',b.inicial)
 from rpg9.reputacao_relacoes a join rpg9.reputacao_entidades b on b.sala_id=a.sala_id and b.id=a.entidade_id where a.ficha_id is null
union all
select a.sala_id,'reputacao_regras',a.id::text,a.entidade_id::text,null::text,
 jsonb_build_object('id',a.id,'entidade_id',a.entidade_id,'tipo',a.tipo,'alvo_id',a.alvo_id,
   'opcao_id',a.opcao_id,'minimo',a.minimo,'maximo',a.maximo,'compra_pct',a.compra_pct,
   'venda_pct',a.venda_pct,'prioridade',a.prioridade,'delta',a.delta,'coletivo',a.coletivo,
   'sucesso',a.sucesso,'ativa',a.ativa)
 from rpg9.reputacao_regras a where a.destinatario_id is null
union all
select a.sala_id,'regras_invocacao',null,a.carta_id::text,null,
 jsonb_build_object('carta_id',a.carta_id,'modelo_id',a.modelo_id,'especie',a.especie,'controle',a.controle,
   'unidade',a.unidade,'quantidade',a.quantidade,'ativa',a.ativa)
 from rpg9.regras_invocacao a
union all
select a.sala_id,'comercio_mercadores',a.id::text,null,a.nome,
 jsonb_build_object('id',a.id,'nome',a.nome,'condicoes',a.condicoes,'aprovar',a.aprovar)
 from rpg9.comercio_mercadores a
union all
select a.sala_id,'comercio_moedas',a.id::text,null,a.nome,
 jsonb_build_object('id',a.id,'nome',a.nome,'ativa',false)
 from rpg9.comercio_moedas a
union all
select a.sala_id,'comercio_estoques',null,a.mercador_id::text,null,
 jsonb_build_object('mercador_id',a.mercador_id,'carta_id',a.carta_id,'moeda_id',a.moeda_id,
   'quantidade',a.quantidade,'compra',a.compra,'venda',a.venda,'ativo',a.ativo)
 from rpg9.comercio_estoques a
union all
select a.sala_id,'mundo_decisoes',a.id::text,null::text,a.nome::text,
 jsonb_build_object('id',a.id,'nome',a.nome,'anterior',a.anterior,'exige',a.exige,
   'opcoes',a.opcoes,'ativa',a.ativa)
 from rpg9.mundo_decisoes a
union all
select a.sala_id,'fluxos',a.id::text,a.cena_id::text,a.nome::text,
 jsonb_build_object('id',a.id,'cena_id',a.cena_id,'nome',a.nome,'grafo',a.grafo,
   'fonte',a.fonte,'ativo',a.ativo)
 from rpg9.fluxos a where a.cena_id is not null
union all
select a.sala_id,'midia',a.id::text,coalesce(a.cena_id,a.ficha_id)::text,null::text,
 jsonb_build_object('id',a.id,'cena_id',a.cena_id,'ficha_id',a.ficha_id)
 from rpg9.midia a where a.estado='ativa' and (a.cena_id is not null or a.ficha_id is not null)
union all
select b.sala_id,'ambientacao_arquivos',a.id::text,a.cena_id::text,null::text,
 jsonb_build_object('id',a.id,'cena_id',a.cena_id,'slot',a.slot,'titulo',a.titulo,
   'visivel',a.visivel)
 from rpg9.ambientacao_arquivos a join rpg9.cenas b on b.id=a.cena_id where a.estado='ativa';
revoke all on rpg9.aventura_origens from public,anon,authenticated;

-- Sem dicionário, recolhe as referências. Com dicionário, reescreve somente
-- identificadores inteiros, chaves UUID e os endereços compostos do motor.
create function rpg9.aventura_ids(j jsonb, mapa jsonb default null, campo text default '') returns jsonb
language plpgsql immutable set search_path='' as $$
declare
 uuid_re constant text:='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
 r jsonb:='[]'; e record; v jsonb; k text; partes text[]; i int; t text;
begin
 if campo in ('texto','nome','descricao','requisitos','narrativa','enunciado','titulo','relato','notas','aviso',
 'subtitulo','imagem','miniatura','positivo','negativo','interlocutor','itens_livres','valor','visual','chave') then
   return case when mapa is null then r else j end;
 end if;
 case jsonb_typeof(j)
 when 'object' then
   if mapa is not null then r:='{}'; end if;
   for e in select * from jsonb_each(j) loop
     k:=e.key;
     if k~uuid_re then
       if mapa is null then r:=r||to_jsonb(k);
       else k:=mapa->>k; end if;
     end if;
     v:=rpg9.aventura_ids(e.value,mapa,e.key);
     r:=r||case when mapa is null then v else jsonb_build_object(k,v) end;
   end loop;
 when 'array' then
   for v in select value from jsonb_array_elements(j) loop
     v:=rpg9.aventura_ids(v,mapa,campo);
     r:=r||case when mapa is null then v else jsonb_build_array(v) end;
   end loop;
 when 'string' then
   t:=j#>>'{}';
   if campo='slot' and t like 'vista-%' then t:='vista:'||substr(t,7); end if;
   partes:=string_to_array(t,':');
   if cardinality(partes)>1 and campo not in ('fonte','alvo','slot') then return case when mapa is null then r else j end; end if;
   for i in 1..cardinality(partes) loop
     k:=partes[i];
     if k~uuid_re or campo='categoria_id' then
       if mapa is null then r:=r||to_jsonb(k);
       elsif mapa?k then partes[i]:=mapa->>k;
       else raise exception 'Referência ausente em %.',campo; end if;
     end if;
   end loop;
   if mapa is not null then
     t:=array_to_string(partes,':');
     if campo='slot' and t like 'vista:%' then t:='vista-'||substr(t,7); end if;
     return to_jsonb(t);
   end if;
 else return case when mapa is null then r else j end;
 end case;
 return r;
end $$;

create function rpg9.aventura_capturar(s uuid, selecao jsonb) returns jsonb
language plpgsql stable set search_path='' as $$
declare pacote jsonb; falta text; ids text[];
begin
 if jsonb_typeof(selecao) is distinct from 'array' or jsonb_array_length(selecao) not between 1 and 500 or
   exists(select from jsonb_array_elements(selecao) x where jsonb_typeof(x)<>'string' or length(x#>>'{}')<>36) then raise exception 'Escolha de 1 a 500 componentes.'; end if;
 with recursive origem as materialized (
   select *,coalesce(chave,pai) no_id from rpg9.aventura_origens where sala=s
 ), arestas as materialized (
   select pai de,chave para from origem where pai is not null and chave is not null
   union all
   select no_id,ref from origem cross join lateral jsonb_array_elements_text(rpg9.aventura_ids(dados)) x(ref)
 ), obter(id) as (
   select value from jsonb_array_elements_text(selecao)
   union select para from arestas join obter on de=obter.id
 ), escolhidos as materialized (
   select tipo,dados,chave from origem join obter on no_id=obter.id
 ), definidos as (
   select chave id from escolhidos where chave is not null and (tipo<>'segredos' or dados->>'tipo'='informacao')
   union all select o->>'id' from escolhidos cross join lateral jsonb_array_elements(dados->'opcoes') o where tipo='dialogos'
 )
 select (select jsonb_agg(jsonb_build_object('tipo',tipo,'dados',dados) order by tipo,chave,dados::text) from escolhidos),
   (select id from obter where not exists(select from definidos d where d.id=obter.id) limit 1),
   array(select id from definidos order by id)
 into pacote,falta,ids;
 if falta is not null or pacote is null then raise exception 'Referência ausente, privada ou incompatível (%). Revise a seleção na origem.',falta; end if;
 if cardinality(ids)<>(select count(distinct x) from unnest(ids)x) then raise exception 'Identificadores ambíguos na origem.'; end if;
 if jsonb_array_length(pacote)>2000 then raise exception 'Divida a aventura em módulos menores.'; end if;
 return jsonb_build_object('formato','rpg9.aventura','versao',1,'ids',ids,'selecao',selecao,'partes',pacote);
end $$;

create function rpg9.aventura_resumo(pacote jsonb) returns jsonb language sql immutable set search_path='' as $$
 select jsonb_object_agg(tipo,qtd) from (select x->>'tipo' tipo,count(*) qtd from jsonb_array_elements(pacote->'partes')x group by 1)q
$$;

create function rpg9.aventura_selo(pacote jsonb) returns text language sql immutable set search_path='' as $$
 select encode(sha256(convert_to(pacote::text,'UTF8')),'hex')
$$;

-- A lista de tabelas e a ordem são do servidor. Nenhum nome de tabela vem do arquivo.
create function rpg9.aventura_instalar(s uuid,pacote jsonb,prefixo text) returns jsonb
language plpgsql set search_path='' as $$
declare
 ordem constant text[]:=array['categorias_cartas','cartas','raridades_itens','identificacao_itens','arvore_nos','fichas','vinculos','comportamentos_npc','espolios','cenas','elenco','chefes','ambientacoes','ambientes','exploracoes','saidas','objetos_cena','propriedades','inspecoes','segredos','dialogos','localidades','rotas_mundi','diario','eventos_preparados','tabelas_encontros','reputacao_entidades','reputacao_relacoes','reputacao_regras','regras_invocacao','comercio_moedas','comercio_mercadores','comercio_estoques','mundo_decisoes','fluxos','midia','ambientacao_arquivos'];
 mapa jsonb; linha record; t text; d jsonb; k text; colunas text; u_valor int; origem text;
 sessao uuid:=rpg9.sessao_ativa(s); faces int:=rpg9.dado_faces(s); atual bigint;
 alvo jsonb; op jsonb; caminho jsonb; u uuid; a jsonb; b jsonb;
begin
 select minuto_narrativo into strict atual from rpg9.mesas where sala_id=s;
 select jsonb_object_agg(id,gen_random_uuid()) into mapa from jsonb_array_elements_text(pacote->'ids') i(id);
 for origem in select x#>>'{dados,id}' from jsonb_array_elements(pacote->'partes')x where x->>'tipo'='categorias_cartas' loop
   mapa:=jsonb_set(mapa,array[origem],to_jsonb('av40-'||(mapa->>origem)));
 end loop;
 -- As ações básicas pertencem à mesa. Exija uma definição equivalente.
 for a in select x->'dados' from jsonb_array_elements(pacote->'partes')x where x->>'tipo'='basicas' loop
   select chave into origem from rpg9.aventura_origens where sala=s and tipo='basicas' and dados-array['id','categoria_id']=a-array['id','categoria_id'] order by chave limit 1;
   if origem is null then raise exception 'Ação básica incompatível ou ausente: %',a->>'nome'; end if;
   mapa:=jsonb_set(mapa,array[a->>'id'],to_jsonb(origem));
 end loop;
 -- UUID v8 distingue arquivos incorporados de objetos v4 do Storage.
 for origem in select x#>>'{dados,id}' from jsonb_array_elements(pacote->'partes')x where x->>'tipo' in ('midia','ambientacao_arquivos') loop
   mapa:=jsonb_set(mapa,array[origem],to_jsonb(overlay(mapa->>origem placing '8' from 15 for 1)));
 end loop;
 for linha in select x->>'tipo' tipo,x->'dados' dados from jsonb_array_elements(pacote->'partes')x
    order by array_position(ordem,x->>'tipo'), x#>>'{dados,origem_estrutural}' nulls first
 loop
   t:=linha.tipo;
   if t='basicas' then continue; end if;
   if array_position(ordem,t) is null then raise exception 'Componente desconhecido.'; end if;
   d:=rpg9.aventura_ids(linha.dados,mapa);
   if t='categorias_cartas' then d:=jsonb_set(d,'{id}',mapa->(linha.dados->>'id')); end if;
   if t='cartas' then d:=d-'inicial'; end if; -- nunca distribuir por formação sem liberação
   if t not in ('comportamentos_npc','ambientacoes','ambientes','exploracoes','saidas','inspecoes','segredos','dialogos','ambientacao_arquivos') then d:=d||jsonb_build_object('sala_id',s); end if;
   if t in ('cenas','objetos_cena','fluxos','propriedades') then d:=d||jsonb_build_object('sessao_id',sessao); end if;
   if prefixo<>'' and t in ('cenas','cartas','categorias_cartas','raridades_itens','fichas','diario','rotas_mundi','localidades',
      'eventos_preparados','tabelas_encontros','comercio_moedas','comercio_mercadores','reputacao_entidades','mundo_decisoes','fluxos') then
     k:=case when t='diario' then 'titulo' else 'nome' end;
     d:=jsonb_set(d,array[k],to_jsonb(prefixo||' · '||(d->>k)));
   end if;
   case t
   when 'cenas' then
     insert into rpg9.sessoes(id,sala_id,titulo) values((d->>'id')::uuid,s,d->>'nome');
     if (select inicio_turnos_cartas is not null from rpg9.mesas where sala_id=s) then d:=d||'{"inicio_preparo":1}'; end if;
   when 'fichas' then
     d:=d||jsonb_build_object('atuais',(select jsonb_object_agg(key,null::integer) from jsonb_object_keys(d->'atributos') k(key)),
       'pa',d->'pa_turno','nivel_evolucao_maximo',d->'nivel',
       'forcas',(select jsonb_object_agg(key,jsonb_set(value,'{atual}',value->'maximo')) from jsonb_each(d->'forcas')));
   when 'chefes' then d:=d||'{"atual":1}';
   when 'exploracoes' then d:=d||jsonb_build_object('atual',d->'entrada');
   when 'reputacao_relacoes' then
     select inicial into strict u_valor from rpg9.reputacao_entidades where sala_id=s and id=(d->>'entidade_id')::uuid;
     d:=d||jsonb_build_object('valor',u_valor,'visibilidade','oculta');
   when 'tabelas_encontros' then
     if exists(select from jsonb_array_elements(d->'entradas') e where (e->>'ate')::int>faces or
       (e->>'evento_id' is not null and not exists(select from rpg9.eventos_preparados where sala_id=s and id=(e->>'evento_id')::uuid)))
       then raise exception 'Tabela incompatível com o dado d% ou evento ausente.',faces; end if;
     d:=d||jsonb_build_object('criada_minuto',atual);
   when 'diario' then
     perform rpg9.validar_lista_recompensas(s,d->'itens');
     d:=d-'proximo_id';
   when 'objetos_cena' then
     for op in select value from jsonb_array_elements(d->'solucoes') loop perform rpg9.validar_solucao_objeto(s,op); end loop;
     perform rpg9.validar_lista_recompensas(s,d->'itens');
   when 'mundo_decisoes' then
     d:=d-array['anterior','exige'];
     alvo:=rpg9.mundo_alvos(s);
     for op in select value from jsonb_array_elements(d->'opcoes') loop
       if nullif(op->>'fonte','') is not null and not rpg9.mundo_fontes(s)?(op->>'fonte') then raise exception 'Fonte de decisão ausente.'; end if;
       perform rpg9.mundo_validar(s,op->'efeitos',alvo);
     end loop;
   when 'fluxos' then
     caminho:=rpg9.fluxo_validar(s,(d->>'cena_id')::uuid,d->'grafo');
     if (d->>'ativo')::boolean then d:=jsonb_set(d,'{fonte}',caminho->'fonte'); end if;
   when 'midia','ambientacao_arquivos' then
     d:=d||jsonb_build_object('editor_id',auth.uid(),'estado','ativa');
     insert into rpg9.aventura_arquivos(id,sala_id,dados) values((d->>'id')::uuid,s,pacote->'arquivos'->>(linha.dados->>'id'));
   else null;
   end case;
   select string_agg(quote_ident(key),',' order by key) into colunas from jsonb_object_keys(d) j(key);
   execute format('insert into rpg9.%I (%s) select %s from jsonb_populate_record(null::rpg9.%I,$1)',t,colunas,colunas,t) using d;
 end loop;
 -- Encadeamentos entre linhas da mesma coleção são ligados só depois das inserções.
 for a in select x from jsonb_array_elements(pacote->'partes')x where x->>'tipo' in ('diario','mundo_decisoes','fichas') loop
   b:=rpg9.aventura_ids(a->'dados',mapa); u:=(b->>'id')::uuid;
   if a->>'tipo'='diario' and b->>'proximo_id' is not null then
     update rpg9.diario set proximo_id=(b->>'proximo_id')::uuid where sala_id=s and id=u;
   elsif a->>'tipo'='mundo_decisoes' and b->>'anterior' is not null then
     update rpg9.mundo_decisoes set anterior=(b->>'anterior')::uuid,exige=b->>'exige' where sala_id=s and id=u;
   elsif a->>'tipo'='fichas' then perform rpg9.conferir_cartas(s,u); end if;
 end loop;
 return mapa;
end $$;

create function rpg9.aventura_operar(s uuid,acao text,p jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
<<operacao>>
declare
 sala public.salas:=rpg9.acesso(s,true); m rpg9.aventuras; inst rpg9.aventura_instancias;
 user_id uuid:=auth.uid(); idm uuid:=(p->>'id')::uuid; pedido uuid:=(p->>'pedido')::uuid;
 nome_mod text:=trim(p->>'nome'); pasta_mod text:=trim(coalesce(p->>'pasta',''));
 prefixo_mod text:=trim(coalesce(p->>'prefixo','')); pacote jsonb; itens jsonb; arq jsonb:='{}';
 hash_mod text; resumo_mod jsonb; conflitos jsonb; mapa_ids jsonb;
 x jsonb; v text; k text; bruto bytea; destino text;
begin
 if sala.modo is distinct from 'rpg9' or sala.mestre_id is distinct from user_id then
   raise insufficient_privilege using message='Somente o mestre do RPG 9 pode usar a biblioteca.'; end if;
 if octet_length(p::text)>33554432 then raise exception 'Limite de 32 MiB por pedido.'; end if;
 if acao='listar' then
   return coalesce((select jsonb_agg(jsonb_build_object('id',id,'nome',nome,'pasta',pasta,'revisao',revisao,'resumo',resumo)
     order by pasta,nome,id) from rpg9.aventuras where autor=user_id),'[]');
 elsif acao='catalogo' then
   return coalesce((select jsonb_agg(jsonb_build_object('id',chave,'tipo',tipo,'nome',titulo) order by tipo,titulo)
     from rpg9.aventura_origens where sala=s and titulo is not null and chave is not null and
     tipo in ('cenas','cartas','fichas','localidades','rotas_mundi','diario','eventos_preparados','tabelas_encontros',
       'reputacao_entidades','mundo_decisoes','fluxos')),'[]');
 end if;
 if idm is not null then
   if acao in ('capturar','editar','duplicar','importar') then
     perform pg_advisory_xact_lock(hashtextextended(user_id::text,40));
   end if;
   select * into m from rpg9.aventuras where autor=user_id and id=idm for update;
   if not found or m.revisao is distinct from (p->>'revisao')::int then raise exception 'Modelo indisponível ou alterado. Atualize a biblioteca.'; end if;
   pacote:=m.conteudo;
 end if;
 if acao='selecao' and pacote is not null then return pacote->'selecao'; end if;
 if acao='exportar' and pacote is not null then
   return jsonb_build_object('conteudo',pacote,'selo',m.selo);
 elsif acao in ('arquivos','capturar') then
   pacote:=rpg9.aventura_capturar(s,p->'selecao');
   select coalesce(jsonb_agg(x1),'[]') into itens from jsonb_array_elements(pacote->'partes')x1 where x1->>'tipo' in ('midia','ambientacao_arquivos');
   if acao='arquivos' then return jsonb_build_object('lista',itens,'base',rpg9.aventura_selo(pacote),'resumo',rpg9.aventura_resumo(pacote)); end if;
   if p->>'base' is distinct from rpg9.aventura_selo(pacote) then raise exception 'A origem mudou. Confira a seleção novamente.'; end if;
   for x in select value from jsonb_array_elements(itens) loop
     k:=x#>>'{dados,id}'; v:=p->'arquivos'->>k;
     bruto:=decode(v,'base64');
     if bruto is null or length(bruto) not between 4 and 8388608 or
       (case when x#>>'{dados,slot}'='audio' then
         substring(bruto,1,3)<>decode('494433','hex') and not (get_byte(bruto,0)=255 and get_byte(bruto,1)>=224)
       else substring(bruto,1,3)<>decode('ffd8ff','hex') or substring(bruto,length(bruto)-1,2)<>decode('ffd9','hex') end)
       then raise exception 'Mídia ausente ou inválida.'; end if;
     arq:=arq||jsonb_build_object(k,v);
   end loop;
   pacote:=pacote||jsonb_build_object('arquivos',arq);
 elsif acao in ('previa','importar','instanciar') and p?'arquivo' then
   pacote:=p#>'{arquivo,conteudo}';
   if pacote->>'formato' is distinct from 'rpg9.aventura' or pacote->'versao' is distinct from '1'::jsonb then
     raise exception 'Formato ou versão de aventura incompatível.'; end if;
   hash_mod:=rpg9.aventura_selo(pacote);
   if hash_mod is distinct from p#>>'{arquivo,selo}' or not exists(select from rpg9.aventura_edicoes where selo=hash_mod)
     then raise exception 'Arquivo alterado ou não emitido por esta plataforma.'; end if;
 end if;
 if pacote is null then raise exception 'Selecione uma aventura.'; end if;
 if acao in ('capturar','editar','duplicar','importar') then
   if coalesce(length(nome_mod),0) not between 1 and 100 or length(pasta_mod)>60 then raise exception 'Confira nome e pasta.'; end if;
   if idm is null then perform pg_advisory_xact_lock(hashtextextended(user_id::text,40)); end if;
   if acao='importar' and exists(select from rpg9.aventuras where autor=user_id and (selo=rpg9.aventura_selo(pacote) or selo=rpg9.aventura_selo(pacote||jsonb_build_object('nome',nome_mod)))) then
     raise exception 'Esta edição já está na biblioteca. Use Duplicar.'; end if;
   pacote:=pacote||jsonb_build_object('nome',nome_mod);
   if octet_length(pacote::text)>31457280 then raise exception 'Divida o módulo. Máximo de 30 MiB.'; end if;
   hash_mod:=rpg9.aventura_selo(pacote);
   resumo_mod:=rpg9.aventura_resumo(pacote);
   if acao in ('duplicar','importar') then idm:=null; end if;
   if exists(select from rpg9.aventuras where autor=user_id and lower(nome)=lower(nome_mod) and lower(pasta)=lower(pasta_mod) and id is distinct from idm)
      then raise exception 'Este nome já existe na pasta. Escolha outro.'; end if;
   insert into rpg9.aventura_edicoes values(hash_mod) on conflict do nothing;
   if idm is null then
     insert into rpg9.aventuras(autor,nome,pasta,conteudo,resumo,selo)
       values(user_id,nome_mod,pasta_mod,pacote,resumo_mod,hash_mod) returning * into m;
   else
     update rpg9.aventuras set nome=nome_mod,pasta=pasta_mod,conteudo=pacote,resumo=resumo_mod,selo=hash_mod,revisao=revisao+1 where id=idm returning * into m;
   end if;
   return jsonb_build_object('id',m.id,'revisao',m.revisao,'resumo',m.resumo);
 end if;
 if acao not in ('previa','instanciar') or acao is null then raise exception 'Ação inválida.'; end if;
 if length(prefixo_mod)>20 then raise exception 'Use até 20 caracteres no prefixo.'; end if;
 hash_mod:=rpg9.aventura_selo(pacote);
 destino:=rpg9.aventura_selo(jsonb_build_array(hash_mod,s,rpg9.sessao_ativa(s),rpg9.dado_faces(s),prefixo_mod));
 if acao='instanciar' then
   if pedido is null or p->>'previa' is distinct from destino then raise exception 'Confira a prévia atual antes de instalar.'; end if;
   select * into inst from rpg9.aventura_instancias where sala_id=s and aventura_instancias.pedido=operacao.pedido;
   if found then
     if inst.selo=hash_mod and inst.prefixo=prefixo_mod then return jsonb_build_object('pedido',pedido,'reenvio',true); end if;
     raise exception 'Pedido reutilizado.';
   end if;
 end if;
 select coalesce(jsonb_agg(distinct o.tipo||' · '||o.titulo),'[]') into conflitos
 from rpg9.aventura_origens o join jsonb_array_elements(pacote->'partes') i on i->>'tipo'=o.tipo
 where o.sala=s and o.tipo in ('cenas','cartas','categorias_cartas','raridades_itens','fichas','diario','rotas_mundi','localidades',
   'eventos_preparados','tabelas_encontros','comercio_moedas','comercio_mercadores','reputacao_entidades','mundo_decisoes','fluxos')
 and lower(o.titulo)=lower((case when prefixo_mod='' then '' else prefixo_mod||' · ' end)||coalesce(i#>>'{dados,nome}',i#>>'{dados,titulo}'));
 if exists(select from rpg9.aventura_instancias where sala_id=s and selo=hash_mod and prefixo=prefixo_mod) then
   conflitos:=conflitos||'["Edição já instalada com esse prefixo"]'::jsonb; end if;
 if acao='previa' then
   if conflitos='[]' then
     begin
       perform rpg9.aventura_instalar(s,pacote,prefixo_mod);
       raise sqlstate 'Y0040';
     exception when sqlstate 'Y0040' then null;
     end;
   end if;
   select jsonb_agg(jsonb_build_object('tipo',i->>'tipo','nome',coalesce(i#>>'{dados,nome}',i#>>'{dados,titulo}',i#>>'{dados,enunciado}')))
     into itens from jsonb_array_elements(pacote->'partes') i where (i->'dados') ?| array['nome','titulo','enunciado'];
   return jsonb_build_object('resumo',rpg9.aventura_resumo(pacote),'itens',itens,'conflitos',conflitos,'nome',pacote->>'nome',
      'previa',case when conflitos='[]' then destino end);
 end if;
 if conflitos<>'[]' then raise exception 'Conflito de nomes. Refaça a prévia com outro prefixo.'; end if;
 mapa_ids:=rpg9.aventura_instalar(s,pacote,prefixo_mod);
 insert into rpg9.aventura_instancias(sala_id,pedido,selo,prefixo,mapa) values(s,pedido,hash_mod,prefixo_mod,mapa_ids);
 perform rpg9.notificar_cena(s);
 return jsonb_build_object('pedido',pedido,'resumo',rpg9.aventura_resumo(pacote));
end $$;

create function public.rpg9_biblioteca(p_sala uuid,p_acao text,p_dados jsonb) returns jsonb language sql security invoker set search_path='' as $$
 select rpg9.aventura_operar(p_sala,p_acao,p_dados)
$$;
create function rpg9.aventura_ler(s uuid,arquivo uuid) returns text language plpgsql security definer set search_path='' as $$
declare sala public.salas:=rpg9.acesso(s,false); c uuid; caminho text;
begin
 if sala.modo<>'rpg9' then raise insufficient_privilege; end if;
 select m.caminho into caminho from rpg9.midia m where m.sala_id=s and m.id=arquivo and estado='ativa';
 if caminho is not null then
   if not rpg9.pode_ler_midia(caminho) then raise insufficient_privilege; end if;
 else
   select a.cena_id into strict c from rpg9.ambientacao_arquivos a join rpg9.cenas z on z.id=a.cena_id
     where z.sala_id=s and a.id=arquivo and a.estado='ativa';
   if public.rpg9_arquivo_ambientacao(auth.uid(),s,c,null,'ler',arquivo,null) is distinct from arquivo then raise insufficient_privilege; end if;
 end if;
 return (select dados from rpg9.aventura_arquivos where sala_id=s and id=arquivo);
end $$;
create function public.rpg9_ler_anexo(p_sala uuid,p_id uuid) returns text language sql security invoker set search_path='' as $$
 select rpg9.aventura_ler(p_sala,p_id)
$$;
revoke all on function rpg9.aventura_ids(jsonb,jsonb,text),rpg9.aventura_capturar(uuid,jsonb),rpg9.aventura_resumo(jsonb),
 rpg9.aventura_selo(jsonb),rpg9.aventura_instalar(uuid,jsonb,text),rpg9.aventura_operar(uuid,text,jsonb),
 rpg9.aventura_ler(uuid,uuid),public.rpg9_biblioteca(uuid,text,jsonb),public.rpg9_ler_anexo(uuid,uuid) from public,anon,authenticated;
grant execute on function rpg9.aventura_operar(uuid,text,jsonb),rpg9.aventura_ler(uuid,uuid),
 public.rpg9_biblioteca(uuid,text,jsonb),public.rpg9_ler_anexo(uuid,uuid) to authenticated;

-- O catálogo geral de categorias não deve anunciar nomes ou prefixos de módulos.
do $privacidade$
declare fn text:=pg_get_functiondef('rpg9.estado(uuid)'::regprocedure);
 trecho text:='from rpg9.categorias_cartas c where c.sala_id=p_sala';
begin
 if strpos(fn,trecho)=0 then raise exception 'Revise a projeção de categorias.'; end if;
 execute replace(fn,trecho,trecho||$f$ and (v_mestre or c.id not like 'av40-%')$f$);
end $privacidade$;
