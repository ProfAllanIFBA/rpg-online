-- Executar com rollback. Para instalar o piloto uma vez, usar COMMIT e
-- SET LOCAL rpg9.piloto12='sim' após BEGIN. A conta convidada é a existente.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.jogar12(s uuid,c uuid,a text,d jsonb) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;
create function pg_temp.recusa12(s uuid,c uuid,a text,d jsonb,motivo text) returns void language plpgsql as $$
begin
    begin perform pg_temp.jogar12(s,c,a,d);
    exception when raise_exception then
        if position(lower(motivo) in lower(sqlerrm))=0 then raise; end if;
        return;
    end;
    raise exception 'Operação aceita inesperadamente: %',a;
end $$;

do $teste$
declare
    s public.salas; convidado rpg9.fichas; h rpg9.cartas; instrumento uuid; arma uuid;
    npc uuid; rival uuid; cena uuid; elenco jsonb; local_cena jsonb; acao uuid; t uuid;
    proposta jsonb; primeira jsonb; segunda jsonb; repeticao jsonb; estado jsonb;
    efeito uuid:=gen_random_uuid(); ajuda jsonb; saldo int; turno int; antes int; faces int;
    ficha jsonb:='{"tipo":"npc","nivel":1,"pa_turno":8,"atributos":{"F":2,"A":2,"V":2,"I":2,"P":2,"D":2,"E":2,"C":2,"S":2}}';
    nome_cena text:='Etapa 12 · Pátio de treino';
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    perform pg_advisory_xact_lock(hashtextextended(s.id::text,704));
    select * into strict convidado from rpg9.fichas where sala_id=s.id and nome='Allan1' and tipo='jogador';
    if exists(select from rpg9.cenas c where c.sala_id=s.id and c.nome=nome_cena and c.estado='aberta') then
        if current_setting('rpg9.piloto12',true)='sim' then raise exception 'Piloto já instalado.'; end if;
        update rpg9.cenas set estado='encerrada' where sala_id=s.id and nome=nome_cena;
    end if;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    select * into strict h from rpg9.cartas where sala_id=s.id and codigo='rpg9-lab04-postura';
    npc:=(public.rpg9_operar(s.id,'ficha',ficha||'{"nome":"Personagem Etapa 12"}')->>'id')::uuid;
    rival:=(public.rpg9_operar(s.id,'ficha',ficha||'{"nome":"Guardião do pátio · Etapa 12","afinidades":{"fogo":{"resistencia":2}}}')->>'id')::uuid;
    perform public.rpg9_operar(s.id,'vinculo_estrutural',jsonb_build_object('ficha_id',npc,'raca_id',null,'arquetipo_id',h.origem_estrutural,'revisao',(select revisao from rpg9.fichas where id=npc)));
    instrumento:=(public.rpg9_operar(s.id,'carta',jsonb_build_object('nome','Amuleto do pátio','tipo','Item','pa',1,'texto','Usar o amuleto para resistir custa 1 PA.',
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',rival,'estado','disponivel'))))->>'id')::uuid;
    arma:=(public.rpg9_operar(s.id,'carta',jsonb_build_object('nome','Toque do torpor · Etapa 12','tipo','Técnica','pa',1,
        'texto','Se o toque acertar, testar V contra ND 12. Falha causa torpor.','rolar_acerto',true,'atributo_acerto','F',
        'uso','{"consequencia":{"independentes":[{"alvo":"atingidos","resistencia":{"atributo":"V","nd":12,"etiquetas":["fogo"]},"falha":{"titulo":"Torpor do pátio","duracao":2,"ajustes":{"modificador":{"A":-1}},"publico":true}}]}}'::jsonb,
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',npc,'estado','disponivel'))))->>'id')::uuid;
    perform public.rpg9_operar(s.id,'vinculo',jsonb_build_object('ficha_id',npc,'carta_id',arma,'movimento','preparar'));
    perform public.rpg9_operar(s.id,'vinculo',jsonb_build_object('ficha_id',rival,'carta_id',instrumento,'movimento','preparar'));
    elenco:=jsonb_build_array(npc,rival,convidado.id);
    cena:=(public.rpg9_operar(s.id,'criar_cena',jsonb_build_object('nome',nome_cena,'estado','aberta','fichas',elenco))->>'id')::uuid;
    perform public.rpg9_na_cena(s.id,cena,'rpg9_alterar_cena',jsonb_build_object('p_acao','pinos','p_dados',jsonb_build_object('fichas',elenco)));
    perform public.rpg9_na_cena(s.id,cena,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover','p_dados',jsonb_build_object('id',rival,'x',7300,'y',3200)));
    perform public.rpg9_na_cena(s.id,cena,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover','p_dados',jsonb_build_object('id',npc,'x',1900,'y',5000)));
    local_cena:=jsonb_build_object('cena_id',cena,'sessao_id',rpg9.sessao_ativa(s.id));
    estado:=public.rpg9_na_cena(s.id,cena,'estado_da_mesa','{}');
    turno:=(estado->>'turno')::int;
    assert (select count(*)=3 from jsonb_array_elements(estado->'fichas') x where x->>'tipo'<>'modelo' and (x->>'na_cena')::boolean);
    faces:=rpg9.dado_faces(s.id);
    perform public.rpg9_operar(s.id,'regras_dado','{"faces_dado":7}');
    perform pg_temp.jogar12(s.id,cena,'usar_cartas',local_cena||jsonb_build_object('ficha_id',npc,'turno',turno,'revisao',(select revisao from rpg9.fichas where id=npc),
        'acoes',jsonb_build_array(jsonb_build_object('id',h.id,'revisao',h.revisao,'rolar',false))));
    perform pg_temp.jogar12(s.id,cena,'usar_cartas',local_cena||jsonb_build_object('ficha_id',npc,'turno',turno,'revisao',(select revisao from rpg9.fichas where id=npc),
        'acoes',jsonb_build_array(jsonb_build_object('id',arma,'revisao',(select revisao from rpg9.cartas where id=arma),'rolar',true,'alvo_id',rival,'atributo_defesa','A'))));
    select id into strict acao from rpg9.acoes_cartas where ficha_id=npc and carta_id=arma;
    select pa into saldo from rpg9.fichas where id=rival;
    proposta:=local_cena||jsonb_build_object('id',acao,'origem','defesa','atributo','A','carta_id',instrumento);
    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    set local role authenticated;
    perform pg_temp.recusa12(s.id,cena,'rolar_avulsa',proposta,'controla');
    reset role;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.jogar12(s.id,cena,'rolar_avulsa',proposta);
    select avulsa into primeira from rpg9.acoes_cartas where id=acao;
    assert (primeira->>'faces_dado')::int=7;
    perform public.rpg9_operar(s.id,'regras_dado',jsonb_build_object('faces_dado',faces));
    perform pg_temp.recusa12(s.id,cena,'rolar_avulsa',proposta,'mudou');
    perform pg_temp.recusa12(s.id,cena,'responder_ataque',proposta||'{"resposta":"rolar"}','aguarda');
    perform pg_temp.recusa12(s.id,null,'validar_avulsa',proposta,'cena');
    perform pg_temp.recusa12(s.id,null,'validar_avulsa',proposta||jsonb_build_object('cena_id',null),'outra cena');
    proposta:=proposta||jsonb_build_object('versao',primeira->>'versao');
    perform pg_temp.jogar12(s.id,cena,'refazer_avulsa',proposta||'{"atributo":"V"}');
    perform pg_temp.recusa12(s.id,cena,'validar_avulsa',proposta,'mudou');
    select avulsa into repeticao from rpg9.acoes_cartas where id=acao;
    perform pg_temp.jogar12(s.id,cena,'rolar_avulsa',proposta||jsonb_build_object('versao',repeticao->'versao'));
    select avulsa into segunda from rpg9.acoes_cartas where id=acao;
    assert segunda->>'atributo'='V' and (segunda->>'faces_dado')::int=7 and segunda->'versao'<>primeira->'versao';
    assert (select pa=saldo-1 from rpg9.fichas where id=rival);
    assert (select count(*)=1 from rpg9.acoes_cartas where ficha_id=rival and carta_id=instrumento);
    perform pg_temp.jogar12(s.id,cena,'validar_avulsa',proposta||jsonb_build_object('versao',segunda->'versao','ajuste',-30));
    assert (select defesa->'dado'=segunda->'dado' and (defesa->>'total')::int=(segunda->>'total')::int-30 and situacao='pendente' from rpg9.acoes_cartas where id=acao);
    perform pg_temp.jogar12(s.id,cena,'resolver_acao',local_cena||jsonb_build_object('id',acao,'decisao','aplicar','alvos',jsonb_build_array(rival)));
    select id into strict t from rpg9.testes_direcionados where regra->>'acao_origem'=acao::text;
    proposta:=local_cena||jsonb_build_object('id',t,'origem','resistencia','atributo','I','proposta',2);
    perform pg_temp.jogar12(s.id,cena,'rolar_avulsa',proposta);
    select avulsa into primeira from rpg9.testes_direcionados where id=t;
    assert (primeira->>'tipo')::int=2, primeira::text;
    assert (select resolvido_em is null from rpg9.testes_direcionados where id=t);
    perform pg_temp.recusa12(s.id,cena,'rolar_teste_direcionado',proposta,'aguarda');
    proposta:=proposta||jsonb_build_object('versao',primeira->'versao','ajuste',-25);
    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    perform pg_temp.recusa12(s.id,cena,'validar_avulsa',proposta,'mestre');
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.jogar12(s.id,cena,'validar_avulsa',proposta);
    perform pg_temp.recusa12(s.id,cena,'validar_avulsa',proposta,'encerrada');
    assert (select not (resultado->>'sucesso')::boolean and resultado->'dado'=primeira->'dado' from rpg9.testes_direcionados where id=t);
    assert (select count(*)=1 from rpg9.efeitos where id=t and titulo='Torpor do pátio');
    perform pg_temp.jogar12(s.id,cena,'efeito',jsonb_build_object('id',efeito,'titulo','Laço do pátio','publico',true,'alvos',jsonb_build_array(rival),
        'restricoes','{"escape":{"atributo":"F","nd":7,"pa":1,"limite":3},"ajuda_pa":1}'::jsonb));
    ajuda:=local_cena||jsonb_build_object('pedido',gen_random_uuid(),'turno',turno,'turnos_ativos',true,'ficha_id',npc,'alvo_id',rival,'efeito_id',efeito,
        'revisao',(select revisao_condicao from rpg9.efeitos where id=efeito));
    select pa into antes from rpg9.fichas where id=npc;
    update rpg9.fichas set pa=0 where id=npc;
    perform pg_temp.recusa12(s.id,cena,'ajudar_condicao',ajuda,'PA insuficiente');
    update rpg9.fichas set pa=antes where id=npc;
    perform pg_temp.jogar12(s.id,cena,'ajudar_condicao',ajuda);
    assert (select pa=antes-1 from rpg9.fichas where id=npc);
    perform pg_temp.jogar12(s.id,cena,'efeito',jsonb_build_object('id',gen_random_uuid(),'titulo','Corda para praticar ajuda','publico',true,'alvos',jsonb_build_array(rival),
        'restricoes','{"escape":{"atributo":"F","nd":7,"pa":1,"limite":3},"ajuda_pa":1}'::jsonb));
    -- Deixa uma resistência do jogador para duas conexões e outra para uso manual.
    perform pg_temp.jogar12(s.id,cena,'avancar',jsonb_build_object('turno',turno));
    estado:=public.rpg9_na_cena(s.id,cena,'estado_da_mesa','{}');
    perform pg_temp.jogar12(s.id,cena,'usar_cartas',local_cena||jsonb_build_object('ficha_id',npc,'turno',estado->'turno','revisao',(select revisao from rpg9.fichas where id=npc),
        'acoes',jsonb_build_array(jsonb_build_object('id',arma,'revisao',(select revisao from rpg9.cartas where id=arma),'rolar',true,'alvo_id',convidado.id,'atributo_defesa','A'))));
    select id into strict acao from rpg9.acoes_cartas where ficha_id=npc and alvejado_id=convidado.id;
    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    perform pg_temp.jogar12(s.id,cena,'rolar_avulsa',local_cena||jsonb_build_object('id',acao,'origem','defesa','atributo','A'));
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    if current_setting('rpg9.piloto12',true) is distinct from 'sim' then
        select avulsa into segunda from rpg9.acoes_cartas where id=acao;
        perform pg_temp.jogar12(s.id,cena,'validar_avulsa',local_cena||jsonb_build_object('id',acao,'origem','defesa','versao',segunda->'versao','ajuste',25));
        assert (select situacao='dispensada' and defesa->'dado'=segunda->'dado' from rpg9.acoes_cartas where id=acao);
    end if;
    perform rpg9.publicar_tempo(s.id,cena,'Etapa 12 · A Postura de treino e o Toque do torpor usaram a ficha do executor. A segunda defesa com V preservou o custo de 1 PA do amuleto. O ajuste produziu o acerto e a resistência seguinte aplicou Torpor uma vez. A ajuda foi recusada sem PA e aceita com saldo. A corda está pronta para testar no painel abaixo do mapa.');
    perform rpg9.publicar_tempo(s.id,rpg9.sessao_ativa(s.id),'Etapa 12 · Abra a cena “Etapa 12 · Pátio de treino” para consultar as jogadas e experimentar Personagens da cena, Resistência Avulsa e ajuda externa.');
end $teste$;
rollback;
