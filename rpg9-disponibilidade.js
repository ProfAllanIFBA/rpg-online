import { consumoPorUso, paDaCarta, tetosDaCarta } from './rpg9-simbolos.js?v=6';
import { saldoPa, reservaPa } from './rpg9-ui.js?v=8';
import { motivoRestricao } from './rpg9-condicoes.js?v=7';
import { custoDeAparo } from './rpg9-aventura.js?v=28';

export function categoria(c) {
    return c.categoria_id ?? ({ Arma: 'arma', 'Proteção': 'protecao', Magia: 'magia',
        Armadilha: 'armadilha', Item: 'item', 'Técnica': 'tecnica' })[c.tipo] ?? 'outro';
}

export function habilidades(e, f) {
    return (e.estruturas ?? []).filter(m => [f.raca_id, f.arquetipo_id, ...(f.modelos_adquiridos ?? [])].includes(m.id)).flatMap(m => m.habilidades);
}

export function acervo(e, f) {
    const ids = new Set([...(f.mao ?? []), ...(f.cartas ?? []), ...(f.acoes_basicas ?? [])]);
    return [...habilidades(e, f), ...e.cartas.filter(c => ids.has(c.id) && !f.descarte?.includes(c.id))];
}

export function calcularUso(contaTurnos, carta, usos, usosCena, usosCategoria) {
    const modo = carta.limite_uso ?? (carta.pa === 0 ? 'livre' : 'repetir');
    const { maxTurno: tetoTurno, maxCena } = tetosDaCarta(carta);
    const maxTurno = contaTurnos ? tetoTurno : null;
    const limite = (maxTurno != null && usos >= maxTurno ? 'neste turno' : '')
        || (maxCena != null && usosCena >= maxCena ? 'nesta cena' : '');
    const multiplicador = contaTurnos && modo !== 'livre' && usosCategoria > 0 ? 2n ** BigInt(Math.min(usosCategoria, 31)) : 1n;
    const custo = contaTurnos
        ? (multiplicador > 1n ? BigInt(Math.max(1, carta.pa ?? 0)) * multiplicador : BigInt(carta.pa ?? 0))
        : 0n;
    return { custo, limite, maxTurno, maxCena, multiplicador };
}

export function estadoDoExemplar(carta, estoque) {
    const consumo = consumoPorUso(carta);
    const estrutura = carta.uso?.estrutura;
    const estoqueCompacto = consumo && estoque ? paDaCarta(carta, estoque) : '';
    return [
        estoqueCompacto.endsWith('!)') && estoqueCompacto + ' neste exemplar',
        consumo && (estoque?.quantidade ?? 0) + ' dose(s) ou carga(s) · ' + consumo + ' por uso',
        estrutura && 'Estrutura ' + (estoque?.estrutura ?? estrutura) + '/' + estrutura
    ].filter(Boolean).join(' · ');
}

// A barra, a ficha e a reação partilham o mesmo cálculo. O servidor valida o gasto.
export function disponibilidade(e, f, c, modo = 'usar', pessoa) {
    const reacao = modo !== 'usar';
    const aparo = modo === 'defesa' && c.uso?.aparar;
    const reserva = reservaPa(c);
    const turnos = e.turnos_ativos !== false;
    const estoque = f.estoque?.[c.id];
    const usos = f.usos_cartas_turno?.[c.id] ?? 0;
    const cena = f.usos_cartas_cena?.[c.id] ?? 0;
    const regra = aparo || (reacao && reserva) ? { ...c, limite_uso: 'livre' } : c;
    const uso = calcularUso(turnos, regra, usos, cena === true ? Math.max(1, usos) : cena,
        f.usos_categorias_turno?.[categoria(c)] ?? 0);
    const pa = aparo ? custoDeAparo(aparo, f, turnos) : reserva && reacao ? 0 : uso.custo;
    const custos = Object.entries(aparo ? {} : c.uso?.custo ?? {});
    const falta = custos.find(([k,v]) => (f.forcas?.[k]?.atual ?? -1) < v);
    const porPessoa = c.uso?.recarga === 'pessoa_dia';
    const minutos = c.recargas?.[porPessoa && !reacao ? pessoa : f.id];
    const motivo = (f.condicao?.fora && 'Fora de jogo')
        || (f.tipo === 'jogador' && f.formacao_confirmada === false && 'Formação pendente')
        || (e.pode_agir_cena === false && 'Cena em consulta')
        || (!e.mestre && (reacao ? e.dados_bloqueados : !e.dado_livre || (e.vez && e.vez !== e.eu)) && 'Aguarde liberação')
        || motivoRestricao(f, reacao ? 'defender' : 'usar', c, Boolean(aparo))
        || (estoque?.preparo && 'Preparo · ' + estoque.preparo + ' turno(s)')
        || (c.uso?.empunhar && !estoque?.empunhada && 'Precisa equipar')
        || (estoque?.estrutura === 0 && 'Sem Estrutura')
        || (c.uso?.desgaste === 'faixas' && c.faixas?.[1] <= estoque?.desgaste && 'Precisa de reparo')
        || ((estoque?.quantidade === 0 || (!aparo && consumoPorUso(c) > (estoque?.quantidade ?? 0))) && 'Doses ou cargas insuficientes')
        || (f.tipo === 'jogador' && !c.basica && f.nivel < (c.uso?.nivel_minimo ?? 1) && 'Nível insuficiente')
        || (!c.basica && estoque && !f.cartas.includes(c.id) && 'Carta indisponível')
        || (!reacao && reserva && 'Proteção · ' + reserva + ' PA reservados')
        || (!aparo && turnos && c.pa == null && 'PA a definir')
        || (minutos > 0 && 'Recarga em ' + minutos + ' min de jogo')
        || (uso.limite && 'Limite atingido ' + uso.limite)
        || (pa > saldoPa(f) && 'PA insuficientes')
        || (falta && falta[0] + ' insuficiente') || '';
    const texto = [turnos ? (c.pa != null || aparo ? pa + ' PA' : '') : 'Sem contagem de PA',
        ...custos.map(([k,v]) => v + ' ' + k), estadoDoExemplar(c, estoque),
        uso.maxTurno != null && usos + '/' + uso.maxTurno + ' no turno',
        uso.maxCena != null && Number(cena) + '/' + uso.maxCena + ' na cena',
        porPessoa && !pessoa && !reacao && 'Por pessoa/dia', motivo].filter(Boolean).join(' · ');
    return { ...uso, pa, motivo, texto };
}
