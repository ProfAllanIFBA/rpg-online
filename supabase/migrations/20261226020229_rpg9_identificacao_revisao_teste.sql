-- A operação original é idempotente por UUID. Vincular também o pedido ao
-- estágio exibido e à revisão da configuração para impedir que dois cliques
-- distintos em duas abas acabem rolando os dois estágios sucessivamente.
do $$
declare corpo text:=pg_get_functiondef('public.rpg9_alterar_identificacao(uuid,text,jsonb)'::regprocedure);
 trecho text:=$de$n:=atual+1;
     if n>2 then$de$;
begin
 if position(trecho in corpo)=0 then raise exception 'Versão inesperada de identificação.'; end if;
 execute replace(corpo,trecho,$para$n:=atual+1;
     if (d->>'nivel')::int is distinct from n or (d->>'revisao')::int is distinct from i.revisao then
       raise exception 'O estágio ou a configuração mudou. Atualize a identificação.';
     end if;
     if n>2 then$para$);
end $$;
