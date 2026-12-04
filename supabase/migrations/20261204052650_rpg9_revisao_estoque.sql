do $$
declare
    fonte text:=pg_get_functiondef('rpg9.vincular(public.salas,jsonb)'::regprocedure);
    antigo text:=$expr$p_dados?'revisao' and ficha.revisao is distinct from (p_dados->>'revisao')::int$expr$;
    novo text:=$expr$p_dados?'revisao_estoque' and ficha.revisao is distinct from (p_dados->>'revisao_estoque')::int$expr$;
begin
    if length(fonte)-length(replace(fonte,antigo,''))<>2*length(antigo) then
        raise exception 'Confira as revisões dos ajustes manuais de inventário.';
    end if;
    execute replace(fonte,antigo,novo);
end $$;
