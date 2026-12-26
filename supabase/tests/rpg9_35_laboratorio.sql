-- Demonstração experimental e reproduzível. Não é uma escala oficial de raridade.
-- Os textos deste piloto são exemplos públicos de teste; segredos de jogo reais
-- devem ser cadastrados apenas na interface do mestre, nunca neste repositório.
do $piloto$
declare s public.salas; f rpg9.fichas; k uuid; rar uuid; moeda uuid; merc uuid;
begin
 select * into strict s from public.salas where nome='Laboratório de Testes' and modo='rpg9';
 select * into strict f from rpg9.fichas where sala_id=s.id and nome='Explorador · Etapa 11';
 perform set_config('request.jwt.claim.sub',s.mestre_id::text,true);
 select id into k from rpg9.cartas where sala_id=s.id and codigo='rpg9-lab35-anel';
 if k is not null then return; end if; -- Não duplicar nem restaurar conhecimento.
 k:=(public.rpg9_operar(s.id,'carta',jsonb_build_object('codigo','rpg9-lab35-anel','nome','Anel de metal escuro · 35',
    'texto','Anel sem marcas visíveis. Ocupa um espaço de anel; pode ser equipado e examinado.',
    'tipo','Item','pa',0,'limite_uso','livre',
    'uso','{"empunhar":true,"local_equipamento":{"espaco":"aneis","ocupa":1},"vinculo_obrigatorio":"equipar"}'::jsonb,
    'efeito_equipado','{"C":-1}'::jsonb))->>'id')::uuid;
 rar:=gen_random_uuid();
 perform public.rpg9_alterar_identificacao(s.id,'raridade',jsonb_build_object('id',rar,'nome','Incomum · experimental 35','ordem',10,'revisao',0));
 perform public.rpg9_alterar_identificacao(s.id,'configurar',jsonb_build_object('carta_id',k,'raridade_id',rar,
    'nome_real','Anel do Sussurro · 35','parcial','Há inscrições muito finas sob a superfície, de origem ritual.',
    'completo','A maldição cria vínculo obrigatório ao equipar. Enquanto equipado, aplica −1 C. Enquanto vinculado, não pode ser desequipado, guardado, descartado ou transferido. Só o mestre pode liberar.',
    'atributo','I','nd_parcial',8,'nd_completo',14,'ocultar_vinculo',true,'ocultar_passivo',true,'revisao',0));
 if not rpg9.receber_no_inventario(f.id,(select c from rpg9.cartas c where c.id=k),1) then raise exception 'O Explorador não recebeu o piloto.'; end if;
 update rpg9.fichas set revisao=revisao+1 where id=f.id;
 select id into strict moeda from rpg9.comercio_moedas where sala_id=s.id and nome='Fichas de bronze · 34';
 merc:=gen_random_uuid();
 perform public.rpg9_alterar_comercio(s.id,'mercador',jsonb_build_object('id',merc,'nome','Colecionador de curiosidades · 35',
    'visivel',true,'aprovar',false,'condicoes','Valores experimentais. Itens são negociados segundo a aparência.','revisao',0));
 perform public.rpg9_alterar_comercio(s.id,'produto',jsonb_build_object('id',k,'mercador_id',merc,'moeda_id',moeda,
    'quantidade',1,'compra',1,'venda',1,'ativo',true,'revisao',0));
end $piloto$;
