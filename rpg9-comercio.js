import { rotuloIdentificacao } from './rpg9-identificacao.js?v=1';
import { botao, campo, entrada, grupo, marcar, no, numero, seletor, textoVazio } from './rpg9-ui.js?v=8';

const fmt = n => Number(n).toLocaleString('pt-BR');
const moeda = (preco,nome) => preco == null ? 'Não disponível' : fmt(preco)+' '+nome;
const uuid = () => crypto.randomUUID();
const checked = c => c.querySelector('input').checked;
const inteiro = (valor,min=0,max=1000000000,required=true) => entrada('number',valor,{min,max,step:1,required});

export function resumoComercio(saldos) {
    return (saldos??[]).map(s=>moeda(s.saldo,s.nome)+(!s.ativa?' (inativo)':'')).join(' · ');
}

async function alterar(mesa,acao,dados) {
    const r=await mesa.rpc('rpg9_alterar_comercio',{p_acao:acao,p_dados:dados});
    await mesa.atualizar();
    if(acao==='mercador' && mesa.cena?.ativo) await mesa.cena.carregar(true);
    const texto={pendente:'Proposta enviada; aguarde o mestre.',concluida:'Transação concluída.',recusada:'Negociação recusada.',cancelada:'Negociação cancelada.'};
    mesa.informar(texto[r.estado]??'Configuração comercial salva.');
    return r;
}
function editarMoeda(mesa,m={}) {
    const id=m.id??uuid(), nome=entrada('text',m.nome,{required:true,maxLength:80}), ativa=marcar('Recurso ativo','sim',m.ativa??true);
    mesa.abrirFormulario(m.id?'Editar recurso de troca':'Novo recurso de troca',[
        campo('Nome',nome,'Ex.: fichas de bronze, fragmentos, moedas. Unidades inteiras.'),ativa
    ],'Salvar recurso',()=>alterar(mesa,'moeda',{id,nome:nome.value.trim(),ativa:checked(ativa),revisao:m.revisao??0}));
}
function editarMercador(mesa,m={}) {
    const id=m.id??uuid(), nome=entrada('text',m.nome,{required:true,maxLength:80});
    const npcs=mesa.estado.fichas.filter(f=>f.tipo==='npc');
    const npc=seletor([['','Sem vínculo'], ...npcs.map(f=>[f.id,f.nome]),
        ...(m.npc_id&&!npcs.some(f=>f.id===m.npc_id)?[[m.npc_id,'Manter vínculo existente']]:[])],m.npc_id??'');
    const condicoes=entrada('textarea',m.condicoes,{rows:3,maxLength:1000});
    const visivel=marcar('Disponibilizar aos jogadores','sim',m.visivel??false);
    const aprovar=marcar('Exigir aprovação do mestre em todas as transações','sim',m.aprovar??false);
    mesa.abrirFormulario(m.id?'Editar mercador':'Novo mercador',[
        campo('Nome',nome),campo('NPC no mapa',npc),campo('Condições de negociação',condicoes,'Condições narrativas; exija aprovação para arbitragem.'),visivel,aprovar
    ],'Salvar mercador',()=>alterar(mesa,'mercador',{id,npc_id:npc.value||null,nome:nome.value.trim(),condicoes:condicoes.value,visivel:checked(visivel),aprovar:checked(aprovar),revisao:m.revisao??0}));
}
function editarProduto(mesa,d,m,p={}) {
    const cartas=d.catalogo.filter(c=>p.carta_id===c.id||!m.produtos.some(x=>x.carta_id===c.id));
    const carta=seletor(cartas.map(c=>[c.id,c.nome]),p.carta_id);
    carta.disabled=Boolean(p.carta_id); carta.required=true;
    const recurso=seletor(d.moedas.map(x=>[x.id,x.nome+(!x.ativa?' (inativo)':'')]),p.moeda_id);
    recurso.required=true;
    const qtd=inteiro(p.quantidade??1,0,9999);
    const compra=inteiro(p.compra,0,1000000000,false), venda=inteiro(p.venda,0,1000000000,false);
    const ativo=marcar('Produto ativo','sim',p.ativo??true);
    mesa.abrirFormulario('Produto · '+m.nome,[
        campo('Carta comum',carta),campo('Recurso de troca',recurso),
        campo('Unidades em estoque',qtd),campo('Preço que o personagem paga',compra,'Vazio impede compras; zero permite entrega gratuita.'),
        campo('Preço que o personagem recebe',venda,'Vazio impede vendas; zero permite entrega sem pagamento.'),ativo
    ],'Salvar produto',()=>alterar(mesa,'produto',{id:carta.value,mercador_id:m.id,moeda_id:recurso.value,
        quantidade:qtd.valueAsNumber,compra:numero(compra),venda:numero(venda),ativo:checked(ativo),revisao:p.revisao??0}));
}
function ajustar(mesa,d,f) {
    const id=uuid(), r=seletor(d.moedas.map(x=>[x.id,x.nome])), qtd=inteiro(null,-1000000000);
    const motivo=entrada('textarea','',{required:true,maxLength:500,rows:3});
    mesa.abrirFormulario('Ajustar saldo · '+f.nome,[
        campo('Recurso',r),campo('Variação',qtd,'Positivo credita; negativo retira. O saldo não pode ficar negativo.'),campo('Justificativa',motivo)
    ],'Confirmar ajuste',()=>alterar(mesa,'ajuste',{id,ficha_id:f.id,moeda_id:r.value,delta:qtd.valueAsNumber,motivo:motivo.value}));
}
export function negociar(mesa,m,p,f,tipo,concluir) {
    const id=uuid(), base=p[tipo+'_efetiva']??p[tipo], oferta=marcar('Propor preço diferente (aprovação do mestre)','sim',false);
    const preco=inteiro(base), motivo=entrada('textarea','',{rows:3,maxLength:500});
    const detalhe=grupo('rpg9-pilha',campo('Preço proposto · '+p.moeda,preco),campo('Motivo da proposta',motivo));
    detalhe.hidden=true;
    oferta.querySelector('input').addEventListener('change',()=>{detalhe.hidden=!checked(oferta);preco.disabled=!checked(oferta);});
    preco.disabled=true;
    mesa.abrirFormulario((tipo==='compra'?'Comprar':'Vender')+' · '+p.nome,[
        no('p',f.nome+' · '+m.nome+' · 1 unidade · '+moeda(base,p.moeda)),
        no('small',tipo==='compra'?'A carta entra no Monte; nível mínimo '+p.nivel+' para Mão/equipamento/uso.':'Venda apenas de carta guardada, íntegra e livre de vínculos.'),
        ...(m.aprovar?[no('p','Todas as transações deste mercador precisam da aprovação do mestre.')]:[]),
        oferta,detalhe
    ],'Confirmar',async()=>{const r=await alterar(mesa,checked(oferta)?'negociar':tipo==='compra'?'comprar':'vender',{
        id,ficha_id:f.id,mercador_id:m.id,carta_id:p.carta_id,revisao:p.revisao,revisao_mercador:m.revisao,preco_cotado:base,
        ...(checked(oferta)?{tipo,preco:preco.valueAsNumber,motivo:motivo.value}:{})
    }); concluir?.(r); });
}
const status={pendente:'Aguardando aprovação',concluida:'Concluída',recusada:'Recusada',cancelada:'Cancelada'};
function historico(mesa,painel,d,fichaId) {
    painel.append(no('h3','Negociações e histórico'));
    if(!d.historico.length) painel.append(textoVazio('Nenhuma transação registrada.'));
    for(const h of d.historico) {
        const tipo=h.tipo==='ajuste'?'Ajuste':h.tipo==='compra'?'Compra':'Venda';
        const cartao=grupo('rpg9-bloco rpg9-pilha',
            no('strong',tipo+' · '+(h.carta_nome??h.moeda_nome)+' · '+h.ficha_nome),
            no('p',moeda(h.preco,h.moeda_nome)+' · '+status[h.estado]+(h.mercador_nome?' · '+h.mercador_nome:'')),
            ...(h.motivo?[no('p',h.motivo)]:[]),
            ...(h.estado==='concluida'?[no('small','Saldo: '+fmt(h.saldo_anterior)+' → '+fmt(h.saldo_atual))]:[]),
            no('small',new Date(h.criada_em).toLocaleString('pt-BR')));
        if(h.estado==='pendente') {
            const acionar=acao=>b=>mesa.executar(b,async()=>{await alterar(mesa,acao,{id:h.id});await abrirComercio(mesa,fichaId);});
            cartao.append(grupo('rpg9-acoes',...(mesa.estado.mestre?[
                botao('Aprovar preço proposto',acionar('aprovar'),'rpg9-primario'),botao('Recusar',acionar('recusar'))
            ]:[botao('Cancelar proposta',acionar('cancelar'))])));
        }
        painel.append(cartao);
    }
}
export async function abrirComercio(mesa,fichaId=null,prioridade) {
    const painel=grupo('rpg9-pilha',no('p','Carregando comércio…'));
    mesa.abrirDialogo('Comércio e mercadores',painel);
    try {
        const d=await mesa.rpc('rpg9_comercio',{p_ficha:fichaId});
        if(!painel.isConnected||!mesa.dialogo.open) return;
        const mestre=mesa.estado.mestre;
        if(mestre && prioridade) {
            const pedido=d.historico.find(x=>x.id===prioridade && x.estado==='pendente');
            painel.replaceChildren(botao('Ver comércio completo',()=>abrirComercio(mesa)));
            if(pedido) historico(mesa,painel,{historico:[pedido]},null);
            else painel.append(textoVazio('Proposta indisponível. Confira o histórico.'));
            return;
        }
        const f=d.fichas.find(x=>x.id===fichaId)??(!mestre?d.fichas[0]:null);
        if(f&&!fichaId)return abrirComercio(mesa,f.id);
        const escolha=seletor([['','Selecione uma ficha'],...d.fichas.map(x=>[x.id,x.nome])],f?.id??'');
        escolha.addEventListener('change',()=>abrirComercio(mesa,escolha.value||null));
        painel.replaceChildren(grupo('rpg9-acoes',botao('Atualizar',()=>abrirComercio(mesa,fichaId)),
            ...(mestre?[botao('Novo recurso de troca',()=>editarMoeda(mesa)),botao('Novo mercador',()=>editarMercador(mesa))]:[])));
        if(mestre) {
            painel.append(no('h3','Recursos de troca'));
            if(!d.moedas.length) painel.append(textoVazio('Não há recursos cadastrados.'));
            for(const r of d.moedas) painel.append(grupo('rpg9-linha',no('span',r.nome+(r.ativa?'':' · inativo')),botao('Editar',()=>editarMoeda(mesa,r))));
        }
        if(d.fichas.length>1||mestre) painel.append(campo('Ficha para negociar',escolha));
        if(f) {
            painel.append(grupo('rpg9-bloco rpg9-pilha',no('strong',f.nome+' · Nv. '+f.nivel),
                no('p',resumoComercio(f.saldos)||'Sem recursos de troca.'),
                ...(mestre&&d.moedas.length?[botao('Ajustar saldo',()=>ajustar(mesa,d,f))]:[])));
        } else painel.append(textoVazio(mestre?'Escolha uma ficha formada para ajustar saldos ou negociar.':'Nenhuma ficha formada para negociar.'));
        painel.append(no('h3','Mercadores'));
        if(!d.mercadores.length) painel.append(textoVazio('Nenhum mercador disponível.'));
        for(const m of d.mercadores) {
            const item=grupo('rpg9-bloco rpg9-pilha',no('h4',m.nome),
                no('small',(m.visivel?'Disponível':'Oculto')+' · '+(m.aprovar?'Requer aprovação':'Negociação direta')),
                ...(m.condicoes?[no('p',m.condicoes)]:[]));
            if(mestre) item.append(grupo('rpg9-acoes',botao('Editar mercador',()=>editarMercador(mesa,m)),
                ...(d.moedas.length&&d.catalogo.some(c=>!m.produtos.some(p=>p.carta_id===c.id))?[botao('Cadastrar produto',()=>editarProduto(mesa,d,m))]:[])));
            if(!m.produtos.length) item.append(textoVazio('Nenhum produto cadastrado.'));
            for(const p of m.produtos) {
                const ativo=m.visivel&&p.ativo&&p.moeda_ativa;
                const cartao=grupo('rpg9-bloco rpg9-pilha',no('strong',p.nome),
                    no('small',p.tipo+' · Nível mínimo '+p.nivel+' · Estoque '+p.quantidade+(!p.ativo?' · Inativo':'')),
                    ...(p.identificacao?[no('small',rotuloIdentificacao(p))]:[]),no('p',p.texto),no('p','Comprar: '+moeda(p.compra_efetiva??p.compra,p.moeda)+' · Vender: '+moeda(p.venda_efetiva??p.venda,p.moeda)),
                    ...(mestre&&f&&(p.compra_efetiva!==p.compra||p.venda_efetiva!==p.venda)?[no('small','Preços base: '+moeda(p.compra,p.moeda)+' / '+moeda(p.venda,p.moeda))]:[]));
                const a=grupo('rpg9-acoes');
                if(mestre) a.append(botao('Editar produto',()=>editarProduto(mesa,d,m,p)));
                if(f&&ativo) {
                    if(p.compra!==null&&p.quantidade>0) a.append(botao('Comprar',()=>negociar(mesa,m,p,f,'compra'),'rpg9-primario'));
                    if(p.venda!==null&&f.vendaveis.includes(p.carta_id)&&p.quantidade<9999) a.append(botao('Vender',()=>negociar(mesa,m,p,f,'venda')));
                }
                cartao.append(a);item.append(cartao);
            }
            painel.append(item);
        }
        historico(mesa,painel,d,fichaId);
    } catch(e) {
        if(painel.isConnected) painel.replaceChildren(no('p',e.message||'Comércio indisponível.'),botao('Tentar novamente',()=>abrirComercio(mesa,fichaId)));
    }
}
