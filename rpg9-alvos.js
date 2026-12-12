import { no } from './rpg9-ui.js?v=8';
import { mostrarAvatar } from './rpg9-midia.js?v=3';
import { pinosNoPonto, seletorDePinos } from './rpg9-pinos.js?v=2';

// Reutiliza as posições e a imagem já abertas na cena, inclusive no celular.
export function mapaDeAlvos(mesa, selecao, acao) {
    const painel = no('details', null, 'rpg9-categoria rpg9-seletor-alvos');
    const abrir = no('summary', 'Selecionar alvo pelo mapa');
    const mapa = no('div', null, 'rpg9-mapa-alvos');
    const seletorPinos = seletorDePinos('Escolher alvo');
    painel.append(abrir, mapa, seletorPinos.painel);
    if (acao) {
        selecao.dataset.rpg9Alvo = acao;
        selecao.addEventListener('focus', () => { selecao.dataset.rpg9AlvoPreparado = 'true'; });
    }
    function escolher(id) {
        if (selecao.disabled || !mesa.cena.estado?.pinos.some(pino => pino.id === id)
            || ![...selecao.options].some(o => o.value === id && !o.disabled)
            || !mesa.estado.alvos_ataque?.some(alvo => alvo.id === id)) return;
        selecao.value = id;
        painel.open = false;
        seletorPinos.fechar();
        selecao.dispatchEvent(new Event('change', { bubbles: true }));
        selecao.focus();
    }

    function atualizarMapa() {
        seletorPinos.fechar(true);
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
        const autorizados = new Set((mesa.estado.alvos_ataque ?? []).map(alvo => alvo.id));
        const elegiveis = new Set([...selecao.options].filter(o => !o.disabled && autorizados.has(o.value)).map(o => o.value));
        const pinos = (cena.estado?.pinos ?? []).filter(p => elegiveis.has(p.id));
        for (const pino of pinos) {
            const alvo = no('button', null, 'rpg9-alvo-no-mapa');
            alvo.type = 'button';
            alvo.append(mostrarAvatar(mesa.midias, pino.nome, pino.avatar), no('span', pino.nome, 'rpg9-cena-nome'));
            alvo.setAttribute('aria-label', 'Selecionar ' + pino.nome + ' como alvo');
            alvo.setAttribute('aria-pressed', String(selecao.value === pino.id));
            alvo.title = pino.nome;
            alvo.dataset.pino = pino.id;
            alvo.style.left = pino.x / 100 + '%';
            alvo.style.top = pino.y / 100 + '%';
            mapa.append(alvo);
            alvo.addEventListener('click', evento => {
                if (selecao.disabled) return;
                const ids = evento.detail ? pinosNoPonto(mapa, '.rpg9-alvo-no-mapa', evento) : [pino.id];
                const sobrepostos = pinos.filter(p => ids.includes(p.id));
                if (sobrepostos.length > 1) seletorPinos.abrir(sobrepostos, alvo, escolher);
                else escolher(pino.id);
            });
            if (foco === pino.id) alvo.focus({ preventScroll: true });
        }
        if (!pinos.length) mapa.append(no('small', 'Nenhum alvo com pino visível. Use a lista de alvos.'));
    }
    painel.addEventListener('toggle', atualizarMapa);
    painel.addEventListener('rpg9:mapa', atualizarMapa);
    selecao.addEventListener('change', atualizarMapa);
    return painel;
}
