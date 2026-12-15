-- Ensaios reversíveis após instalar o piloto. A mesma sala e as identidades existentes.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare
    s public.salas; c rpg9.cenas; f rpg9.fichas; x rpg9.fichas;
    k rpg9.cartas; a rpg9.acoes_cartas; d jsonb; b int; aux uuid;
    l rpg9.cartas; m rpg9.fichas; outro rpg9.fichas; i rpg9.invocacoes;
    v jsonb; t bigint;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict outro from rpg9.fichas where sala_id=s.id and nome='Allan1';
 select * into strict m from rpg9.fichas where sala_id=s.id and nome='Espírito do lume';
 select * into strict k from rpg9.cartas where sala_id=s.id and nome='Chamar o lume · Etapa 30';
 select * into strict l from rpg9.cartas where sala_id=s.id and nome='Clarão do lume · Etapa 30';
 d:=jsonb_build_object('sessao_id',c.sessao_id,'cena_id',c.id,'turno',c.turno);
 assert f.dono_id<>s.mestre_id and f.dono_id<>outro.dono_id;
 update rpg9.mesas set faces_dado=7 where sala_id=s.id;
 update rpg9.fichas set pa=8,usos_cartas_turno='{}',usos_categorias_turno='{}' where id=f.id returning * into f;
 update rpg9.cenas set vez=null,turnos_ativos=true where id=c.id;
 update rpg9.elenco set visivel=true where cena_id=c.id and ficha_id=f.id;
 update rpg9.elenco set participa=false,visivel=false where ficha_id=outro.id;
 insert into rpg9.elenco(sala_id,cena_id,ficha_id,x,y) values(s.id,c.id,outro.id,5000,5000)
    on conflict(cena_id,ficha_id) do update set participa=true,visivel=true;
 update rpg9.regras_invocacao set unidade='minutos',quantidade=2,controle='origem',ativa=true where carta_id=k.id;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true); set local role authenticated;
 begin perform 1 from rpg9.invocacoes; raise assert_failure; exception when insufficient_privilege then null; end;
 begin perform 1 from rpg9.regras_invocacao; raise assert_failure; exception when insufficient_privilege then null; end;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas',
       'p_dados',d||jsonb_build_object('ficha_id',f.id,'revisao',f.revisao,
           'acoes',jsonb_build_array(jsonb_build_object('id',k.id,'revisao',k.revisao,'rolar',false)))));
 begin
   perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas',
       'p_dados',d||jsonb_build_object('ficha_id',f.id,'revisao',f.revisao,
           'acoes',jsonb_build_array(jsonb_build_object('id',k.id,'revisao',k.revisao,'rolar',false)))));
   raise assert_failure; exception when raise_exception then assert sqlerrm like '%ficha mudou%',sqlerrm; end;
 reset role;
 select * into strict a from rpg9.acoes_cartas where cena_id=c.id and carta_id=k.id and situacao='pendente';
 assert rpg9.faces_da_acao(a)=7;
 update rpg9.mesas set faces_dado=20 where sala_id=s.id;
 select count(*) into b from public.eventos where sessao_rpg9_id=c.id;

 -- Mudança depois do uso, antes da confirmação.
 update rpg9.elenco set visivel=false where cena_id=c.id and ficha_id=f.id;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
 begin
   perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao',
       'p_dados',jsonb_build_object('id',a.id,'decisao','aplicar','alvos',jsonb_build_array(f.id))));
   raise assert_failure; exception when raise_exception then assert sqlerrm like '%pino visível%',sqlerrm; end;
 reset role;
 assert (select situacao='pendente' from rpg9.acoes_cartas where id=a.id);
 assert (select count(*)=b from public.eventos where sessao_rpg9_id=c.id);
 assert (select pa=7 from rpg9.fichas where id=f.id);
 update rpg9.elenco set visivel=true where cena_id=c.id and ficha_id=f.id;

 -- Forçar erro na conferência de inventário, depois da inserção da cópia e do pino.
 update rpg9.mesas set max_cartas_mao=1 where sala_id=s.id;
 insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte) values(s.id,m.id,k.id,false);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
 begin
   perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao',
       'p_dados',jsonb_build_object('id',a.id,'decisao','aplicar','alvos',jsonb_build_array(f.id))));
   raise assert_failure; exception when raise_exception then assert sqlerrm like '%limite de cartas%',sqlerrm; end;
 reset role;
 assert (select situacao='pendente' from rpg9.acoes_cartas where id=a.id);
 assert not exists(select from rpg9.invocacoes where acao_id=a.id and ficha_id is not null);
 assert (select count(*)=b from public.eventos where sessao_rpg9_id=c.id);
 delete from rpg9.vinculos where ficha_id=m.id and carta_id=k.id;
 update rpg9.mesas set max_cartas_mao=null where sala_id=s.id;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao',
       'p_dados',jsonb_build_object('id',a.id,'decisao','aplicar','alvos',jsonb_build_array(f.id))));
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao',
       'p_dados',jsonb_build_object('id',a.id,'decisao','aplicar','alvos',jsonb_build_array(f.id))));
 reset role;
 select * into strict i from rpg9.invocacoes where cena_id=c.id and ficha_id is not null and encerrada_em is null;
select * into strict x from rpg9.fichas where id=i.ficha_id;
 assert (select count(*)=b+2 from public.eventos where sessao_rpg9_id=c.id);
 assert i.controlador=f.dono_id and x.pa=m.pa and x.forcas=m.forcas;
 assert (select pa=7 from rpg9.fichas where id=f.id);
 perform set_config('request.jwt.claim.sub',outro.dono_id::text,true); set local role authenticated;
 v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
 assert not exists(select from jsonb_array_elements(v->'fichas') y where y->>'id'=x.id::text);
 assert v#>'{invocacoes,ativas}'='[]' and v#>'{invocacoes,regras}'='null';
 assert not exists(select from jsonb_array_elements(v->'cartas') y where y->>'id'=l.id::text);
 begin
   perform public.rpg9_na_cena(s.id,c.id,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover',
       'p_dados',jsonb_build_object('id',x.id,'x',3200,'y',4200)));
   raise assert_failure; exception when raise_exception then assert sqlerrm like '%seus personagens%',sqlerrm; end;
 begin
   perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas',
       'p_dados',d||jsonb_build_object('ficha_id',x.id,'revisao',x.revisao,
           'acoes',jsonb_build_array(jsonb_build_object('id',l.id,'revisao',l.revisao,'rolar',false)))));
   raise assert_failure; exception when raise_exception then assert sqlerrm like '%Ficha indisponível%',sqlerrm; end;
 begin
   perform public.rpg9_na_cena(s.id,c.id,'rpg9_invocacao',d||jsonb_build_object('op','controle','ficha_id',x.id,'controlador',outro.dono_id,'revisao',1));raise assert_failure; exception when raise_exception then assert sqlerrm like '%Somente o mestre%',sqlerrm; end;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true); set local role authenticated;
 v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
 assert exists(select from jsonb_array_elements(v->'fichas') y where y->>'id'=x.id::text and y->'delegada'='true');
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover','p_dados',jsonb_build_object('id',x.id,'x',3200,'y',4200)));
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_invocacao',d||jsonb_build_object('op','controle','ficha_id',x.id,'controlador',s.mestre_id,'revisao',1));
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true); set local role authenticated;
 begin
   perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas',
       'p_dados',d||jsonb_build_object('ficha_id',x.id,'revisao',x.revisao,
           'acoes',jsonb_build_array(jsonb_build_object('id',l.id,'revisao',l.revisao,'rolar',false)))));
   raise assert_failure; exception when raise_exception then assert sqlerrm like '%Ficha indisponível%',sqlerrm; end;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_alterar_cena',jsonb_build_object('p_acao','mover','p_dados',jsonb_build_object('id',x.id,'x',3200,'y',4200)));
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_invocacao',d||jsonb_build_object('op','controle','ficha_id',x.id,'controlador',outro.dono_id,'revisao',2));
 reset role;
 select * into strict x from rpg9.fichas where id=i.ficha_id;
 update rpg9.cartas set uso=uso||'{"consequencia":{"texto":"Luz"}}' where id=l.id;
 perform set_config('request.jwt.claim.sub',outro.dono_id::text,true); set local role authenticated;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas',
       'p_dados',d||jsonb_build_object('ficha_id',x.id,'revisao',x.revisao,
           'acoes',jsonb_build_array(jsonb_build_object('id',l.id,'revisao',l.revisao,'rolar',false)))));
 reset role;
 select * into strict a from rpg9.acoes_cartas where ficha_id=x.id and situacao='pendente';
 assert (select quantidade=1 from rpg9.vinculos where ficha_id=x.id and carta_id=l.id);
 assert (select quantidade=2 from rpg9.vinculos where ficha_id=m.id and carta_id=l.id);
 assert (select to_jsonb(k1)=to_jsonb(m) from rpg9.fichas k1 where id=m.id);
 select minuto_narrativo into t from rpg9.mesas where sala_id=s.id;
 select id into strict aux from rpg9.cenas where sala_id=s.id and nome='Etapa 12 · Pátio de treino';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
 v:=public.rpg9_na_cena(s.id,aux,'estado_da_mesa','{}');
 assert not exists(select from jsonb_array_elements(v->'fichas') y where y->>'id'=x.id::text);
 begin
   perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','criar_sessao','p_dados','{"titulo":"Ensaio 30"}'::jsonb));
   reset role;
   assert (select motivo='Mudança de sessão' from rpg9.invocacoes where ficha_id=x.id);
   raise exception 'desfazer';
 exception when raise_exception then assert sqlerrm='desfazer',sqlerrm; end;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','avancar_relogio','p_dados',
   d||jsonb_build_object('minuto',t,'quantidade',1,'unidade','minutos')));
 v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
 assert jsonb_array_length(v#>'{invocacoes,ativas}')=1;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','avancar_relogio','p_dados',
   d||jsonb_build_object('minuto',t+1,'quantidade',1,'unidade','minutos')));
 v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
 assert v#>'{invocacoes,ativas}'='[]';
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao',
       'p_dados',jsonb_build_object('id',a.id,'decisao','aplicar','alvos',jsonb_build_array(f.id))));
 reset role;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 v:=public.mesa_historico_chat(s.id,c.id,false)->'eventos';
 assert exists(select from jsonb_array_elements(v) y where y->>'conteudo'='Invocação · '||x.nome||' entrou na cena · Espírito');
 assert exists(select from jsonb_array_elements(v) y where y->>'conteudo'='Invocação encerrada · '||x.nome||' · Duração esgotada');
 assert not exists(select from jsonb_array_elements(v) y where y->>'conteudo' like x.nome||'%Clarão do lume%');
 reset role;
 assert (select situacao='dispensada' from rpg9.acoes_cartas where id=a.id);
 assert not exists(select from rpg9.elenco where ficha_id=x.id and (visivel or participa));
 select * into strict x from rpg9.fichas where id=i.ficha_id;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
 begin
   perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas',
       'p_dados',d||jsonb_build_object('ficha_id',x.id,'revisao',x.revisao,
           'acoes',jsonb_build_array(jsonb_build_object('id',l.id,'revisao',l.revisao,'rolar',false)))));
   raise assert_failure; exception when raise_exception then assert sqlerrm like '%participa desta cena%',sqlerrm; end;
 reset role;
end $teste$;
rollback;

-- Somente a cena e o NPC descartáveis deste ensaio. Reverte tudo no fim.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare
 s public.salas; c rpg9.cenas; f rpg9.fichas; k rpg9.cartas; a rpg9.acoes_cartas; d jsonb; e uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict k from rpg9.cartas where sala_id=s.id and nome='Chamar o lume · Etapa 30';
 insert into rpg9.fichas(sala_id,tipo,nome,nivel,atributos,atuais,forcas,pa,pa_turno,formacao_confirmada)
 select s.id,'npc','Ensaio transitório',nivel,atributos,atuais,forcas,2,2,true from rpg9.fichas
 where sala_id=s.id and tipo='modelo' and nome='Espírito do lume' returning * into strict f;
 insert into rpg9.vinculos(sala_id,ficha_id,carta_id,no_monte) values(s.id,f.id,k.id,false);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 c.id:=rpg9.gerir_cena(s.id,'criar_cena',jsonb_build_object('nome','Ensaio transitório 30','estado','aberta','fichas',array[f.id]));
 select * into strict c from rpg9.cenas where id=c.id;
 d:=jsonb_build_object('sessao_id',c.sessao_id,'cena_id',c.id,'turno',c.turno);
 set local role authenticated;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas','p_dados',d||jsonb_build_object('ficha_id',f.id,'revisao',f.revisao,'acoes',jsonb_build_array(jsonb_build_object('id',k.id,'revisao',k.revisao,'rolar',false)))));

 reset role;
 select * into strict a from rpg9.acoes_cartas where cena_id=c.id and carta_id=k.id and situacao='pendente';

 set local role authenticated;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','resolver_acao','p_dados',jsonb_build_object('id',a.id,'decisao','aplicar','alvos',jsonb_build_array(f.id))));

 reset role;
 select ficha_id into strict e from rpg9.invocacoes where acao_id=a.id;
 assert e is not null;
 select * into strict c from rpg9.cenas where id=c.id and nome='Ensaio transitório 30';
 perform rpg9.gerir_cena(s.id,'editar_cena',jsonb_build_object('id',c.id,'nome',c.nome,'revisao',c.revisao,
      'estado','encerrada','fichas',array[f.id,e]));
 assert (select motivo='Cena encerrada' from rpg9.invocacoes where ficha_id=e);
 assert (select not participa and not visivel from rpg9.elenco where ficha_id=e);
end $teste$;
select 'passou' teste;
rollback;
