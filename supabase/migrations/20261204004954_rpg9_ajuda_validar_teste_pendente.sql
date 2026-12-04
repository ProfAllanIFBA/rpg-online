-- A verificação de testes pendentes usa o registro da sala, como o despachante RPG 9.
do $ajuda$
declare
    definicao text:=pg_get_functiondef('rpg9.recuperar_condicao(public.salas,text,jsonb)'::regprocedure);
    chamada text:='rpg9.pendencias_direcionadas(sala.id)';
begin
    if (length(definicao)-length(replace(definicao,chamada,'')))/length(chamada)<>1 then
        raise exception 'Ponto de integração inesperado ao conferir o teste pendente da ajuda.';
    end if;
    execute replace(definicao,chamada,'rpg9.pendencias_direcionadas(sala)');
end $ajuda$;
