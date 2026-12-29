-- Remapear referências internas das habilidades congeladas e dos efeitos iniciais.
do $$
declare d text;
begin
 d:=pg_get_functiondef('rpg9.bestiario_operar(public.salas,jsonb)'::regprocedure);
 d:=replace(d,'mapa:=rpg9.bestiario_clonar_estrutura(s.id,f.raca_id,true)||rpg9.bestiario_clonar_estrutura(s.id,f.arquetipo_id,true);',
 $novo$mapa:=rpg9.bestiario_clonar_estrutura(s.id,f.raca_id,true)||rpg9.bestiario_clonar_estrutura(s.id,f.arquetipo_id,true);
    update rpg9.cartas k set uso=rpg9.bestiario_remap(k.uso,mapa),tatica=rpg9.bestiario_remap(k.tatica,mapa)
     where k.sala_id=s.id and k.id in(select value::uuid from jsonb_each_text(mapa));$novo$);
 d:=replace(d,'''efeito'',efeito||jsonb_build_object','''efeito'',rpg9.bestiario_remap(efeito,mapa)||jsonb_build_object');
 execute d;
end $$;
