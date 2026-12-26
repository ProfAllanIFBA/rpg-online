-- Piloto persistente APENAS no Laboratório existente. Não altera níveis/saldos.
do $piloto$
declare s public.salas; f rpg9.fichas; o uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 if not exists(select from rpg9.xp_config where sala_id=s.id) then
   perform public.rpg9_alterar_xp(s.id,'configurar','{"revisao":0,"ativo":true,"limiares":[10,30,60,100]}');
 end if;
 if not exists(select from rpg9.diario where sala_id=s.id and titulo='Treinamento experimental · Etapa 33') then
   o:=gen_random_uuid();
   perform public.rpg9_alterar_diario(s.id,'salvar',jsonb_build_object('id',o,'tipo','secundario','titulo','Treinamento experimental · Etapa 33',
    'descricao','Piloto de XP: o mestre conclui este objetivo ao final do treinamento. Valores experimentais.','meta',1));
   perform public.rpg9_alterar_xp(s.id,'vincular',jsonb_build_object('diario_id',o,'revisao',0,'xp',9,'destinos',jsonb_build_array(f.id)));
   perform public.rpg9_alterar_diario(s.id,'visibilidade',jsonb_build_object('id',o,'revisao',1,'visivel',true));
 end if;
end $piloto$;
