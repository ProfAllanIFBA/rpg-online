create or replace function rpg9.conjunto_operar(s public.salas,d jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare op text:=d->>'op'; u uuid:=auth.uid(); k uuid:=(d->>'conjunto')::uuid; v int:=(d->>'edicao')::int;
 p jsonb; corpo jsonb; v_selo text; atual int; c rpg9.conjuntos; i rpg9.conjunto_campanhas; mapa jsonb;
 a jsonb; previa text; aproveitar boolean:=false; estado jsonb; conflito boolean:=false;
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
  v_selo:=rpg9.aventura_selo(p);
 elsif op in ('previa_importar','importar') then
  p:=d#>'{arquivo,conteudo}'; v_selo:=rpg9.aventura_selo(p);
  if p->>'formato' is distinct from 'rpg9.conjunto' or p->'versao' is distinct from '1'::jsonb
   or v_selo is distinct from d#>>'{arquivo,selo}' or not exists(select from rpg9.conjunto_selos where conjunto_selos.selo=v_selo)
   then raise exception 'Arquivo alterado, formato incompatível ou não emitido por esta plataforma.'; end if;
  k:=(p->>'conjunto')::uuid; v:=(p->>'edicao')::int;
 else
  select * into c from rpg9.conjuntos where autor=u and conjunto=k and versao=v;
  if not found then raise exception 'Edição indisponível.'; end if;
  p:=c.pacote; v_selo:=c.selo;
 end if;
 if octet_length(p::text)>10000000 then raise exception 'Divida o conjunto (máximo 10 MB).'; end if;
 if op='exportar' then return jsonb_build_object('conteudo',p,'selo',v_selo); end if;
 if op='consultar' then return jsonb_build_object('meta',p->'meta','selecao',p->'selecao','itens',
  (select jsonb_agg(jsonb_build_object('tipo',x->>'tipo','nome',x#>>'{dados,nome}','id',x#>>'{dados,id}','pai',x#>>'{dados,origem_estrutural}'))
   from jsonb_array_elements(p->'partes')x where x#>>'{dados,nome}' is not null)); end if;
 if op in ('preparar','salvar','previa_importar','importar') then
  select coalesce(max(versao),0) into atual from rpg9.conjuntos where autor=u and conjunto=k;
  select * into c from rpg9.conjuntos where autor=u and conjunto=k and versao=v;
  conflito:=c.selo is not null and c.selo<>v_selo;
  if op in ('preparar','salvar') and c.selo is null and v<>atual+1 then raise exception 'A próxima edição deve ser %.',atual+1; end if;
  previa:=rpg9.aventura_selo(jsonb_build_array(s.id,u,v_selo,atual,c.selo));
  if op in ('preparar','previa_importar') then return jsonb_build_object('previa',previa,'conflito',conflito,'existente',c.selo=v_selo,
    'meta',p->'meta','edicao',v,'resumo',rpg9.aventura_resumo(p),
    'itens',(select jsonb_agg(x#>>'{dados,nome}' order by x#>>'{dados,nome}') from jsonb_array_elements(p->'partes') x where x#>>'{dados,nome}' is not null)); end if;
  if conflito then raise exception 'Conflito: esta edição tem outro conteúdo. Crie nova edição ou duplique o conjunto.'; end if;
  if c.selo=v_selo then return jsonb_build_object('reenvio',true,'conjunto',k,'edicao',v); end if;
  if d->>'previa' is distinct from previa then raise exception 'A prévia mudou. Confira novamente.'; end if;
  insert into rpg9.conjunto_selos values(v_selo) on conflict do nothing;
  insert into rpg9.conjuntos values(u,k,v,p,v_selo);
  return jsonb_build_object('conjunto',k,'edicao',v,'selo',v_selo);
 end if;
 select * into i from rpg9.conjunto_campanhas where sala_id=s.id and conjunto=k and versao=v;
 if i.selo is not null and i.selo<>v_selo then raise exception 'Edição conflitante já instalada nesta campanha.'; end if;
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
  previa:=rpg9.aventura_selo(jsonb_build_array(s.id,v_selo,estado,aproveitar));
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
   insert into rpg9.conjunto_campanhas(sala_id,conjunto,versao,selo,mapa) values(s.id,k,v,v_selo,mapa);
   insert into rpg9.conjunto_componentes
    select s.id,k,v,(mapa->>(x#>>'{dados,id}'))::uuid,x->>'tipo' from jsonb_array_elements(p->'partes') x where x->>'tipo' in ('cartas','fichas');
  end if;
 else raise exception 'Operação de conjuntos desconhecida.'; end if;
 perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true);
 return jsonb_build_object('edicao',v,'ativo',op='ativar');
end $$;

