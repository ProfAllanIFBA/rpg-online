-- Cadastro experimental no laboratório existente, sem criar conta ou alterar ficha de jogador.
do $piloto$
declare
    sala public.salas;
    convidado uuid;
    personagem uuid;
    carta uuid;
    item record;
    pinos uuid[];
begin
    select * into strict sala from public.salas where modo='rpg9' and nome='Laboratório de Testes' for update;
    if exists(select from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab06-placa') then return; end if;
    select f.id into strict convidado from rpg9.fichas f
    join public.participantes p on p.sala_id=f.sala_id and p.usuario_id=f.dono_id
    where f.sala_id=sala.id and f.nome='Allan1' and f.tipo='jogador' and f.formacao_confirmada;
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    personagem:=(public.rpg9_operar(sala.id,'ficha',jsonb_build_object(
        'tipo','npc','nome','Personagem Etapa 06','nivel',1,
        'atributos','{"F":4,"A":3,"V":3,"I":0,"P":0,"D":0,"E":0,"C":0,"S":0}'::jsonb,
        'afinidades','{"fogo":{"imune":true},"gelo":{"amplificacao":3,"resistencia":3},"imobilizacao":{"protege_condicao":true}}'::jsonb
    ))->>'id')::uuid;
    pinos:=array(select p.ficha_id from rpg9.pinos p where p.sala_id=sala.id and p.visivel);
    perform public.rpg9_alterar_cena(sala.id,'pinos',jsonb_build_object('fichas',array_append(pinos,personagem)));

    for item in select * from (values
        ('rpg9-lab06-fogo','Chama de prova','Magia',
         'Use 1 PA. Dano de fogo: 4 FV em qualquer faixa do dX. Após confirmar, o alvo recebe Marca de fuligem por 1 turno, independentemente do dano.',array[4,4,4],
         '{"consequencia":{"reserva_dano":"FV","etiquetas_dano":["fogo"],"independentes":[{"alvo":"atingidos","efeito":{"titulo":"Marca de fuligem","duracao":1,"publico":true,"etiquetas":["fuligem"]}}]}}'::jsonb),
        ('rpg9-lab06-gelo','Estilhaço de gelo','Magia',
         'Use 1 PA. Dano de gelo: 4 FV em qualquer faixa do dX. Em separado, o alvo testa 1dX + V contra ND 12 (gelo). Em falha, Geada dá −1 A por 1 turno.',array[4,4,4],
         '{"consequencia":{"reserva_dano":"FV","etiquetas_dano":["gelo"],"independentes":[{"alvo":"atingidos","resistencia":{"atributo":"V","nd":12,"etiquetas":["gelo"]},"falha":{"titulo":"Geada","duracao":1,"publico":true,"etiquetas":["gelo"],"ajustes":{"modificador":{"A":-1}}}}]}}'::jsonb),
        ('rpg9-lab06-nevoa','Névoa imobilizante de prova','Magia',
         'Use 1 PA. A confirmação do mestre aplica Névoa imobilizante por 2 turnos aos alvos. A condição bloqueia o movimento voluntário.',null::integer[],
         '{"consequencia":{"independentes":[{"alvo":"atingidos","efeito":{"titulo":"Névoa imobilizante","duracao":2,"publico":true,"etiquetas":["imobilizacao"],"restricoes":{"movimento":true,"tipo_condicao":"imobilizacao"}}}]}}'::jsonb),
        ('rpg9-lab06-placa','Placa de prova','Proteção',
         'Enquanto equipada, reduz em 1 o dano de gelo. Se o mestre escolher esta proteção, até 2 pontos restantes de dano à FV gastam Estrutura primeiro.',null::integer[],
         '{"empunhar":true,"estrutura":2,"afinidades":{"gelo":{"reducao":1}}}'::jsonb)
    ) p(codigo,nome,tipo,texto,faixas,uso) loop
        carta:=(public.rpg9_operar(sala.id,'carta',jsonb_build_object(
            'codigo',item.codigo,'nome',item.nome,'tipo',item.tipo,'pa',case when item.tipo='Proteção' then 0 else 1 end,
            'limite_uso','livre','texto',item.texto,'faixas',item.faixas,'resultado_efeito','dano','uso',item.uso,
            'fichas_acesso',jsonb_build_array(jsonb_build_object(
                'ficha',case when item.tipo='Proteção' then personagem else convidado end,'estado','disponivel'))
        ))->>'id')::uuid;
        if item.tipo='Proteção' then
            perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',personagem,'carta_id',carta,'movimento','preparar'));
            update rpg9.vinculos v set pronta_turno=f.passo from rpg9.fichas f
            where v.sala_id=sala.id and v.carta_id=carta and v.ficha_id=personagem and f.id=personagem and v.pronta_turno>f.passo;
            perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',personagem,'carta_id',carta,'movimento','empunhar'));
        end if;
    end loop;
end $piloto$;
