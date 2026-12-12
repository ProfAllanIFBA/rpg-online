-- Instala somente o mapa piloto no Laboratório de Testes, sem avançar o relógio.
do $piloto$
declare
    sala public.salas;
    condutor uuid;
    cena uuid;
    vila uuid:=gen_random_uuid();
    forte uuid:=gen_random_uuid();
    bosque uuid:=gen_random_uuid();
    provisoes rpg9.cartas;
begin
    select * into strict sala from public.salas where modo='rpg9' and nome='Laboratório de Testes' for update;
    if exists(select from rpg9.localidades where sala_id=sala.id and nome='Vila do Cedro') then return; end if;
    if exists(select from rpg9.localidades where sala_id=sala.id) then
        raise exception 'O Laboratório já tem um mapa-múndi. Preserve a posição do mapa existente.';
    end if;
    perform set_config('request.jwt.claim.sub',sala.mestre_id::text,true);
    perform set_config('rpg9.cena','',true);

    condutor:=(public.rpg9_operar(sala.id,'ficha','{"tipo":"npc","nome":"Personagem Etapa 23","nivel":1,
        "atributos":{"F":2,"A":2,"V":2,"I":2,"P":2,"D":2,"E":2,"C":2,"S":2}}')->>'id')::uuid;
    insert into rpg9.cartas(sala_id,codigo,nome,tipo,texto)
    values(sala.id,'rpg9-lab23-provisoes','Provisões de viagem','Item','Suprimentos do piloto de viagem da Etapa 23.')
    returning * into provisoes;
    if not rpg9.receber_no_inventario(condutor,provisoes,3) then raise exception 'Falha na entrega das provisões.'; end if;
    cena:=rpg9.gerir_cena(sala.id,'criar_cena','{"nome":"Etapa 23 · Portão da fortaleza","estado":"preparada","fichas":[]}');
    perform public.rpg9_na_cena(sala.id,cena,'rpg9_ambientar','{"acao":"modo","modo":"ilustracao"}');
    perform public.rpg9_na_cena(sala.id,cena,'rpg9_ambientar','{"acao":"descricao","revisao":0,"mostrar":false,
        "descricao":"O caminho de pedra termina num portão. A guarda aguarda a decisão do mestre."}');

    perform public.rpg9_alterar_mapa_mundi(sala.id,'localidade',jsonb_build_object(
        'id',vila,'revisao',0,'nome','Vila do Cedro','descricao','Ponto de partida do grupo.','x',17,'y',68,'visivel',true));
    perform public.rpg9_alterar_mapa_mundi(sala.id,'localidade',jsonb_build_object(
        'id',forte,'revisao',1,'nome','Fortaleza do Vale','descricao','A muralha domina a estrada de pedra.',
        'x',72,'y',37,'visivel',true,'cena_id',cena));
    perform public.rpg9_alterar_mapa_mundi(sala.id,'localidade',jsonb_build_object(
        'id',bosque,'revisao',2,'nome','Bosque Velado','descricao','Uma clareira escondida entre os cedros.','x',33,'y',15));
    perform public.rpg9_alterar_mapa_mundi(sala.id,'rota',jsonb_build_object(
        'id',gen_random_uuid(),'revisao',3,'nome','Estrada da Guarda','origem_id',vila,'destino_id',forte,
        'duracao',30,'unidade','minutos','visivel',true,'pagador_id',condutor,'encontro_id',cena,
        'itens',jsonb_build_array(jsonb_build_object('carta_id',provisoes.id,'quantidade',1))));
    perform public.rpg9_alterar_mapa_mundi(sala.id,'rota',jsonb_build_object(
        'id',gen_random_uuid(),'revisao',4,'nome','Caminho do Riacho','origem_id',vila,'destino_id',forte,
        'duracao',45,'unidade','minutos','visivel',true));
    perform public.rpg9_alterar_mapa_mundi(sala.id,'rota',jsonb_build_object(
        'id',gen_random_uuid(),'revisao',5,'nome','Passagem do Bosque','origem_id',forte,'destino_id',bosque,
        'duracao',15,'unidade','minutos'));
    perform public.rpg9_alterar_mapa_mundi(sala.id,'localizacao',jsonb_build_object('id',vila,'revisao',6));
end $piloto$;
