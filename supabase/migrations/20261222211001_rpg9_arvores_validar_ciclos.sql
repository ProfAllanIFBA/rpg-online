create or replace function rpg9.salvar_no_arvore(s public.salas,d jsonb) returns uuid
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
     select unnest(n.dependencias) union select unnest(z.dependencias) from alcance caminho join rpg9.arvore_nos z on z.sala_id=s.id and z.id=caminho.id
 ) select from alcance where id=n.id) then raise exception 'Dependência circular.'; end if;
 n.visivel:=coalesce((d->>'visivel')::boolean,false); n.ativa:=coalesce((d->>'ativa')::boolean,true);
 n.revisao:=coalesce(anterior.revisao+1,1);
 insert into rpg9.arvore_nos select n.* on conflict(id) do update set arvore=excluded.arvore,ramo=excluded.ramo,ordem=excluded.ordem,nivel=excluded.nivel,
   atributos=excluded.atributos,dependencias=excluded.dependencias,cartas=excluded.cartas,visivel=excluded.visivel,ativa=excluded.ativa,revisao=excluded.revisao;
 return n.id;
end $$;

