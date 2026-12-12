import { botao, grupo, no } from './rpg9-ui.js?v=8';

export function pinosNoPonto(mapa, seletor, evento) {
    const elementos = document.elementsFromPoint(evento.clientX, evento.clientY);
    return [...new Set(elementos.map(elemento => elemento.closest(seletor))
        .filter(pino => pino && mapa.contains(pino)).map(pino => pino.dataset.pino))];
}

export function seletorDePinos(rotulo) {
    const painel = grupo('rpg9-menu-avatar');
    painel.setAttribute('role', 'group');
    painel.setAttribute('aria-label', rotulo);
    painel.hidden = true;
    let origem;

    function fechar(devolverFoco = false) {
        if (painel.hidden) return;
        painel.hidden = true;
        painel.replaceChildren();
        if (devolverFoco) origem?.focus({ preventScroll: true });
        origem = null;
    }

    function abrir(pinos, controle, escolher) {
        origem = controle;
        const lista = grupo('rpg9-pilha', ...pinos.map(pino => botao(pino.nome, () => {
            fechar(true);
            escolher(pino.id);
        })));
        painel.replaceChildren(no('strong', rotulo), lista, botao('Cancelar seleção', () => fechar(true)));
        painel.hidden = false;
        lista.firstElementChild?.focus();
    }

    painel.addEventListener('click', evento => evento.stopPropagation());
    painel.addEventListener('keydown', evento => {
        if (evento.key !== 'Escape') return;
        evento.stopPropagation();
        fechar(true);
    });

    return { painel, abrir, fechar };
}
