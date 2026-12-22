-- Exercita a configuração depois da demonstração persistente; reversível.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare s public.salas; c rpg9.cenas; f rpg9.fichas; j rpg9.fichas;
    h rpg9.chefes; p jsonb; d jsonb; v jsonb; rev int; n int; e uuid;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
    select * into strict f from rpg9.fichas where sala_id=s.id and nome='Guardião de Bronze · Etapa 31';
    select * into strict j from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
    select * into strict h from rpg9.chefes where ficha_id=f.id;
    d:=jsonb_build_object('ficha_id',f.id,'sessao_id',c.sessao_id,'cena_id',c.id);
    -- Sem depender do estado da demonstração, corrige para 1.
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
    if h.atual<>1 then perform public.rpg9_na_cena(s.id,c.id,'rpg9_chefe',d||jsonb_build_object('op','corrigir','revisao',h.revisao,'fase',1)); end if;
    reset role;
    select * into h from rpg9.chefes where ficha_id=f.id;
    if h.automatica then
        set local role authenticated;
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_chefe',d||jsonb_build_object('op','automacao','revisao',h.revisao,'automatica',false));
        reset role;
    end if;
    select * into h from rpg9.chefes where ficha_id=f.id;
    p:=jsonb_set(h.fases,'{1,gatilhos}','[{"tipo":"reserva","reserva":"FM","limiar":2}]');
    p:=jsonb_set(p,'{1,publica}','false');
    p:=jsonb_set(p,'{2,gatilhos}','[{"tipo":"reserva","reserva":"FE","limiar":1}]');
    set local role authenticated;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_chefe',d||jsonb_build_object('op','salvar','revisao',h.revisao,'fases',p));
    -- Revisão anterior não pode executar a mesma alteração outra vez.
    begin perform public.rpg9_na_cena(s.id,c.id,'rpg9_chefe',d||jsonb_build_object('op','mudar','revisao',h.revisao,'fase',2));
       raise assert_failure; exception when raise_exception then assert sqlerrm like 'As fases mudaram%',sqlerrm; end;
    reset role;
    -- A queda durante o modo manual não avança.
    set local role authenticated;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','efeito','p_dados',
        jsonb_build_object('id',gen_random_uuid(),'titulo','Ensaio FM desligado','publico',false,'alvos',jsonb_build_array(f.id),'ajustes','{"imediato":{"FM":-2}}'::jsonb)));
    reset role;
    assert (select atual=1 and not automatica from rpg9.chefes where ficha_id=f.id);
    -- Recuperar a reserva, habilitar, cruzar novamente.
    set local role authenticated;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','descanso','p_dados',
        d||jsonb_build_object('id',gen_random_uuid(),'reserva','FM','pontos',4)));
    reset role;
    select revisao into rev from rpg9.chefes where ficha_id=f.id;
    set local role authenticated;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_chefe',d||jsonb_build_object('op','automacao','revisao',rev,'automatica',true));
    reset role;
    select count(*) into n from public.eventos a join rpg9.resumos_chat r on r.evento_id=a.id where a.sessao_rpg9_id=c.id and r.resumo like f.nome||' · %';
    set local role authenticated;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','efeito','p_dados',
        jsonb_build_object('id',gen_random_uuid(),'titulo','Ensaio FM','publico',false,'alvos',jsonb_build_array(f.id),'ajustes','{"imediato":{"FM":-2}}'::jsonb)));
    reset role;
    assert (select atual=2 from rpg9.chefes where ficha_id=f.id);
    assert (select count(*)=n from public.eventos a join rpg9.resumos_chat r on r.evento_id=a.id where a.sessao_rpg9_id=c.id and r.resumo like f.nome||' · %');
    perform set_config('request.jwt.claim.sub',j.dono_id::text,true); set local role authenticated;
    v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}'); assert v->'chefes'='[]';
    -- Outra cena ou sessão não dá controle sobre o chefe.
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    begin perform public.rpg9_na_cena(s.id,c.id,'rpg9_chefe',d||jsonb_build_object('op','mudar','sessao_id',gen_random_uuid(),'revisao',rev,'fase',3));
       raise assert_failure; exception when raise_exception then assert sqlerrm like 'Somente o mestre%',sqlerrm; end;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','efeito','p_dados',
        jsonb_build_object('id',gen_random_uuid(),'titulo','Ensaio FE','publico',false,'alvos',jsonb_build_array(f.id),'ajustes','{"imediato":{"FE":-3}}'::jsonb)));
    reset role;
    assert (select atual=3 from rpg9.chefes where ficha_id=f.id);
end $teste$;
rollback;
