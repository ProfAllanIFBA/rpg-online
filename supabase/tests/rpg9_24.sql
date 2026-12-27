-- Depois do piloto 24. Reverte tudo, inclusive o ensaio com metadados de Storage.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.cena24(s uuid,c uuid) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_cena','{}')
$$;
create function pg_temp.acao24(s uuid,c uuid,d jsonb) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_explorar',d||jsonb_build_object(
        'origem',e->'atual','revisao',e->'revisao')) from (select pg_temp.cena24(s,c)->'exploracao' e) v
$$;
do $teste$
declare
    s public.salas;
    c rpg9.cenas;
    convidado uuid;
    outro uuid;
    ficha uuid;
    a uuid;
    b uuid;
    z uuid;
    ida uuid;
    volta uuid;
    oculta uuid;
    midia uuid;
    mov jsonb;
    interacao jsonb;
    vista jsonb;
    antes rpg9.posicoes_mundi;
    minuto bigint;
    chegada bigint;
    tab text;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
    select id,dono_id into strict ficha,convidado from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
    select dono_id into strict outro from rpg9.fichas where sala_id=s.id and nome='Allan1';
    select * into strict antes from rpg9.posicoes_mundi where sala_id=s.id;
    minuto:=rpg9.minuto_da_mesa(s.id);
    select max(minuto_chegada) into chegada from rpg9.viagens_mundi where sala_id=s.id;
    select id into strict a from rpg9.ambientes where cena_id=c.id and fundo='arco';
    select id into strict b from rpg9.ambientes where cena_id=c.id and nome='Galeria do vigia' and fundo='galeria';
    select id into strict z from rpg9.ambientes where cena_id=c.id and fundo='cripta';
    select id into strict ida from rpg9.saidas where cena_id=c.id and origem=a and destino=b;
    select id into strict volta from rpg9.saidas where cena_id=c.id and origem=b and destino=a;
    select id into strict oculta from rpg9.saidas where cena_id=c.id and origem=b and destino=z;
    update rpg9.exploracoes set atual=null where cena_id=c.id;
    update rpg9.saidas set visivel=false where cena_id=c.id and id=oculta;
    -- Isolar o ensaio do resultado anterior já registrado no chat do piloto.
    update rpg9.objetos_cena set sucesso=jsonb_build_object('narrativa','Selo do ensaio 24'),resolvido=false where cena_id=c.id and nome='Baú do vigia';
    select jsonb_build_object('p_acao','interagir_objeto','p_dados',jsonb_build_object('cena_id',c.id,
        'sessao_id',c.sessao_id,'id',id,'revisao',revisao,'ficha_id',ficha,'solucao',0))
        into strict interacao from rpg9.objetos_cena where cena_id=c.id and nome='Baú do vigia';
    midia:=public.rpg9_arquivo_ambientacao(s.mestre_id,s.id,c.id,'vista-'||b,'reservar',null,'');
    insert into storage.objects(bucket_id,name) values('rpg9-ambientacao',midia::text);
    perform public.rpg9_arquivo_ambientacao(s.mestre_id,s.id,c.id,'vista-'||b,'confirmar',midia,null);

    set local role authenticated;
    perform set_config('request.jwt.claim.sub',outro::text,true);
    assert public.rpg9_mapa_mundi(s.id)->>'exploracao_id' is null;
    begin perform pg_temp.cena24(s.id,c.id); raise assert_failure;
    exception when no_data_found then null; end;
    perform set_config('request.jwt.claim.sub',convidado::text,true);
    foreach tab in array array['ambientes','saidas','inspecoes','exploracoes','ambientacao_arquivos'] loop
        begin execute format('select * from rpg9.%I',tab); raise assert_failure;
        exception when insufficient_privilege then null; end;
    end loop;
    assert public.rpg9_mapa_mundi(s.id)->>'exploracao_id'=c.id::text;
    assert (pg_temp.cena24(s.id,c.id)#>'{exploracao,ambientes}')='[]';
    perform pg_temp.acao24(s.id,c.id,'{"acao":"entrar"}');
    vista:=pg_temp.cena24(s.id,c.id);
    assert vista#>>'{exploracao,atual}'=a::text and vista::text not like '%Galeria do vigia%';
    assert vista::text not like '%Baú do vigia%' and vista::text not like '%'||b::text||'%';
    begin perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',interacao); raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'O objeto mudou%'; end;
    mov:=jsonb_build_object('acao','seguir','id',ida,'origem',a,'revisao',vista#>'{exploracao,revisao}');
    begin perform public.rpg9_na_cena(s.id,c.id,'rpg9_explorar',mov||jsonb_build_object('origem',b)); raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'A posição%'; end;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_explorar',mov);
    vista:=pg_temp.cena24(s.id,c.id);
    assert vista#>>'{exploracao,atual}'=b::text and vista#>>'{exploracao,pontos,0,nome}'='Fecho de bronze';
    assert vista::text not like '%Cripta azul%' and vista::text not like '%Descer a escadaria%';
    assert vista::text not like '%'||midia::text||'%' and vista::text not like '%'||oculta::text||'%';
    begin perform pg_temp.acao24(s.id,c.id,jsonb_build_object('acao','seguir','id',oculta)); raise assert_failure;
    exception when raise_exception then assert sqlerrm='Caminho indisponível.'; end;
    begin perform pg_temp.acao24(s.id,c.id,jsonb_build_object('acao','redirecionar','id',z)); raise assert_failure;
    exception when insufficient_privilege then null; end;
    begin perform pg_temp.acao24(s.id,c.id,jsonb_build_object('acao','revelar','id',oculta,'visivel',true)); raise assert_failure;
    exception when insufficient_privilege then null; end;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',interacao);
    assert (public.mesa_historico_chat(s.id,c.id,false)->'eventos')::text like '%Selo do ensaio 24%';
    assert (pg_temp.cena24(s.id,c.id)#>>'{objetos,0,resolvido}')::boolean;
    reset role;
    assert public.rpg9_arquivo_ambientacao(convidado,s.id,c.id,null,'ler',midia,null) is null;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_ambientar',jsonb_build_object('acao','midia','id',midia,'mostrar',true));
    assert public.rpg9_arquivo_ambientacao(convidado,s.id,c.id,null,'ler',midia,null)=midia;
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',convidado::text,true);
    perform pg_temp.acao24(s.id,c.id,jsonb_build_object('acao','seguir','id',volta));
    begin perform public.rpg9_na_cena(s.id,c.id,'rpg9_explorar',mov); raise assert_failure;
    exception when raise_exception then assert sqlerrm like 'A exploração mudou%'; end;
    reset role;
    assert public.rpg9_arquivo_ambientacao(convidado,s.id,c.id,null,'ler',midia,null) is null;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_ambientar','{"acao":"modo","modo":"ilustracao"}');
    assert public.rpg9_arquivo_ambientacao(convidado,s.id,c.id,null,'ler',midia,null) is null;
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_ambientar','{"acao":"modo","modo":"mapa"}');
    perform pg_temp.acao24(s.id,c.id,'{"acao":"ativar"}');
    perform pg_temp.acao24(s.id,c.id,jsonb_build_object('acao','redirecionar','id',b));
    perform pg_temp.acao24(s.id,c.id,jsonb_build_object('acao','revelar','id',oculta,'visivel',true));
    perform set_config('request.jwt.claim.sub',convidado::text,true);
    assert jsonb_array_length(pg_temp.cena24(s.id,c.id)#>'{exploracao,saidas}')=2;
    perform pg_temp.acao24(s.id,c.id,jsonb_build_object('acao','seguir','id',oculta));
    assert pg_temp.cena24(s.id,c.id)#>>'{exploracao,atual}'=z::text;
    -- Uma segunda conta da sala que se juntar à cena recebe só o resumo.
    insert into rpg9.elenco(sala_id,cena_id,ficha_id,x,y)
        select s.id,c.id,id,1500,2000 from rpg9.fichas where sala_id=s.id and nome='Allan1';
    perform set_config('request.jwt.claim.sub',outro::text,true);
    assert (public.mesa_historico_chat(s.id,c.id,false)->'eventos')::text like '%Interação bem-sucedida%';
    assert (public.mesa_historico_chat(s.id,c.id,false)->'eventos')::text not like '%Selo do ensaio 24%';
    perform set_config('request.jwt.claim.sub',convidado::text,true);
    update rpg9.elenco set participa=false where cena_id=c.id and ficha_id=ficha;
    begin perform public.rpg9_na_cena(s.id,c.id,'rpg9_explorar',mov); raise assert_failure;
    exception when no_data_found then null; end;
    assert (select p=antes from rpg9.posicoes_mundi p where sala_id=s.id);
    assert minuto=rpg9.minuto_da_mesa(s.id) and chegada=(select max(minuto_chegada) from rpg9.viagens_mundi where sala_id=s.id);
end $teste$;
rollback;
