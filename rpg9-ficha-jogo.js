import { atributos, botao, grupo, no, paPorTurno, reservas, saldoPa, textoVazio } from './rpg9-ui.js?v=8';
import { mostrarAvatar } from './rpg9-midia.js?v=3';
import { regrasDaCarta, visualDaCarta } from './rpg9-fichas.js?v=41';
import { estruturasDaFicha } from './rpg9-estruturas.js?v=18';
import { acoesDaFicha } from './rpg9-jogadas.js?v=40';
import { abrirEfeito, efeitosNaFicha, ajudaNaCondicao, nomeDoEfeito } from './rpg9-efeitos.js?v=11';
import { condicoesNaFicha } from './rpg9-condicoes.js?v=6';
import { situacaoFicha } from './rpg9-aventura.js?v=23';
import { mostrarDefesas } from './rpg9-defesas.js?v=18';
import { testesNoChat } from './rpg9-testes-direcionados.js?v=14';

function fichaAutorizada(mesa, id) {
    const { fichas, mestre, eu } = mesa.estado;
    return fichas.find(f => f.id === id && f.tipo !== 'modelo' && (mestre || f.dono_id === eu));
}

function barra(sigla, nome, atual, total) {
    const indicador = no('progress');
    indicador.max = Math.max(1, total);
    indicador.value = Math.min(indicador.max, Math.max(0, atual));
    indicador.setAttribute('aria-label', nome + ' · ' + atual + ' de ' + total);
    const linha = grupo('rpg9-reserva-visual', grupo('rpg9-linha', no('strong', sigla), no('span', atual + '/' + total)), indicador);
    linha.dataset.reserva = sigla;
    return linha;
}

function resumo(mesa, ficha) {
    const barras = reservas.map(([sigla, nome]) => {
        const forca = ficha.forcas[sigla];
        const atual = forca.atual + (ficha.ajustes_ativos?.[sigla]?.delta ?? 0);
        return barra(sigla, nome, atual, forca.maximo);
    });
    if (mesa.estado.turnos_ativos !== false) barras.push(barra('PA', 'Pontos de ação disponíveis', saldoPa(ficha), paPorTurno(ficha)));
    const status = [situacaoFicha(ficha), mesa.estado.turnos_ativos === false && 'Sem contagem de PA',
        ficha.pa_reservado > 0 && ficha.pa_reservado + ' PA reservados'].filter(Boolean);
    const valores = no('dl', null, 'rpg9-atributos-visuais');
    for (const [sigla, nome] of atributos) {
        const atual = ficha.atuais?.[sigla] ?? ficha.atributos?.[sigla];
        const efetivo = atual == null ? '—' : atual + (ficha.ajustes_ativos?.[sigla]?.delta ?? 0);
        valores.append(grupo('rpg9-atributo-visual', no('dt', nome), no('dd', efetivo)));
    }
    return grupo('rpg9-pilha', no('p', 'Nível ' + ficha.nivel + ' · ' + (ficha.pontos_evolucao ?? 0) + ' PE'),
        grupo('rpg9-reservas-visuais', ...barras), ...status.map(texto => no('small', texto)),
        no('h3', 'Atributos efetivos'), valores);
}

function cartasReveladas(mesa, id) {
    const cartas = (mesa.estado.cartas_em_jogo ?? []).filter(c => c.ficha_id === id);
    const painel = grupo('rpg9-pilha', no('h3', 'Cartas reveladas'));
    if (cartas.length) painel.append(grupo('rpg9-miniaturas', ...cartas.map(c =>
        mesa.sistema.miniaturaCarta(mesa, c, { reveladaPor: id }))));
    else painel.append(textoVazio('Nenhuma carta revelada por este personagem na cena.'));
    return painel;
}

function condicaoAtual(mesa, id, ficha, pino, voltar) {
    const painel = grupo('rpg9-pilha', no('h3', 'Condição atual'));
    if (ficha) {
        const efeitos = efeitosNaFicha(mesa, ficha, voltar);
        const condicoes = condicoesNaFicha(mesa, ficha, voltar);
        const situacao = situacaoFicha(ficha);
        if (situacao) painel.append(no('strong', situacao));
        if (efeitos) painel.append(efeitos);
        if (condicoes) painel.append(condicoes);
    } else {
        if (pino.fora) painel.append(no('strong', 'Fora de jogo'));
        for (const efeito of mesa.estado.efeitos ?? []) {
            if (!efeito.ativo || !efeito.visivel_na_cena || !efeito.alvos.some(a => a.id === id && !a.encerrado)) continue;
            const abrir = botao(nomeDoEfeito(efeito), b => abrirEfeito(mesa, efeito.numero, b, voltar), 'rpg9-link');
            const ajuda = ajudaNaCondicao(mesa, efeito);
            painel.append(grupo('rpg9-bloco', abrir, ...(ajuda ? [ajuda] : [])));
        }
    }
    if (painel.childElementCount === 1) painel.append(textoVazio('Nenhuma condição disponível para consulta.'));
    return painel;
}

export function fecharFichaDeJogo(mesa) {
    const painel = mesa.fichaJogo;
    if (!painel) return;
    mesa.consultaFichaJogo = null;
    painel.hidden = true;
    painel.replaceChildren();
}

export function abrirFichaDeJogo(mesa, id, secao = 'personagem') {
    const ficha = fichaAutorizada(mesa, id);
    const pino = mesa.cena.estado?.pinos.find(p => p.id === id);
    if (!ficha && !pino) return;
    if (mesa.dialogo.open) mesa.dialogo.close();
    if (!ficha && !['cartas', 'condicoes'].includes(secao)) secao = 'condicoes';
    const mesma = mesa.consultaFichaJogo?.id === id && mesa.consultaFichaJogo.cena === mesa.cenaId;
    if (!mesma) mesa.consultaFichaJogo = { id, cena: mesa.cenaId };
    const consulta = mesa.consultaFichaJogo;
    const anterior = consulta.secao;
    consulta.secao = secao;
    atualizarFichaDeJogo(mesa);
    if (!mesma || anterior !== secao) {
        const titulo = mesa.fichaJogo.querySelector('h2');
        titulo?.focus({ preventScroll: true });
        mesa.fichaJogo.scrollIntoView({ block: 'nearest' });
    }
}

export function atualizarFichaDeJogo(mesa, concluiu = false) {
    const consulta = mesa.consultaFichaJogo;
    if (!consulta) return;
    const { id, cena, secao } = consulta;
    const ficha = fichaAutorizada(mesa, id);
    const pino = mesa.cena.estado?.pinos.find(p => p.id === id);
    if (cena !== mesa.cenaId || (!ficha && !pino)) return fecharFichaDeJogo(mesa);
    if (!ficha && !['cartas', 'condicoes'].includes(secao)) return fecharFichaDeJogo(mesa);
    const painel = mesa.fichaJogo;
    if (painel.querySelector('[aria-busy="true"]') && !concluiu) {
        return;
    }
    const e = mesa.estado;
    const nome = ficha?.nome ?? pino.nome;
    const retrato = ficha?.avatar_ficha ?? pino?.avatar;
    const contexto = [e.mestre, e.sessao_ativa_id, e.turno, e.cena_acoes, e.turnos_ativos];
    const mesmosControles = consulta.contexto === JSON.stringify(contexto) && consulta.body?.dataset.secao === secao;
    const acervo = new Set([...(ficha?.mao ?? ficha?.cartas ?? []), ...(ficha?.acoes_basicas ?? [])]);
    const assinatura = JSON.stringify([contexto, secao, nome, retrato, ficha, pino?.fora, mesa.cena.ativo, e.dado_livre, e.vez,
        e.pode_agir_cena, e.alvos_ataque, e.testes_pendentes?.map(t => t.pode_rolar),
        e.cartas_em_jogo?.filter(c => c.ficha_id === id),
        e.efeitos?.filter(efeito => efeito.alvos.some(a => a.id === id)),
        ficha && e.cartas.filter(c => acervo.has(c.id)),
        ficha && e.estruturas?.filter(m => m.id === ficha.raca_id || m.id === ficha.arquetipo_id)]);
    if (!concluiu && assinatura === consulta.assinatura) return;
    consulta.assinatura = assinatura;
    consulta.contexto = JSON.stringify(contexto);
    const rascunho = mesmosControles && !concluiu ? lerRascunho(consulta.body) : null;
    const voltar = () => abrirFichaDeJogo(mesa, id, secao);
    const titulo = no('h2', nome);
    titulo.id = 'rpg9-ficha-visual-titulo';
    titulo.tabIndex = -1;
    const fechar = botao('Fechar ficha', () => fecharFichaDeJogo(mesa));
    const cabecalho = grupo('rpg9-ficha-visual-cabecalho', mostrarAvatar(mesa.midias, nome, retrato), titulo, fechar);
    const links = [];
    if (ficha) links.push(['personagem', 'Personagem'], ['acoes', 'Cartas e habilidades']);
    links.push(['condicoes', 'Condição atual'], ['cartas', 'Cartas reveladas']);
    const nav = no('nav', null, 'rpg9-acoes');
    nav.setAttribute('aria-label', 'Seções da ficha de jogo');
    for (const [chave, rotulo] of links) {
        const abrir = botao(rotulo, () => abrirFichaDeJogo(mesa, id, chave));
        if (chave === secao) abrir.setAttribute('aria-current', 'true');
        nav.append(abrir);
    }
    const mapa = no('a', 'Ir ao mapa');
    mapa.href = '#rpg9-mapa-cena';
    mapa.addEventListener('click', evento => {
        evento.preventDefault();
        mesa.cena.area.tabIndex = -1;
        mesa.cena.area.focus();
        mesa.cena.area.scrollIntoView({ block: 'nearest' });
    });
    const chat = no('a', 'Ir ao chat');
    chat.href = '#tituloChat';
    const atalhos = grupo('rpg9-acoes', ...(mesa.cena.ativo ? [mapa] : []), chat);
    const corpo = grupo('rpg9-pilha');
    corpo.dataset.secao = secao;
    consulta.body = corpo;
    if (secao === 'personagem') corpo.append(mesa.sistema.miniaturaCarta(mesa, ficha, {
        personagem: id, tipo: 'Personagem',
        montar: atual => visualDaCarta({ nome: atual.nome, tipo: 'Personagem' }, e, {
            formato: 'personagem', regras: [resumo(mesa, atual)]
        })
    }), resumo(mesa, ficha),
        estruturasDaFicha(mesa, ficha, h => regrasDaCarta(h, e), true));
    if (secao === 'acoes') corpo.append(acoesDaFicha(mesa, ficha, () => {
        if (mesa.consultaFichaJogo === consulta) atualizarFichaDeJogo(mesa, true);
    }), estruturasDaFicha(mesa, ficha, h => regrasDaCarta(h, e), true));
    if (secao === 'condicoes') corpo.append(condicaoAtual(mesa, id, ficha, pino, voltar));
    if (secao === 'cartas') corpo.append(cartasReveladas(mesa, id));
    if (e.mestre && ficha?.na_cena && e.pode_agir_cena !== false && secao === 'personagem') {
        corpo.append(grupo('rpg9-bloco', no('h3', 'Intervenção do mestre'),
            botao('Aplicar efeito em ' + nome, () => mesa.sistema.aplicarEfeito(mesa, id))));
    }
    const focoDentro = painel.contains(document.activeElement);
    painel.replaceChildren(cabecalho, nav, atalhos, corpo);
    painel.hidden = false;
    restaurarRascunho(corpo, rascunho);
    if (focoDentro && !painel.contains(document.activeElement)) titulo.focus({ preventScroll: true });
}

function controlesDoRascunho(corpo) {
    const pares = [];
    for (const bloco of corpo.querySelectorAll('[data-rpg9-acao]')) {
        const controles = bloco.querySelectorAll('input, select, details');
        controles.forEach((campo, i) => pares.push([bloco.dataset.rpg9Acao + ':' + i, campo]));
    }
    return pares;
}

function lerRascunho(corpo) {
    return new Map(controlesDoRascunho(corpo).map(([chave, c]) => [chave, {
        valor: c.value, marcado: c.checked, aberto: c.open, preparo: c.dataset.rpg9AlvoPreparado,
        foco: document.activeElement === c
    }]));
}

function restaurarRascunho(corpo, rascunho) {
    if (!rascunho) return;
    for (const [chave, c] of controlesDoRascunho(corpo)) {
        const salvo = rascunho.get(chave);
        if (!salvo) continue;
        if (c.tagName === 'DETAILS') { c.open = salvo.aberto; continue; }
        if (c.disabled || (c.tagName === 'SELECT' && !Array.from(c.options).some(o => o.value === salvo.valor && !o.disabled))) continue;
        if (c.type === 'checkbox') c.checked = salvo.marcado;
        else c.value = salvo.valor;
        if (salvo.preparo) c.dataset.rpg9AlvoPreparado = salvo.preparo;
        c.dispatchEvent(new Event('change', { bubbles: true }));
        if (salvo.foco) c.focus({ preventScroll: true });
    }
}

function pendenciasDoAvatar(mesa, id) {
    const e = mesa.estado;
    if (e.pode_agir_cena === false || mesa.sessaoConsultada !== undefined) return [];
    const relacionado = (p, alvo, origem) => p.na_cena && (alvo === id || origem === id);
    const defesas = (e.defesas_pendentes ?? []).filter(p => relacionado(p, p.alvo_id, p.atacante_id)
        && (p.minha || e.mestre)).map(p => ({
        p, mostrar: mostrarDefesas,
        rotulo: 'Defesa · ' + p.atacante + ' → ' + p.alvo + ' · ' + p.carta + ' (acerto ' + p.acerto + ')'
    }));
    const resistencias = (e.testes_pendentes ?? []).filter(p => (p.resistencia || p.avulsa)
        && relacionado(p, p.ficha_id, p.origem_id) && (p.pode_rolar || (e.mestre && p.avulsa))).map(p => ({
        p, mostrar: testesNoChat, rotulo: (p.origem_nome ?? 'Mestre') + ' → ' + p.personagem + ' · ' + p.titulo
    }));
    return [...defesas, ...resistencias];
}

function abrirResposta(mesa, fichaId, id) {
    const conteudo = grupo('rpg9-pilha');
    const cena = mesa.cenaId;
    function atualizar() {
        const pendencia = cena === mesa.cenaId && pendenciasDoAvatar(mesa, fichaId).find(({ p }) => p.id === id);
        if (pendencia) pendencia.mostrar(mesa, conteudo, false, [pendencia.p]);
        else conteudo.replaceChildren(textoVazio('Esta jogada já foi resolvida ou saiu da cena.'));
    }
    conteudo.dataset.rpg9Ficha = '';
    conteudo.addEventListener('mesa:estado', atualizar);
    atualizar();
    mesa.abrirDialogo('Responder jogada', conteudo);
}

export function opcoesDoAvatar(mesa, pino, abrirFicha, fechar) {
    const menu = grupo('rpg9-pilha');
    const ficha = fichaAutorizada(mesa, pino.id);
    if (ficha) menu.append(botao('Ver ficha completa', () => abrirFicha('personagem')));
    menu.append(botao('Ver cartas reveladas', () => abrirFicha('cartas')),
        botao('Ver condição atual', () => abrirFicha('condicoes')));
    if (ficha?.na_cena && mesa.estado.pode_agir_cena !== false) {
        menu.append(botao('Executar ação', () => abrirFicha('acoes')));
    }
    const alvos = mesa.fichaJogo.querySelectorAll('select[data-rpg9-alvo-preparado="true"]');
    for (const controle of alvos) {
        if (controle.disabled || !Array.from(controle.options).some(o => o.value === pino.id && !o.disabled)) continue;
        menu.append(botao('Selecionar como alvo · ' + controle.dataset.rpg9Alvo, () => {
            if (!controle.isConnected || controle.disabled) return;
            controle.value = pino.id;
            controle.dispatchEvent(new Event('change', { bubbles: true }));
            fechar();
            controle.focus();
        }));
    }
    const pendencias = pendenciasDoAvatar(mesa, pino.id);
    if (pendencias.length) menu.append(no('strong', 'Responder jogada pendente'));
    for (const [indice, { p, rotulo }] of pendencias.entries()) {
        const texto = pendencias.length > 1 ? 'Pendência ' + (indice + 1) + ' · ' + rotulo : rotulo;
        menu.append(botao(texto, () => abrirFicha(null, () => abrirResposta(mesa, pino.id, p.id))));
    }
    return menu;
}
