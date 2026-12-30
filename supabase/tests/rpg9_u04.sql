-- Pátio de treino, NPC e convidado existentes. Rodar o arquivo inteiro.
-- Dado real, ajustes temporários para tornar determinísticos acerto e falha.
begin;
set local plpgsql.check_asserts = on;
set local lock_timeout = '3s';
create function pg_temp.acao_u04(s uuid,c uuid,a text,d jsonb) returns jsonb language sql as $$
 select public.rpg9_na_cena(s,c,'rpg9_operar',jsonb_build_object('p_acao',a,'p_dados',d))
$$;
do $ensaio$
declare
 s public.salas; c rpg9.cenas; f rpg9.fichas; npc rpg9.fichas; k rpg9.cartas; a rpg9.acoes_cartas;
 ctx jsonb; d jsonb; v jsonb; antes int; fv int; t uuid; ajuda jsonb; res jsonb; fila jsonb; decisao uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 12 · Pátio de treino' and estado='aberta';
 select * into strict npc from rpg9.fichas where sala_id=s.id and nome='Espadachim';
 select * into strict k from rpg9.cartas where sala_id=s.id and codigo='rpg9-lab02-espada';
 select j.* into strict f from rpg9.fichas j join rpg9.elenco l on l.ficha_id=j.id
   where l.cena_id=c.id and l.participa and j.dono_id<>s.mestre_id and j.tipo='jogador'
   and exists (select from rpg9.acoes_cartas x where x.cena_id=c.id and x.alvejado_id=j.id and x.situacao='pendente');
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 insert into rpg9.elenco(sala_id,cena_id,ficha_id,x,y) values(s.id,c.id,npc.id,3400,5800)
   on conflict (cena_id,ficha_id) do update set participa=true,visivel=true;
 update rpg9.cenas set vez=null,turnos_ativos=true where id=c.id;
 update rpg9.fichas set pa=8,usos_cartas_turno='{}',usos_categorias_turno='{}',atuais=atuais||'{"A":-99,"V":-99,"F":-99}'
   where id=f.id;
 update rpg9.fichas set pa=8,usos_cartas_turno='{}',usos_categorias_turno='{}',atuais=atuais||'{"F":2}'
   where id=npc.id returning * into npc;
 update rpg9.cartas set uso=jsonb_set(uso,'{consequencia,independentes,0,falha}',
    '{"titulo":"Paralisia U04","duracao":2,"publico":true,"restricoes":{"movimento":true,"escape":{"atributo":"F","nd":99,"pa":1,"limite":2},"ajuda_pa":1}}')
    where id=k.id returning * into k;
 ctx:=jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id,'turno',c.turno,'turnos_ativos',true,
     'cena_acoes',(select cena_acoes from rpg9.mesas where sala_id=s.id));
 perform pg_temp.acao_u04(s.id,c.id,'automacao_configurar',ctx||jsonb_build_object(
    'escopo','mesa','mecanismo','todos','nivel','manual','revisao',rpg9.auto_revisao(s.id)));
 select count(*) into antes from rpg9.acoes_cartas x where x.cena_id=c.id and x.alvejado_id=f.id and x.defesa is null and x.situacao='pendente';
 assert antes>=1;
 fv:=(f.forcas#>>'{FV,atual}')::int;
 d:=ctx||jsonb_build_object('ficha_id',npc.id,'revisao',npc.revisao,'acoes',jsonb_build_array(
     jsonb_build_object('id',k.id,'revisao',k.revisao,'rolar',true,'bonus',0,'alvo_id',f.id,'atributo_defesa','A')));
 res:=pg_temp.acao_u04(s.id,c.id,'usar_cartas',d);
 assert res?'evento';
 select * into strict a from rpg9.acoes_cartas where cena_id=c.id and ficha_id=npc.id and carta_id=k.id and situacao='pendente';
 begin
   perform pg_temp.acao_u04(s.id,c.id,'usar_cartas',d);
   raise assert_failure;
 exception when raise_exception then assert sqlerrm ilike '%mudou%',sqlerrm; end;
 assert (select pa=7 from rpg9.fichas where id=npc.id);
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
 assert jsonb_array_length(v->'defesas_pendentes')=antes+1;
 d:=ctx||jsonb_build_object('id',a.id,'resposta','rolar');
 perform pg_temp.acao_u04(s.id,c.id,'responder_ataque',d);
 begin perform pg_temp.acao_u04(s.id,c.id,'responder_ataque',d);
 exception when raise_exception then null; end;
 reset role;
 assert (select (defesa->>'acertou')::boolean from rpg9.acoes_cartas where id=a.id);
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 d:=ctx||jsonb_build_object('id',a.id,'decisao','aplicar','alvos',jsonb_build_array(f.id));
 perform pg_temp.acao_u04(s.id,c.id,'resolver_acao',d);
 perform pg_temp.acao_u04(s.id,c.id,'resolver_acao',d);
 assert (select (forcas#>>'{FV,atual}')::int=fv-(a.dados->>'potencia')::int from rpg9.fichas where id=f.id);
 assert (select count(*)=1 from rpg9.operacoes where recurso=a.id and tipo='acoes_cartas' and depois->>'situacao'='aplicada');
 select coalesce(jsonb_agg(x->>'id'),'[]') into fila from jsonb_array_elements(
    public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}')#>'{automacao,fila}') x;
 select id into strict t from rpg9.testes_direcionados where regra->>'acao_origem'=a.id::text;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 v:=public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}');
 assert jsonb_array_length(v->'defesas_pendentes')=antes;
 assert exists (select from jsonb_array_elements(v->'testes_pendentes') z where z->>'id'=t::text);
 d:=ctx||jsonb_build_object('id',t);
 perform pg_temp.acao_u04(s.id,c.id,'rolar_teste_direcionado',d);
 begin perform pg_temp.acao_u04(s.id,c.id,'rolar_teste_direcionado',d);
 exception when raise_exception then null; end;
 reset role;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 select (x->>'id')::uuid into strict decisao from jsonb_array_elements(
    public.rpg9_na_cena(s.id,c.id,'estado_da_mesa','{}')#>'{automacao,fila}') x
    where x->>'mecanismo'='resistencia' and not (fila ? (x->>'id'));
 d:=ctx||jsonb_build_object('id',decisao,'decisao','confirmar');
 perform pg_temp.acao_u04(s.id,c.id,'automacao_decidir',d);
 perform pg_temp.acao_u04(s.id,c.id,'automacao_decidir',d);
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 assert (select count(*)=1 from rpg9.efeitos where id=t and titulo='Paralisia U04');
 d:=ctx||jsonb_build_object('ficha_id',f.id,'efeito_id',t,'tentativas',0,'pedido',gen_random_uuid(),
    'revisao',(select revisao_condicao from rpg9.efeitos where id=t));
 perform pg_temp.acao_u04(s.id,c.id,'escapar_condicao',d);
 perform pg_temp.acao_u04(s.id,c.id,'escapar_condicao',d);
 assert (select pa=7 from rpg9.fichas where id=f.id) and rpg9.tentativas_de_escape(t,f.id)=1;
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 ajuda:=ctx||jsonb_build_object('ficha_id',npc.id,'alvo_id',f.id,'efeito_id',t,'pedido',gen_random_uuid(),
    'revisao',(select revisao_condicao from rpg9.efeitos where id=t));
 perform pg_temp.acao_u04(s.id,c.id,'ajudar_condicao',ajuda);
 perform pg_temp.acao_u04(s.id,c.id,'ajudar_condicao',ajuda);
 assert (select encerrado from rpg9.efeitos_alvos where efeito_id=t and ficha_id=f.id);
 assert (select pa=6 from rpg9.fichas where id=npc.id);
 assert (select count(*)=antes from rpg9.acoes_cartas x where x.cena_id=c.id and x.alvejado_id=f.id and x.defesa is null and x.situacao='pendente');
end $ensaio$;
select 'U04 · Defesa, dano, resistência, tentativa e ajuda' as resultado;
rollback;
