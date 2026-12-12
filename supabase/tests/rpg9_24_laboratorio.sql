-- Piloto único. Transfere a ficha convidada do pátio, mantém o encontro da rota.
do $piloto$
declare
    s public.salas;
    patio rpg9.cenas;
    c rpg9.cenas;
    ficha uuid;
    guia uuid;
    a uuid:=gen_random_uuid();
    b uuid:=gen_random_uuid();
    z uuid:=gen_random_uuid();
    bau uuid:=gen_random_uuid();
    local_ rpg9.localidades;
    etapa int:=0;
    pedido jsonb;
begin
    select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9' for update;
    if exists(select from rpg9.cenas where sala_id=s.id and nome='Etapa 24 · Sob a fortaleza') then return; end if;
    select * into strict patio from rpg9.cenas where sala_id=s.id and nome='Etapa 19 · Pátio ao anoitecer' and estado='aberta';
    select f.id into strict ficha from rpg9.fichas f join rpg9.elenco e on e.ficha_id=f.id and e.participa
        where e.cena_id=patio.id and f.nome='Explorador · Etapa 11' and f.tipo='jogador' and f.formacao_confirmada;
    select l.* into strict local_ from rpg9.localidades l join rpg9.posicoes_mundi p on p.local_id=l.id and p.sala_id=l.sala_id
        join rpg9.cenas anterior on anterior.id=l.cena_id
        where l.sala_id=s.id and l.nome='Fortaleza do Vale' and anterior.nome='Etapa 23 · Portão da fortaleza';
    perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
    perform set_config('rpg9.cena','',true);
    guia:=(public.rpg9_operar(s.id,'ficha','{"tipo":"npc","nome":"Personagem Etapa 24","nivel":1,
        "atributos":{"F":2,"A":2,"V":2,"I":2,"P":2,"D":2,"E":2,"C":2,"S":2}}')->>'id')::uuid;
    c.id:=rpg9.gerir_cena(s.id,'criar_cena','{"nome":"Etapa 24 · Sob a fortaleza","estado":"aberta","fichas":[]}');
    select * into strict c from rpg9.cenas where id=c.id;
    perform rpg9.gerir_cena(s.id,'editar_cena',jsonb_build_object('id',c.id,'revisao',c.revisao,'nome',c.nome,
        'estado','aberta','fichas',jsonb_build_array(ficha,guia),'mover_de',patio.id,'revisao_origem',patio.revisao,
        'mover_fichas',jsonb_build_array(ficha)));
    perform public.rpg9_na_cena(s.id,c.id,'rpg9_operar',jsonb_build_object('p_acao','salvar_objeto',
        'p_dados',jsonb_build_object('cena_id',c.id,'sessao_id',c.sessao_id,'id',bau,'tipo','bau',
        'nome','Baú do vigia','x',6500,'y',7200,'raio',0,'itens','[]'::jsonb,'falha','{}'::jsonb,
        'sucesso','{"narrativa":"O ferrolho cede. Entre os panos, há um mapa bordado em fio de cobre."}'::jsonb,
        'solucoes','[{"nome":"Levantar a tampa"}]'::jsonb)));
    for pedido in select * from (values
        (jsonb_build_object('acao','ambiente','id',a,'nome','Átrio das tochas','fundo','arco',
            'descricao','A escada termina sob um arco. A chama das tochas se inclina para dentro da fortaleza.')),
        (jsonb_build_object('acao','ambiente','id',b,'nome','Galeria do vigia','fundo','galeria',
            'descricao','O som de uma goteira marca o silêncio. Um baú repousa à direita, junto à parede.')),
        (jsonb_build_object('acao','ambiente','id',z,'nome','Cripta azul','fundo','cripta',
            'descricao','Uma luz azul atravessa o teto fendido e alcança a pedra no centro da cripta.')),
        (jsonb_build_object('acao','saida','id',gen_random_uuid(),'de',a,'para',b,'nome','Avançar pelo arco','visivel',true)),
        (jsonb_build_object('acao','saida','id',gen_random_uuid(),'de',b,'para',a,'nome','Voltar ao átrio','visivel',true)),
        (jsonb_build_object('acao','saida','id',gen_random_uuid(),'de',b,'para',z,'nome','Descer a escadaria')),
        (jsonb_build_object('acao','saida','id',gen_random_uuid(),'de',z,'para',b,'nome','Subir à galeria','visivel',true)),
        (jsonb_build_object('acao','ponto','id',gen_random_uuid(),'ambiente',a,'x',50,'y',29,
            'nome','Pedra do arco','descricao','Na pedra central, três riscos paralelos indicam a antiga guarda do vale.')),
        (jsonb_build_object('acao','ponto','id',gen_random_uuid(),'ambiente',b,'x',68,'y',72,'objeto_id',bau,
            'nome','Fecho de bronze','descricao','A tampa traz o mesmo símbolo do arco. O cadeado está solto.')),
        (jsonb_build_object('acao','ponto','id',gen_random_uuid(),'ambiente',z,'x',50,'y',63,
            'nome','Laje','descricao','O nome do último vigia ainda pode ser lido.')),
        (jsonb_build_object('acao','ativar'))
    ) as passos(d) loop
        perform public.rpg9_na_cena(s.id,c.id,'rpg9_explorar',pedido||jsonb_build_object('revisao',etapa));
        etapa:=etapa+1;
    end loop;
    perform public.rpg9_alterar_mapa_mundi(s.id,'localidade',to_jsonb(local_)||jsonb_build_object(
        'cena_id',c.id,'revisao',public.rpg9_mapa_mundi(s.id)->'revisao'));
end $piloto$;
