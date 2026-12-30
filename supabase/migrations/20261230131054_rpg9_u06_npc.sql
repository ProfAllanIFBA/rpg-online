-- Qualificar a coluna para distingui-la da modalidade da transação.
do $u06$
declare antes text:=pg_get_functiondef('rpg9.comercio_operar(uuid,text,jsonb)'::regprocedure);
 v text;
begin
 v:=replace(antes,$a$from rpg9.fichas where sala_id=s and id=(d->>'npc_id')::uuid and tipo='npc'$a$,
 $b$from rpg9.fichas npc where npc.sala_id=s and npc.id=(d->>'npc_id')::uuid and npc.tipo='npc'$b$);
 if antes=v then raise exception 'Revisar vínculo'; end if;
 execute v;
end $u06$;
