-- Só para pontos da Etapa 24. A consulta da Etapa 15 libera o relato ao
-- mestre e ao próprio autor quando este também é dono da ficha.
do $migration$
declare
    corpo text:=pg_get_functiondef('rpg9.finalizar_objeto(rpg9.objetos_cena,rpg9.fichas,jsonb,boolean)'::regprocedure);
    antes constant text:='perform rpg9.publicar_dado(o.sala_id,relato);';
    depois constant text:=$novo$if exists(select from rpg9.inspecoes where objeto_id=o.id and cena_id=o.cena_id) then
        perform rpg9.resumir_evento(rpg9.publicar_dado(o.sala_id,relato),
            case when passou then 'Exploração · Interação bem-sucedida' else 'Exploração · Falha na interação' end,
            f.dono_id);
    else
        perform rpg9.publicar_dado(o.sala_id,relato);
    end if;$novo$;
begin
    if length(corpo)-length(replace(corpo,antes,''))<>length(antes) or strpos(corpo,'rpg9.inspecoes')>0 then
        raise exception 'A resolução de objetos mudou. Revise a integração com o chat.';
    end if;
    execute replace(corpo,antes,depois);
end $migration$;
