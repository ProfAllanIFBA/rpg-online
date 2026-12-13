-- O histórico de jogadores recebe a ação pública e o estado da consequência.
-- Os detalhes de reservas, proteção e efeitos permanecem na projeção autorizada.
do $chat$
declare alvo regprocedure; antes text; depois text; corpo text;
begin
    for alvo,antes,depois in values
    ('rpg9.operar_dupla(public.salas,uuid,jsonb)'::regprocedure,
        '    op text:=', '    evento_dupla jsonb; op text:='),
    ('rpg9.operar_dupla(public.salas,uuid,jsonb)'::regprocedure,
        'perform rpg9.publicar_dado(s.id,format(', 'evento_dupla:=rpg9.publicar_dado(s.id,format('),
    ('rpg9.operar_dupla(public.salas,uuid,jsonb)'::regprocedure,
        $a$                    update rpg9.duplas set situacao='executada'$a$,
        $b$                    perform rpg9.resumir_evento(evento_dupla,evento_dupla->>'conteudo');
                    update rpg9.duplas set situacao='executada'$b$),
    ('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure,
        'retardado boolean;', 'retardado boolean; evento_dupla jsonb;'),
    ('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure,
        $a$perform rpg9.publicar_dado(p_sala,format('%s · %s',a.nome,$a$,
        $b$evento_dupla:=rpg9.publicar_dado(p_sala,format('%s · %s',a.nome,$b$),
    ('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure,
        $a$    if destino='aplicar' then perform rpg9.consequencias_do_uso(a,ids,p_dados);$a$,
        $b$    if a.dados?'proposta_tatica' and exists(select from rpg9.duplas p where p.id=(a.dados->>'proposta_tatica')::uuid
            and p.sala_id=a.sala_id and p.cena_id=a.cena_id and p.situacao='executada') then
            perform rpg9.resumir_evento(evento_dupla,a.nome||case when destino='aplicar'
                then ' · Consequência confirmada' else ' · Consequência dispensada' end);
        end if;
        if destino='aplicar' then perform rpg9.consequencias_do_uso(a,ids,p_dados);$b$)
    loop
        corpo:=pg_get_functiondef(alvo);
        if strpos(corpo,antes)=0 then raise exception 'Confira o resumo de técnica em %',alvo; end if;
        execute replace(corpo,antes,depois);
    end loop;
end $chat$;
