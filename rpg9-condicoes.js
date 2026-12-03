import { botao, campo, entrada, grupo, marcar, no, numero, seletor, sinal } from './rpg9-ui.js?v=7';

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

export function editorRestricoes(estado, iniciais = {}) {
    const painel = no('details', null, 'rpg9-categoria');
    painel.open = Boolean(Object.keys(iniciais).length);
    const { cartas, categorias } = catalogos(estado);
    const pa = entrada('number', iniciais.pa, { min: -9999, max: 9999, placeholder: '0' });
    const movimento = marcar('Bloquear movimento voluntário', 'sim', iniciais.movimento);
    const recuperacao = marcar('Bloquear recuperação de FV, FM e FE', 'sim', iniciais.recuperacao);
    const listas = {};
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
        opcoes('cartas', 'Cartas e habilidades bloqueadas', cartas.map(c => [c.id, c.nome])));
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
        return regra;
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
    if (regra.cartas?.length) lista.push('Cartas bloqueadas · ' + regra.cartas.map(id => cartas.find(c => c.id === id)?.nome ?? 'Carta ou habilidade específica').join(', '));
    return lista;
}

export function motivoRestricao(ficha, acao, carta, aparo = false) {
    const excecao = ficha?.excecoes_condicao?.find(x => x.acao === acao && x.carta_id === (carta?.id ?? null));
    const motivos = (ficha?.restricoes_ativas ?? []).filter(({ id, regra }) =>
        !excecao?.efeitos.includes(id) && (regra[acao] === true || regra.acoes?.includes(acao) ||
            carta && (regra.cartas?.includes(carta.id) || regra.categorias?.includes(carta.categoria_id ?? categoriasPadrao[carta.tipo] ?? 'outro') ||
                (aparo && regra.categorias?.includes('defesa')))));
    return motivos.length ? 'Bloqueado por ' + [...new Set(motivos.map(e => e.titulo ?? 'Condição ativa'))].join(', ') + '.' : '';
}

export function condicoesNaFicha(mesa, ficha) {
    if (!ficha.restricoes_ativas?.length) return null;
    const estado = mesa.estado;
    const painel = grupo('rpg9-pilha', no('h3', 'Condições restritivas'));
    for (const { titulo, regra } of ficha.restricoes_ativas)
        painel.append(no('p', titulo + ' · ' + resumoRestricoes(regra, estado).join(' · ')));
    const { cartas } = catalogos(estado);
    for (const x of ficha.excecoes_condicao ?? []) {
        const nome = cartas.find(c => c.id === x.carta_id)?.nome;
        painel.append(no('small', 'Exceção disponível · ' + [acoes[x.acao], nome].filter(Boolean).join(' · ')));
    }
    if (!estado.mestre || estado.pode_agir_cena === false || ficha.na_cena === false) return painel;
    const ids = new Set([...ficha.cartas, ...(ficha.acoes_basicas ?? []),
        ...(estado.estruturas ?? []).filter(m => [ficha.raca_id, ficha.arquetipo_id].includes(m.id)).flatMap(m => m.habilidades.map(h => h.id))]);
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
            await mesa.operar('autorizar_excecao', {
                ficha_id: ficha.id, acao: item.acao, carta_id: item.carta?.id ?? null,
                cena_id: cena, sessao_id: estado.sessao_ativa_id ?? null, turno: estado.turno
            });
            mesa.informar('Exceção autorizada para ' + ficha.nome + '.');
        });
    }));
    return painel;
}
