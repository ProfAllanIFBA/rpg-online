import { no } from './rpg9-ui.js?v=7';

const notacaoDePA = 'PA antes dos parênteses: custo base · (n): por turno · (∞): sem teto próprio · (n*): conforme a regra · (n!): n cargas';
const notacaoDoDado = '1d: natural · 1d*: valor da faixa I, II ou III';
const legenda = new Map([
    ['◆','Custo'], ['◎','Alvo ou área'], ['◷','Duração'], ['↻','A cada avanço de turno'],
    ['×','Limite de usos'], ['↪','Reação']
]);

export function linhaComSimbolo(simbolo, texto, tag = 'small') {
    const linha = no(tag, null, 'rpg9-regra-simbolo');
    const icone = no('span',simbolo);
    icone.setAttribute('role','img');
    icone.setAttribute('aria-label',legenda.get(simbolo));
    linha.append(icone, ' '+texto);
    return linha;
}

export function legendaImpressa() {
    return [...legenda].map(([s,l]) => s+' '+l).join(' · ') + ' · ' + notacaoDoDado + ' · ' + notacaoDePA;
}

export function legendaDaCarta() {
    const bloco = no('details', null, 'rpg9-categoria');
    bloco.append(no('summary','Legenda dos símbolos'));
    const texto=no('p');
    for (const [simbolo,nome] of legenda) texto.append(linhaComSimbolo(simbolo,nome,'span'),' · ');
    texto.lastChild.remove();
    bloco.append(texto,no('small','T = turno. Inst. = imediato. ∞ = até o mestre encerrar.'),no('small',notacaoDoDado), no('small', notacaoDePA));
    return bloco;
}

export function consumoPorUso(carta) {
    const uso = carta.uso ?? {};
    return uso.consumo ?? (uso.cargas || uso.destino === 'consumir' ? 1 : 0);
}

export function tetosDaCarta(carta) {
    return {
        maxTurno: carta.limite_uso === 'turno' ? 1 : carta.max_usos_turno,
        maxCena: carta.limite_uso === 'cena' ? 1 : carta.max_usos_cena
    };
}

export function paDaCarta(carta, estoque) {
    if (carta.pa == null) return '';
    if (carta.tipo === 'Proteção' && carta.pa > 0) return carta.pa + ' PA reservados';
    const { maxTurno, maxCena } = tetosDaCarta(carta);
    const recarga = carta.uso?.recarga;
    const consumo = consumoPorUso(carta);
    const quantidade = estoque?.quantidade;
    const limite = maxTurno != null ? maxTurno
        : maxCena != null ? maxCena + '*'
        : recarga ? '1*'
        : consumo ? (carta.uso?.cargas && Number.isInteger(quantidade) && quantidade > 0 ? quantidade + '!' : '')
        : ['monte','descarte'].includes(carta.uso?.destino) ? '' : '∞';
    return carta.pa + ' PA' + (limite === '' ? '' : ' (' + limite + ')');
}

export function custoDaCarta(carta) {
    const custo = carta.uso?.custo ?? {};
    const consumo = consumoPorUso(carta);
    const [singular, plural] = carta.uso?.cargas ? ['carga', 'cargas']
        : carta.uso?.destino === 'consumir' ? ['dose', 'doses'] : ['dose ou carga', 'doses ou cargas'];
    return [paDaCarta(carta), ...['FV','FM','FE'].filter(k => custo[k]).map(k => custo[k]+' '+k),
        consumo ? consumo + ' ' + (consumo === 1 ? singular : plural) + ' por uso' : '']
        .filter(Boolean).join(' · ');
}

export function ajustesComSinal(ajustes = {}) {
    return Object.entries(ajustes).map(([sigla,valor]) => (valor<0?'−':'+')+Math.abs(valor)+' '+sigla).join(' · ');
}

export function limitesDaCarta(carta) {
    const { maxTurno, maxCena } = tetosDaCarta(carta);
    return [maxTurno != null && maxTurno + '×/T', maxCena != null && maxCena + '×/cena'].filter(Boolean).join(' · ');
}

export function duracaoDaCarta(carta) {
    const c = carta.uso?.consequencia;
    const rotulo = carta.duracao?.trim();
    if (c?.duracao_unidade && c.duracao) {
        const siglas = { minutos: 'min', horas: 'h', dias: 'd', turnos: 'T' };
        return c.duracao + siglas[c.duracao_unidade];
    }
    if (rotulo) {
        return rotulo.replace(/^(\d+)\s*(?:t|turnos?)$/i,'$1T')
            .replace(/^(\d+)\s*(?:minutos?|min)$/i,'$1min')
            .replace(/^(\d+)\s*(?:horas?|h)$/i,'$1h')
            .replace(/^imediat[oa]$/i,'inst.')
            .replace(/^até (?:o )?mestre encerrar$/i,'∞');
    }
    if (c?.duracao) return c.duracao+'T';
    if (c?.ajustes?.modificador || c?.ajustes?.por_turno) return '∞';
    if (c?.ajustes?.imediato || (c?.reserva_dano && !c.titulo && !c.texto)) return 'inst.';
    return '';
}

export function detalhesComSimbolos(carta) {
    const duracao = duracaoDaCarta(carta);
    return [carta.alvo && linhaComSimbolo('◎',carta.alvo), duracao && linhaComSimbolo('◷',duracao)].filter(Boolean);
}

export function reacaoDaCarta(carta) {
    const u = carta.uso ?? {}, a = u.aparar;
    if (a) {
        const base = a.pa ?? 0;
        const custo = a.progressivo ? (base === 0 ? '0, 1, 2, 4… PA por defesa com carta no turno'
            : base+' PA base, dobra a cada defesa com carta no turno') : base+' PA';
        const modo = (a.bloqueio ?? carta.tipo === 'Proteção') ? 'Bloquear' : 'Aparar';
        return linhaComSimbolo('↪', modo + ' · 1d + '+a.atributo+
            (a.bonus ? ' '+(a.bonus<0?'−':'+')+' '+Math.abs(a.bonus) : '')+' · ◆ '+custo);
    }
    if (u.reacao) return linhaComSimbolo('↪','Com autorização do mestre');
    return null;
}
