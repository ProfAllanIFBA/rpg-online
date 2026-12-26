-- Etapa 36: tarefas discretas, por cena e ficha; nenhum temporizador real.
create table rpg9.acampamentos (
 sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
 cena_id uuid primary key references rpg9.cenas(id) on delete cascade,
 aberto boolean not null default false, revisao int not null default 1
);
create table rpg9.acampamento_atividades (
 id uuid primary key, sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
 cena_id uuid not null references rpg9.acampamentos(cena_id) on delete cascade,
 nome text not null check(length(nome) between 1 and 100),
 tipo text not null check(tipo in ('descanso','fabricacao','reparacao','estudo','treinamento','conversa','condicao')),
 visivel boolean not null, regra jsonb not null, revisao int not null default 1
);
create index acampamento_atividades_cena on rpg9.acampamento_atividades(cena_id);
create table rpg9.acampamento_tarefas (
 id uuid primary key, sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
 cena_id uuid not null references rpg9.acampamentos(cena_id) on delete cascade,
 atividade_id uuid not null references rpg9.acampamento_atividades(id),
 ficha_id uuid not null references rpg9.fichas(id) on delete cascade,
 autor uuid not null, nome text not null, tipo text not null, regra jsonb not null,
 pedido jsonb not null, inicio bigint not null, prazo bigint not null,
 estado text not null default 'andamento' check(estado in ('andamento','concluida','falhou','interrompida','cancelada')),
 trabalho_id uuid references rpg9.trabalhos(id) on delete set null,
 teste jsonb, desfecho text, revisao int not null default 1,
 historico jsonb not null default '[]'
);
create unique index acampamento_uma_tarefa on rpg9.acampamento_tarefas(ficha_id) where estado='andamento';
create index acampamento_prazo on rpg9.acampamento_tarefas(sala_id,prazo) where estado='andamento';
create index acampamento_tarefas_cena on rpg9.acampamento_tarefas(cena_id,inicio);
alter table rpg9.acampamentos enable row level security;
alter table rpg9.acampamento_atividades enable row level security;
alter table rpg9.acampamento_tarefas enable row level security;
revoke all on rpg9.acampamentos,rpg9.acampamento_atividades,rpg9.acampamento_tarefas from public,anon,authenticated;

create function rpg9.acampamento_validar(s uuid,tipo text,r jsonb) returns void
language plpgsql set search_path='' as $$
declare k text; v jsonb; receita rpg9.receitas;
begin
 if jsonb_typeof(r) is distinct from 'object' or octet_length(r::text)>8000
 or r-array['minutos','nivel','carta_id','custos','recupera','teste','xp','condicao','receita_id','sucesso','falha']<>'{}'
 or coalesce(r->>'nivel','1') !~ '^[1-9][0-9]{0,3}$'
 or coalesce(r->>'xp','0') !~ '^(0|[1-9][0-9]{0,5})$'
 or length(coalesce(r->>'sucesso',''))>1000 or length(coalesce(r->>'falha',''))>1000
 then raise exception 'Confira a regra da atividade.'; end if;
 if tipo in ('fabricacao','reparacao') then
  select * into receita from rpg9.receitas q where q.sala_id=s and q.id=(r->>'receita_id')::uuid;
  if not found or receita.regra->>'tipo'<>(case when tipo='fabricacao' then 'fabricar' else 'reparar' end)
    or (receita.regra->>'duracao')::int<1 or r?'teste' then raise exception 'Escolha receita de duração positiva da Oficina; seu teste e duração são próprios.'; end if;
 else
  if r?'receita_id' or coalesce(r->>'minutos','') !~ '^[1-9][0-9]{0,5}$' then raise exception 'Defina de 1 a 999.999 minutos narrativos.'; end if;
 end if;
 if r?'carta_id' and not exists(select from rpg9.cartas c where c.sala_id=s and c.id=(r->>'carta_id')::uuid and not c.basica and c.estrutural is null) then
  raise exception 'Carta comum exigida indisponível.'; end if;
 foreach k in array array['custos','recupera'] loop
  v:=coalesce(r->k,'{}');
  if jsonb_typeof(v)<>'object' or v-array['FV','FM','FE']<>'{}' or exists(select from jsonb_each(v) x where x.value::text !~ '^(0|[1-9][0-9]{0,3})$')
  then raise exception 'Custos e recuperação devem ser inteiros de 0 a 9.999 por reserva.'; end if;
 end loop;
 if r?'teste' and (jsonb_typeof(r->'teste')<>'object' or coalesce(r#>>'{teste,atributo}','') not in ('F','A','V','I','P','D','E','C','S')
 or coalesce(r#>>'{teste,nd}','') !~ '^-?[0-9]{1,5}$') then raise exception 'Informe atributo e ND válidos.'; end if;
 if r?'condicao' and (tipo<>'condicao' or coalesce(length(btrim(r->>'condicao')),0) not between 1 and 80) then raise exception 'Informe o tipo de condição a remover.'; end if;
end $$;

create function rpg9.acampamento_encerrar(tid uuid,final text, motivo text) returns void
language plpgsql set search_path='' as $$
declare t rpg9.acampamento_tarefas; f rpg9.fichas; w rpg9.trabalhos; k text; n int; atual int; maximo int; fs jsonb; resultado text; sucesso boolean; efeito rpg9.efeitos; contexto text:=current_setting('rpg9.cena',true);
begin
 select * into t from rpg9.acampamento_tarefas where id=tid for update;
 if not found or t.estado<>'andamento' then return; end if;
 select * into strict f from rpg9.fichas where id=t.ficha_id and sala_id=t.sala_id for update;
 if final='concluida' and not exists(select from rpg9.cenas c join rpg9.mesas m on m.sala_id=c.sala_id
   join rpg9.elenco e on e.cena_id=c.id and e.ficha_id=f.id and e.participa
   where c.id=t.cena_id and c.estado='aberta' and c.sessao_id=m.sessao_ativa_id) then
  final:='interrompida'; motivo:='Cena ou participação encerrada.';
 end if;
 if t.trabalho_id is not null then
  select * into w from rpg9.trabalhos where id=t.trabalho_id for update;
  if final<>'concluida' then
   update rpg9.trabalhos set estado='falhou',desfecho=motivo||' Ingredientes não devolvidos.' where id=w.id and estado='pendente';
  elsif w.estado='pendente' then
   -- Conclusão manual de um único trabalho; nunca concluir os demais do mesmo marco.
   if w.teste_aprovado then resultado:=rpg9.entregar_trabalho(w); end if;
   update rpg9.trabalhos set estado=case when resultado is not null then 'concluido' when w.teste_aprovado and w.equipamento_id is null then 'pronto' else 'falhou' end,
     desfecho=w.teste_resumo||coalesce(resultado,'Sem entrega imediata.') where id=w.id returning * into w;
  end if;
  if final='concluida' and (w.id is null or w.estado not in ('concluido','pronto')) then final:='falhou'; end if;
 end if;
 if final='concluida' and t.teste is not null and not coalesce((t.teste->>'sucesso')::boolean,false) then final:='falhou'; end if;
 if final='concluida' then
  fs:=f.forcas;
  foreach k in array array['FV','FM','FE'] loop
   n:=coalesce((t.regra->'recupera'->>k)::int,0);
   if n>0 and fs->k->>'maximo' is not null and fs->k->>'atual' is not null then
    atual:=(fs->k->>'atual')::int; maximo:=(fs->k->>'maximo')::int;
    fs:=jsonb_set(fs,array[k,'atual'],to_jsonb(greatest(atual,least(maximo::bigint,atual::bigint+n))::int));
   end if;
  end loop;
  if fs is distinct from f.forcas then update rpg9.fichas set forcas=fs,revisao=revisao+1 where id=f.id; end if;
  if t.regra?'condicao' then
   perform set_config('rpg9.cena',t.cena_id::text,true);
   perform rpg9.remover_condicao_compativel(t.sala_id,f.id,t.regra->>'condicao',t.nome);
   perform set_config('rpg9.cena',coalesce(contexto,''),true);
  end if;
  if coalesce((t.regra->>'xp')::int,0)>0 and f.tipo='jogador' then
   if coalesce((select x.xp from rpg9.xp_saldos x where x.sala_id=t.sala_id and x.ficha_id=f.id),0)+(t.regra->>'xp')::int<=1000000000 then
    perform rpg9.xp_aplicar(t.sala_id,t.id,null,'treinamento',t.nome,(t.regra->>'xp')::int,array[f.id]);
   else motivo:=motivo||' XP não entregue: limite do saldo; mestre pode arbitrar.'; end if;
  end if;
 end if;
 update rpg9.acampamento_tarefas set estado=final,revisao=revisao+1,
   desfecho=concat_ws(' · ',motivo,case when final='concluida' then nullif(t.regra->>'sucesso','') when final='falhou' then nullif(t.regra->>'falha','') end,w.desfecho),
   historico=historico||jsonb_build_array(jsonb_build_object('acao',final,'minuto',rpg9.minuto_da_mesa(t.sala_id),'motivo',motivo)) where id=tid;
end $$;

create function rpg9.acampamento_concluir(s uuid,marco bigint) returns void
language plpgsql set search_path='' as $$
declare t record;
begin
 for t in select id from rpg9.acampamento_tarefas where sala_id=s and estado='andamento' and prazo<=marco order by prazo,id for update loop
  perform rpg9.acampamento_encerrar(t.id,'concluida','Prazo narrativo cumprido.');
 end loop;
end $$;

-- Aproveitar precisamente os marcos já processados pela Oficina e pelo relógio.
do $mig$
declare d text:=pg_get_functiondef('rpg9.avancar_relogio_sem_encontros(uuid,jsonb)'::regprocedure);
begin
 if strpos(d,'perform rpg9.concluir_trabalhos(sala,marco);')=0 or strpos(d,'select min(t.prazo) from rpg9.trabalhos t')=0 then
  raise exception 'Relógio incompatível com a base da etapa 36.'; end if;
 d:=replace(d,'select min(t.prazo) from rpg9.trabalhos t','select min(a.prazo) from rpg9.acampamento_tarefas a where a.sala_id=sala and a.estado=''andamento'' and a.prazo>atual and a.prazo<=destino union all select min(t.prazo) from rpg9.trabalhos t');
 -- Atividades removidas da cena não devem entregar produtos antes de sua interrupção.
 d:=replace(d,'perform rpg9.concluir_trabalhos(sala,marco);','perform rpg9.acampamento_concluir(sala,marco); perform rpg9.concluir_trabalhos(sala,marco);');
 execute d;
end $mig$;

-- A Oficina comum continua sem alterações fora do acampamento.
create function rpg9.acampamento_guardar_oficina() returns trigger language plpgsql set search_path='' as $$
begin
 if exists(select from rpg9.acampamento_tarefas t where t.ficha_id=new.ficha_id and t.estado='andamento') then
  raise exception 'A ficha já realiza uma atividade de acampamento.';
 end if;
 return new;
end $$;
create trigger acampamento_guardar_oficina before insert on rpg9.trabalhos for each row execute function rpg9.acampamento_guardar_oficina();

create function rpg9.acampamento_operar(s uuid,c uuid,acao text,d jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare sala public.salas:=rpg9.acesso(s,true); mestre boolean:=sala.mestre_id=auth.uid();
 camp rpg9.acampamentos; a rpg9.acampamento_atividades; t rpg9.acampamento_tarefas;
 f rpg9.fichas; w rpg9.trabalhos; receita rpg9.receitas; k text; n int; fs jsonb;
 idpedido uuid:=(d->>'id')::uuid; agora bigint:=rpg9.minuto_da_mesa(s); prazo bigint;
 faces int; dado int; parcela jsonb; teste jsonb; ctx text:=current_setting('rpg9.cena',true);
begin
 if sala.modo<>'rpg9' then raise exception 'Selecione uma mesa RPG 9.'; end if;
 if not exists(select from rpg9.cenas x join rpg9.mesas m on m.sala_id=x.sala_id where x.sala_id=s and x.id=c and x.estado='aberta' and x.sessao_id=m.sessao_ativa_id) then raise exception 'Cena aberta da sessão ativa necessária.'; end if;
 if acao<>'iniciar' and not mestre then raise exception 'Controle reservado ao mestre.'; end if;
 select * into camp from rpg9.acampamentos where cena_id=c and sala_id=s;
 if acao='camp' then
  if camp.cena_id is null then insert into rpg9.acampamentos(sala_id,cena_id,aberto) values(s,c,coalesce((d->>'aberto')::boolean,false));
  else
   update rpg9.acampamentos set aberto=coalesce((d->>'aberto')::boolean,false),revisao=revisao+1 where cena_id=c and revisao=(d->>'revisao')::int;
   if not found then raise exception 'Configuração alterada; atualize.'; end if;
  end if;
 elsif acao='atividade' then
  if camp.cena_id is null then raise exception 'Configure o acampamento antes.'; end if;
  if idpedido is null or coalesce(length(btrim(d->>'nome')),0) not between 1 and 100 then raise exception 'Informe nome da atividade.'; end if;
  perform rpg9.acampamento_validar(s,d->>'tipo',d->'regra');
  insert into rpg9.acampamento_atividades(id,sala_id,cena_id,nome,tipo,visivel,regra)
  values(idpedido,s,c,btrim(d->>'nome'),d->>'tipo',coalesce((d->>'visivel')::boolean,false),d->'regra')
  on conflict(id) do update set nome=excluded.nome,tipo=excluded.tipo,visivel=excluded.visivel,regra=excluded.regra,revisao=rpg9.acampamento_atividades.revisao+1
   where rpg9.acampamento_atividades.sala_id=s and rpg9.acampamento_atividades.cena_id=c and rpg9.acampamento_atividades.revisao=(d->>'revisao')::int;
  if not found then raise exception 'Atividade alterada ou indisponível.'; end if;
 elsif acao='iniciar' then
  select ff.* into f from rpg9.fichas ff join rpg9.elenco e on e.ficha_id=ff.id and e.cena_id=c and e.participa
   where ff.id=(d->>'ficha_id')::uuid and ff.sala_id=s and (mestre or ff.dono_id=auth.uid())
    and (ff.tipo='npc' or ff.formacao_confirmada) for update of ff;
  if not found or idpedido is null then raise exception 'Escolha uma ficha formada sob seu controle nesta cena.'; end if;
  select * into t from rpg9.acampamento_tarefas where id=idpedido;
  if found then
   if t.sala_id=s and t.cena_id=c and t.ficha_id=f.id and t.autor=auth.uid() and t.pedido=d then return jsonb_build_object('id',t.id); end if;
   raise exception 'Identificador de início já utilizado.';
  end if;
  if not coalesce(camp.aberto,false) then raise exception 'Acampamento indisponível.'; end if;
  select * into a from rpg9.acampamento_atividades where id=(d->>'atividade_id')::uuid and sala_id=s and cena_id=c and (mestre or visivel) and revisao=(d->>'revisao')::int;
  if not found then raise exception 'Atividade indisponível ou alterada.'; end if;
  if exists(select from rpg9.acampamento_tarefas where ficha_id=f.id and estado='andamento') or exists(select from rpg9.trabalhos where ficha_id=f.id and estado='pendente') then raise exception 'Ficha já ocupada em atividade ou Oficina.'; end if;
  if f.revisao is distinct from (d->>'ficha_revisao')::int then raise exception 'Ficha alterada; reabra o pedido.'; end if;
  perform rpg9.acampamento_validar(s,a.tipo,a.regra);
  if f.nivel<coalesce((a.regra->>'nivel')::int,1) or (a.regra?'carta_id' and not exists(select from rpg9.vinculos v where v.ficha_id=f.id and v.carta_id=(a.regra->>'carta_id')::uuid and v.quantidade>0 and not v.descartada)) then raise exception 'Requisitos não atendidos.'; end if;
  if coalesce((a.regra->>'xp')::int,0)>0 and f.tipo<>'jogador' then raise exception 'Atividade com XP exige ficha de jogador.'; end if;
  if coalesce((a.regra->>'xp')::int,0)>0 and coalesce((select x.xp from rpg9.xp_saldos x where x.sala_id=s and x.ficha_id=f.id),0)+ (a.regra->>'xp')::int>1000000000 then raise exception 'Saldo XP excederia o limite.'; end if;
  perform set_config('rpg9.cena',c::text,true);
  fs:=f.forcas;
  foreach k in array array['FV','FM','FE'] loop
   n:=coalesce((a.regra->'custos'->>k)::int,0);
   if n>0 then perform rpg9.saldo_reserva(fs,k,n); fs:=jsonb_set(fs,array[k,'atual'],to_jsonb((fs->k->>'atual')::int-n)); end if;
  end loop;
  if fs is distinct from f.forcas then update rpg9.fichas set forcas=fs,revisao=revisao+1 where id=f.id returning * into f; end if;
  if a.tipo in ('fabricacao','reparacao') then
   select * into strict receita from rpg9.receitas where sala_id=s and id=(a.regra->>'receita_id')::uuid;
   if not mestre and not receita.disponivel then raise exception 'Receita não está disponível.'; end if;
   perform rpg9.iniciar_trabalho(sala,jsonb_build_object('id',idpedido,'ficha_id',f.id,'ficha_revisao',f.revisao,'receita_id',receita.id,'receita_revisao',receita.revisao,'equipamento_id',d->>'equipamento_id'));
   select * into strict w from rpg9.trabalhos where id=idpedido and sala_id=s;
   prazo:=w.prazo;
  else
   prazo:=agora+(a.regra->>'minutos')::int;
   if a.regra?'teste' then
    if not mestre and rpg9.pendencias_direcionadas(sala) @> '[{"pode_rolar":true}]'::jsonb then raise exception 'Realize o teste pendente no chat antes.'; end if;
    faces:=rpg9.dado_faces(s); dado:=rpg9.rolar_dx(faces);
    parcela:=rpg9.parcela_carta(f,dado,a.regra#>>'{teste,atributo}',0,false,0,rpg9.redutor(s,f.id),false);
    teste:=parcela||jsonb_build_object('faces',faces,'dado',dado,'nd',(a.regra#>>'{teste,nd}')::int,'sucesso',(parcela->>'total')::bigint>=(a.regra#>>'{teste,nd}')::int);
   end if;
  end if;
  insert into rpg9.acampamento_tarefas(id,sala_id,cena_id,atividade_id,ficha_id,autor,nome,tipo,regra,pedido,inicio,prazo,trabalho_id,teste)
   values(idpedido,s,c,a.id,f.id,auth.uid(),a.nome,a.tipo,a.regra,d,agora,prazo,w.id,teste);
  update rpg9.fichas set revisao=revisao+1 where id=f.id;
  perform set_config('rpg9.cena',coalesce(ctx,''),true);
 elsif acao in ('interromper','cancelar','concluir','corrigir') then
  select * into t from rpg9.acampamento_tarefas where id=idpedido and sala_id=s and cena_id=c for update;
  if not found or t.estado<>'andamento' or t.revisao is distinct from (d->>'revisao')::int then raise exception 'Tarefa encerrada ou alterada.'; end if;
  if coalesce(length(btrim(d->>'motivo')),0) not between 1 and 500 then raise exception 'Registre o motivo.'; end if;
  if acao='corrigir' then
   if coalesce(d->>'restante','') !~ '^[1-9][0-9]{0,5}$' then raise exception 'Informe minutos restantes positivos.'; end if;
   prazo:=agora+(d->>'restante')::int;
   update rpg9.acampamento_tarefas set prazo=acampamento_operar.prazo,revisao=revisao+1,
    historico=historico||jsonb_build_array(jsonb_build_object('acao','corrigir','minuto',agora,'prazo_anterior',t.prazo,'prazo',acampamento_operar.prazo,'motivo',d->>'motivo')) where id=t.id;
   update rpg9.trabalhos set prazo=acampamento_operar.prazo where id=t.trabalho_id and estado='pendente';
  else perform rpg9.acampamento_encerrar(t.id,case acao when 'concluir' then 'concluida' when 'cancelar' then 'cancelada' else 'interrompida' end,d->>'motivo'); end if;
 else raise exception 'Operação de acampamento desconhecida.'; end if;
 perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s::text,true);
 return jsonb_build_object('id',idpedido);
end $$;

create function rpg9.acampamento_consultar(s uuid,c uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare sala public.salas:=rpg9.acesso(s); mestre boolean:=sala.mestre_id=auth.uid(); camp rpg9.acampamentos;
begin
 if sala.modo<>'rpg9' then raise exception 'Selecione uma mesa RPG 9.'; end if;
 if not exists(select from rpg9.cenas x join rpg9.mesas m on m.sala_id=x.sala_id where x.sala_id=s and x.id=c and x.estado='aberta' and x.sessao_id=m.sessao_ativa_id) then raise exception 'Cena aberta da sessão ativa necessária.'; end if;
 if not mestre and not exists(select from rpg9.elenco e join rpg9.fichas f on f.id=e.ficha_id where e.cena_id=c and e.participa and f.dono_id=auth.uid()) then raise exception 'Você não controla ficha nesta cena.'; end if;
 select * into camp from rpg9.acampamentos where cena_id=c and sala_id=s;
 return jsonb_build_object('camp',case when mestre or camp.aberto then to_jsonb(camp)-'sala_id' else null end,'minuto',rpg9.minuto_da_mesa(s),
 'atividades',coalesce((select jsonb_agg(to_jsonb(a)-'sala_id' order by a.nome) from rpg9.acampamento_atividades a where a.cena_id=c and (mestre or (camp.aberto and a.visivel and (not a.regra?'receita_id' or exists(select from rpg9.receitas r where r.id=(a.regra->>'receita_id')::uuid and r.disponivel))))),'[]'),
 'fichas',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome,'revisao',f.revisao,'ocupada',exists(select from rpg9.acampamento_tarefas t where t.ficha_id=f.id and t.estado='andamento') or exists(select from rpg9.trabalhos w where w.ficha_id=f.id and w.estado='pendente'),
 'equipamentos',coalesce((select jsonb_agg(jsonb_build_object('id',k.id,'nome',k.nome)) from rpg9.vinculos v join rpg9.cartas k on k.id=v.carta_id where v.ficha_id=f.id and v.quantidade>0 and not v.descartada and v.estrutura_atual<(k.uso->>'estrutura')::int),'[]')) order by f.nome)
 from rpg9.fichas f join rpg9.elenco e on e.ficha_id=f.id and e.cena_id=c and e.participa where f.sala_id=s and (mestre or f.dono_id=auth.uid()) and (f.tipo='npc' or f.formacao_confirmada)),'[]'),
 'receitas',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'nome',r.nome,'regra',r.regra) order by r.nome) from rpg9.receitas r where r.sala_id=s and (mestre or r.disponivel)),'[]'),
 'cartas',case when mestre then coalesce((select jsonb_agg(jsonb_build_object('id',k.id,'nome',k.nome) order by k.nome) from rpg9.cartas k where k.sala_id=s and not k.basica and k.estrutural is null),'[]') else '[]'::jsonb end,
 'tarefas',coalesce((select jsonb_agg(to_jsonb(z) order by (z.estado='andamento') desc,z.inicio desc) from (
 select t.id,t.ficha_id,f.nome ficha,t.nome,t.tipo,t.inicio,t.prazo,t.estado,t.teste,t.desfecho,t.revisao,t.historico
 from rpg9.acampamento_tarefas t join rpg9.fichas f on f.id=t.ficha_id where t.cena_id=c and (mestre or f.dono_id=auth.uid())
 order by (t.estado='andamento') desc,t.inicio desc limit 100) z),'[]'));
end $$;

create function public.rpg9_acampamento(p_sala uuid,p_cena uuid) returns jsonb language sql stable set search_path='' as $$select rpg9.acampamento_consultar(p_sala,p_cena)$$;
create function public.rpg9_alterar_acampamento(p_sala uuid,p_cena uuid,p_acao text,p_dados jsonb) returns jsonb language sql set search_path='' as $$select rpg9.acampamento_operar(p_sala,p_cena,p_acao,p_dados)$$;
revoke all on function rpg9.acampamento_validar(uuid,text,jsonb),rpg9.acampamento_encerrar(uuid,text,text),rpg9.acampamento_concluir(uuid,bigint),rpg9.acampamento_guardar_oficina(),rpg9.acampamento_operar(uuid,uuid,text,jsonb),rpg9.acampamento_consultar(uuid,uuid),public.rpg9_acampamento(uuid,uuid),public.rpg9_alterar_acampamento(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function rpg9.acampamento_operar(uuid,uuid,text,jsonb),rpg9.acampamento_consultar(uuid,uuid),public.rpg9_acampamento(uuid,uuid),public.rpg9_alterar_acampamento(uuid,uuid,text,jsonb) to authenticated;
-- Encerrar tarefas sem prêmios quando a própria cena é encerrada.
create function rpg9.acampamento_fechar_cena() returns trigger language plpgsql set search_path='' as $$
declare t record;
begin
 if old.estado='aberta' and new.estado<>'aberta' then
  for t in select id from rpg9.acampamento_tarefas where cena_id=new.id and estado='andamento' order by id loop
   perform rpg9.acampamento_encerrar(t.id,'interrompida','Cena encerrada.');
  end loop;
 end if;
 return null;
end $$;
create trigger acampamento_fechar_cena after update of estado on rpg9.cenas for each row execute function rpg9.acampamento_fechar_cena();
revoke all on function rpg9.acampamento_fechar_cena() from public,anon,authenticated;
