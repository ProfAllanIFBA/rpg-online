-- Uma única vez no piloto recém-instalado, em duas conexões. A primeira confirma, a segunda encontra a revisão vencida.
do $conc$
declare s public.salas; c rpg9.cenas; f rpg9.fichas; d rpg9.dialogos;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 select * into strict d from rpg9.dialogos where cena_id=c.id and enunciado='O destino do vale · Etapa 38';
 if d.estado<>'aberto' or d.revisao<>2 or d.opcoes->0->>'nome'<>'Apoiar os rebeldes' then raise exception 'Piloto já resolvido ou alterado.'; end if;
 perform set_config('request.jwt.claim.sub',f.dono_id::text,true);
 set local role authenticated;
 perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','escolher_dialogo','p_dados',
  jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id,'id',d.id,'revisao',2,'ficha_id',f.id,'opcao_id',d.opcoes->0->>'id')));
 perform pg_sleep(1);
end $conc$;
