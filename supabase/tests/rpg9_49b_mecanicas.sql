-- Cenários reversíveis com as receitas, técnicas e elenco dos pilotos 05/08/29.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.mesa49(s uuid,c uuid,rpc text,args jsonb) returns jsonb language plpgsql as $$
declare p jsonb:=jsonb_build_object('pedido',gen_random_uuid(),'cena_id',c,'sessao_id',rpg9.sessao_ativa(s),
 'rpc',rpc,'args',args,'naturais','[]'::jsonb,'digital',false); r jsonb; k int:=0;
begin
 loop
   r:=public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao','fisico_motor','p_dados',p));
   exit when not (r?'proximo49');
   k:=k+1;
   assert k<=4 and (r#>>'{proximo49,faces}')::int=7;
   p:=jsonb_set(p,'{naturais}',(p->'naturais')||jsonb_build_array((r->'proximo49')||'{"natural":7}'));
 end loop;
 assert public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao','fisico_motor','p_dados',p))=r;
 return jsonb_build_object('resposta',r)||jsonb_build_object('quantidade49',k);
end $$;
create function pg_temp.trabalho_08(ficha uuid, receita uuid, alvo uuid default null)
returns jsonb language sql as $$
    select jsonb_build_object('id',gen_random_uuid(),'ficha_id',f.id,'ficha_revisao',f.revisao,
       'receita_id',r.id,'receita_revisao',r.revisao,'equipamento_id',alvo,
       'cena_id',rpg9.cena_atual(),'sessao_id',rpg9.sessao_ativa(f.sala_id))
    from rpg9.fichas f cross join rpg9.receitas r where f.id=ficha and r.id=receita
$$;
create function pg_temp.pedido_recuperacao(sala uuid, ficha uuid, efeito uuid) returns jsonb
language sql as $$
    select jsonb_build_object('pedido',gen_random_uuid(),'ficha_id',ficha,'efeito_id',e.id,
        'revisao',e.revisao_condicao,'tentativas',rpg9.tentativas_de_escape(efeito,ficha),'turno',m.turno,'turnos_ativos',m.turnos_ativos,
        'cena_id',rpg9.cena_atual(),'sessao_id',rpg9.sessao_ativa(sala))
    from rpg9.efeitos e cross join rpg9.mesa_da_cena(sala) m where e.id=efeito
$$;

create function pg_temp.condicao(sala uuid, nome text, alvos uuid[], nd int, limite int,
    tipo text default 'imobilizacao', ajuda boolean default true, publico boolean default true) returns uuid
language plpgsql as $$
declare efeito uuid:=gen_random_uuid();
begin
    perform public.rpg9_operar(sala,'efeito',jsonb_build_object('id',efeito,'titulo',nome,'alvos',to_jsonb(alvos),
        'publico',publico,'restricoes',jsonb_build_object('movimento',true,'tipo_condicao',tipo,
            'escape',jsonb_build_object('atributo','F','nd',nd,'pa',1,'limite',limite))
            || case when ajuda then '{"ajuda_pa":1}'::jsonb else '{}'::jsonb end));
    return efeito;
end $$;
do $$
declare s public.salas; f uuid; receita uuid; efeito uuid; p jsonb; r jsonb;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 update rpg9.cenas set estado='encerrada' where sala_id=s.id and estado='aberta';
 update rpg9.mesas set faces_dado=7,turnos_ativos=true where sala_id=s.id;
 select id into strict f from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 05';
 update rpg9.fichas set pa=2,pa_turno=2,atuais=jsonb_set(atuais,'{F}','1') where id=f;
 efeito:=pg_temp.condicao(s.id,'Imobilização 49B',array[f],1,2);
 p:=pg_temp.pedido_recuperacao(s.id,f,efeito);
 r:=pg_temp.mesa49(s.id,null,'rpg9_operar',jsonb_build_object('p_acao','escapar_condicao','p_dados',p));
 assert r->>'quantidade49'='1' and (select pa=1 from rpg9.fichas where id=f);
 assert rpg9.tentativas_de_escape(efeito,f)=1;
 select id into strict f from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 08';
 select (public.rpg9_operar(s.id,'salvar_receita',jsonb_build_object('nome','Fabricação 49B','regra',
    regra||'{"duracao":0,"teste":{"atributo":"I","nd":1}}'::jsonb))->>'id')::uuid into strict receita
 from rpg9.receitas where sala_id=s.id and nome='Veneno do Vau';
 update rpg9.vinculos v set quantidade=4,descartada=false from rpg9.cartas k where k.id=v.carta_id
   and v.ficha_id=f and k.codigo in ('rpg9-lab08-folha','rpg9-lab08-seiva');
 p:=pg_temp.trabalho_08(f,receita);
 r:=pg_temp.mesa49(s.id,null,'rpg9_operar',jsonb_build_object('p_acao','iniciar_trabalho','p_dados',p));
 assert r->>'quantidade49'='1';
 assert (select teste_aprovado and teste_resumo<>'' from rpg9.trabalhos where id=(p->>'id')::uuid);
 assert (select quantidade=2 from rpg9.vinculos v join rpg9.cartas k on k.id=v.carta_id where v.ficha_id=f and k.codigo='rpg9-lab08-folha');
end $$;
-- A proposta conserva d7 mesmo após a mesa passar para d20.
do $$
declare s public.salas; c rpg9.cenas; t rpg9.tecnicas; f rpg9.fichas; a rpg9.fichas; npc uuid; alvo uuid; oculto uuid;
 d jsonb; id_ uuid:=gen_random_uuid(); r jsonb; v jsonb; i int;
begin

    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
    select * into strict t from rpg9.tecnicas where sala_id=s.id and nome='Golpe em dupla';
    select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
    select * into strict a from rpg9.fichas where sala_id=s.id and nome='Allan1' and dono_id<>f.dono_id and dono_id<>s.mestre_id;
    assert f.dono_id<>s.mestre_id;
    select id into strict npc from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 24';
    select id into strict alvo from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 23';
    select id into strict oculto from rpg9.fichas where sala_id=s.id and nome='Personagem Etapa 10';
    insert into rpg9.elenco(sala_id,cena_id,ficha_id,x,y) values(s.id,c.id,a.id,3000,8000)
        on conflict(cena_id,ficha_id) do update set participa=true,visivel=true;
    update rpg9.elenco set visivel=ficha_id<>oculto,x=case when ficha_id=f.id then 1000 when ficha_id=alvo then 2200 else 7000 end,
        y=8000,usos='{}' where cena_id=c.id and ficha_id in (a.id,f.id,npc,alvo,oculto);
    update rpg9.cenas set vez=null,turnos_ativos=true,estado='aberta' where id=c.id;
    update public.salas set dado_modo='livre' where id=s.id;
    update rpg9.fichas set pa=6,usos_cartas_turno='{}',usos_categorias_turno='{}',
        forcas=jsonb_set(forcas,'{FE,atual}','6') where id in (a.id,f.id,npc);
    update rpg9.tecnicas set adicionais='[{"PA":1},{"FM":1}]' where id=t.id;
    update rpg9.mesas set faces_dado=7 where sala_id=s.id;

 d:=jsonb_build_object('id',id_,'revisao',1);
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_dupla',d||jsonb_build_object('op','propor','tecnica',t.id,
    'fichas',jsonb_build_array(f.id,a.id),'mira',alvo));
 for i in 1..2 loop
   v:=pg_temp.mesa49(s.id,c.id,'rpg9_dupla',d||jsonb_build_object('op','ver','papel',i))->'resposta';
   perform pg_temp.mesa49(s.id,c.id,'rpg9_dupla',d||jsonb_build_object('op','aceitar','papel',i,'token',v->'token','versao',v->'versao'));
 end loop;
 update rpg9.mesas set faces_dado=20 where sala_id=s.id;
 r:=pg_temp.mesa49(s.id,c.id,'rpg9_dupla',d||'{"op":"executar"}');
 assert r#>>'{resposta,situacao}'='executada' and (r->>'quantidade49')::int>0;
 assert exists(select from rpg9.acoes_cartas where dados->>'proposta_tatica'=id_::text and dados->>'faces_dado'='7');
end $$;
select 'Oficina, recuperação e dois aceites presenciais com execução da dupla' as passou;
rollback;
