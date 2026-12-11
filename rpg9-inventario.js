import { atributos, botao, campo, entrada, grupo, no, numero, seletor } from './rpg9-ui.js?v=8';

const anatomiaHumana = {
    maos: { nome: 'Mãos', partes: 2, capacidade: 2 },
    aneis: { nome: 'Anéis', partes: 10, capacidade: 10 },
    pescoco: { nome: 'Pescoço', partes: 1, capacidade: 1 },
    pes: { nome: 'Pés', partes: 2, capacidade: 1 },
    pulsos: { nome: 'Pulsos', partes: 2, capacidade: 1 },
    cabeca: { nome: 'Cabeça', partes: 1, capacidade: 1 },
    face: { nome: 'Face', partes: 1, capacidade: 1 }
};

export const tiposModelo = [['jogador', 'Personagem'], ['npc', 'NPC'], ['criatura', 'Criatura']];

export function editorAnatomia(anatomia = {}) {
    const avancado = no('details', null, 'rpg9-categoria');
    const secao = no('details', null, 'rpg9-categoria');
    const tabela = no('table', null, 'rpg9-tabela');
    const cabecalho = no('tr');
    for (const titulo of ['Espaço', 'Partes presentes', 'Capacidade']) {
        const celula = no('th', titulo);
        celula.scope = 'col';
        cabecalho.append(celula);
    }
    const corpo = no('tbody');
    const controles = Object.entries(anatomiaHumana).map(([id, humano]) => {
        const parte = anatomia[id] ?? humano;
        const partes = entrada('number', parte.partes, { min: 0, max: 99, required: true });
        const capacidade = entrada('number', parte.capacidade, { min: 0, max: 99, required: true });
        partes.setAttribute('aria-label', humano.nome + ' · partes presentes');
        capacidade.setAttribute('aria-label', humano.nome + ' · capacidade');
        const atualizar = () => {
            capacidade.disabled = numero(partes) === 0;
            if (capacidade.disabled) capacidade.value = 0;
        };
        partes.addEventListener('input', atualizar);
        atualizar();
        const linha = no('tr');
        const nome = no('th', id === 'aneis' ? 'Dedos para anéis' : humano.nome);
        nome.scope = 'row';
        const celulaPartes = no('td');
        const celulaCapacidade = no('td');
        celulaPartes.append(partes);
        celulaCapacidade.append(capacidade);
        linha.append(nome, celulaPartes, celulaCapacidade);
        corpo.append(linha);
        return { id, partes, capacidade };
    });
    const thead = no('thead');
    thead.append(cabecalho);
    tabela.append(thead, corpo);
    secao.append(no('summary', 'Anatomia'), no('small', 'Use zero para uma parte ausente. Pés e pulsos têm um espaço por conjunto no padrão humano.'), tabela);
    avancado.append(no('summary', 'Avançado'), secao);
    return { painel: avancado, ler() {
        return Object.fromEntries(controles.flatMap(({ id, partes, capacidade }) => {
            const valores = { partes: numero(partes), capacidade: numero(capacidade) };
            const humano = anatomiaHumana[id];
            return valores.partes === humano.partes && valores.capacidade === humano.capacidade ? [] : [[id, valores]];
        }));
    } };
}

export function editorLocalEquipamento(uso, empunhar, legado) {
    const local = seletor([['', 'Sem espaço corporal'], ...Object.entries(anatomiaHumana).map(([id, p]) => [id, p.nome])],
        uso.local_equipamento?.espaco ?? '');
    const ocupa = entrada('number', uso.local_equipamento?.ocupa ?? 1, { min: 1, max: 99, required: true });
    const atualizar = () => {
        ocupa.disabled = !local.value;
        if (local.value) empunhar.checked = true;
    };
    local.addEventListener('change', atualizar);
    empunhar.addEventListener('change', () => {
        if (!empunhar.checked) local.value = '';
        atualizar();
    });
    atualizar();

    const requisitos = no('details', null, 'rpg9-categoria');
    const minimos = atributos.map(([sigla, nome]) => [sigla, campo(sigla + ' · ' + nome,
        entrada('number', uso.atributos_minimos?.[sigla], { min: -9999, max: 9999 }))]);
    requisitos.append(no('summary', 'Requisitos de atributo Base'),
        grupo('rpg9-grade', ...minimos.map(([, item]) => item)));
    const painel = grupo('rpg9-pilha', grupo('rpg9-grade', campo('Local de uso', local),
        campo('Espaços ocupados', ocupa)), requisitos);
    return { painel, ler(previa) {
        if (!previa && empunhar.checked && !local.value && !legado) {
            throw new Error('Escolha o local de uso deste equipamento.');
        }
        const atributos_minimos = Object.fromEntries(minimos.flatMap(([sigla, item]) => {
            const valor = numero(item.querySelector('input'));
            return valor == null ? [] : [[sigla, valor]];
        }));
        return {
            ...(local.value && { local_equipamento: { espaco: local.value, ocupa: numero(ocupa) } }),
            ...(Object.keys(atributos_minimos).length && { atributos_minimos })
        };
    } };
}

export function requisitosDoItem(uso) {
    const local = uso?.local_equipamento;
    const espaco = local?.espaco;
    const lugares = local && (espaco === 'maos' && local.ocupa === 1 ? 'Uma mão'
        : espaco === 'maos' && local.ocupa === 2 ? 'Duas mãos'
        : anatomiaHumana[espaco]?.nome + ' · ' + local.ocupa + (local.ocupa === 1 ? ' espaço' : ' espaços'));
    return [lugares, ...Object.entries(uso?.atributos_minimos ?? {}).map(([sigla, valor]) => sigla + ' Base ≥ ' + valor)].filter(Boolean);
}

export function ocupacaoDoEquipamento(ficha, cartas) {
    const ocupacao = {};
    for (const carta of cartas) {
        const local = carta.uso?.local_equipamento;
        const exemplar = ficha.estoque?.[carta.id];
        if (!local || !exemplar?.empunhada || exemplar.quantidade <= 0) continue;
        ocupacao[local.espaco] = (ocupacao[local.espaco] ?? 0) + local.ocupa;
    }
    return Object.entries(anatomiaHumana).map(([id, humano]) =>
        humano.nome + ' ' + (ocupacao[id] ?? 0) + '/' + (ficha.anatomia?.[id]?.capacidade ?? humano.capacidade)).join(' · ');
}

function escolherCarta(cartas, id = '') {
    return seletor([['', 'Selecione uma carta'], ...cartas.map(c => [c.id, c.nome + ' · ' + (c.codigo || c.tipo)])], id);
}

function destinatarios(mesa, origem) {
    return mesa.estado.fichas.filter(f => f.id !== origem && (f.tipo === 'npc' || (f.tipo === 'jogador' && f.formacao_confirmada)));
}

export function painelRecompensas(mesa, ficha) {
    const npc = ficha.tipo === 'npc';
    const modelo = ficha.tipo === 'modelo' && ficha.modelo_tipo !== 'jogador';
    if (!npc && !modelo && !ficha.formacao_confirmada) return null;
    if (!npc && !modelo && ficha.tipo !== 'jogador') return null;
    const cartas = mesa.estado.cartas.filter(c => !c.basica && !c.estrutural);
    const espolios = ficha.espolios;
    const painel = grupo('rpg9-bloco', no('h4', npc || modelo ? 'Espólios e recompensas' : 'Recompensas'));
    if (npc || modelo) {
        if (espolios?.itens?.length) {
            const nomes = new Map(cartas.map(c => [c.id, c.nome]));
            const lista = no('ul');
            for (const item of espolios.itens) {
                lista.append(no('li', item.quantidade + ' × ' + (nomes.get(item.carta_id) ?? 'Carta indisponível')));
            }
            painel.append(lista, no('small', espolios.entregue_em ? 'Espólios entregues' :
                espolios.liberado_em ? 'Espólios liberados' : 'Disponíveis após derrota ou entrega manual'));
        }
        if (!espolios?.liberado_em) painel.append(botao('Configurar espólios', () => configurarEspolios(mesa, ficha, cartas)));
        const fichas = destinatarios(mesa, ficha.id);
        if (npc && espolios?.itens?.length && !espolios.entregue_em && fichas.length) {
            painel.append(botao('Entregar espólios', () => {
                const destino = seletor(fichas.map(f => [f.id, f.nome]));
                mesa.abrirFormulario('Entregar espólios · ' + ficha.nome, [campo('Quem recebe no inventário', destino)],
                    'Entregar', () => mesa.operar('entregar_espolios', {
                        ficha_id: ficha.id, destino: destino.value, revisao: fichas.find(f => f.id === destino.value).revisao
                    }));
            }));
        }
    }
    if (!modelo && cartas.length) painel.append(botao('Entregar carta de recompensa', () => {
        const carta = escolherCarta(cartas);
        carta.required = true;
        const quantidade = entrada('number', 1, { min: 1, max: 9999, required: true });
        mesa.abrirFormulario('Entregar recompensa · ' + ficha.nome, [campo('Carta de recompensa', carta), campo('Quantidade', quantidade)],
            'Entregar', () => mesa.operar('entregar_recompensa', {
                destino: ficha.id, revisao: ficha.revisao, itens: [{ carta_id: carta.value, quantidade: numero(quantidade) }]
            }));
    }));
    return painel;
}

export function editorRecompensas(cartas, itens = []) {
    const lista = grupo('rpg9-pilha');
    const linhas = new Map();
    const adicionar = botao('Adicionar carta', () => novaLinha());
    function novaLinha(item = {}) {
        const carta = escolherCarta(cartas, item.carta_id);
        carta.required = true;
        if (item.carta_id && !carta.value) carta.options[0].textContent = 'Carta indisponível · substitua ou retire';
        const quantidade = entrada('number', item.quantidade ?? 1, { min: 1, max: 9999, required: true });
        const linha = grupo('rpg9-grade', campo('Carta', carta), campo('Quantidade', quantidade),
            botao('Retirar', () => {
                linhas.delete(linha);
                linha.remove();
                adicionar.disabled = !cartas.length;
            }));
        linhas.set(linha, { carta, quantidade });
        lista.append(linha);
        adicionar.disabled = linhas.size >= 20;
    }
    for (const item of itens) novaLinha(item);
    adicionar.disabled = linhas.size >= 20 || !cartas.length;
    return {
        campos: [lista, adicionar],
        ler: () => [...linhas.values()].map(({ carta, quantidade }) => ({ carta_id: carta.value, quantidade: numero(quantidade) }))
    };
}

function configurarEspolios(mesa, ficha, cartas) {
    const editor = editorRecompensas(cartas, ficha.espolios?.itens);
    mesa.abrirFormulario('Configurar espólios · ' + ficha.nome, editor.campos,
        'Salvar espólios', () => mesa.operar('salvar_espolios', {
            ficha_id: ficha.id, revisao: ficha.revisao, itens: editor.ler()
        }));
}
