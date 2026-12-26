import { botao, campo, entrada, grupo, marcar, no, numero, seletor, textoVazio } from './rpg9-ui.js?v=8';

const etapas=['Desconhecido','Identificação parcial','Identificação completa'];
const checked = n => n.querySelector('input').checked;
const atributos=['F','A','V','I','P','D','E','C','S'];
export function rotuloIdentificacao(carta) {
    const i=carta?.identificacao;
    if(!i) return '';
    if(i.nivel===undefined) return 'Identidade reservada pelo mestre'+(i.raridade?' · '+i.raridade:'');
    return etapas[i.nivel]+(i.raridade?' · '+i.raridade:'');
}
async function alterar(mesa,acao,dados) {
    const r=await mesa.rpc('rpg9_alterar_identificacao',{p_acao:acao,p_dados:dados});
    await mesa.atualizar();
    return r;
}
function editarRaridade(mesa,r,voltar) {
    const nome=entrada('text',r?.nome,{required:true,maxLength:80});
    const ordem=entrada('number',r?.ordem??0,{min:0,max:9999,step:1,required:true});
    mesa.abrirFormulario(r?'Editar raridade':'Nova raridade',[
        campo('Nome',nome),campo('Ordem de exibição',ordem,'Classificação experimental; não altera preços ou atributos.')
    ],'Salvar',async()=>{await alterar(mesa,'raridade',{id:r?.id??crypto.randomUUID(),nome:nome.value.trim(),ordem:numero(ordem),revisao:r?.revisao??0});setTimeout(voltar,0);});
}
function configurar(mesa,c,raridades,voltar) {
    const i=c.identificacao??{};
    const nome=entrada('text',i.nome_real??'',{required:true,maxLength:80});
    const parcial=entrada('textarea',i.parcial??'',{required:true,maxLength:4000,rows:3});
    const completo=entrada('textarea',i.completo??'',{required:true,maxLength:4000,rows:4});
    const rar=seletor([['','Sem raridade'],...raridades.map(r=>[r.id,r.nome])],i.raridade_id??'');
    const hab=seletor(atributos.map(a=>[a,a]),i.atributo??'I');
    const nd1=entrada('number',i.nd_parcial,{min:-99999,max:99999,step:1});
    const nd2=entrada('number',i.nd_completo,{min:-99999,max:99999,step:1});
    const vinculo=marcar('Ocultar a regra do vínculo obrigatório até a identificação completa','sim',i.ocultar_vinculo??true);
    const passivo=marcar('Ocultar a origem e a regra do modificador equipado até a identificação completa','sim',i.ocultar_passivo??true);
    mesa.abrirFormulario('Identidade · '+c.nome,[
        no('p','A carta comum fornece seu nome, a aparência e as regras conhecidas. Edite esses campos em Cartas antes de disponibilizar o item. Não escreva segredos na carta aparente nem em mensagens públicas.'),
        no('small','Nome aparente: '+c.nome),no('p',c.texto,'rpg9-texto'),
        campo('Nome verdadeiro',nome),campo('Raridade',rar),
        campo('Informação revelada parcialmente',parcial),campo('Informação adicional revelada completamente',completo),
        campo('Atributo do teste',hab),campo('ND parcial',nd1,'Vazio: somente revelação pelo mestre.'),
        campo('ND completa',nd2,'Vazio: somente revelação pelo mestre.'),
        vinculo,passivo,
        no('small','Os custos, requisitos e demais regras mecânicas permanecem conhecidos. O conhecimento já concedido não é apagado por uma edição.')
    ],'Salvar identidade',async()=>{
        await alterar(mesa,'configurar',{carta_id:c.id,raridade_id:rar.value||null,nome_real:nome.value.trim(),
            parcial:parcial.value.trim(),completo:completo.value.trim(),atributo:hab.value,
            nd_parcial:numero(nd1),nd_completo:numero(nd2),ocultar_vinculo:checked(vinculo),
            ocultar_passivo:checked(passivo),revisao:i.revisao??0});
        setTimeout(voltar,0);
    });
}
function resultado(r) {
    if(!r||r.dado==null) return '';
    return (r.sucesso?'Sucesso':'Falha')+' · d'+r.faces+': '+r.dado+' · '+r.atributo+' '+r.valor
        +(r.ajuste?' · ajuste '+r.ajuste:'')+(r.redutor?' · redutor '+r.redutor:'')+' · total '+r.total;
}
export async function abrirIdentificacao(mesa,fichaId=null,cartaId=null,render=null) {
    const mestre=mesa.estado.mestre;
    fichaId=fichaId??(!mestre?mesa.estado.fichas.find(f=>f.dono_id===mesa.estado.eu)?.id:null);
    const painel=grupo('rpg9-pilha',no('p','Carregando identificação…'));
    mesa.abrirDialogo('Identificação e raridade de itens',painel);
    const voltar=()=>abrirIdentificacao(mesa,fichaId,cartaId,render);
    try {
        const d=await mesa.rpc('rpg9_identificacao',{p_ficha:fichaId});
        if(!painel.isConnected||!mesa.dialogo.open) return;
        const escolha=seletor([['','Selecione uma ficha'],...d.fichas.map(f=>[f.id,f.nome])],fichaId??'');
        escolha.addEventListener('change',()=>abrirIdentificacao(mesa,escolha.value||null,null,render));
        painel.replaceChildren(grupo('rpg9-acoes',botao('Atualizar',voltar),
            ...(mestre?[botao('Nova raridade',()=>editarRaridade(mesa,null,voltar))]:[])));
        if(mestre){
            painel.append(no('h3','Raridades da campanha'));
            if(!d.raridades.length) painel.append(textoVazio('Nenhuma raridade cadastrada.'));
            for(const r of d.raridades) painel.append(grupo('rpg9-linha',no('span',r.nome),botao('Editar',()=>editarRaridade(mesa,r,voltar))));
            painel.append(no('h3','Configurar cartas comuns'));
            if(d.catalogo.length){
                const carta=seletor(d.catalogo.map(c=>[c.id,c.nome+(c.identificacao?' · identificável':'')]),cartaId??d.catalogo[0].id);
                painel.append(grupo('rpg9-acoes',campo('Carta',carta),botao('Configurar identidade',()=>configurar(mesa,d.catalogo.find(c=>c.id===carta.value),d.raridades,voltar))));
            }else painel.append(textoVazio('Cadastre uma carta comum em Cartas.'));
        }
        if(mestre||d.fichas.length>1) painel.append(campo('Ficha para consultar ou revelar',escolha));
        if(!fichaId){painel.append(textoVazio('Escolha uma ficha para administrar suas descobertas.'));return;}
        painel.append(no('h3','Conhecimento da ficha'));
        const itens=cartaId?d.itens.filter(c=>c.id===cartaId):d.itens;
        if(cartaId) painel.append(botao('Ver todos os itens',()=>abrirIdentificacao(mesa,fichaId,null,render)));
        if(!itens.length) painel.append(textoVazio('Nenhum item identificável conhecido ou disponível nesta ficha.'));
        for(const c of itens){
            const i=c.identificacao,n=c.nivel_conhecido;
            const item=grupo('rpg9-bloco rpg9-pilha',no('h4',c.nome),
                no('small',etapas[n]+(i.raridade?' · '+i.raridade:'')),no('p',c.texto,'rpg9-texto'));
            if(mestre) item.append(no('small','Nome verdadeiro: '+i.nome_real),
                no('p','Parcial: '+i.parcial),no('p','Completa: '+i.completo));
            if(render) item.append(...render(c));
            const ultimo=resultado(c.ultima_tentativa);
            if(ultimo) item.append(no('p','Último teste: '+ultimo));
            const executar=(acao,extra={})=>b=>mesa.executar(b,async()=>{
                const r=await alterar(mesa,acao,{id:crypto.randomUUID(),carta_id:c.id,ficha_id:fichaId,nivel:n+1,revisao:i.revisao,...extra});
                if(r.dado!=null) mesa.informar(resultado(r));
                else mesa.informar('Conhecimento ou configuração atualizada.');
                await voltar();
            });
            const a=grupo('rpg9-acoes');
            if(mestre){
                if(n<1) a.append(botao('Revelar parcialmente',executar('revelar',{nivel:1})));
                if(n<2) a.append(botao('Revelar completamente',executar('revelar',{nivel:2})));
                if(c.tentou&&n<2) a.append(botao('Reabrir tentativa desta ficha',executar('reabrir')));
            }else if(n<2&&c.possuida){
                const teste=n===0?i.teste_parcial:i.teste_completo;
                if(teste&&!c.tentou) a.append(botao(n===0?'Testar identificação parcial':'Testar identificação completa',executar('testar'),'rpg9-primario'));
                else item.append(no('small',c.tentou?'Já houve uma tentativa. Solicite nova oportunidade ao mestre.':'Este estágio depende do mestre.'));
            }
            if(!c.possuida) item.append(no('small','Conhecimento preservado; o item não está disponível no inventário.'));
            item.append(a);painel.append(item);
        }
    }catch(erro){painel.replaceChildren(no('p',erro.message??String(erro),'rpg9-erro'));}
}
