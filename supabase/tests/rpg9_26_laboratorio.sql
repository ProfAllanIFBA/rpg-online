-- Cadastra eventos e tabelas sob demanda na região já usada pelo piloto da Etapa 24.
-- Execute uma vez. A preparação não altera horário, posição, elenco ou chat.
do $piloto$
declare
    s public.salas;
    c uuid;
    localidade uuid;
    patrulha uuid:=gen_random_uuid();
    sino uuid:=gen_random_uuid();
    condutor uuid;
    vigia uuid;
    faces integer;
begin
    select * into strict s from public.salas where modo='rpg9' and nome='Laboratório de Testes' for update;
    if exists(select from rpg9.eventos_preparados where sala_id=s.id and nome='Etapa 26 · Patrulha do átrio') then return; end if;
    select cena_id,id into strict c,localidade from rpg9.localidades where sala_id=s.id and nome='Fortaleza do Vale';
    select id into strict condutor from rpg9.fichas where sala_id=s.id and tipo='npc' and nome='Personagem Etapa 23';
    select id into strict vigia from rpg9.fichas where sala_id=s.id and tipo='npc' and nome='Personagem Etapa 10';
    faces:=rpg9.dado_faces(s.id);
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform public.rpg9_encontros(s.id,c,'salvar_evento',jsonb_build_object('id',patrulha,'nome','Etapa 26 · Patrulha do átrio',
        'notas','O vigia observa de uma passagem lateral.', 'relato','Uma patrulha atravessa o átrio e pede passagem.',
        'elenco',jsonb_build_array(jsonb_build_object('ficha_id',condutor,'visivel',true),jsonb_build_object('ficha_id',vigia))));
    perform public.rpg9_encontros(s.id,c,'salvar_evento',jsonb_build_object('id',sino,'nome','Etapa 26 · Sino na muralha',
        'notas','O sino é um evento narrativo sem mudança de elenco.','relato','Um sino toca ao longe na muralha.'));
    perform public.rpg9_encontros(s.id,c,'salvar_tabela',jsonb_build_object('id',gen_random_uuid(),'nome','Etapa 26 · Patrulha da Fortaleza',
        'local_id',localidade,'entradas',jsonb_build_array(jsonb_build_object('de',1,'ate',faces,'evento_id',patrulha))));
    perform public.rpg9_encontros(s.id,c,'salvar_tabela',jsonb_build_object('id',gen_random_uuid(),'nome','Etapa 26 · Átrio tranquilo',
        'local_id',localidade,'entradas',jsonb_build_array(jsonb_build_object('de',1,'ate',faces,'evento_id',null))));
end $piloto$;
