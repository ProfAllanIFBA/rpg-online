import { botao, campo, entrada, grupo, marcar, no, numero, seletor, seletorAtributo, sinal, textoVazio } from './rpg9-ui.js?v=2';

const modos = {
    nd: ['Teste contra ND', 'Igualar ou superar o ND basta.'],
    nd_acumulado: ['ND prolongado', 'Some o excedente sobre o ND. Igualar acrescenta zero. Um total abaixo do ND encerra a tentativa.'],
    disputa: ['Disputa simples', 'Quem toma a iniciativa precisa vencer por pelo menos 1. Empate favorece quem defende.'],
    disputa_acumulada: ['Disputa cumulativa', 'Some as margens positivas de quem tomou a iniciativa. Empate ou derrota encerra a tentativa.']
};

const nomesDecisao = { continuar: 'Continua', concluido: 'Concluído', encerrado: 'Encerrado' };
const ehDisputa = modo => modo === 'disputa' || modo === 'disputa_acumulada';
const temMeta = modo => modo === 'nd_acumulado' || modo === 'disputa_acumulada';
const dadosEtapa = teste => ({ teste_id: teste.id, etapa: teste.etapa });

export function resumirTeste(teste) {
    const partes = [modos[teste.modo][0]];
    if (teste.nd != null) partes.push('ND ' + teste.nd + (teste.meta != null ? '/' + teste.meta : ''));
    else if (teste.meta != null) partes.push('Meta +' + teste.meta);
    return partes.join(' · ');
}

function valorAtributo(ficha, sigla) {
    return ficha?.atuais[sigla] ?? ficha?.atributos[sigla] ?? null;
}

function camposBonus(obterFicha, atributoInicial, bonusInicial) {
    const atributo = seletorAtributo(atributoInicial ?? 'F');
    const bonus = entrada('number', bonusInicial ?? valorAtributo(obterFicha(), atributo.value) ?? 0, {
        required: true, min: -9999, max: 9999
    });
    const valorNaFicha = no('small');
    const atualizar = (sugerir) => {
        const valor = valorAtributo(obterFicha(), atributo.value);
        valorNaFicha.textContent = valor == null ? '' : 'Valor atual na ficha · ' + valor;
        if (sugerir) bonus.value = valor ?? 0;
    };
    atributo.addEventListener('change', () => atualizar(true));
    atualizar(false);
    const grupoAtributo = campo('Atributo', atributo);
    grupoAtributo.append(valorNaFicha);
    return {
        atributo, bonus, atualizar,
        elemento: grupo('rpg9-grade', grupoAtributo, campo('Bônus total', bonus, 'Inclua o atributo e os ajustes combinados.'))
    };
}

export function mostrarJogadas(mesa) {
    const { testes, mestre } = mesa.estado;
    const painel = no('section', null, 'rpg9-pilha');
    const cabecalho = grupo('rpg9-linha', no('h3', 'Testes da mesa'));
    if (mestre) cabecalho.append(botao('Criar teste', () => criarTeste(mesa), 'rpg9-primario'));
    painel.append(cabecalho, dadosAvulsos(mesa));
    const abertos = testes.filter(t => t.situacao === 'aberto');
    if (!abertos.length) painel.append(textoVazio(mestre ? 'Nenhum teste aberto.' : 'Quando o mestre escolher você para um teste, ele aparece aqui.'));
    for (const teste of abertos) painel.append(mostrarTeste(mesa, teste));

    const encerrados = testes.filter(t => t.situacao !== 'aberto');
    if (encerrados.length) {
        const historico = no('details', null, 'rpg9-teste-historico');
        historico.open = mesa.historicoAberto ?? !abertos.length;
        historico.addEventListener('toggle', () => { mesa.historicoAberto = historico.open; });
        historico.append(no('summary', 'Histórico de testes'),
            grupo('rpg9-pilha', ...encerrados.map(t => mostrarTeste(mesa, t))));
        painel.append(historico);
    }
    return painel;
}

export function dadosAvulsos(mesa) {
    const { mestre, dado_livre, vez, eu, fichas, cartas } = mesa.estado;
    const sessao_id = mesa.estado.sessao_ativa_id ?? null;
    const bloqueado = !mestre && (!dado_livre || Boolean(vez && vez !== eu));
    const cartaPorId = new Map(cartas.map(c => [c.id, c]));
    const candidatas = fichas.filter(f => (mestre || f.dono_id === eu) &&
        f.cartas.some(id => cartaPorId.get(id)?.faixas));
    const rolar = botao('Rolar d10 avulso', () => {
        const bonus = entrada('number', 0, { required: true, min: -9999, max: 9999 });
        mesa.abrirFormulario('Rolar 1d10', [campo('Bônus total', bonus)], 'Rolar d10',
            () => mesa.operar('rolar', { sessao_id, bonus: numero(bonus) }));
    });
    const dano = botao('Rolar dano ou potência', () => {
        const ficha = seletor(candidatas.map(f => [f.id, f.nome]));
        const carta = seletor([]);
        function atualizarCartas() {
            const personagem = candidatas.find(f => f.id === ficha.value);
            const opcoes = personagem.cartas.map(id => cartaPorId.get(id)).filter(c => c?.faixas);
            carta.replaceChildren(...opcoes.map(c => new Option(c.nome, c.id)));
        }
        ficha.addEventListener('change', atualizarCartas);
        atualizarCartas();
        mesa.abrirFormulario('Rolar dano ou potência', [
            campo('Ficha', ficha), campo('Carta com faixas', carta)
        ], 'Rolar d10', () => mesa.operar('rolar', { sessao_id, ficha_id: ficha.value, carta_id: carta.value }));
    });
    rolar.disabled = bloqueado;
    dano.disabled = bloqueado || !candidatas.length;
    const ajuda = bloqueado
        ? 'O d10 avulso e o dano aguardam a liberação do mestre.'
        : candidatas.length ? '' : 'Anexe uma carta com faixas à ficha para rolar dano ou potência.';
    return grupo('rpg9-pilha', grupo('rpg9-acoes', rolar, dano), ...(ajuda ? [no('small', ajuda)] : []));
}

export function criarTeste(mesa, { base, preparar = false } = {}) {
    const { jogadores, fichas } = mesa.estado;
    const sessao_id = mesa.estado.sessao_ativa_id ?? null;
    const titulo = entrada('text', base?.titulo ?? '', { maxLength: 200, required: preparar });
    const modo = seletor(Object.entries(modos).map(([chave, [nome]]) => [chave, nome]), base?.modo);
    const nd = entrada('number', base?.nd ?? 7, { required: true, min: -2147483648, max: 2147483647 });
    const meta = entrada('number', base?.meta ?? 5, { required: true, min: 1, max: 2147483647 });
    const ndCampo = campo('ND', nd);
    const metaCampo = campo('Meta de margem', meta);
    const selecao = no('fieldset');
    selecao.append(no('legend', 'Quem toma a iniciativa'));
    for (const jogador of jogadores) selecao.append(marcar(jogador.nome, jogador.id, false));

    const npcs = fichas.filter(f => f.tipo === 'npc');
    let defensorInicial = '';
    if (npcs.some(f => f.id === base?.npc_id)) defensorInicial = 'npc:' + base.npc_id;
    if (jogadores.some(j => j.id === base?.defensor_id)) defensorInicial = 'jogador:' + base.defensor_id;
    const oponente = seletor([
        ['', 'Escolha quem defende'],
        ...npcs.map(f => ['npc:' + f.id, f.nome + ' · NPC']),
        ...jogadores.map(j => ['jogador:' + j.id, j.nome + ' · Participante'])
    ], defensorInicial);
    oponente.required = true;
    const oponenteCampo = campo('Quem defende', oponente);
    const getNpc = () => npcs.find(npc => 'npc:' + npc.id === oponente.value);
    const bonus = camposBonus(getNpc, base?.atributo_npc, defensorInicial ? base?.bonus_npc : null);
    const nota = no('small');

    function ajustarModo(sugerirBonus) {
        const disputa = !preparar && ehDisputa(modo.value);
        ndCampo.hidden = nd.disabled = ehDisputa(modo.value);
        metaCampo.hidden = meta.disabled = !temMeta(modo.value);
        oponenteCampo.hidden = oponente.disabled = !disputa;
        bonus.elemento.hidden = bonus.bonus.disabled = !disputa || !getNpc();
        nota.textContent = modos[modo.value][1];
        bonus.atualizar(sugerirBonus);
    }
    modo.addEventListener('change', () => ajustarModo(true));
    oponente.addEventListener('change', () => ajustarModo(true));
    ajustarModo(false);

    const campos = [
        campo(preparar ? 'Nome da tarefa' : 'O que está em jogo (opcional)', titulo),
        campo('Tipo de teste', modo), nota, grupo('rpg9-grade', ndCampo, metaCampo)
    ];
    if (preparar) campos.push(no('small', 'Você escolhe quem participa quando abrir o teste.'));
    else campos.push(selecao, oponenteCampo, bonus.elemento);
    mesa.abrirFormulario(preparar ? 'Preparar tarefa' : 'Criar teste', campos,
        preparar ? 'Salvar tarefa' : 'Abrir teste', async () => {
        const parametros = {
            titulo: titulo.value, modo: modo.value, nd: nd.disabled ? null : numero(nd),
            meta: meta.disabled ? null : numero(meta)
        };
        if (preparar) {
            await mesa.operar('preparar_tarefa', parametros);
            return;
        }
        const escolhidos = [...selecao.querySelectorAll('input:checked')].map(input => input.value);
        if (!escolhidos.length) throw new Error('Marque pelo menos um participante para agir.');
        const disputa = ehDisputa(modo.value);
        const npc = disputa ? getNpc() : null;
        const defensor = disputa && oponente.value.startsWith('jogador:') ? oponente.value.slice(8) : null;
        await mesa.operar('criar_teste', {
            ...parametros, sessao_id, jogadores: escolhidos,
            npc_id: npc?.id, defensor_id: defensor, atributo_npc: npc ? bonus.atributo.value : null,
            bonus_npc: npc ? numero(bonus.bonus) : null
        });
        mesa.abrirJogadas();
    });
}

function mostrarTeste(mesa, teste) {
    const { mestre, eu, vez } = mesa.estado;
    const aberto = teste.situacao === 'aberto';
    const cabecalho = grupo('rpg9-linha', no('h4', teste.titulo),
        no('small', aberto ? 'Etapa ' + teste.etapa : nomesDecisao[teste.situacao]));
    const secao = no('article', null, 'rpg9-bloco');
    secao.append(cabecalho, no('p', resumirTeste(teste), 'rpg9-resultado'));
    const nomes = teste.jogadores.map(id => mesa.nomeJogador(id));
    const defensor = teste.npc ?? (teste.defensor_id ? mesa.nomeJogador(teste.defensor_id) : null);
    secao.append(no('small', 'Iniciativa · ' + nomes.join(', ') + (defensor ? ' | Defesa · ' + defensor : '')));
    if (aberto) secao.append(no('small', modos[teste.modo][1]));

    if (teste.meta != null) {
        const barra = no('progress', null, 'rpg9-progresso');
        barra.max = teste.meta;
        barra.value = teste.acumulado;
        barra.setAttribute('aria-label', 'Margem acumulada');
        secao.append(no('p', 'Margem ' + teste.acumulado + ' de ' + teste.meta), barra);
    }

    if (aberto) {
        const proprioPapel = teste.defensor_id === eu ? 'passivo' : teste.jogadores.includes(eu) ? 'ativo' : null;
        const propria = teste.jogadas.find(j => j.usuario_id === eu && j.lado === proprioPapel);
        const lista = no('div', null, 'rpg9-jogadas');
        for (const jogada of teste.jogadas) {
            const dado = jogada.dado;
            const nome = jogada.nome + ' · ' + (jogada.lado === 'passivo' ? 'Defesa' : 'Iniciativa');
            const resultado = dado
                ? '1d10 → ' + dado + ' ' + sinal(jogada.bonus) + ' = ' + (dado + jogada.bonus)
                : (jogada.estado === 'liberada' ? 'Liberada' : 'Aguardando aprovação') +
                    ' · ' + jogada.atributo + ' · ' + sinal(jogada.bonus);
            const linha = grupo('rpg9-bloco', grupo('rpg9-linha', no('strong', nome), no('small', resultado)));
            if (jogada.descricao) linha.append(no('p', jogada.descricao, 'rpg9-texto'));
            if (mestre && jogada.estado === 'proposta') {
                linha.append(grupo('rpg9-acoes', botao('Revisar e liberar', () => revisar(mesa, teste, jogada))));
            }
            lista.append(linha);
        }
        secao.append(lista);
        const acoes = no('div', null, 'rpg9-acoes');
        if (proprioPapel && (!propria || propria.estado === 'proposta')) {
            acoes.append(botao(propria ? 'Editar proposta' : 'Propor jogada',
                () => propor(mesa, teste, propria), 'rpg9-primario'));
        }
        if (propria?.estado === 'liberada') {
            const aguardaVez = !mestre && proprioPapel === 'ativo' && Boolean(vez && vez !== eu);
            const rolar = botao(aguardaVez ? 'Aguardando sua vez' : 'Rolar d10', b =>
                mesa.executar(b, () => mesa.operar('rolar_teste', dadosEtapa(teste))), 'rpg9-primario');
            rolar.disabled = aguardaVez;
            acoes.append(rolar);
        }
        if (mestre && teste.npc_id && !teste.jogadas.some(j => j.lado === 'passivo' && j.dado)) {
            acoes.append(botao('Rolar defesa do NPC', () => rolarNpc(mesa, teste)));
        }
        if (mestre) acoes.append(botao('Registrar etapa', () => fecharEtapa(mesa, teste)));
        secao.append(acoes);
    }

    if (teste.registros.length) {
        const historico = no('details', null, 'rpg9-teste-historico');
        historico.open = !aberto;
        historico.append(no('summary', 'Etapas registradas'));
        const lista = no('ol');
        for (const registro of teste.registros) {
            const item = no('li');
            const totais = registro.totais.map(t => t.nome + ' ' + t.total).join(' · ');
            item.append(no('strong', 'Etapa ' + registro.etapa + ' · ' + nomesDecisao[registro.decisao] +
                (registro.margem != null ? ' · +' + registro.margem : '')));
            if (totais) item.append(no('p', totais));
            if (registro.nota) item.append(no('p', registro.nota, 'rpg9-texto'));
            lista.append(item);
        }
        historico.append(lista);
        secao.append(historico);
    }
    if (mestre) secao.append(grupo('rpg9-acoes',
        botao('Repetir teste', () => criarTeste(mesa, { base: teste }))));
    return secao;
}

function propor(mesa, teste, jogada) {
    const descricao = entrada('textarea', jogada?.descricao, { rows: 4, maxLength: 800 });
    const obterFicha = () => mesa.estado.fichas.find(f => f.dono_id === mesa.estado.eu);
    const { atributo, bonus, elemento } = camposBonus(obterFicha, jogada?.atributo, jogada?.bonus);
    mesa.abrirFormulario('Propor jogada', [
        campo(teste.etapa === 1 ? 'O que você faz? (opcional)' : 'O que você acrescenta nesta etapa? (opcional)', descricao), elemento
    ], 'Enviar ao mestre', () => mesa.operar('propor', {
        ...dadosEtapa(teste), atributo: atributo.value, bonus: numero(bonus), descricao: descricao.value
    }));
}

function revisar(mesa, teste, jogada) {
    const bonus = entrada('number', jogada.bonus, { required: true, min: -9999, max: 9999 });
    mesa.abrirFormulario('Liberar jogada de ' + jogada.nome, [
        ...(jogada.descricao ? [no('p', jogada.descricao, 'rpg9-texto')] : []),
        no('small', 'Atributo ' + jogada.atributo + ' · Bônus proposto ' + sinal(jogada.bonus)),
        campo('Bônus aprovado', bonus)
    ], 'Liberar d10', () => mesa.operar('liberar', {
        ...dadosEtapa(teste), id: jogada.id, bonus: numero(bonus), bonus_anterior: jogada.bonus,
        atributo: jogada.atributo, descricao: jogada.descricao
    }));
}

function rolarNpc(mesa, teste) {
    const obterFicha = () => mesa.estado.fichas.find(f => f.id === teste.npc_id);
    const { atributo, bonus, elemento } = camposBonus(obterFicha, teste.atributo_npc, teste.bonus_npc);
    const cartas = mesa.estado.cartas.filter(c => obterFicha()?.cartas.includes(c.id));
    const carta = seletor([['', 'Nenhuma'], ...cartas.map(c => [c.id, c.nome])], '');
    const campos = cartas.length ? [elemento, campo('Carta ou habilidade do NPC', carta)] : [elemento];
    mesa.abrirFormulario('Defesa de ' + teste.npc, campos, 'Rolar d10',
        () => mesa.operar('rolar_npc', {
            ...dadosEtapa(teste), atributo: atributo.value, bonus: numero(bonus), carta_id: carta.value || null
        }));
}

function fecharEtapa(mesa, teste) {
    const resultados = teste.jogadas.filter(j => j.dado).map(j => j.nome + ' ' + (j.dado + j.bonus));
    const opcoes = [['concluido', 'Concluir o teste'], ['encerrado', 'Encerrar tentativa']];
    if (teste.meta != null) opcoes.unshift(['continuar', 'Abrir próxima etapa']);
    const decisao = seletor(opcoes, resultados.length ? opcoes[0][0] : 'encerrado');
    const margem = entrada('number', null, {
        min: teste.modo === 'disputa_acumulada' ? 1 : 0, required: true
    });
    const margemCampo = campo('Margem a somar', margem, 'Anote a margem determinada pelo mestre.');
    const nota = entrada('textarea', '', { maxLength: 1000, rows: 4 });
    function atualizar() {
        margemCampo.hidden = margem.disabled = teste.meta == null || decisao.value === 'encerrado';
    }
    decisao.addEventListener('change', atualizar);
    atualizar();
    mesa.abrirFormulario('Registrar etapa ' + teste.etapa, [
        no('p', resultados.length ? resultados.join(' · ') : 'Ainda não há resultados nesta etapa.'),
        campo('Decisão do mestre', decisao), margemCampo, campo('Desfecho e anotações', nota)
    ], 'Registrar decisão', () => mesa.operar('fechar_etapa', {
        ...dadosEtapa(teste), decisao: decisao.value, margem: margem.disabled ? null : numero(margem), nota: nota.value
    }));
}
