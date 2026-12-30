-- Miniatura só para produtos projetados. A identificação continua filtrando a imagem.
do $u06$
declare antes text:=pg_get_functiondef('rpg9.comercio_consultar(uuid,uuid,boolean)'::regprocedure);
 v text;
begin
 v:=replace(antes,$a$'nivel',rpg9.nivel_carta(c.uso),'moeda',mo.nome$a$,
 $b$'nivel',rpg9.nivel_carta(c.uso),'miniatura',c.miniatura,'moeda',mo.nome$b$);
 if antes=v then raise exception 'Revisar produtos'; end if;
 execute v;
end $u06$;
