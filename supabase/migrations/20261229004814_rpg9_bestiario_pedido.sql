do $$
declare d text;
begin
 d:=pg_get_functiondef('rpg9.bestiario_operar(public.salas,jsonb)'::regprocedure);
 d:=replace(d,'pedido uuid:=','v_pedido uuid:=');
 d:=replace(d,'if pedido is null','if v_pedido is null');
 d:=replace(d,'bestiario_operar.pedido','v_pedido');
 d:=replace(d,'f.revisao,pedido,cfg.imagem','f.revisao,v_pedido,cfg.imagem');
 d:=replace(d,'values(s.id,pedido,d,a)','values(s.id,v_pedido,d,a)');
 execute d;
end $$;
