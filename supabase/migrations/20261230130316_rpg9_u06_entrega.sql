-- A entrega já concluída pode ser consultada pelo titular que recebeu a carta.
-- Preservar a projeção anterior para todos os demais, inclusive itens desconhecidos.
do $u06$
declare antes text:=pg_get_functiondef('rpg9.projetar_diario(uuid,boolean,uuid)'::regprocedure);
 v text;
begin
 v:=replace(antes,$a$jsonb_build_object('nome',c.nome,'quantidade',i.item->'quantidade')$a$,
 $b$jsonb_build_object('nome',c.nome,'quantidade',i.item->'quantidade') ||
                case when not mestre and d.entregue_em is not null and exists(
                    select from rpg9.fichas f join rpg9.vinculos v on v.ficha_id=f.id and v.sala_id=f.sala_id
                    where f.sala_id=sala and f.id=d.destino_id and f.dono_id=auth.uid() and v.carta_id=c.id and v.quantidade>0
                    and not exists(select from rpg9.identificacao_itens i2 where i2.sala_id=sala and i2.carta_id=c.id)
                ) then jsonb_build_object('carta_id',c.id,'destino_id',d.destino_id) else '{}'::jsonb end$b$);
 if v=antes then raise exception 'Revisar destino'; end if;
 antes:=v;
 v:=replace(antes,$a$c.publica or auth.uid()=any(c.disponivel_para)$a$,
 $b$c.publica or auth.uid()=any(c.disponivel_para) or exists(
                    select from rpg9.fichas f join rpg9.vinculos v on v.ficha_id=f.id and v.sala_id=f.sala_id
                    where f.sala_id=sala and f.id=d.destino_id and f.dono_id=auth.uid() and v.carta_id=c.id and v.quantidade>0
                    and not exists(select from rpg9.identificacao_itens i2 where i2.sala_id=sala and i2.carta_id=c.id)
                )$b$);
 if v=antes then raise exception 'Revisar recompensas'; end if;
 execute v;
end $u06$;
