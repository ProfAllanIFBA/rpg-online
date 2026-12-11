import { no } from './rpg9-ui.js?v=7';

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
    return [...legenda].map(([s,l]) => s+' '+l).join(' · ') + ' · ' + notacaoDoDado;
}

export function legendaDaCarta() {
    const bloco = no('details', null, 'rpg9-categoria');
    bloco.append(no('summary','Legenda dos símbolos'));
    const texto=no('p');
    for (const [simbolo,nome] of legenda) texto.append(linhaComSimbolo(simbolo,nome,'span'),' · ');
    texto.lastChild.remove();
    bloco.append(texto,no('small','T = turno. Inst. = imediato. ∞ = até o mestre encerrar.'),no('small',notacaoDoDado));
    return bloco;
}

export function custoDaCarta(carta) {
    const u = carta.uso ?? {};
    return [carta.pa != null && carta.pa + ' PA' + (carta.tipo==='Proteção' && carta.pa>0 ? ' reservado' : ''),
        ...['FV','FM','FE'].filter(k => u.custo?.[k]).map(k => u.custo[k]+' '+k),
        u.destino==='consumir' ? '1 dose' : u.cargas ? '1 carga' : ''].filter(Boolean).join(' · ');
}

export function ajustesComSinal(ajustes = {}) {
    return Object.entries(ajustes).map(([sigla,valor]) => (valor<0?'−':'+')+Math.abs(valor)+' '+sigla).join(' · ');
}

export function limitesDaCarta(carta) {
    return [
        carta.limite_uso==='turno' ? '1×/T' : carta.max_usos_turno && carta.max_usos_turno+'×/T',
        carta.limite_uso==='cena' ? '1×/cena' : carta.max_usos_cena && carta.max_usos_cena+'×/cena'
    ].filter(Boolean).join(' · ');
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
        return linhaComSimbolo('↪', 'Aparar · 1d + '+a.atributo+
            (a.bonus ? ' '+(a.bonus<0?'−':'+')+' '+Math.abs(a.bonus) : '')+' · ◆ '+custo);
    }
    if (u.reacao) return linhaComSimbolo('↪','Com autorização do mestre');
    return null;
}
