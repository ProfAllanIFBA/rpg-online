-- Clonagem da Fortaleza e anexos transitórios. Não escreve objetos no Storage.
begin;
set local plpgsql.check_asserts=on;
do $partes$
declare
 s public.salas; f rpg9.fichas; c uuid; nova uuid; mapa uuid:=gen_random_uuid(); som uuid:=gen_random_uuid();
 foto text; audio text:='SUQzBAAAAAA='; p jsonb; m jsonb; v jsonb; a uuid; b uuid; reparo uuid;
 original rpg9.cartas; hab rpg9.cartas; pacote jsonb; categ text;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select id into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 select * into strict hab from rpg9.cartas where sala_id=s.id and origem_estrutural is not null order by id limit 1;
 select * into strict original from rpg9.cartas where id=hab.origem_estrutural and sala_id=s.id;
 select id into strict reparo from rpg9.cartas where sala_id=s.id and nome='Chamar o lume · Etapa 30';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 -- Arquivos de ensaio com cabeçalho e terminação. Exercita transporte e autorização, não reprodução.
 foto:='/9j/2Q==';
 insert into rpg9.midia(id,sala_id,cena_id,editor_id,estado) values(mapa,s.id,c,s.mestre_id,'ativa');
 insert into rpg9.ambientacao_arquivos(id,cena_id,editor_id,slot,estado,visivel) values(som,c,s.mestre_id,'audio','ativa',false);
 insert into rpg9.categorias_cartas(sala_id,nome) values(s.id,'Arquivo sigiloso QA') returning id into categ;
 update rpg9.cartas set categoria_id=categ where id=reparo;
 p:=jsonb_build_object('nome','Componentes QA','selecao',jsonb_build_array(c,original.id,reparo,
 (select id from rpg9.localidades where sala_id=s.id and nome='Fortaleza do Vale')));
 v:=public.rpg9_biblioteca(s.id,'arquivos',p);
 assert jsonb_array_length(v->'lista')=2;
 begin perform public.rpg9_biblioteca(s.id,'capturar',p||v); assert false;
 exception when raise_exception then assert sqlerrm like 'Mídia%'; end;
 m:=public.rpg9_biblioteca(s.id,'capturar',p||v||jsonb_build_object('arquivos',jsonb_build_object(mapa,foto,som,audio)));
 pacote:=public.rpg9_biblioteca(s.id,'exportar',m);
 assert pacote#>>array['conteudo','arquivos',mapa::text]=foto;
 assert m#>>'{resumo,chefes}'='1' and m#>>'{resumo,fluxos}'='1' and m#>>'{resumo,regras_invocacao}'='1';
 p:=jsonb_build_object('arquivo',pacote,'prefixo','Q40','pedido',gen_random_uuid());
 v:=public.rpg9_biblioteca(s.id,'previa',p);
 assert v->>'previa' is not null,v::text;
 perform public.rpg9_biblioteca(s.id,'instanciar',p||jsonb_build_object('previa',v->'previa'));
 select id into strict nova from rpg9.cenas where sala_id=s.id and nome='Q40 · Etapa 24 · Sob a fortaleza';
 select id into strict a from rpg9.midia where cena_id=nova;
 select id into strict b from rpg9.ambientacao_arquivos where cena_id=nova;
 assert a<>mapa and b<>som and substr(a::text,15,1)='8';
 assert public.rpg9_ler_anexo(s.id,a)=foto and public.rpg9_ler_anexo(s.id,b)=audio;
 assert exists(select from rpg9.chefes where cena_id=nova and atual=1 and efeito_id is null);
 assert exists(select from rpg9.cartas h join rpg9.cartas k on k.id=h.origem_estrutural
   where h.sala_id=s.id and k.id<>original.id and k.texto=original.texto and k.uso=original.uso and h.id<>hab.id
   and h.nome='Q40 · '||hab.nome and h.texto=hab.texto and h.uso=hab.uso);
 assert exists(select from rpg9.cartas k join rpg9.categorias_cartas r on r.id=k.categoria_id and r.sala_id=k.sala_id
   where k.sala_id=s.id and k.nome='Q40 · Chamar o lume · Etapa 30' and r.nome='Q40 · Arquivo sigiloso QA');
 assert exists(select from rpg9.segredos k join rpg9.saidas y on y.cena_id=k.cena_id and y.id=k.saida_id where k.cena_id=nova and k.id=k.saida_id);
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 assert public.estado_da_mesa(s.id)::text not like '%Q40 · Arquivo sigiloso QA%';
 begin perform public.rpg9_ler_anexo(s.id,a); assert false; exception when insufficient_privilege then null; end;
 begin perform public.rpg9_ler_anexo(s.id,b); assert false; exception when no_data_found or insufficient_privilege then null; end;
 reset role;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 perform public.rpg9_operar(s.id,'editar_cena',jsonb_build_object('id',nova,'revisao',1,'nome','Q40 · Etapa 24 · Sob a fortaleza',
   'estado','aberta','fichas',(select jsonb_agg(ficha_id) from rpg9.elenco where cena_id=nova)));
 assert exists(select from rpg9.chefes h join rpg9.comportamentos_npc n using(ficha_id)
   where h.cena_id=nova and h.revisao=1 and h.atual=1 and n.regras#>>'{0,carta_id}'=h.fases#>>'{0,sugestoes,0}');
 delete from rpg9.ambientacao_arquivos where id=b;
 assert not exists(select from rpg9.aventura_arquivos where id=b);
 assert public.rpg9_biblioteca(s.id,'exportar',m)=pacote;
end $partes$;
rollback;
