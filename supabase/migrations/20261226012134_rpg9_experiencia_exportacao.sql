-- Exportação autorizada e invalidação da projeção ao editar a tabela.
create index xp_saldos_ficha on rpg9.xp_saldos(ficha_id);
create index xp_historico_fk_ficha on rpg9.xp_historico(ficha_id);
create function rpg9.xp_exportar(s uuid,mestre boolean) returns jsonb
language sql stable set search_path='' as $$
 select rpg9.xp_consultar(s,null)||jsonb_build_object(
  'historico',coalesce((select jsonb_agg(jsonb_build_object(
    'lote_id',h.lote_id,'ficha_id',h.ficha_id,'nome',f.nome,'categoria',l.categoria,'motivo',l.motivo,
    'delta',l.delta,'criado_em',l.criado_em,'xp_anterior',h.xp_anterior,'xp_atual',h.xp_atual,
    'nivel_anterior',h.nivel_anterior,'nivel_atual',h.nivel_atual,'pe_creditado',h.pe_creditado
  ) order by l.criado_em,l.id,h.ficha_id)
  from rpg9.xp_historico h join rpg9.xp_lotes l on l.sala_id=h.sala_id and l.id=h.lote_id
  join rpg9.fichas f on f.id=h.ficha_id and f.sala_id=s
  where h.sala_id=s and (mestre or f.dono_id=auth.uid())),'[]'),
  'lotes',case when mestre then coalesce((select jsonb_agg(to_jsonb(l)-'sala_id' order by l.criado_em,l.id)
      from rpg9.xp_lotes l where l.sala_id=s),'[]') else '[]'::jsonb end)
$$;
revoke all on function rpg9.xp_exportar(uuid,boolean) from public,anon,authenticated;
do $mig$
declare f text:=pg_get_functiondef('public.mesa_exportar_campanha(uuid)'::regprocedure);
 antigo text:='jsonb_build_object(''diario'',rpg9.projetar_diario(p_sala,mestre,null))';
 novo text:='jsonb_build_object(''diario'',rpg9.projetar_diario(p_sala,mestre,null),''experiencia'',rpg9.xp_exportar(p_sala,mestre))';
begin
 if strpos(f,antigo)=0 then raise exception 'Exportação divergiu da base 32.'; end if;
 execute replace(f,antigo,novo);
end $mig$;
do $mig$
declare f text:=pg_get_functiondef('rpg9.xp_operar(uuid,text,jsonb)'::regprocedure);
 antigo text:='revisao=xp_config.revisao+1;';
 novo text:='revisao=xp_config.revisao+1;
   perform realtime.send(''{}''::jsonb,''rpg9_alterado'',''mesa-''||s::text,true);';
begin
 if strpos(f,antigo)=0 then raise exception 'Configuração XP divergiu.'; end if;
 execute replace(f,antigo,novo);
end $mig$;
