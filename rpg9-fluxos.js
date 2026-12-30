import { atributos, botao, campo, entrada, grupo, no, seletor, textoVazio } from './rpg9-ui.js?v=8';

const tipos = {
    inicio:'Início', item:'Possui item?', reserva:'Tem reserva?', estado:'Estado do mundo?',
    teste:'Teste', escolha:'Escolha', mensagem:'Mensagem', revelar:'Revelar segredo',
    premio:'Recompensa', recurso:'Alterar reserva', condicao:'Aplicar condição', remover:'Encerrar condição',
    mundo:'Modificar mundo', cena:'Abrir cena', fim:'Fim'
};
const alvos = {
    dialogo:'Diálogo', missao:'Missão', saida:'Passagem', ambiente:'Ambiente', rota:'Rota',
    local:'Situação do local', mapa:'Local no mapa', descricao:'Descrição de missão', evento:'Encontro',
    relacao:'Reputação', mercador:'Mercador', negociacao:'Exigir aprovação', condicoes:'Condições comerciais'
};
const situacoes = { aberta:'Em andamento', pausada:'Em pausa', cancelada:'Cancelada', concluida:'Concluída' };
const restricoes = { movimento:'Movimento', recuperacao:'Recuperação', teste:'Testes', usar:'Usar cartas', reagir:'Reagir', defender:'Defender' };
const ramifica = b => ['teste','item','escolha','estado','reserva'].includes(b.tipo);
const portas = b => b.tipo === 'fim' ? [] : ramifica(b) ? ['sim','nao'] : ['sim'];
const rotulo = (b,p) => !ramifica(b) ? 'Seguir' : b.tipo === 'teste' ? (p === 'sim' ? 'Sucesso' : 'Falha')
    : b.tipo === 'escolha' ? (p === 'sim' ? b.positivo : b.negativo) : p === 'sim' ? 'Sim' : 'Não';
const pilha = (...itens) => grupo('rpg9-pilha',...itens);
const linha = (...itens) => grupo('rpg9-acoes',...itens);
const caixa = (...itens) => grupo('rpg9-bloco rpg9-pilha',...itens);
const acao = (nome, fn) => botao(nome, fn, 'fluxo-principal');
const pares = mapa => Object.entries(mapa).sort((a,b)=>a[1].localeCompare(b[1],'pt-BR'));
const uuid = () => crypto.randomUUID();
const localizar = (g,id) => g.blocos.find(b => b.id === id);
const tipoAlvo = b => (b.alvo || '').split(':')[0];
const nomeFonte = (k,n) => ({objeto:'Interação',dialogo:'Diálogo',missao:'Missão'}[k.split(':')[0]] + ' · ' + n +
    (k.startsWith('missao:') ? '' : k.endsWith(':true') ? ' · Sucesso' : ' · Falha'));
function resumo(b,d) {
    switch (b.tipo) {
        case 'inicio': return !b.fonte ? 'Selecione a origem' : b.fonte === 'manual' ? 'Manual' : nomeFonte(b.fonte,d.fontes[b.fonte] || 'Ausente');
        case 'teste': return '1d + '+b.atributo+' ≥ '+b.nd+' · '+b.pa+' PA';
        case 'item': return d.cartas[b.alvo];
        case 'premio': return b.quantidade+' × '+(d.cartas[b.alvo] || 'Selecione a carta');
        case 'revelar': return d.segredos[b.alvo];
        case 'cena': return d.cenas[b.alvo];
        case 'recurso': return b.alvo+' '+(b.valor > 0 ? '+' : '')+b.valor;
        case 'reserva': return b.alvo+' ≥ '+b.valor;
        case 'mundo': case 'estado': return (d.alvos[b.alvo]?.nome || 'Alvo')+' → '+({true:'Sim',false:'Não'}[b.valor] ?? b.valor);
        case 'fim': return 'Encerrar evento';
        default: return b.texto;
    }
}
function novoBloco(tipo,id) {
    const padroes = {
        inicio:{fonte:'manual'}, teste:{atributo:'A',nd:12,pa:0}, escolha:{positivo:'Sim',negativo:'Não'},
        premio:{quantidade:1,chave:id}, condicao:{alvo:'movimento',turnos:1},
        recurso:{alvo:'FV',valor:-1}, reserva:{alvo:'FV',valor:1}, mundo:{valor:'true'}, estado:{valor:'true'}
    };
    return {id,tipo,...padroes[tipo]};
}

// Uma camada por profundidade. Um rascunho cíclico também precisa ser desenhável.
function posicoes(blocos) {
    const pos = new Map(), pendentes = new Set(blocos);
    let y = 0, largura = 1;
    const niveis = [];
    while (pendentes.size) {
        let nivel = [...pendentes].filter(b => ![...pendentes].some(o => portas(o).some(p => o[p] === b.id)));
        if (!nivel.length) nivel = [[...pendentes][0]];
        nivel.forEach(b => pendentes.delete(b));
        niveis.push(nivel);
        largura = Math.max(largura,nivel.length);
    }
    for (const nivel of niveis) {
        nivel.forEach((b,i) => pos.set(b.id, {x:48+((largura-nivel.length)/2+i)*244,y:y+18}));
        y += 162;
    }
    return {pos, largura:largura*244+64, altura:y};
}

function diagrama(g,d,{atual,passos=[],selecionar,ligar,origem}) {
    const {pos,largura,altura} = posicoes(g.blocos);
    const tela = grupo('fluxo-tela'), mapa = grupo('fluxo-mapa'), folha = grupo('fluxo-folha',mapa);
    tela.append(folha);
    const svg = document.createElementNS('http://www.w3.org/2000/svg','svg');
    svg.setAttribute('width',largura); svg.setAttribute('height',altura);
    svg.setAttribute('aria-hidden','true');
    mapa.append(svg);
    for (const b of g.blocos) {
        const {x,y} = pos.get(b.id), passo = passos.find(p => p.id === b.id);
        const titulo = tipos[b.tipo]+' · '+b.id;
        const detalhe = resumo(b,d) || 'Configurar';
        const cab = botao('',()=>selecionar?.(b),'fluxo-cab');
        cab.append(no('strong',(passo?'✓ ':'')+titulo),no('span',detalhe));
        cab.title = titulo+' — '+detalhe;
        if (!selecionar) cab.disabled = true;
        const saidas = grupo('fluxo-saidas');
        const bloco = grupo('fluxo-no',cab,saidas);
        bloco.style.left = x+'px'; bloco.style.top = y+'px';
        bloco.classList.toggle('visitado',Boolean(passo));
        bloco.classList.toggle('atual',atual === b.id);
        mapa.append(bloco);
        for (const p of portas(b)) {
            const alvo = pos.get(b[p]);
            const saida = botao(rotulo(b,p)||p,()=>ligar?.(b,p),'fluxo-porta');
            saida.title = (ligar ? 'Conectar · ' : '')+rotulo(b,p)+' → '+(b[p] || 'Sem destino');
            saida.setAttribute('aria-label',b.id+' · '+saida.title);
            if (!ligar) saida.disabled = true;
            saida.classList.toggle('marcada',Boolean(origem && origem.b === b && origem.p === p));
            saida.classList.toggle('falta',!alvo);
            saidas.append(saida);
            if (!alvo) continue;
            const x1 = x+(ramifica(b) ? p==='sim'?54:162 : 108), y1 = y+108;
            const x2 = alvo.x+108, y2 = alvo.y, trilho = p==='sim'?16:largura-16;
            const path = document.createElementNS(svg.namespaceURI,'path');
            const linha = y2-y1>90 || y2<y1
                ? 'V '+(y1+17)+' H '+trilho+' V '+(y2-17)+' H '+x2+' V '+y2
                : 'C '+x1+' '+(y1+33)+' '+x2+' '+(y2-33)+' '+x2+' '+y2;
            path.setAttribute('d','M '+x1+' '+y1+' '+linha+' m -5 -7 l 5 7 5 -7');
            path.setAttribute('class',passo?.ramo === p?'percorrido':p);
            svg.append(path);
        }
    }
    let zoom = 1;
    function ajustar(z,id) {
        zoom = Math.min(1.4,Math.max(.35,z));
        mapa.style.transform = 'scale('+zoom+')';
        folha.style.width = largura*zoom+'px';
        folha.style.height = altura*zoom+'px';
        const ponto = pos.get(id);
        if (ponto) {
            tela.scrollLeft = (ponto.x+108)*zoom-tela.clientWidth/2;
            tela.scrollTop = (ponto.y+54)*zoom-tela.clientHeight/2;
        }
    }
    requestAnimationFrame(()=>ajustar(Math.min(1,tela.clientWidth/largura),atual));
    return pilha(linha(botao('−',()=>ajustar(zoom-.15,atual)),botao('+',()=>ajustar(zoom+.15,atual)),
        botao('Ajustar',()=>ajustar(Math.min(tela.clientWidth/largura,tela.clientHeight/altura),atual)),
        botao('Centralizar',()=>ajustar(1,atual))),tela);
}

function propriedades(b,g,d,redesenhar,excluir) {
    const painel = pilha(no('h3',tipos[b.tipo]+' · '+b.id));
    function valor(k,label,tipo='text',opcoes={}) {
        const campoValor = entrada(tipo,b[k],opcoes);
        campoValor.oninput = () => { b[k] = tipo==='number' ? (campoValor.value===''?null:campoValor.valueAsNumber) : campoValor.value; };
        campoValor.onchange = () => redesenhar(false);
        painel.append(campo(label,campoValor));
    }
    function lista(k,label,opcoes,aoMudar) {
        const op = [['','Selecione…'],...opcoes];
        if (b[k] && !op.some(([id])=>id===b[k])) op.push([b[k],'Referência ausente']);
        const el = seletor(op,b[k]);
        el.onchange = () => {
            if (el.value) b[k] = el.value; else delete b[k];
            aoMudar?.(); redesenhar(Boolean(aoMudar));
        };
        painel.append(campo(label,el));
    }
    const num = (k,label,min=1) => valor(k,label,'number',{min,max:9999});
    if (['mensagem','teste','escolha','condicao','remover'].includes(b.tipo))
        valor('texto',b.tipo==='mensagem'?'Mensagem para a ficha':b.tipo==='escolha'?'Pergunta':'Nome',
            b.tipo==='mensagem'?'textarea':'text',{maxLength:b.tipo==='mensagem'?1200:80});
    switch (b.tipo) {
        case 'inicio':
            lista('fonte','Início manual ou confirmação do motor',[['manual','Somente manual'],...pares(d.fontes).map(([k,n])=>[k,nomeFonte(k,n)])]);
            break;
        case 'escolha':
            valor('positivo','Primeira opção'); valor('negativo','Segunda opção'); break;
        case 'teste':
            lista('atributo','Atributo',atributos); num('nd','ND'); num('pa','Custo em PA com turnos ativos',0); break;
        case 'item': case 'premio':
            lista('alvo','Carta de inventário',pares(d.cartas));
            if (b.tipo==='premio') {
                num('quantidade','Quantidade'); valor('chave','Identificador da entrega','text',{maxLength:60});
                painel.append(textoVazio('Uma entrega por identificador neste modelo, mesmo em outra tentativa. Uma cópia tem entregas próprias.'));
            }
            break;
        case 'revelar':
            lista('alvo','Objeto, informação ou passagem',pares(d.segredos));
            painel.append(textoVazio('A descoberta respeita o público definido em Segredos.')); break;
        case 'cena':
            lista('alvo','Cena preparada nesta sessão',pares(d.cenas));
            painel.append(textoVazio('Abre com o elenco preparado. Não move a ficha.')); break;
        case 'condicao':
            lista('alvo','Bloquear',Object.entries(restricoes)); num('turnos','Turnos'); break;
        case 'remover':
            painel.append(textoVazio('Encerra restrições sem carta na ficha desta cena com o nome exato.')); break;
        case 'recurso': case 'reserva':
            lista('alvo','Reserva',['FV','FM','FE'].map(x=>[x,x]));
            num('valor',b.tipo==='reserva'?'Valor mínimo':'Variação com sinal',-9999); break;
        case 'estado': case 'mundo': {
            const op = Object.entries(d.alvos).map(([k,v])=>[k,alvos[k.split(':')[0]]+' · '+v.nome]);
            lista('alvo','Diálogo, missão ou estado',op.sort((a,b)=>a[1].localeCompare(b[1])),()=>{
                b.valor = ['local','descricao','condicoes','relacao'].includes(tipoAlvo(b)) ? '' : 'true';
            });
            if (['local','descricao','condicoes'].includes(tipoAlvo(b))) valor('valor','Texto','textarea');
            else if (tipoAlvo(b)==='relacao') valor('valor','Reputação','number');
            else lista('valor','Disponível ou ativo',[['true','Sim'],['false','Não']]);
            break;
        }
    }
    if (portas(b).length) painel.append(no('h4','Conexões'));
    for (const p of portas(b)) lista(p,rotulo(b,p)+' →',g.blocos.filter(o=>o!==b && o.tipo!=='inicio').map(o=>[o.id,tipos[o.tipo]+' · '+o.id]));
    if (b.tipo!=='inicio') painel.append(botao('Excluir bloco',excluir));
    return painel;
}

function editar(painel,d,modelo,enviar,voltar) {
    const m = structuredClone(modelo), g = m.grafo;
    let atual = g.blocos[0], origem;
    const nome = entrada('text',m.nome,{maxLength:100});
    nome.oninput = () => { m.nome = nome.value; };
    const tipo = seletor(Object.entries(tipos).filter(([k])=>k!=='inicio'),'mensagem');
    const mapa = pilha(), lado = pilha(), ajuda = textoVazio('');
    function selecionar(b) {
        if (origem && origem.b !== b && b.tipo!=='inicio') origem.b[origem.p] = b.id;
        atual = b;
        origem = null;
        desenhar();
    }
    function ligar(b,p) {
        origem = origem?.b===b && origem.p===p ? null : {b,p};
        atual = b;
        desenhar();
    }
    function adicionar() {
        if (g.blocos.length>=80) { ajuda.textContent = 'Limite de 80 blocos.'; return; }
        let n = 1;
        while (localizar(g,'b'+n)) n++;
        const b = novoBloco(tipo.value,'b'+n);
        const de = origem?.b || atual, p = origem?.p || 'sim';
        if (de && de.tipo!=='fim') {
            if (de[p] && b.tipo!=='fim') b.sim = de[p];
            de[p] = b.id;
        }
        g.blocos.push(b);
        selecionar(b);
    }
    function excluir() {
        for (const o of g.blocos) for (const p of portas(o)) if (o[p]===atual.id) delete o[p];
        g.blocos.splice(g.blocos.indexOf(atual),1);
        origem = null;
        selecionar(g.blocos[0]);
    }
    function desenhar(recriar=true) {
        ajuda.textContent = origem ? 'Conectando '+origem.b.id+' · '+rotulo(origem.b,origem.p)+'. Selecione o destino ou adicione um bloco.'
            : 'Selecione uma saída e depois o bloco de destino. Adicionar insere no caminho selecionado.';
        mapa.replaceChildren(diagrama(g,d,{atual:atual?.id,selecionar,ligar,origem}));
        if (recriar) lado.replaceChildren(propriedades(atual,g,d,desenhar,excluir));
    }
    function simular() {
        const passos = [];
        function mostrar(b) {
            const escolhas = linha();
            for (const p of portas(b)) escolhas.append(botao(rotulo(b,p),()=>{
                passos.push({id:b.id,ramo:p});
                mostrar(localizar(g,b[p]));
            }));
            const info = caixa(no('h3',tipos[b.tipo]+' · '+b.id),no('p',resumo(b,d)),escolhas,
                botao('Recomeçar',simular),botao('Voltar à edição',montar));
            painel.replaceChildren(no('h3','Ensaio sem efeitos'),
                textoVazio('Escolha os resultados para percorrer o modelo. A ficha e a campanha ficam intactas.'),
                grupo('fluxo-grade',diagrama(g,d,{atual:b.id,passos}),info));
        }
        mostrar(g.blocos.find(b=>b.tipo==='inicio'));
    }
    function montar() {
        painel.replaceChildren(linha(campo('Nome do evento',nome),
            acao('Salvar rascunho',()=>enviar('salvar',m)),
            botao('Validar e testar',()=>enviar('validar',{grafo:g},simular)),botao('Voltar',voltar)),
            textoVazio('Salvar desativa o modelo para revisão. Execuções iniciadas preservam sua versão.'),
            linha(campo('Tipo de bloco',tipo),botao('Adicionar bloco',adicionar)),ajuda,grupo('fluxo-grade',mapa,lado));
        desenhar();
    }
    montar();
}

function respostas(b,agir) {
    if (!b || !['teste','escolha','mensagem'].includes(b.tipo)) return [];
    const controles = [no('p',b.texto,'rpg9-texto')];
    if (b.tipo==='teste') controles.push(no('strong','1d'+b.faces+' + '+b.atributo+' · ND '+b.nd+' · '+b.pa+' PA com turnos ativos'),
        acao('Rolar teste',()=>agir('rolar')));
    if (b.tipo==='escolha') controles.push(linha(acao(b.positivo,()=>agir('sim')),botao(b.negativo,()=>agir('nao'))));
    if (b.tipo==='mensagem') controles.push(acao('Continuar',()=>agir('continuar')));
    return controles;
}
function retorno(x) {
    const r = x.retorno, t = r.teste, itens = [];
    if (t) itens.push(no('p',(t.sucesso?'Sucesso':'Falha')+' · d'+t.faces+' = '+t.dado+' · Total '+t.total+' / ND '+t.nd+' · '+t.pa+' PA'));
    if (r.premio) itens.push(no('p',r.premio));
    return itens;
}
function acompanhar(painel,d,x,enviar,voltar) {
    const b = localizar(x.grafo,x.atual);
    const agir = (acao,resposta) => enviar(acao,{id:x.id,revisao:x.revisao,resposta},novos=>
        mostrarExecucao(painel,novos,x.id,enviar,voltar));
    const info = pilha(no('h3',situacoes[x.situacao]),no('strong',tipos[b.tipo]+' · '+b.id),
        no('small',resumo(b,d)),...retorno(x));
    if (x.situacao==='aberta') info.append(...respostas({...b,faces:x.faces},r=>agir('responder',r)),
        botao('Pausar',()=>agir('pausar')));
    if (x.situacao==='pausada') {
        info.append(acao('Retomar',()=>agir('retomar')));
        if (!['teste','mensagem','escolha'].includes(b.tipo)) info.append(botao('Avançar um bloco',()=>agir('passo')));
    }
    if (['aberta','pausada'].includes(x.situacao)) {
        info.append(no('h4','Arbitragem'),textoVazio('Ignora a ação e o custo do bloco atual. Continua pela saída escolhida.'));
        for (const p of portas(b)) info.append(botao('Arbitrar · '+rotulo(b,p),()=>agir('arbitrar',p)));
        info.append(botao('Cancelar execução',()=>{ if (confirm('Encerrar sem desfazer os efeitos já confirmados?')) agir('cancelar'); }));
    }
    const caminho = no('ol',null,'fluxo-historico');
    for (const passo of x.passos) {
        const origem = localizar(x.grafo,passo.id);
        const li = no('li',passo.controle || (passo.id+' · '+tipos[passo.tipo]+
            (ramifica(origem)?' → '+rotulo(origem,passo.ramo):'')+(passo.manual?' · Arbitrado':'')+
            (passo.entregue===false?' · Já entregue':'')));
        if (passo.teste) li.append(...retorno({retorno:passo}));
        if (passo.antes!=null) li.append(no('small',' · '+passo.antes+' → '+passo.depois));
        for (const v of passo.alteracoes || []) li.append(no('p',v.nome+' · '+v.antes+' → '+v.depois));
        caminho.append(li);
    }
    info.append(no('h4','Caminho percorrido'),caminho);
    painel.replaceChildren(linha(botao('Voltar',voltar),no('h3',x.nome+' · v'+x.versao+' · '+(d.fichas[x.ficha] || 'Ficha fora da cena')),
        botao('Atualizar execução',()=>enviar('consultar',{},novos=>mostrarExecucao(painel,novos,x.id,enviar,voltar)))),
        grupo('fluxo-grade',diagrama(x.grafo,d,x),info));
}
function mostrarExecucao(painel,d,id,enviar,voltar) {
    const x = d.execucoes.find(e=>e.id===id);
    if (x) acompanhar(painel,d,x,enviar,voltar); else voltar();
}

export async function abrirFluxos(mesa,{conducao=false,execucao,origem}={}) {
    const cena = mesa.cenaId ?? null, alerta = no('p',null,'rpg9-aviso');
    alerta.setAttribute('role','status');
    const painel = pilha(textoVazio('Consultando a cena…'));
    mesa.abrirDialogo('Eventos',grupo('fluxos rpg9-pilha',alerta,painel));
    let dados, ocupado = false;
    const voltar = () => listar(dados);
    async function enviar(p_acao,p_dados={},proximo=listar) {
        if (ocupado || !painel.isConnected || !mesa.dialogo.open) return;
        ocupado = true;
        painel.setAttribute('aria-busy','true');
        painel.inert = true;
        alerta.textContent = '';
        try {
            if ((mesa.cenaId ?? null)!==cena) throw Error('A cena mudou. Reabra os eventos.');
            const d = await mesa.rpc('rpg9_fluxos',{p_cena:cena,p_acao,p_dados});
            if (!painel.isConnected || !mesa.dialogo.open || d.modelos && !mesa.estado.mestre || (mesa.cenaId??null)!==cena) return;
            if (p_acao!=='validar') dados = d;
            proximo(d);
            mesa.dialogo.scrollTop = 0;
        } catch (e) {
            alerta.textContent = e.message || 'Confira sua conexão e atualize antes de tentar novamente.';
            if (!dados) painel.replaceChildren(botao('Atualizar',()=>enviar('consultar')));
            mesa.dialogo.scrollTop = 0;
        } finally {
            painel.inert = false;
            painel.removeAttribute('aria-busy');
            ocupado = false;
        }
    }
    function listar(d) {
        alerta.textContent = '';
        const topo = linha(botao('Atualizar',()=>enviar('consultar')));
        painel.replaceChildren(topo);
        const mestre = mesa.estado.mestre && d.modelos;
        const ativos = d.execucoes.filter(x=>['pausada','aberta'].includes(x.situacao));
        const recentes = d.execucoes.filter(x=>!ativos.includes(x));
        function cartao(x) {
            const hora = mestre ? ' · '+new Date(x.criada).toLocaleString('pt-BR') : '';
            const titulo = mestre ? x.nome+' · '+(d.fichas[x.ficha]||'Fora da cena') : situacoes[x.situacao];
            const item = caixa(no('strong',titulo),...retorno(x));
            if (mestre) item.append(linha(no('small',situacoes[x.situacao]+hora),
                botao('Acompanhar',()=>acompanhar(painel,d,x,enviar,voltar))));
            else item.append(...respostas(x.pedido,resposta=>enviar('responder',{id:x.id,revisao:x.revisao,resposta})));
            return item;
        }
        painel.append(no('h3','Em cena'),...(ativos.length ? ativos.map(cartao) : [textoVazio('Nenhum evento pendente.')]));
        if (mestre) {
            if (conducao) topo.append(botao('Preparar ou editar',()=>{conducao=false;listar(d);}));
            const editor = m=>editar(painel,d,m,enviar,voltar);
            if(!conducao) topo.append(acao('Novo evento',()=>editor({id:uuid(),revisao:0,nome:'',grafo:{formato:1,
                blocos:[{...novoBloco('inicio','inicio'),sim:'fim'},novoBloco('fim','fim')]}})));
            painel.append(no('h3',conducao?'Acontecimentos desta cena':'Modelos desta cena'));
            for (const m of d.modelos) {
                const ref = {id:m.id,revisao:m.revisao};
                const item = caixa(no('strong',m.nome+' · v'+m.revisao+' · '+(m.ativo?'Ativo':'Inativo')),
                    linha(botao('Editar',()=>editor(m)),botao('Duplicar',()=>editor({...m,id:uuid(),revisao:0,nome:'Cópia de '+m.nome})),
                        botao(m.ativo?'Desativar':'Ativar',()=>enviar(m.ativo?'desativar':'ativar',ref))));
                if (conducao) {
                    item.lastChild.remove();
                    const blocos=m.grafo?.blocos ?? [];
                    const inicio=blocos.find(b=>b.tipo==='inicio');
                    const vinculo=origem && inicio?.fonte?.startsWith(origem+':');
                    const ver=no('details',null,'u07-detalhe');
                    ver.open=Boolean(vinculo);
                    ver.append(no('summary',vinculo?'Relacionado a esta interação':'Prévia reservada ao mestre'),
                        no('small','Os ramos são alternativas. Mensagens vão à ficha escolhida. Prêmios, reservas e mundo podem mudar de forma persistente.'));
                    const lista=no('ol');
                    for (const b of blocos) {
                        const caminho=portas(b).map(p=>rotulo(b,p)+' → '+(b[p] || 'sem ligação')).join(' / ');
                        lista.append(no('li',[b.id,tipos[b.tipo],resumo(b,d),caminho].filter(Boolean).join(' · ')));
                    }
                    ver.append(lista);
                    item.append(no('small',inicio ? 'Gatilho · '+resumo(inicio,d):'Sem gatilho definido'),ver);
                }
                if (m.erro) item.append(no('p','Início automático suspenso · '+m.erro));
                if (m.ativo && (!conducao || !m.grafo || m.grafo.blocos?.some(b=>b.tipo==='inicio' && b.fonte==='manual'))) {
                    const ficha = seletor([['','Selecione…'],...pares(d.fichas)]);
                    const pedidos = new Map();
                    const iniciar = passo=>{
                        if (!ficha.value) { alerta.textContent = 'Selecione uma ficha.'; return; }
                        const k = ficha.value+passo;
                        if (!pedidos.has(k)) pedidos.set(k,uuid());
                        const pedido = pedidos.get(k);
                        enviar('iniciar',{...ref,pedido,ficha:ficha.value,passo},novos=>mostrarExecucao(painel,novos,pedido,enviar,voltar));
                    };
                    const executar=linha(campo('Personagem',ficha),acao('Iniciar',()=>iniciar(false)),botao('Passo a passo',()=>iniciar(true)));
                    if (conducao && m.grafo) item.querySelector('details').append(executar);
                    else item.append(executar);
                }
                painel.append(item);
            }
        }
        if (recentes.length) {
            const historico = no('details');
            historico.append(no('summary','Execuções recentes'),pilha(...recentes.map(cartao)));
            painel.append(historico);
        }
    }
    await enviar('consultar',{},d=>execucao && mesa.estado.mestre ? mostrarExecucao(painel,d,execucao,enviar,voltar) : listar(d));
}
