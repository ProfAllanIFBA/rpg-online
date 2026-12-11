-- As duas famílias de cartas compartilham a mesma projeção de recarga.
create function rpg9.recargas_visiveis(s public.salas, carta uuid, minuto bigint)
returns jsonb language sql stable set search_path='' as $$
    select jsonb_object_agg(r.ficha_id,r.libera_minuto-minuto)
    from rpg9.recargas_narrativas r join rpg9.fichas alvo on alvo.id=r.ficha_id
    where r.sala_id=s.id and r.carta_id=carta and rpg9.ficha_na_cena(s.id,alvo.id)
      and (s.mestre_id=auth.uid() or alvo.dono_id=auth.uid() or (r.tipo='pessoa_dia' and rpg9.alvo_de_ataque(s,alvo.id)))
$$;
revoke all on function rpg9.recargas_visiveis(public.salas,uuid,bigint) from public,anon,authenticated;

do $$
declare mudanca record; def text;
begin
    for mudanca in select * from (values
        ('rpg9.estado(uuid)'::regprocedure,$a$(select jsonb_object_agg(r.ficha_id,r.libera_minuto-v_mesa.minuto_narrativo)
                    from rpg9.recargas_narrativas r join rpg9.fichas alvo on alvo.id=r.ficha_id
                    where r.sala_id=p_sala and r.carta_id=c.id and rpg9.ficha_na_cena(p_sala,alvo.id)
                    and (v_mestre or alvo.dono_id=auth.uid() or (r.tipo='pessoa_dia' and rpg9.alvo_de_ataque(v_sala,alvo.id))))$a$,
            $b$case when c.uso?'recarga' then rpg9.recargas_visiveis(v_sala,c.id,v_mesa.minuto_narrativo) end$b$),
        ('rpg9.estruturas_visiveis(uuid,boolean)'::regprocedure,$a$to_jsonb(h)-array['imagem','miniatura','sala_id','disponivel_para']$a$,
            $b$(to_jsonb(h)-array['imagem','miniatura','sala_id','disponivel_para']) || case when h.uso?'recarga'
                then jsonb_build_object('recargas',rpg9.recargas_visiveis((select s from public.salas s where s.id=sala),h.id,rpg9.minuto_da_mesa(sala)))
                else '{}'::jsonb end$b$),
        ('rpg9.resistencia_avulsa(public.salas,text,jsonb)'::regprocedure,$a$'resistencia_avulsa',true$a$,$b$'resistencia_avulsa',true,'defesa_avulsa',defesa$b$),
        ('rpg9.resistencia_avulsa(public.salas,text,jsonb)'::regprocedure,$a$case when tentativa->>'atributo_aparo'=atributo$a$,
            $b$case when defesa and tentativa->>'atributo_aparo'=atributo$b$),
        ('rpg9.usar_cartas_interno(public.salas,jsonb,boolean,integer,boolean)'::regprocedure,$a$v_aparar:=v_reacao and v_carta.uso?'aparar';$a$,
            $b$v_aparar:=v_reacao and v_carta.uso?'aparar' and (not avulsa or p_dados->'defesa_avulsa'='true'::jsonb);$b$)
    ) m(proc,antes,depois) loop
        def:=pg_get_functiondef(mudanca.proc);
        if length(def)-length(replace(def,mudanca.antes,''))<>length(mudanca.antes) then raise exception 'Integração inesperada em %',mudanca.proc; end if;
        execute replace(def,mudanca.antes,mudanca.depois);
    end loop;
end $$;
