import {botao,campo,entrada,grupo,marcar,no,numero,seletor,textoVazio} from './rpg9-ui.js?v=8';

const tipos=[['faccao','Facção'],['npc','NPC'],['localidade','Localidade']];
const disposicoes=[['hostil','Hostil'],['cautelosa','Cautelosa'],['neutra','Neutra'],['receptiva','Receptiva'],['aliada','Aliada']];
const visibilidades=[['oculta','Oculta'],['categoria','Somente categoria e disposição'],['valor','Valor, categoria e histórico numérico']];
const regras=[['dialogo','Acesso a diálogo/opção'],['missao','Disponibilidade de missão'],['preco','Preços de mercador'],
 ['evento_dialogo','Alterar após diálogo'],['evento_objeto','Alterar após interação com objeto'],['evento_missao','Alterar após concluir missão']];
const rotulo=(lista,v)=>lista.find(x=>x[0]===v)?.[1]??v;
const lista=a=>a.map(x=>[x.id,x.nome]);
const inteiro=(v,min=-1000000,max=1000000,required=true)=>entrada('number',v,{min,max,step:1,required});
const checked=x=>x.querySelector('input').checked;
const uid=()=>crypto.randomUUID();
const listaAlvos=(d,t)=>t==='dialogo'||t==='evento_dialogo'?d.dialogos:t==='missao'||t==='evento_missao'?d.missoes:t==='preco'?d.mercadores:d.objetos;
async function alterar(mesa,acao,dados,voltar) {
    await mesa.rpc('rpg9_alterar_reputacao',{p_acao:acao,p_dados:dados});
    await mesa.atualizar();
    setTimeout(voltar,0);
}

function entidade(mesa,d,e,voltar) {
    const tipo=seletor(tipos,e?.tipo??'faccao'), nome=entrada('text',e?.nome,{maxLength:100,required:true});
    const alvo=seletor([],e?.alvo_id), visivel=marcar('Entidade conhecida pelos jogadores','sim',e?.visivel??false);
    const minimo=inteiro(e?.minimo),maximo=inteiro(e?.maximo),inicial=inteiro(e?.inicial);
    const cn=campo('Nome da facção',nome),ca=campo('NPC ou localidade',alvo);
    const categorias=grupo('rpg9-pilha'), linhas=[];
    function adicionar(c={}) {
        const n=entrada('text',c.nome,{maxLength:80,required:true});
        const a=inteiro(c.min),b=inteiro(c.max),dis=seletor(disposicoes,c.disposicao??'neutra');
        const registro={ler:()=>({nome:n.value.trim(),min:numero(a),max:numero(b),disposicao:dis.value})};
        const linha=grupo('rpg9-bloco rpg9-pilha',campo('Categoria',n),
            grupo('rpg9-grade',campo('De',a),campo('Até',b),campo('Disposição',dis)),
            botao('Remover categoria',()=>{linhas.splice(linhas.indexOf(registro),1);linha.remove();}));
        linhas.push(registro);categorias.append(linha);
    }
    for(const c of e?.categorias??[]) adicionar(c);
    function atualizar() {
        cn.hidden=tipo.value!=='faccao';nome.disabled=cn.hidden;ca.hidden=!cn.hidden;alvo.disabled=ca.hidden;
        const anterior=alvo.value||e?.alvo_id;
        alvo.replaceChildren(...(tipo.value==='npc'?d.npcs:tipo.value==='localidade'?d.localidades:[]).map(x=>new Option(x.nome,x.id)));
        if(anterior) alvo.value=anterior;
        if(!alvo.value&&alvo.options.length) alvo.selectedIndex=0;
    }
    tipo.addEventListener('change',atualizar);atualizar();tipo.disabled=!!e;if(e) alvo.disabled=true;
    mesa.abrirFormulario(e?'Editar entidade':'Nova entidade de reputação',[
        campo('Tipo',tipo),cn,ca,visivel,
        grupo('rpg9-grade',campo('Mínimo',minimo),campo('Máximo',maximo),campo('Valor inicial',inicial)),
        no('h4','Categorias de relacionamento'),no('small','Faixas inclusivas, sem sobreposição. Sem categorias, use somente o valor numérico. A disposição orienta a interpretação; não força combate.'),
        categorias,botao('Adicionar categoria',()=>adicionar())
    ],'Salvar entidade',()=>alterar(mesa,'entidade',{id:e?.id??uid(),revisao:e?.revisao??0,tipo:tipo.value,
        alvo_id:tipo.value==='faccao'?null:alvo.value,nome:nome.value.trim(),minimo:numero(minimo),maximo:numero(maximo),inicial:numero(inicial),
        categorias:linhas.map(l=>l.ler()),visivel:checked(visivel)},voltar));
}
function relacao(mesa,d,r,voltar) {
    const e=seletor(lista(d.entidades),r?.entidade_id),f=seletor([['','Coletivo'],...lista(d.fichas)],r?.ficha_id??'');
    const vis=seletor(visibilidades,r?.visibilidade??'oculta');
    e.disabled=f.disabled=!!r;
    mesa.abrirFormulario(r?'Visibilidade da relação':'Criar relacionamento',[
        campo('Entidade',e),campo('Personagem ou coletivo',f),campo('Informação conhecida',vis),
        no('small','A relação individual prevalece sobre a coletiva. O registro começa no valor corrente coletivo ou inicial; ajuste depois se desejar. A entidade também deve estar conhecida.')
    ],'Salvar relação',()=>alterar(mesa,'relacao',{id:r?.id??uid(),revisao:r?.revisao??0,entidade_id:e.value,ficha_id:f.value||null,visibilidade:vis.value},voltar));
}
function ajuste(mesa,r,voltar) {
    const modo=seletor([['delta','Somar ou retirar'],['fixar','Corrigir para valor absoluto']],'delta');
    const valor=inteiro(null,-2000000,2000000),motivo=entrada('textarea','',{required:true,maxLength:500,rows:3});
    const evento=uid();
    mesa.abrirFormulario('Ajustar · '+r.nome,[no('p',(r.ficha??'Coletivo')+' · atual: '+r.valor),campo('Modo',modo),
        campo('Valor',valor,'A alteração respeita o mínimo e máximo definidos pelo mestre.'),campo('Justificativa',motivo)],
        'Confirmar ajuste',()=>alterar(mesa,'ajuste',{id:r.id,evento_id:evento,revisao:r.revisao,modo:modo.value,valor:numero(valor),motivo:motivo.value.trim()},voltar));
}
function regra(mesa,d,r,voltar) {
    const tipo=seletor(regras,r?.tipo??'dialogo'),e=seletor(lista(d.entidades),r?.entidade_id);
    const alvo=seletor([],r?.alvo_id),opcao=seletor([],r?.opcao_id);
    const mn=inteiro(r?.minimo,-1000000,1000000,false),mx=inteiro(r?.maximo,-1000000,1000000,false);
    const compra=inteiro(r?.compra_pct??100,0,1000),venda=inteiro(r?.venda_pct??100,0,1000),prioridade=inteiro(r?.prioridade??0);
    const delta=inteiro(r?.delta,-2000000,2000000),coletivo=marcar('Aplicar ao coletivo','sim',r?.coletivo??false);
    const dest=seletor([['','Personagem do desfecho'],...lista(d.fichas)],r?.destinatario_id??'');
    const sucesso=seletor([['true','Sucesso'],['false','Falha']],String(r?.sucesso??true));
    const ativo=marcar('Regra ativa','sim',r?.ativa??true);
    const op=campo('Opção específica (opcional)',opcao);
    const criterio=grupo('rpg9-grade',campo('Reputação mínima (opcional)',mn),campo('Reputação máxima (opcional)',mx));
    const precos=grupo('rpg9-grade',campo('Compra (% do preço base)',compra),campo('Venda (% do preço base)',venda),campo('Prioridade',prioridade));
    const evento=grupo('rpg9-pilha',campo('Variação de reputação',delta),coletivo,campo('Destinatário fixo (opcional)',dest),campo('Resultado',sucesso));
    function opcoes() {
        const ant=opcao.value||r?.opcao_id;
        const x=listaAlvos(d,tipo.value).find(x=>x.id===alvo.value);
        opcao.replaceChildren(new Option('Todas',''),...(x?.opcoes??[]).map(x=>new Option(x.nome,x.id)));
        if(ant) opcao.value=ant;
    }
    function atualizar() {
        const ant=alvo.value||r?.alvo_id,ev=tipo.value.startsWith('evento_');
        alvo.replaceChildren(...listaAlvos(d,tipo.value).map(x=>new Option(x.nome,x.id)));
        if(ant) alvo.value=ant;
        if(!alvo.value&&alvo.options.length) alvo.selectedIndex=0;
        op.hidden=!['dialogo','evento_dialogo'].includes(tipo.value);
        opcao.disabled=op.hidden;criterio.hidden=ev;mn.disabled=mx.disabled=ev;
        precos.hidden=tipo.value!=='preco';compra.disabled=venda.disabled=prioridade.disabled=precos.hidden;
        evento.hidden=!ev;delta.disabled=!ev;sucesso.disabled=!ev||tipo.value==='evento_missao';
        dest.disabled=!ev||checked(coletivo); if(tipo.value==='evento_missao') sucesso.value='true';
        opcoes();
    }
    tipo.addEventListener('change',atualizar);alvo.addEventListener('change',opcoes);
    coletivo.querySelector('input').addEventListener('change',()=>dest.disabled=checked(coletivo));atualizar();
    mesa.abrirFormulario(r?'Editar regra':'Nova regra de reputação',[
        campo('Entidade de referência',e),campo('Tipo de regra',tipo),campo('Alvo',alvo),op,criterio,precos,evento,ativo,
        no('small','Critérios de acesso são cumulativos. Preço usa somente a maior prioridade elegível (sem somar percentuais). O mestre pode desativar uma regra ou negociar preço explícito.')
    ],'Salvar regra',()=>alterar(mesa,'regra',{id:r?.id??uid(),revisao:r?.revisao??0,entidade_id:e.value,
        tipo:tipo.value,alvo_id:alvo.value,opcao_id:op.hidden?null:opcao.value||null,
        minimo:criterio.hidden?null:numero(mn),maximo:criterio.hidden?null:numero(mx),
        compra_pct:precos.hidden?100:numero(compra),venda_pct:precos.hidden?100:numero(venda),prioridade:precos.hidden?0:numero(prioridade),
        delta:evento.hidden?null:numero(delta),coletivo:!evento.hidden&&checked(coletivo),destinatario_id:evento.hidden||checked(coletivo)?null:dest.value||null,
        sucesso:sucesso.value==='true',ativa:checked(ativo)},voltar));
}

export async function abrirReputacao(mesa) {
    const painel=grupo('rpg9-pilha',no('p','Carregando reputação…'));
    mesa.abrirDialogo('Reputação, facções e relacionamentos',painel);
    const voltar=()=>abrirReputacao(mesa);
    try {
        const d=await mesa.rpc('rpg9_reputacao',{});
        if(!painel.isConnected||!mesa.dialogo.open)return;
        const mestre=mesa.estado.mestre;
        painel.replaceChildren(grupo('rpg9-acoes',botao('Atualizar',voltar),
            ...(mestre?[botao('Nova entidade',()=>entidade(mesa,d,null,voltar)),
                ...(d.entidades.length?[botao('Novo relacionamento',()=>relacao(mesa,d,null,voltar)),botao('Nova regra',()=>regra(mesa,d,null,voltar))]:[])]:[])));
        if(mestre){
            painel.append(no('h3','Entidades e escalas'));
            for(const e of d.entidades) painel.append(grupo('rpg9-bloco rpg9-pilha',grupo('rpg9-linha',no('strong',e.nome+' · '+rotulo(tipos,e.tipo)),botao('Editar entidade',()=>entidade(mesa,d,e,voltar))),
                no('small',e.minimo+' a '+e.maximo+' · Inicial '+e.inicial+' · '+(e.visivel?'Conhecida':'Oculta')),
                ...e.categorias.map(c=>no('span',c.nome+' · '+c.min+' a '+c.max+' · '+rotulo(disposicoes,c.disposicao)))));
        }
        painel.append(no('h3','Relacionamentos'));
        if(!d.relacoes.length)painel.append(textoVazio('Nenhum relacionamento conhecido.'));
        for(const r of d.relacoes){
            const bloco=grupo('rpg9-bloco rpg9-pilha',no('strong',r.nome+' · '+(r.ficha??'Coletivo')),
                no('small',[rotulo(tipos,r.tipo),r.valor!=null?'Reputação '+r.valor:null,r.categoria,r.disposicao&&rotulo(disposicoes,r.disposicao),mestre&&rotulo(visibilidades,r.visibilidade)].filter(Boolean).join(' · ')));
            if(mestre) bloco.append(grupo('rpg9-acoes',botao('Ajustar reputação',()=>ajuste(mesa,r,voltar)),botao('Editar visibilidade',()=>relacao(mesa,d,r,voltar))));
            if(r.historico.length){
                const hist=no('details');hist.append(no('summary','Histórico de reputação'));
                for(const h of r.historico)hist.append(no('p',h.anterior+' → '+h.atual+' · '+new Date(h.criado_em).toLocaleString('pt-BR')+(mestre?' · '+h.fonte_tipo+' · '+h.motivo:'')));
                bloco.append(hist);
            }
            painel.append(bloco);
        }
        if(mestre){
            painel.append(no('h3','Critérios e consequências automáticas'));
            for(const r of d.regras){
                const a=listaAlvos(d,r.tipo).find(x=>x.id===r.alvo_id),op=a?.opcoes?.find(x=>x.id===r.opcao_id);
                painel.append(grupo('rpg9-bloco rpg9-pilha',no('strong',rotulo(regras,r.tipo)+' · '+(a?.nome??'Alvo removido')),
                    no('small',d.entidades.find(x=>x.id===r.entidade_id)?.nome+' · '+(op?op.nome+' · ':'')+(r.ativa?'Ativa':'Inativa')),
                    no('p',r.tipo.startsWith('evento_')?(r.delta>0?'+':'')+r.delta+' · '+(r.coletivo?'Coletivo':r.destinatario_id?d.fichas.find(x=>x.id===r.destinatario_id)?.nome??'Ficha removida':'Personagem do desfecho')+' · '+(r.sucesso?'Sucesso':'Falha'):
                    (r.minimo??'Sem mínimo')+' a '+(r.maximo??'Sem máximo')+(r.tipo==='preco'?' · Compra '+r.compra_pct+'% · Venda '+r.venda_pct+'% · Prioridade '+r.prioridade:'')),
                    botao('Editar regra',()=>regra(mesa,d,r,voltar))));
            }
        }
    }catch(e){if(painel.isConnected)painel.replaceChildren(no('p',e.message||'Reputação indisponível.'),botao('Tentar novamente',voltar));}
}
