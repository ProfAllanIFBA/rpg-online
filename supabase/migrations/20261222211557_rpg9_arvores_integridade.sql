create index arvore_nos_carta on rpg9.arvore_nos(carta_id);
create or replace function rpg9.arvore_requisitos(f rpg9.fichas,n rpg9.arvore_nos,mestre boolean) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_array(jsonb_build_object('texto','Nível ≥ '||n.nivel,'ok',f.nivel>=n.nivel))
 || coalesce((select jsonb_agg(jsonb_build_object('texto',a.key||' Base ≥ '||a.value,'ok',coalesce((f.atributos->>a.key)::int,-9999)>=a.value::int) order by a.key)
      from jsonb_each_text(n.atributos) a),'[]')
 || coalesce((select jsonb_agg(jsonb_build_object('texto',case when mestre or d.visivel or rpg9.arvore_aquisicao_conhecida(f,d) then c.nome else 'Pré-requisito reservado' end,
     'ok',case when mestre then rpg9.arvore_adquirido(f,d) else rpg9.arvore_aquisicao_conhecida(f,d) end,'no_id',case when mestre or d.visivel or rpg9.arvore_aquisicao_conhecida(f,d) then d.id end) order by d.id)
     from rpg9.arvore_nos d join rpg9.cartas c on c.id=d.carta_id where d.sala_id=f.sala_id and d.id=any(n.dependencias)),'[]')
 || coalesce((select jsonb_agg(jsonb_build_object('texto',case when mestre or rpg9.pode_consultar_carta(f.sala_id,c.id,c.basica,false) then coalesce(c.nome,'Carta indisponível') else 'Carta ou habilidade reservada' end,
     'ok',c.id is not null and not c.basica and rpg9.arvore_possui(f,c.id) and (mestre or not rpg9.monte_oculto(f.sala_id,f.id,c.id))) order by c.id) from unnest(n.cartas) x left join rpg9.cartas c on c.sala_id=f.sala_id and c.id=x),'[]')
$$;

