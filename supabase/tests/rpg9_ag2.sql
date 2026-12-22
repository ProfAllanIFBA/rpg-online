-- Dado avulso, compatibilidade com clientes antigos e revisão da cena.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare
    s public.salas; c rpg9.cenas; f rpg9.fichas; d jsonb; v jsonb;
    anterior int; novo int; quantidade int; revisao int;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    perform pg_advisory_xact_lock(hashtextextended(s.id::text,704));
    select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
    select cn.* into strict c from rpg9.cenas cn join rpg9.elenco e on e.cena_id=cn.id
        where cn.sala_id=s.id and cn.estado='aberta' and e.ficha_id=f.id and e.participa;
    update public.salas set dado_modo='livre' where id=s.id;
    update rpg9.cenas set vez=null where id=c.id;
    d:=jsonb_build_object('ficha_id',f.id,'cena_id',c.id,'sessao_id',c.sessao_id,'bonus',0);
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    set local role authenticated;
    v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
    anterior:=(v->>'faces_dado')::int;
    revisao:=(v->>'cena_revisao')::int;
    assert revisao=(public.rpg9_na_cena(s.id,c.id,'rpg9_cena','{}')->>'revisao')::int;
    novo:=case when anterior=7 then 20 else 7 end;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform public.rpg9_operar(s.id,'regras_dado',jsonb_build_object('faces_dado',novo));
    reset role;
    select count(*) into quantidade from public.eventos where sala=s.id::text;
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    set local role authenticated;
    begin
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','rolar',
            'p_dados',d||jsonb_build_object('faces_esperadas',anterior)));
        raise assert_failure;
    exception when sqlstate 'P9001' then null; end;
    reset role;
    assert (select count(*)=quantidade from public.eventos where sala=s.id::text);
    set local role authenticated;
    for i in 1..2 loop
        v:=public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','rolar',
            'p_dados',case when i=1 then d||jsonb_build_object('faces_esperadas',novo) else d end));
        assert coalesce(v#>>'{evento,conteudo}','') like '%1d'||novo||' → %';
    end loop;
    reset role;
end $teste$;
rollback;
