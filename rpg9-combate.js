import { consumoPorUso } from './rpg9-simbolos.js?v=6';
import { situacaoFicha } from './rpg9-aventura.js?v=29';
import { botao, campo, grupo, no, paPorTurno, saldoPa, seletor } from './rpg9-ui.js?v=8';
import { abrirArvore } from './rpg9-arvores.js?v=3';
import { acervo, disponibilidade, habilidades } from './rpg9-disponibilidade.js?v=18';
import { testeDirecionadoPendente } from './rpg9-testes-direcionados.js?v=22';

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

function montarBarra(mesa, painel) {
    const topo = grupo('rpg9-acoes');
    const permanentes = grupo('mao-vinculos');
    permanentes.setAttribute('role', 'group');
    permanentes.setAttribute('aria-label', 'Cartas estruturais permanentes');
    const trilho = grupo('rpg9-trilho');
    trilho.setAttribute('role', 'group');
    trilho.setAttribute('aria-label', 'Mão, equipamentos e ações');
    const saldo = no('strong');
    saldo.setAttribute('role', 'status');
    const reservas = no('span', null, 'mao-reservas');
    const condicoes = no('span', null, 'mao-condicoes');
    const abrir = (secao, dados) => mesa.sistema.abrirFichaDeJogo(mesa, painel.dataset.ficha, secao, dados);
    const mover = (sentido, nome) => {
        const b = botao(sentido < 0 ? '‹' : '›', () => trilho.scrollBy({
            left: sentido * (trilho.firstElementChild.offsetWidth + parseFloat(getComputedStyle(trilho).gap))
        }));
        b.setAttribute('aria-label', nome);
        return b;
    };
    const anterior = mover(-1, 'Cartas anteriores');
    const proxima = mover(1, 'Próximas cartas');
    const ajustar = () => {
        anterior.hidden = proxima.hidden = trilho.scrollWidth <= trilho.clientWidth + 1;
    };
    const tamanho = new ResizeObserver(ajustar);
    tamanho.observe(trilho);
    const escolher = seletor([]);
    escolher.setAttribute('aria-label', 'Personagem da barra de combate');
    escolher.addEventListener('change', () => {
        if (mesa.consultaFichaJogo) mesa.sistema.abrirFichaDeJogo(mesa, escolher.value, 'acoes');
        else atualizarBarra(mesa, escolher.value);
    });
    const arvore = botao('Árvore', () => abrirArvore(mesa, painel.dataset.ficha));
    const turno = botao('Encerrar turno', () => encerrar(mesa));
    const repetir = botao('Repetir ação', () => abrir('preparo', ultimaAcao(mesa, painel.dataset.ficha)));
    const recolher = botao('Ocultar mão', () => mesa.interfaceCena?.mostrarMao ? mesa.interfaceCena.mostrarMao(false) : painel.classList.remove('mao-ampliada'), 'rpg9-secundario mao-recolher');
    topo.append(escolher, ...(mesa.atividades ? [
        botao('Mochila', () => mesa.atividades.abrir('mochila')),
        botao('Diário', () => mesa.atividades.abrir('diario')),
        botao('Aventura', () => mesa.atividades.abrir('aventura'))
    ] : []), saldo, reservas, condicoes, anterior, proxima, botao('Ficha', () => abrir('personagem')),
        botao('Combinar cartas', () => abrir('acoes')), arvore, turno, repetir, recolher);
    const faixa = grupo('mao-faixa', permanentes, trilho);
    painel.append(topo, no('div'), faixa);
    return { trilho, permanentes, escolher, saldo, reservas, condicoes, arvore, turno, repetir, tamanho, ajustar, abrir };
}

function indicadores(e, f, c, habilidade) {
    const info = disponibilidade(e, f, c);
    const motivo = info.motivo || (habilidade && (c.rolar_acerto || c.faixas) && testeDirecionadoPendente(e)
        ? 'Realize o teste pendente' : '');
    const estoque = f.estoque?.[c.id];
    const consumo = consumoPorUso(c);
    const tipo = consumo && c.tipo === 'Item' ? 'Consumível' : c.tipo;
    const origem = habilidade ? 'Estrutural' : c.basica ? 'Básica' : estoque?.empunhada ? 'Equipada' : 'Mão';
    const rotulo = [origem, tipo].filter(Boolean).join(' · ');
    const custo = [e.turnos_ativos === false ? 'Sem PA' : c.pa == null ? 'PA a definir' : info.pa + ' PA',
        consumo && (estoque?.quantidade ?? 0) + (c.uso?.cargas ? ' carg.' : ' dose(s)'),
        info.maxTurno != null && (f.usos_cartas_turno?.[c.id] ?? 0) + '/' + info.maxTurno + ' T',
        info.maxCena != null && Number(f.usos_cartas_cena?.[c.id] ?? 0) + '/' + info.maxCena + ' C',
        c.uso?.recarga === 'pessoa_dia' && 'por pessoa/dia'].filter(Boolean).join(' · ');
    const detalhes = [rotulo, info.texto, !info.motivo && motivo].filter(Boolean).join(' · ');
    return { motivo, rotulo, custo, detalhes };
}

function atualizarAtalho(mesa, barra, c, estrutural, dados) {
    const { motivo, rotulo, custo, detalhes } = dados;
    const chave = JSON.stringify([c.id, estrutural, c.revisao, c.identificacao, c.nome, c.tipo, c.tem_foto]);
    let item = barra.itens.get(chave);
    if (!item) {
        const origem = estrutural ? { ficha: mesa.barraCombate.dataset.ficha } : {};
        const preparar = botao('Preparar', () => {
            if (mesa.interfaceCena?.ativa) mesa.interfaceCena.acoesMapa.preparar(c.id);
            else barra.abrir('preparo', [{ id: c.id }]);
        });
        const carta = mesa.sistema.miniaturaCarta(mesa, c, { ...origem, preparar });
        preparar.setAttribute('aria-label', 'Preparar ' + c.nome);
        const titulo = no('span', null, 'mao-tipo');
        carta.prepend(titulo);
        const elemento = grupo('rpg9-atalho', carta, preparar);
        item = { id: c.id, elemento, carta, preparar, titulo, tarja: carta.querySelector('.rpg9-miniatura-tarja') };
    }
    if (item.detalhes !== detalhes || item.custo !== custo) {
        item.detalhes = detalhes;
        item.custo = custo;
        item.titulo.textContent = rotulo;
        item.tarja.textContent = custo;
        item.carta.title = c.nome + ' · ' + detalhes;
        item.carta.setAttribute('aria-description', detalhes);
        item.preparar.disabled = Boolean(motivo);
        item.preparar.textContent = motivo || 'Preparar';
        item.preparar.title = motivo || 'Revisar antes de confirmar';
        item.preparar.setAttribute('aria-description', item.preparar.title);
        item.elemento.dataset.estado = !motivo ? 'pronta' : motivo.startsWith('Recarga') ? 'recarga'
            : motivo.includes('insuficiente') ? 'insuficiente' : 'bloqueada';
        if (mesa.consultaCartaJogo?.controle === item.carta) {
            const { resumo, preparar } = mesa.consultaCartaJogo;
            resumo.textContent = detalhes;
            preparar.disabled = Boolean(motivo);
        }
    }
    return [chave, item];
}

export function atualizarBarra(mesa, id) {
    const e = mesa.estado;
    const painel = mesa.barraCombate ??= no('section', null, 'rpg9-combate');
    if (!painel.parentNode) {
        (mesa.cena.ambientacao?.painel ?? mesa.cena.palco).after(painel);
        painel.setAttribute('aria-label', 'Barra de combate');
    }
    const fichas = e.fichas.filter(f => f.na_cena && f.tipo !== 'modelo' && (e.mestre || f.delegada || f.dono_id === e.eu));
    const mapa = mesa.interfaceCena?.acoesMapa;
    if (id && mapa?.preparo && id !== mapa.preparo.executor) mapa.cancelar();
    const escolhida = fichas.find(f => f.id === (id ?? painel.dataset.ficha));
    // Uma consulta a pino não controlado nunca escolhe a primeira ficha por engano.
    const ficha = escolhida ?? fichas.find(f => f.id === painel.dataset.ficha) ?? fichas[0];
    painel.hidden = !ficha || mesa.sessaoConsultada !== undefined || e.pode_agir_cena === false;
    if (painel.hidden) {
        painel.replaceChildren();
        delete painel.dataset.ficha;
        mesa.mao?.tamanho.disconnect();
        mesa.mao = null;
        return false;
    }
    const barra = mesa.mao ??= montarBarra(mesa, painel);
    const { escolher, trilho, permanentes } = barra;
    const contexto = chave(mesa, ficha.id);
    const mudou = barra.contexto !== contexto;
    if (mudou) {
        if (painel.contains(mesa.consultaCartaJogo?.controle ?? null)) mesa.sistema.fecharCartaDeJogo(mesa);
        barra.contexto = contexto;
        barra.itens = new Map();
        painel.dataset.ficha = ficha.id;
        painel.scrollTop = painel.firstElementChild.scrollLeft = 0;
    }
    const lista = fichas.map(f => [f.id, f.nome]);
    const opcoes = JSON.stringify(lista);
    if (barra.opcoes !== opcoes) {
        barra.opcoes = opcoes;
        escolher.replaceChildren(...lista.map(([valor, nome]) => new Option(nome, valor)));
    }
    escolher.value = ficha.id;
    escolher.disabled = Boolean(mapa?.preparo);
    const pa = e.turnos_ativos === false ? null : saldoPa(ficha);
    if (!mudou && Number.isFinite(pa) && Number.isFinite(barra.pa) && barra.pa !== pa) {
        const delta = pa - barra.pa;
        mesa.feedback?.mostrar?.(barra.saldo.parentElement, [(delta > 0 ? '+' : '') + delta + ' PA'], 'turno');
    }
    barra.pa = pa;
    barra.saldo.textContent = e.turnos_ativos === false ? 'Sem contagem de PA' : saldoPa(ficha) + '/' + paPorTurno(ficha) + ' PA';
    barra.reservas.textContent = ['FV','FM','FE'].filter(k => ficha.forcas?.[k]).map(k => {
        const v = ficha.forcas[k];
        return k + ' ' + (v.atual + (ficha.ajustes_ativos?.[k]?.delta ?? 0)) + '/' + v.maximo;
    }).join('  ');
    const condicoes = [situacaoFicha(ficha), ...(ficha.restricoes_ativas ?? []).map(r => r.titulo),
        ...(e.efeitos ?? []).filter(x => ficha.efeitos_ativos?.includes(x.numero)).map(x => x.titulo)];
    barra.condicoes.title = barra.condicoes.textContent = [...new Set(condicoes.filter(Boolean))].join(' · ');
    barra.arvore.hidden = !(e.mestre || ficha.dono_id === e.eu);
    barra.turno.hidden = !e.mestre || !e.turnos_ativos;
    const vinculos = JSON.stringify([ficha.nome, ficha.raca_id, ficha.arquetipo_id,
        e.estruturas?.filter(m => [ficha.raca_id, ficha.arquetipo_id].includes(m.id)).map(m => [m.id, m.nome])]);
    if (mudou || barra.vinculos !== vinculos) {
        barra.vinculos = vinculos;
        permanentes.replaceChildren(...mesa.sistema.cartasPermanentes(mesa, ficha));
    }
    const estruturais = new Set(habilidades(e, ficha).map(h => h.id));
    const prontas = new Set();
    const itens = new Map();
    for (const c of acervo(e, ficha)) {
        const h = estruturais.has(c.id);
        const info = indicadores(e, ficha, c, h);
        if (!info.motivo) prontas.add(c.id);
        const [k, item] = atualizarAtalho(mesa, barra, c, h, info);
        itens.set(k, item);
    }
    // Preservar nós, foco e posição, inclusive quando muda apenas o custo.
    const posicao = mudou ? 0 : trilho.scrollLeft;
    const atuais = new Set([...itens.values()].map(item => item.elemento));
    for (const filho of [...trilho.children]) {
        if (!atuais.has(filho) && (itens.size || filho !== barra.vazio)) filho.remove();
    }
    let indice = 0;
    for (const { elemento } of itens.values()) {
        if (trilho.children[indice] !== elemento) {
            trilho.insertBefore(elemento, trilho.children[indice] ?? null);
        }
        indice++;
    }
    barra.itens = itens;
    if (!trilho.childElementCount) trilho.append(barra.vazio ??= no('small', 'Sem cartas ou habilidades disponíveis.'));
    const ultima = ultimaAcao(mesa, ficha.id);
    barra.repetir.hidden = !ultima;
    barra.repetir.disabled = !ultima?.every(a => prontas.has(a.id));
    barra.repetir.title = barra.repetir.disabled ? 'Confira a ficha e os custos' : 'Revisar última ação';
    const antigo = painel.children[1];
    const pendentes = mapa ? mapa.atalhos(ficha) : mesa.sistema.respostasDaBarra(mesa, ficha.id);
    if (!mudou && antigo.open && pendentes.tagName === 'DETAILS') pendentes.open = true;
    if (mudou || !antigo.isEqualNode(pendentes)) antigo.replaceWith(pendentes);
    trilho.scrollLeft = posicao;
    if (escolhida) mesa.interfaceCena?.mostrarMao?.();
    barra.ajustar();
    return Boolean(escolhida);
}
