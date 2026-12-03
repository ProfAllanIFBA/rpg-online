-- Cadastro idempotente no Laboratório de Testes existente. As condições começam desligadas.
do $piloto$
declare
    sala public.salas;
    personagem uuid;
    magia uuid;
    arquetipo uuid;
    pinos uuid[];
begin
    select * into strict sala from public.salas where modo='rpg9' and nome='Laboratório de Testes' for update;
    if exists(select from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab04-centelha') then return; end if;
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    personagem:=(public.rpg9_operar(sala.id,'ficha',jsonb_build_object('tipo','npc','nome','Personagem Etapa 04',
        'nivel',1,'atributos','{"F":1,"A":1,"V":1,"I":0,"P":0,"D":0,"E":0,"C":0,"S":0}'::jsonb))->>'id')::uuid;
    magia:=(public.rpg9_operar(sala.id,'carta',jsonb_build_object(
        'codigo','rpg9-lab04-centelha','nome','Centelha de treino','tipo','Magia','pa',1,'limite_uso','livre',
        'texto','Use 1 PA para produzir uma centelha de luz junto à mão. A centelha se apaga imediatamente.',
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',personagem,'estado','disponivel'))))->>'id')::uuid;
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',personagem,'carta_id',magia,'movimento','preparar'));
    arquetipo:=(public.rpg9_operar(sala.id,'estrutura',jsonb_build_object('estrutural','arquetipo','nome','Iniciado de treino',
        'texto','Arquétipo experimental com uma habilidade ativa de Técnica.'))->>'id')::uuid;
    perform public.rpg9_operar(sala.id,'estrutura',jsonb_build_object('codigo','rpg9-lab04-postura','estrutural','habilidade',
        'origem_estrutural',arquetipo,'nome','Postura de treino','tipo','Técnica','pa',1,'limite_uso','livre',
        'texto','Use 1 PA para assumir a postura de treino. Registre a ação na cena.'));
    perform public.rpg9_operar(sala.id,'vinculo_estrutural',jsonb_build_object('ficha_id',personagem,
        'revisao',(select revisao from rpg9.fichas where id=personagem),'raca_id',null,'arquetipo_id',arquetipo));
    pinos:=array(select p.ficha_id from rpg9.pinos p where p.sala_id=sala.id and p.visivel);
    perform public.rpg9_alterar_cena(sala.id,'pinos',jsonb_build_object('fichas',array_append(pinos,personagem)));
end $piloto$;
