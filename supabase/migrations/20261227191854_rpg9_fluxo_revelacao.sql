-- Converter explicitamente a descoberta, inclusive quando o segredo já era conhecido.
do $ajuste$
declare
 fn text:=pg_get_functiondef('rpg9.fluxo_avancar(public.salas,rpg9.fluxo_execucoes,text,text)'::regprocedure);
 trecho text:=$alvo$rpg9.conceder_descoberta(c,k.id,case when k.publico='individual' then f.id end)$alvo$;
begin
 if strpos(fn,trecho)=0 then raise exception 'Confira o bloco de descoberta.'; end if;
 execute replace(fn,trecho,'to_jsonb('||trecho||')');
end $ajuste$;
