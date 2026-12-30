-- U07 · Somente a consulta de encontros do mestre recebe coordenadas já
-- registradas no elenco. Nunca projetar uma posição estimada como definitiva.
do $u07$
declare
 antes text:=pg_get_functiondef('rpg9.operar_encontros(uuid,uuid,text,jsonb)'::regprocedure);
 chave text:=$k$'npcs',(select coalesce($k$;
 destino text:=$k$ident:=rpg9.resolver_encontro(sala,m,origem_cena,acao,pedido);$k$;
begin
 if strpos(antes,chave)=0 or strpos(antes,destino)=0 or strpos(antes,'posicoes_u07')>0 then
    raise exception 'Revisar consulta de encontros';
 end if;
 antes:=replace(antes,chave,$k$'posicoes_u07',coalesce((select jsonb_object_agg(e.ficha_id,jsonb_build_object(
                   'x',e.x,'y',e.y,'presente',e.participa,'visivel',e.visivel,'comportamento',coalesce(b.ativo,false)))
                from rpg9.elenco e join rpg9.fichas f on f.id=e.ficha_id and f.sala_id=e.sala_id and f.tipo='npc'
                left join rpg9.comportamentos_npc b on b.ficha_id=e.ficha_id
                where e.cena_id=origem_cena and e.sala_id=sala),'{}'::jsonb),
            $k$||chave);
 -- A operação já mantém o bloqueio da mesa. Uma substituição em outra
 -- janela invalida a prévia. Clientes antigos continuam compatíveis.
 execute replace(antes,destino,$k$if acao='confirmar' and pedido?'previa' and exists(
            select from rpg9.propostas_encontros q where q.sala_id=sala and q.id=ident and q.estado='pendente'
                and (q.evento is distinct from pedido->'previa' or coalesce(q.cena_id,origem_cena)
                  is distinct from (pedido->>'destino')::uuid)) then
            raise exception 'O encontro mudou. Confira a nova proposta.';
        end if;
        $k$||destino);
end $u07$;
