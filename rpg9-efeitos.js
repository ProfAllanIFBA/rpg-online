import { editorTempo, horarioNarrativo, intervalo } from './rpg9-tempo.js?v=1';
import { editorEtiquetas, textoEtiquetas } from './rpg9-afinidades.js?v=1';
import { atributos, botao, campo, entrada, grupo, marcar, no, numero, reservas, saldoPa, seletor, sinal, textoVazio } from './rpg9-ui.js?v=8';

const campos = [...atributos, ...reservas].map(([sigla, nome]) => [sigla, sigla + ' · ' + nome]);
const momentos = [['modificador', 'Enquanto ativo'], ['imediato', 'Uma vez'], ['por_turno', 'A cada avanço de turno']];

import { editorRecuperacao, editorRestricoes, motivoAcaoRecuperacao, motivoRestricao, pedidoRecuperacao, resumoAjuda, resumoRestricoes } from './rpg9-condicoes.js?v=7';

const exemplos = {
    fraqueza: { titulo: 'Fraqueza', duracao: 3, ajustes: { modificador: { F: -1 } } },
    cegueira: { titulo: 'Cegueira', ajustes: { modificador: { A: -4, P: -4 } } },
    veneno: { titulo: 'Veneno', duracao: 3, ajustes: { por_turno: { FV: -2 } } },
    silencio: { titulo: 'Silêncio', restricoes: { categorias: ['magia'] }, ajustes: {} },
    paralisia: { titulo: 'Paralisia', restricoes: { movimento: true, acoes: ['usar', 'reagir', 'defender'] }, ajustes: {} },
    imobilizacao: { titulo: 'Imobilização', texto: 'A condição bloqueia o movimento voluntário.',
        restricoes: { movimento: true, tipo_condicao: 'imobilizacao', escape: { atributo: 'F', nd: 11, pa: 1, limite: 2 }, ajuda_pa: 1 },
        ajustes: {}, publico: true },
    recuperacao: { titulo: 'Recuperação', ajustes: { imediato: { FM: 2 } } }
};

export function resumoDosAjustes(ajustes = {}) {
    return Object.entries(ajustes).map(([sigla, delta]) => sigla + ' ' + sinal(delta)).join(' · ');
}

export function editorDeAjustes({ equipamento = false, porTurno = true, aoMudar = () => {} } = {}) {
    const linhas = [];
    const lista = grupo('rpg9-pilha');
    const painel = grupo('rpg9-pilha', lista, botao('Adicionar ajuste', () => { adicionar(); aoMudar(); }));

    function adicionar(momento = 'modificador', sigla = 'F', delta = null) {
        const quando = seletor(porTurno ? momentos : momentos.slice(0, 2), momento);
        const alvo = seletor(campos, sigla);
        const valor = entrada('number', delta, { required: true, min: -9999, max: 9999 });
        const linha = { quando, alvo, valor };
        const remover = botao('Remover ajuste', () => {
            linhas.splice(linhas.indexOf(linha), 1);
            item.remove();
            aoMudar();
        });
        const item = grupo('rpg9-grade rpg9-ajuste',
            ...(equipamento ? [] : [campo('Aplicação', quando)]),
            campo('Atributo ou reserva', alvo), campo('Valor do ajuste', valor), remover);
        for (const controle of [quando, alvo, valor]) controle.addEventListener('change', aoMudar);
        linhas.push(linha);
        lista.append(item);
    }

    function preencher(dados) {
        lista.replaceChildren();
        linhas.length = 0;
        for (const [momento, valores] of Object.entries(dados)) {
            for (const [sigla, delta] of Object.entries(valores)) adicionar(momento, sigla, delta);
        }
    }

    function ler({ previa = false } = {}) {
        const dados = {};
        for (const { quando, alvo, valor } of linhas) {
            const delta = numero(valor);
            if (!Number.isInteger(delta) || delta === 0 || Math.abs(delta) > 9999) {
                if (previa) continue;
                throw new Error('Preencha cada ajuste com um inteiro de −9.999 a +9.999 diferente de zero.');
            }
            const momento = equipamento ? 'modificador' : quando.value;
            const grupo = dados[momento] ??= {};
            if (Object.hasOwn(grupo, alvo.value) && !previa) {
                throw new Error('Use um só valor por atributo ou reserva em cada tipo de aplicação.');
            }
            grupo[alvo.value] = delta;
        }
        return dados;
    }

    return { painel, preencher, ler };
}

export function textoComEfeitos(mesa, destino, texto) {
    let inicio = 0;
    for (const grupo of texto.matchAll(/\((E[1-9]\d{0,9}(?:,\s*E[1-9]\d{0,9})*)\)/g)) {
        destino.append(texto.slice(inicio, grupo.index), '(');
        const referencias = grupo[1].split(/,\s*/);
        for (const [i, codigo] of referencias.entries()) {
            if (i) destino.append(',');
            destino.append(botao(codigo, b => abrirEfeito(mesa, Number(codigo.slice(1)), b), 'rpg9-efeito-ref'));
        }
        destino.append(')');
        inicio = grupo.index + grupo[0].length;
    }
    destino.append(texto.slice(inicio));
}

export function nomeDoEfeito(efeito) {
    return efeito.titulo || 'Anotação de efeito';
}

function situacaoDoEfeito(efeito, turnosAtivos) {
    if (efeito.pendente) {
        const restante = efeito.ativar_em_turnos ?? efeito.ativar_em_minutos;
        const unidade = efeito.ativar_em_turnos != null ? 'turnos' : 'minutos';
        const duracao = efeito.instantaneo ? ' · Aplicação única'
            : efeito.duracao ? ' · Duração de ' + intervalo(efeito.duracao, efeito.duracao_unidade ?? 'turnos') : ' · Até encerrar';
        return 'Pendente · Ativa em ' + intervalo(restante, unidade) + duracao
            + (unidade === 'turnos' && !turnosAtivos ? ' · Contagem pausada' : '');
    }
    if (efeito.fim_manual && efeito.ativado === false) return 'Encerrado antes da ativação';
    if (efeito.instantaneo) return 'Aplicado uma vez';
    if (efeito.carta_id && efeito.ativo) return 'Enquanto a carta estiver equipada';
    if (efeito.fim_manual) return 'Encerrado';
    if (!efeito.ativo) return 'Duração cumprida';
    if (efeito.restam_minutos != null) return 'Restam ' + intervalo(efeito.restam_minutos, 'minutos') + ' de jogo';
    const restante = efeito.restam;
    if (restante == null) return 'Até o mestre encerrar';
    return restante + (restante === 1 ? ' turno restante' : ' turnos restantes')
        + (turnosAtivos ? '' : ' · Contagem pausada');
}

function corpoDoEfeito(mesa, efeito) {
    const painel = grupo('rpg9-pilha', no('small', situacaoDoEfeito(efeito, mesa.estado.turnos_ativos !== false)));
    if (efeito.alvos?.length) painel.append(no('p', 'Alvos · ' + efeito.alvos.map(alvo => {
        if (alvo.encerrado) return alvo.nome + ' (encerrado)';
        if (alvo.ativo && alvo.recuperacao_agendada) return alvo.nome + ' (recuperação em ' + alvo.restam + ' turno(s))';
        if (efeito.duracao && efeito.alvos.some(a => a.restam !== alvo.restam)) return alvo.nome + ' (' + alvo.restam + ' turnos)';
        return alvo.nome;
    }).join(', ')));
    if (efeito.texto) painel.append(no('p', efeito.texto, 'rpg9-texto'));
    for (const [momento, rotulo] of momentos) {
        const ajustes = efeito.ajustes?.[momento];
        if (ajustes) painel.append(no('p', rotulo + ' · ' + resumoDosAjustes(ajustes)));
    }
    if (efeito.etiquetas?.length) painel.append(no('p', textoEtiquetas('Tipos do efeito', efeito.etiquetas)));
    painel.append(...resumoRestricoes(efeito.restricoes, mesa.estado).map(linha => no('p', linha)));
    const ajuda = ajudaNaCondicao(mesa, efeito);
    if (ajuda) painel.append(ajuda);
    return painel;
}

export function destinosAjuda(mesa, efeito) {
    const regra = efeito.restricoes ?? {};
    const custo = regra.ajuda_pa;
    if (custo == null || (!efeito.ativo && !efeito.pendente) || mesa.estado.pode_agir_cena === false) return [];
    const { mestre } = mesa.estado;
    if (!mestre && !efeito.visivel_na_cena) return [];
    return efeito.alvos.filter(a => (a.ativo || (efeito.pendente && !a.encerrado)) && !a.recuperacao_agendada);
}

export function ajudaNaCondicao(mesa, efeito, executor, destino) {
    const regra = efeito.restricoes ?? {};
    const custo = regra.ajuda_pa;
    const { mestre, eu, fichas, turnos_ativos, testes_pendentes } = mesa.estado;
    const alvos = destinosAjuda(mesa, efeito).filter(a => !destino || a.id === destino);
    if (!alvos.length) return null;
    if (executor) {
        const motivo = motivoAcaoRecuperacao(mesa.estado, executor, 0) || motivoRestricao(executor, 'usar')
            || (regra.ajuda_teste && motivoRestricao(executor, 'teste'));
        if (motivo) return no('small', motivo);
    }
    const candidatos = fichas.filter(f => (!executor || f.id === executor.id) && f.tipo !== 'modelo' && (mestre || f.delegada || f.dono_id === eu)
        && alvos.some(a => a.id !== f.id) && !motivoAcaoRecuperacao(mesa.estado, f, 0)
        && !motivoRestricao(f, 'usar') && (!regra.ajuda_teste || !motivoRestricao(f, 'teste')));
    if (!candidatos.length) return null;
    if (regra.ajuda_turnos && turnos_ativos === false) return no('small', 'Retome a contagem de turnos para usar esta ajuda.');
    if (regra.ajuda_teste && !mestre && testes_pendentes?.some(t => t.pode_rolar)) {
        return no('small', 'Realize o teste pendente no chat para poder rolar a ajuda.');
    }
    const custoAtual = turnos_ativos === false ? 0 : custo;
    const aliados = candidatos.filter(f => saldoPa(f) >= custoAtual);
    const destinos = alvos.filter(a => (aliados.length ? aliados : candidatos).some(f => f.id !== a.id));
    // A faixa do mapa já identifica os dois personagens, a regra e o custo.
    // A confirmação só vale para essa condição nesta projeção.
    if (executor && destino && aliados.length) {
        const estado = mesa.estado;
        const pedido = pedidoRecuperacao(mesa, executor.id, efeito.id, efeito.revisao_condicao);
        const confirmar = botao(regra.ajuda_teste ? 'Confirmar e rolar ajuda' : 'Confirmar ajuda', b => mesa.executar(b, () => {
            if (!b.isConnected || mesa.estado !== estado || mesa.cenaId !== pedido.cena_id) {
                throw Error('A cena mudou. Confira a ajuda novamente.');
            }
            return mesa.operar('ajudar_condicao', { ...pedido, alvo_id: destino });
        }), 'rpg9-primario');
        confirmar.setAttribute('aria-label', confirmar.textContent + ' · ' + destinos[0].nome + ' · ' + nomeDoEfeito(efeito));
        return confirmar;
    }
    const ajudar = botao(destinos.length === 1 ? 'Ajudar ' + destinos[0].nome : 'Ajudar outro personagem', () => {
        const aliado = seletor(aliados.map(f => [f.id, f.nome]));
        const alvo = seletor([]);
        const acao = no('p');
        const pedido = pedidoRecuperacao(mesa, null, efeito.id, efeito.revisao_condicao);
        function descreverAjuda() {
            acao.textContent = aliado.selectedOptions[0].text + (regra.ajuda_teste ? ' fará o teste para ajudar ' : ' vai ajudar ')
                + alvo.selectedOptions[0].text + '.';
        }
        function listarAlvos() {
            alvo.replaceChildren(...destinos.filter(a => a.id !== aliado.value).map(a => new Option(a.nome, a.id)));
            descreverAjuda();
        }
        aliado.addEventListener('change', listarAlvos);
        alvo.addEventListener('change', descreverAjuda);
        listarAlvos();
        mesa.abrirFormulario('Ajuda de aliado · ' + nomeDoEfeito(efeito), [
            campo('Quem ajuda', aliado), campo('Quem recebe ajuda', alvo), acao,
            no('p', custoAtual + ' PA de quem ajuda · ' + resumoAjuda(regra))
        ], regra.ajuda_teste ? 'Rolar ajuda' : 'Ajudar', () =>
            mesa.operar('ajudar_condicao', { ...pedido, ficha_id: aliado.value, alvo_id: alvo.value }));
    });
    if (aliados.length) return ajudar;
    ajudar.disabled = true;
    const saldo = candidatos.length === 1
        ? `${candidatos[0].nome} tem ${saldoPa(candidatos[0])} PA disponíveis.`
        : `O maior saldo entre os ajudantes é ${Math.max(...candidatos.map(saldoPa))} PA.`;
    return grupo('rpg9-pilha', ajudar, no('small', `PA insuficientes. A ajuda custa ${custoAtual} PA. ${saldo}`));
}

export async function abrirEfeito(mesa, referencia, controle, voltar) {
    return mesa.executar(controle, async () => {
        const cena = mesa.cenaId;
        const estado = mesa.estado;
        const efeito = await mesa.rpc('rpg9_consultar_efeito', { p_numero: referencia });
        if (mesa.cenaId !== cena || mesa.trocaPendente || estado !== mesa.estado) return;
        const corpo = corpoDoEfeito(mesa, efeito);
        corpo.dataset.rpg9Ficha = '';
        corpo.addEventListener('mesa:estado', () => {
            const atual = mesa.estado.efeitos.find(x => x.id === efeito.id);
            if (!atual || JSON.stringify(atual) !== JSON.stringify(efeito)) {
                mesa.dialogo.close();
                mesa.dialogo.replaceChildren();
            }
        });
        mesa.abrirDialogo('E' + efeito.numero + ' · ' + nomeDoEfeito(efeito), corpo, { voltar });
    });
}

export function efeitosNaFicha(mesa, ficha, voltar) {
    const numeros = new Set(ficha.efeitos_ativos ?? []);
    const efeitos = mesa.estado.efeitos.filter(e => numeros.has(e.numero)
        || (e.pendente && e.alvos.some(a => a.id === ficha.id && !a.encerrado)));
    if (!efeitos.length) return null;
    const lista = no('ul', null, 'rpg9-lista-efeitos');
    for (const efeito of efeitos) {
        const item = no('li');
        item.append(botao('E' + efeito.numero + ' · ' + nomeDoEfeito(efeito) + (efeito.pendente ? ' · Pendente' : ''),
            b => abrirEfeito(mesa, efeito.numero, b, voltar), 'rpg9-link'));
        lista.append(item);
    }
    return grupo('rpg9-pilha', no('h3', 'Efeitos da ficha'), lista);
}

function selecionarAlvos(mesa, alvoInicial) {
    const painel = no('fieldset', null, 'rpg9-fichas-destino');
    painel.append(no('legend', 'Alvos'));
    const fichas = mesa.personagens.filter(f => mesa.estado.fichas.find(x => x.id === f.id)?.na_cena !== false).map(ficha => {
        const rotulo = marcar(ficha.nome + (ficha.tipo === 'npc' ? ' · NPC' : ' · ' + mesa.nomeJogador(ficha.dono_id)), ficha.id, ficha.id === alvoInicial);
        return { ficha, rotulo, controle: rotulo.querySelector('input') };
    });
    const daCena = new Set(mesa.estado.cenas?.find(c => c.id === mesa.estado.cena_id)?.fichas ?? mesa.estado.pinos_visiveis ?? (mesa.cena?.estado?.pinos ?? []).map(p => p.id));
    const escolher = teste => {
        for (const { ficha, controle } of fichas) controle.checked = teste(ficha);
    };
    if (fichas.length) {
        const selecionarCena = botao('Todos da cena', () => escolher(ficha => daCena.has(ficha.id)));
        selecionarCena.disabled = !daCena.size;
        painel.append(grupo('rpg9-acoes', selecionarCena,
            botao('Todas as fichas', () => escolher(() => true)),
            botao('Limpar seleção', () => escolher(() => false))),
        ...fichas.map(({ rotulo }) => rotulo));
    } else {
        painel.append(no('small', 'Cadastre fichas para atribuir os efeitos a personagens.'));
    }
    return { painel, ler: () => fichas.filter(f => f.controle.checked).map(f => f.ficha.id) };
}

export function criarEfeito(mesa, alvoInicial) {
    const id = crypto.randomUUID();
    const titulo = entrada('text', '', { maxLength: 80, required: true });
    const texto = entrada('textarea', '', { maxLength: 2000, rows: 3 });
    const modelo = seletor([['', 'Em branco'], ...Object.entries(exemplos).map(([id, efeito]) => [id, efeito.titulo])], '');
    const tempo = editorTempo();
    const publico = marcar('Mostrar em Cartas e condições em jogo', 'sim', false);
    const alvos = selecionarAlvos(mesa, alvoInicial);
    const ajustes = editorDeAjustes();
    const tipos = editorEtiquetas('Etiquetas do efeito');
    const ignorar = marcar('Aplicar mesmo com proteção contra estas etiquetas', 'sim', false);
    ignorar.hidden = true;
    tipos.controle.addEventListener('input', () => { ignorar.hidden = !tipos.ler(true).length; });
    let restricoes = editorRestricoes(mesa.estado);
    const painelRestricoes = grupo('rpg9-pilha', restricoes.painel);

    modelo.addEventListener('change', () => {
        const dados = exemplos[modelo.value] ?? { ajustes: {} };
        titulo.value = dados.titulo ?? '';
        texto.value = dados.texto ?? '';
        publico.querySelector('input').checked = Boolean(dados.publico);
        tempo.preencher(dados);
        ajustes.preencher(dados.ajustes);
        restricoes = editorRestricoes(mesa.estado, dados.restricoes);
        painelRestricoes.replaceChildren(restricoes.painel);
    });
    mesa.abrirFormulario('Adicionar efeito', [
        campo('Modelo de efeito', modelo),
        campo('Nome do efeito', titulo),
        campo('Descrição livre (opcional)', texto),
        alvos.painel,
        tempo.ativacao, tempo.vigencia,
        no('h3', 'Ajustes numéricos'),
        no('small', '“Enquanto ativo” altera o valor em jogo. Os ajustes de uma vez ou por turno alteram o campo Atual.'),
        ajustes.painel, painelRestricoes, tipos.painel, ignorar, publico
    ], 'Aplicar efeito', () => {
        const etiquetas = tipos.ler();
        return mesa.operar('efeito', {
            id, titulo: titulo.value, texto: texto.value, ajustes: ajustes.ler(), restricoes: restricoes.ler(),
            alvos: alvos.ler(), ...tempo.ler(),
            publico: publico.querySelector('input').checked,
            ...(etiquetas.length && { etiquetas, ignorar_protecao_condicao: ignorar.querySelector('input').checked })
        });
    });
}

function abrirSaque(mesa) {
    const { fichas, turno, trocas_por_turno: porTurno } = mesa.estado;
    const elegiveis = fichas.filter(f => (f.tipo === 'npc' || (f.tipo === 'jogador' && f.formacao_confirmada !== false))
        && f.na_cena !== false && f.monte?.length);
    if (!elegiveis.length) {
        mesa.abrirDialogo('Liberar saque', textoVazio('Os personagens ainda não têm cartas no Monte.'));
        return;
    }
    const personagem = seletor(elegiveis.map(f => [f.id, f.nome]));
    mesa.abrirFormulario('Liberar saque', [
        campo('Personagem', personagem),
        no('small', porTurno ? 'A carta sorteada entra na Mão e fica pronta no próximo turno.'
            : 'A carta sorteada fica pronta na Mão imediatamente.')
    ], 'Sortear do Monte', async () => {
        const ficha = elegiveis.find(f => f.id === personagem.value);
        const { id } = await mesa.operar('liberar_saque', { ficha_id: ficha.id, revisao: ficha.revisao, turno });
        const carta = mesa.estado.cartas.find(c => c.id === id);
        mesa.informar(carta ? ficha.nome + ' sacou ' + carta.nome + '.' : 'Carta sorteada.');
    });
}

function dadosDaCena(mesa) {
    return { cena_id: mesa.cenaId ?? null, sessao_id: mesa.estado.sessao_ativa_id ?? null };
}

function abrirAvancoNarrativo(mesa) {
    const minuto = mesa.estado.minuto_narrativo;
    const cena = dadosDaCena(mesa);
    const quantidade = entrada('number', 1, { min: 1, max: 9999, required: true });
    const unidade = seletor([['minutos', 'Minutos'], ['horas', 'Horas'], ['dias', 'Dias']], 'horas');
    const destino = no('output');
    function prever() {
        const valor = numero(quantidade);
        const escala = { minutos: 1, horas: 60, dias: 1440 }[unidade.value];
        destino.textContent = Number.isInteger(valor) && valor > 0 ? horarioNarrativo(minuto + valor * escala) : '';
    }
    quantidade.addEventListener('input', prever);
    unidade.addEventListener('change', prever);
    prever();
    mesa.abrirFormulario('Avançar relógio narrativo', [
        no('p', 'Agora · ' + horarioNarrativo(minuto)),
        grupo('rpg9-grade', campo('Quantidade', quantidade), campo('Unidade', unidade)), destino
    ], 'Avançar tempo', () => mesa.operar('avancar_relogio', {
        ...cena, minuto, quantidade: numero(quantidade), unidade: unidade.value
    }));
}

export function mostrarTurnosRpg9(mesa) {
    const { turno, vez, mestre, jogadores, efeitos = [], cena_acoes: cena, trocas_por_turno: trocas } = mesa.estado;
    const ativo = mesa.estado.turnos_ativos !== false;
    const painel = grupo('rpg9-pilha');
    if (Number.isInteger(mesa.estado.minuto_narrativo)) {
        const relogio = grupo('rpg9-linha', no('strong', 'Relógio narrativo · ' + horarioNarrativo(mesa.estado.minuto_narrativo)));
        if (mestre && mesa.estado.pode_agir_cena !== false) {
            relogio.append(botao('Avançar tempo', () => abrirAvancoNarrativo(mesa)));
        }
        painel.append(relogio);
    }
    if (mestre && mesa.estado.pode_agir_cena !== false) {
        const status = no('strong', ativo ? 'Contagem de turnos ativa' : 'Contagem de turnos pausada');
        const alternar = botao(ativo ? 'Pausar contagem' : 'Retomar contagem', b => mesa.executar(b,
            () => mesa.operar('modo_turnos', { ativo: !ativo, antes: ativo, turno })));
        painel.append(grupo('rpg9-linha', status, alternar));
        if (ativo) {
            const jogador = seletor([['', 'Vez livre'], ...jogadores.filter(p => p.na_cena !== false).map(p => [p.id, p.nome])], vez ?? '');
            const definir = botao('Liberar vez', b => mesa.executar(b, () => mesa.operar('vez', { vez: jogador.value || null })));
            const avancar = botao('Avançar turno', b => mesa.executar(b,
                () => mesa.operar('avancar', { turno, vez: jogador.value || null })), 'rpg9-primario');
            const preparo = botao(trocas ? 'Liberar preparo fora de turno' : 'Ativar trocas por turno', b => mesa.executar(b,
                () => mesa.operar('modo_preparo', { turno, usar_turnos: !trocas })));
            painel.append(grupo('rpg9-turnos-controles', campo('Quem pode agir', jogador), grupo('rpg9-acoes', definir, avancar)),
                grupo('rpg9-linha', no('small', trocas ? 'Cartas · Uma troca por turno' : 'Cartas · Preparo imediato'), preparo));
        }
        painel.append(mesa.sistema.gestaoAcoes(mesa));
        if (mesa.estado.modo_monte === 'mestre') painel.append(botao('Liberar saque', () => abrirSaque(mesa)));
    }
    if (!ativo) painel.append(no('small', 'Sem contagem · Os efeitos por turno, o gasto de PA e os limites por turno ficam pausados.'));
    const cabecalho = grupo('rpg9-linha', no('h3', 'Efeitos'));
    if (mestre) cabecalho.append(botao('Adicionar efeito', () => criarEfeito(mesa), 'rpg9-primario'));
    painel.append(cabecalho);
    const manuais = efeitos.filter(efeito => !efeito.carta_id);
    if (!manuais.length) painel.append(textoVazio('Nenhum efeito registrado.'));
    const pendentes = manuais.filter(e => e.pendente);
    if (pendentes.length) painel.append(no('h4', 'Aguardando ativação'), ...pendentes.map(e => cartaoDeEfeito(mesa, e)));
    for (const efeito of manuais.filter(e => e.ativo)) painel.append(cartaoDeEfeito(mesa, efeito));
    const encerrados = manuais.filter(e => !e.ativo && !e.pendente);
    if (encerrados.length) {
        const historico = no('details', null, 'rpg9-categoria');
        historico.append(no('summary', 'Efeitos encerrados e imediatos'),
            grupo('rpg9-pilha', ...encerrados.map(e => cartaoDeEfeito(mesa, e))));
        painel.append(historico);
    }
    return painel;
}

function cartaoDeEfeito(mesa, efeito) {
    const topo = grupo('rpg9-linha', no('strong', 'E' + efeito.numero + ' · ' + nomeDoEfeito(efeito)));
    if (mesa.estado.mestre && mesa.estado.pode_agir_cena !== false && efeito.pendente) {
        for (const [acao, texto] of [['antecipar_pendente', 'Ativar agora'], ['cancelar_pendente', 'Cancelar efeito']]) {
            topo.append(botao(texto, b => mesa.executar(b, () => mesa.operar(acao, { id: efeito.id, ...dadosDaCena(mesa) }))));
        }
    }
    if (mesa.estado.mestre && efeito.ativo && !efeito.instantaneo && !efeito.fim_manual) {
        topo.append(botao('Editar condição', () => {
            const lista=no('fieldset',null,'rpg9-fichas-destino'), ids=new Set(efeito.alvos.filter(a=>!a.encerrado).map(a=>a.id));
            const encerrados = new Set(efeito.alvos.filter(a => a.encerrado).map(a => a.id));
            lista.append(no('legend','Alvos'), ...mesa.personagens.filter(f => !encerrados.has(f.id)).map(f=>marcar(f.nome,f.id,ids.has(f.id))));
            const recuperacao = editorRecuperacao(efeito.restricoes);
            const renovar=marcar('Renovar duração para os alvos marcados','sim',false);
            const duracao=entrada('number',efeito.duracao,{min:1,max:9999,placeholder:'Até encerrar'});
            mesa.abrirFormulario('Editar · '+nomeDoEfeito(efeito),[lista,renovar,campo('Duração a partir de agora · ' + (efeito.duracao_unidade ?? 'turnos'),duracao),recuperacao.painel,
                no('small','Os ajustes imediatos já registrados são preservados.')],'Salvar condição',()=>mesa.operar('editar_condicao',{
                id:efeito.id,revisao:efeito.revisao_condicao,alvos:[...lista.querySelectorAll('input:checked')].map(i=>i.value),
                renovar:renovar.querySelector('input').checked,duracao:numero(duracao),recuperacao_condicao:recuperacao.ler()}));
        }));
        if (efeito.ativo && efeito.ajustes?.por_turno && mesa.estado.turnos_ativos===false)
            topo.append(botao('Aplicar uma ocorrência', () => {
                const pedido=crypto.randomUUID();
                mesa.abrirFormulario('Ocorrência · '+nomeDoEfeito(efeito),[no('p',resumoDosAjustes(efeito.ajustes.por_turno))],
                    'Aplicar agora',()=>mesa.operar('ocorrencia',{id:efeito.id,pedido}));
            }));
    }
    if (mesa.estado.mestre && efeito.ativo) topo.append(grupo('rpg9-acoes',
        botao(efeito.publico ? 'Ocultar da Cena' : 'Mostrar na Cena', b => mesa.executar(b,
            () => mesa.operar('visibilidade_efeito', { id: efeito.id, publico: !efeito.publico }))),
        botao('Encerrar efeito', b => mesa.executar(b, () => mesa.operar('encerrar_efeito', { id: efeito.id })))));
    return grupo('rpg9-bloco', topo, corpoDoEfeito(mesa, efeito));
}
