-- O padrão é reverter. Para instalar a demonstração uma única vez,
-- adicione SET LOCAL rpg9.piloto13='sim' após BEGIN e troque o ROLLBACK por COMMIT.
begin;
set local plpgsql.check_asserts = on;

create function pg_temp.jogar13(s uuid, c uuid, a text, d jsonb) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;

do $teste$
declare
    s public.salas;
    convidado rpg9.fichas;
    aliado rpg9.fichas;
    h rpg9.cartas;
    elenco jsonb;
    estado jsonb;
    mapa jsonb;
    cena_atual rpg9.cenas;
    pinos jsonb;
    local_cena jsonb;
    npc uuid;
    modelo uuid;
    criatura uuid;
    cena uuid;
    arma uuid;
    frasco uuid;
    ataque uuid;
    defesa_id uuid;
    avulsa_id uuid;
    teste uuid;
    efeito uuid:=gen_random_uuid();
    privada uuid:=gen_random_uuid();
    turno integer;
    saldo integer;
    i integer;
    dados jsonb;
    ficha jsonb:='{"nivel":1,"pa_turno":10,"atributos":{"F":2,"A":2,"V":2,"I":2,"P":2,"D":2,"E":2,"C":2,"S":2}}';
    piloto boolean:=coalesce(current_setting('rpg9.piloto13',true)='sim',false);
    nome_cena text:='Etapa 12 · Pátio de treino';
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    perform pg_advisory_xact_lock(hashtextextended(s.id::text,704));
    select * into strict convidado from rpg9.fichas where sala_id=s.id and nome='Allan1' and tipo='jogador';
    select * into strict cena_atual from rpg9.cenas c where c.sala_id=s.id and c.nome=nome_cena
        and c.estado='aberta' and c.sessao_id is not distinct from rpg9.sessao_ativa(s.id);
    cena:=cena_atual.id;
    select f.* into strict aliado from rpg9.fichas f join public.participantes p on p.sala_id=f.sala_id and p.usuario_id=f.dono_id
        where f.sala_id=s.id and f.tipo='jogador' and f.formacao_confirmada and f.dono_id<>convidado.dono_id
            and not exists(select from rpg9.elenco e join rpg9.cenas c on c.id=e.cena_id
                where e.ficha_id=f.id and c.id<>cena and c.estado='aberta')
        order by f.nome limit 1;
    if piloto and exists(select from rpg9.fichas f where f.sala_id=s.id and f.nome='Personagem Etapa 13') then
        raise exception 'Piloto já instalado.';
    end if;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    select * into strict h from rpg9.cartas where sala_id=s.id and codigo='rpg9-lab04-postura';
    npc:=(public.rpg9_operar(s.id,'ficha',ficha||'{"tipo":"npc","nome":"Personagem Etapa 13"}')->>'id')::uuid;
    modelo:=(public.rpg9_operar(s.id,'ficha',ficha||'{"tipo":"modelo","modelo_tipo":"criatura","nome":"Criatura de demonstração · Etapa 13"}')->>'id')::uuid;
    criatura:=(public.rpg9_operar(s.id,'ficha',ficha||jsonb_build_object('tipo','npc','modelo_id',modelo,
        'nome','Criatura Etapa 13','notas','Nota privada do piloto.'))->>'id')::uuid;
    perform public.rpg9_operar(s.id,'vinculo_estrutural',jsonb_build_object('ficha_id',npc,'raca_id',null,
        'arquetipo_id',h.origem_estrutural,'revisao',(select revisao from rpg9.fichas where id=npc)));
    arma:=(public.rpg9_operar(s.id,'carta',jsonb_build_object('nome','Toque da névoa · Etapa 13','tipo','Técnica','pa',1,'limite_uso','livre',
        'texto','Teste de acerto com F. Se acertar, o alvo resiste com V contra ND 12. Na falha, perde 1 A por dois turnos.',
        'rolar_acerto',true,'atributo_acerto','F','uso',
        '{"consequencia":{"independentes":[{"alvo":"atingidos","resistencia":{"atributo":"V","nd":12},"falha":{"titulo":"Névoa lenta","duracao":2,"ajustes":{"modificador":{"A":-1}},"publico":true}}]}}'::jsonb,
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',npc,'estado','disponivel'))))->>'id')::uuid;
    frasco:=(public.rpg9_operar(s.id,'carta',jsonb_build_object('nome','Frasco lacrado · Etapa 13','tipo','Item','pa',1,
        'texto','Frasco privado do NPC, com duas doses. Cada uso gasta uma dose.','uso','{"cargas":true,"consumo":1}'::jsonb,
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',npc,'estado','disponivel'))))->>'id')::uuid;
    for ataque in select unnest(array[arma,frasco]) loop
        perform public.rpg9_operar(s.id,'vinculo',jsonb_build_object('ficha_id',npc,'carta_id',ataque,'movimento','preparar'));
    end loop;
    perform public.rpg9_operar(s.id,'vinculo',jsonb_build_object('ficha_id',npc,'carta_id',frasco,
        'movimento','quantidade','quantidade',2,'revisao_estoque',(select revisao from rpg9.fichas where id=npc)));
    select jsonb_agg(distinct id) into elenco from (
        select ficha_id id from rpg9.elenco where cena_id=cena and participa
        union all select unnest(array[npc,criatura,convidado.id,aliado.id])
    ) ids;
    select jsonb_agg(distinct id) into pinos from (
        select ficha_id id from rpg9.elenco where cena_id=cena and visivel
        union all select unnest(array[npc,criatura,convidado.id,aliado.id])
    ) ids;
    perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',cena,'nome',nome_cena,
        'estado','aberta','revisao',cena_atual.revisao,'fichas',elenco));
    perform public.rpg9_na_cena(s.id,cena,'rpg9_alterar_cena',jsonb_build_object('p_acao','pinos','p_dados',jsonb_build_object('fichas',pinos)));
    perform public.rpg9_na_cena(s.id,cena,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover','p_dados',jsonb_build_object('id',npc,'x',3400,'y',1500)));
    perform public.rpg9_na_cena(s.id,cena,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover','p_dados',jsonb_build_object('id',criatura,'x',7400,'y',6400)));
    local_cena:=jsonb_build_object('cena_id',cena,'sessao_id',rpg9.sessao_ativa(s.id));
    estado:=public.rpg9_na_cena(s.id,cena,'estado_da_mesa','{}');
    turno:=(estado->>'turno')::int;
    perform pg_temp.jogar13(s.id,cena,'usar_cartas',local_cena||jsonb_build_object('ficha_id',npc,'turno',turno,
        'revisao',(select revisao from rpg9.fichas where id=npc),
        'acoes',jsonb_build_array(jsonb_build_object('id',h.id,'revisao',h.revisao,'rolar',false))));
    for i in 1..3 loop
        perform pg_temp.jogar13(s.id,cena,'usar_cartas',local_cena||jsonb_build_object('ficha_id',npc,'turno',turno,
            'revisao',(select revisao from rpg9.fichas where id=npc),
            'acoes',jsonb_build_array(jsonb_build_object('id',arma,'revisao',(select revisao from rpg9.cartas where id=arma),'rolar',true,
                'alvo_id',case when i=3 then criatura else convidado.id end,'atributo_defesa','A'))));
    end loop;
    select id into strict ataque from rpg9.acoes_cartas where cena_id=cena and ficha_id=npc and alvejado_id=criatura;
    perform pg_temp.jogar13(s.id,cena,'responder_ataque',local_cena||jsonb_build_object('id',ataque,'resposta','assumir'));
    perform pg_temp.jogar13(s.id,cena,'resolver_acao',local_cena||jsonb_build_object('id',ataque,'decisao','aplicar','alvos',jsonb_build_array(criatura)));
    select id into strict teste from rpg9.testes_direcionados where regra->>'acao_origem'=ataque::text;
    perform pg_temp.jogar13(s.id,cena,'efeito',jsonb_build_object('id',efeito,'titulo','Fumaça do laboratório','publico',true,'alvos',jsonb_build_array(criatura),
        'restricoes','{"escape":{"atributo":"F","nd":7,"pa":1,"limite":3},"ajuda_pa":1}'::jsonb));
    perform pg_temp.jogar13(s.id,cena,'efeito',jsonb_build_object('id',privada,'titulo','Trava do frasco','publico',false,
        'alvos',jsonb_build_array(npc),'restricoes',jsonb_build_object('cartas',jsonb_build_array(frasco))));

    set local role authenticated;
    estado:=public.rpg9_na_cena(s.id,cena,'estado_da_mesa','{}');
    assert (select count(*)=4 from jsonb_array_elements(estado->'fichas') f where (f->>'id')::uuid=any(array[npc,criatura,convidado.id,aliado.id]) and (f->>'na_cena')::boolean);
    assert exists(select from jsonb_array_elements(estado->'fichas') f where f->>'id'=criatura::text
        and f->>'modelo_tipo'='criatura' and f?'avatar_ficha' and f->>'notas'='Nota privada do piloto.');
    assert exists(select from jsonb_array_elements(estado->'testes_pendentes') p where p->>'id'=teste::text and p->>'origem_id'=npc::text
        and p->>'origem_nome'='Personagem Etapa 13' and p->>'ficha_id'=criatura::text and (p->>'resistencia')::boolean);
    reset role;
    select pa into saldo from rpg9.fichas where id=convidado.id;
    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    set local role authenticated;
    estado:=public.rpg9_na_cena(s.id,cena,'estado_da_mesa','{}');
    mapa:=public.rpg9_na_cena(s.id,cena,'rpg9_cena','{}');
    assert exists(select from jsonb_array_elements(estado->'fichas') f where f->>'id'=convidado.id::text);
    assert not exists(select from jsonb_array_elements(estado->'fichas') f where (f->>'id')::uuid=any(array[npc,criatura,aliado.id]));
    assert (select count(*)=4 from jsonb_array_elements(mapa->'pinos') p where (p->>'id')::uuid=any(array[npc,criatura,convidado.id,aliado.id]));
    assert exists(select from jsonb_array_elements(mapa->'pinos') p where p->>'id'=convidado.id::text and p ? 'forcas');
    assert not exists(select from jsonb_array_elements(mapa->'pinos') p where p ?| array['atributos','notas']
        or (p->>'id'<>convidado.id::text and p ? 'forcas'));
    assert (select count(*)=2 from jsonb_array_elements(estado->'defesas_pendentes') p
        where p->>'atacante_id'=npc::text and p->>'alvo_id'=convidado.id::text and (p->>'minha')::boolean);
    assert not exists(select from jsonb_array_elements(estado->'testes_pendentes') p where p->>'id'=teste::text);
    assert exists(select from jsonb_array_elements(estado->'cartas_em_jogo') c where c->>'ficha_id'=npc::text and c->>'carta_id'=h.id::text);
    assert exists(select from jsonb_array_elements(estado->'efeitos') e where e->>'id'=efeito::text);
    assert not exists(select from jsonb_array_elements(estado->'efeitos') e where e->>'id'=privada::text);
    assert not exists(select from jsonb_array_elements(estado->'cartas_em_jogo') c where c->>'carta_id'=frasco::text);
    perform public.rpg9_na_cena(s.id,cena,'rpg9_carta',jsonb_build_object('p_carta',arma));
    begin
        perform public.rpg9_na_cena(s.id,cena,'rpg9_carta',jsonb_build_object('p_carta',frasco));
        raise sqlstate 'P1313' using message='A carta privada foi exposta ao jogador.';
    exception when raise_exception or no_data_found then
        null;
    end;
    perform public.rpg9_na_cena(s.id,cena,'estado_da_mesa','{}');
    reset role;
    assert (select pa=saldo from rpg9.fichas where id=convidado.id);
    assert (select count(*)=2 from rpg9.acoes_cartas where cena_id=cena and ficha_id=npc and alvejado_id=convidado.id and defesa is null and avulsa is null);
    perform set_config('request.jwt.claim.sub',aliado.dono_id::text,true);
    set local role authenticated;
    estado:=public.rpg9_na_cena(s.id,cena,'estado_da_mesa','{}');
    assert not exists(select from jsonb_array_elements(estado->'defesas_pendentes') p where p->>'atacante_id'=npc::text);
    assert exists(select from jsonb_array_elements(estado->'cartas_em_jogo') c where c->>'ficha_id'=npc::text and c->>'carta_id'=arma::text);
    reset role;

    if not piloto then
        select id into defesa_id from rpg9.acoes_cartas where cena_id=cena and ficha_id=npc and alvejado_id=convidado.id order by criada_em,id limit 1;
        select id into avulsa_id from rpg9.acoes_cartas where cena_id=cena and ficha_id=npc and alvejado_id=convidado.id and id<>defesa_id;
        perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
        set local role authenticated;
        perform pg_temp.jogar13(s.id,cena,'responder_ataque',local_cena||jsonb_build_object('id',defesa_id,'resposta','rolar'));
        perform pg_temp.jogar13(s.id,cena,'rolar_avulsa',local_cena||jsonb_build_object('id',avulsa_id,'origem','defesa','atributo','A'));
        reset role;
        assert (select a.defesa is not null from rpg9.acoes_cartas a where a.id=defesa_id);
        select a.avulsa into dados from rpg9.acoes_cartas a where a.id=avulsa_id;
        assert dados->>'estado'='revisao';
        perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
        perform pg_temp.jogar13(s.id,cena,'validar_avulsa',local_cena||jsonb_build_object('id',avulsa_id,'origem','defesa','versao',dados->'versao'));
        perform pg_temp.jogar13(s.id,cena,'rolar_teste_direcionado',local_cena||jsonb_build_object('id',teste));
        assert (select resolvido_em is not null from rpg9.testes_direcionados where id=teste);
    end if;

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform rpg9.publicar_tempo(s.id,cena,'Etapa 13 · Selecione o avatar de Allan1 para ver duas defesas pendentes. Em cada pendência, escolha Defender ou Resistência Avulsa. A Criatura Etapa 13 tem uma resistência para o mestre e uma condição pública com ajuda.');
    perform rpg9.publicar_tempo(s.id,cena,'Etapa 13 · A Postura de treino e o Toque da névoa continuam revelados no avatar de Personagem Etapa 13. Na visão do mestre, confira a mesma ficha em Personagens da cena. Como mestre, confira as doses e o motivo de bloqueio na ficha.');
    perform rpg9.publicar_tempo(s.id,rpg9.sessao_ativa(s.id),'Etapa 13 · Abra a cena “Etapa 12 · Pátio de treino” no Laboratório de Testes para consultar os avatares e responder às pendências.');
end $teste$;
rollback;
