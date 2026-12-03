-- Instala uma vez no laboratório existente. Reexecutar preserva o jogo em andamento.
do $piloto$
declare
    sala public.salas;
    defensor uuid;
    escudo uuid;
begin
    select * into strict sala from public.salas where modo='rpg9' and nome='Laboratório de Testes' for update;
    if exists(select from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab03-escudo') then return; end if;
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    select id into defensor from rpg9.fichas where sala_id=sala.id and tipo='npc' and nome='Personagem Etapa 03';
    if defensor is null then
        defensor := (public.rpg9_operar(sala.id,'ficha',jsonb_build_object('tipo','npc','nome','Personagem Etapa 03',
            'nivel',1,'atributos','{"F":2,"A":0,"V":2,"I":0,"P":0,"D":0,"E":0,"C":0,"S":0}'::jsonb))->>'id')::uuid;
    end if;
    escudo := (public.rpg9_operar(sala.id,'carta',jsonb_build_object(
        'codigo','rpg9-lab03-escudo','nome','Escudo de revide','tipo','Proteção','pa',0,
        'texto','Equipado. Ao defender com este escudo, role 1dX + F + 2. O empate favorece a defesa. Se defender, o atacante fica Desequilibrado (−1 A por 1 turno). Um novo revide renova a duração. Se a defesa falhar, o escudo não aplica o efeito. Defesas com equipamento no turno custam 0, 1, 2, 4… PA.',
        'uso','{"empunhar":true,"aparar":{"atributo":"F","bonus":2,"pa":0,"progressivo":true},"gatilhos":[
            {"evento":"defender","alvo":"oponente","efeito":{"titulo":"Desequilibrado","duracao":1,"publico":true,"ajustes":{"modificador":{"A":-1}}}}]}'::jsonb,
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',defensor,'estado','disponivel'))))->>'id')::uuid;
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',defensor,'carta_id',escudo,'movimento','preparar'));
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',defensor,'carta_id',escudo,'movimento','empunhar'));
end $piloto$;
