-- Execute após a migração. Por padrão, reverta pilotos e histórico.
-- Para registrar a demonstração uma vez, use SET LOCAL rpg9.piloto09='registrar' após BEGIN e COMMIT no fim.
begin;
set local plpgsql.check_asserts=on;

create function pg_temp.recusa_09(sala uuid, acao text, dados jsonb, mensagem text) returns void
language plpgsql as $$
begin
    begin
        perform public.rpg9_operar(sala,acao,dados);
    exception when raise_exception then
        if position(mensagem in sqlerrm)>0 then return; end if;
        raise;
    end;
    raise exception 'Era esperada a recusa de %: %',acao,mensagem;
end $$;

create function pg_temp.mover_09(sala uuid, ficha uuid, carta uuid, movimento text, dados jsonb default '{}') returns void
language sql as $$
    select public.rpg9_operar(sala,'vinculo',jsonb_build_object('ficha_id',ficha,'carta_id',carta,'movimento',movimento)||dados);
$$;

create function pg_temp.saldo_09(ficha uuid) returns jsonb
language sql as $$
    select jsonb_build_object('ficha',to_jsonb(f),'estoque',
        (select jsonb_agg(to_jsonb(v) order by v.carta_id) from rpg9.vinculos v where v.ficha_id=f.id))
    from rpg9.fichas f where f.id=ficha;
$$;

do $teste$
declare
    sala public.salas;
    convidado rpg9.fichas;
    humano uuid;
    bracos uuid;
    sem_pes uuid;
    manual uuid;
    modelo uuid;
    cena uuid;
    ref_raca uuid;
    dest uuid;
    item record;
    carta uuid;
    ids jsonb:='{}';
    antes jsonb;
    montagem jsonb;
    premio jsonb;
    operacao jsonb;
    liberacao timestamptz;
    forca text;
    original rpg9.mesas;
    dados_npc jsonb := '{"tipo":"npc","nivel":1,"atributos":{"F":2,"A":2,"V":2,"I":0,"P":0,"D":0,"E":0,"C":0,"S":0},"pa_turno":12}';
    r record;
begin
    select * into strict sala from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    select * into strict convidado from rpg9.fichas where sala_id=sala.id and nome='Allan1' and tipo='jogador' and formacao_confirmada;
    -- Somente a regressão reversível retira o convidado de outra cena aberta.
    if current_setting('rpg9.piloto09',true) is distinct from 'registrar' then
        update rpg9.elenco e set participa=false,visivel=false from rpg9.cenas aberta
        where aberta.id=e.cena_id and aberta.sala_id=sala.id and aberta.estado='aberta'
            and e.ficha_id=convidado.id and e.participa;
    end if;
    select * into strict original from rpg9.mesas where sala_id=sala.id;
    perform pg_advisory_xact_lock(hashtextextended(sala.id::text,704));
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    if exists(select from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab09-espada') then
        if current_setting('rpg9.piloto09',true)='registrar' then
            raise exception 'A demonstração da Etapa 09 já existe.';
        end if;
        -- A suíte pode ser repetida com cartas temporárias e códigos distintos.
        perform set_config('rpg9.piloto09_sufixo',left(gen_random_uuid()::text,8)||'-',true);
    end if;
    assert not has_table_privilege('authenticated','rpg9.espolios','SELECT');
    assert not has_function_privilege('authenticated','rpg9.entregar_recompensa(uuid,text,jsonb)','EXECUTE');
    assert not has_table_privilege('authenticated','rpg9.vinculos','UPDATE');
    update rpg9.mesas set modo_monte='escolha',max_equipadas=null,max_cartas_mao=null,
        turnos_ativos=true,inicio_turnos_cartas=null where sala_id=sala.id;

    humano:=(public.rpg9_operar(sala.id,'ficha',dados_npc||'{"nome":"Personagem Etapa 09"}')->>'id')::uuid;
    modelo:=(public.rpg9_operar(sala.id,'ficha',dados_npc||'{"tipo":"modelo","modelo_tipo":"npc","nome":"Modelo Etapa 09 · Quatro mãos",
        "anatomia":{"maos":{"partes":4,"capacidade":4}}}')->>'id')::uuid;
    bracos:=(public.rpg9_operar(sala.id,'ficha',dados_npc||jsonb_build_object('modelo_id',modelo,'nome','Personagem Etapa 09 · Quatro mãos'))->>'id')::uuid;
    modelo:=(public.rpg9_operar(sala.id,'ficha',dados_npc||'{"tipo":"modelo","modelo_tipo":"criatura","nome":"Modelo Etapa 09 · Criatura sem pés",
        "anatomia":{"pes":{"partes":0,"capacidade":0}}}')->>'id')::uuid;
    assert (select anatomia->'maos'='{"partes":4,"capacidade":4}' from rpg9.fichas where id=bracos);
    for item in
        select * from (values
            ('espada','Espada de uma mão','Arma','maos',1,1,'{}'::jsonb),
            ('escudo','Escudo de uma mão','Proteção','maos',1,0,'{"estrutura":6,"aparar":{"atributo":"A","pa":0,"progressivo":true}}'),
            ('escudo-testetransf','Escudo de transferência','Proteção','maos',1,0,'{"estrutura":6}'),
            ('adaga','Adaga','Arma','maos',1,1,'{}'),
            ('cajado','Cajado','Arma','maos',1,1,'{}'),
            ('tocha','Tocha de mão','Item','maos',1,0,'{}'),
            ('montante','Espada de duas mãos','Arma','maos',2,1,'{}'),
            ('maldicao','Anel amaldiçoado','Item','aneis',1,0,'{"vinculo_obrigatorio":"equipar"}'),
            ('colar','Colar','Item','pescoco',1,0,'{}'),('colar2','Segundo colar','Item','pescoco',1,0,'{}'),
            ('bota','Par de botas','Item','pes',1,0,'{}'),('bota2','Segunda bota','Item','pes',1,0,'{}'),
            ('bracelete','Bracelete','Item','pulsos',1,0,'{}'),('bracelete2','Segundo bracelete','Item','pulsos',1,0,'{}'),
            ('elmo','Elmo','Item','cabeca',1,0,'{}'),('elmo2','Segundo elmo','Item','cabeca',1,0,'{}'),
            ('mascara','Máscara','Item','face',1,0,'{}'),('mascara2','Segunda máscara','Item','face',1,0,'{}'),
            ('pesado','Martelo pesado','Arma','maos',1,1,'{"atributos_minimos":{"F":4}}'),
            ('medalha','Medalha de recompensa','Item',null,0,0,'{"vinculo_obrigatorio":"receber"}'),
            ('pedra','Pedra da criatura','Item',null,0,0,'{}'),
            ('frasco','Frasco de recompensa','Item',null,0,1,'{"consumo":1,"atributos_minimos":{"F":4}}')
        ) t(codigo,nome,tipo,espaco,ocupa,pa,uso)
        union all
        select 'anel'||n,'Anel de teste '||n,'Item','aneis',1,0,'{}'::jsonb from generate_series(2,11) n
    loop
        carta:=(public.rpg9_operar(sala.id,'carta',jsonb_build_object(
            'codigo','rpg9-lab09-'||coalesce(current_setting('rpg9.piloto09_sufixo',true),'')||item.codigo,
            'nome',item.nome||' · Etapa 09','tipo',item.tipo,'pa',item.pa,'texto','Piloto de inventário da Etapa 09.',
            'uso',item.uso||case when item.espaco is null then '{}'::jsonb else
                jsonb_build_object('empunhar',true,'local_equipamento',jsonb_build_object('espaco',item.espaco,'ocupa',item.ocupa)) end,
            'fichas_acesso','[]'::jsonb))->>'id')::uuid;
        ids:=ids||jsonb_build_object(item.codigo,carta);
    end loop;

    premio:=jsonb_build_array(jsonb_build_object('carta_id',ids->'pedra','quantidade',2));
    perform public.rpg9_operar(sala.id,'salvar_espolios',jsonb_build_object('ficha_id',modelo,
        'revisao',(select revisao from rpg9.fichas where id=modelo),'itens',premio));
    sem_pes:=(public.rpg9_operar(sala.id,'ficha',dados_npc||jsonb_build_object('modelo_id',modelo,'nome','Personagem Etapa 09 · Criatura sem pés'))->>'id')::uuid;
    manual:=(public.rpg9_operar(sala.id,'ficha',dados_npc||jsonb_build_object('modelo_id',modelo,'nome','Personagem Etapa 09 · Entrega manual'))->>'id')::uuid;
    assert (select itens=premio and liberado_em is null from rpg9.espolios where ficha_id=sem_pes);
    assert (select anatomia->'pes'='{"partes":0,"capacidade":0}' from rpg9.fichas where id=sem_pes);
    cena:=(public.rpg9_operar(sala.id,'criar_cena',jsonb_build_object('nome','Etapa 09 · Equipamentos e espólios',
        'estado','aberta','fichas',jsonb_build_array(humano,bracos,sem_pes,manual,convidado.id)))->>'id')::uuid;
    perform set_config('rpg9.cena',cena::text,true);

    for item in select key,value from jsonb_each_text(ids) where key not in ('medalha','pedra') loop
        perform pg_temp.mover_09(sala.id,humano,item.value::uuid,'preparar');
    end loop;
    for item in select key,value from jsonb_each_text(ids) where key in ('espada','escudo','adaga','cajado','tocha') loop
        perform pg_temp.mover_09(sala.id,bracos,item.value::uuid,'preparar');
    end loop;
    perform pg_temp.mover_09(sala.id,sem_pes,(ids->>'bota')::uuid,'preparar');
    perform pg_temp.mover_09(sala.id,humano,(ids->>'espada')::uuid,'empunhar');
    perform pg_temp.mover_09(sala.id,humano,(ids->>'escudo')::uuid,'empunhar');
    antes:=pg_temp.saldo_09(humano);
    montagem:=jsonb_build_object('ficha_id',humano,'movimento','empunhar');
    perform pg_temp.recusa_09(sala.id,'vinculo',montagem||jsonb_build_object('carta_id',ids->'adaga'),'Mãos');
    perform pg_temp.recusa_09(sala.id,'vinculo',montagem||jsonb_build_object(
        'carta_id',ids->'montante','trocar_carta_id',ids->'espada'),'Mãos');
    assert antes=pg_temp.saldo_09(humano);
    perform pg_temp.mover_09(sala.id,humano,(ids->>'adaga')::uuid,'empunhar',jsonb_build_object('trocar_carta_id',ids->'espada'));
    perform pg_temp.mover_09(sala.id,humano,(ids->>'escudo')::uuid,'desequipar');
    perform pg_temp.mover_09(sala.id,humano,(ids->>'montante')::uuid,'empunhar',jsonb_build_object('trocar_carta_id',ids->'adaga'));
    perform pg_temp.recusa_09(sala.id,'vinculo',montagem||jsonb_build_object('carta_id',ids->'escudo'),'Mãos');
    perform rpg9.publicar_tempo(sala.id,cena,'Etapa 09 · Espada de uma mão e escudo equipados. Terceiro item recusado. A troca inválida deixou a ficha intacta. Após liberar as duas mãos, a espada de duas mãos ocupou ambas.');

    for item in select * from (values ('colar','colar2','Pescoço'),('bota','bota2','Pés'),('bracelete','bracelete2','Pulsos'),
        ('elmo','elmo2','Cabeça'),('mascara','mascara2','Face')) t(primeiro,segundo,local) loop
        perform pg_temp.mover_09(sala.id,humano,(ids->>item.primeiro)::uuid,'empunhar');
        perform pg_temp.recusa_09(sala.id,'vinculo',montagem||jsonb_build_object('carta_id',ids->item.segundo),item.local);
    end loop;
    perform pg_temp.mover_09(sala.id,humano,(ids->>'maldicao')::uuid,'empunhar');
    for n in 2..10 loop
        perform pg_temp.mover_09(sala.id,humano,(ids->>('anel'||n))::uuid,'empunhar');
    end loop;
    antes:=pg_temp.saldo_09(humano);
    perform pg_temp.recusa_09(sala.id,'vinculo',montagem||jsonb_build_object('carta_id',ids->'anel11'),'Anéis');
    forca:='Vínculo obrigatório ativo';
    for item in select unnest(array['guardar','descartar','desequipar','transferir']) movimento loop
        perform pg_temp.recusa_09(sala.id,'vinculo',jsonb_build_object('ficha_id',humano,
            'movimento',item.movimento,'carta_id',ids->'maldicao','destino',convidado.id),forca);
    end loop;
    perform pg_temp.recusa_09(sala.id,'vinculo',montagem||jsonb_build_object(
        'carta_id',ids->'anel11','trocar_carta_id',ids->'maldicao'),forca);
    assert antes=pg_temp.saldo_09(humano);
    perform rpg9.publicar_tempo(sala.id,cena,'Etapa 09 · Dez anéis equipados. O 11º foi recusado. Colar, pés, pulsos, cabeça e face aceitaram um item cada. O anel amaldiçoado resistiu a retirada, descarte, guarda, troca e transferência.');

    for item in select unnest(array['espada','escudo','adaga','cajado']) codigo loop
        perform pg_temp.mover_09(sala.id,bracos,(ids->>item.codigo)::uuid,'empunhar');
    end loop;
    perform pg_temp.recusa_09(sala.id,'vinculo',jsonb_build_object('ficha_id',bracos,'movimento','empunhar','carta_id',ids->'tocha'),'Mãos');
    perform pg_temp.recusa_09(sala.id,'vinculo',jsonb_build_object('ficha_id',sem_pes,'movimento','empunhar','carta_id',ids->'bota'),'Pés');
    perform rpg9.publicar_tempo(sala.id,cena,'Etapa 09 · O modelo de quatro mãos aceitou quatro itens e recusou o quinto. A criatura sem pés recusou o par de botas.');

    antes:=pg_temp.saldo_09(humano);
    perform pg_temp.recusa_09(sala.id,'vinculo',montagem||jsonb_build_object('carta_id',ids->'pesado'),'F Base');
    select * into r from rpg9.mesa_da_cena(sala.id);
    operacao:=jsonb_build_object('ficha_id',humano,'revisao',(select revisao from rpg9.fichas where id=humano),
        'turno',r.turno,'cena_id',cena,'sessao_id',r.sessao_ativa_id,
        'acoes',jsonb_build_array(jsonb_build_object('id',ids->'frasco',
            'revisao',(select revisao from rpg9.cartas where id=(ids->>'frasco')::uuid),'rolar',false)));
    perform pg_temp.recusa_09(sala.id,'usar_cartas',operacao,'F Base');
    assert antes=pg_temp.saldo_09(humano);
    perform pg_temp.mover_09(sala.id,humano,(ids->>'pesado')::uuid,'excecao_equipamento',
        jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=humano),'autorizar',true));
    perform pg_temp.mover_09(sala.id,humano,(ids->>'pesado')::uuid,'empunhar');
    perform pg_temp.recusa_09(sala.id,'vinculo',jsonb_build_object('ficha_id',humano,'movimento','excecao_equipamento',
        'carta_id',ids->'pesado','revisao',(select revisao from rpg9.fichas where id=humano),'autorizar',false),'F Base');
    perform pg_temp.mover_09(sala.id,humano,(ids->>'pesado')::uuid,'desequipar');
    perform pg_temp.mover_09(sala.id,humano,(ids->>'pesado')::uuid,'excecao_equipamento',
        jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=humano),'autorizar',false));

    -- O dano pelo fluxo normal leva a FV a zero. Recuperar e derrotar de novo não libera outra vez.
    for n in 1..2 loop
        perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('titulo','Queda da criatura · Etapa 09',
            'alvos',jsonb_build_array(sem_pes),'ajustes','{"imediato":{"FV":-14}}'::jsonb));
        if n=1 then
            select liberado_em into strict liberacao from rpg9.espolios where ficha_id=sem_pes;
            assert liberacao is not null;
            perform public.rpg9_operar(sala.id,'descanso',jsonb_build_object('ficha_id',sem_pes,'reserva','FV','pontos',14));
        else
            assert (select liberado_em=liberacao from rpg9.espolios where ficha_id=sem_pes);
        end if;
    end loop;
    assert (select count(*)=1 from public.eventos where sessao_rpg9_id=cena and conteudo like 'Espólios liberados.%');
    operacao:=jsonb_build_object('ficha_id',sem_pes,'destino',convidado.id,
        'revisao',(select revisao from rpg9.fichas where id=convidado.id));
    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    set local role authenticated;
    perform pg_temp.recusa_09(sala.id,'entregar_espolios',operacao,'reservada ao mestre');
    reset role;
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform public.rpg9_operar(sala.id,'entregar_espolios',operacao);
    perform pg_temp.recusa_09(sala.id,'entregar_espolios',operacao,'não tem espólios pendentes');
    assert (select quantidade=2 and no_monte from rpg9.vinculos where ficha_id=convidado.id and carta_id=(ids->>'pedra')::uuid);
    assert (select liberado_em is null and entregue_em is null from rpg9.espolios where ficha_id=manual);
    perform public.rpg9_operar(sala.id,'entregar_espolios',jsonb_build_object('ficha_id',manual,'destino',humano,
        'revisao',(select revisao from rpg9.fichas where id=humano)));
    assert (select liberado_em=entregue_em and destinatario_id=humano from rpg9.espolios where ficha_id=manual);
    operacao:=jsonb_build_object('destino',convidado.id,'revisao',(select revisao from rpg9.fichas where id=convidado.id),
        'itens',jsonb_build_array(jsonb_build_object('carta_id',ids->'medalha','quantidade',1)));
    perform public.rpg9_operar(sala.id,'entregar_recompensa',operacao);
    perform pg_temp.recusa_09(sala.id,'entregar_recompensa',operacao,'inventário atualizado');
    assert (select quantidade=1 and vinculo_obrigatorio='receber' from rpg9.vinculos
        where ficha_id=convidado.id and carta_id=(ids->>'medalha')::uuid);

    perform pg_temp.mover_09(sala.id,humano,(ids->>'escudo-testetransf')::uuid,'reparar','{"estrutura":4}');
    perform pg_temp.mover_09(sala.id,humano,(ids->>'escudo-testetransf')::uuid,'transferir',jsonb_build_object('destino',convidado.id));
    assert (select estrutura_atual=4 and quantidade=1 and no_monte and not empunhada from rpg9.vinculos
        where ficha_id=convidado.id and carta_id=(ids->>'escudo-testetransf')::uuid);
    antes:=pg_temp.saldo_09(convidado.id);
    operacao:=jsonb_build_object('ficha_id',convidado.id,'carta_id',ids->'escudo-testetransf','movimento','transferir','destino',bracos);
    perform set_config('request.jwt.claim.sub',convidado.dono_id::text,true);
    set local role authenticated;
    perform pg_temp.recusa_09(sala.id,'vinculo',operacao,'Somente o mestre');
    reset role;
    assert antes=pg_temp.saldo_09(convidado.id);
    assert not exists(select from jsonb_array_elements(public.rpg9_estado(sala.id)->'fichas') j
        where j->'espolios' is distinct from 'null'::jsonb);
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);

    ref_raca:=(public.rpg9_operar(sala.id,'estrutura','{"estrutural":"raca","nome":"Raça de prova Etapa 09","texto":"Estrutural."}')->>'id')::uuid;
    premio:=jsonb_build_array(jsonb_build_object('carta_id',ref_raca,'quantidade',1));
    perform pg_temp.recusa_09(sala.id,'salvar_espolios',jsonb_build_object('ficha_id',modelo,
        'revisao',(select revisao from rpg9.fichas where id=modelo),'itens',premio),'cartas comuns');
    perform pg_temp.recusa_09(sala.id,'entregar_recompensa',jsonb_build_object('destino',humano,
        'revisao',(select revisao from rpg9.fichas where id=humano),'itens',premio),'cartas comuns');
    perform pg_temp.recusa_09(sala.id,'vinculo',jsonb_build_object('ficha_id',humano,'carta_id',ref_raca,'movimento','receber'),'Carta indisponível');
    assert not exists(select from rpg9.vinculos where carta_id=ref_raca);
    dest:=rpg9.puxar_do_monte(sala.id,manual,null,0);
    assert dest is null;
    perform pg_temp.mover_09(sala.id,manual,(ids->>'adaga')::uuid,'receber');
    dest:=rpg9.puxar_do_monte(sala.id,manual,null,0);
    assert dest is not distinct from (ids->>'adaga')::uuid;
    perform rpg9.publicar_tempo(sala.id,cena,'Etapa 09 · Espólios liberados uma vez após a queda, mesmo após recuperação e nova derrota. Entrega após derrota e entrega manual registradas. A transferência do mestre preservou a Estrutura. A conta convidada teve a transferência recusada. Cartas estruturais ficaram fora do inventário, sorteio e espólios. As recusas preservaram estoque, equipamento, cargas e PA.');

    -- Deixa o primeiro cenário pronto para reproduzir.
    perform pg_temp.mover_09(sala.id,humano,(ids->>'montante')::uuid,'desequipar');
    perform pg_temp.mover_09(sala.id,humano,(ids->>'espada')::uuid,'empunhar');
    perform pg_temp.mover_09(sala.id,humano,(ids->>'escudo')::uuid,'empunhar');
    perform set_config('rpg9.cena','',true);
    perform public.rpg9_operar(sala.id,'editar_cena',jsonb_build_object('id',cena,'nome','Etapa 09 · Equipamentos e espólios',
        'revisao',(select revisao from rpg9.cenas where id=cena),'estado','encerrada',
        'fichas',jsonb_build_array(humano,bracos,sem_pes,manual,convidado.id)));
    update rpg9.mesas set modo_monte=original.modo_monte,max_equipadas=original.max_equipadas,
        max_cartas_mao=original.max_cartas_mao,turnos_ativos=original.turnos_ativos,
        inicio_turnos_cartas=original.inicio_turnos_cartas where sala_id=sala.id;
    assert rpg9.dado_faces(sala.id)=original.faces_dado;
    perform rpg9.publicar_tempo(sala.id,rpg9.sessao_ativa(sala.id),
        'Etapa 09 · Piloto de inventário validado no servidor. Consulte a cena encerrada “Etapa 09 · Equipamentos e espólios” para ver as verificações de mãos, anéis, anatomia, maldição, espólios, sorteio e transferência.');
end
$teste$;

select 'Etapa 09 · verificações concluídas' as resultado;
rollback;
