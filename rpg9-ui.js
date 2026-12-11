export const atributos = [
    ['F', 'Força'], ['A', 'Agilidade'], ['V', 'Vigor'],
    ['I', 'Intelecto'], ['P', 'Percepção'], ['D', 'Determinação'],
    ['E', 'Essência'], ['C', 'Carisma'], ['S', 'Sorte']
];

export const reservas = [
    ['FV', 'Força Vital', ['F', 'A', 'V']],
    ['FM', 'Força Mental', ['I', 'P', 'D']],
    ['FE', 'Força Espiritual', ['E', 'C', 'S']]
];

export function no(tag, texto, classe) {
    const elemento = document.createElement(tag);
    if (texto != null) elemento.textContent = texto;
    if (classe) elemento.className = classe;
    return elemento;
}

export function botao(texto, agir, classe = 'rpg9-secundario') {
    const elemento = no('button', texto, classe);
    elemento.type = 'button';
    elemento.addEventListener('click', () => agir(elemento));
    return elemento;
}

export function entrada(tipo, valor, opcoes = {}) {
    const elemento = no(tipo === 'textarea' ? tipo : 'input');
    if (tipo !== 'textarea') elemento.type = tipo;
    elemento.value = valor ?? '';
    Object.assign(elemento, opcoes);
    return elemento;
}

export function seletor(opcoes, valor) {
    const elemento = no('select');
    for (const [chave, texto] of opcoes) {
        elemento.add(new Option(texto, chave));
    }
    if (valor != null) elemento.value = valor;
    return elemento;
}

export function campo(rotulo, controle, ajuda) {
    const grupo = no('label', null, 'rpg9-campo');
    controle.setAttribute('aria-label', rotulo);
    grupo.append(no('span', rotulo), controle);
    if (ajuda) grupo.append(no('small', ajuda));
    return grupo;
}

export function marcar(rotulo, valor, marcado) {
    const controle = entrada('checkbox', valor, { checked: marcado });
    const grupo = no('label', null, 'rpg9-checkbox');
    grupo.append(controle, no('span', rotulo));
    return grupo;
}

export function numero(controle) {
    return controle.value === '' ? null : controle.valueAsNumber;
}

export function grupo(classe, ...itens) {
    const elemento = no('div', null, classe);
    elemento.append(...itens);
    return elemento;
}

export function textoVazio(texto) {
    return no('p', texto, 'rpg9-suave');
}

export function sinal(valor) {
    return valor < 0 ? '− ' + Math.abs(valor) : '+ ' + valor;
}

export function seletorAtributo(valor, opcional = false) {
    const opcoes = atributos.map(([letra, nome]) => [letra, letra + ' · ' + nome]);
    if (opcional) opcoes.unshift(['', 'Nenhum']);
    return seletor(opcoes, valor);
}

export function saldoPa(ficha) {
    return Math.max(0, ficha.pa + (ficha.pa_ajuste ?? 0) - (ficha.pa_reservado ?? 0));
}

export function paPorTurno(ficha) {
    return Math.max(0, ficha.pa_turno + (ficha.pa_ajuste ?? 0));
}

export function reservaPa(carta) {
    return carta.tipo === 'Proteção' ? carta.pa ?? 0 : 0;
}

export const limitesDeUso = [
    ['repetir', 'Repetir (custo progressivo)'],
    ['turno', 'Uma vez por turno'],
    ['cena', 'Uma vez por cena'],
    ['livre', 'Livre (mesmo custo a cada uso)']
];

export function modificadoresDaCarta(atributo, bonus, nivel) {
    return (atributo ? ' + ' + atributo + ' atual' : '')
        + (bonus ? ' ' + sinal(bonus) : '')
        + (nivel ? ' + nível' : '');
}

export function formulaDeAcerto(carta) {
    return carta.rolar_acerto
        ? '1d' + modificadoresDaCarta(carta.atributo_acerto, carta.bonus_acerto, carta.nivel_acerto)
        : '';
}

export function rotuloDoEfeito(carta) {
    if (carta.resultado_efeito === 'dano') return 'Dano';
    if (carta.resultado_efeito === 'efeito') return 'Efeito';
    return carta.tipo === 'Arma' ? 'Dano' : 'Potência';
}

export function formulaDeEfeito(carta) {
    return carta.faixas
        ? '1d*' + modificadoresDaCarta(carta.atributo, carta.bonus_efeito, carta.nivel_efeito)
            + ' · ' + ['I', 'II', 'III'].map((faixa, i) => faixa + ': ' + carta.faixas[i]).join(' | ')
        : '';
}
