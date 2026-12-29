-- Laboratório. Mesma jogada, primeiro digital, depois com os naturais observados.
-- Reverte também a sala isolada, seus participantes e o recibo.
begin;
set local plpgsql.check_asserts=on;
create function pg_temp.cmd49(s uuid,c uuid,a text,d jsonb) returns jsonb language sql as $$
 select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;
create function pg_temp.pedido49(ctx jsonb,a text,v jsonb) returns jsonb language sql as $$
 select ctx||jsonb_build_object('rpc','rpg9_operar','pedido',gen_random_uuid(),'digital',false,
    'naturais','[]'::jsonb,'args',jsonb_build_object('p_acao',a,'p_dados',v))
$$;
create function pg_temp.natural49(p jsonb,r jsonb,x numeric) returns jsonb language plpgsql as $$
begin
 assert r?'proximo49' and (r#>>'{proximo49,faces}')::int=7;
 return jsonb_set(p,'{naturais}',(p->'naturais')||jsonb_build_array((r->'proximo49')||jsonb_build_object('natural',x)));
end $$;
do $teste$
declare
 s public.salas; c rpg9.cenas; f rpg9.fichas; npc rpg9.fichas; golpe rpg9.cartas;
 ctx jsonb; v jsonb; p jsonb; r jsonb; q jsonb; sess uuid; cc int; rev int; outro uuid;
 a rpg9.acoes_cartas; digital rpg9.acoes_cartas; defesa_digital jsonb; arq jsonb; res jsonb; nova uuid;
 origem jsonb; copia jsonb; c2 uuid; f2 uuid; t text;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Maré A · Cais das marés · 40';
 select * into strict npc from rpg9.fichas where sala_id=s.id and nome='Maré A · Sentinela de sal · 40';
 select * into strict golpe from rpg9.cartas where sala_id=s.id and basica and nome='Golpe desarmado (soco ou chute)';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',s.mestre_id,'role','authenticated','is_anonymous',false)::text,true);
 assert not has_table_privilege('authenticated','rpg9.exportacoes49','select')
   and not has_function_privilege('authenticated','rpg9.restaurar49(jsonb)','execute')
   and not has_function_privilege('authenticated','rpg9.natural49(integer,text)','execute');
 update rpg9.elenco set participa=false,visivel=false where ficha_id=f.id;
 perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',c.id,'revisao',c.revisao,'nome',c.nome,
    'estado','aberta','fichas',jsonb_build_array(f.id,npc.id)));
 sess:=rpg9.sessao_ativa(s.id);
 select cena_acoes into cc from rpg9.mesas where sala_id=s.id;
 ctx:=jsonb_build_object('cena_id',c.id,'sessao_id',sess,'cena_acoes',cc,'turno',c.turno);
 perform public.rpg9_operar(s.id,'regras_dado','{"faces_dado":7}');
 update rpg9.cartas set uso='{"consequencia":{"reserva_dano":"FV"}}',faixas=array[2,4,6],max_usos_turno=1 where id=golpe.id;
 perform pg_temp.cmd49(s.id,c.id,'automacao_configurar',ctx||jsonb_build_object('escopo','mesa','mecanismo','todos','nivel','manual','revisao',rpg9.auto_revisao(s.id)));
 update rpg9.fichas set pa=4,usos_cartas_turno='{}',usos_categorias_turno='{}' where id=npc.id returning revisao into rev;
 v:=ctx||jsonb_build_object('ficha_id',npc.id,'revisao',rev,'acoes',jsonb_build_array(jsonb_build_object('id',golpe.id,'revisao',golpe.revisao,'rolar',true,'alvo_id',f.id,'atributo_defesa','A')));
 begin
   perform pg_temp.cmd49(s.id,c.id,'usar_cartas',v);
   select * into strict digital from rpg9.acoes_cartas where cena_id=c.id and ficha_id=npc.id and carta_id=golpe.id and situacao='pendente';
   perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
   perform pg_temp.cmd49(s.id,c.id,'responder_ataque',ctx||jsonb_build_object('id',digital.id,'resposta','rolar'));
   select z.defesa into strict defesa_digital from rpg9.acoes_cartas z where id=digital.id;
   assert defesa_digital?'dado' and digital.dados?&array['d10_acerto','d10_efeito'];
   raise sqlstate 'P4900';
 exception when sqlstate 'P4900' then null; end;
 p:=pg_temp.pedido49(ctx,'usar_cartas',v);
 set local role authenticated;
 r:=pg_temp.cmd49(s.id,c.id,'fisico_motor',p);
 assert r#>>'{proximo49,uso}' like 'Acerto%';
 begin perform pg_temp.cmd49(s.id,c.id,'fisico_motor',pg_temp.natural49(p,r,8)); raise assert_failure; exception when raise_exception then null; end;
 begin perform pg_temp.cmd49(s.id,c.id,'fisico_motor',pg_temp.natural49(p,r,2.5)); raise assert_failure; exception when raise_exception then null; end;
 begin perform pg_temp.cmd49(s.id,c.id,'fisico_motor',p||jsonb_build_object('cena_id',gen_random_uuid())); raise assert_failure; exception when raise_exception then null; end;
 p:=pg_temp.natural49(p,r,(digital.dados->>'d10_acerto')::int);
 r:=pg_temp.cmd49(s.id,c.id,'fisico_motor',p);
 assert r#>>'{proximo49,uso}' like 'Dano%';
 reset role;
 assert (select pa=4 from rpg9.fichas where id=npc.id);
 assert not exists(select from rpg9.rolagens_fisicas where pedido=(p->>'pedido')::uuid);
 p:=pg_temp.natural49(p,r,(digital.dados->>'d10_efeito')::int);
 set local role authenticated;
 r:=pg_temp.cmd49(s.id,c.id,'fisico_motor',p);
 assert pg_temp.cmd49(s.id,c.id,'fisico_motor',p)=r;
 begin perform pg_temp.cmd49(s.id,c.id,'fisico_motor',p||'{"naturais":[]}'); raise assert_failure; exception when raise_exception then null; end;
 reset role;
 select * into strict a from rpg9.acoes_cartas where cena_id=c.id and ficha_id=npc.id and carta_id=golpe.id and situacao='pendente';
 assert a.dados=digital.dados and a.custo=digital.custo and a.consequencia=digital.consequencia;
 assert (select pa=3 from rpg9.fichas where id=npc.id);
 assert exists(select from public.eventos where sala=s.id::text and conteudo like '%Dado físico%');
 perform public.rpg9_operar(s.id,'regras_dado','{"faces_dado":20}');
 -- A resposta aberta conserva a revisão do mestre, inclusive pelo alvo ausente.
 begin
   v:=ctx||jsonb_build_object('id',a.id,'origem','defesa','atributo','A','proposta',0);
   p:=pg_temp.pedido49(ctx,'rolar_avulsa',v);
   r:=pg_temp.cmd49(s.id,c.id,'fisico_motor',p);
   p:=pg_temp.natural49(p,r,6);
   perform pg_temp.cmd49(s.id,c.id,'fisico_motor',p);
   select z.avulsa into r from rpg9.acoes_cartas z where id=a.id;
   assert r->>'estado'='revisao' and r->>'dado'='6';
   perform pg_temp.cmd49(s.id,c.id,'validar_avulsa',v||jsonb_build_object('versao',r->'versao'));
   assert (select z.defesa->>'modo'='avulsa' from rpg9.acoes_cartas z where id=a.id);
   raise sqlstate 'P4900';
 exception when sqlstate 'P4900' then null; end;
 q:=pg_temp.pedido49(ctx,'responder_ataque',ctx||jsonb_build_object('id',a.id,'resposta','rolar'));
 r:=pg_temp.cmd49(s.id,c.id,'fisico_motor',q);
 q:=pg_temp.natural49(q,r,(defesa_digital->>'dado')::int);
 -- Captura a defesa ainda aberta. A cópia será jogada pelo mestre, sem o convidado.
 arq:=public.rpg9_operar(s.id,'campanha49','{"acao":"exportar","arquivos":{}}');
 origem:=(arq->>'retrato')::jsonb->'tabelas';
 assert not (origem#>'{salas,0}'?'codigo_convite');
 p:=arq||'{"acao":"restaurar","nome":"Ensaio 49-B","confirmar":true}'::jsonb;
 begin perform public.rpg9_operar(s.id,'campanha49',p||jsonb_build_object('retrato',(p->>'retrato')||' ')); raise assert_failure; exception when raise_exception then null; end;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 begin perform public.rpg9_operar(s.id,'campanha49',p); raise assert_failure; exception when insufficient_privilege then null; end;
 begin perform public.rpg9_operar(s.id,'campanha49','{"acao":"exportar"}'); raise assert_failure; exception when insufficient_privilege then null; end;
 begin perform pg_temp.cmd49(s.id,c.id,'fisico_motor',q); raise assert_failure; exception when insufficient_privilege then null; end;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 res:=public.rpg9_operar(s.id,'campanha49',p);
 nova:=(res->>'id')::uuid;
 assert nova<>s.id and res->>'membros'='1';
 assert public.rpg9_operar(s.id,'campanha49',p)=jsonb_build_object('id',nova,'reenvio',true);
 copia:=(public.rpg9_operar(nova,'campanha49','{"acao":"exportar","arquivos":{}}')->>'retrato')::jsonb->'tabelas';
 reset role;
 foreach t in array rpg9.tabelas49() loop
   if t<>'participantes' then assert jsonb_array_length(origem->t)=jsonb_array_length(copia->t),t; end if;
 end loop;
 assert not exists(select from rpg9.fichas x join rpg9.fichas y using(id) where x.sala_id=s.id and y.sala_id=nova);
 assert (select codigo_convite<>s.codigo_convite from public.salas where id=nova);
 select id into strict c2 from rpg9.cenas where sala_id=nova and nome=c.nome;
 select id into strict f2 from rpg9.fichas where sala_id=nova and nome=f.nome and dono_id=f.dono_id;
 assert c2<>c.id and f2<>f.id;
 assert (select count(*) from rpg9.vinculos where ficha_id=f2)=(select count(*) from rpg9.vinculos where ficha_id=f.id);
 assert (select count(*) from rpg9.efeitos_alvos where ficha_id=f2)=(select count(*) from rpg9.efeitos_alvos where ficha_id=f.id);
 assert public.rpg9_na_cena(nova,c2,'estado_da_mesa','{}')->>'mestre'='true';
 select id into strict outro from rpg9.acoes_cartas where sala_id=nova and cena_id=c2 and alvejado_id=f2 and situacao='pendente' and defesa is null;
 assert outro<>a.id;
 ctx:=jsonb_build_object('cena_id',c2,'sessao_id',rpg9.sessao_ativa(nova));
 p:=pg_temp.pedido49(ctx,'responder_ataque',ctx||jsonb_build_object('id',outro,'resposta','rolar'));
 r:=pg_temp.cmd49(nova,c2,'fisico_motor',p);
 p:=pg_temp.natural49(p,r,(defesa_digital->>'dado')::int);
 perform pg_temp.cmd49(nova,c2,'fisico_motor',p);
 assert (select z.defesa-'por'=defesa_digital-'por' from rpg9.acoes_cartas z where id=outro);
 assert (select z.defesa is null from rpg9.acoes_cartas z where id=a.id);
 perform pg_temp.cmd49(s.id,c.id,'fisico_motor',q);
 assert (select z.defesa-'por'=defesa_digital-'por' from rpg9.acoes_cartas z where id=a.id);
 assert (select count(*)=1 from rpg9.rolagens_fisicas where sala_id=s.id and pedido=(q->>'pedido')::uuid);
 perform set_config('teste49.res',jsonb_build_object('tabelas',cardinality(rpg9.tabelas49()),'cartas',jsonb_array_length(copia->'cartas'),
    'fichas',jsonb_array_length(copia->'fichas'),'cenas',jsonb_array_length(copia->'cenas'),'vinculos',jsonb_array_length(copia->'vinculos'),
    'ataque',digital.dados->'d10_acerto','efeito',digital.dados->'d10_efeito','defesa',defesa_digital->'dado')::text,true);
end $teste$;
set constraints all immediate;
select current_setting('teste49.res') as comparacao;
rollback;
