import { botao, grupo, no } from './rpg9-ui.js?v=8';

const limiteAutomatico = 14;
const cortar = (texto, limite) => Array.from(texto).slice(0, limite).join('').trimEnd();

function abreviar(nome) {
    const principal = nome.trim().split(/\s+·\s+/u)[0].replace(/^Personagem\s+(?=Etapa\s+\d)/iu, '');
    if (Array.from(principal).length <= limiteAutomatico) return principal;
    const palavras = principal.split(/\s+/u);
    const ultima = palavras.at(-1);
    if (palavras.length === 1) return cortar(principal, limiteAutomatico - 1) + '…';
    if (/^\d{1,4}$/u.test(ultima)) {
        return cortar(palavras[0], limiteAutomatico - ultima.length - 1) + ' ' + ultima;
    }
    if (/^(Baú|Porta|Armadilha)$/iu.test(palavras[0])) return palavras[0];
    if (Array.from(ultima).length <= limiteAutomatico - 3) return cortar(palavras[0], 1) + '. ' + ultima;
    return cortar(palavras[0], limiteAutomatico - 1) + '…';
}

export function rotulosCurtos(pinos) {
    const rotulos = new Map();
    const usados = new Set();
    for (const pino of pinos) {
        const base = pino.nome_mapa || abreviar(pino.nome);
        let rotulo = base;
        let contador = 1;
        while (usados.has(rotulo.toLocaleLowerCase('pt-BR'))) {
            const sufixo = ' ' + (++contador);
            rotulo = cortar(base, 18 - sufixo.length) + sufixo;
        }
        usados.add(rotulo.toLocaleLowerCase('pt-BR'));
        rotulos.set(pino.id, rotulo);
    }
    return rotulos;
}

export function siglaNoMapa(rotulo) {
    const partes = rotulo.split(/\s+/u);
    const ultima = partes.at(-1);
    if (partes.length > 1 && /^\d{1,3}$/u.test(ultima)) return (cortar(partes[0], 1) + ultima).toUpperCase();
    return partes.slice(0, 2).map(parte => cortar(parte, 1)).join('').toUpperCase();
}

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
