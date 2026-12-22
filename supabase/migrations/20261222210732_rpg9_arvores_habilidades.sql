-- Etapa 32: nós por campanha e aquisições permanentes. Não há PE/XP automático.
create table rpg9.arvore_nos (
    id uuid primary key default gen_random_uuid(),
    sala_id uuid not null references public.salas(id) on delete cascade,
    carta_id uuid not null references rpg9.cartas(id) on delete restrict,
    arvore text not null check(length(arvore) between 1 and 80),
    ramo text not null check(length(ramo) between 1 and 80),
    ordem integer not null check(ordem between 0 and 999),
    nivel integer not null check(nivel between 1 and 999),
    atributos jsonb not null default '{}',
    dependencias uuid[] not null default '{}',
    cartas uuid[] not null default '{}',
    visivel boolean not null default false,
    ativa boolean not null default true,
    revisao integer not null default 1,
    unique(sala_id,carta_id), unique(sala_id,id)
);
create table rpg9.arvore_aquisicoes (
    sala_id uuid not null,
    ficha_id uuid not null references rpg9.fichas(id) on delete cascade,
    no_id uuid not null,
    autor uuid not null,
    excepcional boolean not null,
    motivo text,
    regra jsonb not null,
    criada_em timestamptz not null default now(),
    primary key(ficha_id,no_id),
    foreign key(sala_id,no_id) references rpg9.arvore_nos(sala_id,id) on delete restrict
);
create index arvore_aquisicoes_no on rpg9.arvore_aquisicoes(sala_id,no_id);
alter table rpg9.arvore_nos enable row level security;
alter table rpg9.arvore_aquisicoes enable row level security;
revoke all on rpg9.arvore_nos,rpg9.arvore_aquisicoes from public,anon,authenticated;

-- Cada nó estrutural representa uma carta-modelo independente (passivos e ações filhas).
-- Não substituir raça/arquétipo e não criar vínculos no inventário para essas cartas.
create function rpg9.modelos_adquiridos(s uuid,f uuid) returns uuid[]
language sql stable set search_path='' as $$
 select coalesce(array_agg(n.carta_id order by n.carta_id),'{}'::uuid[])
 from rpg9.arvore_aquisicoes a join rpg9.arvore_nos n on n.sala_id=a.sala_id and n.id=a.no_id
 join rpg9.cartas c on c.sala_id=n.sala_id and c.id=n.carta_id
 where a.sala_id=s and a.ficha_id=f and c.estrutural in ('raca','arquetipo')
$$;
create function rpg9.tem_modelo(f rpg9.fichas,m uuid) returns boolean
language sql stable set search_path='' as $$
 select coalesce(m in (f.raca_id,f.arquetipo_id),false) or m=any(rpg9.modelos_adquiridos(f.sala_id,f.id))
$$;
create function rpg9.modelos_publicos(s uuid,f uuid) returns uuid[]
language sql stable set search_path='' as $$
 select coalesce(array_agg(n.carta_id order by n.carta_id),'{}'::uuid[])
 from rpg9.arvore_aquisicoes a join rpg9.arvore_nos n on n.sala_id=a.sala_id and n.id=a.no_id
 join rpg9.cartas c on c.id=n.carta_id and c.sala_id=s
 where a.sala_id=s and a.ficha_id=f and n.visivel and c.estrutural in ('raca','arquetipo')
$$;
create function rpg9.proteger_modelo_arvore() returns trigger language plpgsql set search_path='' as $$
begin
 if exists(select from rpg9.arvore_nos n where n.sala_id=new.sala_id and n.carta_id in(new.raca_id,new.arquetipo_id)) then
    raise exception 'Este modelo é uma habilidade da árvore; use o desbloqueio explícito.';
 end if;
 return new;
end $$;
create trigger arvore_modelo_independente before insert or update of raca_id,arquetipo_id on rpg9.fichas
 for each row execute function rpg9.proteger_modelo_arvore();

create function rpg9.arvore_possui(f rpg9.fichas,k uuid) returns boolean
language sql stable set search_path='' as $$
 select exists(select from rpg9.cartas c where c.sala_id=f.sala_id and c.id=k and
  (case when c.estrutural is not null then rpg9.tem_modelo(f,coalesce(c.origem_estrutural,c.id))
   else exists(select from rpg9.vinculos v where v.sala_id=f.sala_id and v.ficha_id=f.id and v.carta_id=k) end))
$$;
create function rpg9.arvore_adquirido(f rpg9.fichas,n rpg9.arvore_nos) returns boolean
language sql stable set search_path='' as $$
 select exists(select from rpg9.arvore_aquisicoes a where a.sala_id=n.sala_id and a.ficha_id=f.id and a.no_id=n.id)
 or rpg9.arvore_possui(f,n.carta_id)
$$;
create function rpg9.arvore_requisitos(f rpg9.fichas,n rpg9.arvore_nos,mestre boolean) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_array(jsonb_build_object('texto','Nível ≥ '||n.nivel,'ok',f.nivel>=n.nivel))
 || coalesce((select jsonb_agg(jsonb_build_object('texto',a.key||' Base ≥ '||a.value,'ok',coalesce((f.atributos->>a.key)::int,-9999)>=a.value::int) order by a.key)
      from jsonb_each_text(n.atributos) a),'[]')
 || coalesce((select jsonb_agg(jsonb_build_object('texto',case when mestre or d.visivel or rpg9.arvore_adquirido(f,d) then c.nome else 'Pré-requisito reservado' end,
     'ok',rpg9.arvore_adquirido(f,d),'no_id',case when mestre or d.visivel or rpg9.arvore_adquirido(f,d) then d.id end) order by d.id)
     from rpg9.arvore_nos d join rpg9.cartas c on c.id=d.carta_id where d.sala_id=f.sala_id and d.id=any(n.dependencias)),'[]')
 || coalesce((select jsonb_agg(jsonb_build_object('texto',case when mestre or rpg9.arvore_possui(f,c.id) or rpg9.pode_consultar_carta(f.sala_id,c.id,c.basica,false) then c.nome else 'Carta ou habilidade reservada' end,
     'ok',rpg9.arvore_possui(f,c.id)) order by c.id) from rpg9.cartas c where c.sala_id=f.sala_id and c.id=any(n.cartas)),'[]')
$$;

create function rpg9.salvar_no_arvore(s public.salas,d jsonb) returns uuid
language plpgsql set search_path='' as $$
declare n rpg9.arvore_nos; k rpg9.cartas; anterior rpg9.arvore_nos; a record;
begin
 if auth.uid() is null or s.mestre_id is distinct from auth.uid() then raise exception 'Controle reservado ao mestre.'; end if;
 select * into anterior from rpg9.arvore_nos where sala_id=s.id and id=(d->>'id')::uuid;
 if d->>'id' is not null and (not found or anterior.revisao is distinct from (d->>'revisao')::int) then raise exception 'O nó mudou ou está indisponível.'; end if;
 n.id:=coalesce(anterior.id,gen_random_uuid()); n.sala_id:=s.id;
 n.carta_id:=(d->>'carta_id')::uuid;
 select * into k from rpg9.cartas where sala_id=s.id and id=n.carta_id and not basica and (estrutural is null or estrutural in ('raca','arquetipo'));
 if not found or (anterior.id is not null and anterior.carta_id<>n.carta_id) then raise exception 'Selecione uma carta comum ou modelo estrutural independente; a carta do nó não pode ser trocada.'; end if;
 if k.estrutural is not null and exists(select from rpg9.fichas f where f.sala_id=s.id and k.id in(f.raca_id,f.arquetipo_id)) then raise exception 'Modelo já vinculado a uma ficha; crie um modelo exclusivo para a árvore.'; end if;
 if anterior.id is null and (exists(select from rpg9.arvore_nos x where x.sala_id=s.id and x.carta_id=k.id)
   or exists(select from rpg9.arvore_nos x where x.sala_id=s.id and (k.id=any(x.cartas) or exists(select from rpg9.cartas h where h.origem_estrutural=k.id and h.id=any(x.cartas))))) then
    raise exception 'Carta já usada na árvore ou como requisito externo. Use uma dependência de nó.'; end if;
 n.arvore:=trim(d->>'arvore'); n.ramo:=trim(d->>'ramo'); n.ordem:=(d->>'ordem')::int;
 n.nivel:=(d->>'nivel')::int; n.atributos:=coalesce(d->'atributos','{}');
 if n.arvore is null or length(n.arvore) not between 1 and 80 or n.ramo is null or length(n.ramo) not between 1 and 80 or n.ordem is null or n.ordem not between 0 and 999 or n.nivel is null or n.nivel not between 1 and 999 then raise exception 'Confira árvore, ramo, ordem e nível.'; end if;
 if jsonb_typeof(n.atributos)<>'object' then raise exception 'Atributos inválidos.'; end if;
 for a in select * from jsonb_each(n.atributos) loop
  if a.key not in ('A','C','D','E','F','I','P','S','V') or jsonb_typeof(a.value)<>'number' or a.value::text !~ '^-?[0-9]+$' or a.value::text::int not between -999 and 999 then raise exception 'Use atributos Base inteiros entre -999 e 999.'; end if;
 end loop;
 n.dependencias:=array(select value::uuid from jsonb_array_elements_text(coalesce(d->'dependencias','[]')));
 n.cartas:=array(select value::uuid from jsonb_array_elements_text(coalesce(d->'cartas','[]')));
 if cardinality(n.dependencias)>50 or cardinality(n.cartas)>50 or
    cardinality(n.dependencias)<>(select count(distinct x) from unnest(n.dependencias) x) or
    cardinality(n.cartas)<>(select count(distinct x) from unnest(n.cartas) x) or
    n.id=any(n.dependencias) or n.carta_id=any(n.cartas) or
    exists(select from unnest(n.dependencias) x where not exists(select from rpg9.arvore_nos z where z.id=x and z.sala_id=s.id)) or
    exists(select from unnest(n.cartas) x where not exists(select from rpg9.cartas c where c.id=x and c.sala_id=s.id and not c.basica
        and c.id is distinct from k.id and c.origem_estrutural is distinct from k.id
        and not exists(select from rpg9.arvore_nos z where z.sala_id=s.id and z.carta_id=coalesce(c.origem_estrutural,c.id)))) then
    raise exception 'Dependências inválidas; use nós para cartas de árvore e cartas da sala para requisitos externos.';
 end if;
 if exists(with recursive alcance(id) as (
     select unnest(n.dependencias) union select unnest(z.dependencias) from alcance a join rpg9.arvore_nos z on z.sala_id=s.id and z.id=a.id
 ) select from alcance where id=n.id) then raise exception 'Dependência circular.'; end if;
 n.visivel:=coalesce((d->>'visivel')::boolean,false); n.ativa:=coalesce((d->>'ativa')::boolean,true);
 n.revisao:=coalesce(anterior.revisao+1,1);
 insert into rpg9.arvore_nos select n.* on conflict(id) do update set arvore=excluded.arvore,ramo=excluded.ramo,ordem=excluded.ordem,nivel=excluded.nivel,
   atributos=excluded.atributos,dependencias=excluded.dependencias,cartas=excluded.cartas,visivel=excluded.visivel,ativa=excluded.ativa,revisao=excluded.revisao;
 return n.id;
end $$;

create function rpg9.adquirir_no_arvore(s public.salas,d jsonb) returns uuid
language plpgsql set search_path='' as $$
declare f rpg9.fichas; n rpg9.arvore_nos; k rpg9.cartas; mestre boolean:=s.mestre_id=auth.uid();
 excecao boolean:=coalesce((d->>'excecao')::boolean,false); motivo text:=nullif(trim(d->>'motivo'),''); requisitos jsonb;
begin
 if auth.uid() is null or (excecao and (not mestre or motivo is null or length(motivo)>1000 or d->'confirmar' is distinct from 'true'::jsonb)) then
    raise exception 'Somente o mestre pode confirmar uma exceção com justificativa.'; end if;
 select * into f from rpg9.fichas where sala_id=s.id and id=(d->>'ficha_id')::uuid and tipo<>'modelo' and (mestre or dono_id=auth.uid()) for no key update;
 if not found or (f.tipo='jogador' and not f.formacao_confirmada) then raise exception 'Ficha formada indisponível.'; end if;
 select * into n from rpg9.arvore_nos where sala_id=s.id and id=(d->>'no_id')::uuid and (mestre or visivel);
 if not found then raise exception 'Habilidade indisponível.'; end if;
 if rpg9.arvore_adquirido(f,n) then return n.id; end if;
 if not n.ativa or n.revisao is distinct from (d->>'revisao')::int then raise exception 'A habilidade mudou ou está desativada.'; end if;
 requisitos:=rpg9.arvore_requisitos(f,n,mestre);
 if not excecao and (not n.visivel or exists(select from jsonb_array_elements(requisitos) r where r->'ok' is distinct from 'true'::jsonb)) then
    raise exception 'Pré-requisitos de aquisição não atendidos.'; end if;
 select * into strict k from rpg9.cartas where sala_id=s.id and id=n.carta_id for share;
 if k.basica or (k.estrutural is not null and k.estrutural not in ('raca','arquetipo')) then raise exception 'Carta incompatível.'; end if;
 if k.estrutural is null and exists(select from rpg9.bloqueios_cartas where sala_id=s.id and ficha_id=f.id and carta_id=k.id) then
    raise exception 'A carta tem bloqueio de acesso. O mestre deve resolver o bloqueio antes.'; end if;
 insert into rpg9.arvore_aquisicoes(sala_id,ficha_id,no_id,autor,excepcional,motivo,regra)
 values(s.id,f.id,n.id,auth.uid(),excecao,case when excecao then motivo end,to_jsonb(n)||jsonb_build_object('avaliacao',requisitos));
 if k.estrutural is null then
    insert into rpg9.destinos_carta(sala_id,ficha_id,carta_id) values(s.id,f.id,k.id) on conflict do nothing;
    insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte) values(s.id,f.id,k.id,true);
    perform rpg9.conferir_cartas(s.id,f.id);
 else
    perform rpg9.disparar_gatilhos(s.id,'vincular',gen_random_uuid()::text,f.id,k.id);
 end if;
 update rpg9.fichas set revisao=revisao+1 where id=f.id;
 return n.id;
end $$;

-- Projeção chamada somente ao abrir a árvore; não aumenta o estado sincronizado com regras ainda bloqueadas.
create function rpg9.arvore_estado(p_sala uuid,p_ficha uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare s public.salas:=rpg9.acesso(p_sala); f rpg9.fichas; mestre boolean:=s.mestre_id=auth.uid();
begin
 if auth.uid() is null or s.modo<>'rpg9' then raise exception 'Árvore indisponível.'; end if;
 if p_ficha is not null then
    select * into f from rpg9.fichas where sala_id=s.id and id=p_ficha and tipo<>'modelo' and (mestre or dono_id=auth.uid());
    if not found then raise exception 'Ficha indisponível.'; end if;
 elsif not mestre then raise exception 'Selecione sua ficha.'; end if;
 return coalesce((select jsonb_agg(
   jsonb_build_object('id',n.id,'carta_id',n.carta_id,'arvore',n.arvore,'ramo',n.ramo,'ordem',n.ordem,'revisao',n.revisao,
     'visivel',n.visivel,'ativa',n.ativa,'adquirida',coalesce(rpg9.arvore_adquirido(f,n),false),
     'requisitos',case when f.id is not null then rpg9.arvore_requisitos(f,n,mestre) else '[]' end,
     'carta',(to_jsonb(c)-array['sala_id','disponivel_para','imagem','miniatura'])||jsonb_build_object(
       'efeito_equipado',(select e.ajustes->'modificador' from rpg9.efeitos e where e.sala_id=s.id and e.carta_id=c.id and not e.fim_manual limit 1),
       'habilidades',coalesce((select jsonb_agg(to_jsonb(h)-array['sala_id','disponivel_para','imagem','miniatura'] order by h.nome) from rpg9.cartas h where h.sala_id=s.id and h.origem_estrutural=c.id),'[]')))
    || case when mestre then jsonb_build_object('nivel',n.nivel,'atributos',n.atributos,'dependencias',n.dependencias,'cartas',n.cartas,
       'registro',(select to_jsonb(a)-array['autor','sala_id','ficha_id','regra'] from rpg9.arvore_aquisicoes a where a.ficha_id=f.id and a.no_id=n.id)) else '{}' end
   order by n.arvore,n.ordem,n.ramo,c.nome)
 from rpg9.arvore_nos n join rpg9.cartas c on c.id=n.carta_id and c.sala_id=s.id
 where n.sala_id=s.id and (mestre or (n.visivel and n.ativa) or (f.id is not null and rpg9.arvore_adquirido(f,n)))),'[]');
end $$;
create function public.rpg9_arvore(p_sala uuid,p_ficha uuid default null) returns jsonb
language sql stable set search_path='' as $$select rpg9.arvore_estado(p_sala,p_ficha)$$;
revoke all on function rpg9.modelos_adquiridos(uuid,uuid),rpg9.tem_modelo(rpg9.fichas,uuid),rpg9.modelos_publicos(uuid,uuid),rpg9.proteger_modelo_arvore(),rpg9.arvore_possui(rpg9.fichas,uuid),rpg9.arvore_adquirido(rpg9.fichas,rpg9.arvore_nos),rpg9.arvore_requisitos(rpg9.fichas,rpg9.arvore_nos,boolean),rpg9.salvar_no_arvore(public.salas,jsonb),rpg9.adquirir_no_arvore(public.salas,jsonb),rpg9.arvore_estado(uuid,uuid),public.rpg9_arvore(uuid,uuid) from public,anon,authenticated;
grant execute on function rpg9.arvore_estado(uuid,uuid),public.rpg9_arvore(uuid,uuid) to authenticated;

CREATE OR REPLACE FUNCTION rpg9.estrutura_conhecida(s uuid, m uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
    select exists(select from rpg9.fichas f where f.sala_id=s and rpg9.tem_modelo(f,m)
        and ((f.dono_id=auth.uid() or rpg9.delegada(s,f.id,auth.uid())) or (rpg9.ficha_publica(s,f.id) and (rpg9.opcoes_visuais(s,f.id)->>'estruturas')::boolean and (m in (f.raca_id,f.arquetipo_id) or m=any(rpg9.modelos_publicos(s,f.id))))));
$function$;

CREATE OR REPLACE FUNCTION rpg9.estruturas_visiveis(sala uuid, mestre boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
    select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'nome',m.nome,'texto',m.texto,
        'estrutural',m.estrutural,'em_arvore',exists(select from rpg9.arvore_nos n where n.sala_id=sala and n.carta_id=m.id),'uso',m.uso,'revisao',m.revisao,'efeito_equipado',coalesce(e.ajustes->'modificador','{}'),
        'habilidades',coalesce((select jsonb_agg((to_jsonb(h)-array['imagem','miniatura','sala_id','disponivel_para']) || jsonb_build_object('tem_foto',h.miniatura is not null) || case when h.uso?'recarga'
                then jsonb_build_object('recargas',rpg9.recargas_visiveis((select s from public.salas s where s.id=sala),h.id,rpg9.minuto_da_mesa(sala)))
                else '{}'::jsonb end
            order by h.nome,h.id) from rpg9.cartas h where h.sala_id=sala and h.origem_estrutural=m.id),'[]'))
        order by m.nome,m.id),'[]')
    from rpg9.cartas m left join rpg9.efeitos e on e.sala_id=sala and e.carta_id=m.id and not e.fim_manual
    where m.sala_id=sala and m.estrutural in ('raca','arquetipo')
        and (mestre or rpg9.estrutura_conhecida(sala,m.id));
$function$;

CREATE OR REPLACE FUNCTION rpg9.efeitos_ativos_da_ficha(p_sala uuid, p_ficha uuid)
 RETURNS SETOF rpg9.efeitos
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
    return query
    select e.* from rpg9.efeitos_alvos a
    join rpg9.efeitos e on e.sala_id=a.sala_id and e.id=a.efeito_id
    join rpg9.fichas f on f.id=a.ficha_id
    where a.sala_id=p_sala and a.ficha_id=p_ficha and not a.encerrado and e.ativado and not e.fim_manual and not e.instantaneo
        and coalesce(e.expira_minuto>rpg9.minuto_da_mesa(p_sala),true) and (a.expira_passo is null or f.passo<a.expira_passo)
    union all
    select e.* from rpg9.vinculos v
    join rpg9.efeitos e on e.sala_id=v.sala_id and e.carta_id=v.carta_id and not e.fim_manual
    join rpg9.fichas f on f.id=v.ficha_id join rpg9.cartas c on c.id=v.carta_id
    where v.sala_id=p_sala and v.ficha_id=p_ficha and not v.no_monte and (not c.uso?'local_equipamento' or v.quantidade>0) and v.pronta_turno<=f.passo and (not coalesce((c.uso->>'empunhar')::boolean,false) or v.empunhada)
    union all
    select e.* from rpg9.fichas f join rpg9.efeitos e on e.sala_id=f.sala_id
        and rpg9.tem_modelo(f,e.carta_id) and not e.fim_manual
    where f.sala_id=p_sala and f.id=p_ficha;
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.afinidades_por_tipo(sala uuid, ficha uuid, etiquetas jsonb)
 RETURNS TABLE(imune boolean, reducao bigint, amplificacao bigint, resistencia bigint, protege_condicao boolean)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
    with alvo as (
        select f.* from rpg9.fichas f where f.sala_id=sala and f.id=ficha and f.tipo in ('jogador','npc')
    ), fontes as (
        select f.afinidades as regras from alvo f
        union all
        select c.uso->'afinidades' from alvo f join rpg9.cartas c
          on c.sala_id=f.sala_id and rpg9.tem_modelo(f,c.id) and c.uso?'afinidades'
        union all
        select c.uso->'afinidades' from alvo f join rpg9.vinculos v on v.sala_id=f.sala_id and v.ficha_id=f.id
        join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id and c.uso?'afinidades'
        where c.uso->'empunhar'='true'::jsonb and v.empunhada and not v.no_monte and not v.descartada and v.quantidade>0 and v.pronta_turno<=f.passo
          and (f.tipo='npc' or f.nivel>=rpg9.nivel_carta(c.uso))
          and not exists(select from rpg9.bloqueios_cartas b where b.sala_id=sala and b.ficha_id=f.id and b.carta_id=c.id)
    )
    select coalesce(bool_or((r.value->>'imune')::boolean),false),
        coalesce(sum((r.value->>'reducao')::int),0), coalesce(sum((r.value->>'amplificacao')::int),0),
        coalesce(sum((r.value->>'resistencia')::int),0), coalesce(bool_or((r.value->>'protege_condicao')::boolean),false)
    from fontes cross join lateral jsonb_each(fontes.regras) r where etiquetas ? r.key;
$function$;

CREATE OR REPLACE FUNCTION rpg9.disparar_gatilhos(sala uuid, evento text, origem text, portador uuid, carta uuid DEFAULT NULL::uuid, oponente uuid DEFAULT NULL::uuid, natural_dx integer DEFAULT NULL::integer, faces integer DEFAULT NULL::integer)
 RETURNS text[]
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    avisos text[] := '{}';
    mudou_ficha boolean := false;
    numero_efeito integer;
    item record;
    alvo uuid;
    efeito uuid;
    regra uuid;
    vinculo uuid;
    transicao boolean := evento in ('equipar','desequipar','vincular','desvincular');
    padrao text := case when evento in ('receber_dano','avancar_turno','natural') then 'portador' else 'carta' end;
begin
    if portador is null then return avisos; end if;
    if transicao then
        vinculo := md5(concat_ws('/',sala,portador,carta))::uuid;
        if evento in ('desequipar','desvincular') then
            update rpg9.efeitos set fim_manual=true where vinculo_gatilho=vinculo and not fim_manual;
        end if;
    end if;
    if not rpg9.ficha_na_cena(sala,portador) then return avisos; end if;
    for item in
        select c.id, g.value as config, g.ordinality as pos
        from rpg9.cartas c
        join rpg9.fichas f on f.sala_id=c.sala_id and f.id=portador and f.tipo<>'modelo'
            and (f.tipo='npc' or f.formacao_confirmada)
        cross join lateral jsonb_array_elements(c.uso->'gatilhos') with ordinality g
        where c.sala_id=sala and c.uso?'gatilhos' and g.value->>'evento'=evento
            and not rpg9.carta_bloqueada_fase(sala,portador,c.id) and (not exists(select from rpg9.bloqueios_cartas b where b.sala_id=sala and b.ficha_id=f.id and b.carta_id=c.id))
            and (f.tipo='npc' or f.nivel>=rpg9.nivel_carta(c.uso))
            and (evento<>'natural' or natural_dx=case when g.value->>'natural'='maximo' then faces else (g.value->>'natural')::int end)
            and (c.id=carta or (evento in ('vincular','desvincular') and c.origem_estrutural=carta)
                or (not transicao and coalesce(g.value->>'escuta',padrao)='portador' and (
                    rpg9.tem_modelo(f,c.id) or rpg9.tem_modelo(f,c.origem_estrutural)
                    or exists(select from rpg9.vinculos v where v.sala_id=sala and v.ficha_id=f.id and v.carta_id=c.id
                        and not v.no_monte and not v.descartada and v.quantidade>0 and v.pronta_turno<=f.passo
                        and (not coalesce((c.uso->>'empunhar')::boolean,false) or v.empunhada)))))
        order by c.id,g.ordinality
    loop
        alvo := case item.config->>'alvo' when 'portador' then portador else oponente end;
        if alvo is null or not rpg9.ficha_na_cena(sala,alvo) then continue; end if;
        -- Uma origem estável por transição e por dado, inclusive ao repetir uma confirmação.
        regra := md5(concat_ws('/',sala,portador,item.id,item.pos,evento,alvo))::uuid;
        efeito := md5(concat_ws('/',origem,regra))::uuid;
        if exists(select from rpg9.efeitos e where e.id=efeito) then continue; end if;
        if coalesce((item.config#>>'{efeito,latencia,quantidade}')::int,0)>0 and exists(
            select from rpg9.efeitos e where e.regra_gatilho=regra and (rpg9.pendente(e)
                or rpg9.efeito_ativo(e,(rpg9.mesa_da_cena(sala)).turno))
        ) then continue; end if;
        if coalesce((item.config#>>'{efeito,latencia,quantidade}')::int,0)=0 and item.config->'efeito'?'etiquetas' and exists(
            select from rpg9.afinidades_por_tipo(sala,alvo,item.config#>'{efeito,etiquetas}') a where a.protege_condicao
        ) then continue; end if;
        update rpg9.efeitos set fim_manual=true where regra_gatilho=regra and not fim_manual and not instantaneo;
        perform rpg9.controlar_efeito(sala,'efeito',(item.config->'efeito') ||
            jsonb_build_object('id',efeito,'alvos',jsonb_build_array(alvo),'carta_origem',item.id,
                'evento_origem',evento,'origem_gatilho',origem));
        mudou_ficha:=true;
        update rpg9.efeitos set regra_gatilho=regra,
            vinculo_gatilho=case when evento in ('equipar','vincular') and (not instantaneo or not ativado) then vinculo end
            where id=efeito returning numero into numero_efeito;
        if item.config->'efeito'->'publico'='true'::jsonb then
            avisos:=array_append(avisos,format('%s (E%s)',item.config->'efeito'->>'titulo',numero_efeito));
        end if;
    end loop;
    if mudou_ficha and origem like 'avulso/%' then
        perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||sala::text,true);
    end if;
    if evento in ('acertar','errar','receber_dano','defender','avancar_turno') then
        perform rpg9.avaliar_fase(sala,portador,null,null,evento,'gatilho/'||evento||'/'||origem);
    end if;
    return avisos;
end $function$;

CREATE OR REPLACE FUNCTION rpg9.pode_ler_efeito(p_sala salas, p_efeito rpg9.efeitos)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
    select p_efeito.sala_id=p_sala.id and (p_efeito.ativado or rpg9.origem_pendente_na_cena(p_efeito)) and (
        p_sala.mestre_id=auth.uid()
        or (p_efeito.carta_id is not null and (
            rpg9.entregue(p_sala.id,p_efeito.carta_id) or rpg9.carta_revelada(p_sala.id,p_efeito.carta_id)
        ))
        or exists(select from rpg9.fichas f where f.sala_id=p_sala.id and (f.dono_id=auth.uid() or rpg9.delegada(p_sala.id,f.id,auth.uid()))
            and rpg9.tem_modelo(f,p_efeito.carta_id))
        or (rpg9.participa_cena(p_sala.id,auth.uid()) and rpg9.efeito_visivel_na_cena(p_efeito))
        or exists(select from rpg9.efeitos_alvos a join rpg9.fichas f on f.sala_id=a.sala_id and f.id=a.ficha_id
            where a.efeito_id=p_efeito.id and (f.dono_id=auth.uid() or rpg9.delegada(p_sala.id,f.id,auth.uid()))
                and (p_efeito.publico or not exists(select from rpg9.dialogos d where d.id=p_efeito.id)))
    );
$function$;

CREATE OR REPLACE FUNCTION rpg9.usar_cartas_interno(p_sala salas, p_dados jsonb, p_defesa_dir boolean, p_faces integer, previa boolean, autor_uso uuid, proposta uuid, destinos uuid[], dupla jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    v_mestre boolean := p_sala.mestre_id = autor_uso;
    v_ficha rpg9.fichas;
    v_mesa rpg9.mesas;
    faces integer;
    v_carta rpg9.cartas;
    v_acao jsonb;
    v_categoria text;
    v_usos_categoria bigint;
    v_categorias_turno jsonb;
    v_custo bigint := 0;
    v_reservado bigint;
    v_disponivel bigint;
    v_custo_carta bigint;
    v_usos integer;
    v_usos_cena integer;
    v_usos_por_carta jsonb;
    v_usos_na_cena jsonb;
    v_linhas text[] := '{}';
    v_linha text;
    resumos text[]; v_resumo text;
    v_reacao boolean:=coalesce((p_dados->>'reagir')::boolean,false);
    pessoa_recarga uuid;
    avulsa boolean:=p_defesa_dir and coalesce(p_dados->'resistencia_avulsa'='true'::jsonb,false);
    v_aparar boolean; v_dados jsonb; v_consequencia jsonb; v_custos jsonb:='{}'; v_vez uuid;
    alvo uuid; atributo_defesa text; nome_alvo text; equipamento rpg9.vinculos; parcela record; total integer; q integer; consumo integer; destino text; autorizada boolean;
begin
    v_vez:=p_sala.turno_usuario;
    if not v_mestre and (p_sala.dado_modo = 'bloqueado' or
        (not v_reacao and p_sala.dado_modo = 'individual' and not exists (
            select 1 from public.participantes where sala_id = p_sala.id
                and usuario_id = autor_uso and dado_autorizado
        )) or (not v_reacao and v_vez is not null and v_vez <> autor_uso)) then
        raise exception 'Aguarde o mestre liberar a ação para você.';
    end if;
    v_mesa:=rpg9.mesa_da_cena(p_sala.id);
    faces:=coalesce(p_faces,v_mesa.faces_dado);
    if v_mesa.turno is distinct from (p_dados->>'turno')::integer
        or v_mesa.sessao_ativa_id is distinct from (p_dados->>'sessao_id')::uuid then
        raise exception 'O turno ou a sessão mudou. Abra o seletor novamente.';
    end if;
    if p_dados ? 'turnos_ativos' and v_mesa.turnos_ativos is distinct from (p_dados->>'turnos_ativos')::boolean then
        raise exception 'A contagem mudou. Abra o seletor novamente.';
    end if;
    if p_dados ? 'cena_acoes' and v_mesa.cena_acoes is distinct from (p_dados->>'cena_acoes')::integer then
        raise exception 'O mestre iniciou outra cena. Abra o seletor novamente.';
    end if;
    select * into v_ficha from rpg9.fichas
    where sala_id = p_sala.id and id = (p_dados->>'ficha_id')::uuid and tipo <> 'modelo'
        and (v_mestre or dono_id = autor_uso or rpg9.delegada(p_sala.id,id,autor_uso)) for no key update;
    if not found then
        raise exception 'Ficha indisponível para esta ação.';
    end if;
    if v_ficha.revisao is distinct from (p_dados->>'revisao')::integer then
        raise exception 'A ficha mudou. Confira o saldo de PA antes de enviar novamente.';
    end if;
    if jsonb_typeof(p_dados->'acoes') is distinct from 'array' then
        raise exception 'Selecione as cartas que quer usar.';
    end if;
    if jsonb_array_length(p_dados->'acoes') not between 1 and 100 then
        raise exception 'Selecione de 1 a 100 ações.';
    end if;

    perform rpg9.redutor(p_sala.id,v_ficha.id);
    if not rpg9.ficha_na_cena(p_sala.id,v_ficha.id) then raise exception 'Escolha quem participa desta cena.'; end if;
    if v_reacao and not v_mestre and not p_defesa_dir then
        autorizada:=case when rpg9.cena_atual() is null then v_ficha.reacao else
            (select e.reacao from rpg9.elenco e where e.cena_id=rpg9.cena_atual() and e.ficha_id=v_ficha.id and e.participa) end;
        if not coalesce(autorizada,false) then raise exception 'Aguarde autorização para reagir.'; end if;
    end if;
    if v_reacao and jsonb_array_length(p_dados->'acoes')<>1 then raise exception 'Escolha uma carta para a reação.'; end if;

        if dupla is not null then
            v_custos:=dupla->'reservas';
            for parcela in select * from jsonb_each_text(v_custos) loop
                perform rpg9.saldo_reserva(v_ficha.forcas,parcela.key,parcela.value::int);
            end loop;
            if v_mesa.turnos_ativos then v_custo:=(dupla->>'pa')::int; end if;
        end if;
        v_reservado := case when v_mesa.turnos_ativos then rpg9.pa_de_protecao(p_sala.id, v_ficha.id) else 0 end;
    v_disponivel := 0;
    v_usos_por_carta := v_ficha.usos_cartas_turno;
    v_usos_na_cena := case when rpg9.cena_atual() is null then v_ficha.usos_cartas_cena else
        (select usos from rpg9.elenco where cena_id=rpg9.cena_atual() and ficha_id=v_ficha.id) end;
    v_categorias_turno := v_ficha.usos_categorias_turno;
    for v_acao in select a.value from jsonb_array_elements(p_dados->'acoes') with ordinality a order by a.ordinality loop
        select c.* into v_carta from rpg9.cartas c
        where c.sala_id = p_sala.id and c.id = (v_acao->>'id')::uuid and (
            (c.estrutural='habilidade' and rpg9.tem_modelo(v_ficha,c.origem_estrutural))
            or (c.basica and rpg9.pode_usar_basica(p_sala.id, v_ficha.id, c.id))
            or (not c.basica and exists (select from rpg9.vinculos v where v.sala_id = c.sala_id
                and v.carta_id = c.id and v.ficha_id = v_ficha.id
                and not v.no_monte and not v.descartada and v.pronta_turno <= v_ficha.passo and v.quantidade>0 and (not coalesce((c.uso->>'empunhar')::boolean,false) or v.empunhada))
                and not rpg9.carta_bloqueada_fase(p_sala.id,v_ficha.id,c.id) and (v_mestre or rpg9.ficha_tem_carta(p_sala.id, v_ficha.id, c.id)))
        );
        if not found or (v_mesa.turnos_ativos and v_carta.pa is null and not(v_reacao and v_carta.uso?'aparar')) then
            raise exception 'Selecione ações disponíveis com custo em PA definido.';
        end if;
        if dupla is null and not p_defesa_dir and not v_carta.basica and exists(
            select from rpg9.regras_invocacao where carta_id=v_carta.id and ativa) then
            v_carta.uso:=jsonb_set(coalesce(v_carta.uso,'{}'),'{consequencia}',
                coalesce(v_carta.uso->'consequencia','{}')||'{"invocacao":true}'::jsonb);
        end if;
        if dupla?'consequencia' then
            v_carta.uso:=jsonb_set(v_carta.uso,'{consequencia}',dupla->'consequencia');
        end if;
        perform rpg9.conferir_uso_inventario(v_ficha,v_carta);
        if v_ficha.tipo='jogador' and not v_carta.basica and v_ficha.nivel<rpg9.nivel_carta(v_carta.uso) then
            raise exception '% exige nível %.',v_carta.nome,rpg9.nivel_carta(v_carta.uso);
        end if;
        if v_carta.estrutural='habilidade' and not p_defesa_dir and
            ((not v_mestre and coalesce((v_acao->>'bonus')::int,0)<>0)
             or ((v_carta.rolar_acerto or v_carta.faixas is not null) and not coalesce((v_acao->>'rolar')::boolean,false))) then
            raise exception 'Use a rolagem e os modificadores indicados na habilidade.';
        end if;
        if v_carta.defesa_estrutural is not null and not p_defesa_dir and
            (v_acao->>'alvo_id' is null or v_acao->>'atributo_defesa' is distinct from v_carta.defesa_estrutural
             or not coalesce((v_acao->>'rolar')::boolean,false)) then
            raise exception 'Escolha um alvo e use a defesa indicada na habilidade.';
        end if;
        if v_acao->>'alvo_id' is not null and v_carta.uso?'defesa_alvo'
            and v_acao->>'atributo_defesa' is distinct from v_carta.uso->>'defesa_alvo' then
            raise exception 'Use o atributo de defesa indicado na carta.';
        end if;
        if v_carta.revisao is distinct from (v_acao->>'revisao')::integer then
            raise exception 'Uma carta selecionada mudou. Abra o seletor novamente.';
        end if;
        select * into equipamento from rpg9.vinculos where ficha_id=v_ficha.id and carta_id=v_carta.id;
        if coalesce(equipamento.estrutura_atual,(v_carta.uso->>'estrutura')::int)=0 then raise exception '% está sem estrutura.',v_carta.nome; end if;
        if v_carta.uso->>'desgaste'='faixas' and coalesce(equipamento.desgaste,0)>0 then
            v_carta.faixas:=array(select greatest(0,valor-equipamento.desgaste) from unnest(v_carta.faixas) with ordinality f(valor,n) order by n);
            if v_carta.faixas[2]=0 then raise exception '% precisa de reparo.',v_carta.nome; end if;
        end if;
        v_aparar:=v_reacao and v_carta.uso?'aparar' and (not avulsa or p_dados->'defesa_avulsa'='true'::jsonb);
        if v_reacao and not avulsa and not v_aparar and not coalesce((v_carta.uso->>'reacao')::boolean,false) then raise exception 'Esta carta não possui reação.'; end if;
        pessoa_recarga:=case when v_carta.uso->>'recarga'='pessoa_dia' then (v_acao->>'pessoa_recarga')::uuid end;
        
        if not previa then
            perform rpg9.usar_recarga(p_sala.id,v_carta,v_ficha.id,pessoa_recarga);
        elsif exists(select from rpg9.recargas_narrativas r where r.sala_id=p_sala.id and r.carta_id=v_carta.id
            and r.tipo=v_carta.uso->>'recarga' and r.ficha_id=coalesce(pessoa_recarga,v_ficha.id)) then
            raise exception '% está em recarga.',v_carta.nome;
        end if;
        perform rpg9.conferir_condicao(p_sala.id,v_ficha.id,
            case when p_defesa_dir then 'defender' when v_reacao then 'reagir' else 'usar' end,v_carta,v_aparar);
        if v_aparar then
            v_carta.pa:=coalesce((v_carta.uso->'aparar'->>'pa')::int,0); v_carta.faixas:=null;
            v_carta.rolar_acerto:=true; v_carta.atributo_acerto:=v_carta.uso->'aparar'->>'atributo';
            v_carta.bonus_acerto:=coalesce((v_carta.uso->'aparar'->>'bonus')::int,0); v_carta.nivel_acerto:=false;
            if v_carta.uso->>'desgaste'='defesa' and coalesce(equipamento.desgaste,0)>0 then
                v_carta.bonus_acerto:=greatest(0,v_carta.bonus_acerto-equipamento.desgaste); end if;
            v_carta.categoria_id:='defesa';
            v_carta.limite_uso:=case when v_carta.uso->'aparar'->'progressivo'='true'::jsonb then 'repetir' else 'livre' end;
        end if;
        if avulsa and not v_aparar and v_carta.tipo='Proteção' and v_carta.pa>0 then
            -- A reserva da proteção equipada já foi descontada do saldo disponível.
            v_carta.pa:=0;
            v_carta.limite_uso:='livre';
        end if;
        if not v_reacao and v_carta.tipo = 'Proteção' and v_carta.pa > 0 then
            raise exception '% já está equipada e reserva % PA por turno.', v_carta.nome, v_carta.pa;
        end if;
        v_usos := case when v_mesa.turnos_ativos then coalesce((v_usos_por_carta->>v_carta.id::text)::integer, 0) else 0 end;
        if v_carta.limite_uso = 'turno' and v_usos > 0 then
            raise exception '% já foi usada neste turno.', v_carta.nome;
        end if;
        -- Cenas abertas antes desta migração guardavam apenas se a carta havia sido usada.
        v_usos_cena := coalesce(
            nullif(v_usos_na_cena->>v_carta.id::text, 'true')::integer,
            case when v_usos_na_cena ? v_carta.id::text then greatest(1, v_usos) else 0 end
        );
        if v_carta.limite_uso = 'cena' and v_usos_cena > 0 then
            raise exception '% já foi usada nesta cena.', v_carta.nome;
        end if;
        if v_mesa.turnos_ativos and v_usos >= v_carta.max_usos_turno then
            raise exception '% atingiu o limite de % usos neste turno.', v_carta.nome, v_carta.max_usos_turno;
        end if;
        if v_usos_cena >= v_carta.max_usos_cena then
            raise exception '% atingiu o limite de % usos nesta cena.', v_carta.nome, v_carta.max_usos_cena;
        end if;
        if v_mesa.turnos_ativos then
            v_categoria := coalesce(v_carta.categoria_id, rpg9.categoria_padrao(v_carta.tipo));
            v_usos_categoria := coalesce((v_categorias_turno->>v_categoria)::bigint, 0);
            v_custo_carta := v_carta.pa;
            if v_carta.limite_uso <> 'livre' and v_usos_categoria > 0 then
                -- O menor custo inicial para calcular a repetição é 1 PA.
                -- A selected 0 PA defense gets one free use, then pays 1, 2, 4...
                v_custo_carta := greatest(1, v_carta.pa)::bigint *
                    (1::bigint << (least(v_usos_categoria, 31)::integer - case when v_aparar and v_carta.pa=0 then 1 else 0 end));
            end if;
            v_disponivel := greatest(0,v_ficha.pa::bigint
                +rpg9.ajuste_pa_condicoes(p_sala.id,v_ficha.id)-v_reservado);
            v_custo := v_custo + v_custo_carta;
            if v_custo > v_disponivel then
                raise exception 'PA insuficiente para as ações selecionadas. % custa % PA no %º uso deste turno.',
                    v_carta.nome, v_custo_carta, v_usos + 1;
            end if;
            v_categorias_turno := v_categorias_turno || jsonb_build_object(v_categoria, v_usos_categoria + 1);
            v_usos_por_carta := jsonb_set(v_usos_por_carta, array[v_carta.id::text], to_jsonb(v_usos + 1));
        end if;
        v_usos_na_cena := v_usos_na_cena || jsonb_build_object(v_carta.id::text, v_usos_cena + 1);

        alvo := (v_acao->>'alvo_id')::uuid;
        atributo_defesa := nullif(v_acao->>'atributo_defesa','');
        if alvo is not null then
            if v_reacao or not v_carta.rolar_acerto or not coalesce((v_acao->>'rolar')::boolean,false)
                or coalesce(v_carta.uso->'consequencia','{}')='{}' then
                raise exception 'Para direcionar o ataque, use a rolagem de acerto de uma carta com consequência.';
            end if;
            if alvo=v_ficha.id or not rpg9.alvo_de_ataque(p_sala,alvo) then
                raise exception 'Escolha outro personagem disponível nesta cena.';
            end if;
            select nome into nome_alvo from rpg9.fichas where sala_id=p_sala.id and id=alvo;
        end if;
        v_dados:=jsonb_build_object('faces_dado',faces); v_consequencia:=case when v_aparar or avulsa then '{}'::jsonb else coalesce(v_carta.uso->'consequencia','{}') end;
        for parcela in select * from jsonb_each_text(case when v_aparar then '{}'::jsonb else coalesce(v_carta.uso->'custo','{}') end) loop
            total:=coalesce((v_custos->>parcela.key)::int,0)+parcela.value::int;
            perform rpg9.saldo_reserva(v_ficha.forcas,parcela.key,total);
            v_custos:=v_custos||jsonb_build_object(parcela.key,total);
        end loop;
        if previa then
            if not v_carta.basica and (v_carta.uso?'consumo' or v_carta.uso->>'destino'='consumir'
                or v_carta.uso->'cargas'='true'::jsonb)
                and coalesce(equipamento.quantidade,0)<coalesce((v_carta.uso->>'consumo')::int,1) then
                raise exception 'Doses ou cargas insuficientes de %.',v_carta.nome;
            end if;
            if dupla is null then return jsonb_build_object('pa',v_custo); end if;
            return jsonb_build_object('pa',v_custo,'reservas',v_custos);
        end if;

        if dupla->'apoio'='true' then
            perform rpg9.disparar_gatilhos(p_sala.id,'usar',proposta::text||'/apoio',v_ficha.id,v_carta.id,destinos[1]);
        else
        v_resumo := regexp_replace(trim(v_carta.texto), '[[:space:]]+', ' ', 'g');
        if char_length(v_resumo) > 160 then
            v_resumo := left(v_resumo, 157) || '…';
        end if;
        v_linha := case when v_mesa.turnos_ativos then format('• %s (%s PA%s) · %s', v_carta.nome, v_custo_carta,
            case when v_usos > 0 then format(' · %sº uso', v_usos + 1) else '' end, v_resumo)
            else format('• %s · %s',v_carta.nome,v_resumo) end;
        if coalesce((v_acao->>'rolar')::boolean, false) then
            alvo := (v_acao->>'alvo_id')::uuid;
        atributo_defesa := nullif(v_acao->>'atributo_defesa','');
        if alvo is not null then
            if v_reacao or not v_carta.rolar_acerto or not coalesce((v_acao->>'rolar')::boolean,false)
                or coalesce(v_carta.uso->'consequencia','{}')='{}' then
                raise exception 'Para direcionar o ataque, use a rolagem de acerto de uma carta com consequência.';
            end if;
            if alvo=v_ficha.id or not rpg9.alvo_de_ataque(p_sala,alvo) then
                raise exception 'Escolha outro personagem disponível nesta cena.';
            end if;
            select nome into nome_alvo from rpg9.fichas where sala_id=p_sala.id and id=alvo;
        end if;
        v_dados:=rpg9.dados_da_carta(v_carta,v_ficha,coalesce((v_acao->>'bonus')::integer,0),faces);
            v_linha:=v_linha||(v_dados->>'texto');
            if v_aparar and v_carta.uso?'desgaste' and (v_dados->>'d10_acerto')::int=1 and equipamento.carta_id is not null then
                update rpg9.vinculos set desgaste=least(9999,desgaste+1) where ficha_id=v_ficha.id and carta_id=v_carta.id returning desgaste into q;
                alvo := (v_acao->>'alvo_id')::uuid;
        atributo_defesa := nullif(v_acao->>'atributo_defesa','');
        if alvo is not null then
            if v_reacao or not v_carta.rolar_acerto or not coalesce((v_acao->>'rolar')::boolean,false)
                or coalesce(v_carta.uso->'consequencia','{}')='{}' then
                raise exception 'Para direcionar o ataque, use a rolagem de acerto de uma carta com consequência.';
            end if;
            if alvo=v_ficha.id or not rpg9.alvo_de_ataque(p_sala,alvo) then
                raise exception 'Escolha outro personagem disponível nesta cena.';
            end if;
            select nome into nome_alvo from rpg9.fichas where sala_id=p_sala.id and id=alvo;
        end if;
        v_dados:=v_dados||jsonb_build_object('desgaste',q); v_linha:=v_linha||' · Desgaste do equipamento: '||q;
            end if;
        end if;
        if alvo is not null then
            if v_dados->>'acerto' is null then raise exception 'A carta precisa gerar uma rolagem de acerto.'; end if;
            v_dados := v_dados||jsonb_build_object('alvo_direcionado',nome_alvo,'respostas',coalesce(v_carta.uso->>'respostas','todas'));
            v_linha := v_linha || ' · Alvo: ' || nome_alvo || ' · Aguardando defesa';
        end if;
        if v_reacao then v_linha:=v_linha||case when v_aparar then ' · Aparar' else ' · Reação' end; end if;
        if pessoa_recarga is not null then
            if alvo is not null and alvo<>pessoa_recarga then raise exception 'Use o mesmo alvo no ataque e na recarga por pessoa.'; end if;
            v_dados:=v_dados||jsonb_build_object('pessoa_recarga',pessoa_recarga);
        end if;
        insert into rpg9.cartas_em_jogo(sala_id,cena_id,ficha_id,carta_id,por_uso) values(p_sala.id,rpg9.cena_atual(),v_ficha.id,v_carta.id,true)
            on conflict(sala_id,cena_id,ficha_id,carta_id) do update set por_uso=true;

        if proposta is not null then
            v_dados:=v_dados||jsonb_build_object('proposta_tatica',proposta);
            if alvo is null then v_dados:=v_dados||jsonb_build_object('alvos_taticos',destinos); end if;
        end if;
        insert into rpg9.acoes_cartas(sala_id,cena_id,sessao_id,turno,ficha_id,carta_id,personagem,nome,custo,dados,consequencia,situacao,alvejado_id,atributo_defesa)
            values(p_sala.id,rpg9.cena_atual(),v_mesa.sessao_ativa_id,v_mesa.turno,v_ficha.id,v_carta.id,v_ficha.nome,coalesce(dupla->>'nome',v_carta.nome),
            jsonb_build_object('PA',coalesce(case when dupla is not null then v_custo else v_custo_carta end,0))||case when dupla is not null then v_custos when v_aparar then '{}'::jsonb else coalesce(v_carta.uso->'custo','{}') end,
            v_dados||jsonb_build_object('reacao',v_reacao)||case when p_defesa_dir then jsonb_build_object('atacante_aparo',p_dados->'atacante_aparo') else '{}'::jsonb end,v_consequencia,case when v_consequencia='{}' then 'registrada' else 'pendente' end,alvo,case when alvo is not null then atributo_defesa end);

        -- Mesma rolagem. Cada defesa tem sua própria resolução, sem novo uso.
        if proposta is not null and alvo is not null then
            insert into rpg9.acoes_cartas(sala_id,cena_id,sessao_id,turno,ficha_id,carta_id,personagem,nome,
                custo,dados,consequencia,situacao,alvejado_id,atributo_defesa)
            select p_sala.id,rpg9.cena_atual(),v_mesa.sessao_ativa_id,v_mesa.turno,v_ficha.id,v_carta.id,
                v_ficha.nome,coalesce(dupla->>'nome',v_carta.nome),'{}',v_dados||jsonb_build_object('reacao',false,'desdobramento',true,
                'alvo_direcionado',f.nome),v_consequencia,'pendente',f.id,atributo_defesa
            from rpg9.fichas f where f.sala_id=p_sala.id and f.id=any(destinos) and f.id<>alvo;
        end if;

        end if;
        destino:=case when v_aparar then 'mao' else coalesce(v_carta.uso->>'destino','mao') end;
        if not v_carta.basica then
            if v_carta.uso->>'vinculo_obrigatorio'='usar' and equipamento.vinculo_obrigatorio is null then
                update rpg9.vinculos set vinculo_obrigatorio='usar' where ficha_id=v_ficha.id and carta_id=v_carta.id
                    and vinculo_obrigatorio is null returning vinculo_obrigatorio into equipamento.vinculo_obrigatorio;
            end if;
            if not v_aparar and (v_carta.uso?'consumo' or destino='consumir' or v_carta.uso->'cargas'='true'::jsonb) then
                consumo:=coalesce((v_carta.uso->>'consumo')::int,1);
                update rpg9.vinculos set quantidade=quantidade-consumo
                where ficha_id=v_ficha.id and carta_id=v_carta.id and quantidade>=consumo returning quantidade into q;
                if not found then raise exception 'Doses ou cargas insuficientes de % (uso exige %).',v_carta.nome,consumo; end if;
                v_linha:=v_linha||format(' · Gastou %s dose(s)/carga(s) · Restam %s',consumo,q);
                if q=0 then
                    destino:=coalesce(v_carta.uso->>'destino_esgotado',case when destino='consumir' then 'descarte' else destino end);
                end if;
            end if;
            -- Spending charges is still part of use. A bound item stays in the Hand even when empty.
            if destino in ('monte','descarte') and coalesce(equipamento.vinculo_obrigatorio,'liberado')='liberado' then
                update rpg9.vinculos set no_monte=true,descartada=(destino='descarte'),empunhada=false,pronta_turno=0
                where ficha_id=v_ficha.id and carta_id=v_carta.id;
            end if;
        end if;
        resumos:=array_append(resumos, concat_ws(' · ',v_carta.nome,
            case when alvo is not null then 'Alvo '||nome_alvo end,
            case when v_dados?'acerto' then 'Acerto '||(v_dados->>'acerto') end,
            case when alvo is not null then 'Aguardando defesa' when v_consequencia<>'{}' then 'Consequência pendente' else 'Uso registrado' end));
        v_linhas := array_append(v_linhas, v_linha);
    end loop;

    if v_custos<>'{}' then
        perform rpg9.alterar_atuais(p_sala.id,v_ficha.id,(select jsonb_object_agg(key,-value::int) from jsonb_each_text(v_custos)));
        v_linhas:=array_append(v_linhas,'Custo ao usar · '||(select string_agg(value||' '||key,', ' order by key) from jsonb_each_text(v_custos)));
    end if;
    if rpg9.cena_atual() is not null then update rpg9.elenco set usos=v_usos_na_cena,reacao=case when v_reacao and not p_defesa_dir then false else reacao end
        where cena_id=rpg9.cena_atual() and ficha_id=v_ficha.id; end if;
    update rpg9.fichas
    set reacao=case when v_reacao and not p_defesa_dir and rpg9.cena_atual() is null then false else reacao end,pa = pa - v_custo, usos_cartas_turno = v_usos_por_carta, usos_cartas_cena = case when rpg9.cena_atual() is null then v_usos_na_cena else usos_cartas_cena end,
        usos_categorias_turno = v_categorias_turno, revisao = revisao + 1
    where sala_id = p_sala.id and id = v_ficha.id;

        if dupla is not null then return jsonb_build_object('pa',v_custo,'reservas',v_custos); end if;
        if p_defesa_dir then return v_dados; end if;
    if proposta is not null then
        return rpg9.publicar_cartas(p_sala.id,v_ficha.id,p_dados->'acoes',
            format('%s · %s · %s%s',v_ficha.nome,coalesce(dupla->>'nome',v_carta.nome),
                (select string_agg(f.nome,', ' order by f.nome) from rpg9.fichas f where f.id=any(destinos)),
                case when alvo is not null then ' · Acerto '||(v_dados->>'acerto')||' · Aguardando defesa'
                     when v_consequencia<>'{}' then ' · Consequência pendente' else ' · Uso registrado' end));
    end if;

    if not v_mesa.turnos_ativos then
        return rpg9.publicar_cartas(p_sala.id,v_ficha.id,p_dados->'acoes',format(E'%s · %s\nDetalhes da jogada\n%s',v_ficha.nome,array_to_string(resumos,' / '),array_to_string(v_linhas,E'\n')));
    end if;
    return rpg9.publicar_cartas(p_sala.id,v_ficha.id,p_dados->'acoes', format(
        E'%s · Turno %s · %s\nNesta ação: %s PA · Restam %s/%s PA%s',
        v_ficha.nome, v_mesa.turno, array_to_string(resumos,' / '),
        v_custo, greatest(0,v_ficha.pa::bigint-v_custo-v_reservado
            +rpg9.ajuste_pa_condicoes(p_sala.id,v_ficha.id)),
        greatest(0,v_ficha.pa_turno::bigint+rpg9.ajuste_pa_condicoes(p_sala.id,v_ficha.id)),
        case when v_reservado > 0 then format(' · Proteções: %s PA reservados', v_reservado) else '' end)||E'\nDetalhes da jogada\n'||array_to_string(v_linhas,E'\n'));
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.operar_tatica(s salas, cena uuid, d jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    op text:=d->>'op';
    mestre boolean:=s.mestre_id=auth.uid();
    m rpg9.mesas:=rpg9.mesa_da_cena(s.id);
    p rpg9.propostas_taticas;
    k rpg9.cartas;
    a jsonb; r jsonb; v jsonb; acao jsonb;
    ids uuid[]; sugeridos uuid[]; elegiveis uuid[];
    id_pedido uuid:=(d->>'id')::uuid;
    medida numeric; alcance numeric;
    resultado jsonb:='{}';
    contra boolean;
begin
    perform pg_advisory_xact_lock(hashtextextended(s.id::text,704));
    if cena is null or not exists(select from rpg9.cenas where id=cena and sala_id=s.id
        and sessao_id is not distinct from m.sessao_ativa_id and estado='aberta')
        or (not mestre and not rpg9.participa_cena(s.id,auth.uid())) then raise exception 'Abra uma cena ativa da sessão.'; end if;
    if op is null then raise exception 'Escolha uma operação.'; end if;
    if not mestre and op not in ('propor','cancelar') then raise exception 'Controle reservado ao mestre.'; end if;
    if op='escala' then
        if d->'ativa'='true' then
            if coalesce((d->>'largura')::int,0) not between 1 and 200 or coalesce((d->>'altura')::int,0) not between 1 and 200
                then raise exception 'Use dimensões entre 1 e 200 unidades.'; end if;
            r:=jsonb_build_object('largura',(d->>'largura')::int,'altura',(d->>'altura')::int,'grade',coalesce(d->'grade'='true',false));
        end if;
        update rpg9.cenas set tatica=r where id=cena;
        update rpg9.propostas_taticas set situacao='cancelada' where cena_id=cena and situacao='pendente';
    elsif op='regra' then
        if d->>'forma'<>'nenhuma' then
            medida:=(d->>'medida')::numeric; alcance:=(d->>'alcance')::numeric;
            if d->>'forma' not in ('ponto','circulo','linha','cone') or coalesce(alcance,0) not between 0.01 and 300
                or (d->>'forma'<>'ponto' and coalesce(medida,0) not between 0.01 and
                    case when d->>'forma'='cone' then 180 else 300 end) then raise exception 'Confira forma, alcance e medida.'; end if;
            r:=jsonb_build_object('forma',d->>'forma','alcance',alcance,'medida',case when d->>'forma'='ponto' then 0 else medida end);
        end if;
        update rpg9.cartas set tatica=r,revisao=revisao+1 where sala_id=s.id and id=(d->>'carta')::uuid
            and (estrutural is null or estrutural='habilidade') and revisao=(d->>'revisao')::int;
        if not found then raise exception 'Confira a carta ou habilidade atual.'; end if;
    elsif op in ('propor','revisar','confirmar','cancelar') then
        select * into p from rpg9.propostas_taticas where sala_id=s.id and cena_id=cena and id=id_pedido
            and (autor=auth.uid() or mestre) for update;
        if found then
            if op='propor' or p.situacao<>'pendente' then return jsonb_build_object('id',p.id,'situacao',p.situacao); end if;
        elsif op='propor' then
            p.id:=id_pedido; p.autor:=auth.uid(); p.sala_id:=s.id; p.cena_id:=cena; p.faces:=m.faces_dado;
            p.x:=(d->>'x')::int; p.y:=(d->>'y')::int;
            if p.id is null or coalesce(p.x,-1) not between 0 and 10000 or coalesce(p.y,-1) not between 0 and 10000
                or jsonb_typeof(d#>'{uso,acoes}') is distinct from 'array' or jsonb_array_length(d#>'{uso,acoes}')<>1
                or (d#>>'{uso,cena_id}')::uuid is distinct from cena or d->'uso'?'reagir'
                then raise exception 'Escolha uma ação e uma mira válida nesta cena.'; end if;
            if octet_length((d->'uso')::text)>4096 then raise exception 'Confira os dados da ação.'; end if;
            p.uso:=d->'uso';
        else raise exception 'Proposta indisponível.'; end if;
        if op='cancelar' then
            update rpg9.propostas_taticas set situacao='cancelada' where id=p.id;
            resultado:=jsonb_build_object('situacao','cancelada');
        else
            a:=p.uso#>'{acoes,0}';
            s.turno_usuario:=rpg9.vez_da_cena(s);
            if not exists(select from public.participantes where sala_id=s.id and usuario_id=p.autor)
                or (p.autor<>s.mestre_id and not rpg9.participa_cena(s.id,p.autor))
                or not exists(select from rpg9.fichas where sala_id=s.id and id=(p.uso->>'ficha_id')::uuid
                    and (tipo='npc' or formacao_confirmada) and (p.autor=s.mestre_id or dono_id=p.autor or rpg9.delegada(s.id,id,p.autor)))
                then raise exception 'Participação indisponível.'; end if;
            if p.autor<>s.mestre_id and exists(select from rpg9.testes_direcionados t join rpg9.fichas f on f.id=t.ficha_id
                where t.sala_id=s.id and t.chat_id is not distinct from rpg9.chat_atual(s.id) and t.resolvido_em is null
                and ((f.dono_id=p.autor and f.tipo='jogador') or rpg9.delegada(s.id,f.id,p.autor)) and rpg9.ficha_na_cena(s.id,f.id) and not (t.regra?'teste_dialogo'))
                then raise exception 'Resolva primeiro o teste pendente no chat.'; end if;
            select * into k from rpg9.cartas where sala_id=s.id and id=(a->>'id')::uuid and tatica is not null
                and revisao=(a->>'revisao')::int and (p.autor=s.mestre_id
                    or (estrutural='habilidade' and exists(select from rpg9.fichas f where f.id=(p.uso->>'ficha_id')::uuid
                        and rpg9.tem_modelo(f,origem_estrutural)))
                    or (basica and rpg9.pode_usar_basica(s.id,(p.uso->>'ficha_id')::uuid,id))
                    or exists(select from rpg9.vinculos b where b.ficha_id=(p.uso->>'ficha_id')::uuid and b.carta_id=(a->>'id')::uuid
                        and not b.no_monte and not b.descartada and rpg9.ficha_tem_carta(s.id,b.ficha_id,b.carta_id)));
            if not found then raise exception 'Ação indisponível. Confira a carta.'; end if;
            contra:=k.rolar_acerto and (coalesce(k.uso->'consequencia','{}')<>'{}'
                or exists(select from rpg9.regras_invocacao where carta_id=k.id and ativa));
            v:=rpg9.previa_tatica(s,p);
            select array_agg((i->>'id')::uuid),array_agg((i->>'id')::uuid) filter(where i->'dentro'='true')
                into elegiveis,sugeridos from jsonb_array_elements(v->'opcoes') i;
            if op='revisar' then return v; end if;
            if op='confirmar' then
                if d->>'revisao' is distinct from v->>'revisao' then return v||'{"rever":true}'; end if;
                ids:=array(select distinct value::uuid from jsonb_array_elements_text(d->'alvos') order by 1);
                if cardinality(ids)=0 or elegiveis is null or not ids <@ elegiveis or array_position(ids,null) is not null
                    or (k.tatica->>'forma'='ponto' and cardinality(ids)<>1)
                    then raise exception 'Selecione alvos visíveis e elegíveis.'; end if;
                p.excecao:=v->'fora'='true' or not ids <@ coalesce(sugeridos,'{}');
                if p.excecao and d->'excecao' is distinct from 'true'::jsonb then raise exception 'Autorize a exceção de alcance ou área.'; end if;
            else
                if v->'fora'='true' and not mestre then raise exception 'Mira fora do alcance.'; end if;
                ids:=coalesce(sugeridos,elegiveis);
                if ids is null then raise exception 'Sem outros pinos visíveis para esta ação.'; end if;
            end if;
            if k.uso->>'recarga'='pessoa_dia' then
                if not coalesce((a->>'pessoa_recarga')::uuid=any(elegiveis),false) or
                    (op='confirmar' and ids is distinct from array[(a->>'pessoa_recarga')::uuid]) then
                    raise exception 'Selecione somente a pessoa atendida.'; end if;
                ids:=array[(a->>'pessoa_recarga')::uuid];
            end if;
            acao:=(a-'alvo_id')||jsonb_build_object('rolar',k.rolar_acerto or k.faixas is not null)
                ||case when contra then jsonb_build_object('alvo_id',ids[1],'atributo_defesa',
                    coalesce(k.defesa_estrutural,k.uso->>'defesa_alvo',a->>'atributo_defesa','A')) else '{}' end;
            if contra and acao->>'atributo_defesa' not in ('F','A','V','I','P','D','E','C','S') then raise exception 'Defesa inválida.'; end if;
            acao:=jsonb_set(p.uso,'{acoes,0}',acao);
            if op='propor' then
                -- Desfaz até o consumo de uma exceção de condição durante a conferência.
                begin
                    p.pa:=(rpg9.usar_cartas_interno(s,acao,false,p.faces,true,p.autor,p.id,ids)->>'pa')::integer;
                    raise sqlstate 'Z0027';
                exception when sqlstate 'Z0027' then null; end;
                insert into rpg9.propostas_taticas(id,sala_id,cena_id,autor,uso,x,y,faces,pa)
                    values(p.id,s.id,cena,p.autor,p.uso,p.x,p.y,p.faces,p.pa);
                resultado:=jsonb_build_object('id',p.id,'situacao','pendente');
            else
                perform rpg9.usar_cartas_interno(s,acao,false,p.faces,false,p.autor,p.id,ids);
                update rpg9.propostas_taticas set area_confirmada=v-array['opcoes','custos'],situacao='confirmada',alvos=ids,excecao=p.excecao where id=p.id;
                resultado:=jsonb_build_object('id',p.id,'situacao','confirmada');
            end if;
        end if;
    else raise exception 'Operação tática inválida.'; end if;
    perform realtime.send('{}'::jsonb,'rpg9_alterado','mesa-'||s.id::text,true);
    return resultado;
end $function$;

CREATE OR REPLACE FUNCTION rpg9.autorizar_excecao(sala salas, dados jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    ficha rpg9.fichas;
    carta rpg9.cartas;
    operacao text := dados->>'acao';
    mesa rpg9.mesas := rpg9.mesa_da_cena(sala.id);
    bloqueios uuid[];
begin
    if sala.mestre_id is distinct from auth.uid() then raise exception 'Esta ação é reservada ao mestre.'; end if;
    if (dados->>'cena_id')::uuid is distinct from rpg9.cena_atual()
        or (dados->>'sessao_id')::uuid is distinct from mesa.sessao_ativa_id
        or (dados->>'turno')::int is distinct from mesa.turno then
        raise exception 'A cena, a sessão ou o turno mudou. Abra a ficha novamente.';
    end if;
    select * into ficha from rpg9.fichas f where f.sala_id=sala.id and f.id=(dados->>'ficha_id')::uuid
        and f.tipo<>'modelo' and rpg9.ficha_na_cena(sala.id,f.id);
    if not found then raise exception 'Escolha uma ficha desta cena.'; end if;
    if coalesce(operacao,'') not in ('usar','reagir','defender','teste','movimento','recuperacao')
        or (operacao in ('usar','reagir') and dados->>'carta_id' is null)
        or (operacao in ('movimento','recuperacao','teste') and dados->>'carta_id' is not null) then
        raise exception 'Escolha uma ação específica para autorizar.';
    end if;
    if dados->>'carta_id' is not null then
        select * into carta from rpg9.cartas c where c.sala_id=sala.id and c.id=(dados->>'carta_id')::uuid
            and ((c.estrutural='habilidade' and rpg9.tem_modelo(ficha,c.origem_estrutural))
                or (c.basica and rpg9.pode_usar_basica(sala.id,ficha.id,c.id))
                or exists(select from rpg9.vinculos v where v.ficha_id=ficha.id and v.carta_id=c.id and v.quantidade>0));
        if not found then raise exception 'Escolha uma carta ou habilidade da ficha.'; end if;
    end if;
    select array_agg(e.id) into bloqueios from rpg9.bloqueios_condicao(sala.id,ficha.id,operacao,carta,
        operacao in ('reagir','defender') and carta.uso?'aparar') e;
    if bloqueios is null then raise exception 'Esta ação não está bloqueada por condição.'; end if;
    insert into rpg9.excecoes_condicao(ficha_id,acao,carta_id,cena_id,sessao_id,cena_acoes,passo,efeitos)
        values(ficha.id,operacao,carta.id,rpg9.cena_atual(),mesa.sessao_ativa_id,mesa.cena_acoes,ficha.passo,bloqueios)
    on conflict(ficha_id,acao,carta_id) do update set cena_id=excluded.cena_id,sessao_id=excluded.sessao_id,
        cena_acoes=excluded.cena_acoes,passo=excluded.passo,efeitos=excluded.efeitos,usada=false;
end $function$;

CREATE OR REPLACE FUNCTION rpg9.salvar_comportamento(f rpg9.fichas, d jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
    regra jsonb;
    regras jsonb:=d->'regras';
begin
    if f.revisao is distinct from (d->>'revisao')::int then raise exception 'A ficha mudou. Reabra a configuração.'; end if;
    if jsonb_typeof(regras) is distinct from 'array' or jsonb_typeof(d->'ativo') is distinct from 'boolean'
        or jsonb_typeof(d->'defesa') is distinct from 'boolean' then raise exception 'Configuração de NPC inválida.'; end if;
    if jsonb_array_length(regras)>30 or (select count(distinct value->>'carta_id') from jsonb_array_elements(regras))<>jsonb_array_length(regras)
        then raise exception 'Escolha até 30 cartas distintas.'; end if;
    for regra in select value from jsonb_array_elements(regras) loop
        if not exists(select from rpg9.comportamentos_npc b where b.ficha_id=f.id
            and b.regras @> jsonb_build_array(regra))
            and not exists(select from rpg9.cartas c where c.sala_id=f.sala_id and c.id=(regra->>'carta_id')::uuid
            and (c.estrutural is null or (c.estrutural='habilidade' and rpg9.tem_modelo(f,c.origem_estrutural)))) then
            raise exception 'Escolha uma carta da mesa ou habilidade vinculada ao NPC.';
        end if;
        if regra-array['carta_id','reserva','comparacao','limiar']<>'{}' or
            (regra ?| array['reserva','comparacao','limiar'] and (
                coalesce(regra->>'reserva','') not in ('FV','FM','FE') or coalesce(regra->>'comparacao','') not in ('abaixo','acima')
                or coalesce(regra->>'limiar','') !~ '^-?[0-9]{1,5}$')) then raise exception 'Condição de reserva inválida.'; end if;
    end loop;
    insert into rpg9.comportamentos_npc values(f.id,(d->>'ativo')::boolean,(d->>'defesa')::boolean,regras)
        on conflict(ficha_id) do update set ativo=excluded.ativo,defesa=excluded.defesa,regras=excluded.regras;
    update rpg9.fichas set revisao=revisao+1 where id=f.id;
end $function$;

CREATE OR REPLACE FUNCTION rpg9.validar_fases(f rpg9.fichas, fases jsonb, anteriores jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare p jsonb; g jsonb; n int:=0; k uuid;
begin
    if jsonb_typeof(fases) is distinct from 'array' or jsonb_array_length(fases) not between 2 and 12 then
        raise exception 'Configure de 2 a 12 fases ordenadas.'; end if;
    for p in select value from jsonb_array_elements(fases) loop
        n:=n+1;
        if jsonb_typeof(p) is distinct from 'object'
            or p-array['nome','gatilhos','cartas','bonus','sugestoes','publica','visual','cor']<>'{}'
            or coalesce(length(trim(p->>'nome')),0) not between 1 and 60 or coalesce(length(p->>'visual'),0)>180
            or coalesce(p->>'cor','') not in ('neutra','ouro','vermelho','azul','roxo','verde')
            or jsonb_typeof(p->'publica') is distinct from 'boolean'
            or jsonb_typeof(p->'gatilhos') is distinct from 'array' or jsonb_array_length(p->'gatilhos')>8
            or (n=1 and p->'gatilhos'<>'[]')
            or jsonb_typeof(p->'cartas') is distinct from 'array' or jsonb_array_length(p->'cartas')>20
            or jsonb_typeof(p->'sugestoes') is distinct from 'array' or jsonb_array_length(p->'sugestoes')>30
            or jsonb_typeof(p->'bonus') is distinct from 'object' then raise exception 'Revise os campos da fase %.',n; end if;
        for g in select value from jsonb_array_elements(p->'gatilhos') loop
            if jsonb_typeof(g) is distinct from 'object' or not coalesce(
                (g->>'tipo'='reserva' and g-array['tipo','reserva','limiar']='{}'
                 and g->>'reserva' in ('FV','FM','FE') and g->>'limiar' ~ '^-?[0-9]{1,7}$')
                or (g->>'tipo'='evento' and g-array['tipo','evento']='{}' and g->>'evento' in
                  ('acao_aplicada','acao_recebida','teste_sucesso','teste_falha','acertar','errar','receber_dano','defender','avancar_turno')),false)
            then raise exception 'Gatilho inválido na fase %.',n; end if;
        end loop;
        if p->'bonus'<>'{}' then
            perform rpg9.validar_ajustes(jsonb_build_object('modificador',p->'bonus'),true);
            if p->'bonus' ?| array['FV','FM','FE'] then raise exception 'Bônus de fase deve ser de atributo.'; end if;
        end if;
        for k in select value::uuid from jsonb_array_elements_text(p->'cartas') loop
            if not exists(select from rpg9.vinculos v join rpg9.cartas c on c.id=v.carta_id
                where v.sala_id=f.sala_id and v.ficha_id=f.id and c.id=k and not c.basica and c.estrutural is null
                and c.tipo<>'Proteção' and not coalesce((c.uso->>'empunhar')::boolean,false)
                and not c.uso?'local_equipamento' and not v.empunhada
                and not exists(select from rpg9.efeitos e where e.carta_id=c.id and not e.fim_manual)
                and (not v.no_monte or k in(select rpg9.cartas_fases(anteriores)))) then
                raise exception 'Escolha cartas comuns da Mão, sem equipamento ou passivo.'; end if;
        end loop;
        if (select count(distinct value) from jsonb_array_elements_text(p->'sugestoes'))<>jsonb_array_length(p->'sugestoes')
            then raise exception 'Não repita cartas nas sugestões.'; end if;
        for k in select value::uuid from jsonb_array_elements_text(p->'sugestoes') loop
            if not exists(select from rpg9.cartas c where c.id=k and c.sala_id=f.sala_id and
                ((c.estrutural is null and (c.basica or exists(select from rpg9.vinculos v where v.ficha_id=f.id and v.carta_id=k)))
                 or (c.estrutural='habilidade' and rpg9.tem_modelo(f,c.origem_estrutural)))) then
                raise exception 'Escolha sugestões da ficha do chefe.'; end if;
            if k in(select rpg9.cartas_fases(fases)) and k not in(select rpg9.cartas_fases(fases,n)) then
                raise exception 'A carta sugerida ainda está bloqueada nesta fase.'; end if;
        end loop;
    end loop;
end $function$;

CREATE OR REPLACE FUNCTION rpg9.consultas_visuais(s uuid, mestre boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
    with elenco as materialized (
        select f,rpg9.opcoes_visuais(s,f.id) v from rpg9.fichas f
        where f.sala_id=s and f.tipo<>'modelo' and rpg9.ficha_na_cena(s,f.id)
          and (mestre or (f.dono_id is distinct from auth.uid() and rpg9.ficha_publica(s,f.id)))
    )
    select coalesce(jsonb_object_agg((f).id,case when mestre then v else
        jsonb_build_object('id',(f).id) ||
        case when (v->>'geral')::boolean then jsonb_strip_nulls(jsonb_build_object('estado',rpg9.estado_geral_visual(f)))
            else '{}' end ||
        case when (v->>'reservas')::boolean then jsonb_build_object('forcas',rpg9.reservas_visuais(f)) else '{}' end ||
        case when (v->>'atributos')::boolean then jsonb_build_object('atributos',(f).atributos,'atuais',(f).atuais) else '{}' end ||
        case when (v->>'estruturas')::boolean then jsonb_build_object('raca_id',(f).raca_id,'arquetipo_id',(f).arquetipo_id,'modelos_adquiridos',rpg9.modelos_publicos(s,(f).id))
            else '{}' end end),'{}') from elenco;
$function$;

CREATE OR REPLACE FUNCTION rpg9.estado(p_sala uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
    v_sala public.salas := rpg9.acesso(p_sala);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_mesa rpg9.mesas;
begin
    if v_sala.modo <> 'rpg9' then
        return jsonb_build_object('modo', v_sala.modo);
    end if;
    v_mesa:=rpg9.mesa_da_cena(p_sala); v_sala.turno_usuario:=rpg9.vez_da_cena(v_sala);
    return jsonb_build_object('ambiente_elemental',rpg9.ambiente_elemental(v_sala),
        'elementos_ativos',v_mestre and (select elementos_ativos from rpg9.mesas where sala_id=p_sala))
        ||rpg9.informacoes_cenas(v_sala)||jsonb_build_object('faces_dado',v_mesa.faces_dado,'minuto_narrativo',v_mesa.minuto_narrativo,'oficina',rpg9.estado_oficina(v_sala),
        'modo', 'rpg9', 'administrador', rpg9.eh_administrador(), 'mestre', v_mestre, 'eu', auth.uid(), 'turno', v_mesa.turno,
        'turnos_ativos',v_mesa.turnos_ativos,'modo_monte',v_mesa.modo_monte,
        'pinos_visiveis',case when v_mestre then coalesce((
            select jsonb_agg(p.ficha_id order by p.ficha_id) from rpg9.pinos_contexto(p_sala) p where p.sala_id=p_sala and p.visivel
        ),'[]'::jsonb) end,
        'cena_revisao', v_mesa.cena_revisao, 'cena_acoes', v_mesa.cena_acoes, 'vez', v_sala.turno_usuario, 'dado_modo', v_sala.dado_modo,
        'dado_livre', v_mestre or v_sala.dado_modo = 'livre' or (
            v_sala.dado_modo = 'individual' and exists (
                select 1 from public.participantes p
                where p.sala_id = p_sala and p.usuario_id = auth.uid() and p.dado_autorizado
            )
        ),
        'consultas',rpg9.consultas_visuais(p_sala,v_mestre),'estruturas',rpg9.estruturas_visiveis(p_sala,v_mestre), 'categorias_cartas', coalesce((
            select jsonb_agg(jsonb_build_object('id',c.id,'nome',c.nome) order by lower(c.nome),c.id)
            from rpg9.categorias_cartas c where c.sala_id=p_sala
        ), '[]'::jsonb),
        'pe_modo',v_mesa.pe_modo,'pe_minimo',v_mesa.pe_minimo,'pe_divisor',v_mesa.pe_divisor,
        'pontos_iniciais', v_mesa.pontos_iniciais, 'pa_cartas_iniciais', v_mesa.pa_cartas_iniciais,
        'max_cartas_mao',v_mesa.max_cartas_mao,'max_equipadas',v_mesa.max_equipadas,'limites_mao',v_mesa.limites_mao, 'trocas_por_turno',v_mesa.turnos_ativos and v_mesa.inicio_turnos_cartas is not null,
        'sorteio_intervalo',v_mesa.sorteio_intervalo,
        'campanha', v_sala.nome, 'sessao_ativa_id', v_mesa.sessao_ativa_id,
        'sessoes', coalesce((
            select jsonb_agg(jsonb_build_object('id', id, 'titulo', titulo) order by created_at desc, id)
            from rpg9.sessoes sess where sala_id = p_sala and not exists(select from rpg9.cenas c where c.id=sess.id)
        ), '[]'::jsonb),
        'tarefas', case when v_mestre then coalesce((
            select jsonb_agg(to_jsonb(t) - 'sala_id' order by lower(t.titulo), t.id)
            from rpg9.tarefas t where t.sala_id = p_sala
        ), '[]'::jsonb) else '[]'::jsonb end,
        'jogadores', coalesce((
            select jsonb_agg(jsonb_build_object('id', p.usuario_id, 'nome', p.nome, 'mestre', p.usuario_id = v_sala.mestre_id,'na_cena',rpg9.participa_cena(p_sala,p.usuario_id)) order by lower(p.nome))
            from public.participantes p where p.sala_id = p_sala
        ), '[]'::jsonb),
        'fichas', coalesce((
            select jsonb_agg((to_jsonb(f) - 'sala_id') || jsonb_build_object(
                'delegada',not v_mestre and f.tipo='npc','modelos_adquiridos',rpg9.modelos_adquiridos(p_sala,f.id),
                'cartas', rpg9.cartas_da_ficha(p_sala, f.id, v_mestre),
                'avatar_ficha',(select m.caminho from rpg9.midia m
                    where m.sala_id=f.sala_id and m.ficha_id=f.id and m.estado='ativa'),
                'condicao',rpg9.condicao(p_sala,f.id),'na_cena',rpg9.ficha_na_cena(p_sala,f.id),
                'reacao',case when rpg9.cena_atual() is null then f.reacao else coalesce((select reacao from rpg9.elenco where cena_id=rpg9.cena_atual() and ficha_id=f.id),false) end,
                'usos_cartas_turno',case when v_mestre then f.usos_cartas_turno else rpg9.sem_ids_ocultos(p_sala,f.id,f.usos_cartas_turno) end,
                'usos_cartas_cena',case when v_mestre then case when rpg9.cena_atual() is null then f.usos_cartas_cena else coalesce((select usos from rpg9.elenco where cena_id=rpg9.cena_atual() and ficha_id=f.id),'{}') end else rpg9.sem_ids_ocultos(p_sala,f.id,case when rpg9.cena_atual() is null then f.usos_cartas_cena else coalesce((select usos from rpg9.elenco where cena_id=rpg9.cena_atual() and ficha_id=f.id),'{}') end) end,
                'ultima_troca_cartas',case when f.ultima_troca_cartas=f.passo then v_mesa.turno end,
                'descarte',array(select v.carta_id from rpg9.vinculos v where v.ficha_id=f.id and v.descartada order by v.carta_id),
                'monte_quantidade',(select count(*) from rpg9.vinculos v where v.ficha_id=f.id and v.no_monte and not v.descartada),
                'comportamento',case when v_mestre and f.tipo='npc' then
                    (select to_jsonb(b)-'ficha_id' from rpg9.comportamentos_npc b where b.ficha_id=f.id) end,
                'espolios',case when v_mestre then (select to_jsonb(e)-array['sala_id','ficha_id']
                    from rpg9.espolios e where e.sala_id=p_sala and e.ficha_id=f.id) end,
                'estoque',coalesce((select jsonb_object_agg(v.carta_id,jsonb_build_object('excecao_equipamento',v.excecao_equipamento,'quantidade',v.quantidade,'empunhada',v.empunhada,'preparo',greatest(0,v.pronta_turno-f.passo),'estrutura',v.estrutura_atual,'desgaste',v.desgaste) ||
                    case when v.vinculo_obrigatorio<>'liberado'
                        then jsonb_build_object('vinculo_obrigatorio',v.vinculo_obrigatorio) else '{}'::jsonb end)
                    from rpg9.vinculos v
                    where v.ficha_id=f.id and (v_mestre or not rpg9.monte_oculto(p_sala,f.id,v.carta_id))),'{}'),
                'mao',coalesce((select jsonb_agg(v.carta_id order by v.carta_id)
                    from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
                    where v.sala_id=p_sala and v.ficha_id=f.id and not v.no_monte and not c.basica),'[]'::jsonb),
                'monte',coalesce((select jsonb_agg(v.carta_id order by v.carta_id)
                    from rpg9.vinculos v join rpg9.cartas c on c.sala_id=v.sala_id and c.id=v.carta_id
                    where v.sala_id=p_sala and v.ficha_id=f.id and v.no_monte and not v.descartada and not c.basica and (v_mestre or not rpg9.monte_oculto(p_sala,f.id,c.id))),'[]'::jsonb),
                'limite_mao',case when f.tipo='jogador' then rpg9.limite_mao(p_sala,f.nivel) end,
                'custo_mao',rpg9.custo_cartas(p_sala,f.id,true),
                'pa_reservado', case when f.tipo <> 'modelo' and v_mesa.turnos_ativos then rpg9.pa_de_protecao(p_sala, f.id) else 0 end,
                'acoes_basicas', coalesce((select jsonb_agg(c.id order by lower(c.nome))
                    from rpg9.cartas c where c.sala_id = p_sala and c.basica and f.tipo <> 'modelo'
                        and rpg9.pode_usar_basica(p_sala, f.id, c.id)), '[]'::jsonb),
                'cartas_disponiveis',coalesce((select jsonb_agg(c.id order by c.id)
                   from rpg9.cartas c where c.sala_id=p_sala and not c.basica
                    and (exists(select from rpg9.destinos_carta d
                        where d.sala_id=p_sala and d.ficha_id=f.id and d.carta_id=c.id)
                        or (c.inicial and f.tipo='jogador' and not f.formacao_confirmada))
                    and (v_mestre or not rpg9.monte_oculto(p_sala,f.id,c.id)) and not exists(select from rpg9.bloqueios_cartas b where b.ficha_id=f.id and b.carta_id=c.id)),'[]'::jsonb)
            ) || rpg9.estado_dos_efeitos(p_sala,f.id) order by lower(f.nome),f.id)
            from rpg9.fichas f
            where f.sala_id = p_sala and (v_mestre or f.dono_id = auth.uid() or rpg9.delegada(p_sala,f.id,auth.uid()))
              and not exists(select from rpg9.invocacoes i where i.ficha_id=f.id
                and (i.encerrada_em is not null or i.cena_id is distinct from rpg9.cena_atual()))
        ), '[]'::jsonb),
        'modelos_personagem',case when not v_mestre and not exists(
            select from rpg9.fichas where sala_id=p_sala and dono_id=auth.uid()
        ) then coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'tipo',f.tipo,'nome',f.nome,'nivel',f.nivel,
            'atributos',f.atributos,'atuais',f.atuais,'forcas',f.forcas,'anatomia',f.anatomia) order by lower(f.nome),f.id)
            from rpg9.fichas f where f.sala_id=p_sala and f.tipo='modelo' and f.modelo_tipo='jogador'),'[]') end,
        'modelo_ficha',case when not v_mestre and not exists(
            select from rpg9.fichas where sala_id=p_sala and dono_id=auth.uid()
        ) then (
            select (to_jsonb(f)-array['sala_id','notas']) || jsonb_build_object('cartas','[]'::jsonb)
            from rpg9.fichas f where f.sala_id=p_sala and f.tipo='modelo' and f.modelo_tipo='jogador' order by f.id limit 1
        ) end,
        'cartas', coalesce((
            select jsonb_agg(jsonb_build_object('id', c.id, 'codigo', c.codigo, 'nome', c.nome, 'tipo', c.tipo, 'pa', c.pa,
                'basica', c.basica, 'inicial', c.inicial, 'limite_uso', c.limite_uso,
                'invocacao',(select jsonb_build_object('especie',r.especie,'unidade',r.unidade,'quantidade',r.quantidade,'controle',r.controle)
                    from rpg9.regras_invocacao r where r.carta_id=c.id and r.ativa),
                'tatica',c.tatica,'uso',c.uso,'tem_foto',c.miniatura is not null,'texto',c.texto,'alvo',c.alvo,'duracao',c.duracao,
                'efeito_equipado',(select e.ajustes->'modificador' from rpg9.efeitos e where e.carta_id=c.id and not e.fim_manual limit 1),
                'recargas',case when c.uso?'recarga' then rpg9.recargas_visiveis(v_sala,c.id,v_mesa.minuto_narrativo) end,
                'categoria_id', coalesce(c.categoria_id, rpg9.categoria_padrao(c.tipo)),
                'max_usos_turno', c.max_usos_turno, 'max_usos_cena', c.max_usos_cena, 'faixas', c.faixas, 'atributo', c.atributo,
                'rolar_acerto', c.rolar_acerto, 'atributo_acerto', c.atributo_acerto, 'bonus_acerto', c.bonus_acerto, 'nivel_acerto', c.nivel_acerto, 'bonus_efeito', c.bonus_efeito, 'nivel_efeito', c.nivel_efeito, 'resultado_efeito', c.resultado_efeito,
                'revisao', c.revisao, 'publica', c.publica) order by lower(c.nome))
            from rpg9.cartas c
            where c.sala_id = p_sala and c.estrutural is null and (v_mestre or (not c.basica and rpg9.entregue(p_sala,c.id)) or (c.basica and exists (
            select from rpg9.fichas f where f.sala_id = p_sala and (f.dono_id = auth.uid() or rpg9.delegada(p_sala,f.id,auth.uid()))
                and rpg9.pode_usar_basica(p_sala, f.id, c.id)
        )))
        ), '[]'::jsonb),
        'efeitos',rpg9.estado_efeitos(v_sala,v_mesa.turno,v_mestre),
        'cartas_no_chat',rpg9.referencias_cartas_chat(p_sala,rpg9.chat_atual(p_sala)),
        'cartas_em_jogo',coalesce((
            select jsonb_agg(jsonb_build_object('ficha_id',f.id,'personagem',f.nome,'carta_id',c.id,
                'nome',c.nome,'revisao',c.revisao,'tipo',c.tipo,'tem_foto',c.miniatura is not null)
                order by lower(f.nome),lower(c.nome),f.id,c.id)
            from rpg9.cartas_em_jogo j
            join rpg9.fichas f on f.sala_id=j.sala_id and f.id=j.ficha_id
            join rpg9.cartas c on c.sala_id=j.sala_id and c.id=j.carta_id
            where j.sala_id=p_sala and j.cena_id is not distinct from rpg9.cena_atual()
                and (v_mestre or rpg9.ficha_publica(p_sala,j.ficha_id))
        ),'[]'::jsonb),
        'testes', coalesce((
            select jsonb_agg((to_jsonb(t) - case when v_mestre then array['sala_id']
                else array['sala_id', 'atributo_npc', 'bonus_npc'] end) || jsonb_build_object(
                'npc', case when v_mestre or rpg9.ficha_publica(p_sala,f.id) then f.nome end, 'registros',case when v_mestre then t.registros else '[]'::jsonb end,'jogadas', coalesce((
                    select jsonb_agg(to_jsonb(j) - 'teste_id' order by j.lado, j.nome)
                    from rpg9.jogadas j where j.teste_id = t.id and j.etapa = t.etapa
                      and (v_mestre or j.usuario_id = auth.uid() )
                ), '[]'::jsonb)
            ) order by (t.situacao = 'aberto') desc, t.created_at desc)
            from (
                select * from rpg9.testes
                where sala_id = p_sala and sessao_id is not distinct from rpg9.chat_atual(p_sala)
                  and (v_mestre or auth.uid() = any(jogadores) or auth.uid() = defensor_id)
                order by (situacao = 'aberto') desc, created_at desc
                limit 30
            ) t left join rpg9.fichas f on f.sala_id = p_sala and f.id = t.npc_id
        ), '[]'::jsonb)
    );
end;
$function$;

CREATE OR REPLACE FUNCTION rpg9.operar(p_sala uuid, p_acao text, p_dados jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
    v_sala public.salas := rpg9.acesso(p_sala, true);
    v_mestre boolean := v_sala.mestre_id = auth.uid();
    v_id uuid;
    v_evento jsonb;
begin
    if v_sala.modo <> 'rpg9' or jsonb_typeof(p_dados) is distinct from 'object' then
        raise exception 'Operação indisponível nesta sala.';
    end if;
    -- Turno, relógio, uso e resolução veem a mesma ordem de transações da sala.
    perform pg_advisory_xact_lock(hashtextextended(p_sala::text, 704));
    if not v_mestre and p_acao in ('visibilidade_ficha','salvar_espolios','entregar_espolios','entregar_recompensa','salvar_receita','avancar_relogio','cancelar_pendente','antecipar_pendente','autorizar_excecao','estrutura','vinculo_estrutural','carta', 'vez', 'avancar', 'efeito', 'encerrar_efeito', 'visibilidade_efeito',
        'editar_condicao','ocorrencia','reembaralhar','criar_cena','editar_cena','salvar_teste_direcionado','liberar_teste_direcionado','cancelar_teste_direcionado','reacao','resolver_acao','descanso','criar_teste', 'liberar', 'rolar_npc', 'fechar_etapa',
        'criar_sessao', 'ativar_sessao', 'preparar_tarefa', 'nova_cena_acoes', 'categoria', 'regras_dado', 'regras_formacao', 'regras_mao', 'modo_preparo', 'modo_turnos', 'liberar_saque', 'revelar_carta', 'ocultar_carta') then
        raise exception 'Esta ação é reservada ao mestre.';
    end if;
    v_sala.turno_usuario:=rpg9.vez_da_cena(v_sala);
    if (p_acao in ('iniciar_trabalho','recolher_trabalho','avancar_relogio','cancelar_pendente','antecipar_pendente','responder_ataque','escapar_condicao','ajudar_condicao') or (p_acao='usar_cartas' and p_dados?'cena_id'))
        and ((p_dados->>'cena_id')::uuid is distinct from rpg9.cena_atual()
            or (p_dados->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(p_sala)) then
        raise exception 'A cena ou a sessão mudou. Abra a ação novamente.';
    end if;
    if p_acao in ('liberar_teste_direcionado','rolar_teste_direcionado','cancelar_teste_direcionado') then
        if (p_dados->>'cena_id')::uuid is distinct from rpg9.cena_atual()
            or (p_dados->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(p_sala) then
            raise exception 'A cena ou a sessão mudou. Abra o teste novamente.';
        end if;
        if rpg9.cena_atual() is not null and not exists(
            select from rpg9.cenas where id=rpg9.cena_atual() and estado='aberta'
                and sessao_id is not distinct from rpg9.sessao_ativa(p_sala)
        ) then raise exception 'Libere e abra a cena desta sessão para usar o teste.'; end if;
        if p_acao='liberar_teste_direcionado' and rpg9.cena_atual() is null and not rpg9.participa_cena(p_sala,auth.uid()) then
            raise exception 'Abra a cena dos participantes para liberar o teste.';
        end if;
        if not v_mestre and not rpg9.participa_cena(p_sala,auth.uid()) then
            raise exception 'Você está observando esta cena.';
        end if;
    end if;
    if p_acao in ('iniciar_trabalho','recolher_trabalho','avancar_relogio','cancelar_pendente','antecipar_pendente','escapar_condicao','ajudar_condicao','autorizar_excecao','responder_ataque','usar_cartas','rolar','propor','rolar_teste','rolar_npc','avancar','vez','criar_teste','fechar_etapa','liberar','resolver_acao','reacao','liberar_saque','descanso')
        and ((not v_mestre and not rpg9.participa_cena(p_sala,auth.uid())) or (rpg9.cena_atual() is not null and not exists(
            select from rpg9.cenas where id=rpg9.cena_atual() and estado='aberta' and sessao_id is not distinct from rpg9.sessao_ativa(p_sala)))) then
        raise exception 'Você está observando esta cena. Somente os participantes da cena aberta podem agir.'; end if;
    -- A pendência bloqueia outras jogadas com dado no mesmo chat. O mestre ainda pode cancelar o teste.
    if not v_mestre and (
        p_acao in ('escapar_condicao','rolar', 'propor', 'rolar_teste')
        or (p_acao = 'usar_cartas' and jsonb_path_exists(p_dados, '$.acoes[*] ? (@.rolar == true || @.rolar == "true")'))
    ) and rpg9.pendencias_direcionadas(v_sala) @> '[{"pode_rolar":true}]'::jsonb then
        raise exception 'Realize o teste pendente no chat para liberar as outras rolagens.';
    end if;
    if p_acao='vinculo' and not v_mestre and (rpg9.cena_atual() is not null or exists(select from rpg9.cenas c where c.sala_id=p_sala and c.estado='aberta' and c.sessao_id is not distinct from rpg9.sessao_ativa(p_sala)))
        and not rpg9.participa_cena(p_sala,auth.uid()) then raise exception 'Abra sua cena para movimentar cartas.'; end if;
    if p_acao in ('criar_teste', 'rolar') and (p_dados ? 'sessao_id')
        and (p_dados->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(p_sala) then
        raise exception 'O mestre mudou a sessão. Abra o formulário novamente.';
    end if;
    if p_acao in ('usar_cartas','rolar') and exists (
        select from rpg9.fichas where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid
            and tipo='jogador' and not formacao_confirmada and (v_mestre or dono_id=auth.uid())
    ) then raise exception 'Confirme a formação antes de usar a ficha em jogadas.'; end if;
    if p_acao in ('vez','avancar','modo_preparo') and not exists(
        select from rpg9.mesa_da_cena(p_sala) m where m.turnos_ativos
    ) then raise exception 'A contagem de turnos está pausada.'; end if;
    case p_acao
        when 'salvar_dialogo','liberar_dialogo','encerrar_dialogo','escolher_dialogo','propor_dialogo','arbitrar_dialogo','devolver_dialogo'
            then v_id:=rpg9.operar_dialogo(v_sala,p_acao,p_dados);
        when 'visibilidade_ficha' then perform rpg9.mudar_visibilidade(p_sala,p_dados);
        when 'rolar_avulsa','validar_avulsa','refazer_avulsa' then v_evento:=rpg9.resistencia_avulsa(v_sala,p_acao,p_dados);
        when 'salvar_objeto','interagir_objeto','improvisar_objeto' then v_id:=rpg9.interagir_objeto(v_sala,p_acao,p_dados);
        when 'criar_cena','editar_cena' then v_id:=rpg9.gerir_cena(p_sala,p_acao,p_dados);
        when 'editar_condicao','ocorrencia' then perform rpg9.revisar_condicao(p_sala,p_acao,p_dados);
        when 'reembaralhar' then
            if not exists(select from rpg9.fichas where id=(p_dados->>'ficha_id')::uuid and sala_id=p_sala and revisao=(p_dados->>'revisao')::int) then raise exception 'A ficha mudou. Reabra o descarte.'; end if;
            update rpg9.vinculos set descartada=false where sala_id=p_sala and ficha_id=(p_dados->>'ficha_id')::uuid and descartada and quantidade>0;
            update rpg9.fichas set revisao=revisao+1 where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid;
        when 'escapar_condicao','ajudar_condicao' then
            v_evento:=rpg9.recuperar_condicao(v_sala,p_acao,p_dados);
            if v_evento is null then return '{}'::jsonb; end if;
        when 'responder_ataque' then v_evento:=rpg9.responder_ataque(v_sala,p_dados);
        when 'resolver_acao' then perform rpg9.aplicar_consequencia(p_sala,p_dados);
        when 'autorizar_excecao' then perform rpg9.autorizar_excecao(v_sala,p_dados);
        when 'descanso' then
            if not rpg9.ficha_na_cena(p_sala,(p_dados->>'ficha_id')::uuid) or not exists(select from rpg9.fichas where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid and tipo<>'modelo') or coalesce(p_dados->>'reserva','') not in ('FV','FM','FE') or coalesce((p_dados->>'pontos')::int,0) not between 1 and 9999 then raise exception 'Escolha a ficha, a reserva e os pontos do descanso.'; end if;
            perform rpg9.controlar_efeito(p_sala,'descanso',jsonb_build_object('id',p_dados->'id','titulo','Descanso','alvos',jsonb_build_array(p_dados->'ficha_id'),
                'ajustes',jsonb_build_object('imediato',jsonb_build_object(p_dados->>'reserva',(p_dados->>'pontos')::int))));
        when 'reacao' then
            if not rpg9.ficha_na_cena(p_sala,(p_dados->>'ficha_id')::uuid) then raise exception 'Escolha uma ficha da cena.'; end if;
            if rpg9.cena_atual() is null then update rpg9.fichas set reacao=(p_dados->>'permitir')::boolean where sala_id=p_sala and id=(p_dados->>'ficha_id')::uuid;
            else update rpg9.elenco set reacao=(p_dados->>'permitir')::boolean where cena_id=rpg9.cena_atual() and ficha_id=(p_dados->>'ficha_id')::uuid; end if;
        when 'modo_turnos' then if rpg9.cena_atual() is null then perform rpg9.mudar_contagem(p_sala,p_dados); else perform rpg9.turno_nomeado(p_sala,p_acao,p_dados); end if;
        when 'configurar_npc','sugerir_npc','confirmar_npc','defesa_npc' then return rpg9.comportamento_npc(v_sala,p_acao,p_dados);
        when 'salvar_espolios' then v_id:=rpg9.salvar_espolios(p_sala,p_dados);
        when 'entregar_espolios','entregar_recompensa' then v_id:=rpg9.entregar_recompensa(p_sala,p_acao,p_dados);
        when 'liberar_saque' then v_id := rpg9.liberar_saque(p_sala,p_dados);
        when 'revelar_carta','ocultar_carta' then perform rpg9.revelar_carta(p_sala,p_acao,p_dados);
        when 'regras_mao' then perform rpg9.configurar_mao(p_sala,p_dados);
        when 'modo_preparo' then if rpg9.cena_atual() is null then perform rpg9.modo_preparo(p_sala,p_dados); else perform rpg9.turno_nomeado(p_sala,p_acao,p_dados); end if;
        when 'regras_dado' then
            if jsonb_typeof(p_dados->'faces_dado') is distinct from 'number'
                or coalesce(p_dados->>'faces_dado','') !~ '^([3-9]|[1-9][0-9]{1,3})$' then
                raise exception 'Informe um número inteiro de faces entre 3 e 9.999.';
            end if;
            update rpg9.mesas set faces_dado=(p_dados->>'faces_dado')::integer where sala_id=p_sala;
        when 'regras_formacao' then perform rpg9.configurar_formacao(p_sala,p_dados);
        when 'confirmar_formacao' then perform rpg9.confirmar_formacao(v_sala,p_dados);
        when 'salvar_teste_direcionado' then v_id := rpg9.salvar_teste_direcionado(p_sala,p_dados);
        when 'liberar_teste_direcionado' then v_evento := rpg9.liberar_teste_direcionado(p_sala,p_dados);
        when 'rolar_teste_direcionado','cancelar_teste_direcionado' then v_evento := rpg9.resolver_teste_dialogo(v_sala,p_acao,p_dados);
        when 'ficha' then
            v_id := rpg9.salvar_ficha(v_sala, p_dados);
            if p_dados ? 'estruturas' then
                if not v_mestre or p_dados->>'id' is not null then raise exception 'Somente o mestre atribui modelos na criação.'; end if;
                perform rpg9.vincular_estrutura(p_sala,v_id,(p_dados->'estruturas') ||
                    jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=v_id)));
            end if;
            if p_dados->>'incluir_na_cena' is not null then
                if not v_mestre or p_dados->>'id' is not null or p_dados->>'tipo' is distinct from 'npc' then
                    raise exception 'Somente o mestre pode cadastrar e incluir um novo NPC na cena.';
                end if;
                perform rpg9.incluir_npc_na_cena(p_sala,(p_dados->>'incluir_na_cena')::uuid,v_id);
            end if;
        when 'categoria' then perform rpg9.salvar_categoria(p_sala, p_dados);
        when 'salvar_no_arvore' then v_id:=rpg9.salvar_no_arvore(v_sala,p_dados);
        when 'adquirir_no_arvore' then v_id:=rpg9.adquirir_no_arvore(v_sala,p_dados);
        when 'estrutura' then v_id := rpg9.salvar_estrutura(p_sala,p_dados);
        when 'vinculo_estrutural' then perform rpg9.vincular_estrutura(p_sala,(p_dados->>'ficha_id')::uuid,p_dados);
        when 'carta' then
            if exists(select from rpg9.cartas where sala_id=p_sala and id=(p_dados->>'id')::uuid and estrutural is not null)
                then raise exception 'Edite este modelo em Cartas estruturais.'; end if;
            v_id := rpg9.salvar_carta(p_sala,p_dados);
        when 'vinculo' then perform rpg9.vincular(v_sala, p_dados);
        when 'vez' then if rpg9.cena_atual() is null then perform rpg9.controlar_turno(p_sala,p_acao,p_dados); else perform rpg9.turno_nomeado(p_sala,p_acao,p_dados); end if;
        when 'salvar_receita' then v_id:=rpg9.salvar_receita(p_sala,p_dados);
        when 'iniciar_trabalho' then v_id:=rpg9.iniciar_trabalho(v_sala,p_dados);
        when 'recolher_trabalho' then v_id:=rpg9.recolher_trabalho(v_sala,p_dados);
        when 'avancar_relogio' then perform rpg9.avancar_relogio(p_sala,p_dados);
        when 'cancelar_pendente','antecipar_pendente' then perform rpg9.gerir_efeito_pendente(p_sala,p_acao,p_dados);
        when 'avancar' then
            if rpg9.cena_atual() is null then perform rpg9.controlar_turno(p_sala,p_acao,p_dados); else perform rpg9.turno_nomeado(p_sala,p_acao,p_dados); end if;
            update rpg9.fichas set passo=passo+1,reacao=false where sala_id=p_sala and tipo<>'modelo' and rpg9.ficha_na_cena(p_sala,id);
            update rpg9.elenco set reacao=false where cena_id=rpg9.cena_atual() and reacao;
            perform rpg9.aplicar_efeitos_do_turno(p_sala,(p_dados->>'turno')::integer+1);
            perform rpg9.ativar_efeitos_do_turno(p_sala,(p_dados->>'turno')::integer+1);
            perform rpg9.sortear_do_monte(p_sala);
            update rpg9.fichas
            set pa = pa_turno, usos_cartas_turno = '{}'::jsonb, usos_categorias_turno = '{}'::jsonb, revisao = revisao + 1
            where sala_id = p_sala and tipo <> 'modelo' and rpg9.ficha_na_cena(p_sala,id)
                and (pa <> pa_turno or usos_cartas_turno <> '{}'::jsonb or usos_categorias_turno <> '{}'::jsonb);
        when 'nova_cena_acoes' then
            if rpg9.cena_atual() is not null then raise exception 'Crie outra cena no menu Cenas.'; end if;
            update rpg9.mesas set cena_acoes = cena_acoes + 1,
                inicio_turnos_cartas=case when inicio_turnos_cartas is not null then turno end
            where sala_id = p_sala and cena_acoes = (p_dados->>'cena_acoes')::integer;
            if not found then raise exception 'O mestre já iniciou outra cena.'; end if;
            delete from rpg9.propriedades where sala_id=p_sala and cena_id is null
                and sessao_id is not distinct from rpg9.sessao_ativa(p_sala);
            delete from rpg9.visibilidade where sala_id=p_sala and cena_id is null;
            delete from rpg9.cartas_em_jogo where sala_id=p_sala and cena_id is null;
            update rpg9.fichas set usos_cartas_cena = '{}'::jsonb, revisao = revisao + 1
            where sala_id = p_sala and usos_cartas_cena <> '{}'::jsonb;
        when 'efeito', 'encerrar_efeito', 'visibilidade_efeito' then perform rpg9.controlar_efeito(p_sala, p_acao, p_dados);
        when 'criar_sessao', 'ativar_sessao' then
            v_id := rpg9.sessao_ativa(p_sala);
            if v_id is distinct from rpg9.ativar_sessao(p_sala, p_acao, p_dados) then
                delete from rpg9.visibilidade where sala_id=p_sala and cena_id is null;
            delete from rpg9.cartas_em_jogo where sala_id=p_sala and cena_id is null;
            end if;
            v_id := rpg9.sessao_ativa(p_sala);
        when 'preparar_tarefa' then v_id := rpg9.preparar_tarefa(p_sala, p_dados);
        when 'criar_teste' then v_id := rpg9.criar_teste(p_sala, p_dados);
        when 'propor' then perform rpg9.propor_jogada(p_sala, p_dados);
        when 'liberar' then perform rpg9.liberar_jogada(p_sala, p_dados);
        when 'rolar_teste', 'rolar_npc' then v_evento := rpg9.rolar_teste(v_sala, p_acao, p_dados);
        when 'fechar_etapa' then perform rpg9.fechar_etapa(p_sala, p_dados);
        when 'usar_cartas' then v_evento := rpg9.usar_cartas(v_sala, p_dados);
        when 'rolar' then return jsonb_build_object('evento', rpg9.rolar_avulso(v_sala, p_dados));
        else raise exception 'Operação RPG 9 desconhecida.';
    end case;
    perform realtime.send('{}'::jsonb, 'rpg9_alterado', 'mesa-' || p_sala::text, true);
    return jsonb_build_object('id', v_id, 'evento', v_evento);
end;
$function$;
