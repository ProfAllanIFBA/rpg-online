import { nivelVisivel } from './rpg9-automacao.js?v=1';
import { botao, campo, entrada, grupo, marcar, no, seletor } from './rpg9-ui.js?v=8';

function local(mesa, ficha) {
    return { ficha_id: ficha.id, cena_id: mesa.cenaId, sessao_id: mesa.estado.sessao_ativa_id ?? null };
}

export function configurarComportamento(mesa, ficha, salvar) {
    const dados = local(mesa, ficha);
    const perfil = ficha.comportamento;
    const ativo = marcar('Sugerir ações na cena', '', perfil?.ativo ?? true);
    const defesa = marcar('Sugerir defesa com dado ao receber ataque', '', perfil?.defesa ?? false);
    const disponiveis = new Set([...(ficha.mao??[]), ...(salvar?(ficha.monte??[]):[]), ...(ficha.acoes_basicas??[]), ...(perfil?.regras ?? []).map(r => r.carta_id)]);
    const cartas = mesa.estado.cartas.filter(c => disponiveis.has(c.id))
        .map(c => [c.id, c.nome]);
    for (const m of mesa.estado.estruturas ?? []) {
        if ([ficha.raca_id, ficha.arquetipo_id, ...(ficha.modelos_adquiridos ?? [])].includes(m.id)) {
            cartas.push(...m.habilidades.map(h => [h.id, h.nome + ' · ' + m.nome]));
        }
    }
    const linhas = grupo('rpg9-pilha');
    const regras = new Map();
    function adicionar(regra = {}) {
        const alternativas = cartas.some(([id]) => id === regra.carta_id) || !regra.carta_id
            ? cartas : [...cartas, [regra.carta_id, 'Carta indisponível']];
        const carta = seletor(alternativas, regra.carta_id);
        const reserva = seletor([['', 'Sempre'], ...['FV','FM','FE'].map(r => [r,r])], regra.reserva);
        const comparacao = seletor([['abaixo','Abaixo de'],['acima','Acima de']], regra.comparacao);
        const limiar = entrada('number', regra.limiar ?? 1, { min: -99999, max: 99999, step: 1 });
        const condicao = grupo('rpg9-linha', campo('Comparação', comparacao), campo('Limiar', limiar));
        const mostrarLimiar = () => { condicao.hidden = !reserva.value; limiar.required = Boolean(reserva.value); };
        reserva.addEventListener('change', mostrarLimiar);
        mostrarLimiar();
        const linha = grupo('rpg9-bloco', campo('Ação', carta), campo('Reserva atual', reserva), condicao,
            botao('Remover ação', () => { regras.delete(linha); linha.remove(); }));
        regras.set(linha, () => ({ carta_id: carta.value, ...(reserva.value && {
            reserva: reserva.value, comparacao: comparacao.value, limiar: limiar.valueAsNumber
        }) }));
        linhas.append(linha);
    }
    for (const regra of perfil?.regras ?? []) adicionar(regra);
    const incluir = botao('Adicionar ação', () => adicionar());
    incluir.disabled = !cartas.length;
    mesa.abrirFormulario('Comportamento · ' + ficha.nome, [ativo, defesa, linhas, incluir,
        no('small','O mestre confirma cada uso. Quando uma condição é satisfeita, o sorteio prioriza as ações com condição.')],
    'Salvar comportamento', () => (salvar??(d=>mesa.operar('configurar_npc',d)))({
        ...dados, revisao: ficha.revisao, ativo: ativo.querySelector('input').checked,
        defesa: defesa.querySelector('input').checked, regras: [...regras.values()].map(ler => ler())
    }));
}

function controlesDaSugestao(mesa, resultado) {
    const { contexto, opcoes, recusas } = resultado;
    if (!opcoes.length) return no('p', recusas.length
        ? 'Nenhuma ação disponível. ' + [...new Set(recusas.map(r => r.motivo))].join(' ')
        : 'Adicione uma ação ao comportamento deste NPC.');
    const carta = seletor(opcoes.map(o => [o.carta_id, o.nome + ' · ' + o.pa + ' PA']));
    const destino = grupo('rpg9-pilha');
    const motivo = no('small');
    let alvo;
    const escolhida = () => opcoes.find(o => o.carta_id === carta.value);
    function atualizarAlvos() {
        const { alvos, regra } = escolhida();
        motivo.textContent = regra.reserva ? regra.reserva + ' atual ' + contexto.forcas[regra.reserva].atual
            + ' · ' + regra.comparacao + ' de ' + regra.limiar : 'Ação sem condição de reserva.';
        alvo = seletor(alvos.map(a => [a.id,a.nome]), alvos[Math.floor(Math.random()*alvos.length)]?.id);
        destino.replaceChildren(...(alvos.length ? [campo('Alvo sugerido', alvo)] : []));
    }
    carta.addEventListener('change', atualizarAlvos);
    atualizarAlvos();
    return grupo('rpg9-bloco', campo('Ação sugerida', carta), motivo, destino,
        botao('Confirmar sugestão', b => mesa.executar(b, async () => {
            const o = escolhida();
            const a = o.alvos.find(item => item.id === alvo.value);
            await mesa.operar('confirmar_npc', { ...contexto, contexto, carta_id: o.carta_id,
                revisao_carta: o.revisao, pa: o.pa, alvo_id: a?.id, revisao_alvo: a?.revisao });
        }), 'rpg9-primario'));
}

export function painelNpcs(mesa) {
    const elemento = no('section', null, 'rpg9-pilha');
    let estadoAnterior, cenaAnterior, selecionado, geracao = 0;
    function atualizar(forcar = false) {
        if (!forcar && estadoAnterior === mesa.estado && cenaAnterior === mesa.cenaId) return;
        estadoAnterior = mesa.estado;
        cenaAnterior = mesa.cenaId;
        const pedido = ++geracao;
        const fichas = mesa.estado.fichas.filter(f => f.tipo === 'npc' && f.na_cena);
        elemento.hidden = !mesa.estado.mestre || !fichas.length || mesa.estado.pode_agir_cena === false;
        elemento.replaceChildren();
        if (elemento.hidden) return;
        const ficha = fichas.find(f => f.id === selecionado) ?? fichas.find(f => f.comportamento?.ativo) ?? fichas[0];
        const npc = seletor(fichas.map(f => [f.id,f.nome]), ficha.id);
        npc.addEventListener('change', () => { selecionado = npc.value; atualizar(true); });
        const comandos = grupo('rpg9-acoes', botao('Configurar comportamento', () => configurarComportamento(mesa,ficha)));
        elemento.append(no('h3','Comportamento de NPCs'), campo('NPC da cena', npc), comandos);
        if (!ficha.comportamento?.ativo) return;
        selecionado = ficha.id;
        const dados = local(mesa,ficha);
        comandos.append(botao('Desativar', b => mesa.executar(b, () => mesa.operar('configurar_npc', {
            ...dados, ...ficha.comportamento, revisao: ficha.revisao, ativo: false
        }))), botao('Nova sugestão', () => atualizar(true)));
        const politica = mesa.estado.automacao;
        const niveis = ficha.comportamento.regras.map(r =>
            nivelVisivel(politica?.regras ?? {},mesa.cenaId,'npc',r.carta_id));
        const sugestao = no('div','Consultando ações disponíveis…');
        if (niveis.includes('maximo')) {
            const pedidoAtuacao = { ...dados, revisao:ficha.revisao, turno:mesa.estado.turno, politica:politica.revisao };
            comandos.prepend(botao('Executar comportamento', b => mesa.executar(b, async () => {
                const r = await mesa.operar('automacao_npc', pedidoAtuacao);
                if (r.arbitrar) {
                    mesa.informar('Confira a regra do NPC e escolha a ação ou o alvo na sugestão.');
                    atualizar(true);
                }
            }), 'rpg9-primario'));
        }
        sugestao.setAttribute('aria-live','polite');
        elemento.append(sugestao);
        if (niveis.length && niveis.every(n => n === 'manual') && !forcar) {
            sugestao.textContent = 'Manual · escolha a ação na ficha ou solicite uma sugestão.';
            return;
        }
        if (niveis.length && niveis.every(n => n === 'maximo') && !forcar) {
            sugestao.textContent = 'Máximo · uma atuação por comando. Para intervir antes, peça uma sugestão.';
            return;
        }
        mesa.rpc('rpg9_operar',{ p_acao: 'sugerir_npc', p_dados: dados }).then(r => {
            if (pedido === geracao) sugestao.replaceChildren(controlesDaSugestao(mesa,r));
        }).catch(e => { if (pedido === geracao) sugestao.textContent = e.message; });
    }
    return { elemento, atualizar };
}

