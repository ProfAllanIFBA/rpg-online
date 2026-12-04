-- Pilotos experimentais no Laboratório de Testes. Reutiliza a conta e a ficha Allan1.
do $piloto$
declare
    sala public.salas;
    convidado uuid;
    piloto uuid;
    modelo uuid;
    carta uuid;
    item record;
begin
    select * into strict sala from public.salas where modo='rpg9' and nome='Laboratório de Testes';
    if exists(select from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab07-socorros') then return; end if;
    select f.id into strict convidado from rpg9.fichas f join public.participantes p on p.sala_id=f.sala_id and p.usuario_id=f.dono_id
    where f.sala_id=sala.id and f.nome='Allan1' and f.tipo='jogador' and f.formacao_confirmada;
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    piloto:=(public.rpg9_operar(sala.id,'ficha','{"tipo":"npc","nome":"Personagem Etapa 07","nivel":1,
        "atributos":{"F":4,"A":3,"V":3,"I":0,"P":0,"D":3,"E":0,"C":0,"S":0}}')->>'id')::uuid;
    perform public.rpg9_alterar_cena(sala.id,'pinos',jsonb_build_object('fichas',
        array_append(array(select p.ficha_id from rpg9.pinos p where p.sala_id=sala.id and p.visivel),piloto)));

    for item in select * from (values
        ('rpg9-lab07-veneno','Veneno de treino',
          '1 PA. Após a confirmação, espere 2 turnos. O alvo sofre −1 A e tem o movimento bloqueado por 3 turnos. Ao avançar cada um desses 3 turnos, perde 1 FV.',
          '{"consequencia":{"independentes":[{"alvo":"atingidos","efeito":{"titulo":"Veneno de treino","publico":true,
            "latencia":{"quantidade":2,"unidade":"turnos"},"duracao":3,
            "ajustes":{"modificador":{"A":-1},"por_turno":{"FV":-1}},"restricoes":{"movimento":true,"tipo_condicao":"veneno-treino"}}}]}}'::jsonb),
        ('rpg9-lab07-ampola','Ampola de foco',
          '1 PA. Uma vez a cada hora de jogo por usuário. Após a confirmação, concede +1 D durante 1 hora de jogo.',
          '{"recarga":"hora","consequencia":{"titulo":"Foco da ampola","publico":true,"duracao":1,
            "duracao_unidade":"horas","ajustes":{"modificador":{"D":1}}}}'::jsonb),
        ('rpg9-lab07-socorros','Primeiros Socorros',
          '1 PA. Uma vez por pessoa atendida por dia de jogo. Escolha a pessoa antes de usar. Após a confirmação do mestre, recupera 1 FV até a Base.',
          '{"recarga":"pessoa_dia","consequencia":{"titulo":"Primeiros Socorros","publico":true,"ajustes":{"imediato":{"FV":1}}}}'::jsonb)
    ) p(codigo,nome,texto,uso) loop
        carta:=(public.rpg9_operar(sala.id,'carta',jsonb_build_object('codigo',item.codigo,'nome',item.nome,
            'tipo',case when item.codigo='rpg9-lab07-socorros' then 'Técnica' else 'Magia' end,'pa',1,
            'limite_uso','livre','texto',item.texto,'uso',item.uso,'fichas_acesso',jsonb_build_array(
                jsonb_build_object('ficha',convidado,'estado','disponivel'),
                jsonb_build_object('ficha',piloto,'estado','disponivel'))))->>'id')::uuid;
        perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',piloto,'carta_id',carta,'movimento','preparar'));
        update rpg9.vinculos v set pronta_turno=f.passo from rpg9.fichas f where f.id=piloto and v.ficha_id=f.id and v.carta_id=carta;
    end loop;

    modelo:=(public.rpg9_operar(sala.id,'estrutura','{"estrutural":"arquetipo","nome":"Observador do tempo",
        "texto":"Arquétipo piloto da Etapa 07. Pulso retardado aplica Lentidão do pulso após 2 turnos e dura 3."}')->>'id')::uuid;
    perform public.rpg9_operar(sala.id,'estrutura',jsonb_build_object('estrutural','habilidade','origem_estrutural',modelo,
        'nome','Pulso retardado','tipo','Técnica','pa',1,'limite_uso','livre',
        'texto','1 PA. Após a confirmação, espere 2 turnos. Lentidão do pulso dá −1 F por 3 turnos.',
        'uso','{"consequencia":{"titulo":"Lentidão do pulso","latencia":{"quantidade":2,"unidade":"turnos"},
            "duracao":3,"publico":true,"ajustes":{"modificador":{"F":-1}}}}'::jsonb));
    perform public.rpg9_operar(sala.id,'vinculo_estrutural',jsonb_build_object('ficha_id',piloto,'raca_id',null,'arquetipo_id',modelo,
        'revisao',(select f.revisao from rpg9.fichas f where f.id=piloto)));
end $piloto$;
