import { botao, campo, entrada, grupo, marcar, no, numero, saldoPa, seletor, seletorAtributo, sinal } from './rpg9-ui.js?v=8';

const categoriasPadrao = { Arma: 'arma', 'Proteção': 'protecao', Magia: 'magia',
    Armadilha: 'armadilha', Item: 'item', 'Técnica': 'tecnica' };

const acoes = {
    usar: 'Usar carta ou habilidade',
    reagir: 'Reagir com carta',
    defender: 'Defender',
    teste: 'Rolar teste',
    movimento: 'Mover no mapa',
    recuperacao: 'Recuperar FV, FM ou FE'
};

function catalogos(estado) {
    const cartas = [...(estado.cartas ?? []), ...(estado.estruturas ?? []).flatMap(m => m.habilidades ?? [])];
    const categorias = new Map([['defesa', 'Defesa'], ...(estado.categorias_cartas ?? []).map(c => [c.id, c.nome])]);
    return { cartas, categorias };
}

export function editorRecuperacao(iniciais = {}) {
    const escape = marcar('Permitir teste para escapar', 'sim', Boolean(iniciais.escape));
    const atributo = seletorAtributo(iniciais.escape?.atributo ?? 'F');
    const limites = { min: 0, max: 9999, step: 1 };
    const nd = entrada('number', iniciais.escape?.nd ?? 11, { ...limites, min: 1, required: true });
    const pa = entrada('number', iniciais.escape?.pa ?? 1, { ...limites, required: true });
    const tentativas = entrada('number', iniciais.escape?.limite ?? 1, { ...limites, min: 1, required: true });
    const tipo = entrada('text', iniciais.tipo_condicao, { maxLength: 60, pattern: '[a-z0-9\\-]+' });
    const ajuda = entrada('number', iniciais.ajuda_pa, { ...limites, placeholder: 'Sem ajuda direta' });
    const automatica = marcar('Ajuda automática, sem teste', 'sim', !iniciais.ajuda_teste);
    const atributoAjuda = seletorAtributo(iniciais.ajuda_teste?.atributo ?? iniciais.escape?.atributo ?? 'F');
    const ndAjuda = entrada('number', iniciais.ajuda_teste?.nd, { ...limites, min: 1 });
    const atraso = entrada('number', iniciais.ajuda_turnos ?? 0, limites);
    const testeAjuda = grupo('rpg9-grade', campo('Atributo de quem ajuda', atributoAjuda),
        campo('ND da ajuda externa', ndAjuda, 'Em branco, usa a ND do escape.'));
    const opcoesAjuda = grupo('rpg9-pilha', automatica, testeAjuda,
        campo('Turnos até encerrar a condição após a ajuda', atraso, 'Use 0 para liberar o alvo na hora.'));
    const campos = grupo('rpg9-grade', campo('Atributo do escape', atributo), campo('ND', nd),
        campo('Custo do escape em PA', pa), campo('Tentativas por alvo', tentativas));
    function atualizar() {
        campos.hidden = !escape.querySelector('input').checked;
        for (const controle of [atributo, nd, pa, tentativas]) controle.disabled = campos.hidden;
        opcoesAjuda.hidden = ajuda.value === '';
        testeAjuda.hidden = opcoesAjuda.hidden || automatica.querySelector('input').checked;
        ndAjuda.required = !testeAjuda.hidden && campos.hidden;
        atributoAjuda.disabled = ndAjuda.disabled = testeAjuda.hidden;
        atraso.disabled = opcoesAjuda.hidden;
        automatica.querySelector('input').disabled = opcoesAjuda.hidden;
    }
    escape.addEventListener('change', atualizar);
    ajuda.addEventListener('input', atualizar);
    automatica.addEventListener('change', atualizar);
    atualizar();
    const painel = no('details', null, 'rpg9-categoria');
    painel.open = Boolean(iniciais.escape || iniciais.tipo_condicao || iniciais.ajuda_pa != null);
    painel.append(no('summary', 'Recuperação da condição'), escape, campos,
        campo('Tipo para cartas de remoção (opcional)', tipo, 'Preencha para permitir remoção por uma carta compatível. Use letras minúsculas, números e hífens.'),
        campo('Custo em PA para um aliado encerrar a condição', ajuda, 'Em branco, desativa a ajuda externa. Use 0 se for gratuita.'),
        opcoesAjuda);
    return { painel, ler(previa = false) {
        const dados = {};
        if (!campos.hidden) {
            const regra = { atributo: atributo.value, nd: numero(nd), pa: numero(pa), limite: numero(tentativas) };
            if ([nd, pa, tentativas].every(c => c.validity.valid)) dados.escape = regra;
            else if (!previa) throw new Error('Confira a ND, o custo e o limite do escape.');
        }
        if (tipo.value.trim()) {
            if (!previa && !tipo.validity.valid) throw new Error('Revise o tipo de condição.');
            dados.tipo_condicao = tipo.value.trim();
        }
        if (ajuda.value !== '') {
            if (!previa && !ajuda.validity.valid) throw new Error('Revise o custo da ajuda.');
            dados.ajuda_pa = numero(ajuda);
            if (!testeAjuda.hidden) {
                if (!previa && !ndAjuda.validity.valid) throw new Error('Informe a ND da ajuda externa ou configure a ND do escape.');
                dados.ajuda_teste = { atributo: atributoAjuda.value, ...(ndAjuda.value !== '' && { nd: numero(ndAjuda) }) };
            }
            if (!previa && !atraso.validity.valid) throw new Error('Revise o número de turnos até a liberação.');
            if (numero(atraso) > 0) dados.ajuda_turnos = numero(atraso);
        }
        return dados;
    }};
}

function resumoEscape(regra) {
    return '1d + ' + regra.atributo + ' ≥ ' + regra.nd + ' · ' + regra.pa + ' PA · ' + regra.limite
        + (regra.limite === 1 ? ' tentativa' : ' tentativas por alvo');
}

export function resumoAjuda(regra) {
    const teste = regra.ajuda_teste;
    return (teste ? '1d + ' + teste.atributo + ' ≥ ' + (teste.nd ?? regra.escape?.nd) : 'Sem teste')
        + (regra.ajuda_turnos ? ' · Liberação em até ' + regra.ajuda_turnos + ' turno(s) após a ajuda bem-sucedida' : ' · Liberação imediata se a ajuda der certo');
}

export function motivoAcaoRecuperacao(estado, ficha, custo) {
    if (estado.pode_agir_cena === false || ficha.na_cena === false) return 'Disponível na cena aberta.';
    if (ficha.formacao_confirmada === false && ficha.tipo === 'jogador') return 'Confirme a formação da ficha.';
    if (!estado.mestre && (!estado.dado_livre || estado.vez && estado.vez !== estado.eu)) return 'Aguarde o mestre liberar a sua vez.';
    if (estado.turnos_ativos !== false && custo > saldoPa(ficha)) return 'PA insuficiente.';
    return '';
}

export function pedidoRecuperacao(mesa, fichaId, efeitoId, revisao) {
    return { pedido: crypto.randomUUID(), ficha_id: fichaId, efeito_id: efeitoId, revisao,
        cena_id: mesa.cenaId ?? null, sessao_id: mesa.estado.sessao_ativa_id ?? null,
        turno: mesa.estado.turno, turnos_ativos: mesa.estado.turnos_ativos !== false };
}

export function painelEscapes(mesa, ficha, voltar) {
    const painel = grupo('rpg9-pilha', no('h3', 'Escapar de condições'));
    const estado = mesa.estado;
    for (const item of ficha.escapes_ativos ?? []) {
        const { regra, titulo, tentativas } = item;
        const motivo = tentativas >= regra.limite ? 'Limite de tentativas atingido.'
            : motivoAcaoRecuperacao(estado, ficha, regra.pa)
                || (!estado.mestre && estado.testes_pendentes?.some(t => t.pode_rolar) ? 'Realize o teste pendente no chat.' : '')
                || motivoRestricao(ficha, 'teste', null, false, item.id);
        const pedido = { ...pedidoRecuperacao(mesa, ficha.id, item.id, item.revisao), tentativas };
        const tentar = botao('Tentar escapar por conta própria', b => mesa.executar(b, async () => {
            await mesa.operar('escapar_condicao', pedido);
            voltar();
        }));
        tentar.disabled = Boolean(motivo);
        painel.append(grupo('rpg9-bloco', no('strong', titulo),
            no('p', resumoEscape(regra) + ' · Saldo ' + saldoPa(ficha) + ' PA · Usadas ' + tentativas + '/' + regra.limite),
            ...(estado.turnos_ativos === false ? [no('small', 'Contagem pausada · 0 PA')] : []),
            tentar, ...(motivo ? [no('small', motivo)] : [])));
    }
    return painel;
}

export function editorRestricoes(estado, iniciais = {}) {
    const painel = no('details', null, 'rpg9-categoria');
    painel.open = Boolean(Object.keys(iniciais).length);
    const { cartas, categorias } = catalogos(estado);
    const pa = entrada('number', iniciais.pa, { min: -9999, max: 9999, placeholder: '0' });
    const movimento = marcar('Bloquear movimento voluntário', 'sim', iniciais.movimento);
    const recuperacao = marcar('Bloquear recuperação de FV, FM e FE', 'sim', iniciais.recuperacao);
    const listas = {};
    const recuperacaoCondicao = editorRecuperacao(iniciais);
    function opcoes(chave, rotulo, itens) {
        const caixa = no('details', null, 'rpg9-categoria');
        const marcadas = new Set(iniciais[chave] ?? []);
        const disponiveis = new Map(itens);
        for (const id of marcadas) if (!disponiveis.has(id)) disponiveis.set(id, 'Opção indisponível na sala');
        const controles = [...disponiveis].map(([id, nome]) => marcar(nome, id, marcadas.has(id)));
        caixa.open = marcadas.size > 0;
        caixa.append(no('summary', rotulo), ...controles);
        listas[chave] = caixa;
        return caixa;
    }
    painel.append(no('summary', 'Restrições da condição'),
        campo('Ajuste de PA enquanto ativa', pa),
        movimento, recuperacao,
        opcoes('acoes', 'Ações bloqueadas', Object.entries(acoes).slice(0, 4)),
        opcoes('categorias', 'Categorias bloqueadas', categorias),
        opcoes('cartas', 'Cartas e habilidades bloqueadas', cartas.map(c => [c.id, c.nome])),
        recuperacaoCondicao.painel);
    return { painel, ler(previa = false) {
        const valor = numero(pa);
        if (!previa && valor !== null && (!Number.isInteger(valor) || Math.abs(valor) > 9999))
            throw new Error('Informe um ajuste inteiro de PA entre −9.999 e +9.999.');
        const regra = {
            ...(Number.isInteger(valor) && valor !== 0 && { pa: valor }),
            ...(movimento.querySelector('input').checked && { movimento: true }),
            ...(recuperacao.querySelector('input').checked && { recuperacao: true })
        };
        for (const [chave, caixa] of Object.entries(listas)) {
            const ids = [...caixa.querySelectorAll('input:checked')].map(i => i.value);
            if (!previa && ids.length > 30) throw new Error('Selecione até 30 opções em cada grupo.');
            if (ids.length) regra[chave] = ids;
        }
        return { ...regra, ...recuperacaoCondicao.ler(previa) };
    }};
}

export function resumoRestricoes(regra = {}, estado = {}) {
    const { cartas, categorias } = catalogos(estado);
    const lista = [];
    if (regra.movimento) lista.push('Bloqueia movimento voluntário');
    if (regra.recuperacao) lista.push('Bloqueia recuperação de FV, FM e FE');
    if (regra.pa) lista.push(sinal(regra.pa) + ' PA enquanto ativa');
    if (regra.acoes?.length) lista.push('Ações bloqueadas · ' + regra.acoes.map(a => acoes[a]).join(', '));
    if (regra.categorias?.length) lista.push('Categorias bloqueadas · ' + regra.categorias.map(id => categorias.get(id) ?? 'Categoria específica').join(', '));
    if (regra.escape) lista.push('Escapar · ' + resumoEscape(regra.escape));
    if (regra.tipo_condicao) lista.push('Tipo compatível · ' + regra.tipo_condicao);
    if (regra.ajuda_pa != null) lista.push('Ajuda externa · ' + regra.ajuda_pa + ' PA de quem ajuda · ' + resumoAjuda(regra));
    if (regra.cartas?.length) lista.push('Cartas bloqueadas · ' + regra.cartas.map(id => cartas.find(c => c.id === id)?.nome ?? 'Carta ou habilidade específica').join(', '));
    return lista;
}

export function motivoRestricao(ficha, acao, carta, aparo = false, ignorar = null) {
    const excecao = ficha?.excecoes_condicao?.find(x => x.acao === acao && x.carta_id === (carta?.id ?? null));
    const motivos = (ficha?.restricoes_ativas ?? []).filter(({ id, regra }) =>
        id !== ignorar && !excecao?.efeitos.includes(id) && (regra[acao] === true || regra.acoes?.includes(acao) ||
            carta && (regra.cartas?.includes(carta.id) || regra.categorias?.includes(carta.categoria_id ?? categoriasPadrao[carta.tipo] ?? 'outro') ||
                (aparo && regra.categorias?.includes('defesa')))));
    return motivos.length ? 'Bloqueado por ' + [...new Set(motivos.map(e => e.titulo ?? 'Condição ativa'))].join(', ') + '.' : '';
}

export function condicoesNaFicha(mesa, ficha, voltar, enviarIntervencao) {
    if (!ficha.restricoes_ativas?.length && !ficha.escapes_ativos?.length) return null;
    const estado = mesa.estado;
    const painel = grupo('rpg9-pilha');
    if (ficha.escapes_ativos?.length) painel.append(painelEscapes(mesa, ficha, voltar));
    if (!ficha.restricoes_ativas?.length) return painel;
    painel.append(no('h3', 'Condições restritivas'));
    for (const { titulo, regra } of ficha.restricoes_ativas) {
        const { escape, ...outrasRegras } = regra;
        const resumo = resumoRestricoes(outrasRegras, estado);
        if (resumo.length) painel.append(no('p', titulo + ' · ' + resumo.join(' · ')));
    }
    const { cartas } = catalogos(estado);
    for (const x of ficha.excecoes_condicao ?? []) {
        const nome = cartas.find(c => c.id === x.carta_id)?.nome;
        painel.append(no('small', 'Exceção disponível · ' + [acoes[x.acao], nome].filter(Boolean).join(' · ')));
    }
    if (!estado.mestre || estado.pode_agir_cena === false || ficha.na_cena === false) return painel;
    const ids = new Set([...ficha.cartas, ...(ficha.acoes_basicas ?? []),
        ...(estado.estruturas ?? []).filter(m => [ficha.raca_id, ficha.arquetipo_id, ...(ficha.modelos_adquiridos ?? [])].includes(m.id)).flatMap(m => m.habilidades.map(h => h.id))]);
    const opcoes = [];
    function incluir(acao, carta, aparo) {
        const motivo = motivoRestricao(ficha, acao, carta, aparo);
        if (motivo) opcoes.push({ acao, carta, rotulo: [acoes[acao], carta?.nome, motivo].filter(Boolean).join(' · ') });
    }
    for (const acao of ['movimento','recuperacao','teste','defender']) incluir(acao);
    for (const carta of cartas.filter(c => ids.has(c.id))) {
        incluir('usar', carta);
        if (carta.uso?.reacao || carta.uso?.aparar) incluir('reagir', carta, Boolean(carta.uso.aparar));
        if (carta.uso?.aparar || carta.uso?.estrutura || ficha.tipo === 'npc' && !carta.estrutural)
            incluir('defender', carta, Boolean(carta.uso?.aparar));
    }
    if (opcoes.length) painel.append(botao('Autorizar uma exceção', () => {
        const acao = seletor(opcoes.map((item, i) => [i, item.rotulo]));
        const cena = mesa.cenaId ?? null;
        mesa.abrirFormulario('Exceção · ' + ficha.nome, [campo('Ação a liberar', acao),
            no('small', 'Vale para uma execução nesta cena e neste turno. Os custos da ação continuam valendo.')],
        'Autorizar uma vez', async () => {
            const item = opcoes[Number(acao.value)];
            const pedido = {
                ficha_id: ficha.id, acao: item.acao, carta_id: item.carta?.id ?? null,
                cena_id: cena, sessao_id: estado.sessao_ativa_id ?? null, turno: estado.turno
            };
            await (enviarIntervencao ? enviarIntervencao(pedido) : mesa.operar('autorizar_excecao', pedido));
            mesa.informar('Exceção autorizada para ' + ficha.nome + '.');
        });
    }));
    return painel;
}
