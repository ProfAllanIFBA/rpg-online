import { calcularUso } from './rpg9-jogadas.js?v=40';
import { custoDeAparo } from './rpg9-aventura.js?v=23';
import { atributos, botao, campo, entrada, grupo, no, saldoPa, seletor } from './rpg9-ui.js?v=8';
import { motivoRestricao } from './rpg9-condicoes.js?v=6';
import { textoComEfeitos } from './rpg9-efeitos.js?v=12';

function dados(mesa, p, origem) {
    return { origem, id: p.id, versao: p.avulsa?.versao ?? null,
        cena_id: mesa.cenaId, sessao_id: mesa.estado.sessao_ativa_id ?? null };
}

function atributosDaFicha(ficha) {
    return atributos.filter(([k]) => (ficha?.atuais?.[k] ?? ficha?.atributos?.[k]) != null);
}

export function iniciarResistencia(mesa, p, origem) {
    const ficha = mesa.estado.fichas.find(f => f.id === (p.alvo_id ?? p.ficha_id));
    const previa = p.avulsa;
    const pedido = dados(mesa, p, origem);
    const rolar = botao(previa ? 'Rolar novamente com ' + previa.atributo : 'Resistência Avulsa', () => {
        const opcoes = atributosDaFicha(ficha);
        const inicial = previa?.atributo ?? p.atributo_defesa ?? p.atributo;
        const atributo = seletor(opcoes, opcoes.some(([k]) => k === inicial) ? inicial : opcoes[0]?.[0]);
        atributo.disabled = Boolean(previa);
        const ids = new Set([...(ficha.cartas ?? []), ...(ficha.acoes_basicas ?? [])]);
        const cartas = mesa.estado.cartas.filter(c => ids.has(c.id) && (!c.uso?.empunhar || ficha.estoque?.[c.id]?.empunhada));
        const opcoesCartas = cartas.map(c => {
            const usos = ficha.usos_cartas_turno?.[c.id] ?? 0;
            const parcial = calcularUso(mesa.estado.turnos_ativos, c, usos, ficha.usos_cartas_cena?.[c.id] ?? 0,
                ficha.usos_categorias_turno?.[c.categoria_id ?? c.tipo] ?? 0);
            const aparo = origem === 'defesa' && c.uso?.aparar;
            const pa = aparo ? custoDeAparo(aparo, ficha, mesa.estado.turnos_ativos) : c.tipo === 'Proteção' ? 0 : parcial.custo;
            const estoque = ficha.estoque?.[c.id];
            const motivo = motivoRestricao(ficha, 'defender', c, Boolean(aparo))
                || (pa > saldoPa(ficha) ? 'PA insuficientes' : '') || (estoque?.quantidade === 0 ? 'Sem estoque' : '')
                || (estoque?.estrutura === 0 ? 'Sem Estrutura' : '') || (c.recargas?.[ficha.id] > 0 ? 'Em recarga' : '');
            return { id: c.id, nome: c.nome + ' · ' + pa + ' PA' + (motivo ? ' · ' + motivo : ''), motivo };
        });
        const carta = seletor([['','Sem carta'], ...opcoesCartas.map(c => [c.id,c.nome])]);
        opcoesCartas.forEach((c,i) => { carta.options[i+1].disabled = Boolean(c.motivo); });
        const proposta = entrada('number', 0, { min: -9999, max: 9999, step: 1 });
        mesa.abrirFormulario('Resistência Avulsa · ' + ficha.nome, [
            no('p', p.titulo ?? p.atacante + ' · ' + p.carta), campo('Atributo', atributo),
            ...(previa ? [no('small', 'Carta da tentativa anterior · ' + (previa.carta ?? 'nenhuma'))] :
                [campo('Carta opcional', carta), campo('Ajuste proposto ao mestre', proposta)])
        ], 'Rolar d' + p.faces_dado, () => mesa.operar('rolar_avulsa', { ...pedido, atributo: atributo.value,
            carta_id: carta.value || null, proposta: proposta.valueAsNumber || 0 }));
    });
    const motivo = ficha?.condicao?.fora ? 'Fora de jogo' : motivoRestricao(ficha, origem === 'defesa' ? 'defender' : 'teste');
    rolar.disabled = !ficha || !p.na_cena || Boolean(motivo) || (!mesa.estado.mestre && mesa.estado.dados_bloqueados);
    if (motivo) rolar.title = motivo;
    return rolar;
}

function revisar(mesa, p, origem) {
    const pedido = dados(mesa, p, origem);
    const ficha = mesa.estado.fichas.find(f => f.id === (p.alvo_id ?? p.ficha_id));
    return grupo('rpg9-acoes',
        botao('Confirmar', b => mesa.executar(b, () => mesa.operar('validar_avulsa', pedido))),
        botao('Validar com ajuste', () => {
            const ajuste = entrada('number', 0, { required: true, min: -9999, max: 9999, step: 1 });
            const total = no('output');
            const mostrar = () => { total.value = 'Total corrigido · ' + (p.avulsa.total + (ajuste.valueAsNumber || 0)); };
            ajuste.addEventListener('input', mostrar);
            mostrar();
            mesa.abrirFormulario('Validar com ajuste', [no('p', 'Total original · ' + p.avulsa.total),
                campo('Ajuste do mestre', ajuste), total], 'Validar', () =>
                mesa.operar('validar_avulsa', { ...pedido, ajuste: ajuste.valueAsNumber }));
        }),
        botao('Refazer', () => {
            const atributo = seletor(atributosDaFicha(ficha), p.avulsa.atributo);
            mesa.abrirFormulario('Refazer resistência', [campo('Atributo correto', atributo)], 'Solicitar nova rolagem',
                () => mesa.operar('refazer_avulsa', { ...pedido, atributo: atributo.value }));
        }));
}

export function controlesDaTentativa(mesa, p, origem) {
    if (!p.na_cena) return no('small', 'Alvo fora da cena');
    if (p.avulsa.estado === 'refazer') return (p.minha || p.pode_rolar) ? iniciarResistencia(mesa,p,origem) :
        no('small', 'Nova rolagem solicitada · ' + p.avulsa.atributo);
    return mesa.estado.mestre ? revisar(mesa,p,origem) : no('small', 'Aguardando validação do mestre');
}

export function mensagemDeJogo(mesa, destino, texto, id, consulta) {
    const [resumo, ...detalhes] = texto.split('\nDetalhes da jogada\n');
    textoComEfeitos(mesa, destino, resumo);
    if (detalhes.length) {
        const detalhesDaJogada = no('details');
        detalhesDaJogada.append(no('summary', 'Detalhes da jogada'));
        textoComEfeitos(mesa, detalhesDaJogada, detalhes.join('\n'));
        destino.append(detalhesDaJogada);
    }
    const referencia = mesa.estado.cartas_no_chat?.[id];
    if (referencia) {
        const reveladas = (mesa.estado.cartas_em_jogo ?? []).filter(c => c.ficha_id === referencia.ficha_id);
        const cartas = [...new Set(referencia.cartas)].map(id => reveladas.find(c => c.carta_id === id)).filter(Boolean);
        if (cartas.length) destino.append(grupo('rpg9-miniaturas', ...cartas.map(c =>
            mesa.sistema.miniaturaCarta(mesa, c, { reveladaPor: referencia.ficha_id }))));
    }
    if (consulta || mesa.estado.pode_agir_cena === false) return;
    for (const [origem, lista] of [['defesa',mesa.estado.defesas_pendentes],['resistencia',mesa.estado.testes_pendentes]]) {
        const p = lista?.find(p => p.avulsa?.evento === id);
        if (p) destino.append(controlesDaTentativa(mesa,p,origem));
    }
}
