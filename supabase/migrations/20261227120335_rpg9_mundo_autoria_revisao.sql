-- Congelar o nome do responsável e da fonte. Somente o registro interno precisa do UUID da conta.
alter table rpg9.mundo_historico add column responsavel text, add column fonte_nome text;
create index mundo_ultimo on rpg9.mundo_historico(sala_id,decisao,em desc,id desc);

create function rpg9.mundo_autoria() returns trigger language plpgsql set search_path='' as $$
begin
 select p.nome into new.responsavel from public.participantes p where p.sala_id=new.sala_id and p.usuario_id=new.autor;
 if new.origem<>'manual' then new.fonte_nome:=rpg9.mundo_fontes(new.sala_id)->>new.origem; end if;
 return new;
end $$;
revoke all on function rpg9.mundo_autoria() from public,anon,authenticated;
create trigger mundo_autoria before insert on rpg9.mundo_historico for each row execute function rpg9.mundo_autoria();

do $revisao$
declare def text;
begin
 def:=pg_get_functiondef('rpg9.mundo_consultar(uuid)'::regprocedure);
 execute replace(def,'array[''sala_id'',''pedido'']','array[''sala_id'',''pedido'',''autor'']');
 def:=pg_get_functiondef('rpg9.mundo_operar(uuid,text,jsonb)'::regprocedure);
 execute replace(def,'efeitos:=rpg9.mundo_efeitos(s,ev,p->''efeitos'');',$trecho$
  alvos:=rpg9.mundo_alvos(s);
  if exists(select from jsonb_array_elements(p->'efeitos') x where x?'esperado'
    and (alvos->(x->>'alvo')->>'valor') is distinct from (x->>'esperado')) then
   raise exception 'Estado alterado. Confira os valores e refaça a intervenção.';
  end if;
  efeitos:=rpg9.mundo_efeitos(s,ev,p->'efeitos');$trecho$);
end $revisao$;
