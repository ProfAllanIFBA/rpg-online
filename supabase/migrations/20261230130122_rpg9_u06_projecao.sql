-- Evitar colisão entre o resultado da função e a coluna dialogos.resultado.
do $$
declare v text:=pg_get_functiondef('rpg9.pedido_na_cena(uuid,uuid,text,jsonb)'::regprocedure);
begin
 if position('join jsonb_array_elements(resultado->''dialogos'')' in v)=0 then raise exception 'Revisar atividades'; end if;
 execute replace(v,$a$from rpg9.dialogos d
                join jsonb_array_elements(resultado->'dialogos') j on d.id=(j->>'id')::uuid$a$,
 $b$from jsonb_array_elements(resultado->'dialogos') j
                join rpg9.dialogos d on d.id=(j->>'id')::uuid$b$);
end $$;
