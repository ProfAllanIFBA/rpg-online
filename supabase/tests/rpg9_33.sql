-- Laboratório existente, sem alteração permanente dos saldos.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare s public.salas; f rpg9.fichas; outro rpg9.fichas; m rpg9.mesas; uid uuid:=gen_random_uuid();
 obj uuid:=gen_random_uuid(); oculto uuid:=gen_random_uuid(); req jsonb; r jsonb; pe int; anterior int; aq int;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict outro from rpg9.fichas where sala_id=s.id and nome='Allan2';
 select * into strict m from rpg9.mesas where sala_id=s.id;
 -- Exercício independente de concessões anteriores: tudo é revertido.
 delete from rpg9.xp_saldos where sala_id=s.id and ficha_id in(f.id,outro.id);
 delete from rpg9.xp_config where sala_id=s.id;
 update rpg9.fichas set nivel=1,nivel_evolucao_maximo=1 where id=f.id;
 pe:=f.pontos_evolucao;
 select count(*) into aq from rpg9.arvore_aquisicoes where ficha_id=f.id;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 r:=public.rpg9_xp(s.id);
 assert (r->'config'->>'ativo')::boolean=false;
 begin perform public.rpg9_alterar_xp(s.id,'configurar','{"revisao":0,"ativo":true,"limiares":[10,10]}'); raise assert_failure;
 exception when raise_exception then assert sqlerrm like '%crescentes%'; end;
 perform public.rpg9_alterar_xp(s.id,'configurar','{"revisao":0,"ativo":true,"limiares":[10,30,60,100]}');
 req:=jsonb_build_object('id',uid,'categoria','treinamento','motivo','Teste 33','xp',60,'destinos',jsonb_build_array(f.id));
 perform public.rpg9_alterar_xp(s.id,'conceder',req);
 perform public.rpg9_alterar_xp(s.id,'conceder',req);
 begin perform public.rpg9_alterar_xp(s.id,'conceder',req||'{"xp":61}'); raise assert_failure; exception when raise_exception then assert sqlerrm like '%já utilizado%'; end;
 reset role;
 assert (select nivel=4 and pontos_evolucao=pe+rpg9.pe_entre_niveis(1,4,m.pe_modo,m.pe_minimo,m.pe_divisor)
   and atributos=f.atributos and atuais=f.atuais and forcas->'FV'->'atual'=f.forcas->'FV'->'atual' from rpg9.fichas where id=f.id);
 assert (select xp=60 from rpg9.xp_saldos where ficha_id=f.id);
 assert (select count(*)=1 from rpg9.xp_historico where lote_id=uid);
 assert (select count(*)=aq from rpg9.arvore_aquisicoes where ficha_id=f.id);
 anterior:=(select pontos_evolucao from rpg9.fichas where id=f.id);
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 r:=public.rpg9_xp(s.id,f.id);
 -- O avanço altera elegibilidade, sem adquirir nada por conta própria.
 assert exists(select from jsonb_array_elements(public.rpg9_arvore(s.id,f.id)) n
     where n->'carta'->>'nome'='Manobra de erudição e espada · 32'
       and exists(select from jsonb_array_elements(n->'requisitos') rq where rq->>'texto' like '%Nível%' and (rq->>'ok')::boolean));

 assert r->'fichas'->0->'progressao'->>'xp'='60';
 assert jsonb_array_length(r->'fichas')=1 and r->'objetivos'='[]';
 assert public.mesa_exportar_campanha(s.id)->'experiencia'->'lotes'='[]';
 assert exists(select from jsonb_array_elements(public.mesa_exportar_campanha(s.id)->'experiencia'->'historico') h where h->>'lote_id'=uid::text);
 assert exists(select from jsonb_array_elements(public.estado_da_mesa(s.id)->'fichas') j where j->>'id'=f.id::text and j->'xp_progressao'->>'xp'='60');
 begin perform public.rpg9_alterar_xp(s.id,'conceder',req); raise assert_failure; exception when insufficient_privilege then null; end;
 begin perform public.rpg9_xp(s.id,outro.id); raise assert_failure; exception when raise_exception then assert sqlerrm like '%indisponível%'; end;
 assert not has_table_privilege('authenticated','rpg9.xp_historico','SELECT');
 assert not has_function_privilege('authenticated','rpg9.xp_aplicar(uuid,uuid,uuid,text,text,int,uuid[])','EXECUTE');
 reset role;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 -- Correção nunca estorna PE/nível, e reatingir nível manualmente reduzido não duplica.
 perform public.rpg9_alterar_xp(s.id,'conceder',req||jsonb_build_object('id',gen_random_uuid(),'categoria','correcao','xp',-20));
 reset role;
 assert (select nivel=4 and pontos_evolucao=anterior from rpg9.fichas where id=f.id);
 update rpg9.fichas set nivel=2 where id=f.id;
 set local role authenticated;
 perform public.rpg9_alterar_xp(s.id,'conceder',req||jsonb_build_object('id',gen_random_uuid(),'xp',20));
 reset role;
 assert (select nivel=4 and pontos_evolucao=anterior from rpg9.fichas where id=f.id);
 set local role authenticated;
 -- Lote inválido inteiro não concede XP a destinatário válido.
 begin perform public.rpg9_alterar_xp(s.id,'conceder',req||jsonb_build_object('id',gen_random_uuid(),'destinos',jsonb_build_array(f.id,gen_random_uuid()))); raise assert_failure;
 exception when raise_exception then assert sqlerrm like '%fichas%'; end;
 -- Objetivo real, concluído por RPC; oculto não paga e só paga na revelação.
 perform public.rpg9_alterar_diario(s.id,'salvar',jsonb_build_object('id',obj,'tipo','principal','titulo','Ensaio 33','meta',1));
 perform public.rpg9_alterar_xp(s.id,'vincular',jsonb_build_object('diario_id',obj,'xp',10,'destinos',jsonb_build_array(f.id,outro.id),'revisao',0));
 perform public.rpg9_alterar_diario(s.id,'visibilidade',jsonb_build_object('id',obj,'revisao',1,'visivel',true));
 perform public.rpg9_alterar_diario(s.id,'progresso',jsonb_build_object('id',obj,'revisao',2,'progresso',1));
 assert (public.rpg9_alterar_xp(s.id,'entregar',jsonb_build_object('diario_id',obj))->>'entregue')::boolean;
 perform public.rpg9_alterar_diario(s.id,'salvar',jsonb_build_object('id',oculto,'tipo','principal','titulo','Oculto 33','meta',1));
 perform public.rpg9_alterar_xp(s.id,'vincular',jsonb_build_object('diario_id',oculto,'xp',5,'destinos',jsonb_build_array(f.id),'revisao',0));
 perform public.rpg9_alterar_diario(s.id,'progresso',jsonb_build_object('id',oculto,'revisao',1,'progresso',1));
 reset role;
 assert (select count(*)=2 from rpg9.xp_historico h join rpg9.xp_lotes l on l.sala_id=h.sala_id and l.id=h.lote_id where l.diario_id=obj);
 assert (select xp=70 from rpg9.xp_saldos where ficha_id=f.id);
 assert not exists(select from rpg9.xp_lotes where diario_id=oculto);
 set local role authenticated;
 perform public.rpg9_alterar_diario(s.id,'visibilidade',jsonb_build_object('id',oculto,'revisao',2,'visivel',true));
 reset role;
 assert (select xp=75 from rpg9.xp_saldos where ficha_id=f.id);
end $teste$;
rollback;
