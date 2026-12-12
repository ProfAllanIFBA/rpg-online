-- O chat de jogadores usa resumos autorizados para eventos do tipo dado.
-- A viagem já calcula o relato público a partir da revelação na confirmação.
do $$
declare
    definicao text:=pg_get_functiondef('rpg9.confirmar_viagem(uuid,jsonb)'::regprocedure);
    anterior constant text:='perform rpg9.publicar_dado(sala,relato);';
    resumo constant text:='perform rpg9.resumir_evento(rpg9.publicar_dado(sala,relato),relato);';
begin
    if strpos(definicao,anterior)=0 then
        raise exception 'O ponto de publicação da viagem mudou.';
    end if;
    execute replace(definicao,anterior,resumo);
end $$;
