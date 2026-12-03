-- Cadastro idempotente no Laboratório de Testes. Reutiliza a conta e a ficha Allan1.
do $piloto$
declare
    sala public.salas;
    convidado uuid;
    personagem uuid;
    carta uuid;
    pinos uuid[];
begin
    select * into strict sala from public.salas where modo='rpg9' and nome='Laboratório de Testes' for update;
    if exists(select from rpg9.cartas where sala_id=sala.id and codigo='rpg9-lab05-soltar') then return; end if;
    select f.id into strict convidado from rpg9.fichas f
    join public.participantes p on p.sala_id=f.sala_id and p.usuario_id=f.dono_id
    where f.sala_id=sala.id and f.nome='Allan1' and f.tipo='jogador' and f.formacao_confirmada;
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    personagem:=(public.rpg9_operar(sala.id,'ficha',jsonb_build_object('tipo','npc','nome','Personagem Etapa 05',
        'nivel',1,'atributos','{"F":1,"A":1,"V":1,"I":0,"P":0,"D":0,"E":0,"C":0,"S":0}'::jsonb))->>'id')::uuid;
    pinos:=array(select p.ficha_id from rpg9.pinos p where p.sala_id=sala.id and p.visivel);
    perform public.rpg9_alterar_cena(sala.id,'pinos',jsonb_build_object('fichas',array_append(pinos,personagem)));

    carta:=(public.rpg9_operar(sala.id,'carta',jsonb_build_object(
        'codigo','rpg9-lab05-soltar','nome','Soltar amarras','tipo','Técnica','pa',1,'limite_uso','livre',
        'texto','Use 1 PA. Com a confirmação do mestre, encerre a condição ativa mais antiga do tipo imobilizacao no alvo escolhido.',
        'fichas_acesso',jsonb_build_array(jsonb_build_object('ficha',personagem,'estado','disponivel'),
            jsonb_build_object('ficha',convidado,'estado','disponivel')),
        'uso','{"consequencia":{"independentes":[{"alvo":"atingidos","efeito":{"titulo":"Soltar amarras","remover_condicao":"imobilizacao"}}]}}'::jsonb))->>'id')::uuid;
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',personagem,'carta_id',carta,'movimento','preparar'));
    perform public.rpg9_operar(sala.id,'vinculo',jsonb_build_object('ficha_id',convidado,'carta_id',carta,'movimento','preparar'));
    update rpg9.vinculos v set pronta_turno=f.passo from rpg9.fichas f
    where v.carta_id=carta and v.ficha_id=f.id and v.ficha_id in (personagem,convidado) and v.pronta_turno>f.passo;

    perform public.rpg9_operar(sala.id,'efeito',jsonb_build_object('titulo','Imobilização','publico',true,
        'texto','A condição bloqueia o movimento voluntário. Use a ficha para tentar escapar.',
        'alvos',jsonb_build_array(personagem),
        'restricoes','{"movimento":true,"tipo_condicao":"imobilizacao","escape":{"atributo":"F","nd":11,"pa":1,"limite":2},"ajuda_pa":1}'::jsonb));
end $piloto$;
