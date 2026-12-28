-- Duas campanhas. Só a segunda requer uma sala transitória. Tudo é revertido.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare
 s public.salas; f rpg9.fichas; m rpg9.aventuras; sala uuid:=gen_random_uuid(); outro uuid;
 arq jsonb; a jsonb; b jsonb; p jsonb; v jsonb; antes int; j int; sid uuid; jogador uuid; cena uuid;
 npc uuid; obj uuid; missao uuid; premio uuid; chave uuid; z uuid; ctx jsonb;
 arq2 jsonb; id_fala uuid; opcao uuid; estado jsonb; modelo jsonb;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict m from rpg9.aventuras where autor=s.mestre_id and nome='A luz das marés · 40';
 assert (select bool_and(relrowsecurity) from pg_class where oid in ('rpg9.aventuras'::regclass,'rpg9.aventura_instancias'::regclass,
 'rpg9.aventura_arquivos'::regclass,'rpg9.aventura_edicoes'::regclass));
 assert not has_table_privilege('authenticated','rpg9.aventuras','SELECT');
 assert not has_function_privilege('authenticated','rpg9.aventura_instalar(uuid,jsonb,text)','EXECUTE');
 assert not has_function_privilege('anon','public.rpg9_biblioteca(uuid,text,jsonb)','EXECUTE');
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 modelo:=jsonb_build_object('id',m.id,'revisao',m.revisao);
 arq:=public.rpg9_biblioteca(s.id,'exportar',modelo);
 assert arq::text not like '%'||f.id::text||'%' and arq::text not like '%'||f.dono_id::text||'%';
 assert arq::text not like '%entregue_em%' and arq::text not like '%resolvido%';
 assert jsonb_array_length(public.rpg9_biblioteca(s.id,'previa',modelo)->'conflitos')>0;
 begin
   perform public.rpg9_biblioteca(s.id,'arquivos',jsonb_build_object('selecao',jsonb_build_array(gen_random_uuid())));
   assert false;
 exception when raise_exception then assert sqlerrm like 'Referência%'; end;
 begin
   perform public.rpg9_biblioteca(s.id,'previa',jsonb_build_object('arquivo',jsonb_set(arq,'{conteudo,versao}','9')));
   assert false;
 exception when raise_exception then assert sqlerrm like 'Formato%'; end;
 begin
   perform public.rpg9_biblioteca(s.id,'importar',jsonb_build_object('arquivo',arq#-'{conteudo,partes,0}','nome','Alterado'));
   assert false;
 exception when raise_exception then assert sqlerrm like 'Arquivo alterado%'; end;
 a:=public.rpg9_biblioteca(s.id,'duplicar',modelo||'{"nome":"Cópia QA 40"}');
 arq2:=public.rpg9_biblioteca(s.id,'exportar',a);
 b:=public.rpg9_biblioteca(s.id,'editar',a||'{"nome":"Revisada QA 40","pasta":"Teste"}');
 begin perform public.rpg9_biblioteca(s.id,'editar',a||'{"nome":"Versão antiga"}'); assert false;
 exception when raise_exception then assert sqlerrm like 'Modelo%'; end;
 a:=public.rpg9_biblioteca(s.id,'importar',jsonb_build_object('arquivo',arq2,'nome','Reimportada QA 40'));
 assert public.rpg9_biblioteca(s.id,'exportar',a)#>'{conteudo,partes}'=arq#>'{conteudo,partes}';
 insert into public.salas(id,nome,mestre_id,modo) values(sala,'Isolamento transitório · 40',s.mestre_id,'rpg9');
 insert into public.participantes(sala_id,usuario_id,nome) values(sala,s.mestre_id,'Mestre'),(sala,f.dono_id,'Convidado');
 insert into rpg9.fichas(sala_id,dono_id,tipo,nome,nivel,atributos,forcas,pa,pa_turno,formacao_confirmada)
 values(sala,f.dono_id,'jogador',f.nome,f.nivel,f.atributos,f.forcas,f.pa_turno,f.pa_turno,true) returning id into outro;
 -- Erro tardio na tabela de encontros após inserir cenas, cartas e NPC. Nenhum resíduo.
 update rpg9.mesas set faces_dado=3 where sala_id=sala;
 select count(*) into antes from rpg9.banco_cartas;
 begin
   perform public.rpg9_biblioteca(sala,'previa',modelo); assert false;
 exception when raise_exception then assert sqlerrm like 'Tabela incompatível%',sqlerrm; end;
 assert (select count(*) from rpg9.banco_cartas)=antes and not exists(select from rpg9.cenas where sala_id=sala);
 update rpg9.mesas set faces_dado=rpg9.dado_faces(s.id) where sala_id=sala;
 for j in 1..2 loop
   sid:=case when j=1 then s.id else sala end;
   p:=jsonb_build_object('arquivo',arq,'prefixo','QA40','pedido',gen_random_uuid());
   v:=public.rpg9_biblioteca(sid,'previa',p);
   assert v->>'previa' is not null,v::text;
   assert not exists(select from rpg9.cenas where sala_id=sid and nome like 'QA40%');
   p:=p||jsonb_build_object('previa',v->'previa');
   set local role authenticated;
   perform public.rpg9_biblioteca(sid,'instanciar',p);
   assert public.rpg9_biblioteca(sid,'instanciar',p)->>'reenvio'='true';
   begin perform public.rpg9_biblioteca(sid,'instanciar',p||jsonb_build_object('pedido',gen_random_uuid())); assert false;
   exception when raise_exception then assert sqlerrm like 'Conflito%'; end;
   reset role;
   assert (select count(*)=2 from rpg9.cenas where sala_id=sid and cenas.estado='preparada' and nome like 'QA40%');
   assert exists(select from rpg9.cartas a join rpg9.cartas b on a.texto=b.texto and a.uso=b.uso and a.id<>b.id and a.codigo<>b.codigo
     where a.sala_id=sid and a.nome='QA40 · Pérola do farol · 39' and b.sala_id=s.id and b.nome='Pérola do farol · 39');
   select id into strict cena from rpg9.cenas where sala_id=sid and nome='QA40 · Cais das marés · 40';
   perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
   set local role authenticated;
   begin perform public.rpg9_biblioteca(sid,'listar','{}'); assert false; exception when insufficient_privilege then null; end;
   begin perform public.rpg9_biblioteca(sid,'instanciar',p); assert false; exception when insufficient_privilege then null; end;
   begin perform public.rpg9_na_cena(sid,cena,'rpg9_cena','{}'); assert false; exception when no_data_found then null; end;
   estado:=public.estado_da_mesa(sid);
   assert estado::text not like '%QA40 · Pérola%' and estado::text not like '%QA40 · Cais%' and estado::text not like '%A inscrição da lente%';
   assert public.rpg9_diario(sid)::text not like '%QA40%';
   reset role;
   perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 end loop;
 -- O convidado abre A com a chave. Em B escolhe recuar.
 for j in 1..2 loop
   sid:=case when j=1 then s.id else sala end;
   jogador:=case when j=1 then f.id else outro end;
   select id into strict cena from rpg9.cenas where sala_id=sid and nome='QA40 · Cais das marés · 40';
   select id into strict npc from rpg9.fichas where sala_id=sid and nome='QA40 · Sentinela de sal · 40';
   select id into strict obj from rpg9.objetos_cena where cena_id=cena;
   select id into strict missao from rpg9.diario where sala_id=sid and titulo like 'QA40%';
   select id into strict premio from rpg9.cartas where sala_id=sid and nome='QA40 · Pérola do farol · 39';
   select id into strict chave from rpg9.cartas where sala_id=sid and nome='QA40 · Chave das marés · 39';
   assert not exists(select from rpg9.vinculos where ficha_id=jogador and carta_id in (chave,premio));
   assert not exists(select from rpg9.descobertas where cena_id=cena);
   assert (select not visivel and progresso=0 from rpg9.diario where id=missao);
   assert (select not resolvido from rpg9.objetos_cena where id=obj);
   assert (select forcas#>>'{FV,atual}'='12' from rpg9.fichas where id=npc);
   update rpg9.elenco set participa=false,visivel=false where ficha_id=jogador;
   perform public.rpg9_operar(sid,'editar_cena',jsonb_build_object('id',cena,'nome','QA40 · Cais das marés · 40',
     'revisao',1,'estado','aberta','fichas',jsonb_build_array(npc,jogador)));
   if j=1 then perform rpg9.receber_no_inventario(jogador,ca,1) from rpg9.cartas ca where id=chave; end if;
   ctx:=jsonb_build_object('cena_id',cena,'sessao_id',rpg9.sessao_ativa(sid));
   perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
   set local role authenticated;
   perform public.rpg9_na_cena(sid,cena,'rpg9_operar',jsonb_build_object('p_acao','interagir_objeto','p_dados',
     ctx||jsonb_build_object('id',obj,'revisao',1,'ficha_id',jogador,'solucao',0)));
   v:=public.rpg9_fluxos(sid,cena,'consultar','{}');
   assert not v?'modelos' and v::text not like '%Pérola%' and v::text not like '%A inscrição da lente%';
   z:=(v#>>'{execucoes,0,id}')::uuid;
   v:=public.rpg9_fluxos(sid,cena,'responder',jsonb_build_object('id',z,'revisao',2,'resposta','continuar'));
   if j=2 then
     assert v#>>'{execucoes,0,pedido,tipo}'='escolha';
     perform public.rpg9_fluxos(sid,cena,'responder',jsonb_build_object('id',z,'revisao',3,'resposta','nao'));
   else
     perform public.rpg9_fluxos(sid,cena,'responder',jsonb_build_object('id',z,'revisao',3,'resposta','continuar'));
   end if;
   reset role;
   perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
   if j=1 then
     assert exists(select from rpg9.vinculos where ficha_id=jogador and carta_id=premio and quantidade=1);
     assert exists(select from rpg9.descobertas where cena_id=cena and ficha_id=jogador);
     assert (select visivel from rpg9.diario where id=missao);
     select id,(opcoes#>>'{0,id}')::uuid into strict id_fala,opcao from rpg9.dialogos where cena_id=cena;
     perform public.rpg9_na_cena(sid,cena,'rpg9_operar',jsonb_build_object('p_acao','liberar_dialogo','p_dados',
       ctx||jsonb_build_object('id',id_fala,'revisao',1)));
     perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
     perform public.rpg9_na_cena(sid,cena,'rpg9_operar',jsonb_build_object('p_acao','escolher_dialogo','p_dados',
       ctx||jsonb_build_object('id',id_fala,'revisao',2,'ficha_id',jogador,'opcao_id',opcao)));
     perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
     assert (select progresso=1 from rpg9.diario where id=missao);
     assert (select visivel from rpg9.localidades where sala_id=sid and nome='QA40 · Ilha da Lente · 40');
     perform public.rpg9_na_cena(sid,cena,'rpg9_operar',jsonb_build_object('p_acao','efeito','p_dados',
       ctx||jsonb_build_object('titulo','Queda QA','alvos',jsonb_build_array(npc),'ajustes','{"imediato":{"FV":-12}}'::jsonb)));
     assert (select liberado_em is not null from rpg9.espolios where ficha_id=npc);
   else
     assert not exists(select from rpg9.descobertas where cena_id=cena);
     assert not exists(select from rpg9.vinculos where ficha_id=jogador and carta_id=premio);
     assert not exists(select from rpg9.localidades where sala_id=sid and visivel);
     assert (select not visivel and progresso=0 from rpg9.diario where id=missao);
     assert (select liberado_em is null from rpg9.espolios where ficha_id=npc);
   end if;
 end loop;
 assert public.rpg9_biblioteca(s.id,'exportar',modelo)=arq;
 assert not exists(select from rpg9.objetos_cena where cena_id=(select id from rpg9.cenas where sala_id=s.id and nome='Cais das marés · 40') and resolvido);
end $teste$;
rollback;
