import { botao, no } from './rpg9-ui.js?v=8';
import { mostrarAvatar } from './rpg9-midia.js?v=3';

// Reutiliza as posições e a imagem já abertas na cena, inclusive no celular.
export function mapaDeAlvos(mesa, selecao, acao) {
    const painel = no('details', null, 'rpg9-categoria rpg9-seletor-alvos');
    const abrir = no('summary', 'Selecionar alvo pelo mapa');
    const mapa = no('div', null, 'rpg9-mapa-alvos');
    painel.append(abrir, mapa);
    if (acao) {
        selecao.dataset.rpg9Alvo = acao;
        selecao.addEventListener('focus', () => { selecao.dataset.rpg9AlvoPreparado = 'true'; });
    }
    function atualizarMapa() {
        if (!painel.open) return;
        if (acao) selecao.dataset.rpg9AlvoPreparado = 'true';
        const foco = mapa.contains(document.activeElement) && document.activeElement.dataset.pino;
        mapa.replaceChildren();
        const cena = mesa.cena;
        mapa.style.aspectRatio = String(cena.proporcao || 16 / 9);
        if (!cena.imagem.hidden && cena.imagem.currentSrc) {
            const fundo = no('img');
            fundo.alt = '';
            fundo.src = cena.imagem.currentSrc;
            mapa.append(fundo);
        }
        const elegiveis = new Set([...selecao.options].filter(o => !o.disabled).map(o => o.value));
        const pinos = (cena.estado?.pinos ?? []).filter(p => elegiveis.has(p.id));
        for (const pino of pinos) {
            const alvo = botao(pino.nome, () => {
                if (selecao.disabled || ![...selecao.options].some(o => o.value === pino.id && !o.disabled)) return;
                selecao.value = pino.id;
                selecao.dispatchEvent(new Event('change', { bubbles: true }));
                painel.open = false;
                selecao.focus();
            }, 'rpg9-alvo-no-mapa');
            alvo.prepend(mostrarAvatar(mesa.midias, pino.nome, pino.avatar));
            alvo.setAttribute('aria-label', 'Selecionar ' + pino.nome + ' como alvo');
            alvo.setAttribute('aria-pressed', String(selecao.value === pino.id));
            alvo.dataset.pino = pino.id;
            alvo.style.left = pino.x / 100 + '%';
            alvo.style.top = pino.y / 100 + '%';
            mapa.append(alvo);
            if (foco === pino.id) alvo.focus({ preventScroll: true });
        }
        if (!pinos.length) mapa.append(no('small', 'Nenhum alvo com pino visível. Use a lista de alvos.'));
    }
    painel.addEventListener('toggle', atualizarMapa);
    painel.addEventListener('rpg9:mapa', atualizarMapa);
    selecao.addEventListener('change', atualizarMapa);
    return painel;
}
