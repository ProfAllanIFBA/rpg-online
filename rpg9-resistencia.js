import { acervo, disponibilidade } from './rpg9-disponibilidade.js?v=18';
import { atributos, botao, campo, entrada, grupo, no, seletor } from './rpg9-ui.js?v=8';
import { motivoRestricao } from './rpg9-condicoes.js?v=7';
import { textoComEfeitos } from './rpg9-efeitos.js?v=15';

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
    const rolar = botao(previa ? 'Rolar novamente com ' + previa.atributo : 'Resposta aberta', () => {
        const opcoes = atributosDaFicha(ficha);
        const inicial = previa?.atributo ?? p.atributo_defesa ?? p.atributo;
        const atributo = seletor(opcoes, opcoes.some(([k]) => k === inicial) ? inicial : opcoes[0]?.[0]);
        atributo.disabled = Boolean(previa);
        const descricao = entrada('textarea', '', { rows: 2, maxLength: 240 });
        const opcoesCartas = acervo(mesa.estado, ficha).map(c => {
            const { texto, motivo } = disponibilidade(mesa.estado, ficha, c, origem);
            return { id: c.id, nome: c.nome + ' · ' + texto, motivo };
        });
        const carta = seletor([['','Sem carta'], ...opcoesCartas.map(c => [c.id,c.nome])]);
        opcoesCartas.forEach((c,i) => { carta.options[i+1].disabled = Boolean(c.motivo); });
        const proposta = entrada('number', 0, { min: -9999, max: 9999, step: 1 });
        const { formulario, enviar } = mesa.abrirFormulario('Resistência Avulsa · ' + ficha.nome, [
            no('p', p.titulo ?? (p.atacante ?? 'Origem reservada') + ' · ' + (p.carta ?? 'Ação reservada')), campo('Atributo', atributo),
            ...(previa ? [no('small', 'Carta da tentativa anterior · ' + (previa.carta ?? 'nenhuma'))] :
                [campo('Carta ou habilidade opcional', carta, 'O uso é cobrado ao rolar. Refazer não cobra novamente.'),
                    campo('Descreva a reação ao mestre', descricao), campo('Ajuste proposto ao mestre', proposta)])
        ], 'Rolar d' + p.faces_dado, () => mesa.operar('rolar_avulsa', { ...pedido, atributo: atributo.value,
            descricao: descricao.value.trim(), carta_id: carta.value || null, proposta: proposta.valueAsNumber || 0 }));
        formulario.addEventListener('mesa:estado', () => {
            if (enviar.disabled) return;
            const e = mesa.estado;
            const lista = origem === 'defesa' ? e.defesas_pendentes : e.testes_pendentes;
            const atual = lista?.find(x => x.id === p.id);
            const f = e.fichas.find(x => x.id === ficha.id);
            const cartas = new Map(f ? acervo(e, f).map(c => [c.id, c]) : []);
            const mudou = !atual?.na_cena || (atual.avulsa?.versao ?? null) !== pedido.versao
                || !f || f.revisao !== ficha.revisao || e.pode_agir_cena === false
                || !(atual.minha || atual.pode_rolar || (mesa.hibrido49 && e.mestre))
                || (!e.mestre && e.dados_bloqueados) || opcoesCartas.some(op => {
                    const c = cartas.get(op.id);
                    return !c || op.nome !== c.nome + ' · ' + disponibilidade(e, f, c, origem).texto;
                });
            if (mudou) {
                enviar.disabled = true;
                const aviso = no('small', 'A pendência ou as opções de resposta mudaram. Confira a fila antes de rolar.');
                aviso.setAttribute('role', 'alert');
                formulario.prepend(aviso);
            }
        });
    });
    const motivo = ficha?.condicao?.fora ? 'Fora de jogo' : motivoRestricao(ficha, origem === 'defesa' ? 'defender' : 'teste');
    rolar.disabled = !ficha || !p.na_cena || Boolean(motivo) || (!mesa.estado.mestre && mesa.estado.dados_bloqueados);
    if (rolar.disabled) rolar.title = motivo || 'Rolagem indisponível nesta cena';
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
    if (p.avulsa.estado === 'refazer') return (p.minha || p.pode_rolar || (mesa.hibrido49 && mesa.estado.mestre)) ? iniciarResistencia(mesa,p,origem) :
        no('small', 'Nova rolagem solicitada · ' + p.avulsa.atributo);
    const a = p.avulsa;
    return grupo('rpg9-pilha', no('small', [a.atributo, 'd' + a.faces_dado + ' → ' + a.dado,
        a.carta ?? 'Sem carta', 'Ajuste proposto ' + a.proposta, a.descricao].filter(Boolean).join(' · ')),
        mesa.estado.mestre ? revisar(mesa,p,origem) : no('small', 'Aguardando validação do mestre'));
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
