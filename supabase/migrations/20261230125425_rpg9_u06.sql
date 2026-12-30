-- U06. Metadados de navegação, sem alterar preço, posse ou regra de interação.
create table rpg9.atalhos_mercador (
 sala_id uuid not null, mercador_id uuid not null, npc_id uuid not null,
 primary key(sala_id,mercador_id),
 foreign key(sala_id,mercador_id) references rpg9.comercio_mercadores(sala_id,id) on delete cascade,
 foreign key(sala_id,npc_id) references rpg9.fichas(sala_id,id) on delete cascade
);
alter table rpg9.atalhos_mercador enable row level security;
revoke all on rpg9.atalhos_mercador from public,anon,authenticated;
create index atalhos_por_npc on rpg9.atalhos_mercador(sala_id,npc_id);

-- Estender as funções instaladas somente se os pontos de integração ainda coincidirem.
do $u06$
declare v text; antes text;
begin
 antes:=pg_get_functiondef('rpg9.visual_valido(jsonb)'::regprocedure);
 v:=replace(antes,$a$and rpg9.zona_valida((v-array['modo'$a$,
 $b$and (not v?'atividade' or v->>'atividade' in ('oficina','acampamento','viagens','diario','mundo','comercio','recompensas'))
    and rpg9.zona_valida((v-array['atividade','modo'$b$);
 if antes=v then raise exception 'Revisar visual'; end if;
 execute v;
 antes:=pg_get_functiondef('rpg9.comercio_operar(uuid,text,jsonb)'::regprocedure);
 v:=replace(antes,$a$elsif acao='produto' then$a$,$b$
   if d?'npc_id' then
     delete from rpg9.atalhos_mercador where sala_id=s and mercador_id=idp;
     if d->>'npc_id' is not null then
       if not exists(select from rpg9.fichas where sala_id=s and id=(d->>'npc_id')::uuid and tipo='npc')
         then raise exception 'Escolha um NPC da mesa.'; end if;
       insert into rpg9.atalhos_mercador values(s,idp,(d->>'npc_id')::uuid);
     end if;
   end if;
 elsif acao='produto' then$b$);
 if antes=v or position('if d?''npc_id''' in v)<position('Mercador alterado' in v) then raise exception 'Revisar mercador'; end if;
 execute v;
 antes:=pg_get_functiondef('rpg9.comercio_consultar(uuid,uuid,boolean)'::regprocedure);
 v:=replace(antes,$a$(to_jsonb(m)-'sala_id')||jsonb_build_object('produtos'$a$,
 $b$(to_jsonb(m)-'sala_id')||case when mestre then jsonb_build_object('npc_id',
      (select a.npc_id from rpg9.atalhos_mercador a where a.sala_id=s and a.mercador_id=m.id))
      else '{}'::jsonb end||jsonb_build_object('produtos'$b$);
 if antes=v then raise exception 'Revisar catálogo'; end if;
 execute v;
 antes:=pg_get_functiondef('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure);
 v:=replace(antes,$a$when 'rpg9_alterar_cena' then resultado$a$,$b$
          -- Interseção com as projeções já autorizadas. Não inferir vínculos por nome.
          resultado:=resultado||jsonb_build_object('atividades',coalesce((
            select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('npc',p->'id',
              'dialogos',(select jsonb_agg(d.id) from rpg9.dialogos d
                join jsonb_array_elements(resultado->'dialogos') j on d.id=(j->>'id')::uuid
                where d.cena_id=p_cena and d.npc_id=(p->>'id')::uuid and d.estado not in ('arquivado','rascunho')),
              'mercadores',(select jsonb_agg(jsonb_build_object('id',m.id,'nome',m.nome) order by m.nome)
                from rpg9.atalhos_mercador a join rpg9.comercio_mercadores m on m.sala_id=a.sala_id and m.id=a.mercador_id
                where a.sala_id=p_sala and m.visivel and a.npc_id=(p->>'id')::uuid)
            ))) from jsonb_array_elements(resultado->'pinos') p where p->>'tipo'='npc'
          ),'[]'::jsonb));
      when 'rpg9_alterar_cena' then resultado$b$);
 if antes=v then raise exception 'Revisar projeção da Cena'; end if;
 execute v;
end;
$u06$;
