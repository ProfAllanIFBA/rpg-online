-- O padrão é reverter. Para a demonstração, habilitar rpg9.piloto15='sim'
-- e trocar rollback por commit uma vez. Reutiliza o elenco e a imagem da Etapa 14.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.jogar15(s uuid,c uuid,a text,d jsonb) returns jsonb language sql as $$
    select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;
do $teste$
declare
    s public.salas; c rpg9.cenas; j rpg9.fichas; outro rpg9.fichas; npc uuid;
    h rpg9.cartas; raca uuid; vis uuid; sig uuid; carta rpg9.cartas;
    e jsonb; d jsonb; ficha jsonb; uso jsonb; evento text; saldo int; dados jsonb;
    publica uuid:=gen_random_uuid(); privada uuid:=gen_random_uuid(); numero int;
    ausente uuid; estrangeira uuid; antiga uuid; externa uuid; campo text; usuario uuid; protegido uuid;
    piloto boolean:=coalesce(current_setting('rpg9.piloto15',true)='sim',false);
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
    perform pg_advisory_xact_lock(hashtextextended(s.id::text,704));
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 12 · Pátio de treino' and estado='aberta';
    select * into strict j from rpg9.fichas where sala_id=s.id and nome='Allan1' and tipo='jogador';
    select * into strict outro from rpg9.fichas where sala_id=s.id and nome='Allan2' and tipo='jogador';
    assert j.dono_id<>outro.dono_id and outro.dono_id<>s.mestre_id;
    select f.dono_id into strict ausente from rpg9.fichas f join public.participantes p on p.usuario_id=f.dono_id and p.sala_id=f.sala_id
        where f.sala_id=s.id and f.dono_id not in (s.mestre_id,j.dono_id,outro.dono_id)
            and not exists(select from rpg9.elenco x where x.cena_id=c.id and x.ficha_id=f.id and x.participa) limit 1;
    select a.id into strict estrangeira from public.salas a where a.id<>s.id and a.modo='rpg9'
        and not exists(select from public.participantes p where p.sala_id=a.id and p.usuario_id=outro.dono_id) limit 1;
    select id into antiga from rpg9.cenas where sala_id=s.id and estado='encerrada' limit 1;
    select id into externa from rpg9.cenas where sala_id<>s.id limit 1;
    select * into strict h from rpg9.cartas where sala_id=s.id and codigo='rpg9-lab04-postura';
    select id into strict raca from rpg9.cartas where sala_id=s.id and nome='Raça de prova Etapa 09';
    select * into strict carta from rpg9.cartas where sala_id=s.id and nome='Passo de treino · Etapa 14';
    if piloto and exists(select from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 15') then
        raise exception 'Demonstração já instalada.';
    end if;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    npc:=(public.rpg9_operar(s.id,'ficha','{"tipo":"npc","nome":"Personagem Etapa 15","nivel":1,
        "atributos":{"F":3,"A":2,"V":2,"I":2,"P":2,"D":2,"E":2,"C":2,"S":2},"atuais":{"F":1},
        "forcas":{"FV":{"atual":7,"limite":12}},"pa_turno":10,"notas":"Anotação de controle 15"}')->>'id')::uuid;
    perform public.rpg9_operar(s.id,'vinculo_estrutural',jsonb_build_object('ficha_id',npc,'raca_id',raca,
        'arquetipo_id',h.origem_estrutural,'revisao',(select revisao from rpg9.fichas where id=npc)));
    dados:=jsonb_build_object('pa',1,'limite_uso','livre','tipo','Técnica','imagem',carta.imagem,'miniatura',carta.miniatura,
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',npc,'estado','disponivel')));
    vis:=(public.rpg9_operar(s.id,'carta',dados||'{"nome":"Sinal de treino · Etapa 15","texto":"Erga a mão para indicar uma pausa."}')->>'id')::uuid;
    sig:=(public.rpg9_operar(s.id,'carta',dados||'{"nome":"Código interno 15","texto":"Instrução reservada 15"}')->>'id')::uuid;
    foreach usuario in array array[vis,sig] loop
        perform public.rpg9_operar(s.id,'vinculo',jsonb_build_object('ficha_id',npc,'carta_id',usuario,'movimento','preparar'));
    end loop;
    perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',c.id,'revisao',c.revisao,'estado','aberta','nome',c.nome,
        'fichas',(select jsonb_agg(ficha_id) from rpg9.elenco where cena_id=c.id and participa)||to_jsonb(npc)));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover',
        'p_dados',jsonb_build_object('id',npc,'x',2600,'y',3150)));
    d:=jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id,'turno',c.turno,'ficha_id',npc,
        'cena_acoes',(select cena_acoes from rpg9.mesas where sala_id=s.id));
    perform pg_temp.jogar15(s.id,c.id,'efeito',jsonb_build_object('id',privada,'titulo','Restrição interna 15',
        'restricoes','{"movimento":true}'::jsonb,'publico',false,'alvos',jsonb_build_array(npc)));
    select numero_e.numero into numero from rpg9.efeitos numero_e where id=privada;
    foreach usuario in array array[vis,sig] loop
        if usuario=sig then
            perform pg_temp.jogar15(s.id,c.id,'visibilidade_ficha',d||'{"campo":"usos","mostrar":false,"revisao":0}');
        end if;
        uso:=d||jsonb_build_object('revisao',(select revisao from rpg9.fichas where id=npc),
            'acoes',jsonb_build_array(jsonb_build_object('id',usuario,'revisao',(select revisao from rpg9.cartas where id=usuario),'rolar',false)));
        e:=pg_temp.jogar15(s.id,c.id,'usar_cartas',uso);
        if usuario=vis then evento:=e#>>'{evento,id}'; end if;
    end loop;
    assert evento is not null;
    perform pg_temp.jogar15(s.id,c.id,'efeito',jsonb_build_object('id',publica,'titulo','Faixa de treino','texto','Um sinal visível no braço.',
        'publico',true,'alvos',jsonb_build_array(npc),'restricoes',case when piloto then '{}'::jsonb else jsonb_build_object('cartas',jsonb_build_array(sig)) end));

    perform pg_temp.jogar15(s.id,c.id,'visibilidade_ficha',d||'{"campo":"usos","mostrar":true,"revisao":1}');
    select pa into saldo from rpg9.fichas where id=npc;
    set local role authenticated;
    e:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
    assert e::text like '%Restrição interna 15%' and e::text like '%Anotação de controle 15%';
    assert e->'consultas'->npc::text->>'revisao'='2';
    begin
        perform pg_temp.jogar15(s.id,c.id,'visibilidade_ficha',d||'{"campo":"reservas","mostrar":true,"revisao":1}');
        assert false,'Revisão concorrente aceita';
    exception when raise_exception then null; end;
    perform set_config('request.jwt.claim.sub',ausente::text,true);
    begin perform public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}'); assert false;
    exception when no_data_found then null; end;
    begin perform public.mesa_historico_chat(s.id,c.id,false); assert false;
    exception when raise_exception then null; end;
    perform set_config('request.jwt.claim.sub',outro.dono_id::text,true);
    begin perform public.estado_da_mesa(estrangeira); assert false;
    exception when raise_exception then null; end;
    foreach usuario in array array[j.dono_id,outro.dono_id] loop
        perform set_config('request.jwt.claim.sub',usuario::text,true);
        e:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
        assert e->'consultas'->npc::text=jsonb_build_object('id',npc,'estado','Ferido');
        assert e->'cartas_no_chat'->evento->'cartas'=to_jsonb(array[vis]);
        assert e::text not like '%Anotação de controle 15%' and e::text not like '%Código interno 15%' and position(sig::text in e::text)=0;
        assert e::text not like '%Restrição interna 15%' and e::text like '%Faixa de treino%';
        assert exists(select from jsonb_array_elements(e->'fichas') x where x->>'dono_id'=usuario::text and x ?& array['forcas','atributos','atuais']);
        assert not exists(select from jsonb_array_elements(e->'fichas') x where x->>'dono_id' is distinct from usuario::text);
        assert not (e->'consultas'->(case when usuario=j.dono_id then outro.id else j.id end)::text ?| array['atributos','forcas','notas']);
        assert public.rpg9_na_cena(s.id,c.id,'rpg9_miniaturas_cena',jsonb_build_object('p_cartas',array[vis,sig]))=jsonb_build_object(vis,carta.miniatura);
        assert public.rpg9_na_cena(s.id,c.id,'rpg9_carta',jsonb_build_object('p_carta',vis))->>'texto' like 'Erga%';
        assert not exists(select from public.eventos where sala=s.id::text and tipo='dado');
        assert public.mesa_historico_chat(s.id,c.id,false)::text not like '%Código interno 15%';
        begin perform public.rpg9_na_cena(s.id,c.id,'rpg9_consultar_efeito',jsonb_build_object('p_numero',numero)); assert false;
        exception when raise_exception then null; end;
        begin perform pg_temp.jogar15(s.id,c.id,'visibilidade_ficha',d||'{"campo":"reservas","mostrar":true,"revisao":2}'); assert false;
        exception when raise_exception then null; end;
        begin perform public.rpg9_na_cena(s.id,c.id,'rpg9_carta',jsonb_build_object('p_carta',sig)); assert false;
        exception when raise_exception then null; end;
        begin perform public.rpg9_na_cena(s.id,antiga,'estado_da_mesa','{}'); assert false;
        exception when no_data_found then null; end;
        begin perform public.rpg9_na_cena(s.id,coalesce(externa,gen_random_uuid()),'rpg9_cena','{}'); assert false;
        exception when no_data_found then null; end;
        assert not (public.rpg9_estado(s.id)->'consultas' ? npc::text);
    end loop;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    foreach campo in array array['reservas','atributos','estruturas'] loop
        perform pg_temp.jogar15(s.id,c.id,'visibilidade_ficha',d||jsonb_build_object('campo',campo,'mostrar',true,
            'revisao',public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}')->'consultas'->npc::text->'revisao'));
    end loop;
    perform pg_temp.jogar15(s.id,c.id,'visibilidade_efeito',jsonb_build_object('id',privada,'publico',true));
    perform set_config('request.jwt.claim.sub',j.dono_id::text,true);
    e:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
    ficha:=e->'consultas'->npc::text;
    assert ficha#>'{forcas,FV}'='{"atual":7,"maximo":12}' and ficha->'forcas' ?& array['FM','FE'],ficha::text;
    assert ficha#>>'{atributos,F}'='3' and ficha#>>'{atuais,F}'='1';
    assert ficha->>'estado'='Imobilizado' and ficha->>'raca_id'=raca::text;
    assert exists(select from jsonb_array_elements(e->'estruturas') m where m->>'id'=h.origem_estrutural::text
        and m->'habilidades' @> jsonb_build_array(jsonb_build_object('id',h.id,'texto',h.texto)));
    assert public.rpg9_na_cena(s.id,c.id,'rpg9_carta',jsonb_build_object('p_carta',raca)) ? 'efeito_equipado';
    begin perform pg_temp.jogar15(s.id,c.id,'usar_cartas',uso||jsonb_build_object('acoes',jsonb_build_array(jsonb_build_object('id',h.id,'revisao',h.revisao)))); assert false;
    exception when raise_exception then null; end;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.jogar15(s.id,c.id,'ocultar_carta',d||jsonb_build_object('carta_id',vis));
    perform pg_temp.jogar15(s.id,c.id,'visibilidade_efeito',jsonb_build_object('id',privada,'publico',false));
    foreach campo in array array['reservas','atributos','estruturas'] loop
        perform pg_temp.jogar15(s.id,c.id,'visibilidade_ficha',d||jsonb_build_object('campo',campo,'mostrar',false,
            'revisao',public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}')->'consultas'->npc::text->'revisao'));
    end loop;
    perform set_config('request.jwt.claim.sub',outro.dono_id::text,true);
    e:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
    assert e->'consultas'->npc::text=jsonb_build_object('id',npc,'estado','Ferido');
    assert not (e->'cartas_no_chat' ? evento) and position(vis::text in e::text)=0;
    assert public.rpg9_na_cena(s.id,c.id,'rpg9_miniaturas_cena',jsonb_build_object('p_cartas',array[vis,sig]))='{}';
    begin perform public.rpg9_na_cena(s.id,c.id,'rpg9_carta',jsonb_build_object('p_carta',vis)); assert false;
    exception when raise_exception then null; end;
    reset role;
    assert (select pa=saldo from rpg9.fichas where id=npc);
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform pg_temp.jogar15(s.id,c.id,'revelar_carta',d||jsonb_build_object('carta_id',vis));
    if piloto then
        insert into public.eventos(sala,jogador,tipo,conteudo,usuario_id,sessao_rpg9_id)
        select s.id::text,p.nome,'chat',msg,s.mestre_id,chat from public.participantes p cross join
            (values(c.id,'Etapa 15 · Personagem Etapa 15 → Ver condição atual. O convidado vê Ferido. O mestre pode liberar FV, FM e FE em Visibilidade e depois ocultar para voltar a Ferido. Confira também Base e Atual.'),
                (c.id,'Etapa 15 · Ver cartas reveladas mostra Sinal de treino. O mestre pode liberar raça, arquétipo e habilidades para consulta. Ações continuam sob controle do dono e do mestre.'),
                (c.sessao_id,'Etapa 15 · Demonstração de visibilidade no Pátio de treino. Abra as opções do avatar de Personagem Etapa 15.')) roteiro(chat,msg)
        where p.sala_id=s.id and p.usuario_id=s.mestre_id;
    else
        perform pg_temp.jogar15(s.id,c.id,'rolar','{}');
        perform pg_temp.jogar15(s.id,c.id,'rolar',d||'{"atributo":"F"}');
        update rpg9.mesas set modo_monte='mestre' where sala_id=s.id;
        select v.carta_id into strict protegido from rpg9.vinculos v where v.ficha_id=j.id and v.no_monte and not v.descartada
            and not exists(select from rpg9.cartas_em_jogo x where x.cena_id=c.id and x.carta_id=v.carta_id) limit 1;
        perform set_config('request.jwt.claim.sub',j.dono_id::text,true);
        set local role authenticated;
        e:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
        assert not (e->'fichas'->0->'estoque' ? protegido::text);
        begin perform public.rpg9_na_cena(s.id,c.id,'rpg9_carta',jsonb_build_object('p_carta',protegido)); assert false;
        exception when raise_exception then null; end;
        reset role;
    end if;
end $teste$;
rollback;
