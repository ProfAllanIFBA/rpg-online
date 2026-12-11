-- Preserva a visibilidade dos modelos e inclui os espólios no backup do mestre.
do $migration$
declare
    definicao text := pg_get_functiondef('public.mesa_exportar_campanha(uuid)'::regprocedure);
    selecao text := $trecho$or tipo='modelo');$trecho$;
    campos text := $trecho$            sistema := sistema || jsonb_build_object($trecho$;
    ficha text := $trecho$to_jsonb(f)-'sala_id' || jsonb_build_object($trecho$;
begin
    if strpos(definicao,selecao)=0 or strpos(definicao,campos)=0 or strpos(definicao,ficha)=0 then
        raise exception 'Definição inesperada: mesa_exportar_campanha';
    end if;
    definicao:=replace(definicao,selecao,$trecho$or (f.tipo='modelo' and f.modelo_tipo='jogador'));$trecho$);
    definicao:=replace(definicao,ficha,$trecho$to_jsonb(f)-'sala_id'
        - case when not mestre and f.tipo='modelo' then array['notas'] else array[]::text[] end || jsonb_build_object($trecho$);
    definicao:=replace(definicao,campos,$trecho$            sistema := sistema || jsonb_build_object(
                'espolios',coalesce((select jsonb_agg(to_jsonb(e)-'sala_id' order by e.ficha_id)
                    from rpg9.espolios e where e.sala_id=p_sala),'[]'::jsonb),$trecho$);
    execute definicao;
end
$migration$;
