-- Instalação única, sem criar conta, ficha, sala ou sessão.
do $piloto$
declare
 s public.salas; c rpg9.cenas; f rpg9.fichas;
 m uuid:=gen_random_uuid(); o uuid:=gen_random_uuid(); chave uuid; premio uuid; g jsonb;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza' and estado='aberta';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11' and dono_id is not null;
 if exists(select from rpg9.fluxos where sala_id=s.id and nome='Baú das marés · 39') then return; end if;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 insert into rpg9.cartas(sala_id,nome,tipo,texto,uso) values(s.id,'Chave das marés · 39','Item','Abre a fechadura do baú das marés.','{}') returning id into chave;
 insert into rpg9.cartas(sala_id,nome,tipo,texto,uso) values(s.id,'Pérola do farol · 39','Item','Recompensa experimental do baú das marés.','{}') returning id into premio;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','salvar_objeto','p_dados',
  jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id,'id',o,'nome','Nicho das marés · 39','tipo','bau','raio',0,'x',7300,'y',3100,
   'solucoes','[{"nome":"Examinar o nicho"}]'::jsonb,'sucesso','{"narrativa":"Há um baú no nicho. Consulte Eventos na Cena."}'::jsonb,
   'falha','{}'::jsonb,'itens','[]'::jsonb)));
 g:=jsonb_build_object('formato',1,'blocos',jsonb_build_array(
  jsonb_build_object('id','inicio','tipo','inicio','fonte','objeto:'||o||'::true','sim','bau'),
  '{"id":"bau","tipo":"mensagem","texto":"Você encontra um baú trancado. Uma onda está gravada na fechadura.","sim":"chave"}'::jsonb,
  jsonb_build_object('id','chave','tipo','item','alvo',chave,'sim','perola','nao','tentar'),
  '{"id":"tentar","tipo":"escolha","texto":"Você está sem a chave. Quer tentar abrir a fechadura?","positivo":"Tentar abrir","negativo":"Recuar","sim":"gazua","nao":"fim"}'::jsonb,
  '{"id":"gazua","tipo":"teste","texto":"Abrir a fechadura","atributo":"A","nd":12,"pa":0,"sim":"perola","nao":"agulha"}'::jsonb,
  jsonb_build_object('id','perola','tipo','premio','chave','tesouro','alvo',premio,'quantidade',1,'sim','aberto'),
  '{"id":"aberto","tipo":"mensagem","texto":"A tampa está aberta. A luz do farol ilumina o interior do baú.","sim":"fim"}'::jsonb,
  '{"id":"agulha","tipo":"recurso","alvo":"FV","valor":-1,"sim":"ferida"}'::jsonb,
  '{"id":"ferida","tipo":"mensagem","texto":"Uma agulha fere sua mão. Você perde 1 FV. O baú continua trancado.","sim":"fim"}'::jsonb,
  '{"id":"fim","tipo":"fim"}'::jsonb));
 perform public.rpg9_fluxos(s.id,c.id,'salvar',jsonb_build_object('id',m,'nome','Baú das marés · 39','revisao',0,'grafo',g));
 perform public.rpg9_fluxos(s.id,c.id,'ativar',jsonb_build_object('id',m,'revisao',1));
 assert exists(select from rpg9.elenco where cena_id=c.id and ficha_id=f.id and participa);
end $piloto$;
