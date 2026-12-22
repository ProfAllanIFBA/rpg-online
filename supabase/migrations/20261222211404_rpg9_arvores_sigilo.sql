create function rpg9.arvore_aquisicao_conhecida(f rpg9.fichas,n rpg9.arvore_nos) returns boolean
language sql stable set search_path='' as $$
 select exists(select from rpg9.arvore_aquisicoes a where a.sala_id=n.sala_id and a.ficha_id=f.id and a.no_id=n.id)
 or (not rpg9.monte_oculto(f.sala_id,f.id,n.carta_id) and rpg9.arvore_possui(f,n.carta_id))
$$;
revoke all on function rpg9.arvore_aquisicao_conhecida(rpg9.fichas,rpg9.arvore_nos) from public,anon,authenticated;
create or replace function rpg9.arvore_requisitos(f rpg9.fichas,n rpg9.arvore_nos,mestre boolean) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_array(jsonb_build_object('texto','Nível ≥ '||n.nivel,'ok',f.nivel>=n.nivel))
 || coalesce((select jsonb_agg(jsonb_build_object('texto',a.key||' Base ≥ '||a.value,'ok',coalesce((f.atributos->>a.key)::int,-9999)>=a.value::int) order by a.key)
      from jsonb_each_text(n.atributos) a),'[]')
 || coalesce((select jsonb_agg(jsonb_build_object('texto',case when mestre or d.visivel or rpg9.arvore_aquisicao_conhecida(f,d) then c.nome else 'Pré-requisito reservado' end,
     'ok',case when mestre then rpg9.arvore_adquirido(f,d) else rpg9.arvore_aquisicao_conhecida(f,d) end,'no_id',case when mestre or d.visivel or rpg9.arvore_aquisicao_conhecida(f,d) then d.id end) order by d.id)
     from rpg9.arvore_nos d join rpg9.cartas c on c.id=d.carta_id where d.sala_id=f.sala_id and d.id=any(n.dependencias)),'[]')
 || coalesce((select jsonb_agg(jsonb_build_object('texto',case when mestre or rpg9.pode_consultar_carta(f.sala_id,c.id,c.basica,false) then c.nome else 'Carta ou habilidade reservada' end,
     'ok',rpg9.arvore_possui(f,c.id) and (mestre or not rpg9.monte_oculto(f.sala_id,f.id,c.id))) order by c.id) from rpg9.cartas c where c.sala_id=f.sala_id and c.id=any(n.cartas)),'[]')
$$;

create or replace function rpg9.arvore_estado(p_sala uuid,p_ficha uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare s public.salas:=rpg9.acesso(p_sala); f rpg9.fichas; mestre boolean:=s.mestre_id=auth.uid();
begin
 if auth.uid() is null or s.modo<>'rpg9' then raise exception 'Árvore indisponível.'; end if;
 if p_ficha is not null then
    select * into f from rpg9.fichas where sala_id=s.id and id=p_ficha and tipo<>'modelo' and (mestre or dono_id=auth.uid());
    if not found then raise exception 'Ficha indisponível.'; end if;
 elsif not mestre then raise exception 'Selecione sua ficha.'; end if;
 return coalesce((select jsonb_agg(
   jsonb_build_object('id',n.id,'carta_id',n.carta_id,'arvore',n.arvore,'ramo',n.ramo,'ordem',n.ordem,'revisao',n.revisao,
     'visivel',n.visivel,'ativa',n.ativa,'adquirida',coalesce(case when mestre then rpg9.arvore_adquirido(f,n) else rpg9.arvore_aquisicao_conhecida(f,n) end,false),
     'requisitos',case when f.id is not null then rpg9.arvore_requisitos(f,n,mestre) ||
       case when not mestre and rpg9.arvore_adquirido(f,n) and not rpg9.arvore_aquisicao_conhecida(f,n) then
       '[{"texto":"Aquisição indisponível","ok":false}]'::jsonb else '[]'::jsonb end else '[]' end,
     'carta',(to_jsonb(c)-array['sala_id','disponivel_para','imagem','miniatura'])||jsonb_build_object(
       'efeito_equipado',(select e.ajustes->'modificador' from rpg9.efeitos e where e.sala_id=s.id and e.carta_id=c.id and not e.fim_manual limit 1),
       'habilidades',coalesce((select jsonb_agg(to_jsonb(h)-array['sala_id','disponivel_para','imagem','miniatura'] order by h.nome) from rpg9.cartas h where h.sala_id=s.id and h.origem_estrutural=c.id),'[]')))
    || case when mestre then jsonb_build_object('nivel',n.nivel,'atributos',n.atributos,'dependencias',n.dependencias,'cartas',n.cartas,
       'registro',(select to_jsonb(a)-array['autor','sala_id','ficha_id','regra'] from rpg9.arvore_aquisicoes a where a.ficha_id=f.id and a.no_id=n.id)) else '{}' end
   order by n.arvore,n.ordem,n.ramo,c.nome)
 from rpg9.arvore_nos n join rpg9.cartas c on c.id=n.carta_id and c.sala_id=s.id
 where n.sala_id=s.id and (mestre or (n.visivel and n.ativa) or (f.id is not null and exists(select from rpg9.arvore_aquisicoes aq where aq.sala_id=s.id and aq.ficha_id=f.id and aq.no_id=n.id)))),'[]');
end $$;
alter table rpg9.arvore_nos drop constraint arvore_nos_carta_id_fkey,
 add constraint arvore_nos_carta_id_fkey foreign key(carta_id) references rpg9.cartas(id) deferrable initially deferred;
alter table rpg9.arvore_aquisicoes drop constraint arvore_aquisicoes_sala_id_no_id_fkey,
 add constraint arvore_aquisicoes_sala_id_no_id_fkey foreign key(sala_id,no_id) references rpg9.arvore_nos(sala_id,id) deferrable initially deferred;
