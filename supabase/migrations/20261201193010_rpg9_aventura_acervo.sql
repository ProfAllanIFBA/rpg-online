create function rpg9.atualizar_acervo(p_sala uuid) returns void language plpgsql set search_path='' as $$
declare c record;
begin
    -- Atualiza só os exemplares reconhecíveis do kit e mantém a edição e as permissões da mesa.
    for c in select * from (values
        ('Espada de ronda','Ataque com A.','{"empunhar":true,"desgaste":"faixas","aparar":{"atributo":"F","pa":0},"consequencia":{"reserva_dano":"FV"}}'::jsonb),
        ('Golpe desarmado (soco ou chute)','Faça um ataque desarmado.','{"consequencia":{"reserva_dano":"FV"}}'),
        ('Arco de caça','Dispare com A','{"cargas":true,"consequencia":{"reserva_dano":"FV"}}'),
        ('Remo ferrado','Em alcance próximo','{"consequencia":{"reserva_dano":"FV"}}'),
        ('Sopro de brasa','Escolha um alvo visível','{"consequencia":{"reserva_dano":"FV"}}'),
        ('Dreno mágico','Toque uma criatura com FE','{"consequencia":{"reserva_dano":"FE","titulo":"Marca do dreno","texto":"A marca retém a energia drenada até ser desfeita."}}'),
        ('Atar','Use E contra','{"consequencia":{"titulo":"Pés presos","reaplicar":"renovar","texto":"Compare a potência com a FV atual antes de confirmar. Um aliado pode soltar o laço por 1 PA.","duracao":1,"publico":true}}'),
        ('Escudo de ferro','Defenda com F','{"reacao":true,"estrutura":15,"desgaste":"defesa","aparar":{"atributo":"F","bonus":2,"pa":0}}'),
        ('Último clique','Uma vez por cena','{"reacao":true}'),
        ('Juramento de vigia','Quando pedirem','{"reacao":true}'),
        ('Gazuas ressonantes','Encoste as hastes','{}'),
        ('Chave da corrente','No cadeado','{}'),
        ('Porta da casa de medição','F contra ND','{}')
    ) kit(nome,inicio,uso) loop
        update rpg9.cartas t set uso=rpg9.validar_uso(c.uso),revisao=t.revisao+1,
            pa=case when t.nome in ('Último clique','Juramento de vigia') then coalesce(t.pa,0) else t.pa end,
            max_usos_cena=case when t.nome='Último clique' then coalesce(t.max_usos_cena,1) else t.max_usos_cena end,
            rolar_acerto=case when t.nome in ('Gazuas ressonantes','Juramento de vigia') then true else t.rolar_acerto end,
            atributo_acerto=case when t.nome='Gazuas ressonantes' then coalesce(t.atributo_acerto,'P') when t.nome='Juramento de vigia' then coalesce(t.atributo_acerto,'D') else t.atributo_acerto end,
            bonus_acerto=case when t.nome='Gazuas ressonantes' and not t.rolar_acerto then 1 else t.bonus_acerto end
        where t.sala_id=p_sala and t.nome=c.nome and starts_with(t.texto,c.inicio) and t.uso='{}';
    end loop;
    for c in select id from rpg9.cartas t where t.sala_id=p_sala and t.nome='Espada de ronda' and t.uso?'empunhar'
            and not exists(select from rpg9.efeitos e where e.carta_id=t.id) loop
        perform rpg9.efeito_do_equipamento(p_sala,c.id,'{"F":1}');
    end loop;
    insert into rpg9.cartas(sala_id,nome,tipo,texto,pa,rolar_acerto,atributo_acerto,bonus_acerto,faixas,resultado_efeito,uso,publica)
    select p_sala,ex.nome,ex.tipo,ex.texto,ex.pa,ex.acerto,ex.atr,ex.bonus,ex.faixas,case when ex.faixas is not null then 'dano' end,rpg9.validar_uso(ex.uso),false
    from (values
      ('Bola de Fogo','Magia','Ao lançar, gaste 1 FE e teste P. Se acertar, o mestre aplica o dano à FV de quem foi atingido.',1,true,'P',0,array[3,6,9],'{"custo":{"FE":1},"consequencia":{"reserva_dano":"FV"}}'::jsonb),
      ('Míssil Mágico','Magia','Role o acerto com +2. Se atingir o alvo, aplique o dano à FV.',1,true,null,2,array[1,2,3],'{"consequencia":{"reserva_dano":"FV"}}'),
      ('Visão da Verdade','Técnica','Reaja a uma tentativa de enganar você. Teste P e peça ao mestre que narre o que percebeu.',1,true,'P',0,null,'{"reacao":true}'),
      ('Poção Vital','Item','Beba uma dose. O mestre confirma quem recupera até 2 FV, até a Base.',1,false,null,0,null,'{"destino":"consumir","consequencia":{"titulo":"Poção Vital","ajustes":{"imediato":{"FV":2}}}}'),
      ('Pó Cegante','Armadilha','Teste A ao lançar uma dose. Se acertar, o mestre pode aplicar Cegueira até a cura.',1,true,'A',0,null,'{"destino":"consumir","consequencia":{"titulo":"Cegueira","reaplicar":"renovar","ajustes":{"modificador":{"A":-4,"P":-4}},"publico":true}}'),
      ('Veneno do Vau','Armadilha','Use uma dose. Confirmada a exposição, o alvo perde 2 FV em cada um dos próximos três avanços.',1,false,null,0,null,'{"destino":"consumir","consequencia":{"titulo":"Veneno do Vau","reaplicar":"renovar","ajustes":{"por_turno":{"FV":-2}},"duracao":3,"publico":true}}'),
      ('Anel da Serenidade','Item','Ao vestir o anel, receba +1 em D. O bônus termina ao desequipá-lo.',0,false,null,0,null,'{"empunhar":true}')
    ) ex(nome,tipo,texto,pa,acerto,atr,bonus,faixas,uso) where not exists(select from rpg9.cartas t where t.sala_id=p_sala and lower(t.nome)=lower(ex.nome));
    for c in select id from rpg9.cartas t where t.sala_id=p_sala and t.nome='Anel da Serenidade' and t.texto like 'Ao vestir o anel,%'
        and not exists(select from rpg9.efeitos e where e.carta_id=t.id) loop perform rpg9.efeito_do_equipamento(p_sala,c.id,'{"D":1}'); end loop;
end; $$;

create or replace function rpg9.criar_sala(p_nome_sala text, p_nome_jogador text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    v_sala jsonb := public.criar_sala(p_nome_sala, p_nome_jogador);
    v_id uuid := (v_sala->>'id')::uuid;
begin
    update public.salas set modo = 'rpg9' where id = v_id;
    insert into rpg9.mesas (sala_id) values (v_id) on conflict do nothing;

    insert into rpg9.cartas (sala_id, nome, tipo, texto, pa, faixas, atributo, publica)
    values
        (v_id, 'Espada de ronda', 'Arma', 'Ataque com A. Um acerto atinge a FV. Pode aparar um golpe físico compatível com F a 0 PA. Se igualar ou superar o ataque, detém o golpe. Num 1 natural ao aparar, reduza cada faixa em 1, até 0. A lâmina fica inutilizada se a faixa média chegar a 0.', 2, array[2,4,6], 'F', false),
        (v_id, 'Arco de caça', 'Arma', 'Dispare com A contra a defesa pertinente. Um acerto atinge a FV. O disparo exige um alvo ao alcance e gasta uma flecha.', 1, array[2,3,5], 'F', false),
        (v_id, 'Escudo de ferro', 'Proteção', 'Defenda com F + 2 contra um golpe físico que alcance o escudo. Se bloquear, o dano atinge a estrutura, que começa em 15. Ao chegar a 0, o escudo quebra e o excedente atinge a FV. Num 1 natural na defesa, reduza o bônus em 1, até 0.', 0, null, null, false),
        (v_id, 'Gazuas ressonantes', 'Item', 'Encoste as hastes num mecanismo que produza vibrações e use P + 1 para identificar os encaixes. Se decifrar a trava e ela for o único obstáculo, abra-a. É preciso alcançar o mecanismo e distinguir seu sinal.', 1, null, null, false),
        (v_id, 'Último clique', 'Técnica', 'Uma vez por cena, depois de rolar com gazuas e antes de aplicar o efeito, some +1 ao total se puder ficar em silêncio por um instante.', null, null, null, false),
        (v_id, 'Chave da corrente', 'Item', 'No cadeado da balsa, a chave solta a corrente sem teste. É preciso chegar ao cadeado e ter uma mão livre. Em turnos, girá-la custa 1 PA.', 1, null, null, false),
        (v_id, 'Dreno mágico', 'Magia', 'Toque uma criatura com FE e dispute E contra sua resposta. Um acerto atinge a FE. Se houver perda, uma marca retém os pontos drenados. Em lugar seguro, alguém com E pode gastar 1 PA para apagar a marca. Uma noite de repouso recupera os pontos retidos, até o máximo.', 2, array[1,2,4], 'E', false),
        (v_id, 'Atar', 'Magia', 'Use E contra uma defesa que possa impedir o laço. Após acertar, role a potência. Se superar a FV atual do alvo, prenda seus pés até o fim do seu próximo turno. Um aliado ao alcance pode soltá-lo por 1 PA. A FV fica intacta.', 2, array[1,3,5], 'A', false),
        (v_id, 'Porta da casa de medição', 'Outro', 'F contra ND 7 força a porta, faz barulho e racha a travessa. A trava vibrante pode ser aberta em silêncio com ND 9. O mestre anuncia o custo de insistir antes de uma nova tentativa.', null, null, null, false),
        (v_id, 'Juramento de vigia', 'Técnica', 'Quando pedirem a chave sob risco para a população, defenda com D. Na cena da balsa, o mestre pede +4 de margem acumulada. Empatar ou perder encerra a tentativa de quem tomou a iniciativa.', null, null, null, false),
        (v_id, 'Remo ferrado', 'Arma', 'Em alcance próximo, ataque com A. Um acerto atinge a FV. Um escudo pode interceptar o golpe.', 1, array[2,3,4], 'F', false),
        (v_id, 'Sopro de brasa', 'Técnica', 'Escolha um alvo visível ao alcance do sopro e ataque com E. Um acerto atinge a FV e acende material seco que o sopro atingir.', 2, array[4,6,8], null, false);

    insert into rpg9.fichas (sala_id, tipo, nome, nivel, atributos, forcas, pa, pa_turno, notas)
    select v_id, s.tipo, s.nome, s.nivel, s.atributos::jsonb, jsonb_build_object(
        'FV', jsonb_build_object('maximo', s.fv, 'atual', s.fv, 'limite', null),
        'FM', jsonb_build_object('maximo', s.fm, 'atual', s.fm, 'limite', null),
        'FE', jsonb_build_object('maximo', s.fe, 'atual', s.fe, 'limite', null)
    ), s.pa, s.pa, s.notas
    from (values
        ('modelo', 'Sophia', 1, '{"F":0,"A":3,"V":0,"I":1,"P":2,"D":-1,"E":-1,"C":1,"S":1}', 8, 6, 4, 2,
            'Ladra. Procura uma passagem seca para os vizinhos.'),
        ('npc', 'Ivo', 1, '{"F":1,"A":1,"V":1,"I":0,"P":1,"D":2,"E":0,"C":0,"S":0}', 8, 8, 2, 2,
            'Vigia. Guarda a chave da corrente da balsa.'),
        ('npc', 'Ogro do vau', 2, '{"F":3,"A":1,"V":2,"I":-1,"P":1,"D":0,"E":0,"C":-1,"S":0}', 16, 4, 2, 2,
            'Barqueiro. Segura a balsa com uma mão e o remo com a outra.'),
        ('npc', 'Dragão das telhas', 8, '{"F":7,"A":3,"V":5,"I":5,"P":4,"D":4,"E":6,"C":-2,"S":2}', 46, 42, 28, 4,
            'Coleciona os sinos de bronze das aldeias que o desafiaram.')
    ) as s(tipo, nome, nivel, atributos, fv, fm, fe, pa, notas);

    insert into rpg9.vinculos (sala_id, ficha_id, carta_id)
    select v_id, f.id, c.id
    from (values
        ('Sophia', 'Gazuas ressonantes'), ('Sophia', 'Último clique'),
        ('Ivo', 'Juramento de vigia'), ('Ivo', 'Chave da corrente'),
        ('Ogro do vau', 'Remo ferrado'), ('Dragão das telhas', 'Sopro de brasa')
    ) as kit(personagem, carta)
    join rpg9.fichas f on f.sala_id = v_id and f.nome = kit.personagem
    join rpg9.cartas c on c.sala_id = v_id and c.nome = kit.carta;

    update rpg9.cartas set limite_uso = 'livre' where sala_id = v_id and pa = 0;
    perform rpg9.criar_categorias_padrao(v_id);
    perform rpg9.incluir_golpe_desarmado(v_id);
    perform rpg9.configurar_ataques_de_exemplo(v_id);
    perform rpg9.atualizar_acervo(v_id);
    return v_sala || jsonb_build_object('modo', 'rpg9', 'papel', 'mestre');
end;
$$;

select rpg9.atualizar_acervo(s.id) from public.salas s where s.modo='rpg9';
-- Modelos particulares e compartilhados adotam apenas os novos campos do exemplar reconhecido.
update rpg9.banco_cartas b set dados=b.dados||jsonb_build_object('uso',c.uso)||
    case when c.nome='Espada de ronda' and coalesce(nullif(b.dados->'efeito_equipado','null'),'{}')='{}' then
        jsonb_build_object('efeito_equipado','{"F":1}'::jsonb) else '{}'::jsonb end
from rpg9.cartas c where c.codigo=b.codigo and b.dados is not null and not b.dados?'uso'
    and c.nome=b.dados->>'nome' and c.texto=b.dados->>'texto';
update rpg9.banco_cartas set dados=dados||'{"uso":{}}' where dados is not null and not dados?'uso';

revoke all on function rpg9.atualizar_acervo(uuid) from public,anon,authenticated;
