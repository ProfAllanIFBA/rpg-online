-- O histórico do jogador exige uma projeção explícita. Nunca colocar
-- custos, modelo, identificadores ou regras privadas no resumo do grupo.
do $chat$
declare alvo regprocedure; antes text; depois text; corpo text;
begin
    for alvo,antes,depois in values
    ('rpg9.criar_invocacao(rpg9.acoes_cartas)'::regprocedure,
        $a$perform rpg9.publicar_dado(s.id,format('Invocação · %s entrou na cena · %s',nome_novo,r.especie));$a$,
        $b$perform rpg9.resumir_evento(rpg9.publicar_dado(s.id,format('Invocação · %s entrou na cena · %s',nome_novo,r.especie)),
            format('Invocação · %s entrou na cena · %s',nome_novo,r.especie));$b$),
    ('rpg9.encerrar_invocacao(uuid,text)'::regprocedure,
        $a$perform rpg9.publicar_dado(i.sala_id,'Invocação encerrada · '||coalesce(nome_publico,'Entidade')||' · '||causa);$a$,
        $b$perform rpg9.resumir_evento(rpg9.publicar_dado(i.sala_id,'Invocação encerrada · '||coalesce(nome_publico,'Entidade')||' · '||causa),
            'Invocação encerrada · '||coalesce(nome_publico,'Entidade')||' · '||causa);$b$),
    ('rpg9.publicar_cartas(uuid,uuid,jsonb,text)'::regprocedure,
        'return evento;',
        $b$if rpg9.delegada(p_sala,p_ficha,auth.uid()) then
        perform rpg9.resumir_evento(evento,'Jogada de carta',auth.uid());
    end if;
    return evento;$b$),
    ('rpg9.aplicar_consequencia(uuid,jsonb)'::regprocedure,
        $a$if a.dados?'proposta_tatica' and exists(select from rpg9.duplas$a$,
        $b$if a.consequencia?'invocacao' then
            perform rpg9.resumir_evento(evento_dupla,case when destino='aplicar'
                then 'Invocação · Consequência confirmada' else 'Invocação · Consequência dispensada' end);
        elsif a.dados?'proposta_tatica' and exists(select from rpg9.duplas$b$)
    loop
        corpo:=pg_get_functiondef(alvo);
        if strpos(corpo,antes)=0 then raise exception 'Confira o resumo em %',alvo; end if;
        execute replace(corpo,antes,depois);
    end loop;
end $chat$;
