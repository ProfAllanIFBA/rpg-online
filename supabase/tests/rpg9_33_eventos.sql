-- Variante integrativa da suíte 21: confirma XP através de diálogo/objeto reais. Reverte o ensaio.
begin;
set local plpgsql.check_asserts=on;

create function pg_temp.cena21(s uuid,c uuid,acao text,dados jsonb) returns jsonb
language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',acao,'p_dados',dados))
$$;

create function pg_temp.editar21(s uuid,entrada uuid,acao text,revisao integer,dados jsonb) returns void
language sql as $$
    select public.rpg9_alterar_diario(s,acao,dados||jsonb_build_object('id',entrada,'revisao',revisao))
$$;

create function pg_temp.ler21(s uuid,entrada uuid) returns jsonb
language sql as $$select public.rpg9_diario(s,entrada)->'entradas'->0$$;

do $teste$
declare
    s public.salas;
    forasteira uuid;
    c rpg9.cenas;
    f rpg9.fichas;
    npc uuid;
    carta uuid;
    antes integer;
    xp_antes integer;
    dialogo uuid:=gen_random_uuid();
    opcao uuid:=gen_random_uuid();
    objeto uuid:=gen_random_uuid();
    primeiro uuid:=gen_random_uuid();
    segundo uuid:=gen_random_uuid();
    oculto uuid:=gen_random_uuid();
    anotacao uuid:=gen_random_uuid();
    teste uuid;
    contexto jsonb;
    opcoes jsonb;
    config jsonb;
    dados jsonb;
    ver jsonb;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 19 · Pátio ao anoitecer';
    select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
    -- A ficha pode ter seguido para a fortaleza depois da instalação do piloto.
    update rpg9.elenco e set participa=false,visivel=false from rpg9.cenas aberta
    where aberta.id=e.cena_id and aberta.sala_id=s.id and aberta.estado='aberta'
        and e.ficha_id=f.id and e.cena_id<>c.id and e.participa;
    insert into rpg9.elenco(sala_id,cena_id,ficha_id,x,y,participa,visivel) values(s.id,c.id,f.id,5000,5000,true,true)
        on conflict (cena_id,ficha_id) do update set participa=true,visivel=true;
    select id into strict npc from rpg9.fichas where sala_id=s.id and nome='Mercadora Lia · Etapa 20';
    select id into strict carta from rpg9.cartas where sala_id=s.id and nome='Chave de bronze · Etapa 11';
    select id into strict forasteira from public.salas x where x.modo='rpg9' and x.id<>s.id
        and not exists(select from public.participantes p where p.sala_id=x.id and p.usuario_id=f.dono_id) limit 1;
    select coalesce(sum(quantidade),0) into antes from rpg9.vinculos where ficha_id=f.id and carta_id=carta;
    select coalesce((select xp from rpg9.xp_saldos where sala_id=s.id and ficha_id=f.id),0) into xp_antes;
    contexto:=jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id);
    config:='{"tipo":"principal","meta":1}';
    opcoes:=jsonb_build_array(jsonb_build_object('id',opcao,'nome','Negociar o salvo-conduto',
        'pa',0,'visivel',true,'nd_reservada',true,'atributo','C','nd',1,
        'sucesso','{"publico":true,"narrativa":"Salvo-conduto confirmado."}'::jsonb,
        'falha','{"publico":false}'::jsonb));
    -- Garante sucesso com qualquer face e isola mudanças de expressão experimental neste ensaio.
    update rpg9.fichas set atuais=jsonb_set(atuais,'{C}','50') where id=f.id;

    set local role authenticated;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.cena21(s.id,c.id,'salvar_dialogo',contexto||jsonb_build_object(
        'id',dialogo,'npc_id',npc,'enunciado','Quem vai negociar o salvo-conduto?','opcoes',opcoes));
    perform pg_temp.cena21(s.id,c.id,'liberar_dialogo',contexto||jsonb_build_object('id',dialogo,'revisao',1));
    perform pg_temp.cena21(s.id,c.id,'salvar_objeto',contexto||jsonb_build_object('id',objeto)
        ||'{"nome":"Balcão do posto","tipo":"bau","x":6000,"y":3500,"raio":0,
            "solucoes":[{"nome":"Consultar o registro","atributo":"C","nd":1}],
            "sucesso":{"narrativa":"Registro conferido."},"falha":{},"itens":[]}'::jsonb);
    perform pg_temp.editar21(s.id,segundo,'salvar',null,config||jsonb_build_object(
        'tipo','secundario','meta',2,'titulo','Conferir o posto','fonte_tipo','objeto','fonte_id',objeto,'desfecho',true));
    perform pg_temp.editar21(s.id,primeiro,'salvar',null,config||jsonb_build_object(
        'titulo','Negociar com Lia','requisitos','Senha reservada 21',
        'proximo_id',segundo,'fonte_tipo','dialogo','fonte_id',dialogo,'opcao_id',opcao,'desfecho',true,
        'itens',jsonb_build_array(jsonb_build_object('carta_id',carta,'quantidade',1))));
    perform pg_temp.editar21(s.id,oculto,'salvar',null,config||jsonb_build_object(
        'titulo','Parede secreta 21','fonte_tipo','dialogo','fonte_id',dialogo,'desfecho',true,
        'itens',jsonb_build_array(jsonb_build_object('carta_id',carta,'quantidade',1))));
    perform pg_temp.editar21(s.id,anotacao,'salvar',null,'{"tipo":"local","titulo":"Posto antigo"}');
    perform pg_temp.editar21(s.id,anotacao,'salvar',1,'{"tipo":"descoberta","titulo":"Marca do posto"}');
    perform pg_temp.editar21(s.id,anotacao,'visibilidade',2,'{"visivel":true}');
    perform pg_temp.editar21(s.id,primeiro,'visibilidade',1,'{"visivel":true}');
    perform public.rpg9_alterar_xp(s.id,'vincular',jsonb_build_object('diario_id',primeiro,'revisao',0,'xp',1,'destinos',jsonb_build_array(f.id)));
    perform public.rpg9_alterar_xp(s.id,'vincular',jsonb_build_object('diario_id',segundo,'revisao',0,'xp',2,'destinos',jsonb_build_array(f.id)));
    perform public.rpg9_alterar_xp(s.id,'vincular',jsonb_build_object('diario_id',oculto,'revisao',0,'xp',3,'destinos',jsonb_build_array(f.id)));

    begin
        perform pg_temp.editar21(s.id,segundo,'salvar',1,config||jsonb_build_object('titulo','Ciclo','proximo_id',primeiro));
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like '%ciclo%'; end;

    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    ver:=pg_temp.ler21(s.id,primeiro);
    assert ver->>'progresso'='0' and ver->'recompensas'='[]' and not ver ?| array['proximo_id','requisitos','itens','fonte_id'];
    assert public.rpg9_diario(s.id,p_catalogo=>null)=public.rpg9_diario(s.id);
    assert pg_temp.ler21(s.id,anotacao)->>'tipo'='descoberta';
    begin
        perform pg_temp.ler21(s.id,segundo);
        raise assert_failure;
    exception when no_data_found then null; end;
    begin
        perform public.rpg9_diario(s.id,p_catalogo=>true);
        raise assert_failure;
    exception when insufficient_privilege then null; end;
    begin
        perform pg_temp.editar21(s.id,primeiro,'progresso',2,'{"progresso":1}');
        raise assert_failure;
    exception when insufficient_privilege then null; end;
    begin
        perform public.rpg9_diario(forasteira);
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like '%não pertence%'; end;
    begin
        perform 1 from rpg9.diario where id=oculto;
        raise assert_failure;
    exception when insufficient_privilege then null; end;

    dados:=contexto||jsonb_build_object('id',dialogo,'revisao',2,'opcao_id',opcao,'ficha_id',f.id);
    perform pg_temp.cena21(s.id,c.id,'escolher_dialogo',dados);
    assert pg_temp.ler21(s.id,primeiro)->>'progresso'='0';
    select (valor#>>'{teste,id}')::uuid into strict teste
    from jsonb_array_elements(public.rpg9_na_cena(s.id,c.id,'rpg9_cena','{}')->'dialogos') valor
    where valor->>'id'=dialogo::text;
    perform pg_temp.cena21(s.id,c.id,'rolar_teste_direcionado',contexto||jsonb_build_object('id',teste));
    perform pg_temp.cena21(s.id,c.id,'rolar_teste_direcionado',contexto||jsonb_build_object('id',teste));

    ver:=pg_temp.ler21(s.id,primeiro);
    assert ver->>'progresso'='1' and ver->>'entregue_em' is not null and jsonb_array_length(ver->'historico')=1;
    assert ver->'recompensas'='[]';
    assert pg_temp.ler21(s.id,segundo)->>'progresso'='0';
    assert public.mesa_exportar_campanha(s.id)->'diario'=public.rpg9_diario(s.id)->'entradas';
    begin
        perform pg_temp.ler21(s.id,oculto);
        raise assert_failure;
    exception when no_data_found then null; end;

    reset role;
    assert (select quantidade from rpg9.vinculos where ficha_id=f.id and carta_id=carta)=antes+1;
    assert (select xp from rpg9.xp_saldos where sala_id=s.id and ficha_id=f.id)=xp_antes+1;
    assert (select count(*) from rpg9.xp_lotes where sala_id=s.id and diario_id=primeiro)=1;
    assert not exists(select from rpg9.xp_lotes where sala_id=s.id and diario_id=oculto);

    assert (select concluido_em is not null and not visivel and entregue_em is null from rpg9.diario
        where sala_id=s.id and id=oculto);
    assert not exists(select from public.eventos where sala=s.id::text and
        (conteudo like '%Senha reservada 21%' or conteudo like '%Parede secreta 21%'));

    set local role authenticated;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.editar21(s.id,segundo,'progresso',2,'{"progresso":1}');
    begin
        perform pg_temp.editar21(s.id,segundo,'progresso',2,'{"progresso":1}');
        raise assert_failure;
    exception when no_data_found then null; end;
    perform pg_temp.cena21(s.id,c.id,'improvisar_objeto',contexto||jsonb_build_object(
        'id',objeto,'revisao',1,'ficha_id',f.id,'desfecho','falha','improviso','{"nome":"Testar sem registro"}'::jsonb));
    assert pg_temp.ler21(s.id,segundo)->>'progresso'='1';

    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    dados:=contexto||jsonb_build_object('id',objeto,'revisao',2,'ficha_id',f.id,'solucao',0);
    perform pg_temp.cena21(s.id,c.id,'interagir_objeto',dados);
    assert pg_temp.ler21(s.id,segundo)->>'progresso'='1';
    reset role;
    select teste_id into strict teste from rpg9.objetos_cena where id=objeto;
    set local role authenticated;
    perform pg_temp.cena21(s.id,c.id,'rolar_teste_direcionado',contexto||jsonb_build_object('id',teste));
    assert pg_temp.ler21(s.id,segundo)->>'progresso'='2';
    assert jsonb_array_length(pg_temp.ler21(s.id,segundo)->'historico')=2;
    perform public.rpg9_na_cena(s.id,null,'estado_da_mesa','{}');
    assert pg_temp.ler21(s.id,segundo)->>'concluido_em' is not null;
    assert pg_temp.ler21(s.id,primeiro)=ver;

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.editar21(s.id,anotacao,'visibilidade',3,'{"visivel":false}');
    assert pg_temp.ler21(s.id,anotacao)->>'visivel'='false';
    begin
        perform pg_temp.editar21(s.id,primeiro,'recompensa',(pg_temp.ler21(s.id,primeiro)->>'revisao')::int,
            jsonb_build_object('destino_id',f.id));
        raise assert_failure;
    exception when raise_exception then assert sqlerrm like '%não pôde ser entregue%'; end;
    perform pg_temp.editar21(s.id,oculto,'visibilidade',2,'{"visivel":true}');
    assert pg_temp.ler21(s.id,oculto)->>'entregue_em' is not null;
    reset role;
    assert (select quantidade from rpg9.vinculos where ficha_id=f.id and carta_id=carta)=antes+2;
    assert (select xp from rpg9.xp_saldos where sala_id=s.id and ficha_id=f.id)=xp_antes+6;
    assert (select count(*) from rpg9.xp_lotes where sala_id=s.id and diario_id in(primeiro,segundo,oculto))=3;
end
$teste$;
rollback;
