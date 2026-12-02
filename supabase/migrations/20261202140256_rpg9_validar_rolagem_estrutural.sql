-- A structural use always follows the dice and modifiers printed on the ability.
do $$
declare
    anterior text := pg_get_functiondef('rpg9.usar_cartas_interno(public.salas,jsonb,boolean)'::regprocedure);
    trecho constant text := 'if v_carta.defesa_estrutural is not null and';
begin
    if strpos(anterior,trecho)=0 then raise exception 'Versão inesperada do motor.'; end if;
    execute replace(anterior,trecho,$guard$if v_carta.estrutural='habilidade' and
            ((not v_mestre and coalesce((v_acao->>'bonus')::int,0)<>0)
             or ((v_carta.rolar_acerto or v_carta.faixas is not null) and not coalesce((v_acao->>'rolar')::boolean,false))) then
            raise exception 'Use a rolagem e os modificadores indicados na habilidade.';
        end if;
        $guard$ || trecho);
end $$;
