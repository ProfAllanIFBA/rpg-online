-- 49-B. As regras continuam nas funções existentes. O cliente nunca escolhe
-- custos, resultados calculados ou qual função SQL será executada.
alter table rpg9.rolagens_fisicas drop constraint rolagens_fisicas_operacao_check,
 add constraint rolagens_fisicas_operacao_check check(operacao in ('rolar','rolar_teste_direcionado','motor'));

create function rpg9.presencial49(s uuid) returns boolean language sql volatile set search_path='' as $$
 select exists(select from rpg9.rolagens_fisicas r
    where r.sala_id=s and r.pedido=nullif(current_setting('rpg9.pedido49',true),'')::uuid
    and r.mestre_id=auth.uid() and r.operacao='motor' and r.resultado is null)
$$;

create function rpg9.natural49(faces int,rotulo text) returns int
language plpgsql set search_path='' as $$
declare
 s uuid:=nullif(current_setting('rpg9.sala49',true),'')::uuid;
 n int; v jsonb; x numeric; info jsonb;
begin
 if s is null then return rpg9.rolar_dx(faces); end if;
 if not rpg9.presencial49(s) then raise insufficient_privilege; end if;
 n:=current_setting('rpg9.indice49')::int;
 info:=jsonb_build_object('faces',faces,'uso',rotulo,'numero',n+1);
 v:=current_setting('rpg9.fila49')::jsonb->n;
 -- A exceção desfaz inclusive custos, gatilhos e lançamentos do próprio pedido.
 if v is null then
   raise exception using errcode='P4949',message='Aguardando dado físico',detail=info::text;
 end if;
 if v-'natural' is distinct from info or jsonb_typeof(v->'natural') is distinct from 'number' then
   raise exception 'A sequência ou o dado mudou. Reabra a ação.';
 end if;
 x:=(v->>'natural')::numeric;
 if x<>trunc(x) or x not between 1 and faces then raise exception 'Natural inteiro de 1 a % esperado.',faces; end if;
 perform set_config('rpg9.indice49',(n+1)::text,true);
 return x::int;
end $$;

create function rpg9.motor_fisico49(s public.salas,d jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
 p uuid:=(d->>'pedido')::uuid; nome text:=d->>'rpc'; args jsonb:=d->'args';
 a text:=args->>'p_acao'; v jsonb:=args->'p_dados'; fila jsonb:=d->'naturais';
 c uuid:=rpg9.cena_atual(); sess uuid:=rpg9.sessao_ativa(s.id);
 detalhe text; anterior rpg9.rolagens_fisicas; r jsonb; digital boolean:=d->'digital'='true'::jsonb;
begin
 if s.modo<>'rpg9' or s.mestre_id is distinct from auth.uid() then raise insufficient_privilege; end if;
 if p is null or nome is null or jsonb_typeof(args) is distinct from 'object'
    or jsonb_typeof(fila) is distinct from 'array' or jsonb_array_length(fila)>256
    or jsonb_typeof(d->'digital') is distinct from 'boolean' or (digital and fila<>'[]')
    or not(d?&array['cena_id','sessao_id']) or (d->>'cena_id')::uuid is distinct from c
    or (d->>'sessao_id')::uuid is distinct from sess
    or (args?'p_cena' and (args->>'p_cena')::uuid is distinct from c)
    or (c is not null and not exists(select from rpg9.cenas where sala_id=s.id and id=c and estado='aberta' and sessao_id is not distinct from sess))
    or nullif(current_setting('rpg9.pedido49',true),'') is not null
 then raise exception 'Confira o pedido, a cena ativa e a sessão.'; end if;
 perform pg_advisory_xact_lock(hashtextextended(s.id::text,704));
 select * into anterior from rpg9.rolagens_fisicas where sala_id=s.id and pedido=p;
 if found then
   if anterior.operacao<>'motor' or anterior.dados<>d or anterior.mestre_id<>auth.uid()
   then raise exception 'Pedido reutilizado com outros dados.'; end if;
   return anterior.resultado;
 end if;
 insert into rpg9.rolagens_fisicas(sala_id,pedido,mestre_id,cena_id,sessao_id,operacao,dados)
 values(s.id,p,auth.uid(),c,sess,'motor',d);
 perform set_config('rpg9.pedido49',p::text,true);
 perform set_config('rpg9.sala49',case when digital then '' else s.id::text end,true);
 perform set_config('rpg9.indice49','0',true);
 perform set_config('rpg9.fila49',fila::text,true);
 case
 when nome='rpg9_operar' and a in ('usar_cartas','intervencao_rapida','responder_ataque','rolar_avulsa',
   'rolar_teste_direcionado','rolar_teste','rolar_npc','iniciar_trabalho','escapar_condicao','ajudar_condicao',
   'improvisacao','interagir_objeto','improvisar_objeto','confirmar_npc','defesa_npc','automacao_npc','automacao_decidir',
   'avancar','avancar_relogio','resolver_acao','validar_avulsa','reacao') then
    if v ?| array['dado_fisico','pedido_fisico'] then raise exception 'Use apenas uma origem de dado.'; end if;
    r:=rpg9.operar(s.id,a,v);
 when nome in ('rpg9_dupla','rpg9_tatica','rpg9_investigar') then
    r:=rpg9.pedido_na_cena(s.id,c,nome,args);
 when nome='rpg9_encontros' then r:=public.rpg9_encontros(s.id,c,a,v);
 when nome='rpg9_fluxos' then r:=public.rpg9_fluxos(s.id,c,a,v);
 when nome='rpg9_alterar_identificacao' then r:=public.rpg9_alterar_identificacao(s.id,a,v);
 when nome='rpg9_alterar_acampamento' then r:=public.rpg9_alterar_acampamento(s.id,c,a,v);
 when nome='rpg9_confirmar_viagem' then r:=public.rpg9_confirmar_viagem(s.id,v);
 else raise exception 'Operação híbrida desconhecida.'; end case;
 if current_setting('rpg9.indice49')::int<>jsonb_array_length(fila) then
   raise exception 'Há dados excedentes ou a ação já foi resolvida.';
 end if;
 perform set_config('rpg9.sala49','',true);
 perform set_config('rpg9.pedido49','',true);
 perform set_config('rpg9.fila49','',true);
 update rpg9.rolagens_fisicas set resultado=coalesce(r,'null'::jsonb) where sala_id=s.id and pedido=p;
 return r;
exception when sqlstate 'P4949' then
 get stacked diagnostics detalhe=pg_exception_detail;
 return jsonb_build_object('proximo49',detalhe::jsonb);
end $$;
revoke all on function rpg9.presencial49(uuid),rpg9.natural49(int,text),rpg9.motor_fisico49(public.salas,jsonb) from public,anon,authenticated;

-- Alterações localizadas, conferidas contra as definições instaladas.
do $patch$
declare x record; f text;
begin
 for x in select * from (values
 ('rpg9.operar(uuid,text,jsonb)','if p_acao=''fisico_rolar'' then',
  $v$if p_acao='fisico_motor' then return rpg9.motor_fisico49(rpg9.acesso(p_sala,true),p_dados); end if;
 if p_acao='fisico_rolar' then$v$),
 ('rpg9.dados_da_carta(rpg9.cartas,rpg9.fichas,integer,integer)','dado_acerto := rpg9.rolar_dx(faces)',
  $v$dado_acerto := rpg9.natural49(faces,'Acerto / defesa · '||p_ficha.nome||' · '||p_carta.nome)$v$),
 ('rpg9.dados_da_carta(rpg9.cartas,rpg9.fichas,integer,integer)','dado_efeito := rpg9.rolar_dx(faces)',
  $v$dado_efeito := rpg9.natural49(faces,'Dano / efeito 1d* · '||p_ficha.nome||' · '||p_carta.nome)$v$),
 ('rpg9.responder_ataque(public.salas,jsonb)','rpg9.rolar_dx(faces)',$v$rpg9.natural49(faces,'Defesa · '||ficha.nome)$v$),
 ('rpg9.resistencia_avulsa(public.salas,text,jsonb)','rpg9.rolar_dx(faces)',$v$rpg9.natural49(faces,'Resistência avulsa · '||f.nome)$v$),
 ('rpg9.dado_fisico_ou_digital(public.salas,jsonb,integer)','rpg9.rolar_dx(faces)',$v$rpg9.natural49(faces,'Teste direcionado / resistência')$v$),
 ('rpg9.rolar_teste(public.salas,text,jsonb)','rpg9.rolar_dx(v_teste.faces_dado)',$v$rpg9.natural49(v_teste.faces_dado,'Teste · '||v_teste.titulo)$v$),
 ('rpg9.iniciar_trabalho(public.salas,jsonb)','rpg9.rolar_dx(faces)',$v$rpg9.natural49(faces,'Oficina · '||ficha.nome)$v$),
 ('rpg9.recuperar_condicao(public.salas,text,jsonb)','rpg9.rolar_dx(faces)',$v$rpg9.natural49(faces,'Recuperação · '||ficha.nome)$v$),
 ('rpg9.improviso_executar(public.salas,rpg9.improvisos)','dado:=rpg9.rolar_dx(faces)',$v$dado:=rpg9.natural49(faces,'Improviso · '||f.nome)$v$),
 ('rpg9.improviso_executar(public.salas,rpg9.improvisos)','rpg9.rolar_dx(faces)',$v$rpg9.natural49(faces,'Oposição · '||oponente.nome)$v$),
 ('rpg9.investigar(public.salas,uuid,jsonb)','rpg9.rolar_dx(faces_)',$v$rpg9.natural49(faces_,'Investigação')$v$),
 ('rpg9.investigar(public.salas,uuid,jsonb)','rpg9.rolar_dx(h.faces)',$v$rpg9.natural49(h.faces,'Investigação individual')$v$),
 ('rpg9.sortear_encontro(rpg9.tabelas_encontros,rpg9.mesas,text,uuid,uuid,uuid)','rpg9.rolar_dx(faces)',$v$rpg9.natural49(faces,'Encontro')$v$),
 ('rpg9.acampamento_operar(uuid,uuid,text,jsonb)','rpg9.rolar_dx(faces)',$v$rpg9.natural49(faces,'Acampamento')$v$),
 ('rpg9.fluxo_avancar(public.salas,rpg9.fluxo_execucoes,text,text)','rpg9.rolar_dx(x.faces)',$v$rpg9.natural49(x.faces,'Evento')$v$),
 ('public.rpg9_alterar_identificacao(uuid,text,jsonb)','rpg9.rolar_dx(faces)',$v$rpg9.natural49(faces,'Identificação')$v$),
 ('rpg9.publicar_dado(uuid,text)','p_conteudo, auth.uid()',$v$p_conteudo||case when nullif(current_setting('rpg9.sala49',true),'')=p_sala::text and nullif(current_setting('rpg9.indice49',true),'')::int>0 then ' · Dado físico (mestre)' else '' end, auth.uid()$v$),
 -- O mestre registra pela ficha em sessão presencial, sem alterar auth.uid().
 ('rpg9.responder_ataque(public.salas,jsonb)','ficha.dono_id is distinct from auth.uid()', 'ficha.dono_id is distinct from auth.uid() and not (mestre and rpg9.presencial49(p_sala.id))'),
 ('rpg9.resistencia_avulsa(public.salas,text,jsonb)','f.dono_id is distinct from auth.uid()', 'f.dono_id is distinct from auth.uid() and not (mestre and rpg9.presencial49(s.id))'),
 ('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)', $v$mestre and p_dados?'dado_fisico'$v$, $v$mestre and (p_dados?'dado_fisico' or rpg9.presencial49(p_sala.id))$v$),
 ('rpg9.investigar(public.salas,uuid,jsonb)', $v$acao='rolar' and not rpg9.controla_investigacao(c,personagem)$v$,
  $v$acao='rolar' and not rpg9.controla_investigacao(c,personagem) and not (mestre and rpg9.presencial49(s.id))$v$),
 ('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)', $v$if p_dados?'dado_fisico' then$v$,
  $v$if p_dados?'dado_fisico' or nullif(current_setting('rpg9.sala49',true),'')=p_sala.id::text then$v$),
 ('rpg9.operar_dupla(public.salas,uuid,jsonb)','rpg9.controlador_dupla(s,p.fichas[papel]) is distinct from auth.uid()',
 'rpg9.controlador_dupla(s,p.fichas[papel]) is distinct from auth.uid() and not (mestre and rpg9.presencial49(s.id))'),
 ('rpg9.rolar_teste(public.salas,text,jsonb)',$v$and etapa = v_teste.etapa and usuario_id = auth.uid()
          and lado = v_lado and estado = 'liberada'$v$,
 $v$and etapa = v_teste.etapa and estado = 'liberada' and
          case when v_mestre and rpg9.presencial49(p_sala.id) and p_dados?'jogador49'
            then usuario_id=(p_dados->>'jogador49')::uuid and lado=p_dados->>'lado49'
            else usuario_id=auth.uid() and lado=v_lado end$v$)
 ) as m(fn,antes,depois) loop
   f:=pg_get_functiondef(x.fn::regprocedure);
   if strpos(f,x.antes)=0 then raise exception 'Motor divergente em %',x.fn; end if;
   execute replace(f,x.antes,x.depois);
 end loop;
end $patch$;
-- Recibo privado, sem cópia do conteúdo ou credenciais. A origem pode desaparecer.
create table rpg9.exportacoes49(
 selo text primary key, mestre uuid not null, origem uuid not null,
 criado_em timestamptz not null default now(), destino uuid references public.salas(id) on delete set null
);
alter table rpg9.exportacoes49 enable row level security;
revoke all on rpg9.exportacoes49 from public,anon,authenticated;
create index exportacoes49_destino on rpg9.exportacoes49(destino);

-- Lista fechada, na ordem das dependências. As bibliotecas por conta permanecem
-- na conta. Cópias de campanha, edições instaladas e históricos viajam com a sala.
create function rpg9.tabelas49() returns text[] language sql immutable set search_path='' as $$
 select array[

    'salas','participantes','sessoes','mesas','midia',
    'automacao','diario','intervencoes_mestre','pinos','regras_elementais',
    'tecnicas','xp_config','xp_lotes','automacao_origens','aventura_instancias',
    'bestiario_lotes','categorias_cartas','comercio_mercadores','comercio_moedas','comercio_transacoes',
    'conjunto_campanhas','diario_historico','eventos_preparados','improvisos','mundo_decisoes',
    'mundo_historico','propostas_encontros','raridades_itens','receitas','reputacao_entidades',
    'rolagens_fisicas','tarefas','xp_diario','cartas','cenas',
    'chat_marcos','conjunto_componentes','eventos','reputacao_regras','acampamentos',
    'ambientacao_arquivos','ambientacoes','ambientes','arvore_nos','automacao_fila',
    'bestiario_estruturas','comercio_estoques','duplas','efeitos','fichas',
    'fluxos','identificacao_itens','localidades','propostas_taticas','resumos_chat',
    'viagens_mundi','acampamento_atividades','acoes_cartas','arvore_aquisicoes','bestiario_config',
    'bestiario_instancias','bloqueios_basicas','bloqueios_cartas','cartas_em_jogo','cartas_no_chat',
    'chefes','comercio_saldos','comportamentos_npc','destinos_carta','efeitos_alvos',
    'elenco','espolios','excecoes_condicao','exploracoes','fluxo_execucoes',
    'identificacao_conhecimentos','identificacao_tentativas','ocorrencias_manuais','posicoes_mundi','recargas_narrativas',
    'recuperacoes_condicao','regras_invocacao','reputacao_relacoes','rotas_mundi','saidas',
    'tabelas_encontros','testes','testes_direcionados','trabalhos','vinculos',
    'visibilidade','xp_historico','xp_saldos','acampamento_tarefas','chefes_historico',
    'dialogos','fluxo_premios','invocacoes','jogadas','objetos_cena',
    'reacoes_elementais','reputacao_historico','inspecoes','propriedades','segredos',
    'avaliacoes_segredo','descobertas','investigacoes','operacoes' ]::text[]
$$;

create function rpg9.anexos49(s uuid) returns jsonb language sql stable set search_path='' as $$
 select coalesce(jsonb_agg(x order by x#>>'{dados,id}'),'[]') from (
   select jsonb_build_object('tipo','midia','dados',jsonb_build_object('id',id,'cena_id',cena_id)) x
    from rpg9.midia where sala_id=s and estado='ativa'
   union all
   select jsonb_build_object('tipo','ambientacao_arquivos','dados',jsonb_build_object('id',a.id,'cena_id',a.cena_id,'slot',a.slot))
    from rpg9.ambientacao_arquivos a join rpg9.cenas c on c.id=a.cena_id where c.sala_id=s and a.estado='ativa'
 ) arquivos
$$;

create function rpg9.capturar49(s uuid,arquivos jsonb) returns text language plpgsql stable set search_path='' as $$
declare
 t text; predicado text; linhas jsonb; x jsonb; k text; bruto bytea; arq jsonb:='{}';
 dados jsonb:='{}'; origem public.salas:=rpg9.acesso(s);
begin
 if origem.modo<>'rpg9' or origem.mestre_id is distinct from auth.uid() then raise insufficient_privilege; end if;
 -- Mesmos formatos da biblioteca 40, inclusive mídias já incorporadas.
 for x in select value from jsonb_array_elements(rpg9.anexos49(s)) loop
   k:=x#>>'{dados,id}'; bruto:=decode(arquivos->>k,'base64');
   if bruto is null or length(bruto) not between 4 and 8388608 or
      (case when x#>>'{dados,slot}'='audio' then
        substring(bruto,1,3)<>decode('494433','hex') and not (get_byte(bruto,0)=255 and get_byte(bruto,1)>=224)
       else substring(bruto,1,3)<>decode('ffd8ff','hex') or substring(bruto,length(bruto)-1,2)<>decode('ffd9','hex') end)
      then raise exception 'Mídia ausente, inválida ou alterada. Gere novamente o arquivo.'; end if;
   arq:=arq||jsonb_build_object(k,arquivos->>k);
 end loop;
 foreach t in array rpg9.tabelas49() loop
   predicado:=case
     when t='salas' then 'a.id=$1'
     when t='eventos' then 'a.sala=$1::text'
     when t='resumos_chat' then 'a.evento_id in(select id from public.eventos where sala=$1::text)'
     when t='jogadas' then 'a.teste_id in(select id from rpg9.testes where sala_id=$1)'
     when t='ocorrencias_manuais' then 'a.efeito_id in(select id from rpg9.efeitos where sala_id=$1)'
     when t in ('chefes_historico','comportamentos_npc','excecoes_condicao') then
       'a.ficha_id in(select id from rpg9.fichas where sala_id=$1)'
     when t in ('ambientacao_arquivos','ambientacoes','ambientes','avaliacoes_segredo','descobertas',
       'dialogos','exploracoes','inspecoes','investigacoes','saidas','segredos') then
       'a.cena_id in(select id from rpg9.cenas where sala_id=$1)'
     else 'a.sala_id=$1' end;
   if t in ('midia','ambientacao_arquivos') then predicado:=predicado||' and a.estado=''ativa'''; end if;
   execute format('select coalesce(jsonb_agg(to_jsonb(a)-''codigo_convite''),''[]'') from %I.%I a where %s',
     case when t in ('salas','participantes','eventos') then 'public' else 'rpg9' end,t,predicado)
   into linhas using s;
   dados:=jsonb_set(dados,array[t],linhas);
 end loop;
 return jsonb_build_object('versao',2,'sala',s,'exportado_em',statement_timestamp(),'tabelas',dados,'arquivos',arq)::text;
end $$;

-- Remapeia referências inclusive em chaves, listas, instantâneos e caminhos.
-- Identidades de conta, códigos públicos de cartas e IDs de biblioteca são estáveis.
create function rpg9.linha49(j jsonb,mapa jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare
 livres text[]:=array['nome','texto','titulo','descricao','notas','conteudo','itens_livres','imagem','miniatura','codigo','dono_id','usuario_id','mestre_id','autor','editor_id','conjunto'];
 base jsonb:=j-livres; bruto text:=base::text; k text; fora jsonb;
begin
 for k in select distinct m[1] from regexp_matches(bruto,'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}','g') m loop
   if mapa?k then bruto:=replace(bruto,k,mapa->>k); end if;
 end loop;
 select jsonb_object_agg(key,value) into fora from jsonb_each(j) where key=any(livres);
 return bruto::jsonb||coalesce(fora,'{}');
end $$;

-- A carga não dispara novamente ataques, XP, equipamento, convocações nem
-- histórico. Guarda por sala nova e recibo, sem desligar triggers ou FKs do banco.
create function rpg9.carga49(s uuid) returns boolean language sql volatile set search_path='' as $$
 select exists(select from rpg9.exportacoes49 where destino=s and mestre=auth.uid()
    and selo=nullif(current_setting('rpg9.carga49',true),''))
$$;
do $guardas$
declare n text; f text; antes text;
begin
 foreach n in array array['auditar_operacao','acampamento_guardar_oficina','auto_acao','auto_encontro',
  'auto_gravar_origem','aventura_entrada_chefe','conferir_equipamento_novo','filtrar_revelacao',
  'gatilho_equipamento','gatilhos_acao','invocar_no_desfecho','mundo_autoria','proteger_elenco_invocado',
  'proteger_modelo_arvore','proteger_vinculo_obrigatorio','verificar_nivel_vinculo'] loop
   f:=pg_get_functiondef(('rpg9.'||n||'()')::regprocedure);
   if strpos(f,E'\nbegin')=0 then raise exception 'Gatilho divergente: %',n; end if;
   execute regexp_replace(f,E'\nbegin',$v$
begin
 if tg_op<>'DELETE' and nullif(current_setting('rpg9.carga49',true),'') is not null
    and rpg9.carga49((to_jsonb(new)->>'sala_id')::uuid) then return new; end if;
$v$);
 end loop;
 f:=pg_get_functiondef('rpg9.criar_sala(text,text)'::regprocedure);
 antes:='insert into rpg9.cartas (sala_id, nome, tipo, texto, pa, faixas, atributo, publica)';
 if strpos(f,antes)=0 then raise exception 'Criação de sala divergente.'; end if;
 execute replace(f,antes,$v$if exists(select from rpg9.exportacoes49 where selo=current_setting('rpg9.carga49',true)
       and mestre=auth.uid() and destino is null) then
     return v_sala||jsonb_build_object('modo','rpg9','papel','mestre');
    end if;
    $v$||antes);
end $guardas$;

create function rpg9.restaurar49(p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare
 ator uuid:=auth.uid(); texto text:=p->>'retrato'; selo_ text:=encode(sha256(convert_to(texto,'UTF8')),'hex');
 recibo rpg9.exportacoes49; doc jsonb; base jsonb; origem uuid; nova uuid; resultado jsonb;
 nome text:=btrim(p->>'nome'); apelido text; t text; rel regclass; colunas text;
 mapa jsonb; hist jsonb; lote jsonb; n int; contagens jsonb:='{}'; item jsonb; k text;
begin
 select * into recibo from rpg9.exportacoes49 where selo=selo_ and mestre=ator for update;
 if not found then raise exception 'Backup inválido, alterado ou emitido para outra conta.'; end if;
 if recibo.destino is not null then return jsonb_build_object('id',recibo.destino,'reenvio',true); end if;
 doc:=texto::jsonb; origem:=recibo.origem; base:=doc->'tabelas';
 if doc->>'versao'<>'2' or doc->>'sala'<>origem::text or coalesce(length(nome),0) not between 1 and 80
    or base#>>'{salas,0,mestre_id}'<>ator::text or base#>>'{salas,0,modo}'<>'rpg9'
    or p->'confirmar' is distinct from 'true'::jsonb then raise exception 'Confira a cópia e confirme a nova sala.'; end if;
 select a->>'nome' into strict apelido from jsonb_array_elements(base->'participantes') a where a->>'usuario_id'=ator::text;
 perform set_config('rpg9.carga49',selo_,true);
 -- UUID gerado no servidor. Nunca aceitar destino ou chave de criação do arquivo/cliente.
 resultado:=public.mesa_criar_sala('rpg9',nome,apelido,p->>'codigo',gen_random_uuid());
 if resultado?'erro' then
   perform set_config('rpg9.carga49','',true);
   return resultado;
 end if;
 nova:=(resultado->>'id')::uuid;
 if nova is null or nova=origem or not exists(select from public.salas where id=nova and mestre_id=ator and modo='rpg9')
    or exists(select from rpg9.cartas where sala_id=nova) then raise exception 'Não foi possível criar uma sala limpa.'; end if;
 update rpg9.exportacoes49 set destino=nova where selo=selo_;
 -- O histórico da própria inicialização não pertence ao instantâneo.
 delete from rpg9.operacoes where sala_id=nova;
 select jsonb_object_agg(id,case when anexo then overlay(gen_random_uuid()::text placing '8' from 15 for 1)
     else gen_random_uuid()::text end) into mapa
 from (select row_->>'id' id,bool_or(tab in ('midia','ambientacao_arquivos')) anexo
   from jsonb_each(base) e(tab,arr),lateral jsonb_array_elements(arr) row_
   where tab not in ('salas','operacoes','categorias_cartas') and row_?'id'
   group by 1) ids;
 mapa:=coalesce(mapa,'{}')||jsonb_build_object(origem::text,nova);
 -- Chaves derivadas pelo motor da Etapa 03. Recalcular com a sala e os IDs novos
 -- preserva a substituição do passivo e o encerramento ao desequipar.
 for item in select distinct r from jsonb_array_elements(base->'efeitos') e,
   lateral (values(e->'regra_gatilho'),(e->'vinculo_gatilho')) v(r) where r<>'null' loop
   mapa:=mapa||jsonb_build_object(item#>>'{}',gen_random_uuid());
 end loop;
 for item in
   with fichas as (select j->>'id' f from jsonb_array_elements(base->'fichas') j),
   regras as (select j->>'id' carta,j->>'origem_estrutural' pai,g.pos,g.v->>'evento' ev
       from jsonb_array_elements(base->'cartas') j,
       lateral jsonb_array_elements(j#>'{uso,gatilhos}') with ordinality g(v,pos)),
   alvos as (select distinct j->>'ficha_id' alvo from jsonb_array_elements(base->'efeitos_alvos') j)
   select jsonb_build_object('de',chave,'para',valor) from (
     select md5(concat_ws('/',origem,f,carta,pos,ev,alvo))::uuid::text chave,
            md5(concat_ws('/',nova,mapa->>f,mapa->>carta,pos,ev,mapa->>alvo))::uuid valor
       from fichas cross join regras cross join alvos
     union all
     select md5(concat_ws('/',origem,f,coalesce(pai,carta)))::uuid::text,
            md5(concat_ws('/',nova,mapa->>f,mapa->>coalesce(pai,carta)))::uuid
       from fichas cross join regras
   ) chaves where mapa?chave
 loop
   mapa:=jsonb_set(mapa,array[item->>'de'],item->'para');
 end loop;
 select jsonb_object_agg(id,nextval(pg_get_serial_sequence('rpg9.operacoes','id'))) into hist
 from (select (j->>'id')::bigint id from jsonb_array_elements(base->'operacoes') j order by 1) h;
 foreach t in array rpg9.tabelas49() loop
   if jsonb_typeof(base->t) is distinct from 'array' then raise exception 'Tabela ausente: %',t; end if;
   if base->t='[]' then continue; end if;
   select jsonb_agg(rpg9.linha49(j,mapa)) into lote from jsonb_array_elements(base->t) j;
   if t='salas' then
     update public.salas set chat_modo=lote#>>'{0,chat_modo}',dado_modo=lote#>>'{0,dado_modo}',
       turno_usuario=(lote#>>'{0,turno_usuario}')::uuid where id=nova;
   elsif t='participantes' then
     update public.participantes a set chat_autorizado=b.chat_autorizado,dado_autorizado=b.dado_autorizado
       from jsonb_populate_recordset(null::public.participantes,lote) b
       where a.sala_id=nova and a.usuario_id=ator and b.usuario_id=ator;
     -- Só readmitir participantes com permissão ainda vigente e opção explícita.
     if p->'participantes'='true' then
       insert into public.participantes
        select b.* from jsonb_populate_recordset(null::public.participantes,lote) b
        join public.participantes a on a.sala_id=origem and a.usuario_id=b.usuario_id
        join public.salas s on s.id=origem and s.mestre_id=ator
        where b.usuario_id<>ator and b.sala_id=nova;
     end if;
   elsif t='mesas' then
     select string_agg(quote_ident(attname),',' order by attnum) into colunas from pg_attribute
       where attrelid='rpg9.mesas'::regclass and attnum>0 and not attisdropped and attname<>'sala_id';
     execute format('update rpg9.mesas set (%1$s)=(select %1$s from jsonb_populate_record(null::rpg9.mesas,$1)) where sala_id=$2',colunas)
       using lote->0,nova;
   else
     rel:=(case when t='eventos' then 'public.' else 'rpg9.' end||t)::regclass;
     if t='operacoes' then
       select jsonb_agg(j||jsonb_build_object('id',hist->(j->>'id'),'referencia',hist->(j->>'referencia'))) into lote
         from jsonb_array_elements(lote) j;
     end if;
     if t='duplas' then
       -- Assinaturas de custo incluem a sala antiga. Propostas persistem e exigem nova revisão.
       select jsonb_agg(case when j->>'situacao'='pendente' then j||'{"aceites":{}}'::jsonb else j end) into lote
       from jsonb_array_elements(lote) j;
     end if;
     select string_agg(quote_ident(attname),',' order by attnum) into colunas from pg_attribute
       where attrelid=rel and attnum>0 and not attisdropped and attgenerated='';
     execute format('insert into %1$s (%2$s) overriding system value select %2$s from jsonb_populate_recordset(null::%1$s,$1)',rel,colunas)
       using lote;
     get diagnostics n=row_count;
     if n<>jsonb_array_length(lote) then raise exception 'Restauração incompleta em %',t; end if;
   end if;
   contagens:=contagens||jsonb_build_object(t,jsonb_array_length(lote));
 end loop;
 insert into rpg9.aventura_arquivos(id,sala_id,dados)
 select (mapa->>key)::uuid,nova,value from jsonb_each_text(doc->'arquivos');
 perform set_config('rpg9.carga49','',true);
 return jsonb_build_object('id',nova,'nome',nome,'totais',contagens,
   'membros',(select count(*) from public.participantes where sala_id=nova));
end $$;

create function rpg9.portabilidade49(s public.salas,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare retrato text;
begin
 if s.modo<>'rpg9' or s.mestre_id is distinct from auth.uid() then raise insufficient_privilege; end if;
 case p->>'acao'
 when 'anexos' then return rpg9.anexos49(s.id);
 when 'exportar' then
   retrato:=rpg9.capturar49(s.id,p->'arquivos');
   insert into rpg9.exportacoes49(selo,mestre,origem) values(encode(sha256(convert_to(retrato,'UTF8')),'hex'),auth.uid(),s.id)
      on conflict do nothing;
   return jsonb_build_object('retrato',retrato);
 when 'restaurar' then return rpg9.restaurar49(p);
 else raise exception 'Operação de backup inválida.'; end case;
end $$;
revoke all on function rpg9.tabelas49(),rpg9.anexos49(uuid),rpg9.capturar49(uuid,jsonb),
 rpg9.linha49(jsonb,jsonb),rpg9.carga49(uuid),rpg9.restaurar49(jsonb),rpg9.portabilidade49(public.salas,jsonb)
 from public,anon,authenticated;
do $patch$
declare f text:=pg_get_functiondef('rpg9.operar(uuid,text,jsonb)'::regprocedure);
begin
 if strpos(f,'if p_acao=''fisico_rolar'' then')=0 then raise exception 'Etapa 49 ausente.'; end if;
 execute replace(f,'if p_acao=''fisico_rolar'' then',$v$if p_acao='campanha49' then
   return rpg9.portabilidade49(rpg9.acesso(p_sala,true),p_dados);
 end if;
 if p_acao='fisico_rolar' then$v$);
end $patch$;
