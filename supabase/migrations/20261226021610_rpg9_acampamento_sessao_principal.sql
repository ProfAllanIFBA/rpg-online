do $fix$
declare f regprocedure; d text;
begin
 foreach f in array array['rpg9.acampamento_encerrar(uuid,text,text)'::regprocedure,'rpg9.acampamento_operar(uuid,uuid,text,jsonb)'::regprocedure,'rpg9.acampamento_consultar(uuid,uuid)'::regprocedure] loop
 d:=pg_get_functiondef(f);
 d:=replace(d,'c.sessao_id=m.sessao_ativa_id','c.sessao_id is not distinct from m.sessao_ativa_id');
 d:=replace(d,'x.sessao_id=m.sessao_ativa_id','x.sessao_id is not distinct from m.sessao_ativa_id');
 execute d;
 end loop;
end $fix$;