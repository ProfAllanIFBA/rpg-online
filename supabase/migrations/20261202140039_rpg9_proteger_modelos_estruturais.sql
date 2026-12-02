-- Structural models keep their origin even when consulted from the action history.
do $$
declare
    anterior text := pg_get_functiondef('rpg9.banco(uuid,text,jsonb)'::regprocedure);
    trecho constant text := 'elsif p_acao=''guardar'' then';
begin
    if strpos(anterior,trecho)=0 then raise exception 'Versão inesperada do banco de cartas.'; end if;
    execute replace(anterior,trecho,trecho || $guard$
        if exists(select from rpg9.cartas where sala_id=p_sala and id=(p_dados->>'id')::uuid and estrutural is not null)
            then raise exception 'Este modelo pertence ao catálogo estrutural da sala.'; end if;
$guard$);
end $$;
create index fichas_raca_estrutural on rpg9.fichas(sala_id,raca_id) where raca_id is not null;
create index fichas_arquetipo_estrutural on rpg9.fichas(sala_id,arquetipo_id) where arquetipo_id is not null;
