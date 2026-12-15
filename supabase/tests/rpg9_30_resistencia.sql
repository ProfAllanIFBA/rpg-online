-- A defesa e a resistência conservam o dado original e condicionam a criação.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare s public.salas; c rpg9.cenas; f rpg9.fichas; m rpg9.fichas; k rpg9.cartas; l rpg9.cartas; a rpg9.acoes_cartas; i rpg9.invocacoes; j rpg9.invocacoes; x rpg9.fichas; outro rpg9.fichas; d jsonb; v jsonb; z jsonb; b int; t bigint; aux uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict outro from rpg9.fichas where sala_id=s.id and nome='Allan1';
 select * into strict m from rpg9.fichas where sala_id=s.id and nome='Espírito do lume';
 select * into strict k from rpg9.cartas where sala_id=s.id and nome='Chamar o lume · Etapa 30';
 select * into strict l from rpg9.cartas where sala_id=s.id and nome='Clarão do lume · Etapa 30';
 d:=jsonb_build_object('sessao_id',c.sessao_id,'cena_id',c.id,'turno',c.turno);

 select * into strict x from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 23';
 update rpg9.fichas set pa=8,usos_cartas_turno='{}',usos_categorias_turno='{}' where id=f.id;
 update rpg9.cenas set vez=null,turnos_ativos=true where id=c.id;
 update rpg9.elenco set visivel=true where cena_id=c.id and ficha_id in (f.id,x.id);
 update rpg9.regras_invocacao set unidade='turnos',quantidade=1,controle='mestre',ativa=true where carta_id=k.id;
 for b in 1..3 loop
    update rpg9.mesas set faces_dado=7 where sala_id=s.id;
    update rpg9.cartas set rolar_acerto=true,atributo_acerto='A',bonus_acerto=case when b=1 then -80 else 0 end,
        uso=rpg9.validar_uso(jsonb_build_object('consequencia',jsonb_build_object('resistencia',
          jsonb_build_object('atributo','A','bonus',case when b=2 then 80 else 0 end,'nd',case when b=2 then 1 else 99 end))))
        where id=k.id returning * into k;
    select * into f from rpg9.fichas where id=f.id;
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true); set local role authenticated;

    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas','p_dados',d||jsonb_build_object('ficha_id',f.id,'revisao',f.revisao,'acoes',jsonb_build_array(jsonb_build_object('id',k.id,'revisao',k.revisao,'rolar',true,'alvo_id',x.id,'atributo_defesa','A')))));

    reset role;
    select * into strict a from rpg9.acoes_cartas where cena_id=c.id and carta_id=k.id and situacao='pendente';

    assert rpg9.faces_da_acao(a)=7;
    update rpg9.mesas set faces_dado=20 where sala_id=s.id;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;

    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','responder_ataque',
        'p_dados',d||jsonb_build_object('id',a.id,'resposta',case when b=1 then 'rolar' else 'assumir' end)));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao','p_dados',jsonb_build_object('id',a.id,'decisao','aplicar','alvos',jsonb_build_array(x.id))));

    reset role;
    assert (select ficha_id is null from rpg9.invocacoes where acao_id=a.id);
    if b=1 then
        assert (select situacao='dispensada' and defesa->>'faces_dado'='7' from rpg9.acoes_cartas where id=a.id);
    else
        select id into strict aux from rpg9.testes_direcionados where lote=a.id and faces_dado=7;
        perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;

        perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','rolar_teste_direcionado',
            'p_dados',d||jsonb_build_object('id',aux)));
        reset role;
        assert (select (ficha_id is not null)=(b=3) and controlador=s.mestre_id from rpg9.invocacoes where acao_id=a.id);
    end if;
 end loop;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;

 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','avancar','p_dados',d));

 reset role;
 assert (select motivo='Duração esgotada' from rpg9.invocacoes where acao_id=a.id);
end $teste$;
rollback;
