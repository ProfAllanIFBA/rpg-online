-- Sala independente, com a arma pronta na Mão. Reexecutar preserva a partida.
do $lab$
declare
    dono uuid;
    sala uuid;
    atacante uuid;
    espada uuid;
    atributos jsonb := '{"F":2,"A":0,"V":2,"I":0,"P":0,"D":0,"E":0,"C":0,"S":0}';
begin
    if exists(select from public.salas where nome='Laboratório 02 · Espada piloto' and modo='rpg9') then return; end if;
    select a.dono into strict dono from rpg9.administracao a where a.dono is not null;
    perform set_config('request.jwt.claim.sub',dono::text,true);
    perform set_config('request.jwt.claims',jsonb_build_object('sub',dono,'role','authenticated','is_anonymous',false)::text,true);
    sala := (public.mesa_criar_sala('rpg9','Laboratório 02 · Espada piloto','Mestre',null,gen_random_uuid())->>'id')::uuid;
    atacante := (public.rpg9_operar(sala,'ficha',jsonb_build_object('tipo','npc','nome','Espadachim','nivel',1,'atributos',atributos))->>'id')::uuid;
    perform public.rpg9_operar(sala,'ficha',jsonb_build_object('tipo','npc','nome','Alvo de treino','nivel',1,'atributos',atributos,
        'forcas','{"FV":{"atual":30,"limite":30},"FM":{"atual":6,"limite":6},"FE":{"atual":6,"limite":6}}'::jsonb));
    espada := (public.rpg9_operar(sala,'carta',jsonb_build_object(
        'codigo','rpg9-lab02-espada','nome','Espada do torpor','tipo','Arma','pa',1,'limite_uso','repetir',
        'texto','Ataque com F contra defesa com A. Se acertar, o mestre confirma o dano de 1/2/3 FV e o alvo testa V contra ND 12. Se resistir, conserva apenas o dano. Se falhar, recebe Torpor (−1 A por 2 turnos).',
        'alvo','Um adversário','rolar_acerto',true,'atributo_acerto','F','faixas',array[1,2,3],
        'uso','{"empunhar":true,"consequencia":{"reserva_dano":"FV","independentes":[{"alvo":"atingidos","resistencia":{"atributo":"V","nd":12},"falha":{"titulo":"Torpor","duracao":2,"ajustes":{"modificador":{"A":-1}},"publico":true}}]}}'::jsonb,
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',atacante,'estado','disponivel'))))->>'id')::uuid;
    perform public.rpg9_operar(sala,'vinculo',jsonb_build_object('ficha_id',atacante,'carta_id',espada,'movimento','preparar'));
    perform public.rpg9_operar(sala,'vinculo',jsonb_build_object('ficha_id',atacante,'carta_id',espada,'movimento','empunhar'));
end $lab$;
