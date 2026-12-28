-- Etapa 42. A revisão zero é o procedimento histórico. Revisões posteriores são imutáveis.
-- O único caminho público continua sendo a API da mesa, sob o bloqueio da sala.
create table rpg9.automacao (
 sala_id uuid references public.salas(id) on delete cascade,
 revisao integer check (revisao>0),
 regras jsonb not null check(jsonb_typeof(regras)='object'),
 primary key(sala_id,revisao)
);
create table rpg9.automacao_origens (
 sala_id uuid not null, tipo text not null, id uuid not null, revisao int not null,
 primary key(sala_id,tipo,id),
 foreign key(sala_id,revisao) references rpg9.automacao on delete cascade
);
create index automacao_origens_rev on rpg9.automacao_origens(sala_id,revisao);
create table rpg9.automacao_fila (
 sala_id uuid references public.salas(id) on delete cascade,
 sessao uuid, cena uuid references rpg9.cenas(id) on delete cascade,
 id uuid default gen_random_uuid(), origem text not null, mecanismo text not null,
 nivel text not null, revisao int not null, titulo text not null, sugestao text,
 dados jsonb not null, criada timestamptz not null default clock_timestamp(),
 decisao text check(decisao in ('confirmar','dispensar')), autor uuid,
 primary key(sala_id,id), unique nulls not distinct(sala_id,sessao,cena,mecanismo,origem)
);
create index automacao_pendentes on rpg9.automacao_fila(sala_id,sessao,cena,criada) where decisao is null;
create index automacao_cena on rpg9.automacao_fila(cena);
alter table rpg9.automacao enable row level security;
alter table rpg9.automacao_origens enable row level security;
alter table rpg9.automacao_fila enable row level security;
revoke all on rpg9.automacao,rpg9.automacao_origens,rpg9.automacao_fila from public,anon,authenticated;

create function rpg9.auto_revisao(s uuid) returns int language sql stable set search_path='' as $$
 select coalesce(nullif(current_setting('rpg9.auto42',true),'')::int,
   (select max(revisao) from rpg9.automacao where sala_id=s),0)
$$;
create function rpg9.auto_origem(s uuid,t text,i uuid) returns int language sql stable set search_path='' as $$
 select coalesce((select revisao from rpg9.automacao_origens where sala_id=s and tipo=t and id=i),0)
$$;
create function rpg9.auto_gravar_origem() returns trigger language plpgsql set search_path='' as $$
declare v int:=rpg9.auto_revisao(new.sala_id);
begin
 if v>0 then
  insert into rpg9.automacao_origens values(new.sala_id,tg_table_name,new.id,v) on conflict do nothing;
 end if;
 return new;
end $$;
do $$declare t text;
begin
 foreach t in array array['acoes_cartas','testes_direcionados','fluxo_execucoes','propostas_taticas','duplas'] loop
  execute format('create trigger auto42_origem after insert on rpg9.%I for each row execute function rpg9.auto_gravar_origem()',t);
 end loop;
end $$;

create function rpg9.auto_regras(s uuid,v int default null) returns jsonb language sql stable set search_path='' as $$
 select coalesce((select regras from rpg9.automacao where sala_id=s and revisao=coalesce(v,rpg9.auto_revisao(s))),'{}')
$$;
-- Dentro de cada escopo a escolha para o mecanismo vence o padrão local.
create function rpg9.auto_ler(r jsonb,m text,c uuid,k uuid) returns text language sql immutable set search_path='' as $$
 select coalesce(r->>('carta:'||k||'/'||m),r->>('carta:'||k),
  r->>('cena:'||c||'/'||m),r->>('cena:'||c),r->>('mesa/'||m),r->>'mesa','original')
$$;
create function rpg9.auto_nivel(s uuid,m text,k uuid default null) returns text language sql stable set search_path='' as $$
 select rpg9.auto_ler(rpg9.auto_regras(s),m,rpg9.cena_atual(),k)
$$;
create function rpg9.auto_limite(niveis text[]) returns text language sql immutable set search_path='' as $$
 select case when 'manual'=any(niveis) then 'manual' when 'hibrido'=any(niveis) then 'hibrido'
  when 'original'=any(niveis) then 'original' else 'maximo' end
$$;
create function rpg9.auto_configurar(s uuid,d jsonb) returns void language plpgsql set search_path='' as $$
declare
 v int:=rpg9.auto_revisao(s); r jsonb:=rpg9.auto_regras(s,v);
 chave text:=d->>'escopo'; m text:=d->>'mecanismo'; n text:=d->>'nivel'; k uuid:=(d->>'carta')::uuid;
begin
 if v is distinct from (d->>'revisao')::int then raise exception 'A automação mudou. Atualize a mesa.'; end if;
 if coalesce(n,'') not in ('herdar','manual','hibrido','maximo') or
    coalesce(m,'') not in ('todos','dano','defesa','resistencia','condicao','gatilho','tempo','npc','chefe',
      'elementos','encontro','fluxo','missao','recompensa','xp','mundo') or
    coalesce(chave,'') not in ('mesa','cena','carta') or (chave='carta')<>(k is not null)
    or (chave='cena' and rpg9.cena_atual() is null)
    or (k is not null and (m not in ('todos','dano','defesa','resistencia','condicao','gatilho','tempo','npc','elementos','recompensa')
       or not exists(select from rpg9.cartas where id=k and sala_id=s and (estrutural is null or estrutural='habilidade'))))
 then raise exception 'Escopo, carta, mecanismo ou nível inválido.'; end if;
 chave:=chave||case chave when 'carta' then ':'||k when 'cena' then ':'||rpg9.cena_atual() else '' end
   ||case when m='todos' then '' else '/'||m end;
 if (r->>chave) is not distinct from nullif(n,'herdar') then return; end if;
 r:=case when n='herdar' then r-chave else r||jsonb_build_object(chave,n) end;
 if octet_length(r::text)>65536 then raise exception 'Revise a quantidade de exceções.'; end if;
 insert into rpg9.automacao values(s,v+1,r);
end $$;

-- Somente produtores internos podem agendar. A interface recebe o resumo, nunca o comando.
create function rpg9.auto_fila(s uuid,m text,n text,o text,t text,p text,d jsonb) returns boolean
language plpgsql set search_path='' as $$
begin
 if n is null or n not in ('manual','hibrido','arbitrar') then return false; end if;
 insert into rpg9.automacao_fila(sala_id,sessao,cena,mecanismo,nivel,revisao,origem,titulo,sugestao,dados)
 values(s,rpg9.sessao_ativa(s),rpg9.cena_atual(),m,n,rpg9.auto_revisao(s),o,t,p,d)
 on conflict do nothing;
 return true;
end $$;

-- Caso atômico: não descontar dano separadamente de uma condição ou interação que exige revisão.
create function rpg9.auto_partes(a rpg9.acoes_cartas,r jsonb) returns jsonb language plpgsql stable set search_path='' as $$
declare ms text[]:='{}'; cons jsonb:=a.consequencia;
begin
 if cons?'reserva_dano' then ms:=array_append(ms,'dano'); end if;
 if cons?'resistencia' or jsonb_path_exists(cons,'$.independentes[*].resistencia') then ms:=array_append(ms,'resistencia'); end if;
 if cons ?| array['independentes','ajustes','restricoes','titulo','texto','etiquetas'] or cardinality(ms)=0 then ms:=array_append(ms,'condicao'); end if;
 if cons?'latencia' then ms:=array_append(ms,'tempo'); end if;
 if cons ?| array['etiquetas_dano','etiquetas'] or cons#>'{resistencia,etiquetas}' is not null then
  if exists(select from rpg9.mesas where sala_id=a.sala_id and elementos_ativos) then
   ms:=ms||array['elementos','condicao'];
  end if;
 end if;
 return (select jsonb_object_agg(m,rpg9.auto_ler(r,m,a.cena_id,a.carta_id)) from unnest(ms)m);
end $$;

create function rpg9.auto_acao() returns trigger language plpgsql set search_path='' as $$
declare
 a rpg9.acoes_cartas:=new; s uuid:=a.sala_id; r jsonb; partes jsonb; ids uuid[]; pedido jsonb;
 marcador text:=current_setting('rpg9.auto42_acao',true); salva text:=current_setting('rpg9.auto42',true); sala public.salas;
begin
 if a.situacao<>'pendente' or (tg_op='UPDATE' and (old.defesa is not null or a.defesa is null))
    or a.cena_id is distinct from rpg9.cena_atual() or a.sessao_id is distinct from rpg9.sessao_ativa(s)
    or pg_trigger_depth()>5 then return null; end if;
 perform set_config('rpg9.auto42',rpg9.auto_origem(s,'acoes_cartas',a.id)::text,true);
 r:=rpg9.auto_regras(s);
 if r<>'{}' then
  perform set_config('rpg9.auto42_acao',a.id::text,true);
  begin
   if a.alvejado_id is not null and a.defesa is null then
    -- Só a defesa básica expressamente habilitada em NPC sem controlador delegado.
    if rpg9.auto_ler(r,'defesa',a.cena_id,a.carta_id)='maximo'
       and rpg9.auto_ler(r,'npc',a.cena_id,a.carta_id)='maximo'
       and exists(select from rpg9.comportamentos_npc where ficha_id=a.alvejado_id and ativo and defesa)
       and not exists(select from rpg9.invocacoes where sala_id=s and ficha_id=a.alvejado_id and controlador is not null and encerrada_em is null)
       and a.atributo_defesa is not null and exists(
         select from rpg9.fichas f where f.id=a.alvejado_id and f.sala_id=s and f.tipo='npc'
          and not coalesce((rpg9.condicao(s,f.id)->>'fora')::boolean,false)) then
     select * into strict sala from public.salas where id=s;
     perform rpg9.responder_ataque(sala,jsonb_build_object('id',a.id,'resposta','rolar'));
    end if;
   else
    partes:=rpg9.auto_partes(a,r);
    if not exists(select from jsonb_each_text(partes) where value<>'maximo')
       and not (a.consequencia?'invocacao' or jsonb_path_exists(a.consequencia,'$.independentes[*] ? (@.alvo == "escolher")'))
       and (not (a.consequencia?'reserva_dano') or a.dados->>'potencia' is not null)
       and (a.consequencia ?| array['reserva_dano','ajustes','restricoes','resistencia','independentes'])
       and (a.alvejado_id is null or a.defesa->'acertou'='true') then
     if a.alvejado_id is not null then ids:=array[a.alvejado_id];
     elsif a.dados?'alvos_taticos' then ids:=array(select value::uuid from jsonb_array_elements_text(a.dados->'alvos_taticos') order by 1);
     elsif a.dados?'pessoa_recarga' then ids:=array[(a.dados->>'pessoa_recarga')::uuid];
     elsif a.consequencia-'independentes'='{}' and not jsonb_path_exists(a.consequencia,'$.independentes[*] ? (@.alvo != "usuario")') then ids:=array[a.ficha_id];
     end if;
     if cardinality(ids)>0 and not (coalesce(a.consequencia->>'reserva_dano'='FV',false) and exists(
       select from rpg9.vinculos v join rpg9.cartas k on k.id=v.carta_id where v.sala_id=s and v.ficha_id=any(ids)
       and k.uso?'estrutura' and not v.no_monte and not v.descartada and v.quantidade>0)) then
      pedido:=jsonb_build_object('id',a.id,'decisao','aplicar','alvos',ids);
      perform rpg9.aplicar_consequencia(s,pedido);
     end if;
    end if;
   end if;
  exception when raise_exception or no_data_found or check_violation or data_exception or foreign_key_violation then
   -- A resposta e a rolagem já estão salvas. A ação pendente é o próprio pedido de arbitragem.
   null;
  end;
 end if;
 perform set_config('rpg9.auto42_acao',coalesce(marcador,''),true);
 perform set_config('rpg9.auto42',coalesce(salva,''),true);
 return null;
end $$;
create trigger zz_auto42_acao after insert or update of defesa on rpg9.acoes_cartas
 for each row execute function rpg9.auto_acao();

-- Impedir consultas/sincronizações de disparar NPCs. O mestre inicia uma atuação;
-- sugestão ambígua continua no painel normal, sem escolher um alvo narrativo.
create function rpg9.auto_npc(s public.salas,d jsonb) returns jsonb language plpgsql set search_path='' as $$
declare v jsonb; o jsonb; n text; ctx jsonb;
begin
 v:=rpg9.comportamento_npc(s,'sugerir_npc',d);
 ctx:=v->'contexto'; o:=v#>'{opcoes,0}';
 if ctx->'revisao' is distinct from d->'revisao' or ctx->'turno' is distinct from d->'turno'
    or rpg9.auto_revisao(s.id) is distinct from (d->>'politica')::int then
  raise exception 'NPC, turno ou automação alterados. Atualize a mesa.';
 end if;
 n:=rpg9.auto_nivel(s.id,'npc',(o->>'carta_id')::uuid);
 if n<>'maximo' or o is null or jsonb_array_length(o->'alvos')>1
    or exists(select from rpg9.invocacoes where sala_id=s.id and ficha_id=(ctx->>'ficha_id')::uuid
              and controlador is not null and encerrada_em is null) then
  return jsonb_build_object('arbitrar',true,'nivel',n);
 end if;
 return rpg9.comportamento_npc(s,'confirmar_npc',ctx||jsonb_build_object('contexto',ctx,'carta_id',o->'carta_id',
  'pa',o->'pa','revisao_carta',o->'revisao','alvo_id',o#>'{alvos,0,id}','revisao_alvo',o#>'{alvos,0,revisao}'));
end $$;

-- A passagem de tempo inteira é indivisível. Expiração, ativação e recarga nunca ficam
-- em lados opostos de uma aprovação. Não adiantar o instante para montar a prévia.
create function rpg9.auto_tempo(s uuid,op text,d jsonb) returns boolean language plpgsql set search_path='' as $$
<<base_tempo>>
declare m rpg9.mesas:=rpg9.mesa_da_cena(s); r jsonb:=rpg9.auto_regras(s); ate bigint;
 n text; origem text; resumo text; qtd int; un int;
begin
 if r='{}' then return false; end if;
 if op='avancar_relogio' then
  un:=rpg9.minutos_por_unidade(d->>'unidade');
  if un is null or coalesce((d->'quantidade')::text,'') !~ '^[1-9][0-9]{0,3}$'
     or (d->>'minuto')::bigint is distinct from m.minuto_narrativo then raise exception 'Revise o horário e a duração.'; end if;
  ate:=m.minuto_narrativo+un::bigint*(d->>'quantidade')::int;
  origem:='min/'||m.minuto_narrativo;
  resumo:=format('Avançar %s min até o minuto %s',ate-m.minuto_narrativo,ate);
 else
  if (d->>'turno')::int is distinct from m.turno then raise exception 'Turno alterado.'; end if;
  origem:='turno/'||m.cena_acoes||'/'||m.turno;
  resumo:=format('Iniciar turno %s',m.turno+1);
 end if;
 select rpg9.auto_limite(array_agg(rpg9.auto_ler(r,'tempo',z.c,z.k))),count(*)-1 into n,qtd from (
  select rpg9.cena_atual() c,null::uuid k
  union all
  select e.cena_id,(e.dados_ativacao->>'carta_origem')::uuid from rpg9.efeitos e where e.sala_id=s and not e.fim_manual and
   ((not e.ativado and e.ativar_minuto between m.minuto_narrativo+1 and ate)
     or e.expira_minuto between m.minuto_narrativo+1 and ate
     or (ate is null and e.cena_id is not distinct from rpg9.cena_atual()
       and ((not e.ativado and e.ativar_turno=m.turno+1) or (e.ativado and not e.instantaneo and rpg9.efeito_ativo(e,m.turno)))))
  union all
  select c.id,t.carta_id from rpg9.recargas_narrativas t left join rpg9.cenas c on c.id=t.chat_id and c.sala_id=s
   where t.sala_id=s and t.libera_minuto between m.minuto_narrativo+1 and ate
 ) z;
 if n not in ('manual','hibrido') then return false; end if;
 if exists(select from rpg9.automacao_fila q where q.sala_id=s and q.cena is not distinct from rpg9.cena_atual()
  and q.sessao is not distinct from m.sessao_ativa_id and q.mecanismo='tempo' and q.decisao is null
  and q.dados->>'base'=base_tempo.origem) then raise exception 'Já existe um avanço para confirmar em Automação.'; end if;
 return rpg9.auto_fila(s,'tempo',n,origem||'/'||gen_random_uuid(),resumo,format('%s efeito(s) ou recarga(s) no intervalo.',qtd),
  jsonb_build_object('base',origem,'op',op,'pedido',d,'rodada',m.cena_acoes));
end $$;

create function rpg9.auto_encontro() returns trigger language plpgsql set search_path='' as $$
declare s uuid:=new.sala_id;
begin
 if new.cena_id is not null and new.estado='pendente' and new.evento is not null
   and new.origem<>'fixo' and new.sessao_id is not distinct from rpg9.sessao_ativa(s)
   and rpg9.auto_ler(rpg9.auto_regras(s),'encontro',new.cena_id,null)='maximo'
   and (jsonb_array_length(new.evento->'elenco')>0 or nullif(trim(new.evento->>'relato'),'') is not null) then
  begin
   perform rpg9.resolver_encontro(s,(select m from rpg9.mesas m where sala_id=s),new.cena_id,'confirmar',jsonb_build_object('id',new.id));
  exception when raise_exception or no_data_found or check_violation or foreign_key_violation then
   null; -- Mantém a proposta reservada original para o mestre.
  end;
 end if;
 return null;
end $$;
create trigger auto42_encontro after insert on rpg9.propostas_encontros for each row execute function rpg9.auto_encontro();

create function rpg9.auto_premio(d rpg9.diario) returns boolean language sql set search_path='' as $$
 select case when d.itens='[]' or d.entregue_em is not null then false else
  rpg9.auto_fila(d.sala_id,'recompensa',
   case when d.destino_id is null and rpg9.auto_nivel(d.sala_id,'recompensa')='maximo' then 'arbitrar'
    else rpg9.auto_limite(array(select rpg9.auto_nivel(d.sala_id,'recompensa',(i->>'carta_id')::uuid)
      from jsonb_array_elements(d.itens)i)) end,
   d.id::text,d.titulo,coalesce((select 'Entregar a '||f.nome||' · '||(select string_agg(k.nome||' × '||(i->>'quantidade'),', ')
     from jsonb_array_elements(d.itens)i join rpg9.cartas k on k.id=(i->>'carta_id')::uuid and k.sala_id=d.sala_id)
     from rpg9.fichas f where f.id=d.destino_id),'Defina o destino no Diário.'),
    jsonb_build_object('id',d.id,'destino',d.destino_id,'itens',d.itens)) end
$$;

-- A resistência salva primeiro o dado e o desfecho. Só o efeito resultante fica para decisão.
create function rpg9.auto_resistencia(s uuid,t rpg9.testes_direcionados,ok boolean) returns boolean
language plpgsql set search_path='' as $$
declare k uuid; n text;
begin
 if not (t.regra?'consequencia_do_uso') and (ok or coalesce(t.regra->'ajustes','{}')='{}'
    and not exists(select from rpg9.acoes_cartas a where a.sala_id=s and a.id=t.lote and a.consequencia?'resistencia')) then return false; end if;
 if t.regra?'consequencia_do_uso' and t.regra->'consequencia_do_uso'->(case when ok then 'sucesso' else 'falha' end) is null then return false; end if;
 select carta_id into k from rpg9.acoes_cartas where sala_id=s and id=coalesce((t.regra->>'acao_origem')::uuid,t.lote);
 n:=rpg9.auto_limite(array[rpg9.auto_nivel(s,'resistencia',k),rpg9.auto_nivel(s,'condicao',k)]);
 return rpg9.auto_fila(s,'resistencia',n,t.id::text,t.titulo,case when ok then 'Sucesso' else 'Falha' end||
   ' · aplicar a consequência registrada a '||(select nome from rpg9.fichas where id=t.ficha_id),jsonb_build_object('id',t.id,'ok',ok));
end $$;

create function rpg9.auto_decidir(s uuid,p jsonb) returns void language plpgsql set search_path=''
 as $$
declare
 q rpg9.automacao_fila; d jsonb; op text:=p->>'decisao'; i uuid; f uuid;
 j rpg9.diario; w rpg9.mundo_decisoes; h rpg9.chefes; t rpg9.testes_direcionados; ficha rpg9.fichas;
begin
 select * into q from rpg9.automacao_fila where sala_id=s and id=(p->>'id')::uuid
   and sessao is not distinct from rpg9.sessao_ativa(s) and cena is not distinct from rpg9.cena_atual() for update;
 if q.id is null or coalesce(op,'') not in ('confirmar','dispensar') then raise exception 'Pendência indisponível.'; end if;
 if q.decisao=op then return; end if;
 if q.decisao is not null then raise exception 'Pendência já resolvida.'; end if;
 update rpg9.automacao_fila set decisao=op,autor=auth.uid() where sala_id=s and id=q.id;
 if op='dispensar' then return; end if;
 perform set_config('rpg9.auto42',q.revisao::text,true);
 d:=q.dados; i:=(d->>'id')::uuid; f:=(d->>'ficha')::uuid;
 if f is not null and not rpg9.ficha_na_cena(s,f) then raise exception 'A ficha deixou a cena.'; end if;
 case q.mecanismo
 when 'tempo' then
  if (rpg9.mesa_da_cena(s)).cena_acoes is distinct from (d->>'rodada')::int then raise exception 'Cena alterada.'; end if;
  perform set_config('rpg9.auto42_tempo',q.revisao::text,true);
  perform rpg9.operar(s,d->>'op',d->'pedido');
  perform set_config('rpg9.auto42_tempo','',true);
 when 'encontro' then
  if rpg9.minuto_da_mesa(s) is distinct from (d->>'minuto')::bigint or not exists(
   select from rpg9.tabelas_encontros z join rpg9.posicoes_mundi pos on pos.sala_id=s and pos.local_id=z.local_id
   where z.sala_id=s and z.id=i and z.ativa and to_jsonb(z)=d->'tabela')
   then raise exception 'Horário, região ou tabela mudou. Use Encontros para um novo sorteio.'; end if;
  perform rpg9.sortear_encontro((select z from rpg9.tabelas_encontros z where z.sala_id=s and z.id=i),
    (select z from rpg9.mesas z where z.sala_id=s),d->>'origem',q.cena,(d->>'viagem')::uuid,q.id);
 when 'gatilho' then
  perform set_config('rpg9.auto42_gatilho',q.origem,true);
  perform rpg9.disparar_gatilhos(s,d->>'evento',d->>'origem',f,(d->>'carta')::uuid,(d->>'oponente')::uuid,
    (d->>'natural')::int,(d->>'faces')::int);
  perform set_config('rpg9.auto42_gatilho','',true);
  if not exists(select from rpg9.efeitos where sala_id=s and id=q.origem::uuid) then raise exception 'O gatilho perdeu os requisitos.'; end if;
 when 'chefe' then
  select * into h from rpg9.chefes where sala_id=s and ficha_id=f and cena_id=q.cena and automatica for update;
  if h.revisao is distinct from (d->>'rev')::int or not rpg9.chefe_no_contexto(s,q.cena,f) then raise exception 'Revise a fase atual.'; end if;
  perform rpg9.aplicar_fase(f,(d->>'fase')::int,d->>'motivo',d->>'origem');
 when 'resistencia' then
  select * into strict t from rpg9.testes_direcionados where sala_id=s and id=i and chat_id is not distinct from rpg9.chat_atual(s)
   and resolvido_em is not null and not cancelado and resultado->'sucesso'=d->'ok' for update;
  select * into strict ficha from rpg9.fichas where sala_id=s and id=t.ficha_id and rpg9.ficha_na_cena(s,id);
  if t.regra?'consequencia_do_uso' then perform rpg9.desfecho_do_uso(s,t,(d->>'ok')::boolean);
  else perform rpg9.aplicar_falha_direcionada(s,ficha,t); end if;
 when 'missao','recompensa','xp' then
  select * into strict j from rpg9.diario where sala_id=s and id=i for update;
  if q.mecanismo='missao' then
   if j.revisao is distinct from (d->>'rev')::int or j.mundo_bloqueado or not rpg9.reputacao_permite(s,'missao',i,null,f) then
    raise exception 'Confira o progresso e os requisitos da missão.'; end if;
   if not rpg9.registrar_progresso_diario(j,(d->>'marco')::uuid,(d->>'valor')::int,f) then raise exception 'Marco já registrado.'; end if;
  elsif q.mecanismo='recompensa' then
   if j.itens is distinct from d->'itens' or j.destino_id is distinct from (d->>'destino')::uuid then raise exception 'Recompensa alterada.'; end if;
   if not rpg9.recompensar_diario(j,j.destino_id) then raise exception 'Confira a entrega e o destino no Diário.'; end if;
  else
   if not exists(select from rpg9.xp_diario where sala_id=s and diario_id=i and revisao=(d->>'rev')::int) then raise exception 'XP alterado.'; end if;
   if not rpg9.xp_entregar_diario(s,i) then raise exception 'Revise o XP e os destinatários.'; end if;
  end if;
  perform rpg9.sinalizar_diario(s);
 when 'mundo' then
  select * into strict w from rpg9.mundo_decisoes where sala_id=s and id=i and ativa and resultado is null and revisao=(d->>'rev')::int for update;
  perform rpg9.mundo_resolver(w,d->'opcao',q.id,d->>'chave',f,null);
  perform rpg9.mundo_sinal(s);
 else raise exception 'Mecanismo inválido.';
 end case;
end $$;

create function rpg9.auto_painel(s uuid) returns jsonb language plpgsql stable set search_path='' as $$
declare c uuid:=rpg9.cena_atual(); sess uuid:=rpg9.sessao_ativa(s); v int:=rpg9.auto_revisao(s);
begin
 return jsonb_build_object('revisao',v,'regras',coalesce((select jsonb_object_agg(key,value)
  from jsonb_each(rpg9.auto_regras(s,v)) where key not like 'cena:%' or split_part(key,'/',1)='cena:'||c),'{}'),
 'fila',coalesce((select jsonb_agg(jsonb_build_object('id',id,'mecanismo',mecanismo,'nivel',nivel,'titulo',titulo,
 'sugestao',sugestao,'revisao',revisao) order by criada,id) from rpg9.automacao_fila where sala_id=s
 and sessao is not distinct from sess and cena is not distinct from c and decisao is null),'[]'),
 'acoes',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'nome',a.nome,'personagem',a.personagem,
 'custo',a.custo,'potencia',a.dados->'potencia','alvo',a.dados->>'alvo_direcionado',
 'efeito',a.consequencia->>'titulo','reserva',a.consequencia->>'reserva_dano','revisao',coalesce(h.revisao,0),
 'aguarda',a.alvejado_id is not null and a.defesa is null,'niveis',rpg9.auto_partes(a,coalesce(h.regras,'{}'))||
 case when a.alvejado_id is null then '{}'::jsonb else jsonb_build_object('defesa',rpg9.auto_ler(h.regras,'defesa',c,a.carta_id)) end)
 order by a.criada_em,a.id) from rpg9.acoes_cartas a left join rpg9.automacao_origens o on o.sala_id=s and o.tipo='acoes_cartas' and o.id=a.id
 left join rpg9.automacao h on h.sala_id=s and h.revisao=o.revisao
 where a.sala_id=s and a.cena_id is not distinct from c and a.sessao_id is not distinct from sess and a.situacao='pendente'),'[]'),
 'pausas',(select count(*) from rpg9.fluxo_execucoes x join rpg9.fluxos m on m.sala_id=x.sala_id and m.id=x.modelo
  where x.sala_id=s and x.situacao='pausada' and m.cena_id is not distinct from c and m.sessao_id is not distinct from sess),
 'encontros',(select count(*) from rpg9.propostas_encontros where sala_id=s and sessao_id is not distinct from sess
   and cena_id is not distinct from c and estado='pendente'));
end $$;

-- Pequenas inserções verificadas no motor instalado. Falhar se um ponto foi alterado,
-- em vez de reinstalar versões antigas de funções que evoluíram em outras etapas.
create function pg_temp.integrar42(fn text,de text,para text) returns void language plpgsql set search_path='' as $$
declare src text;
begin
 select pg_get_functiondef(oid) into strict src from pg_proc where pronamespace='rpg9'::regnamespace and proname=fn;
 if strpos(src,de)=0 or strpos(substr(src,strpos(src,de)+length(de)),de)>0 then raise exception 'Trecho divergente em %: %',fn,de; end if;
 execute replace(src,de,para);
end $$;
select pg_temp.integrar42('estado',$a$return jsonb_build_object('ambiente_elemental'$a$,
 $a$return case when v_mestre then jsonb_build_object('automacao',rpg9.auto_painel(p_sala)) else '{}'::jsonb end
 ||jsonb_build_object('ambiente_elemental'$a$);

select pg_temp.integrar42('operar',$a$    case p_acao$a$,$a$
    if p_acao in ('automacao_configurar','automacao_decidir','automacao_npc') then
      if v_sala.mestre_id is distinct from auth.uid() or not (p_dados ?& array['cena_id','sessao_id'])
       or (p_dados->>'cena_id')::uuid is distinct from rpg9.cena_atual()
       or (p_dados->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(p_sala)
       or (rpg9.cena_atual() is not null and not exists(select from rpg9.cenas where sala_id=p_sala and id=rpg9.cena_atual()
        and sessao_id is not distinct from rpg9.sessao_ativa(p_sala) and estado='aberta')) then
       raise insufficient_privilege using message='Apenas o mestre na cena ativa pode administrar a automação.';
      end if;
      if p_acao='automacao_npc' then return rpg9.auto_npc(v_sala,p_dados);
      elsif p_acao='automacao_configurar' then perform rpg9.auto_configurar(p_sala,p_dados);
      else perform rpg9.auto_decidir(p_sala,p_dados); perform set_config('rpg9.auto42','',true); end if;
      perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||p_sala::text,true);
      return '{}';
    elsif p_acao in ('responder_ataque','resolver_acao','validar_avulsa','refazer_avulsa','rolar_avulsa',
                     'rolar_teste_direcionado','cancelar_teste_direcionado') then
      perform set_config('rpg9.auto42',rpg9.auto_origem(p_sala,case when p_acao in ('rolar_teste_direcionado','cancelar_teste_direcionado')
       or (p_acao in ('validar_avulsa','refazer_avulsa','rolar_avulsa') and p_dados->>'origem'='resistencia')
       then 'testes_direcionados' else 'acoes_cartas' end,(p_dados->>'id')::uuid)::text,true);
    elsif p_acao in ('avancar_relogio','avancar') then
      if nullif(current_setting('rpg9.auto42_tempo',true),'') is not null then
       perform set_config('rpg9.auto42',current_setting('rpg9.auto42_tempo'),true);
      elsif rpg9.auto_tempo(p_sala,p_acao,p_dados) then
       perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||p_sala::text,true);
       return '{"aguarda_automacao":true}';
      end if;
    end if;
    case p_acao$a$);
select pg_temp.integrar42('operar_tatica',$a$perform rpg9.usar_cartas_interno(s,acao,false,p.faces,false,p.autor,p.id,ids);$a$,
 $a$perform set_config('rpg9.auto42',rpg9.auto_origem(s.id,'propostas_taticas',p.id)::text,true);
                perform rpg9.usar_cartas_interno(s,acao,false,p.faces,false,p.autor,p.id,ids);
                perform set_config('rpg9.auto42','',true);$a$);
select pg_temp.integrar42('operar_dupla',$a$return coalesce(retorno,'{}');$a$,$a$if op='executar' then perform set_config('rpg9.auto42','',true); end if;
    return coalesce(retorno,'{}');$a$);
select pg_temp.integrar42('operar',$a$    return jsonb_build_object('id', v_id, 'evento', v_evento);$a$,
 $a$    perform set_config('rpg9.auto42','',true);
    return jsonb_build_object('id', v_id, 'evento', v_evento);$a$);
select pg_temp.integrar42('fluxo_avancar',$a$declare
 f rpg9.fichas;$a$,$a$declare
 salva42 text:=current_setting('rpg9.auto42',true); f rpg9.fichas;$a$);
select pg_temp.integrar42('fluxo_avancar',$a$ update rpg9.fluxo_execucoes set atual=$a$,
 $a$ perform set_config('rpg9.auto42',coalesce(salva42,''),true);
 update rpg9.fluxo_execucoes set atual=$a$);
select pg_temp.integrar42('operar_dupla',$a$elsif op='executar' then$a$,$a$elsif op='executar' then
                perform set_config('rpg9.auto42',rpg9.auto_origem(s.id,'duplas',p.id)::text,true);$a$);

-- O marcador é produzido pela função de trigger, jamais por campos no pedido.
select pg_temp.integrar42('responder_ataque',$a$ficha.tipo='npc' and not mestre and not rpg9.delegada$a$,
 $a$ficha.tipo='npc' and not mestre and not (resposta='rolar' and pg_trigger_depth()>0
  and current_setting('rpg9.auto42_acao',true) is not distinct from ataque.id::text) and not rpg9.delegada$a$);
select pg_temp.integrar42('responder_ataque',$a$    return rpg9.resumir_evento$a$,$a$
    if acertou and exists(select from rpg9.acoes_cartas where id=ataque.id and situacao='aplicada') then
      trecho:=trecho||' · Consequência automática';
      acertou:=null;
    end if;
    return rpg9.resumir_evento$a$);
select pg_temp.integrar42('responder_ataque',$a$case when acertou then 'Atingiu · Mestre confirma a consequência' else concat_ws$a$,
 $a$case when acertou is null then 'Atingiu' when acertou then 'Atingiu · Mestre confirma a consequência' else concat_ws$a$);
select pg_temp.integrar42('responder_ataque',$a$case when acertou then 'Atingiu · Mestre confirma a consequência' else 'Defendeu'$a$,
 $a$case when acertou is null then 'Atingiu · Consequência automática' when acertou then 'Atingiu · Mestre confirma a consequência' else 'Defendeu'$a$);
select pg_temp.integrar42('aplicar_consequencia',$a$if (p_dados?'revisao_elemental'$a$,
 $a$if current_setting('rpg9.auto42_acao',true) is distinct from a.id::text and (p_dados?'revisao_elemental'$a$);
select pg_temp.integrar42('resolver_teste_direcionado',$a$if teste.regra ? 'consequencia_do_uso' then$a$,
 $a$if rpg9.auto_resistencia(p_sala.id,teste,passou) then desfecho:=' · Aguarda decisão do mestre.';
    elsif teste.regra ? 'consequencia_do_uso' then$a$);

-- Guardar o evento confirmado e verificar novamente o gatilho específico ao executar.
select pg_temp.integrar42('disparar_gatilhos',$a$    if transicao then$a$,
 $a$    if transicao and nullif(current_setting('rpg9.auto42_gatilho',true),'') is null then$a$);
select pg_temp.integrar42('disparar_gatilhos',$a$        update rpg9.efeitos set fim_manual=true where regra_gatilho=regra$a$,
 $a$        if nullif(current_setting('rpg9.auto42_gatilho',true),'') is not null then
            if efeito::text<>current_setting('rpg9.auto42_gatilho') then continue; end if;
            if not exists(select from rpg9.automacao_fila q where q.sala_id=sala and q.mecanismo='gatilho'
              and q.origem=efeito::text and q.decisao='confirmar' and q.dados->'regra'=item.config) then raise exception 'Gatilho alterado.'; end if;
            if evento in ('equipar','vincular') and not exists(
              select from rpg9.vinculos v where v.sala_id=sala and v.ficha_id=portador and v.carta_id=carta
               and not v.descartada and not v.no_monte and v.quantidade>0 and (evento<>'equipar' or v.empunhada))
              and not exists(select from rpg9.fichas f where f.id=portador and rpg9.tem_modelo(f,carta))
            then raise exception 'O vínculo já não está ativo.'; end if;
            if transicao then vinculo:=md5(concat_ws('/',sala,portador,carta))::uuid; end if;
        elsif rpg9.auto_fila(sala,'gatilho',rpg9.auto_limite(array[rpg9.auto_nivel(sala,'gatilho',item.id),
          case when item.config->'efeito' ?| array['restricoes','remover_condicao'] then rpg9.auto_nivel(sala,'condicao',item.id) else 'maximo' end]),
          efeito::text,format('%s · %s',evento,(select nome from rpg9.cartas where id=item.id)),
          format('%s em %s',item.config#>>'{efeito,titulo}',(select nome from rpg9.fichas where id=alvo)),
          jsonb_build_object('evento',evento,'origem',origem,'ficha',portador,'carta',carta,'oponente',oponente,
          'natural',natural_dx,'faces',faces,'regra',item.config)) then continue;
        end if;
        update rpg9.efeitos set fim_manual=true where regra_gatilho=regra$a$);
select pg_temp.integrar42('disparar_gatilhos',$a$    if evento in ('acertar'$a$,
 $a$    if nullif(current_setting('rpg9.auto42_gatilho',true),'') is null and evento in ('acertar'$a$);

select pg_temp.integrar42('avaliar_fase',$a$if alvo is not null then perform rpg9.aplicar_fase$a$,
 $a$if alvo is not null and not rpg9.auto_fila(s,'chefe',rpg9.auto_nivel(s,'chefe'),
  concat_ws('/',f,h.revisao,alvo),format('%s · %s',(select nome from rpg9.fichas where id=f),coalesce(evento,'limiar de reserva')),
  format('Fase %s → %s · %s',h.atual,alvo,h.fases->(alvo-1)->>'nome'),
  jsonb_build_object('ficha',f,'rev',h.revisao,'fase',alvo,'motivo',coalesce(evento,'limiar de reserva'),'origem',p_origem))
 then perform rpg9.aplicar_fase$a$);
select pg_temp.integrar42('desfecho_diario',$a$        if rpg9.registrar_progresso_diario$a$,
 $a$        if rpg9.auto_fila(sala,'missao',rpg9.auto_nivel(sala,'missao'),d.id||'/'||fonte,d.titulo,
          format('Progresso %s → %s de %s',d.progresso,least(d.meta,d.progresso+coalesce(d.avanco,d.meta)),d.meta),
          jsonb_build_object('id',d.id,'rev',d.revisao,'marco',fonte,'ficha',ficha,'valor',least(d.meta,d.progresso+coalesce(d.avanco,d.meta))))
          then continue; end if;
        if rpg9.registrar_progresso_diario$a$);
select pg_temp.integrar42('publicar_conclusoes_diario',$a$perform rpg9.recompensar_diario(d,d.destino_id);$a$,
 $a$if not rpg9.auto_premio(d) then
          if not rpg9.recompensar_diario(d,d.destino_id) and d.itens<>'[]' and rpg9.auto_revisao(d.sala_id)>0 then
           perform rpg9.auto_fila(d.sala_id,'recompensa','arbitrar',d.id::text,d.titulo,'Confira a entrega no Diário.',
             jsonb_build_object('id',d.id,'destino',d.destino_id,'itens',d.itens));
          end if;
        end if;$a$);
select pg_temp.integrar42('xp_conclusao_diario',$a$   perform rpg9.xp_entregar_diario(new.sala_id,new.id);$a$,
 $a$   if not coalesce((select rpg9.auto_fila(new.sala_id,'xp',rpg9.auto_nivel(new.sala_id,'xp'),new.id::text,new.titulo,
     format('Conceder %s XP',x.xp),jsonb_build_object('id',new.id,'rev',x.revisao))
     from rpg9.xp_diario x where x.sala_id=new.sala_id and x.diario_id=new.id),false) then
     if not rpg9.xp_entregar_diario(new.sala_id,new.id) and rpg9.auto_revisao(new.sala_id)>0 then
      perform rpg9.auto_fila(new.sala_id,'xp','arbitrar',new.id::text,new.titulo,'Confira os destinatários e os limites de XP.',
         jsonb_build_object('id',new.id,'rev',x.revisao)) from rpg9.xp_diario x where x.sala_id=new.sala_id and x.diario_id=new.id;
     end if;
   end if;$a$);
select pg_temp.integrar42('mundo_evento',$a$   perform rpg9.mundo_resolver$a$,
 $a$   if rpg9.auto_fila(s,'mundo',rpg9.auto_nivel(s,'mundo'),(r.dec).id||'/'||(r.dec).revisao,(r.dec).nome,
     r.op->>'nome',jsonb_build_object('id',(r.dec).id,'rev',(r.dec).revisao,'ficha',f,'opcao',r.op,'chave',chave))
    then continue; end if;
   perform rpg9.mundo_resolver$a$);

-- O cursor, o grafo, os testes e as escolhas são os do editor da Etapa 39.
select pg_temp.integrar42('fluxo_avancar',$a$ if x.situacao not in$a$,
 $a$ perform set_config('rpg9.auto42',rpg9.auto_origem(s.id,'fluxo_execucoes',x.id)::text,true);
 if x.situacao not in$a$);
select pg_temp.integrar42('fluxo_avancar',$a$   registro:=jsonb_build_object('id',x.atual$a$,
 $a$   if comando='seguir' and t not in ('mensagem','escolha','teste','fim','inicio') and (
       rpg9.auto_nivel(s.id,'fluxo')='manual' or
       (t in ('premio','recurso','condicao','remover','mundo','revelar','cena') and (
         rpg9.auto_nivel(s.id,'fluxo')='hibrido' or
         rpg9.auto_nivel(s.id,case when t='premio' then 'recompensa' when t in ('condicao','remover') then 'condicao'
           when t='mundo' then 'mundo' when t='recurso' then 'dano' else 'fluxo' end,
           case when t='premio' then a::uuid end) in ('manual','hibrido')))) then
     x.situacao:='pausada'; exit;
   end if;
   registro:=jsonb_build_object('id',x.atual$a$);
-- Em Manual, não sortear a tabela de relógio/viagem sem pedido explícito.
select pg_temp.integrar42('verificar_encontros',$a$        perform rpg9.sortear_encontro(t,m,origem,cena,viagem,gen_random_uuid());$a$,
 $a$        if cena is not distinct from rpg9.cena_atual() and rpg9.auto_nivel(sala,'encontro')='manual' then
            perform rpg9.auto_fila(sala,'encontro','manual',t.id||'/'||m.minuto_narrativo,t.nome,
              'Sortear o encontro previsto. A confirmação do evento é feita em Encontros.',
              jsonb_build_object('id',t.id,'minuto',m.minuto_narrativo,'tabela',t,'origem',origem,'viagem',viagem));
        else
            perform rpg9.sortear_encontro(t,m,origem,cena,viagem,gen_random_uuid());
        end if;$a$);
select pg_temp.integrar42('resistencia_avulsa',$a$if teste.regra?'consequencia_do_uso' then desfecho:=$a$,
 $a$if rpg9.auto_resistencia(s.id,teste,passou) then desfecho:='Aguarda decisão do mestre.';
                elsif teste.regra?'consequencia_do_uso' then desfecho:=$a$);
select pg_temp.integrar42('resistencia_avulsa',$a$else 'Atingiu · Consequência pendente do mestre' end;$a$,
 $a$when exists(select from rpg9.acoes_cartas where id=id_origem and situacao='aplicada') then 'Atingiu · Consequência automática'
                  else 'Atingiu · Consequência pendente do mestre' end;$a$);
-- Se faltar informação em uma execução automática, preservar o cursor e o que já foi
-- confirmado. Comandos humanos inválidos continuam produzindo os erros do editor.
do $protege$
declare f regprocedure:='rpg9.fluxo_avancar(public.salas,rpg9.fluxo_execucoes,text,text)'::regprocedure;
 src text:=pg_get_functiondef(f); parte text;
begin
 parte:=substring(src from strpos(src,'   if comando=''arbitrar'' then') for
  strpos(src,'   x.passos:=x.passos||(registro')-strpos(src,'   if comando=''arbitrar'' then'));
 if parte is null or length(parte)<1000 then raise exception 'Cursor de fluxo divergente.'; end if;
 execute replace(src,parte,'   begin '||parte||$a$
   exception when no_data_found or raise_exception or check_violation or foreign_key_violation or data_exception then
     if comando<>'seguir' or rpg9.auto_nivel(s.id,'fluxo')='original' then raise; end if;
     x.situacao:='pausada'; exit;
   end;
$a$);
end $protege$;
select pg_temp.integrar42('mundo_evento',$a$   update rpg9.mundo_decisoes set ativa=false$a$,
 $a$   if rpg9.auto_nivel(s,'mundo')='maximo' then
     perform rpg9.auto_fila(s,'mundo','arbitrar',(r.dec).id||'/'||(r.dec).revisao,(r.dec).nome,
       'Revise os requisitos de '||(r.op->>'nome'),jsonb_build_object('id',(r.dec).id,'rev',(r.dec).revisao,'ficha',f,'opcao',r.op,'chave',chave));
     continue;
   end if;
   update rpg9.mundo_decisoes set ativa=false$a$);
do $$declare fn regprocedure;
begin
 for fn in select oid::regprocedure from pg_proc where pronamespace='rpg9'::regnamespace and proname in ('auto_revisao','auto_origem','auto_gravar_origem','auto_regras','auto_ler','auto_nivel','auto_limite','auto_configurar','auto_fila','auto_partes','auto_acao','auto_npc','auto_tempo','auto_encontro','auto_premio','auto_resistencia','auto_decidir','auto_painel') loop
  execute format('revoke all on function %s from public,anon,authenticated',fn);
 end loop;
end $$;
