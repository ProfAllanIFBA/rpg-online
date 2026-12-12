-- O histórico usa resumos para participantes. Só textos já filtrados entram nele.
create function rpg9.publicar_dialogo(sala uuid, relato text)
returns jsonb language sql set search_path='' as $$
    select rpg9.resumir_evento(rpg9.publicar_dado(sala,relato),relato)
$$;
revoke all on function rpg9.publicar_dialogo(uuid,text) from public,anon,authenticated;

do $$
declare
    alvo regprocedure;
    def text;
begin
    foreach alvo in array array[
        'rpg9.operar_dialogo(public.salas,text,jsonb)'::regprocedure,
        'rpg9.finalizar_dialogo(uuid,rpg9.dialogos,rpg9.fichas,boolean,integer)'::regprocedure
    ] loop
        def:=pg_get_functiondef(alvo);
        if position('rpg9.publicar_dado(' in def)=0 then
            raise exception 'Integração do chat do diálogo inesperada: %',alvo;
        end if;
        execute replace(def,'rpg9.publicar_dado(','rpg9.publicar_dialogo(');
    end loop;
end;
$$;
