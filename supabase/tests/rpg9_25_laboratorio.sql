-- Piloto da Etapa 25 no Átrio das tochas. Não movimenta o grupo nem entrega cartas.
do $piloto$
declare
    s public.salas;
    c rpg9.cenas;
    atrio uuid;
    cripta uuid;
    chave uuid;
    objeto uuid:=gen_random_uuid();
    e jsonb;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
    select * into strict c from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza';
    if exists(select from rpg9.segredos where cena_id=c.id and nome='O sinal da antiga guarda') then return; end if;
    select id into strict atrio from rpg9.ambientes where cena_id=c.id and nome='Átrio das tochas';
    select id into strict cripta from rpg9.ambientes where cena_id=c.id and nome='Cripta azul';
    select id into strict chave from rpg9.cartas where sala_id=s.id and nome='Chave de bronze · Etapa 11';

    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    e:=public.rpg9_na_cena(s.id,c.id,'rpg9_cena','{}')->'exploracao';
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_explorar',jsonb_build_object(
        'acao','saida','id',gen_random_uuid(),'de',atrio,'para',cripta,'nome','Porta secreta do átrio','revisao',e->'revisao',
        'segredo','{"metodo":"percepcao","publico":"grupo","atributo":"P","nd":12}'::jsonb));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','salvar_objeto',
        'p_dados',jsonb_build_object('id',objeto,'cena_id',c.id,'sessao_id',c.sessao_id,
            'tipo','bau','nome','Cofre do alojamento','x',3800,'y',6400,'raio',0,'itens','[]'::jsonb,'falha','{}'::jsonb,
            'sucesso','{"narrativa":"O cofre guarda um marcador de bronze."}'::jsonb,
            'solucoes','[{"nome":"Girar o trinco"}]'::jsonb,'segredo',
            jsonb_build_object('metodo','percepcao','publico','grupo','carta_id',chave))));
    e:=public.rpg9_na_cena(s.id,c.id,'rpg9_cena','{}')->'exploracao';
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_explorar',jsonb_build_object(
        'acao','ponto','id',gen_random_uuid(),'ambiente',atrio,'nome','Nicho coberto','descricao','Uma laje disfarça o cofre.',
        'x',38,'y',64,'objeto_id',objeto,'revisao',e->'revisao'));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_investigar',jsonb_build_object(
        'acao','salvar_informacao','id',gen_random_uuid(),'nome','O sinal da antiga guarda','ambiente_id',atrio,
        'descricao','Os três riscos apontam para quem pode solicitar passagem, segundo o costume da guarda.',
        'metodo','conhecimento','publico','individual','atributo','I','nd',6));
end $piloto$;
