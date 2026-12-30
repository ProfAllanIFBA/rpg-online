-- O próprio atalho de recompensa é reservado até a resolução.
do $u06$
declare antes text:=pg_get_functiondef('rpg9.objetos_do_tabuleiro(public.salas)'::regprocedure);
 v text;
begin
 v:=replace(antes,$a$(o.visual-array['imagem','final','interno'])$a$,
 $b$(o.visual-array['imagem','final','interno'] -
                case when s.mestre_id is distinct from auth.uid() and o.visual?'atividade' and
                  ((not o.resolvido and o.visual->>'atividade'='recompensas') or not rpg9.objeto_liberado(o.cena_id,o.id,true))
                then array['atividade'] else array[]::text[] end)$b$);
 if antes=v then raise exception 'Verificar projeção de objetos'; end if;
 execute v;
end $u06$;
