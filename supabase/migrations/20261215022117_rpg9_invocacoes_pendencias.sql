-- Mesma política nas reações avulsas e nas ações táticas.
do $integrar$
declare fonte text; nova text;
begin
    select pg_get_functiondef('rpg9.operar_tatica'::regproc) into fonte;
    nova:=replace(fonte,$a$contra:=k.rolar_acerto and coalesce(k.uso->'consequencia','{}')<>'{}';$a$,
        $b$contra:=k.rolar_acerto and (coalesce(k.uso->'consequencia','{}')<>'{}'
                or exists(select from rpg9.regras_invocacao where carta_id=k.id and ativa));$b$);
    if nova=fonte then raise exception 'Confira a defesa tática.'; end if;
    fonte:=nova;
    nova:=replace(fonte,$a$f.dono_id=p.autor and f.tipo='jogador'$a$,
        $b$((f.dono_id=p.autor and f.tipo='jogador') or rpg9.delegada(s.id,f.id,p.autor))$b$);
    if nova=fonte then raise exception 'Confira a pendência tática.'; end if;
    execute nova;
    select pg_get_functiondef('rpg9.resistencia_avulsa'::regproc) into fonte;
    nova:=replace(fonte,$a$(f.tipo='npc' and not mestre)$a$,
        $b$(f.tipo='npc' and not mestre and not rpg9.delegada(s.id,f.id,auth.uid()))$b$);
    if nova=fonte then raise exception 'Confira o controle da resistência.'; end if;
    execute nova;
    select pg_get_functiondef('rpg9.recargas_visiveis'::regproc) into fonte;
    nova:=replace(fonte,'or alvo.dono_id=auth.uid()','or alvo.dono_id=auth.uid() or rpg9.delegada(s.id,alvo.id,auth.uid())');
    if nova=fonte then raise exception 'Confira a visibilidade das recargas.'; end if;
    execute nova;
    select pg_get_functiondef('rpg9.encerrar_invocacao'::regproc) into fonte;
    nova:=replace(fonte,'update rpg9.acoes_cartas set',$b$update rpg9.propostas_taticas set situacao='cancelada' where cena_id=i.cena_id and situacao='pendente'
        and (uso->>'ficha_id'=f::text or f=any(alvos) or uso#>>'{acoes,0,pessoa_recarga}'=f::text);
    update rpg9.duplas set situacao='cancelada' where cena_id=i.cena_id and situacao='pendente'
        and (f=any(fichas) or mira=f or f=any(escolhidos));
    update rpg9.acoes_cartas set$b$);
    if nova=fonte then raise exception 'Confira o encerramento.'; end if;
    execute nova;
end $integrar$;
