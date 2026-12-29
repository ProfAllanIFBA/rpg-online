-- Etapa 49: dado físico declarado pelo mestre, sem alterar o gerador digital.
create table rpg9.rolagens_fisicas (
 sala_id uuid not null references rpg9.mesas(sala_id) on delete cascade,
 pedido uuid not null, mestre_id uuid not null, cena_id uuid, sessao_id uuid,
 operacao text not null check(operacao in ('rolar','rolar_teste_direcionado')),
 dados jsonb not null, resultado jsonb, criado_em timestamptz not null default now(),
 primary key(sala_id,pedido)
);
alter table rpg9.rolagens_fisicas enable row level security;
revoke all on rpg9.rolagens_fisicas from public,anon,authenticated;

create function rpg9.dado_fisico_ou_digital(s public.salas,d jsonb,faces int) returns int
language plpgsql set search_path='' as $$
declare valor numeric;
begin
 if not (d?'dado_fisico' or d?'pedido_fisico') then return rpg9.rolar_dx(faces); end if;
 if s.mestre_id is distinct from auth.uid() or not exists(
  select from rpg9.rolagens_fisicas r where r.sala_id=s.id and r.pedido=(d->>'pedido_fisico')::uuid
  and r.mestre_id=auth.uid() and r.resultado is null and r.dados=d-'pedido_fisico'
  and r.cena_id is not distinct from rpg9.cena_atual()
  and r.sessao_id is not distinct from rpg9.sessao_ativa(s.id)
 ) then raise exception 'Registre o dado físico pelo controle exclusivo do mestre.'; end if;
 if d->'faces_esperadas' is distinct from to_jsonb(faces) then
  raise exception using errcode='P9001',message='O dado deste teste mudou. Confira as faces antes de registrar.';
 end if;
 if jsonb_typeof(d->'dado_fisico') is distinct from 'number' then raise exception 'Informe o resultado natural do dado físico.'; end if;
 valor:=(d->>'dado_fisico')::numeric;
 if valor<>trunc(valor) or valor not between 1 and faces then raise exception 'Resultado natural deve ser inteiro entre 1 e %.',faces; end if;
 return valor::int;
end $$;
revoke all on function rpg9.dado_fisico_ou_digital(public.salas,jsonb,int) from public,anon,authenticated;

create function rpg9.registrar_dado_fisico(s public.salas,d jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare p uuid:=(d->>'pedido')::uuid; op text:=d->>'operacao'; v jsonb:=d->'dados';
 anterior rpg9.rolagens_fisicas; res jsonb;
begin
 if s.modo<>'rpg9' or s.mestre_id is distinct from auth.uid() then raise exception 'Somente o mestre RPG 9 pode registrar dados físicos.'; end if;
 if p is null or coalesce(op,'') not in ('rolar','rolar_teste_direcionado') or jsonb_typeof(v) is distinct from 'object'
 or not(v?'dado_fisico' and v?'faces_esperadas') or v?'pedido_fisico'
 or (d->>'cena_id')::uuid is distinct from rpg9.cena_atual()
 or (d->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(s.id)
 or (v->>'sessao_id')::uuid is distinct from rpg9.sessao_ativa(s.id)
 then raise exception 'Confira a operação, dado, sessão e cena antes de registrar.'; end if;
 if (op='rolar' and v-array['dado_fisico','faces_esperadas','ficha_id','atributo','bonus','sessao_id']<>'{}')
 or (op='rolar_teste_direcionado' and v-array['dado_fisico','faces_esperadas','id','sessao_id','cena_id']<>'{}') then
 raise exception 'Campos incompatíveis com a rolagem física.'; end if;
 perform pg_advisory_xact_lock(hashtextextended(s.id::text,704));
 select * into anterior from rpg9.rolagens_fisicas where sala_id=s.id and pedido=p;
 if found then
  if (anterior.operacao,anterior.dados,anterior.mestre_id,anterior.cena_id,anterior.sessao_id)
   is distinct from (op,v,auth.uid(),rpg9.cena_atual(),rpg9.sessao_ativa(s.id)) then raise exception 'Este pedido já foi usado com outros dados.'; end if;
  return anterior.resultado;
 end if;
 if op='rolar_teste_direcionado' and not exists(select from rpg9.testes_direcionados t where t.sala_id=s.id
  and t.id=(v->>'id')::uuid and t.chat_id is not distinct from rpg9.chat_atual(s.id) and t.resolvido_em is null) then
  raise exception 'Teste indisponível ou já resolvido.';
 end if;
 insert into rpg9.rolagens_fisicas(sala_id,pedido,mestre_id,cena_id,sessao_id,operacao,dados)
 values(s.id,p,auth.uid(),rpg9.cena_atual(),rpg9.sessao_ativa(s.id),op,v);
 res:=rpg9.operar(s.id,op,v||jsonb_build_object('pedido_fisico',p));
 if res is null or res='null'::jsonb then raise exception 'A rolagem não foi concluída.'; end if;
 update rpg9.rolagens_fisicas set resultado=res where sala_id=s.id and pedido=p;
 return res;
end $$;
revoke all on function rpg9.registrar_dado_fisico(public.salas,jsonb) from public,anon,authenticated;

do $patch$
declare f text; a text;
begin
 f:=pg_get_functiondef('rpg9.operar(uuid,text,jsonb)'::regprocedure);
 a:='if p_acao=''conjuntos'' then';
 if strpos(f,a)=0 then raise exception 'Motor 48 divergente.'; end if;
 execute replace(f,a,$x$if p_acao='fisico_rolar' then
   s:=rpg9.acesso(p_sala,true);
   return rpg9.registrar_dado_fisico(s,p_dados);
 end if;
 if p_acao='conjuntos' then$x$);
 f:=pg_get_functiondef('rpg9.rolar_avulso(public.salas,jsonb)'::regprocedure);
 a:='v_dado := rpg9.rolar_dx(faces);';
 if strpos(f,a)=0 then raise exception 'Dado avulso divergente.'; end if;
 f:=replace(f,a,'v_dado := rpg9.dado_fisico_ou_digital(p_sala,p_dados,faces);');
 a:='rpg9.publicar_dado(p_sala.id,v_texto)';
 if strpos(f,a)=0 then raise exception 'Chat avulso divergente.'; end if;
 f:=replace(f,a,$x$rpg9.publicar_dado(p_sala.id,v_texto||case when p_dados?'dado_fisico' then ' · Dado físico (mestre)' else '' end)$x$);
 execute f;
 f:=pg_get_functiondef('rpg9.resolver_teste_direcionado(public.salas,text,jsonb)'::regprocedure);
 a:='(ficha.tipo <> ''npc'' and ficha.dono_id is distinct from auth.uid())';
 if strpos(f,a)=0 then raise exception 'Permissão de teste divergente.'; end if;
 f:=replace(f,a,$x$(ficha.tipo <> 'npc' and ficha.dono_id is distinct from auth.uid() and not (mestre and p_dados?'dado_fisico'))$x$);
 a:='dado := rpg9.rolar_dx(teste.faces_dado);';
 if strpos(f,a)=0 then raise exception 'Dado de teste divergente.'; end if;
 f:=replace(f,a,'dado := rpg9.dado_fisico_ou_digital(p_sala,p_dados,teste.faces_dado);');
 a:='|| desfecho),format';
 if strpos(f,a)=0 then raise exception 'Chat de teste divergente.'; end if;
 f:=replace(f,a,$x$|| desfecho || case when p_dados?'dado_fisico' then ' · Dado físico (mestre)' else '' end),format$x$);
 a:='where id = teste.id;
    perform rpg9.disparar_gatilhos';
 if strpos(f,a)=0 then raise exception 'Registro de teste divergente.'; end if;
 f:=replace(f,a,$x$where id = teste.id;
    if p_dados?'dado_fisico' then
       update rpg9.testes_direcionados set resultado=resultado||'{"origem_dado":"fisico"}'::jsonb where id=teste.id;
    end if;
    perform rpg9.disparar_gatilhos$x$);
 execute f;
end $patch$;
