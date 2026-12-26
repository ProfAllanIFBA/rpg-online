-- Integridade de referências e de pedidos de Oficina.
create index acampamentos_sala on rpg9.acampamentos(sala_id);
create index acampamento_atividades_sala on rpg9.acampamento_atividades(sala_id);
create index acampamento_tarefas_atividade on rpg9.acampamento_tarefas(atividade_id);
create index acampamento_tarefas_trabalho on rpg9.acampamento_tarefas(trabalho_id);
do $fix$
declare d text:=pg_get_functiondef('rpg9.acampamento_operar(uuid,uuid,text,jsonb)'::regprocedure);
begin
 d:=replace(d,'if a.tipo in (''fabricacao'',''reparacao'') then','if a.tipo in (''fabricacao'',''reparacao'') then
   if exists(select from rpg9.trabalhos where id=idpedido) then raise exception ''Identificador já utilizado na Oficina.''; end if;');
 d:=replace(d,'if a.regra?''teste'' then','if a.regra?''teste'' then
    perform rpg9.conferir_condicao(s,f.id,''teste'');');
 execute d;
end $fix$;
create function rpg9.acampamento_saida() returns trigger language plpgsql set search_path='' as $$
declare t record;
begin
 if tg_table_name='elenco' then
  if old.participa and not new.participa then
   for t in select id from rpg9.acampamento_tarefas where cena_id=new.cena_id and ficha_id=new.ficha_id and estado='andamento' order by id loop
    perform rpg9.acampamento_encerrar(t.id,'interrompida','Personagem deixou a cena.');
   end loop;
  end if;
 else
  if new.sessao_ativa_id is distinct from old.sessao_ativa_id then
   for t in select a.id from rpg9.acampamento_tarefas a join rpg9.cenas c on c.id=a.cena_id where a.sala_id=new.sala_id and a.estado='andamento' and c.sessao_id is distinct from new.sessao_ativa_id order by a.id loop
    perform rpg9.acampamento_encerrar(t.id,'interrompida','Sessão alterada.');
   end loop;
  end if;
 end if;
 return null;
end $$;
create trigger acampamento_saida_elenco after update of participa on rpg9.elenco for each row execute function rpg9.acampamento_saida();
create trigger acampamento_saida_sessao after update of sessao_ativa_id on rpg9.mesas for each row execute function rpg9.acampamento_saida();
revoke all on function rpg9.acampamento_saida() from public,anon,authenticated;