import { botao, no } from './rpg9-ui.js?v=8';

// Reutiliza as posições e a imagem já abertas na cena, inclusive no celular.
export function mapaDeAlvos(mesa, selecao, acao) {
    const painel = no('details', null, 'rpg9-categoria');
    const abrir = no('summary', 'Selecionar alvo pelo mapa');
    const mapa = no('div', null, 'rpg9-mapa-alvos');
    painel.append(abrir, mapa);
    if (acao) {
        selecao.dataset.rpg9Alvo = acao;
        selecao.addEventListener('focus', () => { selecao.dataset.rpg9AlvoPreparado = 'true'; });
    }
    painel.addEventListener('toggle', () => {
        if (!painel.open) return;
        if (acao) selecao.dataset.rpg9AlvoPreparado = 'true';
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
                selecao.value = pino.id;
                selecao.dispatchEvent(new Event('change', { bubbles: true }));
                painel.open = false;
                selecao.focus();
            });
            alvo.style.left = pino.x / 100 + '%';
            alvo.style.top = pino.y / 100 + '%';
            mapa.append(alvo);
        }
        if (!pinos.length) mapa.append(no('small', 'Nenhum alvo com pino visível. Use a lista de alvos.'));
    });
    return painel;
}
