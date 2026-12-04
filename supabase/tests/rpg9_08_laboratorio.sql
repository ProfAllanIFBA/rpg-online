-- Cadastra o piloto no Laboratório uma vez. Reutiliza a ficha Allan1.
do $$
declare
    sala public.salas;
    convidado uuid;
    piloto uuid;
    item record;
    ficha uuid;
    carta uuid;
    cartas jsonb:='{}';
begin
    select * into strict sala from public.salas where modo='rpg9' and nome='Laboratório de Testes';
    if exists(select from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab08-vau') then return; end if;
    select f.id into strict convidado from rpg9.fichas f join public.participantes p on p.sala_id=f.sala_id and p.usuario_id=f.dono_id
    where f.sala_id=sala.id and f.nome='Allan1' and f.tipo='jogador' and f.formacao_confirmada;
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    piloto:=(public.rpg9_operar(sala.id,'ficha','{"tipo":"npc","nome":"Personagem Etapa 08","nivel":1,
        "atributos":{"F":4,"A":3,"V":3,"I":4,"P":0,"D":3,"E":0,"C":0,"S":0}}')->>'id')::uuid;
    perform public.rpg9_alterar_cena(sala.id,'pinos',jsonb_build_object('fichas',
        array_append(array(select p.ficha_id from rpg9.pinos p where p.sala_id=sala.id and p.visivel),piloto)));

    for item in select * from (values
        ('folha','Folha do Vau','Item','A receita fictícia do Veneno do Vau gasta 2 unidades.',0,'{}'::jsonb,4,2),
        ('seiva','Seiva de Névoa','Item','A receita fictícia do Veneno do Vau gasta 1 unidade.',0,'{}'::jsonb,2,1),
        ('vau','Veneno do Vau','Item','Piloto. Use 1 dose e 1 PA. Após confirmação do mestre, o alvo sofre −1 A por 1 turno.',
            1,'{"consumo":1,"destino_esgotado":"descarte","consequencia":{"titulo":"Veneno do Vau","publico":true,
                "duracao":1,"ajustes":{"modificador":{"A":-1}},"etiquetas":["veneno"]}}'::jsonb,0,0),
        ('metal','Placa de reparo','Item','O Reparo de oficina gasta uma placa.',0,'{}'::jsonb,2,2),
        ('escudo','Escudo de oficina','Proteção','Estrutura máxima 5. Reparo de oficina restaura até 2 pontos.',0,'{"estrutura":5}',1,1),
        ('espada','Espada de oficina','Arma','Estrutura máxima 4. Reparo de oficina restaura até 2 pontos.',1,'{"estrutura":4}',1,1),
        ('tochas','Conjunto de três tochas','Item','Cada tocha custa 1 PA e consome uma carga. No fim, descarte o conjunto.',
            1,'{"consumo":1,"destino_esgotado":"descarte"}',3,3)
    ) t(codigo,nome,tipo,texto,pa,uso,saldo_npc,saldo_convidado) loop
        carta:=(public.rpg9_operar(sala.id,'carta',jsonb_build_object('codigo','rpg9-lab08-'||item.codigo,'nome',item.nome,
            'tipo',item.tipo,'pa',item.pa,'limite_uso','livre','texto',item.texto,'uso',item.uso,
            'fichas_acesso',case when item.saldo_npc>0 then jsonb_build_array(
                jsonb_build_object('ficha',convidado,'estado','disponivel'),
                jsonb_build_object('ficha',piloto,'estado','disponivel')) else '[]'::jsonb end))->>'id')::uuid;
        cartas:=cartas||jsonb_build_object(item.codigo,carta);
        if item.saldo_npc=0 then continue; end if;
        foreach ficha in array array[piloto,convidado] loop
            perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',ficha,'carta_id',carta,
                'movimento',case when ficha=piloto and item.codigo='tochas' then 'preparar' else 'receber' end));
            perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',ficha,'carta_id',carta,'movimento','quantidade',
                'quantidade',case when ficha=piloto then item.saldo_npc else item.saldo_convidado end));
            if item.uso?'estrutura' then
                perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',ficha,'carta_id',carta,'movimento','reparar','estrutura',2));
            end if;
        end loop;
    end loop;
    perform public.rpg9_operar(sala.id,'salvar_receita',jsonb_build_object(
        'nome','Veneno do Vau','disponivel',true,'regra',jsonb_build_object('tipo','fabricar','duracao',1,'unidade','horas',
        'ingredientes',jsonb_build_array(jsonb_build_object('carta_id',cartas->'folha','quantidade',2),
            jsonb_build_object('carta_id',cartas->'seiva','quantidade',1)),
        'resultado_id',cartas->'vau','quantidade',1)));
    perform public.rpg9_operar(sala.id,'salvar_receita',jsonb_build_object(
        'nome','Reparo de oficina','disponivel',true,'regra',jsonb_build_object('tipo','reparar','duracao',10,'unidade','minutos',
        'ingredientes',jsonb_build_array(jsonb_build_object('carta_id',cartas->'metal','quantidade',1)),'estrutura',2)));
end $$;
