import { botao, campo, entrada, grupo, marcar, no, seletor, textoVazio } from './rpg9-ui.js?v=8';

const tipos = {
    local: 'Situação da localidade', mapa: 'Exibir no mapa', rota: 'Liberar rota',
    ambiente: 'Permitir entrada no ambiente', saida: 'Liberar passagem', dialogo: 'Abrir diálogo',
    missao: 'Disponibilizar missão', descricao: 'Descrição da missão', evento: 'Ativar encontro',
    relacao: 'Reputação', mercador: 'Disponibilizar mercador', negociacao: 'Exigir aprovação da negociação',
    condicoes: 'Condições comerciais'
};
const fontes = { dialogo:'Diálogo', objeto:'Interação', missao:'Missão concluída' };
const tipo = chave => chave.split(':')[0];
const ordem = (a,b) => a[1].localeCompare(b[1], 'pt-BR');
const legivel = v => v === 'true' ? 'Sim' : v === 'false' ? 'Não' : v || '—';
const bloco = (...itens) => grupo('rpg9-bloco', ...itens);
const pilha = (...itens) => grupo('rpg9-pilha', ...itens);
const uuid = () => crypto.randomUUID();
function evento(d,k) {
    if (!k || k === 'manual') return 'Manual';
    return fontes[tipo(k)] + ' · ' + (d.fontes[k] ?? 'Fonte removida') +
        (tipo(k) === 'missao' ? '' : k.endsWith(':true') ? ' · Sucesso' : ' · Falha');
}
function detalhes(titulo,...itens) {
    const area = no('details');
    area.append(no('summary',titulo),pilha(...itens));
    return area;
}
function escolher(opcoes, valor) {
    const lista = [['','Selecione…'],...opcoes];
    if (valor && !opcoes.some(([k]) => k === valor)) lista.push([valor, 'Indisponível · substitua']);
    const s = seletor(lista, valor);
    s.required = true;
    return s;
}
async function gravar(mesa,acao,dados) {
    await mesa.rpc('rpg9_alterar_mundo',{p_acao:acao,p_dados:dados});
    await mesa.atualizar();
    setTimeout(() => abrirMundo(mesa),0);
}

// O seletor recebe somente referências do catálogo da campanha. A RPC revalida a lista.
function editorEfeitos(d, iniciais = []) {
    const linhas = new Map(), caixa = pilha();
    function adicionar(original = {}) {
        const categoria = escolher(Object.entries(tipos), original.alvo && tipo(original.alvo));
        const controles = pilha();
        const linha = bloco(campo('Consequência',categoria),controles,
            botao('Remover consequência',() => { linhas.delete(linha); linha.remove(); }));
        let alvo,valor;
        function atualizarValor() {
            const k = categoria.value;
            const atual = d.alvos[alvo.value]?.valor;
            const v = original.alvo === alvo.value ? original.valor : null;
            if (k === 'relacao') valor = entrada('number',v,{step:1,required:true});
            else if (['local','descricao','condicoes'].includes(k))
                valor = entrada('textarea',v,{maxLength:k === 'condicoes' ? 1000 : 2000});
            else valor = escolher([['true','Sim'],['false','Não']],v);
            controles.replaceChildren(campo('Alvo',alvo),campo('Novo valor',valor,'Atual · '+legivel(atual)));
        }
        function atualizarAlvos() {
            const opcoes = Object.entries(d.alvos).filter(([k]) => tipo(k) === categoria.value)
                .map(([k,x]) => [k,x.nome]).sort(ordem);
            alvo = escolher(opcoes, original.alvo && tipo(original.alvo) === categoria.value ? original.alvo : '');
            alvo.onchange = atualizarValor;
            atualizarValor();
            if (!opcoes.length && categoria.value) controles.prepend(textoVazio('Cadastre um alvo deste tipo na campanha.'));
        }
        categoria.onchange = atualizarAlvos;
        atualizarAlvos();
        linhas.set(linha,() => ({alvo:alvo.value,valor:valor.value,esperado:d.alvos[alvo.value]?.valor}));
        caixa.append(linha);
    }
    iniciais.forEach(adicionar);
    return { painel:pilha(caixa,botao('Adicionar consequência',() => adicionar())),
        ler:() => Array.from(linhas.values(), ler => ler()) };
}

function editar(mesa,d,dec) {
    const nome = entrada('text',dec?.nome,{required:true,maxLength:120});
    const ativa = marcar('Ativar respostas automáticas','sim',dec?.ativa ?? true);
    const requisitos = d.decisoes.filter(x => x.id !== dec?.id).flatMap(x =>
        x.opcoes.map(o => ({anterior:x.id,exige:o.nome,titulo:x.nome+' → '+o.nome})));
    const requisito = seletor([['','Sem requisito'],...requisitos.map((x,i) => [String(i),x.titulo])],
        dec?.anterior ? String(requisitos.findIndex(x => x.anterior === dec.anterior && x.exige === dec.exige)) : '');
    const opcoes = new Map(), caixa = pilha();
    const eventos = Object.keys(d.fontes).map(k => [k,evento(d,k)]).sort(ordem);
    function adicionar(o = {}) {
        const titulo = entrada('text',o.nome,{required:true,maxLength:100});
        const fonte = seletor([['','Somente manual'],...eventos],o.fonte || '');
        if (o.fonte && !d.fontes[o.fonte]) {
            fonte.add(new Option('Fonte removida · substitua',o.fonte));
            fonte.value = o.fonte;
        }
        const aviso = entrada('textarea',o.aviso,{maxLength:1000});
        const efeitos = editorEfeitos(d,o.efeitos);
        const linha = bloco(campo('Nome do desfecho',titulo),campo('Quando o motor confirmar',fonte),
            campo('Relato para toda a campanha',aviso,'Deixe vazio para não publicar no painel Mundo.'),
            efeitos.painel,botao('Remover desfecho',() => { opcoes.delete(linha); linha.remove(); }));
        caixa.append(linha);
        opcoes.set(linha,() => ({nome:titulo.value.trim(),fonte:fonte.value,aviso:aviso.value.trim(),
            efeitos:efeitos.ler().map(({alvo,valor}) => ({alvo,valor}))}));
    }
    (dec?.opcoes ?? [{}]).forEach(adicionar);
    const id = dec?.id ?? uuid();
    mesa.abrirFormulario(dec ? 'Editar decisão' : 'Nova decisão',[
        campo('Acontecimento',nome),campo('Decisão anterior necessária',requisito),ativa,
        no('small','Apenas um desfecho será registrado. Cada efeito usa o valor final. Para preços, configure as regras de reputação do mercador. Saídas secretas ainda exigem descoberta.'),
        caixa,botao('Adicionar desfecho',() => adicionar())
    ],'Salvar decisão',() => {
        const req = requisitos[requisito.value];
        return gravar(mesa,'salvar',{id,nome:nome.value.trim(),ativa:ativa.querySelector('input').checked,
            revisao:dec?.revisao ?? 0,anterior:req?.anterior ?? null,exige:req?.exige ?? null,
            opcoes:Array.from(opcoes.values(),ler => ler())});
    });
}

function intervir(mesa,d,dec,op) {
    const pedido = uuid();
    const motivo = entrada('text','',{required:!dec || !!dec.resultado,maxLength:500});
    const editor = !dec && editorEfeitos(d,[{}]);
    const campos = dec ? [no('h3',op.nome),...op.efeitos.map(e => {
        const x = d.alvos[e.alvo];
        return no('p',tipos[tipo(e.alvo)]+' · '+(x?.nome ?? 'Indisponível')+' · '+legivel(x?.valor)+' → '+legivel(e.valor));
    }),no('p',op.aviso ? 'Relato público · '+op.aviso : 'Sem relato público.'),
    ...(dec.resultado ? [no('small','Substitui o resultado atual. Efeitos ausentes neste desfecho e ações já consumadas permanecem.')] : [])] : [editor.painel];
    mesa.abrirFormulario(dec?.nome ?? 'Intervenção manual',[...campos,campo('Justificativa',motivo)],
        'Confirmar alterações',() => dec
            ? gravar(mesa,'aplicar',{pedido,id:dec.id,revisao:dec.revisao,resultado:op.nome,motivo:motivo.value.trim()})
            : gravar(mesa,'ajuste',{pedido,motivo:motivo.value.trim(),efeitos:editor.ler()}));
}

function administrar(mesa,d,painel) {
    painel.append(grupo('rpg9-acoes',botao('Nova decisão',() => editar(mesa,d),'rpg9-primario'),
        botao('Intervenção manual',() => intervir(mesa,d))));
    const filtro = entrada('search','',{placeholder:'Filtrar por nome ou tipo'});
    const lista = pilha();
    filtro.oninput = () => {
        const linhas = Object.entries(d.alvos).map(([k,x]) => [k,tipos[tipo(k)]+' · '+x.nome,x.valor])
            .filter(([,n]) => n.toLowerCase().includes(filtro.value.toLowerCase())).sort(ordem);
        lista.replaceChildren(...linhas.map(([,n,v]) => grupo('rpg9-linha',no('strong',n),no('span',legivel(v)))));
    };
    filtro.oninput();
    painel.append(detalhes('Estado atual do mundo',campo('Buscar',filtro),lista),no('h3','Decisões'));
    if (!d.decisoes.length) painel.append(textoVazio('Nenhuma decisão preparada.'));
    for (const dec of d.decisoes) {
        const pai = d.decisoes.find(x => x.id === dec.anterior);
        const ok = !pai || pai.resultado === dec.exige;
        const card = bloco(no('strong',dec.nome),no('span',dec.resultado ?? (!ok ? 'Aguardando requisito' : dec.ativa ? 'Disponível' : 'Somente manual'),'rpg9-resultado'));
        if (pai) card.append(no('small','Requer '+pai.nome+' → '+dec.exige));
        for (const op of dec.opcoes) {
            const itens = [no('small',evento(d,op.fonte)),...op.efeitos.map(e =>
                no('p',tipos[tipo(e.alvo)]+' · '+(d.alvos[e.alvo]?.nome ?? 'Alvo indisponível')+' → '+legivel(e.valor)))];
            if (op.aviso) itens.push(no('p','Relato público · '+op.aviso));
            if (ok) itens.push(botao(dec.resultado ? 'Corrigir resultado' : 'Aplicar desfecho',() => intervir(mesa,d,dec,op)));
            card.append(detalhes(op.nome,...itens));
        }
        if (!dec.resultado) card.append(botao('Editar decisão',() => editar(mesa,d,dec)));
        painel.append(card);
    }
    painel.append(no('h3','Histórico'));
    if (!d.historico.length) painel.append(textoVazio('Nenhuma alteração registrada.'));
    for (const h of d.historico) {
        painel.append(detalhes(h.nome+' · '+[h.anterior,h.resultado].filter(Boolean).join(' → '),
            no('small',new Date(h.em).toLocaleString('pt-BR')+' · '+(h.responsavel ?? 'Participante')),
            no('p',evento(h.fonte_nome ? {fontes:{[h.origem]:h.fonte_nome}} : d,h.origem)),...(h.motivo ? [no('p',h.motivo)] : []),
            ...h.efeitos.map(e => no('p',tipos[tipo(e.alvo)]+' · '+e.nome+' · '+legivel(e.antes)+' → '+legivel(e.depois)))));
    }
}

export async function abrirMundo(mesa) {
    const painel = pilha(no('p','Consultando a campanha…'));
    painel.style.overflowWrap = 'anywhere';
    mesa.abrirDialogo('Mundo',painel);
    const atualizar = botao('Atualizar',() => abrirMundo(mesa));
    try {
        const dados = await mesa.rpc('rpg9_mundo');
        if (!painel.isConnected || !mesa.dialogo.open) return;
        painel.replaceChildren(grupo('rpg9-acoes',atualizar));
        if (mesa.estado.mestre && dados.decisoes) administrar(mesa,dados,painel);
        else painel.append(no('h3','Acontecimentos conhecidos'),...(dados.avisos?.length
            ? dados.avisos.map(x => bloco(no('p',x,'rpg9-texto'))) : [textoVazio('Nenhum relato publicado.')]));
    } catch (e) {
        painel.replaceChildren(no('p',e.message || 'Mundo indisponível.'),atualizar);
    }
}
