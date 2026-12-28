-- Etapa 44. Trilha privada de mudanças, sem replay de comandos do jogo.
create table rpg9.operacoes (
 id bigint generated always as identity primary key,
 sala_id uuid not null references public.salas on delete cascade,
 sessao_id uuid, cena_id uuid, rodada int, turno int, minuto bigint, revisao_auto int,
 em timestamptz not null default clock_timestamp(), autor uuid, origem text not null,
 grupo uuid not null, comando text, tipo text not null, recurso uuid,
 fichas uuid[] not null default '{}', titulo text not null,
 antes jsonb, depois jsonb, referencia bigint references rpg9.operacoes,
 motivo text, pedido uuid, unique (sala_id,pedido)
);
create index operacoes_contexto on rpg9.operacoes(sala_id,sessao_id,cena_id,em desc,id desc);
create index operacoes_grupo on rpg9.operacoes(sala_id,grupo);
create index operacoes_recurso on rpg9.operacoes(sala_id,recurso,id desc);
create index operacoes_ref on rpg9.operacoes(referencia) where referencia is not null;
create index operacoes_ordem on rpg9.operacoes(sala_id,id desc);
create unique index operacoes_uma_compensacao on rpg9.operacoes(referencia)
 where tipo in ('desfazer','redirecionar');
create table rpg9.previas (
 pedido uuid primary key default gen_random_uuid(),
 sala_id uuid not null references public.salas on delete cascade, autor uuid not null,
 expira timestamptz not null default clock_timestamp()+interval '10 minutes',
 escolha jsonb not null, plano jsonb not null
);
create index previas_prazo on rpg9.previas(sala_id,expira);
alter table rpg9.operacoes enable row level security;
alter table rpg9.previas enable row level security;
revoke all on rpg9.operacoes,rpg9.previas from public,anon,authenticated;

-- Não presumir autoria, tempo ou estados ausentes nos registros legados.
insert into rpg9.operacoes(sala_id,sessao_id,cena_id,turno,em,autor,origem,grupo,comando,tipo,recurso,fichas,titulo,antes,depois)
 select sala_id,sessao_id,cena_id,turno,coalesce(resolvida_em,criada_em),resolvida_por,'legado',gen_random_uuid(),
 'ação anterior', 'acoes_cartas',id,array_remove(array[ficha_id,alvejado_id]||alvos,null),nome,null,to_jsonb(a)
 from rpg9.acoes_cartas a order by coalesce(resolvida_em,criada_em);
insert into rpg9.operacoes(sala_id,sessao_id,cena_id,em,autor,origem,grupo,comando,tipo,recurso,fichas,titulo,antes,depois)
 select sala_id,sessao_id,cena_id,criada_em,mestre_id,'legado',gen_random_uuid(),operacao,'intervencao',
 pedido,array[ficha_id],'Intervenção · '||operacao,anterior,posterior from rpg9.intervencoes_mestre order by criada_em;

-- O grupo identifica uma chamada externa de operar, inclusive seus disparos aninhados.
-- Outras RPCs também passam pelos gatilhos de linha, cada gravação com sua própria identidade.
create function rpg9.auditar_operacao() returns trigger language plpgsql set search_path='' as $$
declare
 a jsonb:=to_jsonb(old); b jsonb:=to_jsonb(new); x jsonb:=coalesce(b,a);
 t text:=tg_table_name; s uuid:=(x->>'sala_id')::uuid; c uuid:=rpg9.cena_atual();
 m rpg9.mesas; sess uuid; vez int; rotulo text; entidade uuid; ids uuid[]:='{}';
 cmd text:=nullif(current_setting('rpg9.comando44',true),'');
 g uuid:=coalesce(nullif(current_setting('rpg9.grupo44',true),'')::uuid,gen_random_uuid());
 automatico boolean:=pg_trigger_depth()>1 or nullif(current_setting('rpg9.auto42_acao',true),'') is not null;
begin
 if s is null or a is not distinct from b or auth.uid() is null then return null; end if;
 select * into m from rpg9.mesas where sala_id=s;
 if not found or not exists(select from public.salas where id=s) then return null; end if;
 sess:=m.sessao_ativa_id;
 if x?'cena_id' then c:=(x->>'cena_id')::uuid; end if;
 if x?'sessao_id' then sess:=(x->>'sessao_id')::uuid; end if;
 if t='automacao_fila' then c:=(x->>'cena')::uuid; sess:=(x->>'sessao')::uuid; end if;
 if t='cenas' then c:=(x->>'id')::uuid; end if;
 if c is not null then
  select turno,sessao_id into vez,sess from rpg9.cenas where id=c and sala_id=s;
  if not found then return null; end if;
 else vez:=m.turno; end if;
 entidade:=coalesce(x->>'id',x->>'efeito_id',x->>'acao_id',x->>'carta_id',x->>'lote_id',x->>'ficha_id')::uuid;
 if x->>'ficha_id' is not null then ids:=array[(x->>'ficha_id')::uuid]; end if;
 rotulo:=coalesce(x->>'nome',x->>'titulo',x->>'carta_nome',replace(t,'_',' '));
 if t='intervencoes_mestre' then
  t:='intervencao'; cmd:=x->>'operacao'; entidade:=(x->>'pedido')::uuid;
  rotulo:='Intervenção · '||cmd; a:=x->'anterior'; b:=x->'posterior';
  if cmd in ('rolar','teste','usar') then b:=b||jsonb_build_object('resultado',x->'resultado'); end if;
 elsif t='fichas' then
  ids:=array[entidade]; a:=a-array['notas','itens_livres']; b:=b-array['notas','itens_livres'];
 elsif t='acoes_cartas' then
  ids:=array_remove(ids||array[(x->>'alvejado_id')::uuid]||
   array(select value::uuid from jsonb_array_elements_text(x->'alvos')),null);
  rotulo:=rotulo||' · '||(x->>'situacao');
  vez:=(x->>'turno')::int;
 elsif t='cartas' then
  a:=a-array['imagem','miniatura']; b:=b-array['imagem','miniatura'];
 elsif t='mesas' then
  -- Não registrar contadores internos de efeitos ou atualização da visualização.
  a:=a-array['ultimo_efeito','cena_revisao']; b:=b-array['ultimo_efeito','cena_revisao'];
 elsif t='elenco' then
  a:=a-array['x','y']; b:=b-array['x','y'];
 elsif t in ('mundo_historico','fluxo_execucoes','fluxo_premios') then
  ids:=array_remove(array[(x->>'ficha')::uuid],null);
 elsif t='automacao_fila' then
  automatico:=tg_op='INSERT';
 end if;
 if a is not distinct from b then return null; end if;
 insert into rpg9.operacoes(sala_id,sessao_id,cena_id,rodada,turno,minuto,revisao_auto,autor,origem,grupo,
  comando,tipo,recurso,fichas,titulo,antes,depois)
 values(s,sess,c,m.cena_acoes,vez,m.minuto_narrativo,
  case when t='acoes_cartas' then rpg9.auto_origem(s,t,entidade) else rpg9.auto_revisao(s) end,
  auth.uid(),case when automatico then 'automática' else 'manual' end,g,cmd,t,entidade,ids,rotulo,a,b);
 return null;
end $$;

do $$
declare t text;
begin
 foreach t in array array['fichas','acoes_cartas','intervencoes_mestre','automacao_fila','automacao',
  'efeitos','efeitos_alvos','recuperacoes_condicao','recargas_narrativas','vinculos','cartas','elenco',
  'mesas','cenas','objetos_cena','testes_direcionados','testes','trabalhos','espolios','arvore_aquisicoes',
  'comercio_transacoes','diario','diario_historico','xp_lotes','xp_historico','mundo_historico','reputacao_historico',
  'chefes','invocacoes','duplas','reacoes_elementais','propostas_encontros','fluxo_execucoes','fluxo_premios','acampamento_tarefas']
 loop
  execute format('create trigger historico44 after insert or update or delete on rpg9.%I
   for each row execute function rpg9.auditar_operacao()',t);
 end loop;
end $$;

-- Ajustes de arbitragem nunca avançam chefes nem liberam espólios.
do $$
declare func regprocedure; src text;
begin
 foreach func in array array['rpg9.gatilho_chefe_reserva()'::regprocedure,'rpg9.liberar_espolios_por_derrota()'::regprocedure]
 loop
  src:=pg_get_functiondef(func);
  if strpos(src,E'\nbegin\n')=0 then raise exception 'Gatilho divergente.'; end if;
  execute replace(src,E'\nbegin\n',E'\nbegin\n'||
    $b$    if current_setting('rpg9.corrigindo44',true)='sim' then return new; end if;
$b$);
 end loop;
end $$;

-- A prévia é construída exclusivamente com dados do servidor. A confirmação refaz o
-- mesmo plano sob o bloqueio da sala, inclusive para uma ficha com alterações posteriores.
create function rpg9.plano_correcao(h rpg9.operacoes, d jsonb, m rpg9.mesas)
returns jsonb language plpgsql set search_path='' as $$
declare
 op text:=d->>'modo'; campo text:=d->>'campo'; delta int; alvo uuid; destino uuid;
 f rpg9.fichas; outra rpg9.fichas; a rpg9.acoes_cartas; e rpg9.efeitos; ea rpg9.efeitos_alvos;
 eid uuid; passos int; bloqueio text; impedimento text; inicio int; fim int;
 atual int; novo int; teto int; limite bigint; dependencias jsonb; mudancas jsonb:='[]';
 efeito jsonb; chave text; n int;
begin
 if op is null or op not in ('desfazer','redirecionar','ajustar','encerrar','anotar') then
  raise exception 'Escolha a forma de correção.'; end if;
 select max(id) into limite from rpg9.operacoes where sala_id=h.sala_id;
 select coalesce(jsonb_agg(to_jsonb(z) order by z.id desc),'[]') into dependencias from (
   select id,titulo,tipo,referencia,case when referencia=h.id then 'Correção'
     when id=h.referencia then 'Original' when grupo=h.grupo then 'Mesma operação'
     when recurso=h.recurso then 'Mesmo elemento' else 'Ficha alterada depois' end vinculo from rpg9.operacoes
    where sala_id=h.sala_id and cena_id is not distinct from h.cena_id and sessao_id is not distinct from h.sessao_id
     and id<>h.id and (referencia=h.id or id=h.referencia or grupo=h.grupo or recurso=h.recurso or
       (id>h.id and fichas && (h.fichas||array_remove(array[(d->>'ficha')::uuid,(d->>'destino')::uuid],null))))
    order by id desc limit 12) z;
 if h.origem='legado' then bloqueio:='Registro anterior à auditoria completa. Confira os valores e arbitre o ajuste.';
 elsif h.tipo<>'intervencao' or h.comando is distinct from 'valores' then
  bloqueio:='Desfazer exige uma intervenção isolada em uma reserva. Custos, usos, inventário, efeitos e progressão não são restaurados em bloco.';
 elsif h.rodada is distinct from m.cena_acoes or h.turno is distinct from m.turno or h.minuto is distinct from m.minuto_narrativo then
  bloqueio:='A rodada, o turno ou o tempo narrativo mudou.';
 elsif exists(select from rpg9.operacoes where sala_id=h.sala_id and id>h.id) then
  bloqueio:='Já houve operações posteriores na campanha. Compense somente a diferença necessária.';
 elsif exists(select from rpg9.operacoes where sala_id=h.sala_id and grupo=h.grupo and id<>h.id and
   (tipo<>'fichas' or recurso is distinct from h.fichas[1]))
   or (select count(*) from rpg9.operacoes where sala_id=h.sala_id and grupo=h.grupo and tipo='fichas')<>1 then
  bloqueio:='Existem desdobramentos ou mudanças relacionadas.';
 else
  select count(*),min(k) into n,chave from unnest(array['FV','FM','FE']) k
   where h.antes#>>array['forcas',k,'atual'] is distinct from h.depois#>>array['forcas',k,'atual'];
  if n<>1 or (h.antes-'revisao') #- array['forcas',chave,'atual'] is distinct from
             (h.depois-'revisao') #- array['forcas',chave,'atual']
    or h.antes#>>array['forcas',chave,'atual'] is null or h.depois#>>array['forcas',chave,'atual'] is null
    or exists(select from rpg9.operacoes z where z.sala_id=h.sala_id and z.grupo=h.grupo and z.tipo='fichas'
      and (z.antes-'revisao') #- array['forcas',chave,'atual'] is distinct from
          (z.depois-'revisao') #- array['forcas',chave,'atual']) then
   bloqueio:='A intervenção não mudou exclusivamente uma reserva já existente.';
  elsif rpg9.intervencao_estado(h.sala_id,h.fichas[1],null) is distinct from h.depois then
   bloqueio:='O estado atual da ficha diverge do resultado registrado.';
  end if;
 end if;
 if op='desfazer' then
  impedimento:=bloqueio;
  if impedimento is null then
   alvo:=h.fichas[1]; campo:=chave;
   inicio:=(h.depois#>>array['forcas',campo,'atual'])::int;
   fim:=(h.antes#>>array['forcas',campo,'atual'])::int;
  end if;
 elsif op='redirecionar' then
  if h.tipo<>'acoes_cartas' or h.origem='legado' or h.depois->>'situacao' is distinct from 'aplicada'
   or h.antes->>'situacao' is distinct from 'pendente' then
   impedimento:='Escolha a resolução original de um ataque com dano imediato.';
  elsif exists(select from rpg9.operacoes where referencia=h.id and tipo='redirecionar') then
   impedimento:='O alvo já foi corrigido. Para outro ajuste, selecione a correção registrada.';
  else
   select * into a from rpg9.acoes_cartas where sala_id=h.sala_id and id=h.recurso and
    cena_id is not distinct from h.cena_id and sessao_id is not distinct from h.sessao_id for update;
   campo:=a.consequencia->>'reserva_dano'; alvo:=a.alvos[1]; destino:=(d->>'destino')::uuid;
   if not found or to_jsonb(a) is distinct from h.depois or cardinality(a.alvos)<>1
      or campo is null or campo not in ('FV','FM','FE') or coalesce((a.dados->>'dano_recebido')::int,0)<=0
      or a.dados ?| array['absorvido','protecao','alvos_taticos','pessoa_recarga','proposta_tatica','dano_por_alvo']
      or a.consequencia ?| array['latencia','invocacao','resistencia','independentes','etiquetas_dano','etiquetas','reaplicar']
      or coalesce(a.consequencia#>'{ajustes,imediato}','{}')<>'{}'
      or exists(select from rpg9.operacoes z where z.sala_id=h.sala_id and z.grupo=h.grupo
       and z.tipo in ('reacoes_elementais','invocacoes','chefes','espolios','fluxo_premios','diario','xp_historico','mundo_historico')) then
    impedimento:='Dano ausente, múltiplo, protegido, modificado ou com dependências complexas. Arbitre os ajustes separadamente.';
   elsif destino is null or destino=alvo then impedimento:='Selecione outro alvo da cena.';
   else
    delta:=(a.dados->>'dano_recebido')::int;
    select count(*),min((z.antes#>>array['forcas',campo,'atual'])::int),min((z.depois#>>array['forcas',campo,'atual'])::int)
     into n,inicio,fim from rpg9.operacoes z where z.sala_id=h.sala_id and z.grupo=h.grupo and z.tipo='fichas'
       and z.recurso=alvo and z.antes#>>array['forcas',campo,'atual'] is distinct from z.depois#>>array['forcas',campo,'atual'];
    if n<>1 or inicio::bigint-fim is distinct from delta::bigint then
     impedimento:='Não foi possível isolar a perda efetivamente registrada.';
    else eid:=a.efeito_id; end if;
   end if;
  end if;
 elsif op='ajustar' then
  alvo:=(d->>'ficha')::uuid; delta:=(d->>'delta')::int;
  if alvo is null or campo is null or campo not in ('FV','FM','FE','PA','F','A','V','I','P','D','E','C','S')
     or delta is null or delta=0 or delta not between -9999 and 9999 then raise exception 'Informe ficha, campo e uma diferença entre −9999 e 9999, diferente de zero.'; end if;
 elsif op='encerrar' then
  alvo:=(d->>'ficha')::uuid;
  eid:=case when h.tipo in ('efeitos','efeitos_alvos') then h.recurso
     when h.tipo='intervencao' then (h.depois#>>'{efeito,id}')::uuid
     when h.tipo='acoes_cartas' then (h.depois->>'efeito_id')::uuid end;
  if eid is null or alvo is null then impedimento:='Escolha um efeito registrado e o alvo da condição.'; end if;
 end if;

 if impedimento is null and op<>'anotar' then
  perform 1 from rpg9.fichas where sala_id=h.sala_id and id in (alvo,destino) order by id for no key update;
  select * into f from rpg9.fichas where sala_id=h.sala_id and id=alvo and tipo in ('jogador','npc') and rpg9.ficha_na_cena(h.sala_id,id);
  if not found then raise exception 'A ficha não participa desta cena.'; end if;
  if destino is not null then
   select * into outra from rpg9.fichas where sala_id=h.sala_id and id=destino and tipo in ('jogador','npc') and rpg9.ficha_na_cena(h.sala_id,id);
   if not found then raise exception 'O novo alvo não participa desta cena.'; end if;
  end if;
  if op='desfazer' and (rpg9.intervencao_estado(h.sala_id,alvo,null) is distinct from h.depois
    or exists(select from rpg9.acoes_cartas where sala_id=h.sala_id and situacao='pendente' and criada_em>h.em
      and (ficha_id=alvo or alvejado_id=alvo or alvo=any(alvos)))) then
   raise exception 'A ficha ou suas pendências mudaram. Arbitre uma compensação.'; end if;
  if op<>'encerrar' then
   atual:=case when campo='PA' then f.pa when campo in ('FV','FM','FE') then (f.forcas->campo->>'atual')::int
    else coalesce(f.atuais->>campo,f.atributos->>campo)::int end;
   if atual is null then raise exception 'Campo ausente nesta ficha.'; end if;
   if op='desfazer' then novo:=fim;
   elsif op='redirecionar' then
    teto:=(f.forcas->campo->>'maximo')::int;
    novo:=least(atual::bigint+delta,greatest(atual,teto));
   else novo:=atual+delta;
    if campo not in ('PA','FV','FM','FE') and novo not between -9999 and 9999 then raise exception 'Atributo fora dos limites.'; end if;
   end if;
   mudancas:=jsonb_build_array(jsonb_build_object('id',alvo,'nome',f.nome,'revisao',f.revisao,'campo',campo,'antes',atual,'depois',novo));
   if destino is not null then
    atual:=(outra.forcas->campo->>'atual')::int;
    if atual is null then raise exception 'O novo alvo não possui essa reserva.'; end if;
    mudancas:=mudancas||jsonb_build_array(jsonb_build_object('id',destino,'nome',outra.nome,'revisao',outra.revisao,
      'campo',campo,'antes',atual,'depois',atual-delta));
   end if;
  end if;
  if eid is not null then
   select * into e from rpg9.efeitos where sala_id=h.sala_id and id=eid and cena_id is not distinct from h.cena_id
    and sessao_origem is not distinct from h.sessao_id and carta_id is null for update;
   select * into ea from rpg9.efeitos_alvos where sala_id=h.sala_id and efeito_id=e.id and ficha_id=alvo for update;
   if e.id is null or not found then impedimento:='O efeito ou alvo original não está disponível neste contexto.';
   elsif e.instantaneo and destino is not null then null; -- Apenas o dano já registrado.
   elsif not rpg9.efeito_ativo(e,m.turno) or ea.encerrado or ea.expira_passo<=f.passo or ea.recuperacao_agendada then
    impedimento:='Condição encerrada, pendente, expirada ou com recuperação agendada. Confira manualmente.';
   elsif destino is not null and (e.revisao_condicao<>1 or e.regra_gatilho is not null
    or e.ajustes?'por_turno' or e.etiquetas<>'[]' or e.dados_ativacao->>'acao_origem' is distinct from a.id::text
    or exists(select from rpg9.efeitos_alvos where efeito_id=e.id and ficha_id<>alvo)
    or exists(select from rpg9.recuperacoes_condicao where efeito_id=e.id)
    or exists(select from rpg9.operacoes z where z.sala_id=h.sala_id and z.recurso=e.id and z.id>h.id)) then
    impedimento:='Condição compartilhada, alterada ou com dependências. Arbitre separadamente.';
   else
    passos:=ea.expira_passo-f.passo;
    efeito:=jsonb_build_object('id',e.id,'titulo',e.titulo,'revisao',e.revisao_condicao,'de',alvo,'nome',f.nome,
     'para',destino,'destino',outra.nome,'passos',passos,'expira',outra.passo+passos,
     'minuto',e.expira_minuto,'restricoes',e.restricoes,'ajustes',e.ajustes-'imediato');
   end if;
  end if;
 end if;
 return jsonb_build_object('id',h.id,'modo',op,'bloqueio',impedimento,'limite',limite,'turno',m.turno,
  'minuto',m.minuto_narrativo,'rodada',m.cena_acoes,'revisao_auto',rpg9.auto_revisao(h.sala_id),
  'dependencias',dependencias,'mudancas',mudancas,'efeito',efeito,'dano',case when op='redirecionar' then delta end);
end $$;

create function rpg9.historico(s public.salas,d jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
 c uuid:=rpg9.cena_atual(); m rpg9.mesas; ac text:=d->>'acao'; h rpg9.operacoes; salvo rpg9.operacoes;
 p rpg9.previas; plano jsonb; escolha jsonb; chave uuid; razao text; x jsonb; e rpg9.efeitos;
 alvos uuid[]:='{}'; r jsonb; campo text; alvo_id bigint; alvo uuid; destino uuid; valor int; local_cena uuid:=c;
begin
 if jsonb_typeof(d) is distinct from 'object' or auth.uid() is null or s.modo<>'rpg9' or auth.uid() is distinct from s.mestre_id
   or not(d?&array['cena_id','sessao_id','acao']) or (d->>'cena_id')::uuid is distinct from c
   or (d->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(s.id) then
  raise insufficient_privilege using message='Histórico reservado ao mestre no contexto selecionado.'; end if;
 m:=rpg9.mesa_da_cena(s.id);
 if c is not null and not exists(select from rpg9.cenas where sala_id=s.id and id=c and sessao_id is not distinct from m.sessao_ativa_id)
   then raise exception 'A cena não pertence à sessão atual.'; end if;
 if ac in ('listar','detalhe') and d->'geral'='true' then local_cena:=null; end if;
 if ac='listar' then
  select coalesce(jsonb_agg(to_jsonb(q) order by q.em desc,q.id desc),'[]') into r from (
    select o.id,o.tipo,o.titulo,o.em,o.origem,o.autor,o.fichas,o.comando,o.referencia,o.motivo,o.turno,o.minuto,
      o.depois->>'situacao' situacao, o.recurso,
      (select count(*) from rpg9.operacoes z where z.referencia=o.id) correcoes
     from rpg9.operacoes o where o.sala_id=s.id and o.cena_id is not distinct from local_cena and o.sessao_id is not distinct from m.sessao_ativa_id
      and (d->>'cursor' is null or (o.em,o.id)<((d#>>'{cursor,em}')::timestamptz,(d#>>'{cursor,id}')::bigint))
      and (d->>'ficha' is null or (d->>'ficha')::uuid=any(o.fichas))
      and (d->>'tipo' is null or o.tipo=d->>'tipo')
      and (d->>'origem' is null or o.origem=d->>'origem')
      and (d->>'inicio' is null or o.em>=(d->>'inicio')::timestamptz)
      and (d->>'fim' is null or o.em<(d->>'fim')::timestamptz)
     order by o.em desc,o.id desc limit 26) q;
  return jsonb_build_object('itens',r);
 end if;
 if ac='confirmar' then
  if d-array['acao','cena_id','sessao_id','cena_acoes','turno','id','pedido','motivo']<>'{}' or jsonb_typeof(d->'motivo') is distinct from 'string'
   then raise exception 'A confirmação só aceita a prévia emitida e o motivo.'; end if;
  chave:=(d->>'pedido')::uuid; razao:=btrim(d->>'motivo');
  if razao is null or char_length(razao) not between 3 and 500 or razao !~ '[^[:space:]]' then raise exception 'Informe o motivo (3 a 500 caracteres).'; end if;
  select * into salvo from rpg9.operacoes where sala_id=s.id and pedido=chave;
  if found then
   if salvo.autor is distinct from auth.uid() or salvo.motivo is distinct from razao
     or salvo.sessao_id is distinct from m.sessao_ativa_id or salvo.cena_id is distinct from c
     or salvo.referencia is distinct from (d->>'id')::bigint then raise exception 'Pedido já utilizado com outros dados.'; end if;
   return jsonb_build_object('id',salvo.id,'reenvio',true);
  end if;
  select * into p from rpg9.previas where sala_id=s.id and autor=auth.uid() and pedido=chave and expira>clock_timestamp() for update;
  if not found or p.escolha->>'id' is distinct from d->>'id' then raise exception 'Prévia ausente ou expirada. Confira novamente.'; end if;
  escolha:=p.escolha;
 else escolha:=d; end if;
 select * into h from rpg9.operacoes where sala_id=s.id and id=(escolha->>'id')::bigint
  and sessao_id is not distinct from m.sessao_ativa_id and cena_id is not distinct from local_cena;
 if not found then raise exception 'Registro indisponível nesta cena.'; end if;
 if ac='detalhe' then
  select coalesce(jsonb_agg(to_jsonb(q) order by q.id desc),'[]') into r from (
   select z.id,z.tipo,z.titulo,z.referencia,z.motivo,z.em,z.origem,
    case when z.referencia=h.id then 'Correção' when z.id=h.referencia then 'Original'
      when z.grupo=h.grupo then 'Mesma operação' when z.recurso=h.recurso then 'Mesmo elemento'
      else 'Mesma ficha depois' end vinculo
   from rpg9.operacoes z where z.sala_id=s.id and z.cena_id is not distinct from local_cena
    and z.sessao_id is not distinct from h.sessao_id and z.id<>h.id
    and (z.referencia=h.id or z.id=h.referencia or z.grupo=h.grupo or z.recurso=h.recurso or (z.id>h.id and z.fichas && h.fichas))
   order by (z.id=h.referencia or z.referencia=h.id) desc nulls last,(z.grupo=h.grupo) desc,(z.recurso=h.recurso) desc,z.id desc limit 40) q;
  return jsonb_build_object('registro',to_jsonb(h)-'pedido','vinculos',r,
    'bloqueio',rpg9.plano_correcao(h,'{"modo":"desfazer"}',m)->'bloqueio');
 end if;
 if ac is null or ac not in ('prever','confirmar') or (c is not null and not exists(select from rpg9.cenas where id=c and estado='aberta'))
  or (d->>'cena_acoes')::int is distinct from m.cena_acoes or (d->>'turno')::int is distinct from m.turno
  or (h.rodada is not null and c is null and h.rodada<>m.cena_acoes) then
  raise exception 'Use a cena aberta e o turno atual para corrigir.'; end if;
 if ac='prever' then
  if pg_column_size(d)>4096 or d-array['acao','cena_id','sessao_id','cena_acoes','turno','id','modo','campo','delta','ficha','destino']<>'{}'
    then raise exception 'Opções inválidas para a prévia.'; end if;
 end if;
 plano:=rpg9.plano_correcao(h,escolha,m);
 if plano->>'bloqueio' is not null then raise exception '%',plano->>'bloqueio'; end if;
 if ac='prever' then
  delete from rpg9.previas where sala_id=s.id and expira<=clock_timestamp();
  insert into rpg9.previas(sala_id,autor,escolha,plano) values(s.id,auth.uid(),escolha,plano) returning pedido into chave;
  return (plano-'limite')||jsonb_build_object('pedido',chave);
 end if;
 if p.plano is distinct from plano then raise exception 'A mesa mudou após a prévia. Confira novamente.'; end if;
 -- Nenhuma escrita em ações, custos, usos, fila, missões ou relógio. Preservar os demais campos.
 perform set_config('rpg9.corrigindo44','sim',true);
 for x in select value from jsonb_array_elements(plano->'mudancas') loop
  campo:=x->>'campo'; valor:=(x->>'depois')::int; alvo:=(x->>'id')::uuid; alvos:=array_append(alvos,alvo);
  if x->'antes'=x->'depois' then continue; end if;
  if campo='PA' then
   update rpg9.fichas set pa=valor,revisao=revisao+1 where id=alvo and sala_id=s.id;
  elsif campo in ('FV','FM','FE') then
   update rpg9.fichas set forcas=jsonb_set(forcas,array[campo,'atual'],to_jsonb(valor)),revisao=revisao+1 where id=alvo and sala_id=s.id;
  else
   update rpg9.fichas set atuais=atuais||jsonb_build_object(campo,valor),revisao=revisao+1 where id=alvo and sala_id=s.id;
  end if;
  if not found then raise exception 'A ficha mudou. Repita a prévia.'; end if;
 end loop;
 if plano->>'efeito' is not null then
  x:=plano->'efeito'; alvo:=(x->>'de')::uuid; destino:=(x->>'para')::uuid;
  select * into strict e from rpg9.efeitos where sala_id=s.id and id=(x->>'id')::uuid;
  if destino is null then
   if not rpg9.encerrar_condicao_alvo(e,alvo) then raise exception 'A condição mudou.'; end if;
   alvos:=array[alvo];
  else
   -- Apenas o vínculo ativo muda. Não recriar nem ativar o efeito uma segunda vez.
   update rpg9.efeitos_alvos set ficha_id=destino,expira_passo=(x->>'expira')::int
    where sala_id=s.id and efeito_id=e.id and ficha_id=alvo and not encerrado;
   if not found then raise exception 'O vínculo da condição mudou.'; end if;
  end if;
  update rpg9.efeitos set revisao_condicao=revisao_condicao+1 where id=e.id;
 end if;
 perform set_config('rpg9.corrigindo44','',true);
 insert into rpg9.operacoes(sala_id,sessao_id,cena_id,rodada,turno,minuto,revisao_auto,autor,origem,grupo,
   comando,tipo,recurso,fichas,titulo,depois,referencia,motivo,pedido)
 values(s.id,m.sessao_ativa_id,c,m.cena_acoes,m.turno,m.minuto_narrativo,rpg9.auto_revisao(s.id),auth.uid(),'manual',
  current_setting('rpg9.grupo44')::uuid,'historico',plano->>'modo',h.recurso,case when alvos='{}' then h.fichas else alvos end,
  case plano->>'modo' when 'desfazer' then 'Reversão' when 'redirecionar' then 'Alvo corrigido' when 'encerrar' then 'Condição encerrada'
   when 'anotar' then 'Arbitragem registrada' else 'Compensação' end||' · #'||h.id,plano-'limite',h.id,razao,chave)
 returning id into alvo_id;
 delete from rpg9.previas where pedido=chave;
 perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true);
 return jsonb_build_object('id',alvo_id);
end $$;

-- Preservar OID, assinaturas e permissões de operar. O motor da 43 fica privado.
do $$
declare src text:=pg_get_functiondef('rpg9.operar(uuid,text,jsonb)'::regprocedure);
begin
 if strpos(src,'rpg9.intervencao_rapida(v_sala,p_dados)')=0 or strpos(src,'rpg9.motor_43(')>0 then raise exception 'Motor inesperado.'; end if;
 execute replace(src,'FUNCTION rpg9.operar(','FUNCTION rpg9.motor_43(');
end $$;
revoke all on function rpg9.motor_43(uuid,text,jsonb),rpg9.auditar_operacao(),rpg9.historico(public.salas,jsonb),
 rpg9.plano_correcao(rpg9.operacoes,jsonb,rpg9.mesas) from public,anon,authenticated;

create or replace function rpg9.operar(p_sala uuid,p_acao text,p_dados jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 g text:=nullif(current_setting('rpg9.grupo44',true),''); r jsonb; s public.salas; m rpg9.mesas;
begin
 if g is not null then return rpg9.motor_43(p_sala,p_acao,p_dados); end if;
 perform set_config('rpg9.grupo44',gen_random_uuid()::text,true);
 perform set_config('rpg9.comando44',p_acao,true);
 if p_acao='historico' then
  s:=rpg9.acesso(p_sala,true);
  perform pg_advisory_xact_lock(hashtextextended(p_sala::text,704));
  r:=rpg9.historico(s,p_dados);
 else
  r:=rpg9.motor_43(p_sala,p_acao,p_dados);
  if p_acao='rolar' then
   m:=rpg9.mesa_da_cena(p_sala);
   insert into rpg9.operacoes(sala_id,sessao_id,cena_id,rodada,turno,minuto,revisao_auto,autor,origem,grupo,comando,tipo,fichas,titulo,depois)
    values(p_sala,m.sessao_ativa_id,rpg9.cena_atual(),m.cena_acoes,m.turno,m.minuto_narrativo,rpg9.auto_revisao(p_sala),auth.uid(),
      'manual',current_setting('rpg9.grupo44')::uuid,p_acao,'rolagem',array_remove(array[(p_dados->>'ficha_id')::uuid],null),'Rolagem avulsa',r);
  end if;
 end if;
 perform set_config('rpg9.grupo44','',true);
 perform set_config('rpg9.comando44','',true);
 return r;
end $$;
