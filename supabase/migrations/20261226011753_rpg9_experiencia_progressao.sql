-- Etapa 33: XP acumulada, limiares optativos e créditos únicos por operação.
create table rpg9.xp_config (
 sala_id uuid primary key references public.salas(id) on delete cascade,
 limiares jsonb not null default '[]',
 ativo boolean not null default false,
 revisao integer not null default 1
);
create table rpg9.xp_saldos (
 sala_id uuid not null references public.salas(id) on delete cascade,
 ficha_id uuid not null references rpg9.fichas(id) on delete cascade,
 xp integer not null check(xp between 0 and 1000000000),
 primary key(sala_id,ficha_id)
);
create table rpg9.xp_lotes (
 sala_id uuid not null references public.salas(id) on delete cascade,
 id uuid not null,
 diario_id uuid,
 autor uuid,
 categoria text not null,
 motivo text not null,
 delta integer not null,
 destinos uuid[] not null,
 criado_em timestamptz not null default clock_timestamp(),
 primary key(sala_id,id),
 unique(sala_id,diario_id)
);
create table rpg9.xp_historico (
 sala_id uuid not null,
 lote_id uuid not null,
 ficha_id uuid not null references rpg9.fichas(id) on delete cascade,
 xp_anterior integer not null,
 xp_atual integer not null,
 nivel_anterior integer not null,
 nivel_atual integer not null,
 pe_creditado integer not null,
 primary key(sala_id,lote_id,ficha_id),
 foreign key(sala_id,lote_id) references rpg9.xp_lotes(sala_id,id) on delete cascade
);
create index xp_historico_ficha on rpg9.xp_historico(sala_id,ficha_id);
create table rpg9.xp_diario (
 sala_id uuid not null,
 diario_id uuid not null,
 xp integer not null check(xp between 1 and 1000000000),
 destinos uuid[] not null,
 revisao integer not null default 1,
 erro text,
 primary key(sala_id,diario_id),
 foreign key(sala_id,diario_id) references rpg9.diario(sala_id,id) on delete cascade
);
alter table rpg9.xp_config enable row level security;
alter table rpg9.xp_saldos enable row level security;
alter table rpg9.xp_lotes enable row level security;
alter table rpg9.xp_historico enable row level security;
alter table rpg9.xp_diario enable row level security;
revoke all on rpg9.xp_config,rpg9.xp_saldos,rpg9.xp_lotes,rpg9.xp_historico,rpg9.xp_diario from public,anon,authenticated;

-- Sem tabela ativa, XP pode ser anotada sem alterar nível. A posição de cada
-- limiar (1..998) corresponde aos níveis 2..999, com XP acumulada crescente.
create function rpg9.xp_resumo(s uuid,f uuid,n int) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('xp',coalesce(x.xp,0),'ativo',coalesce(c.ativo,false),
    'proximo',case when c.ativo then c.limiares->(n-1) end)
 from (select 1) base left join rpg9.xp_saldos x on x.sala_id=s and x.ficha_id=f
 left join rpg9.xp_config c on c.sala_id=s
$$;

-- Usa exatamente a regra de PE das revisões 00-B/C e as fórmulas de salvar_ficha.
-- Não cura reservas, não modifica Base/Atual, usos, cartas ou limites manuais.
-- A redução de XP nunca remove nível/PE/itens; correção de nível é arbitragem existente.
create function rpg9.xp_aplicar(s uuid,lote uuid,origem uuid,cat text,mot text,variacao int,ids uuid[])
returns void language plpgsql set search_path='' as $$
declare
 anterior rpg9.xp_lotes;
 cfg rpg9.xp_config;
 m rpg9.mesas;
 f rpg9.fichas;
 saldo int;
 novo int;
 nv int;
 credito int;
 pa_max int;
 reservas jsonb;
begin
 if lote is null or cat is null or cat not in ('missao','descoberta','solucao','interpretacao','treinamento','combate','correcao')
    or coalesce(length(btrim(mot)),0) not between 1 and 500
    or variacao is null or variacao=0 or abs(variacao::bigint)>1000000000
    or (variacao<0 and cat<>'correcao') or coalesce(cardinality(ids),0) not between 1 and 100
    or array_position(ids,null) is not null or cardinality(ids)<>(select count(distinct x) from unnest(ids) x)
 then raise exception 'Confira motivo, categoria, XP e fichas selecionadas.'; end if;
 ids:=array(select x from unnest(ids) x order by x);
 -- Mesmo bloqueio por sala usado pelas escritas do motor.
 perform 1 from public.salas where id=s for update;
 select * into anterior from rpg9.xp_lotes l where l.sala_id=s and (l.id=lote or (origem is not null and l.diario_id=origem));
 if found then
    if anterior.diario_id is not distinct from origem and anterior.categoria=cat and anterior.motivo=mot
       and anterior.delta=variacao and anterior.destinos=ids then return; end if;
    raise exception 'Identificador de recompensa já utilizado com outros dados.';
 end if;
 if (select count(*) from rpg9.fichas x where x.sala_id=s and x.id=any(ids) and x.tipo='jogador' and x.formacao_confirmada)<>cardinality(ids)
 then raise exception 'Selecione somente fichas de jogadores formadas desta campanha.'; end if;
 select * into cfg from rpg9.xp_config where sala_id=s;
 select * into strict m from rpg9.mesas where sala_id=s;
 insert into rpg9.xp_lotes(sala_id,id,diario_id,autor,categoria,motivo,delta,destinos)
 values(s,lote,origem,auth.uid(),cat,mot,variacao,ids);
 for f in select * from rpg9.fichas x where x.sala_id=s and x.id=any(ids) order by x.id for update loop
    select coalesce((select x.xp from rpg9.xp_saldos x where x.sala_id=s and x.ficha_id=f.id),0) into saldo;
    if saldo::bigint+variacao not between 0 and 1000000000 then raise exception 'Saldo XP fora do intervalo permitido.'; end if;
    novo:=saldo+variacao;
    nv:=f.nivel;
    if cfg.ativo and variacao>0 and cat<>'correcao' then
        select greatest(f.nivel,1+count(*)::int) into nv from jsonb_array_elements(cfg.limiares) t(v) where (v::text)::int<=novo;
    end if;
    credito:=rpg9.pe_entre_niveis(f.nivel_evolucao_maximo,nv,m.pe_modo,m.pe_minimo,m.pe_divisor);
    if nv>f.nivel then
       pa_max:=coalesce(f.pa_turno_manual,2+(nv-1)/3);
       select jsonb_object_agg(gr.sigla,coalesce(f.forcas->gr.sigla,'{}')||jsonb_build_object('maximo',
           coalesce((f.forcas->gr.sigla->>'limite')::int,calc.maximo)))
       into reservas from (values('FV',array['F','A','V']),('FM',array['I','P','D']),('FE',array['E','C','S'])) gr(sigla,arr)
       cross join lateral (select case when count((f.atributos->>a)::int)=3
          then greatest(1,2*(sum((f.atributos->>a)::int)::int+nv)) end as maximo from unnest(gr.arr) a) calc;
       update rpg9.fichas set nivel=nv,nivel_evolucao_maximo=greatest(nivel_evolucao_maximo,nv),
         pontos_evolucao=pontos_evolucao+credito,pa_turno=pa_max,
         pa=greatest(-2147483648::bigint,least(2147483647::bigint,pa::bigint+pa_max-f.pa_turno))::int,
         forcas=reservas,revisao=revisao+1 where id=f.id;
       perform rpg9.conferir_cartas(s,f.id);
    else
       credito:=0;
       update rpg9.fichas set revisao=revisao+1 where id=f.id;
    end if;
    insert into rpg9.xp_saldos(sala_id,ficha_id,xp) values(s,f.id,novo)
    on conflict (sala_id,ficha_id) do update set xp=excluded.xp;
    insert into rpg9.xp_historico values(s,lote,f.id,saldo,novo,f.nivel,nv,credito);
 end loop;
 perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s::text,true);
end $$;

-- Só a conclusão publicada, que já foi confirmada pelo motor do diário,
-- autoriza a recompensa; não usar IDs enviados pelo jogador como eventos.
create function rpg9.xp_entregar_diario(s uuid,d uuid) returns boolean
language plpgsql set search_path='' as $$
declare r rpg9.xp_diario;
begin
 select * into r from rpg9.xp_diario where sala_id=s and diario_id=d;
 if not found or not exists(select from rpg9.diario j where j.sala_id=s and j.id=d and j.visivel and j.concluido_em is not null)
 then return false; end if;
 if exists(select from rpg9.xp_lotes where sala_id=s and diario_id=d) then return true; end if;
 -- Chave do evento distinta de IDs arbitrários de concessões manuais.
 perform rpg9.xp_aplicar(s,gen_random_uuid(),d,'missao','Conclusão de objetivo do diário',r.xp,r.destinos);
 update rpg9.xp_diario set erro=null where sala_id=s and diario_id=d;
 return true;
exception when raise_exception or check_violation or numeric_value_out_of_range then
 -- Uma ficha excluída ou saldo/limite inconsistente não interrompe a aventura.
 update rpg9.xp_diario set erro=left(sqlerrm,500) where sala_id=s and diario_id=d;
 return false;
end $$;

create function rpg9.xp_conclusao_diario() returns trigger language plpgsql set search_path='' as $$
begin
 if new.liberacao_processada and not old.liberacao_processada then
   perform rpg9.xp_entregar_diario(new.sala_id,new.id);
 end if;
 return new;
end $$;
create trigger xp_conclusao_diario after update of liberacao_processada on rpg9.diario
 for each row execute function rpg9.xp_conclusao_diario();

create function rpg9.xp_operar(s uuid,acao text,d jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 sala public.salas:=rpg9.acesso(s,true);
 cfg rpg9.xp_config;
 regra rpg9.xp_diario;
 lim jsonb:=d->'limiares';
 ativo boolean:=(d->>'ativo')::boolean;
 ids uuid[];
 diario uuid:=(d->>'diario_id')::uuid;
 qtd int:=(d->>'xp')::int;
begin
 if sala.modo<>'rpg9' or sala.mestre_id is distinct from auth.uid() then
   raise insufficient_privilege using message='Somente o mestre do RPG 9 pode alterar XP.';
 end if;
 if acao='configurar' then
   select * into cfg from rpg9.xp_config where sala_id=s;
   if coalesce(cfg.revisao,0) is distinct from (d->>'revisao')::int then raise exception 'Configuração atualizada; reabra a progressão.'; end if;
   if ativo is null or jsonb_typeof(lim) is distinct from 'array' then raise exception 'Informe tabela de XP.'; end if;
   if jsonb_array_length(lim)>998 or (ativo and jsonb_array_length(lim)=0) then raise exception 'Informe de 1 a 998 limiares para ativar.'; end if;
   if exists(select from jsonb_array_elements(lim) x where x::text !~ '^[1-9][0-9]{0,9}$') then raise exception 'Use XP inteira positiva.'; end if;
   if exists(select from (select x::text::bigint v,lag(x::text::bigint) over(order by ord) anterior
      from jsonb_array_elements(lim) with ordinality t(x,ord)) m where v>1000000000 or anterior>=v)
   then raise exception 'Os limiares devem ser estritamente crescentes, até 1 bilhão.'; end if;
   insert into rpg9.xp_config(sala_id,limiares,ativo) values(s,lim,ativo)
   on conflict(sala_id) do update set limiares=excluded.limiares,ativo=excluded.ativo,revisao=xp_config.revisao+1;
 elsif acao in ('conceder','vincular') then
   if jsonb_typeof(d->'destinos') is distinct from 'array' then raise exception 'Selecione as fichas.'; end if;
   ids:=array(select x::uuid from jsonb_array_elements_text(d->'destinos') x order by x::uuid);
   if acao='conceder' then
      perform rpg9.xp_aplicar(s,(d->>'id')::uuid,null,d->>'categoria',btrim(d->>'motivo'),qtd,ids);
   else
      select * into regra from rpg9.xp_diario where sala_id=s and diario_id=diario;
      if coalesce(regra.revisao,0) is distinct from (d->>'revisao')::int then raise exception 'Recompensa alterada; reabra o objetivo.'; end if;
      if not exists(select from rpg9.diario j where j.sala_id=s and j.id=diario and j.meta is not null)
         or exists(select from rpg9.xp_lotes where sala_id=s and diario_id=diario)
      then raise exception 'Objetivo indisponível ou recompensa já creditada.'; end if;
      if qtd=0 then delete from rpg9.xp_diario where sala_id=s and diario_id=diario;
      else
         if qtd is null or qtd not between 1 and 1000000000 or coalesce(cardinality(ids),0) not between 1 and 100
           or cardinality(ids)<>(select count(distinct x) from unnest(ids) x)
           or (select count(*) from rpg9.fichas f where f.sala_id=s and f.id=any(ids) and f.tipo='jogador' and f.formacao_confirmada)<>cardinality(ids)
         then raise exception 'Confira XP e destinatários formados da campanha.'; end if;
         insert into rpg9.xp_diario(sala_id,diario_id,xp,destinos) values(s,diario,qtd,ids)
         on conflict(sala_id,diario_id) do update set xp=excluded.xp,destinos=excluded.destinos,revisao=xp_diario.revisao+1,erro=null;
         -- Configurar depois da conclusão exige o botão explícito de entrega.
      end if;
   end if;
 elsif acao='entregar' then
    return jsonb_build_object('entregue',rpg9.xp_entregar_diario(s,diario));
 else raise exception 'Operação XP desconhecida.'; end if;
 return jsonb_build_object('ok',true);
end $$;

create function rpg9.xp_consultar(s uuid,ficha uuid default null) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare sala public.salas:=rpg9.acesso(s); mestre boolean:=sala.mestre_id=auth.uid();
begin
 if sala.modo<>'rpg9' then raise exception 'Selecione uma mesa RPG 9.'; end if;
 if ficha is not null and not exists(select from rpg9.fichas f where f.sala_id=s and f.id=ficha
      and f.tipo='jogador' and f.formacao_confirmada and (mestre or f.dono_id=auth.uid()))
 then raise exception 'Ficha formada indisponível.'; end if;
 return jsonb_build_object(
   'config',coalesce((select to_jsonb(c)-'sala_id' from rpg9.xp_config c where c.sala_id=s),'{"ativo":false,"limiares":[],"revisao":0}'::jsonb),
   'fichas',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome,'nivel',f.nivel,'pe',f.pontos_evolucao,
         'progressao',rpg9.xp_resumo(s,f.id,f.nivel)) order by f.nome,f.id)
       from rpg9.fichas f where f.sala_id=s and f.tipo='jogador' and f.formacao_confirmada and (mestre or f.dono_id=auth.uid())),'[]'),
   'historico',coalesce((select jsonb_agg(to_jsonb(h) order by h.criado_em desc,h.lote_id) from (
      select x.lote_id,x.ficha_id,f.nome,l.categoria,l.motivo,l.delta,l.criado_em,x.xp_anterior,x.xp_atual,x.nivel_anterior,x.nivel_atual,x.pe_creditado
      from rpg9.xp_historico x join rpg9.xp_lotes l on l.sala_id=x.sala_id and l.id=x.lote_id
      join rpg9.fichas f on f.id=x.ficha_id and f.sala_id=s
      where x.sala_id=s and (ficha is null or f.id=ficha) and (mestre or f.dono_id=auth.uid())
      order by l.criado_em desc,l.id limit 100) h),'[]'),
   'objetivos',case when mestre then coalesce((select jsonb_agg(jsonb_build_object('id',j.id,'titulo',j.titulo,
      'concluido',j.concluido_em is not null,'visivel',j.visivel,'regra',to_jsonb(r)-array['sala_id','diario_id'],
      'entregue',exists(select from rpg9.xp_lotes l where l.sala_id=s and l.diario_id=j.id)) order by j.titulo)
      from rpg9.diario j left join rpg9.xp_diario r on r.sala_id=j.sala_id and r.diario_id=j.id
      where j.sala_id=s and j.meta is not null),'[]') else '[]'::jsonb end
 );
end $$;

create function public.rpg9_xp(p_sala uuid,p_ficha uuid default null) returns jsonb
language sql stable security invoker set search_path='' as $$select rpg9.xp_consultar(p_sala,p_ficha)$$;
create function public.rpg9_alterar_xp(p_sala uuid,p_acao text,p_dados jsonb) returns jsonb
language sql security invoker set search_path='' as $$select rpg9.xp_operar(p_sala,p_acao,p_dados)$$;
revoke all on function rpg9.xp_resumo(uuid,uuid,int),rpg9.xp_aplicar(uuid,uuid,uuid,text,text,int,uuid[]),
 rpg9.xp_entregar_diario(uuid,uuid),rpg9.xp_conclusao_diario(),rpg9.xp_operar(uuid,text,jsonb),rpg9.xp_consultar(uuid,uuid),
 public.rpg9_xp(uuid,uuid),public.rpg9_alterar_xp(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function rpg9.xp_operar(uuid,text,jsonb),rpg9.xp_consultar(uuid,uuid),
 public.rpg9_xp(uuid,uuid),public.rpg9_alterar_xp(uuid,text,jsonb) to authenticated;

-- Incorporar somente o resumo autorizado à projeção de ficha própria/mestre.
do $mig$
declare def text:=pg_get_functiondef('rpg9.estado(uuid)'::regprocedure);
 antigo text:='''delegada'',not v_mestre and f.tipo=''npc'',''modelos_adquiridos''';
 novo text:='''xp_progressao'',case when f.tipo=''jogador'' and f.formacao_confirmada and (v_mestre or f.dono_id=auth.uid()) then rpg9.xp_resumo(p_sala,f.id,f.nivel) end, ''delegada'',not v_mestre and f.tipo=''npc'',''modelos_adquiridos''';
begin
 if strpos(def,antigo)=0 then raise exception 'Projeção de ficha não corresponde à base 32.'; end if;
 execute replace(def,antigo,novo);
end $mig$;
