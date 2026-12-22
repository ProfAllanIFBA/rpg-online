import { botao, campo, entrada, grupo, marcar, no, numero, seletor, sinal } from './rpg9-ui.js?v=8';
import { editorEtiquetas } from './rpg9-afinidades.js?v=1';
import { editorIndependentes, resumoIndependentes } from './rpg9-consequencias.js?v=12';

const escopos = [['cena', 'Cena'], ['objeto', 'Objeto'], ['regiao', 'Região do mapa']];
const marcado = label => label.querySelector('input').checked;
const etiqueta = valor => entrada('text', valor, { maxLength: 60 });
const normalizar = c => c.value.trim().toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/\s+/g, '-');
const perc = valor => valor / 100 + '%';
const posicao = f => f.regiao ? 'Região · ' + f.regiao.map(perc).join(' / ') : f.nome ?? 'Cena';
const tituloFonte = f => posicao(f) + ' · ' + f.etiqueta + (f.publico === false ? ' · reservada' : '');

async function operar(mesa, dados, cena = mesa.cenaId) {
    if (mesa.trocaPendente || cena !== mesa.cenaId) throw Error('Reabra a cena atual.');
    const resultado = await mesa.rpc('rpg9_elementos', dados);
    if (!['listar', 'previa'].includes(dados.op)) await mesa.atualizar();
    if (cena !== mesa.cenaId) throw Error('A cena mudou.');
    return resultado;
}

function resumo(r, estado) {
    const origem = [r.etiquetas.join(' + '), r.condicao && 'condição ' + r.condicao,
        r.propriedade && (r.escopo || 'ambiente') + ' · ' + r.propriedade].filter(Boolean).join(' + ');
    const destino = r.dano ? ['Dano ' + sinal(r.dano)] : r.transformar ? ['Transformar em ' + r.transformar]
        : resumoIndependentes({ independentes: [r.efeito] }, estado);
    return [origem + ' → ' + destino[0], ...destino.slice(1), r.emitir && 'Emite ' + r.emitir,
        r.grupo && 'Grupo exclusivo · ' + r.grupo].filter(Boolean).map(t => no('small', t));
}

function editarRegra(mesa, r = {}) {
    const cena = mesa.cenaId;
    const nome = entrada('text', r.nome, { required: true, maxLength: 80 });
    const ativa = marcar('Regra ativa', '', r.ativa ?? true);
    const publica = marcar('Anunciar a reação no chat se as fontes forem públicas', '', r.publica ?? false);
    const prioridade = entrada('number', r.prioridade ?? 50, { min: 0, max: 999, required: true });
    const tags = editorEtiquetas('Etiquetas da ação ou da cadeia', r.etiquetas);
    const condicao = etiqueta(r.condicao), propriedade = etiqueta(r.propriedade);
    const escopo = seletor([['', 'Qualquer origem'], ...escopos], r.escopo);
    const emitir = etiqueta(r.emitir), conflito = etiqueta(r.grupo);
    const tipo = seletor([['dano', 'Ajustar dano'], ['efeito', 'Efeito, remoção ou resistência'],
        ['transformar', 'Transformar propriedade']], r.efeito ? 'efeito' : r.transformar ? 'transformar' : 'dano');
    const dano = entrada('number', r.dano, { min: -9999, max: 9999, placeholder: 'Ex. 2 ou -1' });
    const transformar = etiqueta(r.transformar);
    const efeito = editorIndependentes([r.efeito ?? {}], mesa.estado, true);
    const desfecho = grupo('rpg9-pilha');
    function selecionar() {
        const ambiental = tipo.value === 'transformar';
        condicao.disabled = ambiental;
        propriedade.required = ambiental;
        desfecho.replaceChildren(ambiental ? campo('Nova propriedade', transformar, 'A transformação vale uma vez por fonte, mesmo com vários alvos.')
            : tipo.value === 'dano' ? campo('Ajuste do dano', dano, 'Negativo reduz. Positivo amplifica. Imunidade prevalece.') : efeito.painel);
    }
    tipo.onchange = selecionar;
    selecionar();
    const id = r.id ?? crypto.randomUUID();
    mesa.abrirFormulario(r.id ? 'Editar interação' : 'Nova interação', [
        grupo('rpg9-grade', campo('Nome da regra', nome), campo('Prioridade', prioridade, 'Maior primeiro, de 0 a 999.')),
        ativa, publica, no('strong', 'Quando todas as exigências coincidirem'), tags.painel,
        grupo('rpg9-grade', campo('Condição exigida', condicao, 'Tipo da condição ativa, como oleo.'),
            campo('Propriedade exigida', propriedade, 'Ex. inflamavel'), campo('Origem da propriedade', escopo)),
        campo('Consequência', tipo), desfecho,
        campo('Emitir etiqueta na cadeia', emitir, 'Opcional. Somente no mesmo alvo, após um resultado imediato. Até 8 passos.'),
        campo('Grupo de conflito', conflito, 'Opcional. Só a primeira regra do grupo entra. Ajustes de dano já são exclusivos.')
    ], 'Salvar regra', () => {
        const regra = { nome: nome.value.trim(), prioridade: numero(prioridade), ativa: marcado(ativa), publica: marcado(publica), etiquetas: tags.ler() };
        if (!regra.etiquetas.length) throw Error('Informe ao menos uma etiqueta.');
        if (tipo.value === 'efeito') regra.efeito = efeito.ler(false)[0];
        else if (tipo.value === 'dano') regra.dano = numero(dano);
        else regra.transformar = normalizar(transformar);
        if (!condicao.disabled && normalizar(condicao)) regra.condicao = normalizar(condicao);
        if (normalizar(propriedade)) {
            regra.propriedade = normalizar(propriedade);
            if (escopo.value) regra.escopo = escopo.value;
        }
        if (normalizar(emitir)) regra.emitir = normalizar(emitir);
        if (normalizar(conflito)) regra.grupo = normalizar(conflito);
        return operar(mesa, { op: 'regra', id, revisao: r.revisao, regra }, cena);
    });
}

function retangulo(valores, texto = '') {
    const [x, y, fimX, fimY] = valores;
    const area = no('span', texto, 'rpg9-regiao-elemental');
    Object.assign(area.style, { left: perc(x), top: perc(y), width: perc(fimX - x), height: perc(fimY - y) });
    return area;
}

function editarFonte(mesa, f = {}) {
    const cena = mesa.cenaId;
    const id = f.id ?? crypto.randomUUID();
    const objetos = mesa.cena.estado?.objetos ?? [];
    const onde = seletor(escopos.filter(([k]) => k === 'objeto' ? objetos.length : k !== 'regiao' || mesa.estado.tatica),
        f.objeto ? 'objeto' : f.regiao ? 'regiao' : 'cena');
    const objeto = seletor(objetos.map(o => [o.id, o.nome]), f.objeto);
    const prop = etiqueta(f.etiqueta);
    prop.required = true;
    const publico = marcar('Revelar a propriedade na cena', '', f.publico ?? false);
    const local = grupo('rpg9-pilha');
    const coords = (f.regiao ?? [2500,2500,7500,7500]).map(n => entrada('number', n / 100, { min: 0, max: 100, step: .01, required: true }));
    const ler = () => coords.map(c => Math.round(numero(c) * 100));
    const mapa = grupo('rpg9-mapa-alvos rpg9-editor-regiao');
    mapa.style.aspectRatio = String(mesa.cena.proporcao || 16 / 9);
    const imagem = mesa.cena.imagem;
    if (!imagem.hidden && imagem.currentSrc) {
        const fundo = no('img');
        fundo.src = imagem.currentSrc;
        fundo.alt = '';
        mapa.append(fundo);
    }
    let inicio;
    const ajuda = no('small', 'Toque nos dois cantos opostos ou informe as porcentagens a partir do canto superior esquerdo.');
    function desenhar() {
        mapa.querySelector('span')?.remove();
        mapa.append(retangulo(ler()));
    }
    coords.forEach(c => c.oninput = desenhar);
    mapa.onclick = e => {
        const caixa = mapa.getBoundingClientRect();
        const x = Math.round(10000 * (e.clientX - caixa.left) / caixa.width);
        const y = Math.round(10000 * (e.clientY - caixa.top) / caixa.height);
        if (!inicio) {
            inicio = [x,y];
            ajuda.textContent = 'Início em ' + perc(x) + ', ' + perc(y) + '. Toque no canto oposto.';
            return;
        }
        [Math.min(x,inicio[0]), Math.min(y,inicio[1]), Math.max(x,inicio[0]), Math.max(y,inicio[1])]
            .forEach((n, i) => coords[i].value = n / 100);
        inicio = null;
        ajuda.textContent = 'Confira a região ou marque outro par de cantos.';
        desenhar();
    };
    const limites = grupo('rpg9-grade', ...['Esquerda (%)','Topo (%)','Direita (%)','Base (%)'].map((t,i) => campo(t,coords[i])));
    function atualizar() {
        local.replaceChildren();
        if (onde.value === 'objeto') local.append(campo('Objeto da cena', objeto, 'Usa a posição e o raio de interação. Sem raio, exige coincidência ou indicação narrativa.'));
        if (onde.value === 'regiao') { local.append(ajuda, mapa, limites); desenhar(); }
    }
    onde.onchange = atualizar;
    atualizar();
    mesa.abrirFormulario('Propriedade ambiental', [campo('Local', onde), local,
        campo('Etiqueta da propriedade', prop, 'Ex. agua, oleo ou inflamavel. Cadastre uma de cada vez.'), publico,
        no('small', 'Um objeto oculto continua reservado mesmo com a propriedade revelada.')
    ], 'Salvar propriedade', () => {
        if (!onde.value) throw Error('Escolha o local da propriedade.');
        return operar(mesa, { op: 'fonte', id, revisao: f.revisao, etiqueta: normalizar(prop), publico: marcado(publico),
            ...(onde.value === 'objeto' && { objeto: objeto.value }),
            ...(onde.value === 'regiao' && { regiao: ler() }) }, cena);
    });
}

async function configurar(mesa) {
    const cena = mesa.cenaId;
    const { ativa, regras, fontes } = await operar(mesa, { op: 'listar' });
    const alterar = dados => b => mesa.executar(b, async () => {
        await operar(mesa, dados, cena);
        await configurar(mesa);
    });
    const painel = grupo('rpg9-pilha',
        grupo('rpg9-linha', no('strong', ativa ? 'Automação ativa na campanha' : 'Automação desligada na campanha'),
            botao(ativa ? 'Desativar automação' : 'Ativar automação', alterar({ op: 'automacao', ativa: !ativa }))),
        no('small', 'Use as etiquetas do dano, do efeito principal ou da resistência na carta ou habilidade. Confira as reações em Resultados das cartas → Resolver.'),
        grupo('rpg9-acoes', botao('Nova interação', () => editarRegra(mesa)), botao('Nova propriedade', () => editarFonte(mesa))),
        no('h3', 'Ambiente desta cena'));
    if (!fontes.length) painel.append(no('small', 'Nenhuma propriedade cadastrada.'));
    for (const f of fontes) painel.append(grupo('rpg9-bloco', no('strong', tituloFonte(f)),
        grupo('rpg9-acoes', botao('Editar propriedade', () => editarFonte(mesa, f)),
            botao('Retirar propriedade', alterar({ op: 'retirar', id: f.id, revisao: f.revisao })))));
    painel.append(no('h3', 'Regras da campanha'));
    if (!regras.length) painel.append(no('small', 'Exemplo de regra · eletricidade + condição molhado → ajustar dano.'));
    for (const { id, revisao, ...r } of regras) {
        painel.append(grupo('rpg9-bloco',
            no('strong', r.prioridade + ' · ' + r.nome + (r.ativa ? '' : ' · desativada')),
            ...resumo(r, mesa.estado), grupo('rpg9-acoes',
                botao('Editar regra', () => editarRegra(mesa, { ...r, id, revisao })),
                botao(r.ativa ? 'Desativar regra' : 'Ativar regra', alterar({ op: 'regra', id, revisao, regra: { ...r, ativa: !r.ativa } })))));
    }
    mesa.abrirDialogo('Interações elementais', painel);
}

export function montarElementos(cena) {
    const { mesa } = cena;
    const abrir = botao('Interações elementais', b => mesa.executar(b, () => configurar(mesa)));
    const painel = no('details', null, 'rpg9-categoria');
    const areas = grupo('rpg9-regioes-elementais');
    cena.quadro.append(areas);
    cena.controlesMestre.append(abrir);
    cena.palco.before(painel);
    return () => {
        const e = mesa.estado;
        abrir.hidden = !e.mestre || e.pode_agir_cena === false;
        const fontes = e.ambiente_elemental ?? [];
        painel.hidden = !fontes.length;
        painel.replaceChildren(no('summary', 'Propriedades da cena · ' + fontes.length));
        areas.replaceChildren();
        for (const f of fontes) {
            painel.append(no('p', tituloFonte(f)));
            if (f.regiao && e.tatica) areas.append(retangulo(f.regiao, f.etiqueta));
        }
    };
}

// A prévia não resolve nem cobra. Qualquer edição invalida a revisão local.
// No servidor, a mesma fila é recalculada dentro da transação da ação.
export function revisaoElemental(mesa, a, pedido) {
    const cena = mesa.cenaId;
    const c = a.consequencia;
    if (!mesa.estado.elementos_ativos || !(c.etiquetas_dano || c.etiquetas || c.resistencia?.etiquetas)) return null;
    const manual = marcar('Resolver sem interações elementais', '', false);
    const objetos = mesa.cena.estado?.objetos ?? [];
    const objeto = seletor([['', 'Somente ambiente e posição'], ...objetos.map(o => [o.id, o.nome])]);
    const narrativo = !a.dados.proposta_tatica && objetos.length;
    const ignorar = new Set();
    const ler = () => ({ ...pedido(), ignorar: [...ignorar].sort(), ...(narrativo && objeto.value && { objeto_elemental: objeto.value }) });
    let ultima, revisao;
    const lista = grupo('rpg9-pilha');
    lista.setAttribute('aria-live', 'polite');
    const rever = botao('Revisar interações', b => mesa.executar(b, async () => {
        const dados = ler();
        const p = await operar(mesa, { ...dados, op: 'previa' }, cena);
        ultima = JSON.stringify(dados);
        revisao = p.revisao;
        lista.replaceChildren(no('strong', p.itens.length ? 'Prévia das reações · d' + p.faces : 'Nenhuma reação selecionada.'));
        for (const t of p.itens) {
            const linha = grupo('rpg9-bloco', no('strong', t.nome));
            if (t.dano != null) linha.append(no('small', t.imune ? 'Imune · dano zero' :
                'Base ' + t.base + ' · redução ' + t.reducao + ' · amplificação ' + t.amplificacao +
                ' · interação ' + sinal(t.ajuste) + ' → ' + t.dano + ' antes da proteção'));
            for (const passo of t.passos) {
                const r = passo.regra;
                const usar = marcar(r.prioridade + ' · ' + r.nome, passo.chave, true);
                usar.onchange = () => {
                    if (marcado(usar)) ignorar.delete(passo.chave);
                    else ignorar.add(passo.chave);
                    rever.textContent = 'Recalcular interações';
                };
                linha.append(usar, ...resumo(r, mesa.estado));
                if (!passo.publico) linha.append(no('small', 'Reação reservada ao mestre.'));
                if (passo.origem) linha.append(no('small', 'Objeto · ' + passo.origem));
                if (passo.bloqueio) linha.append(no('strong', passo.bloqueio));
            }
            if (t.limite) linha.append(no('strong', 'Limite de oito passos atingido.'));
            lista.append(linha);
        }
        if (ignorar.size) lista.append(botao('Restaurar todas as reações', () => { ignorar.clear(); rever.click(); }));
        rever.textContent = 'Recalcular interações';
    }));
    const painel = grupo('rpg9-bloco', no('strong', 'Interações elementais'),
        ...(narrativo ? [campo('Objeto atingido na narrativa', objeto)] : []),
        no('small', 'Desmarque as reações que deseja dispensar e recalcule antes de aplicar.'), lista, rever, manual);
    manual.onchange = () => { lista.hidden = rever.hidden = marcado(manual); };
    return { painel, confirmar() {
        if (cena !== mesa.cenaId) throw Error('Reabra a cena da ação.');
        if (marcado(manual)) return { ...pedido(), manual_elemental: true };
        const dados = ler();
        if (ultima !== JSON.stringify(dados)) throw Error('Revise as interações após selecionar os alvos ou alterar a lista.');
        return { ...dados, revisao_elemental: revisao };
    } };
}
