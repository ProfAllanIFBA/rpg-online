-- Execute depois do piloto 25. O elenco, os dados do teste e as concessões são revertidos.
begin;
set local plpgsql.check_asserts=on;

create function pg_temp.cena25(s uuid,c uuid) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_cena','{}')
$$;
create function pg_temp.investigar25(s uuid,c uuid,d jsonb) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_investigar',d||jsonb_build_object('id',coalesce(d->>'id',gen_random_uuid()::text)))
$$;
create function pg_temp.explorar25(s uuid,c uuid,d jsonb) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_explorar',d||jsonb_build_object('origem',e->'atual','revisao',e->'revisao'))
    from (select pg_temp.cena25(s,c)->'exploracao' e) v
$$;
create function pg_temp.nega25(s uuid,c uuid,acao text,d jsonb,estado text,texto text) returns void
language plpgsql as $$
begin
    perform public.rpg9_na_cena(s,c,acao,d);
    raise assert_failure using message='Operação indevidamente autorizada: '||acao;
exception
    when others then
        if sqlstate is distinct from estado or sqlerrm not like texto then raise; end if;
end $$;

do $teste$
declare
    s public.salas;
    c rpg9.cenas;
    f rpg9.fichas;
    outro rpg9.fichas;
    porta rpg9.segredos;
    cofre rpg9.segredos;
    sinal rpg9.segredos;
    atrio uuid;
    cripta uuid;
    galeria uuid;
    midia uuid;
    ponto uuid:=gen_random_uuid();
    teste uuid:=gen_random_uuid();
    proposta uuid:=gen_random_uuid();
    repetir uuid:=gen_random_uuid();
    busca jsonb;
    vista jsonb;
    operacao jsonb;
    caminho jsonb;
    campos jsonb;
    tab text;
    anterior uuid;
    reserva uuid;
    minuto bigint;
    localidade uuid;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
    select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11' and tipo='jogador';
    select * into strict outro from rpg9.fichas where sala_id=s.id and nome='Allan2' and tipo='jogador';
    assert f.dono_id<>outro.dono_id and outro.dono_id<>s.mestre_id;
    select id into strict atrio from rpg9.ambientes where cena_id=c.id and nome='Átrio das tochas';
    select id into strict cripta from rpg9.ambientes where cena_id=c.id and nome='Cripta azul';
    select id into strict galeria from rpg9.ambientes where cena_id=c.id and nome='Galeria do vigia';
    select k.* into strict porta from rpg9.segredos k join rpg9.saidas a on a.id=k.saida_id and a.cena_id=k.cena_id
        where k.cena_id=c.id and a.nome='Porta secreta do átrio';
    select k.* into strict cofre from rpg9.segredos k join rpg9.objetos_cena o on o.id=k.objeto_id
        where k.cena_id=c.id and o.nome='Cofre do alojamento';
    select * into strict sinal from rpg9.segredos where cena_id=c.id and nome='O sinal da antiga guarda';
    select local_id into strict localidade from rpg9.posicoes_mundi where sala_id=s.id;
    minuto:=rpg9.minuto_da_mesa(s.id);

    insert into rpg9.elenco(sala_id,cena_id,ficha_id,x,y) values (s.id,c.id,outro.id,1500,2000)
        on conflict (cena_id,ficha_id) do update set participa=true;
    -- Isolar o histórico das três regras sob identificadores temporários.
    -- As linhas originais voltam aos respectivos segredos com o ROLLBACK.
    foreach anterior in array array[porta.id,cofre.id,sinal.id] loop
        reserva:=gen_random_uuid();
        insert into rpg9.segredos(cena_id,id,tipo,nome,descricao,metodo,publico,ambiente_id)
            values(c.id,reserva,'informacao','Ensaio 25','Registro temporário','manual','individual',galeria);
        update rpg9.descobertas set segredo_id=reserva where cena_id=c.id and segredo_id=anterior;
        update rpg9.avaliacoes_segredo set segredo_id=reserva where cena_id=c.id and segredo_id=anterior;
    end loop;
    update rpg9.exploracoes set atual=atrio where cena_id=c.id;
    update rpg9.ambientacoes set modo='exploracao' where cena_id=c.id;

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    midia:=public.rpg9_arquivo_ambientacao(s.mestre_id,s.id,c.id,'vista-'||cripta,'reservar',
        (select id from rpg9.ambientacao_arquivos where cena_id=c.id and slot='vista-'||cripta and estado='ativa'),'');
    insert into storage.objects(bucket_id,name) values('rpg9-ambientacao',midia::text);
    perform public.rpg9_arquivo_ambientacao(s.mestre_id,s.id,c.id,'vista-'||cripta,'confirmar',midia,null);
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_ambientar',jsonb_build_object('acao','midia','id',midia,'mostrar',true));
    assert public.rpg9_arquivo_ambientacao(f.dono_id,s.id,c.id,null,'ler',midia,null) is null;
    assert public.rpg9_arquivo_ambientacao(outro.dono_id,s.id,c.id,null,'ler',midia,null) is null;

    campos:=jsonb_build_object('segredo_id',porta.id,'metodo','percepcao','publico','grupo','atributo','P','nd',9999);
    perform pg_temp.investigar25(s.id,c.id,campos||'{"acao":"atualizar_regra"}');
    perform pg_temp.explorar25(s.id,c.id,jsonb_build_object('acao','ponto','id',ponto,'ambiente',atrio,
        'nome','Marca reservada 25','descricao','Risco de teste privado','x',32,'y',45,
        'segredo','{"metodo":"manual","publico":"individual"}'::jsonb));
    perform pg_temp.investigar25(s.id,c.id,jsonb_build_object('acao','atualizar_regra','segredo_id',cofre.id,
        'metodo','percepcao','publico','grupo','carta_id',cofre.carta_id,'atributo','P','nd',1));
    busca:=jsonb_build_object('acao','buscar','metodo','percepcao','origem',atrio,'em_exploracao',true);
    operacao:=jsonb_build_object('p_acao','interagir_objeto','p_dados',jsonb_build_object(
        'id',cofre.id,'cena_id',c.id,'sessao_id',c.sessao_id,'ficha_id',f.id,'revisao',1,'solucao',0));
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',outro.dono_id::text,true);
    vista:=pg_temp.cena25(s.id,c.id);
    assert vista::text not like '%Porta secreta do átrio%' and vista::text not like '%Cofre do alojamento%'
        and vista::text not like '%Nicho coberto%' and vista::text not like '%Marca reservada 25%'
        and vista::text not like '%O sinal da antiga guarda%' and vista::text not like '%'||midia::text||'%';
    assert vista::text like '%Avançar pelo arco%' and vista::text like '%Pedra do arco%';
    assert not exists(select from storage.objects where bucket_id='rpg9-ambientacao' and name=midia::text);
    foreach tab in array array['segredos','descobertas','investigacoes','avaliacoes_segredo','saidas','inspecoes','objetos_cena'] loop
        begin execute format('select * from rpg9.%I',tab); raise assert_failure;
        exception when insufficient_privilege then null; end;
    end loop;
    perform pg_temp.nega25(s.id,c.id,'rpg9_investigar',busca||jsonb_build_object('id',gen_random_uuid(),'ficha_id',f.id),'42501','Tentativa indisponível%');
    perform pg_temp.nega25(s.id,c.id,'rpg9_investigar',jsonb_build_object('id',gen_random_uuid(),'acao','revelar_grupo','segredo_id',porta.id),'42501','%');
    perform pg_temp.investigar25(s.id,c.id,busca||jsonb_build_object('ficha_id',outro.id));
    vista:=pg_temp.cena25(s.id,c.id);
    assert vista#>>'{segredos,investigacoes,0,resultado,encontrou}'='false'
        and vista::text not like '%Cofre do alojamento%' and vista::text not like '%Porta secreta do átrio%';

    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    perform pg_temp.nega25(s.id,c.id,'rpg9_operar',operacao,'P0001','O objeto mudou%');
    perform pg_temp.nega25(s.id,c.id,'rpg9_investigar',busca||jsonb_build_object('id',gen_random_uuid(),'ficha_id',f.id,'origem',galeria),
        'P0001','A posição do grupo mudou%');
    perform pg_temp.investigar25(s.id,c.id,busca||jsonb_build_object('ficha_id',f.id,'id',repetir));
    perform pg_temp.investigar25(s.id,c.id,busca||jsonb_build_object('ficha_id',f.id,'id',repetir));
    vista:=pg_temp.cena25(s.id,c.id);
    assert jsonb_array_length(vista#>'{segredos,investigacoes}')>=1
        and (select count(*) from jsonb_array_elements(vista#>'{segredos,investigacoes}') h where h->>'id'=repetir::text)=1;
    assert vista::text like '%Cofre do alojamento%' and vista::text like '%Nicho coberto%'
        and vista::text not like '%Porta secreta do átrio%';

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.investigar25(s.id,c.id,campos||'{"acao":"atualizar_regra","nd":1,"publico":"individual"}');
    perform pg_temp.investigar25(s.id,c.id,jsonb_build_object('acao','revelar_ficha','segredo_id',ponto,'ficha_id',f.id));
    perform pg_temp.investigar25(s.id,c.id,busca||jsonb_build_object('acao','dirigir','id',teste,
        'segredo_id',sinal.id,'ficha_id',f.id,'metodo','conhecimento','atributo','I','nd',1));
    reset role;
    update rpg9.mesas set faces_dado=7 where sala_id=s.id;
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
    perform pg_temp.investigar25(s.id,c.id,busca||jsonb_build_object('ficha_id',f.id));
    vista:=pg_temp.cena25(s.id,c.id);
    assert (vista#>'{exploracao,saidas}') @> jsonb_build_array(jsonb_build_object('id',porta.id,'particular',true));
    assert vista::text like '%Marca reservada 25%' and vista::text not like '%Cripta azul%';
    caminho:=jsonb_build_object('acao','seguir','id',porta.id,'origem',atrio,'revisao',vista#>'{exploracao,revisao}');
    perform pg_temp.nega25(s.id,c.id,'rpg9_explorar',caminho,'P0001','Caminho indisponível.');
    perform pg_temp.investigar25(s.id,c.id,jsonb_build_object('acao','rolar','id',teste));
    perform pg_temp.investigar25(s.id,c.id,jsonb_build_object('acao','rolar','id',teste));
    vista:=pg_temp.cena25(s.id,c.id);
    assert vista::text like '%O sinal da antiga guarda%'
        and (vista#>'{segredos,investigacoes}') @> jsonb_build_array(jsonb_build_object(
            'id',teste,'pode_rolar',true,'resultado',jsonb_build_object('faces',20,'encontrou',true)));
    assert (public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}')#>'{investigacao,investigacoes}')::text like '%'||teste::text||'%';
    assert (public.mesa_historico_chat(s.id,c.id,false)->'eventos')::text not like '%O sinal da antiga guarda%';
    perform pg_temp.investigar25(s.id,c.id,busca||jsonb_build_object('id',proposta,'acao','propor',
        'ficha_id',f.id,'proposta','Examinar os riscos de perto'));

    perform set_config('request.jwt.claim.sub',outro.dono_id::text,true);
    vista:=pg_temp.cena25(s.id,c.id);
    assert vista::text like '%Cofre do alojamento%' and vista::text not like '%O sinal da antiga guarda%'
        and vista::text not like '%Marca reservada 25%' and vista::text not like '%Porta secreta do átrio%'
        and vista::text not like '%Examinar os riscos de perto%' and vista::text not like '%'||teste::text||'%';
    perform pg_temp.nega25(s.id,c.id,'rpg9_investigar',jsonb_build_object('id',teste,'acao','rolar'),'42501','Tentativa indisponível%');
    perform pg_temp.nega25(s.id,c.id,'rpg9_explorar',caminho,'P0001','Caminho indisponível.');

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.investigar25(s.id,c.id,jsonb_build_object('acao','arbitrar','id',proposta,'proposta','O risco é recente.'));
    perform pg_temp.investigar25(s.id,c.id,jsonb_build_object('acao','revelar_grupo','segredo_id',porta.id));
    perform pg_temp.investigar25(s.id,c.id,jsonb_build_object('acao','revelar_grupo','segredo_id',porta.id));
    perform pg_temp.investigar25(s.id,c.id,jsonb_build_object('acao','revelar_grupo','segredo_id',sinal.id));

    perform set_config('request.jwt.claim.sub',outro.dono_id::text,true);
    vista:=pg_temp.cena25(s.id,c.id);
    assert vista::text like '%O sinal da antiga guarda%' and vista::text like '%Porta secreta do átrio%'
        and vista::text not like '%O risco é recente.%' and vista::text not like '%'||teste::text||'%';
    assert (vista#>'{exploracao,saidas}') @> jsonb_build_array(jsonb_build_object('id',porta.id,'particular',false));
    perform pg_temp.explorar25(s.id,c.id,jsonb_build_object('acao','seguir','id',porta.id));
    vista:=pg_temp.cena25(s.id,c.id);
    assert vista#>>'{exploracao,atual}'=cripta::text and vista::text like '%'||midia::text||'%';
    assert vista::text not like '%O sinal da antiga guarda%' and vista::text not like '%Cofre do alojamento%';
    reset role;
    assert public.rpg9_arquivo_ambientacao(outro.dono_id,s.id,c.id,null,'ler',midia,null)=midia;
    assert (select count(*)=1 from rpg9.descobertas where cena_id=c.id and segredo_id=porta.id and ficha_id is null);
    assert rpg9.minuto_da_mesa(s.id)=minuto and (select local_id=localidade from rpg9.posicoes_mundi where sala_id=s.id);
end $teste$;
rollback;
