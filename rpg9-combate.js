import { botao, campo, grupo, no, paPorTurno, saldoPa, seletor } from './rpg9-ui.js?v=8';
import { abrirArvore } from './rpg9-arvores.js?v=2';
import { acervo, disponibilidade, habilidades } from './rpg9-disponibilidade.js?v=18';
import { testeDirecionadoPendente } from './rpg9-testes-direcionados.js?v=18';

function chave(mesa, id) {
    const e = mesa.estado;
    return ['rpg9-ultima', mesa.sala, e.eu, e.mestre, e.sessao_ativa_id, mesa.cenaId, id].join(':');
}

// Preferência local, sem saldo, revisões, dado, resultado ou identificador de pendência.
export function lembrarAcao(mesa, id, acoes) {
    const dados = acoes.map(({ revisao, ...config }) => config);
    const k = chave(mesa, id);
    (mesa.ultimasAcoes ??= new Map()).set(k, dados);
    try { sessionStorage.setItem(k, JSON.stringify(dados)); } catch { /* sessão em memória */ }
    atualizarBarra(mesa);
}

function ultimaAcao(mesa, id) {
    const k = chave(mesa, id);
    if (mesa.ultimasAcoes?.has(k)) return mesa.ultimasAcoes.get(k);
    try {
        const lista = JSON.parse(sessionStorage.getItem(k));
        if (Array.isArray(lista) && lista.length && lista.length <= 100 && lista.every(a => typeof a?.id === 'string')) return lista;
    } catch { /* preferência opcional */ }
}

function encerrar(mesa) {
    const { turno, jogadores, vez } = mesa.estado;
    const jogador = seletor([['', 'Vez livre'], ...jogadores.filter(p => p.na_cena !== false).map(p => [p.id, p.nome])], vez ?? '');
    mesa.abrirFormulario('Encerrar turno ' + turno, [campo('Quem pode agir no próximo turno', jogador)],
        'Avançar turno', () => mesa.operar('avancar', { turno, vez: jogador.value || null }));
}

export function atualizarBarra(mesa, id) {
    const e = mesa.estado;
    const painel = mesa.barraCombate ??= no('section', null, 'rpg9-combate');
    if (!painel.parentNode) {
        (mesa.cena.ambientacao?.painel ?? mesa.cena.palco).after(painel);
        painel.setAttribute('aria-label', 'Barra de combate');
    }
    const fichas = e.fichas.filter(f => f.na_cena && f.tipo !== 'modelo' && (e.mestre || f.delegada || f.dono_id === e.eu));
    const ficha = fichas.find(f => f.id === (id ?? painel.dataset.ficha)) ?? fichas[0];
    painel.hidden = !ficha || mesa.sessaoConsultada !== undefined || e.pode_agir_cena === false;
    if (painel.hidden) {
        painel.replaceChildren();
        delete painel.dataset.ficha;
        return;
    }
    const abertas = painel.dataset.ficha === ficha.id && painel.querySelector('.rpg9-pendencias-barra')?.open;
    const anterior = painel.dataset.ficha === ficha.id ? painel.querySelector('.rpg9-trilho')?.scrollLeft : 0;
    painel.dataset.ficha = ficha.id;
    const escolher = seletor(fichas.map(f => [f.id, f.nome]), ficha.id);
    escolher.setAttribute('aria-label', 'Personagem da barra de combate');
    escolher.addEventListener('change', () => {
        if (mesa.consultaFichaJogo) mesa.sistema.abrirFichaDeJogo(mesa, escolher.value);
        else atualizarBarra(mesa, escolher.value);
    });
    const abrir = (secao, dados) => mesa.sistema.abrirFichaDeJogo(mesa, ficha.id, secao, dados);
    const saldo = no('strong', e.turnos_ativos === false ? 'Sem contagem de PA' : saldoPa(ficha) + '/' + paPorTurno(ficha) + ' PA');
    saldo.setAttribute('role', 'status');
    const topo = grupo('rpg9-acoes', escolher, saldo, botao('Ficha', () => abrir('personagem')),
        botao('Combinar cartas', () => abrir('acoes')));
    if (e.mestre || ficha.dono_id === e.eu) topo.append(botao('Árvore', () => abrirArvore(mesa, ficha.id)));
    if (e.mestre && e.turnos_ativos) topo.append(botao('Encerrar turno', () => encerrar(mesa)));
    const trilho = grupo('rpg9-trilho');
    const estruturais = new Set(habilidades(e, ficha).map(h => h.id));
    const prontas = new Set();
    for (const c of acervo(e, ficha)) {
        const h = estruturais.has(c.id);
        const info = disponibilidade(e, ficha, c);
        const motivo = info.motivo || (h && (c.rolar_acerto || c.faixas) && testeDirecionadoPendente(e)
            ? 'Realize o teste pendente' : '');
        const jogar = botao('Preparar', () => abrir('preparo', [{ id: c.id }]));
        jogar.setAttribute('aria-label', 'Preparar ' + c.nome);
        jogar.disabled = Boolean(motivo);
        if (!motivo) prontas.add(c.id);
        const resumo = no('small', info.texto + (motivo && !info.motivo ? ' · ' + motivo : ''));
        const item = grupo('rpg9-atalho', mesa.sistema.miniaturaCarta(mesa, c, h ? { ficha: ficha.id } : {}),
            grupo('rpg9-pilha', no('strong', h ? 'Habilidade' : c.basica ? 'Básica' : c.tipo), resumo, jogar));
        trilho.append(item);
    }
    const ultima = ultimaAcao(mesa, ficha.id);
    if (ultima) {
        const repetir = botao('Repetir ação', () => abrir('preparo', ultima));
        repetir.disabled = !ultima.every(a => prontas.has(a.id));
        topo.append(repetir);
        if (repetir.disabled) topo.append(no('small', 'Última ação indisponível · confira a ficha e os custos.'));
    }
    if (!trilho.childElementCount) trilho.append(no('small', 'Sem cartas ou habilidades disponíveis.'));
    const pendentes = mesa.sistema.respostasDaBarra(mesa, ficha.id);
    if (abertas && pendentes.tagName === 'DETAILS') pendentes.open = true;
    if (trilho.childElementCount > 1) {
        for (const [sentido, nome] of [[-1, 'Cartas anteriores'], [1, 'Próximas cartas']]) {
            const mover = botao(sentido < 0 ? '‹' : '›', () => trilho.scrollBy({ left: sentido * trilho.firstElementChild.offsetWidth }));
            mover.setAttribute('aria-label', nome);
            topo.append(mover);
        }
    }
    painel.replaceChildren(topo, pendentes, trilho);
    trilho.scrollLeft = anterior ?? 0;
}
