-- Distingue no histórico o escape da própria condição e a ajuda recebida.
do $ajuda$
declare
    definicao text:=pg_get_functiondef('rpg9.recuperar_condicao(public.salas,text,jsonb)'::regprocedure);
    texto record;
begin
    for texto in select * from (values
        ($a$case when escapando then 'Escapar' else 'Ajuda' end$a$,
         $b$case when escapando then 'Escape próprio' else 'Ajuda de aliado' end$b$),
        ($a$format('%s ajudou %s · %s',ficha.nome,alvo.nome,nome_condicao)$a$,
         $b$format('%s tentou ajudar %s · %s',ficha.nome,alvo.nome,nome_condicao)$b$),
        ($a$'Ajuda · %s ajudou %s · %s · Recuperação$a$,
         $b$'Ajuda de aliado · %s ajudou %s · %s · Recuperação$b$),
        ($a$'Ajuda · %s encerrou %s em %s.'$a$,
         $b$'Ajuda de aliado · %s encerrou %s em %s.'$b$)
    ) as trocas(antes,depois) loop
        if (length(definicao)-length(replace(definicao,texto.antes,'')))/length(texto.antes)<>1 then
            raise exception 'Texto de recuperação inesperado: %',texto.antes;
        end if;
        definicao:=replace(definicao,texto.antes,texto.depois);
    end loop;
    execute definicao;
end $ajuda$;
