-- Usa as identidades existentes e reverte alterações e eventos do ensaio.
begin;
set local plpgsql.check_asserts=on;

create function pg_temp.op20(s uuid,c uuid,acao text,d jsonb)
returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',acao,'p_dados',d))
$$;

create function pg_temp.dialogo20(s uuid,c uuid,d uuid)
returns jsonb language sql as $$
    select value from jsonb_array_elements(public.rpg9_na_cena(s,c,'rpg9_cena','{}')->'dialogos') where value->>'id'=d::text
$$;

do $teste$
declare
    s public.salas;
    c rpg9.cenas;
    f rpg9.fichas;
    fora uuid;
    npc uuid;
    outro uuid;
    outro_dono uuid;
    preparada uuid;
    dialogo uuid:=gen_random_uuid();
    alternativa uuid:=gen_random_uuid();
    direto uuid:=gen_random_uuid();
    rascunho uuid:=gen_random_uuid();
    opcao uuid:=gen_random_uuid();
    oculta uuid:=gen_random_uuid();
    local jsonb;
    dados jsonb;
    opcoes jsonb;
    ver jsonb;
    rolagem jsonb;
    teste uuid;
    resultado jsonb;
    numero_efeito integer;
    antes_pa integer;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 12 · Pátio de treino' and estado='aberta';
    select * into strict f from rpg9.fichas where sala_id=s.id and nome='Allan1' and tipo='jogador';
    select id into strict npc from rpg9.fichas where sala_id=s.id and nome='Guardião do pátio · Etapa 12';
    select id,dono_id into strict outro,outro_dono from rpg9.fichas where sala_id=s.id and nome='Allan2';
    select dono_id into strict fora from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
    assert f.id is not null and f.dono_id<>fora;
    update rpg9.cenas set turnos_ativos=true where id=c.id;
    update rpg9.fichas set pa=4 where id=f.id;
    update rpg9.mesas set faces_dado=7 where sala_id=s.id;
    -- Isola pendências das outras etapas para testar o dado avulso neste chat.
    update rpg9.testes_direcionados set resolvido_em=now() where chat_id=c.id and ficha_id=f.id and resolvido_em is null;
    antes_pa:=4;
    local:=jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id);
    opcoes:=jsonb_build_array(
        jsonb_build_object('id',opcao,'nome','Negociar a passagem','requisito','Uma oferta em boa-fé',
            'pa',1,'visivel',true,'nd_reservada',true,'atributo','C','nd',7891,
            'sucesso','{"narrativa":"Passagem liberada","publico":true}'::jsonb,
            'falha','{"narrativa":"Segredo do posto","publico":false,"ajustes":{"modificador":{"C":-1}},"duracao":2}'::jsonb),
        jsonb_build_object('id',oculta,'nome','Senha ultrassecreta','pa',0,'visivel',false,'nd_reservada',false,
            'sucesso','{"publico":true}'::jsonb,'falha','{"publico":false}'::jsonb));
    dados:=jsonb_build_object('id',dialogo,'npc_id',npc,'enunciado','O guardião pede uma garantia.','opcoes',opcoes);

    set local role authenticated;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    preparada:=(pg_temp.op20(s.id,null,'criar_cena',jsonb_build_object(
        'nome','Etapa 20 · Preparação', 'estado','preparada','fichas',jsonb_build_array(npc)))->>'id')::uuid;
    perform pg_temp.op20(s.id,preparada,'salvar_dialogo',dados||jsonb_build_object('id',rascunho,
        'cena_id',preparada,'sessao_id',c.sessao_id));
    assert pg_temp.dialogo20(s.id,preparada,rascunho)->>'estado'='rascunho';
    perform pg_temp.op20(s.id,c.id,'salvar_dialogo',dados||local);

    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    assert pg_temp.dialogo20(s.id,c.id,dialogo) is null;
    begin
        perform pg_temp.dialogo20(s.id,preparada,rascunho);
        raise assert_failure;
    exception when no_data_found then null; end;
    begin
        perform 1 from rpg9.dialogos where id=dialogo;
        raise assert_failure;
    exception when insufficient_privilege then null; end;
    begin
        perform pg_temp.op20(s.id,c.id,'liberar_dialogo',local||jsonb_build_object('id',dialogo,'revisao',1));
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'Somente o mestre%'; end;

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.op20(s.id,c.id,'liberar_dialogo',local||jsonb_build_object('id',dialogo,'revisao',1));

    perform set_config('request.jwt.claim.sub',fora::text,true);
    begin
        perform pg_temp.dialogo20(s.id,c.id,dialogo);
        raise assert_failure;
    exception when no_data_found then null; end;

    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    ver:=pg_temp.dialogo20(s.id,c.id,dialogo);
    assert jsonb_array_length(ver->'opcoes')=1;
    assert ver#>>'{opcoes,0,atributo}'='C' and ver#>>'{opcoes,0,pa}'='1';
    assert not ((ver#>'{opcoes,0}') ?| array['nd','sucesso','falha']);
    assert ver::text not like '%Senha ultrassecreta%';
    begin
        perform pg_temp.op20(s.id,c.id,'escolher_dialogo',local||jsonb_build_object(
            'id',dialogo,'revisao',2,'ficha_id',f.id,'opcao_id',oculta));
        raise assert_failure;
    exception when raise_exception then assert sqlerrm='Opção indisponível.'; end;
    begin
        perform pg_temp.op20(s.id,c.id,'escolher_dialogo',local||jsonb_build_object(
            'id',dialogo,'revisao',2,'ficha_id',outro,'opcao_id',opcao));
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'Escolha uma ficha autorizada%'; end;

    perform pg_temp.op20(s.id,c.id,'escolher_dialogo',local||jsonb_build_object(
        'id',dialogo,'revisao',2,'ficha_id',f.id,'opcao_id',opcao));
    teste:=(pg_temp.dialogo20(s.id,c.id,dialogo)#>>'{teste,id}')::uuid;
    assert teste is not null and pg_temp.dialogo20(s.id,c.id,dialogo)#>>'{teste,nd}' is null;
    assert pg_temp.dialogo20(s.id,c.id,dialogo)#>>'{teste,faces}'='7';
    begin
        perform pg_temp.op20(s.id,c.id,'escolher_dialogo',local||jsonb_build_object(
            'id',dialogo,'revisao',2,'ficha_id',f.id,'opcao_id',opcao));
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'Diálogo indisponível%'; end;
    assert pg_temp.op20(s.id,c.id,'rolar','{}')#>>'{evento,conteudo}' like '🎲 %';

    reset role;
    assert (select pa from rpg9.fichas where id=f.id)=antes_pa;
    update rpg9.mesas set faces_dado=20 where sala_id=s.id;
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_ambientar','{"acao":"modo","modo":"ilustracao"}');
    assert pg_temp.dialogo20(s.id,c.id,dialogo)#>>'{teste,nd}'='7891';
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    assert pg_temp.dialogo20(s.id,c.id,dialogo)->>'estado'='teste';
    rolagem:=pg_temp.op20(s.id,c.id,'rolar_teste_direcionado',local||jsonb_build_object('id',teste));
    assert rolagem#>>'{evento,conteudo}' like '%1d7%ND reservada%Falha%';
    assert rolagem::text not like '%7891%';
    perform pg_temp.op20(s.id,c.id,'rolar_teste_direcionado',local||jsonb_build_object('id',teste));
    assert pg_temp.dialogo20(s.id,c.id,dialogo)->>'estado'='resolvido';
    assert pg_temp.dialogo20(s.id,c.id,dialogo)::text not like '%Segredo do posto%';
    assert public.mesa_historico_chat(s.id,c.id,false)::text not like '%7891%';
    reset role;
    assert (select pa from rpg9.fichas where id=f.id)=antes_pa-1;
    select numero into strict numero_efeito from rpg9.efeitos where id=dialogo and not publico;
    assert (select t.resultado->>'sucesso' from rpg9.testes_direcionados t where t.id=teste)='false';

    set local role authenticated;
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    begin
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_consultar_efeito',jsonb_build_object('p_numero',numero_efeito));
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'Efeito disponível apenas%'; end;

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.op20(s.id,c.id,'salvar_dialogo',dados||local||jsonb_build_object('id',alternativa,'opcoes','[]'::jsonb));
    perform pg_temp.op20(s.id,c.id,'liberar_dialogo',local||jsonb_build_object('id',alternativa,'revisao',1));
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    perform pg_temp.op20(s.id,c.id,'propor_dialogo',local||jsonb_build_object(
        'id',alternativa,'revisao',2,'ficha_id',f.id,'proposta','Ofereço ajuda no turno de vigia.'));
    begin
        perform pg_temp.op20(s.id,c.id,'arbitrar_dialogo',local||jsonb_build_object('id',alternativa,'revisao',3));
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'Somente o mestre%'; end;
    perform set_config('request.jwt.claim.sub',outro_dono::text,true);
    assert pg_temp.dialogo20(s.id,c.id,alternativa)->>'proposta' is null;
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    assert pg_temp.dialogo20(s.id,c.id,alternativa)->>'proposta'='Ofereço ajuda no turno de vigia.';

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    dados:=local||jsonb_build_object('id',alternativa,'revisao',3,
        'modo','teste','atributo','C','nd',1,'nd_reservada',false,
        'sucesso','{"narrativa":"O NPC aceita a ajuda.","publico":true,"ajustes":{"modificador":{"C":1}},"duracao":2}'::jsonb,
        'falha','{"publico":false}'::jsonb);
    perform pg_temp.op20(s.id,c.id,'arbitrar_dialogo',dados);
    teste:=(pg_temp.dialogo20(s.id,c.id,alternativa)#>>'{teste,id}')::uuid;
    perform pg_temp.op20(s.id,c.id,'cancelar_teste_direcionado',local||jsonb_build_object('id',teste));
    assert pg_temp.dialogo20(s.id,c.id,alternativa)->>'estado'='proposta';
    perform pg_temp.op20(s.id,c.id,'arbitrar_dialogo',dados||'{"revisao":5,"modo":"sucesso","atributo":null,"nd":null}');
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_ambientar','{"acao":"modo","modo":"mapa"}');

    -- Uma terceira escolha cobre a opção preparada direta.
    perform pg_temp.op20(s.id,c.id,'salvar_dialogo',local||jsonb_build_object('id',direto,'npc_id',npc,
        'enunciado','Posso abrir o portão?', 'opcoes',jsonb_build_array(
            (opcoes->1)||'{"nome":"Aceitar passagem","visivel":true}')));
    perform pg_temp.op20(s.id,c.id,'liberar_dialogo',local||jsonb_build_object('id',direto,'revisao',1));
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    perform pg_temp.op20(s.id,c.id,'escolher_dialogo',local||jsonb_build_object('id',direto,
        'revisao',2,'ficha_id',f.id,'opcao_id',oculta));
    assert pg_temp.dialogo20(s.id,c.id,direto)#>>'{resultado,relato}' like '%Aceitar passagem%Sucesso%';
    resultado:=pg_temp.dialogo20(s.id,c.id,alternativa)->'resultado';
    assert resultado->>'relato' like '%O NPC aceita a ajuda.%';
    assert public.mesa_historico_chat(s.id,c.id,false)::text like '%O NPC aceita a ajuda.%';
    assert public.mesa_historico_chat(s.id,c.id,false)::text not like '%Segredo do posto%';
    assert (public.rpg9_na_cena(s.id,null,'rpg9_cena','{}')->'dialogos') is null;
    reset role;
    assert (select count(*) from rpg9.efeitos where id in (alternativa,dialogo))=2;
end
$teste$;

rollback;
