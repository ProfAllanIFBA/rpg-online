-- Exercita identidades reais através das RPCs, com todos os dados revertidos.
begin;
set local plpgsql.check_asserts=on;
do $teste$
declare s public.salas; f rpg9.fichas; outro rpg9.fichas; postura rpg9.arvore_nos; golpe rpg9.arvore_nos; estudo rpg9.arvore_nos; comum rpg9.arvore_nos; segredo rpg9.arvore_nos;
 h rpg9.cartas; d jsonb; v jsonb; pp int; delta int; n int; c rpg9.cenas; m rpg9.mesas; pe int;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict outro from rpg9.fichas where sala_id=s.id and nome='Allan2';
 select n.* into strict postura from rpg9.arvore_nos n join rpg9.cartas k on k.id=n.carta_id where n.sala_id=s.id and k.nome='Postura do Guerreiro · 32';
 select n.* into strict golpe from rpg9.arvore_nos n join rpg9.cartas k on k.id=n.carta_id where n.sala_id=s.id and k.nome='Técnica do Guerreiro · 32';
 select n.* into strict estudo from rpg9.arvore_nos n join rpg9.cartas k on k.id=n.carta_id where n.sala_id=s.id and k.nome='Aprendiz de erudição · 32';
 select n.* into strict comum from rpg9.arvore_nos n join rpg9.cartas k on k.id=n.carta_id where n.sala_id=s.id and k.nome='Manobra de erudição e espada · 32';
 select n.* into strict segredo from rpg9.arvore_nos n join rpg9.cartas k on k.id=n.carta_id where n.sala_id=s.id and k.nome='Disciplina reservada · 32';
 select * into strict h from rpg9.cartas where origem_estrutural=golpe.carta_id;
 -- Reproduz o piloto inicial mesmo após as aquisições reais; o ROLLBACK restaura tudo.
 -- Limita a preparação às aquisições experimentais destas duas fichas.
 delete from rpg9.vinculos vx where vx.ficha_id in (f.id,outro.id) and vx.carta_id=comum.carta_id
    and exists(select from rpg9.arvore_aquisicoes a where a.ficha_id=vx.ficha_id and a.no_id=comum.id);
 delete from rpg9.destinos_carta dx where dx.ficha_id in (f.id,outro.id) and dx.carta_id=comum.carta_id
    and exists(select from rpg9.arvore_aquisicoes a where a.ficha_id=dx.ficha_id and a.no_id=comum.id);
 delete from rpg9.arvore_aquisicoes a where a.ficha_id in (f.id,outro.id)
    and a.no_id in (postura.id,golpe.id,estudo.id,comum.id,segredo.id);
 select a.delta into delta from rpg9.ajuste_por_efeitos(s.id,f.id,'D') a;
 pp:=f.pa; pe:=f.pontos_evolucao;
 -- Preparação reversível: após a Etapa 33, restaure também nível 1 só neste ensaio.
 -- F Atual elevado não substitui F Base. O ROLLBACK preserva progressão real.
 update rpg9.fichas set nivel=1,atributos=jsonb_set(atributos,'{F}','0'),atuais=jsonb_set(atuais,'{F}','99') where id=f.id;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 v:=public.rpg9_arvore(s.id,f.id);
 assert jsonb_array_length(v)=4 and not v::text like '%Disciplina reservada%';
 assert not v::text like '%"registro"%';
 assert not has_table_privilege('authenticated','rpg9.arvore_nos','SELECT');
 assert not has_table_privilege('authenticated','rpg9.arvore_aquisicoes','INSERT');
 begin perform public.rpg9_arvore(s.id,outro.id); raise assert_failure; exception when raise_exception then assert sqlerrm like '%Ficha indisponível%'; end;
 d:=jsonb_build_object('ficha_id',f.id,'no_id',golpe.id,'revisao',golpe.revisao);
 begin perform public.rpg9_operar(s.id,'adquirir_no_arvore',d); raise assert_failure; exception when raise_exception then assert sqlerrm like '%Pré-requisitos%'; end;
 begin perform public.rpg9_operar(s.id,'adquirir_no_arvore',d||'{"excecao":true,"confirmar":true,"motivo":"tentativa"}'); raise assert_failure; exception when raise_exception then assert sqlerrm like '%Somente o mestre%'; end;
 begin perform public.rpg9_operar(s.id,'salvar_no_arvore',to_jsonb(postura)); raise assert_failure; exception when raise_exception then assert sqlerrm like '%reservado ao mestre%'; end;
 begin perform public.rpg9_operar(s.id,'adquirir_no_arvore',d||jsonb_build_object('no_id',segredo.id)); raise assert_failure; exception when raise_exception then assert sqlerrm like '%indisponível%'; end;
 begin perform public.rpg9_operar(s.id,'adquirir_no_arvore',d||jsonb_build_object('ficha_id',outro.id)); raise assert_failure; exception when raise_exception then assert sqlerrm like '%Ficha formada indisponível%'; end;
 d:=jsonb_build_object('ficha_id',f.id,'no_id',postura.id,'revisao',postura.revisao);
 begin perform public.rpg9_operar(s.id,'adquirir_no_arvore',d); raise assert_failure; exception when raise_exception then assert sqlerrm like '%Pré-requisitos%'; end;
 reset role;
 update rpg9.fichas set atributos=f.atributos,atuais=f.atuais where id=f.id;
 set local role authenticated;
 perform public.rpg9_operar(s.id,'adquirir_no_arvore',d);
 perform public.rpg9_operar(s.id,'adquirir_no_arvore',d);
 reset role;
 assert (select count(*)=1 from rpg9.arvore_aquisicoes where ficha_id=f.id and no_id=postura.id);
 assert (select a.delta from rpg9.ajuste_por_efeitos(s.id,f.id,'D') a)=delta+1;
 assert (select pa=pp and pontos_evolucao=pe and arquetipo_id is not distinct from f.arquetipo_id from rpg9.fichas where id=f.id);
 assert not exists(select from rpg9.vinculos where ficha_id=f.id and carta_id=postura.carta_id);
 set local role authenticated;
 perform public.rpg9_operar(s.id,'adquirir_no_arvore',jsonb_build_object('ficha_id',f.id,'no_id',golpe.id,'revisao',golpe.revisao));
 perform public.rpg9_operar(s.id,'adquirir_no_arvore',jsonb_build_object('ficha_id',f.id,'no_id',estudo.id,'revisao',estudo.revisao));
 v:=public.estado_da_mesa(s.id);
 assert exists(select from jsonb_array_elements(v->'fichas') j where j->>'id'=f.id::text and j->'modelos_adquiridos' @> jsonb_build_array(golpe.carta_id,estudo.carta_id));
 assert public.rpg9_carta(s.id,h.id)->>'nome'=h.nome;
 d:=jsonb_build_object('ficha_id',f.id,'no_id',comum.id,'revisao',comum.revisao);
 begin perform public.rpg9_operar(s.id,'adquirir_no_arvore',d); raise assert_failure; exception when raise_exception then assert sqlerrm like '%Pré-requisitos%'; end;
 reset role;
 -- O mestre pode conceder a carta sem nível de aquisição, sem trocar o nível de uso.
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
 begin perform public.rpg9_operar(s.id,'salvar_no_arvore',to_jsonb(postura)||jsonb_build_object('dependencias',jsonb_build_array(golpe.id))); raise assert_failure; exception when raise_exception then assert sqlerrm like '%circular%'; end;
 begin perform public.rpg9_operar(s.id,'salvar_no_arvore',to_jsonb(postura)||jsonb_build_object('dependencias',jsonb_build_array(gen_random_uuid()))); raise assert_failure; exception when raise_exception then assert sqlerrm like '%inválidas%'; end;
 perform public.rpg9_operar(s.id,'adquirir_no_arvore',d||'{"excecao":true,"confirmar":true,"motivo":"Ensaio reversível"}');
 reset role;
 -- Confere a aquisição comum normal na outra ficha, sem gastar PE.
 update rpg9.fichas set nivel=2,atributos=jsonb_set(atributos,'{A}','2') where id=outro.id;
 perform set_config('request.jwt.claim.sub',outro.dono_id::text,true); set local role authenticated;
 perform public.rpg9_operar(s.id,'adquirir_no_arvore',jsonb_build_object('ficha_id',outro.id,'no_id',postura.id,'revisao',postura.revisao));
 perform public.rpg9_operar(s.id,'adquirir_no_arvore',jsonb_build_object('ficha_id',outro.id,'no_id',golpe.id,'revisao',golpe.revisao));
 perform public.rpg9_operar(s.id,'adquirir_no_arvore',jsonb_build_object('ficha_id',outro.id,'no_id',estudo.id,'revisao',estudo.revisao));
 perform public.rpg9_operar(s.id,'adquirir_no_arvore',jsonb_build_object('ficha_id',outro.id,'no_id',comum.id,'revisao',comum.revisao));
 reset role;
 assert exists(select from rpg9.vinculos where ficha_id=outro.id and carta_id=comum.carta_id and no_monte and quantidade=1);
 -- Remova apenas aquisição de postura da ficha temporariamente preparada para o teste de visibilidade seguinte.
 delete from rpg9.arvore_aquisicoes where ficha_id=outro.id and no_id=postura.id;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true); set local role authenticated;
 -- Novos requisitos não revogam a aquisição anterior.
 perform public.rpg9_operar(s.id,'salvar_no_arvore',to_jsonb(postura)||'{"nivel":999,"visivel":false,"ativa":false}');
 reset role;
 assert exists(select from rpg9.arvore_aquisicoes where ficha_id=f.id and no_id=comum.id and excepcional and motivo='Ensaio reversível');
 assert exists(select from rpg9.vinculos where ficha_id=f.id and carta_id=comum.carta_id and no_monte and quantidade=1);
 assert (select a.delta from rpg9.ajuste_por_efeitos(s.id,f.id,'D') a)=delta+1;
 -- Terceiro não pode consultar aquisição nem regra estrutural privada.
 perform set_config('request.jwt.claim.sub',outro.dono_id::text,true); set local role authenticated;
 v:=public.estado_da_mesa(s.id);
 assert not exists(select from jsonb_array_elements(v->'estruturas') z where z->>'id'=postura.carta_id::text);
 begin perform public.rpg9_arvore(s.id,f.id); raise assert_failure; exception when raise_exception then assert sqlerrm like '%Ficha indisponível%'; end;
 reset role;
 -- Outra campanha e acesso anônimo.
 set local role authenticated;
 begin perform public.rpg9_arvore((select gen_random_uuid()),f.id); raise assert_failure; exception when raise_exception then assert sqlerrm like '%não pertence%'; end;
 reset role;
 -- A habilidade ativa segue o motor antigo. Preparo isolado de recursos/cena.
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 update rpg9.fichas set pa=8 where id=f.id;
 select * into f from rpg9.fichas where id=f.id;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 set local role authenticated;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','usar_cartas','p_dados',
    jsonb_build_object('ficha_id',f.id,'revisao',f.revisao,'turno',v->'turno','sessao_id',c.sessao_id,'cena_id',c.id,
    'cena_acoes',v->'cena_acoes','turnos_ativos',v->'turnos_ativos','acoes',jsonb_build_array(jsonb_build_object('id',h.id,'revisao',h.revisao,'rolar',false)))));
 reset role;
 assert (select pa=7 from rpg9.fichas where id=f.id);
end $teste$;
rollback;
