-- Os desbloqueios de equipamento e vínculos obrigatórios também usam o histórico 43.
do $$
declare src text; trecho text:=' when ''teste'' then';
begin
 select pg_get_functiondef('rpg9.intervencao_rapida(public.salas,jsonb)'::regprocedure) into src;
 if strpos(src,trecho)=0 or strpos(substr(src,strpos(src,trecho)+length(trecho)),trecho)>0 then raise exception 'Despachante de intervenção divergente.'; end if;
 execute replace(src,trecho,$b$ when 'vinculo_item' then
  if coalesce(v->>'movimento','') not in ('liberar_vinculo','vincular_obrigatorio','excecao_equipamento')
     or v-array['movimento','carta_id','autorizar']<>'{}' then raise exception 'Escolha um desbloqueio de item válido.'; end if;
  perform rpg9.vincular(s,v||jsonb_build_object('ficha_id',alvo,'revisao',f.revisao));
$b$||trecho);
end $$;
