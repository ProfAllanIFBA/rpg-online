-- Disponibilidade para novas escolhas, sem ocultar a consulta do mestre.
do $$
declare def text; trecho text;
begin
 def:=pg_get_functiondef('rpg9.estado(uuid)'::regprocedure);
 trecho:='return case when v_mestre then jsonb_build_object(''automacao'',rpg9.auto_painel(p_sala))';
 if strpos(def,trecho)=0 then raise exception 'Projeção inesperada.'; end if;
 def:=replace(def,trecho,$novo$return case when v_mestre then jsonb_build_object('automacao',rpg9.auto_painel(p_sala),
 'conjuntos_inativos',coalesce((select jsonb_agg(distinct componente) from rpg9.conjunto_componentes
 where sala_id=p_sala and not rpg9.conjunto_disponivel(p_sala,componente)),'[]'))$novo$);
 trecho:='f.tipo=''modelo'' and f.modelo_tipo=''jogador''';
 if strpos(def,trecho)=0 then raise exception 'Modelos de jogador inesperados.'; end if;
 def:=replace(def,trecho,trecho||' and rpg9.conjunto_disponivel(p_sala,f.id)');
 trecho:='or (c.inicial and f.tipo=''jogador'' and not f.formacao_confirmada)';
 if strpos(def,trecho)=0 then raise exception 'Cartas iniciais inesperadas.'; end if;
 def:=replace(def,trecho,'or (c.inicial and rpg9.conjunto_disponivel(p_sala,c.id) and f.tipo=''jogador'' and not f.formacao_confirmada)');
 execute def;
end $$;
