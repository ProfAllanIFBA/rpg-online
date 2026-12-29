import { no, campo, entrada, seletor, seletorAtributo } from './rpg9-ui.js?v=8';

export function abrirDadoFisico(mesa, teste=null) {
    if (!mesa.estado.mestre || mesa.estado.modo!=='rpg9' || mesa.estado.pode_agir_cena===false) return;
    const faces=teste?.faces_dado??mesa.estado.faces_dado??20;
    const cena=mesa.cenaId??null, sessao=mesa.estado.sessao_ativa_id??null, sala=mesa.sala;
    const natural=entrada('number','',{required:true,min:1,max:faces,step:1});
    const ficha=seletor([['','Sem ficha'],...mesa.estado.fichas.filter(f=>f.tipo!=='modelo'&&f.na_cena).map(f=>[f.id,f.nome])],'');
    const atributo=seletorAtributo('',true);
    const bonus=entrada('number',0,{min:-9999,max:9999,step:1,required:true});
    let pedido=crypto.randomUUID(), assinatura;
    mesa.abrirFormulario('Registrar dado físico · d'+faces,[
        no('p',teste?teste.titulo+' · '+teste.personagem:'Registre somente o valor natural observado, antes de somar qualquer ajuste.'),
        ...(!teste?[campo('Personagem',ficha),campo('Atributo',atributo),campo('Ajuste manual',bonus)]:[]),
        campo('Resultado natural (1–'+faces+')',natural),
        no('small','O motor calcula os ajustes, registra a origem física e resolve os gatilhos normalmente. Somente o mestre confirma.')
    ],'Confirmar dado físico',async()=>{
        if(mesa.sala!==sala||(mesa.cenaId??null)!==cena||(mesa.estado.sessao_ativa_id??null)!==sessao||!mesa.estado.mestre||mesa.estado.pode_agir_cena===false)
            throw Error('O contexto mudou. Reabra a rolagem.');
        if(!natural.validity.valid||(!teste&&!bonus.validity.valid)) throw Error('Confira o resultado natural e os ajustes.');
        if(!teste&&faces!==(mesa.estado.faces_dado??20))throw Error('O dado da mesa mudou. Reabra a rolagem.');
        const dados={sessao_id:sessao,faces_esperadas:faces,dado_fisico:natural.valueAsNumber,
            ...(teste?{id:teste.id,cena_id:cena}:{ficha_id:ficha.value||null,atributo:atributo.value||null,bonus:bonus.valueAsNumber})};
        const operacao=teste?'rolar_teste_direcionado':'rolar';
        const atual=JSON.stringify(dados);
        if(assinatura&&assinatura!==atual)pedido=crypto.randomUUID();
        assinatura=atual;
        await mesa.operar('fisico_rolar',{pedido,operacao,cena_id:cena,sessao_id:sessao,dados});
    });
}
