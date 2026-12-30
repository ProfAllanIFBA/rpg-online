import { prepararTatica } from './rpg9-tatica.js?v=3';
import { lembrarAcao } from './rpg9-combate.js?v=23';
import { calcularUso, categoria as categoriaDaCarta, disponibilidade, estadoDoExemplar } from './rpg9-disponibilidade.js?v=18';
import { consumoPorUso, custoDaCarta, detalhesComSimbolos } from './rpg9-simbolos.js?v=6';
import { mapaDeAlvos } from './rpg9-alvos.js?v=18';
import { frequenciasNarrativas, seletorPessoaAtendida } from './rpg9-tempo.js?v=1';
import { motivoRestricao } from './rpg9-condicoes.js?v=7';
import { abrirTesteDirecionado, precisaAbrirCenaDoTeste, testeDirecionadoPendente } from './rpg9-testes-direcionados.js?v=22';
import { botao, campo, entrada, formulaDeAcerto, formulaDeEfeito, grupo, marcar, no, numero, reservaPa, rotuloDoEfeito, saldoPa, paPorTurno, seletor, seletorAtributo, sinal, textoVazio } from './rpg9-ui.js?v=8';
import { textoComEfeitos } from './rpg9-efeitos.js?v=15';

const modos = {
    nd: ['Teste contra ND', 'Igualar ou superar o ND basta.'],
    nd_acumulado: ['ND prolongado', 'Some o excedente sobre o ND. Igualar acrescenta zero. Um total abaixo do ND encerra a tentativa.'],
    disputa: ['Disputa simples', 'Quem toma a iniciativa precisa vencer por pelo menos 1. Empate favorece quem defende.'],
    disputa_acumulada: ['Disputa cumulativa', 'Some as margens positivas de quem tomou a iniciativa. Empate ou derrota encerra a tentativa.']
};

const nomesDecisao = { continuar: 'Continua', concluido: 'Concluído', encerrado: 'Encerrado' };
const ehDisputa = modo => modo === 'disputa' || modo === 'disputa_acumulada';
const temMeta = modo => modo === 'nd_acumulado' || modo === 'disputa_acumulada';
import { botaoReacao, painelResolucao } from './rpg9-aventura.js?v=29';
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

function indicarValor(ficha, sigla) {
    const atual = valorAtributo(ficha, sigla);
    if (atual == null) return '';
    const efeito = ficha?.ajustes_ativos?.[sigla];
    return 'Valor atual na ficha · ' + atual + (efeito ? ' · Em jogo ' + (atual + efeito.delta) : '');
}

function totalDaJogada(jogada) {
    return jogada.dado + jogada.bonus + (jogada.ajuste_efeitos ?? 0) + (jogada.redutor_forcas ?? 0);
}

function parcelasDosEfeitos(jogada) {
    return (jogada.efeitos_aplicados?.length
        ? ' ' + sinal(jogada.ajuste_efeitos) + ' (E' + jogada.efeitos_aplicados.join(',E') + ')' : '') + (jogada.redutor_forcas ? ' ' + sinal(jogada.redutor_forcas) + ' (Forças negativas)' : '');
}

function camposBonus(obterFicha, atributoInicial, bonusInicial) {
    const atributo = seletorAtributo(atributoInicial ?? 'F');
    const bonus = entrada('number', bonusInicial ?? valorAtributo(obterFicha(), atributo.value) ?? 0, {
        required: true, min: -9999, max: 9999
    });
    const valorNaFicha = no('small');
    const atualizar = (sugerir) => {
        const ficha = obterFicha();
        valorNaFicha.textContent = indicarValor(ficha, atributo.value);
        if (sugerir) bonus.value = valorAtributo(ficha, atributo.value) ?? 0;
    };
    atributo.addEventListener('change', () => atualizar(true));
    atualizar(false);
    const grupoAtributo = campo('Atributo', atributo);
    grupoAtributo.append(valorNaFicha);
    return {
        atributo, bonus, atualizar,
        elemento: grupo('rpg9-grade', grupoAtributo, campo('Bônus total', bonus, 'Inclua o atributo Atual e os ajustes manuais. Os efeitos entram quando o dado roda.'))
    };
}

export function mostrarJogadas(mesa) {
    const { testes, mestre } = mesa.estado;
    const painel = no('section', null, 'rpg9-pilha');
    const cabecalho = grupo('rpg9-linha', no('h3', 'Testes da mesa'));
    if (mestre && mesa.estado.pode_agir_cena !== false) {
        const enviar = botao('Enviar teste ao chat', () => abrirTesteDirecionado(mesa), 'rpg9-primario');
        enviar.disabled = Boolean(precisaAbrirCenaDoTeste(mesa));
        if (enviar.disabled) enviar.title = 'Abra a cena dos participantes.';
        cabecalho.append(grupo('rpg9-acoes', enviar, botao('Criar teste manual', () => criarTeste(mesa))));
    }
    painel.append(cabecalho, dadosAvulsos(mesa), painelResolucao(mesa));
    const abertos = testes.filter(t => t.situacao === 'aberto');
    if (!abertos.length) painel.append(textoVazio(mestre ? 'Nenhum teste aberto.' : 'Nenhuma jogada manual aberta. Os testes direcionados aparecem no chat.'));
    for (const teste of abertos) painel.append(mostrarTeste(mesa, teste));

    const encerrados = testes.filter(t => t.situacao !== 'aberto');
    if (encerrados.length) {
        const historico = no('details', null, 'rpg9-teste-historico');
        historico.open = mesa.historicoAberto ?? false;
        historico.addEventListener('toggle', () => { mesa.historicoAberto = historico.open; });
        historico.append(no('summary', 'Histórico de testes'),
            grupo('rpg9-pilha', ...encerrados.map(t => mostrarTeste(mesa, t))));
        painel.append(historico);
    }
    return painel;
}

export function dadosAvulsos(mesa) {
    const estado = mesa.estado;
    const { fichas } = estado;
    const bloqueado = cartasBloqueadas(estado);
    const presentes = fichas.filter(f => f.tipo !== 'modelo' && f.na_cena && (estado.mestre || f.delegada || f.dono_id === estado.eu));
    const rolar = botao('Rolar d' + (estado.faces_dado ?? 20) + ' avulso', () => abrirDXAvulso(mesa));
    const usar = botao(estado.mestre ? 'Personagens da cena' : 'Usar carta', () => personagensDaCena(mesa));
    const testePendente = testeDirecionadoPendente(estado);
    const reacao = testePendente ? null : botaoReacao(mesa);
    rolar.disabled = testePendente || bloqueado || (!estado.mestre && fichas.some(f => f.dono_id===estado.eu && f.condicao?.fora));
    usar.disabled = !presentes.length;
    const ajuda = testePendente
        ? 'Realize o teste pendente no chat para liberar outras rolagens.'
        : bloqueado ? 'Aguarde o mestre liberar suas ações e o dado avulso.'
        : presentes.length ? '' : 'Crie uma ficha ou confira as cartas disponíveis.';
    return grupo('rpg9-pilha', grupo('rpg9-acoes', rolar, usar, ...(reacao ? [reacao] : [])), ...(ajuda ? [no('small', ajuda)] : []));
}

export function personagensDaCena(mesa) {
    const presentes = () => {
        const e = mesa.estado;
        return e.fichas.filter(f => f.tipo !== 'modelo' && f.na_cena && (e.mestre || f.delegada || f.dono_id === e.eu));
    };
    const fichas = presentes();
    if (!mesa.estado.mestre && fichas.length === 1) return mesa.sistema.abrirFichaDeJogo(mesa, fichas[0].id);
    const lista = grupo('rpg9-pilha');
    function listar() {
        const botoes = presentes().map(f => {
            const tipo = f.tipo === 'jogador' ? 'Jogador' : f.modelo_tipo === 'criatura' ? 'Criatura' : 'NPC';
            return botao(f.nome + ' · ' + tipo + ' · ' + saldoPa(f) + '/' + paPorTurno(f) + ' PA',
                () => mesa.sistema.abrirFichaDeJogo(mesa, f.id));
        });
        lista.replaceChildren(...(botoes.length ? botoes : [textoVazio('Nenhum personagem presente nesta cena.')]));
    }
    lista.dataset.rpg9Ficha = '';
    lista.addEventListener('mesa:estado', listar);
    listar();
    mesa.abrirDialogo('Personagens da cena', lista);
}

function abrirDXAvulso(mesa) {
    const { mestre, eu, fichas, sessao_ativa_id: sessao_id = null } = mesa.estado;
    const minha = fichas.find(f => f.tipo === 'jogador' && fichaAcionavel(mesa.estado, f) && f.dono_id === eu);
    const personagem = mestre ? seletor([
        ['', 'Sem ficha'],
        ...fichas.filter(f => fichaAcionavel(mesa.estado, f))
            .map(f => [f.id, f.nome + (f.tipo === 'npc' ? ' · NPC' : '')])
    ], minha?.id ?? '') : null;
    const obterFicha = () => {
        const id = personagem ? personagem.value : minha?.id;
        const estado = mesa.estado;
        return estado.fichas.find(f => f.id === id && fichaAcionavel(estado, f));
    };
    const atributo = seletorAtributo('', true);
    const bonus = entrada('number', '', { min: -9999, max: 9999, placeholder: '0' });
    const valorNaFicha = no('small');
    valorNaFicha.setAttribute('aria-live', 'polite');
    function atualizarAtributos(limparIndisponivel = false) {
        const ficha = obterFicha();
        for (const opcao of atributo.options) {
            opcao.disabled = Boolean(opcao.value) && valorAtributo(ficha, opcao.value) == null;
        }
        if (limparIndisponivel && atributo.selectedOptions[0]?.disabled) atributo.value = '';
        atributo.disabled = !ficha;
        valorNaFicha.textContent = atributo.value
            ? indicarValor(ficha, atributo.value) || 'Atributo indisponível nesta ficha.'
            : '';
    }
    personagem?.addEventListener('change', () => atualizarAtributos(true));
    atributo.addEventListener('change', () => atualizarAtributos());
    atualizarAtributos();
    const campoAtributo = campo('Atributo', atributo);
    campoAtributo.append(valorNaFicha);
    let faces = mesa.estado.faces_dado ?? 20;
    const confirmar = entrada('checkbox');
    const mensagem = no('span');
    const aviso = no('label', null, 'rpg9-checkbox');
    aviso.setAttribute('aria-live', 'polite');
    aviso.append(confirmar, mensagem);
    aviso.hidden = true;
    const { formulario, enviar, cabecalho } = mesa.abrirFormulario('Rolar 1d' + faces, [
        ...(personagem ? [campo('Personagem', personagem)] : []),
        campoAtributo, campo('Bônus ou redutor', bonus), aviso
    ], 'Rolar d' + faces, async () => {
        atualizarDado();
        if (!aviso.hidden && !confirmar.checked) throw new Error('Confirme o novo dado antes de rolar.');
        if (testeDirecionadoPendente(mesa.estado)) throw new Error('Realize o teste pendente no chat.');
        const ficha = obterFicha();
        if (atributo.value && valorAtributo(ficha, atributo.value) == null) {
            throw new Error('O atributo escolhido está indisponível na ficha.');
        }
        try {
            return await mesa.operar('rolar', {
                sessao_id, faces_esperadas: faces, bonus: numero(bonus) ?? 0,
                ficha_id: personagem ? personagem.value || undefined : ficha?.id,
                atributo: atributo.value || undefined
            });
        } catch (erro) {
            if (erro.code === 'P9001') {
                await mesa.atualizar();
                atualizarDado(true);
            }
            throw erro;
        }
    });
    function atualizarDado(reconfirmar = false) {
        const atual = mesa.estado.faces_dado ?? 20;
        if (faces === atual && !reconfirmar) return;
        faces = atual;
        cabecalho.textContent = 'Rolar 1d' + faces;
        enviar.textContent = 'Rolar d' + faces;
        mensagem.textContent = ' O dado da mesa mudou. Confirmo a rolagem com d' + faces + '.';
        aviso.hidden = false;
        confirmar.checked = false;
        confirmar.required = true;
    }
    formulario.addEventListener('mesa:estado', () => {
        atualizarAtributos();
        atualizarDado();
    });
}

function cartasBloqueadas({ mestre, dado_livre, vez, eu, pode_agir_cena }) {
    return pode_agir_cena === false || !mestre && (!dado_livre || Boolean(vez && vez !== eu));
}

function fichaAcionavel({ mestre, eu }, ficha) {
    return !ficha.condicao?.fora && ficha.na_cena !== false && ficha.tipo !== 'modelo' && (ficha.tipo !== 'jogador' || ficha.formacao_confirmada !== false)
        && (mestre || ficha.delegada || ficha.dono_id === eu);
}

function chaveSelecao(mesa, ficha) {
    return ['rpg9-cartas', mesa.sala, mesa.estado.eu, ficha].join(':');
}

function lerSelecao(chave) {
    try {
        const ids = JSON.parse(localStorage.getItem(chave));
        return Array.isArray(ids) ? ids : null;
    } catch {
        return null;
    }
}

function guardarSelecao(chave, ids) {
    try {
        if (ids) localStorage.setItem(chave, JSON.stringify(ids));
        else localStorage.removeItem(chave);
    } catch {
        // A rolagem pode prosseguir quando o navegador bloqueia o armazenamento local.
    }
}

function regraDaAcao(mesa, carta) {
    const regras = no('details', null, 'rpg9-categoria');
    regras.append(no('summary', 'Regra completa · ' + carta.nome), no('p', carta.texto, 'rpg9-texto'),
        no('small', custoDaCarta(carta)), ...detalhesComSimbolos(carta), ...mesa.sistema.regrasDaCarta(carta, mesa.estado));
    return grupo('rpg9-pilha', mesa.sistema.miniaturaCarta(mesa, carta), regras);
}

export function acoesDaFicha(mesa, fichaInicial, aposUso, preparo, compacto) {
    const { turno, sessao_ativa_id: sessao = null, cena_acoes } = mesa.estado;
    const cena = mesa.cenaId;
    const contaTurnos = mesa.estado.turnos_ativos !== false;
    const id = fichaInicial.id;
    const lista = no('fieldset', null, 'rpg9-pilha');
    const equipamentos = no('fieldset', null, 'rpg9-pilha');
    const detalhesBasicas = grupo('rpg9-pilha');
    const painelBasicas=no('details',null,'rpg9-categoria');
    painelBasicas.append(no('summary','Ações básicas'),detalhesBasicas);
    const resumo = no('output', null, 'rpg9-orcamento');
    resumo.setAttribute('aria-live', 'polite');
    const enviar = no('button', 'Confirmar e enviar ao chat');
    enviar.type = 'submit';
    const formulario = no('form', null, 'rpg9-formulario');
    const lembrar = marcar('Lembrar seleção neste navegador', 'sim', false);
    const preferencia = lembrar.querySelector('input');
    const ordemAcoes = no('ol');
    const sequencia = grupo('rpg9-pilha', no('strong', 'Ordem das ações'), ordemAcoes);
    formulario.append(equipamentos, lista, painelBasicas, sequencia, lembrar, resumo, enviar);
    let escolhas = [];
    let ordem = [];
    lembrar.hidden = Boolean(preparo);


    function mostrarOrdem(passos) {
        sequencia.hidden = !passos.length;
        ordemAcoes.replaceChildren(...passos.map(({ carta, custo, limite, multiplicador }, i) => {
            const item = no('li');
            const multiplicado = multiplicador > 1n ? ' (×' + multiplicador + ')' : '';
            const mover = (delta) => {
                [ordem[i], ordem[i + delta]] = [ordem[i + delta], ordem[i]];
                validar();
            };
            const subir = botao('↑', () => mover(-1));
            const descer = botao('↓', () => mover(1));
            subir.disabled = i === 0;
            descer.disabled = i === passos.length - 1;
            subir.setAttribute('aria-label', 'Subir ' + carta.nome + ' da posição ' + (i + 1));
            descer.setAttribute('aria-label', 'Descer ' + carta.nome + ' da posição ' + (i + 1));
            const acoes = grupo('rpg9-acoes', subir, descer);
            if (ordem.lastIndexOf(carta.id) === i) {
                const repetir = botao('Adicionar outro uso', () => {
                    ordem.push(carta.id);
                    validar();
                });
                repetir.disabled = passos.length >= 100 || Boolean(limite) || Boolean(carta.uso?.recarga);
                repetir.setAttribute('aria-label', 'Adicionar outro uso de ' + carta.nome);
                acoes.append(repetir);
            }
            if (ordem.filter(id => id === carta.id).length > 1) {
                acoes.append(botao('Remover este uso', () => {
                    ordem.splice(i, 1);
                    validar();
                }));
            }
            item.append(no('span', carta.nome + (contaTurnos ? ' · ' + custo + ' PA' + multiplicado : '')
                + (limite ? ' · Limite atingido ' + limite : '')), acoes);
            return item;
        }));
    }

    function validar() {
        const estado = mesa.estado;
        const ficha = estado.fichas.find(f => f.id === id);
        const cartas = new Map(estado.cartas.map(c => [c.id, c]));

        const turnos = new Map(Object.entries(ficha?.usos_cartas_turno ?? {}));
        const cenas = new Map(Object.entries(ficha?.usos_cartas_cena ?? {}));
        const categorias = new Map(Object.entries(ficha?.usos_categorias_turno ?? {}));
        const usosNaCena = (id, usos) => cenas.get(id) === true ? Math.max(1, usos) : cenas.get(id) ?? 0;

        for (const { carta, rotulo, usar, atualizarRolagem, pessoa } of escolhas) {
            const info = ficha && disponibilidade(estado, ficha, carta, 'usar', pessoa?.value);
            // Uma recarga por alvo deve permitir a troca da pessoa atendida.
            usar.disabled = !info || Boolean(pessoa ? disponibilidade(estado, ficha, carta).motivo : info.motivo);
            if (usar.disabled && usar.checked) {
                usar.checked = false;
                atualizarRolagem();
            }
            rotulo.textContent = carta.nome + ' · ' + (info?.texto ?? 'Ficha indisponível');
        }

        const marcadas = escolhas.filter(a => !a.usar.disabled && a.selecionada());
        const porId = new Map(marcadas.map(a => [a.carta.id, a]));
        ordem = ordem.filter(id => porId.has(id));
        for (const id of porId.keys()) if (!ordem.includes(id)) ordem.push(id);
        const selecionadas = ordem.map(id => porId.get(id));
        const passos = selecionadas.map(({ carta }) => {
            const categoria = categoriaDaCarta(carta);
            const usos = turnos.get(carta.id) ?? 0;
            const usosCena = usosNaCena(carta.id, usos);
            const usosCategoria = categorias.get(categoria) ?? 0;
            const calculo = calcularUso(contaTurnos, carta, usos, usosCena, usosCategoria);
            turnos.set(carta.id, usos + 1);
            cenas.set(carta.id, usosCena + 1);
            categorias.set(categoria, usosCategoria + 1);
            return { carta, ...calculo };
        });
        if (!compacto) mostrarOrdem(passos);
        const custo = passos.reduce((total, passo) => total + passo.custo, 0n);
        const esgotada = passos.find(passo => passo.limite);
        const disponivel = ficha ? saldoPa(ficha) : 0;
        const falta = custo - BigInt(disponivel);
        const consumos = new Map();
        for (const { carta } of selecionadas) {
            consumos.set(carta.id, (consumos.get(carta.id) ?? 0) + consumoPorUso(carta));
        }
        const tatica = estado.tatica && selecionadas.find(a => a.carta.tatica);
        enviar.textContent = tatica ? 'Prévia no mapa' : compacto ? 'Confirmar' : 'Confirmar e enviar ao chat';
        const semDoses = [...consumos].some(([id, gasto]) => gasto > (ficha?.estoque?.[id]?.quantidade ?? 0));
        const custos = {};
        for (const { carta } of selecionadas) for (const [k,v] of Object.entries(carta.uso?.custo ?? {})) custos[k]=(custos[k] ?? 0)+v;
        const semSaldo = Object.entries(custos).find(([k,v]) => (ficha?.forcas?.[k]?.atual ?? -1)<v);
        let erro = '';
        if (cena !== mesa.cenaId || turno !== estado.turno || sessao !== (estado.sessao_ativa_id ?? null)) {
            erro = 'O turno ou a sessão mudou. Abra o seletor novamente.';
        } else if (contaTurnos !== (estado.turnos_ativos !== false)) {
            erro = 'A contagem mudou. Abra o seletor novamente.';
        } else if (cena_acoes !== estado.cena_acoes) {
            erro = 'O mestre iniciou outra cena. Abra o seletor novamente.';
        } else if (!ficha || !fichaAcionavel(estado, ficha) || cartasBloqueadas(estado)) {
            erro = ficha?.condicao?.fora ? 'Personagem fora de jogo.'
                : ficha?.formacao_confirmada === false ? 'Confirme a formação antes de agir.'
                : ficha?.na_cena === false || estado.pode_agir_cena === false ? 'Ações indisponíveis nesta cena.'
                : 'Aguarde o mestre liberar a ação para esta ficha.';
        } else if (tatica && selecionadas.length !== 1) {
            erro = 'Prepare uma ação tática por vez.';
        } else if (tatica?.rolar && !tatica.rolar.checked) {
            erro = 'Marque a rolagem da ação tática.';
        } else if (preparo?.some(a => !porId.has(a.id))) {
            erro = 'A configuração está incompleta. Confira a disponibilidade de todas as cartas.';
        } else if (!compacto && selecionadas.some(a => preparo?.some(p => p.id === a.carta.id && p.alvo_id)
            && a.rolar?.checked && !a.alvo?.value)) {
            erro = 'Escolha um alvo atual para repetir a ação.';
        } else if (selecionadas.some(({ carta }) => !(carta.basica ? ficha.acoes_basicas : ficha.cartas)?.includes(carta.id)
            || cartas.get(carta.id)?.revisao !== carta.revisao)) {
            erro = 'Uma carta selecionada mudou. Abra o seletor novamente.';
        } else if (testeDirecionadoPendente(estado) && selecionadas.some(a => a.rolar?.checked)) {
            erro = 'Desmarque a rolagem das cartas ou realize o teste pendente no chat.';
        } else if (selecionadas.some(a => a.alvo?.value && !a.alvo.disabled && !estado.alvos_ataque?.some(f => f.id === a.alvo.value))) {
            erro = 'O alvo saiu da cena. Escolha outro personagem.';
        } else if (selecionadas.some(a => a.pessoa && a.carta.recargas?.[a.pessoa.value] > 0)) {
            erro = 'A pessoa atendida está em recarga.';
        } else if (selecionadas.some(a => a.pessoa && !a.pessoa.value)) {
            erro = 'Escolha a pessoa atendida.';
        } else if (selecionadas.some(a => a.pessoa && a.alvo?.value && !a.alvo.disabled && a.alvo.value !== a.pessoa.value)) {
            erro = 'Escolha a mesma pessoa no alvo do ataque e no limite por pessoa.';
        } else if (selecionadas.length > 100) {
            erro = 'Selecione até 100 ações por envio.';
        } else if (semDoses) {
            erro = 'Doses ou cargas insuficientes para todos os usos.';
        } else if (semSaldo) {
            erro = semSaldo[0] + ' insuficiente para esta ação.';
        } else if (esgotada) {
            erro = esgotada.carta.nome + ' atingiu o limite de usos ' + esgotada.limite + '.';
        } else if (contaTurnos && falta > 0 && selecionadas.length) {
            erro = 'PA insuficiente · faltam ' + falta + ' PA.';
        }
        if (compacto) {
            const escolha = escolhas[0];
            erro ||= compacto.bloqueio(escolha);
            compacto.mostrar(erro);
        }
        resumo.value = [...(contaTurnos ? [ficha && 'Disponíveis: ' + disponivel + '/' + paPorTurno(ficha) + ' PA',
            ficha?.pa_reservado > 0 && 'Proteções: ' + ficha.pa_reservado + ' PA reservados',
            'Selecionados: ' + custo + ' PA'] : ['Sem contagem de PA']),
            ...Object.entries(custos).map(([k,v]) => 'Custo ' + v + ' ' + k),
            ...selecionadas.filter(a => a.alvo?.value && !a.alvo.disabled)
                .map(({ carta, alvo }) => carta.nome + ' → ' + alvo.selectedOptions[0].textContent),
            erro].filter(Boolean).join(' · ');
        resumo.dataset.excedido = String(Boolean(erro));
        enviar.disabled = Boolean(erro) || !selecionadas.length || enviar.hasAttribute('aria-busy');
        return erro || !selecionadas.length ? null : {
            ficha_id: ficha.id, revisao: ficha.revisao, turno, turnos_ativos: contaTurnos, sessao_id: sessao, cena_id: cena, cena_acoes,
            acoes: selecionadas.map(({ carta, rolar, bonus, alvo, atributoDefesa, pessoa }) => ({
                id: carta.id, revisao: carta.revisao, rolar: Boolean(rolar?.checked),
                bonus: rolar?.checked ? numero(bonus) ?? 0 : 0,
                ...(pessoa && { pessoa_recarga: pessoa.value }),
                ...(tatica && atributoDefesa && {atributo_defesa: atributoDefesa.value || null}),
                ...(alvo?.value && !alvo.disabled && {alvo_id: alvo.value, atributo_defesa: atributoDefesa.value || null})
            }))
        };
    }

    function montarAcao(carta, salvas, destino = lista) {
        const item = grupo('rpg9-bloco');
        item.dataset.rpg9Acao = carta.id;
        const marcarUso = marcar(carta.nome, carta.id, (!contaTurnos || carta.pa != null) && Boolean(salvas?.includes(carta.id)));
        const usar = marcarUso.querySelector('input'), rotulo = marcarUso.querySelector('span');
        const consumo = consumoPorUso(carta);
        const ficha = mesa.estado.fichas.find(f => f.id === id);
        const estoque = ficha?.estoque?.[carta.id]?.quantidade ?? 0;
        usar.disabled = (contaTurnos && carta.pa == null) || consumo > estoque;
        if (usar.disabled) usar.checked = false;
        if (contaTurnos && carta.pa == null) marcarUso.title = 'Defina o custo em PA na carta ou use a ação manualmente.';
        if (!compacto) item.append(marcarUso, regraDaAcao(mesa, carta));
        const selecionada = () => usar.checked;
        const recarga = carta.uso?.recarga;
        if (recarga) item.append(no('small', frequenciasNarrativas[recarga]));
        const pessoa = recarga === 'pessoa_dia' ? seletorPessoaAtendida(mesa.estado) : null;
        const campoPessoa = pessoa ? campo('Pessoa atendida', pessoa) : null;
        if (campoPessoa) item.append(campoPessoa);
        let rolar, bonus, detalhe, alvo, atributoDefesa, campoAtributo;
        if ((carta.rolar_acerto || carta.faixas) && (!contaTurnos || carta.pa != null)) {
            const rotuloEfeito = rotuloDoEfeito(carta).toLowerCase();
            const rotuloRolagem = carta.rolar_acerto
                ? (carta.faixas ? 'Rolar acerto e ' + rotuloEfeito : 'Rolar acerto')
                : 'Rolar ' + rotuloEfeito;
            const marcarRolagem = marcar(rotuloRolagem, carta.id, true);
            rolar = marcarRolagem.querySelector('input');
            bonus = entrada('number', '', { min: -9999, max: 9999, placeholder: '0' });
            const formulas = [
                carta.rolar_acerto && 'Acerto · ' + formulaDeAcerto(carta),
                carta.faixas && rotuloDoEfeito(carta) + ' · ' + formulaDeEfeito(carta)
            ].filter(Boolean);
            detalhe = grupo('rpg9-pilha', no('small', formulas.join('  |  ')), marcarRolagem,
                campo(carta.rolar_acerto && !carta.faixas ? 'Ajuste de acerto' : 'Ajuste de ' + rotuloEfeito, bonus));
            if (carta.rolar_acerto && (carta.invocacao || Object.keys(carta.uso?.consequencia ?? {}).length)) {
                const pessoas = (mesa.estado.alvos_ataque ?? []).filter(f => f.id !== id);
                alvo = seletor([['','Escolher em Resultados das cartas'], ...pessoas.map(f => [f.id, f.nome + (f.tipo==='npc' ? ' · NPC' : '')])]);
                atributoDefesa = seletorAtributo(carta.uso?.defesa_alvo ?? 'A', true);
                campoAtributo = campo('Atributo da defesa', atributoDefesa);
                detalhe.append(campo(mesa.estado.tatica && carta.tatica ? 'Mira inicial' : 'Alvo do ataque', alvo), ...(compacto ? [] : [mapaDeAlvos(mesa, alvo, carta.nome)]), campoAtributo);
                alvo.setAttribute('aria-label','Alvo do ataque · '+carta.nome);
                atributoDefesa.setAttribute('aria-label','Atributo da defesa · '+carta.nome);
            }
            item.append(detalhe);
        }
        function atualizarRolagem() {
            const escolhida = selecionada();
            if (pessoa) campoPessoa.hidden = pessoa.disabled = !escolhida;
            if (detalhe) {
                detalhe.hidden = !escolhida;
                rolar.disabled = !escolhida;
                bonus.disabled = !escolhida || !rolar.checked;
                if (alvo) {
                    alvo.disabled = !escolhida || !rolar.checked;
                    alvo.dataset.rpg9AlvoPreparado = String(!alvo.disabled);
                    campoAtributo.hidden = alvo.disabled || (!alvo.value && !(mesa.estado.tatica && carta.tatica));
                    atributoDefesa.disabled = campoAtributo.hidden || Boolean(carta.uso?.defesa_alvo);
                }
            }
        }
        item.addEventListener('change', atualizarRolagem);
        destino.append(item);
        return { carta, selecionada, usar, rolar, bonus, rotulo, atualizarRolagem, alvo, atributoDefesa, pessoa };
    }

    function linhaDoExemplar(carta, estoque) {
        const texto = estadoDoExemplar(carta, estoque);
        return texto ? [no('small', texto)] : [];
    }

    function atualizarCartas() {
        const { cartas, fichas: atuais } = mesa.estado;
        const ficha = atuais.find(f => f.id === id);
        const salvas = preparo?.map(a => a.id) ?? lerSelecao(chaveSelecao(mesa, id));
        preferencia.checked = salvas !== null;
        ordem = [...(salvas ?? [])];
        detalhesBasicas.replaceChildren();
        lista.replaceChildren(no('legend', 'Cartas prontas na Mão'));
        equipamentos.replaceChildren(no('legend', 'Equipamentos'));
        escolhas = [];
        for (const carta of cartas) {
            if (preparo && !salvas.includes(carta.id)) continue;
            if (carta.basica && ficha?.acoes_basicas?.includes(carta.id)) {
                escolhas.push(montarAcao(carta, salvas, detalhesBasicas));
            } else if (!carta.basica && ficha?.cartas.includes(carta.id) && (!carta.uso?.empunhar || ficha.estoque?.[carta.id]?.empunhada) && (ficha.estoque?.[carta.id]?.quantidade ?? 1)>0) {
                const reserva = reservaPa(carta);
                const destino = ficha.estoque?.[carta.id]?.empunhada ? equipamentos : lista;
                if (reserva) {
                    const regra = regraDaAcao(mesa, carta);
                    destino.append(grupo('rpg9-bloco', no('strong', carta.nome), regra,
                        no('small', contaTurnos ? reserva + ' PA reservados por turno' : 'Proteção equipada'),
                        ...linhaDoExemplar(carta, ficha.estoque?.[carta.id])));
                } else escolhas.push(montarAcao(carta, salvas, destino));
            } else if (!carta.basica && ficha?.mao?.includes(carta.id) && !ficha.descarte?.includes(carta.id)) {
                const estoque = ficha.estoque?.[carta.id];
                const motivo = estoque?.preparo ? 'Em preparo · ' + estoque.preparo + ' turno(s)'
                    : !estoque?.quantidade ? 'Sem doses ou cargas' : carta.uso?.empunhar && !estoque.empunhada ? 'Precisa equipar' : 'Indisponível';
                const destino = estoque?.empunhada ? equipamentos : lista;
                destino.append(grupo('rpg9-bloco', no('strong', carta.nome), no('small', motivo), regraDaAcao(mesa, carta),
                    ...linhaDoExemplar(carta, estoque)));
            }
        }
        equipamentos.hidden = equipamentos.childElementCount === 1;
        painelBasicas.hidden = detalhesBasicas.childElementCount === 0;
        lista.hidden = lista.childElementCount === 1;
        if (preparo) {
            painelBasicas.open = true;
            for (const a of escolhas) {
                const config = preparo.find(p => p.id === a.carta.id);
                if (a.rolar && config.rolar != null) a.rolar.checked = config.rolar;
                if (a.bonus && config.bonus != null) a.bonus.value = config.bonus;
                if (a.alvo && config.alvo_id) a.alvo.value = config.alvo_id;
                if (a.pessoa && config.pessoa_recarga) a.pessoa.value = config.pessoa_recarga;
                if (a.atributoDefesa && !a.carta.uso?.defesa_alvo && 'atributo_defesa' in config)
                    a.atributoDefesa.value = config.atributo_defesa ?? '';
            }
        }
        escolhas.forEach(a => a.atualizarRolagem());
        if (compacto && escolhas.length) {
            const a = escolhas[0];
            // Os próprios campos usados na validação e no envio da ficha.
            formulario.replaceChildren();
            formulario.addEventListener('change', a.atualizarRolagem, true);
            compacto.montar(formulario, a, enviar, validar);
        }
        validar();
    }

    preferencia.addEventListener('change', () => {
        if (!preferencia.checked) guardarSelecao(chaveSelecao(mesa, id), null);
    });
    formulario.addEventListener('change', validar);
    formulario.addEventListener('mesa:estado', validar);
    formulario.addEventListener('submit', async evento => {
        evento.preventDefault();
        const dados = validar();
        if (!dados || enviar.disabled) return;
        const carta = mesa.estado.cartas.find(c => c.id === dados.acoes[0].id);
        if (mesa.estado.tatica && carta?.tatica) {
            prepararTatica(mesa, dados, carta, compacto?.concluir);
            return;
        }
        const chave = chaveSelecao(mesa, dados.ficha_id);
        const ids = preferencia.checked ? dados.acoes.map(acao => acao.id) : null;
        if (await mesa.executar(enviar, () => mesa.operar('usar_cartas', dados))) {
            if (!preparo) guardarSelecao(chave, ids);
            lembrarAcao(mesa, id, dados.acoes);
            aposUso();
        } else validar();
    });
    // A ficha pode precisar de novos controles após uma sincronização.
    // Conservar a sequência também quando a mesma carta aparece várias vezes.
    formulario.lerOrdem = () => [...ordem];
    formulario.restaurarOrdem = ids => {
        ordem = [...ids];
        validar();
    };
    atualizarCartas();
    return formulario;
}

export function criarTeste(mesa, { base, preparar = false } = {}) {
    const jogadores=mesa.estado.jogadores.filter(j => preparar || j.na_cena !== false), fichas=mesa.estado.fichas.filter(f => preparar || f.na_cena !== false);
    const sessao_id = mesa.estado.sessao_ativa_id ?? null;
    const titulo = entrada('text', base?.titulo ?? '', { maxLength: 200, required: preparar });
    const modo = seletor(Object.entries(modos).map(([chave, [nome]]) => [chave, nome]), base?.modo);
    const nd = entrada('number', base?.nd ?? 13, { required: true, min: -2147483648, max: 2147483647 });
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

    const regras=base?.regras_grupo ?? {};
    const todos=marcar('Cada participante precisa passar', 'sim',regras.todos);
    const somar=marcar('Somar os resultados dos participantes antes de comparar com a dificuldade', 'sim',regras.somar);
    const automatico=marcar('Calcular a margem cumulativa pelos resultados', 'sim',regras.automatico);
    const maximo=entrada('number',regras.maximo,{min:1,max:9999}), minimo=entrada('number',regras.minimo,{min:1,max:9999});
    const insistencia=entrada('number',regras.insistencia,{min:1,max:9999});
    const grupoTeste=no('details',null,'rpg9-categoria');
    grupoTeste.append(no('summary','Regras de grupo e insistência'),todos,somar,automatico,campo('Máximo de jogadas do grupo',maximo),
        campo('Mínimo de jogadas por jogador',minimo),campo('Custo em FM a partir da segunda tentativa individual',insistencia));
    const campos = [grupoTeste,
        campo(preparar ? 'Nome da tarefa' : 'O que está em jogo (opcional)', titulo),
        campo('Tipo de teste', modo), nota, grupo('rpg9-grade', ndCampo, metaCampo)
    ];
    if (preparar) campos.push(no('small', 'Você escolhe quem participa quando abrir o teste.'));
    else campos.push(selecao, oponenteCampo, bonus.elemento);
    mesa.abrirFormulario(preparar ? 'Preparar tarefa' : 'Criar teste', campos,
        preparar ? 'Salvar tarefa' : 'Abrir teste', async () => {
        const parametros = {
            regras_grupo: {...(somar.querySelector('input').checked && {somar:true}),...(todos.querySelector('input').checked && {todos:true}),...(automatico.querySelector('input').checked && {automatico:true}),
                ...(numero(maximo) && {maximo:numero(maximo)}),...(numero(minimo) && {minimo:numero(minimo)}),...(numero(insistencia) && {insistencia:numero(insistencia)})},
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

export function mostrarTeste(mesa, teste) {
    const { mestre, eu, vez } = mesa.estado;
    const aberto = teste.situacao === 'aberto';
    const testePendente = testeDirecionadoPendente(mesa.estado);
    const cabecalho = grupo('rpg9-linha', no('h4', teste.titulo),
        no('small', aberto ? 'Etapa ' + teste.etapa : nomesDecisao[teste.situacao]));
    const secao = no('article', null, 'rpg9-bloco');
    secao.append(cabecalho, no('p', resumirTeste(teste), 'rpg9-resultado'));
    const regras=teste.regras_grupo ?? {};
    const regrasVisiveis=[regras.somar && 'Somar resultados do grupo',regras.todos && 'Todos devem passar',regras.maximo && 'Até '+regras.maximo+' jogadas do grupo',
        regras.minimo && 'Pelo menos '+regras.minimo+' por participante',regras.insistencia && 'Nova tentativa custa '+regras.insistencia+' FM',
        regras.automatico && 'Margem cumulativa calculada'];
    if (regrasVisiveis.some(Boolean)) secao.append(no('small',regrasVisiveis.filter(Boolean).join(' · ')));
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
                ? '1d' + (teste.faces_dado ?? 10) + ' → ' + dado + ' ' + sinal(jogada.bonus) + parcelasDosEfeitos(jogada) + ' = ' + totalDaJogada(jogada)
                : (jogada.estado === 'liberada' ? 'Liberada' : 'Aguardando aprovação') +
                    ' · ' + jogada.atributo + ' · ' + sinal(jogada.bonus);
            const conta = no('small');
            textoComEfeitos(mesa, conta, resultado);
            const linha = grupo('rpg9-bloco', grupo('rpg9-linha', no('strong', nome), conta));
            if (jogada.descricao) linha.append(no('p', jogada.descricao, 'rpg9-texto'));
            if (mestre && mesa.hibrido49 && jogada.estado === 'liberada' && jogada.usuario_id !== eu) {
                linha.append(botao('Registrar pela mesa · '+jogada.nome, b => mesa.executar(b, () =>
                    mesa.operar('rolar_teste', {...dadosEtapa(teste), jogador49:jogada.usuario_id, lado49:jogada.lado}))));
            }
            if (mestre && jogada.estado === 'proposta') {
                linha.append(grupo('rpg9-acoes', botao('Revisar e liberar', () => revisar(mesa, teste, jogada))));
            }
            lista.append(linha);
        }
        secao.append(lista);
        const acoes = no('div', null, 'rpg9-acoes');
        if (proprioPapel && !testePendente && (!propria || propria.estado === 'proposta')) {
            acoes.append(botao(propria ? 'Editar proposta' : 'Propor jogada',
                () => propor(mesa, teste, propria), 'rpg9-primario'));
        }
        if (propria?.estado === 'liberada' && !testePendente) {
            const aguardaVez = !mestre && proprioPapel === 'ativo' && Boolean(vez && vez !== eu);
            const rolar = botao(aguardaVez ? 'Aguardando sua vez' : 'Rolar d' + (teste.faces_dado ?? 10), b =>
                mesa.executar(b, () => mesa.operar('rolar_teste', dadosEtapa(teste))), 'rpg9-primario');
            const ficha = mesa.estado.fichas.find(f => f.dono_id === eu && f.tipo === 'jogador');
            const motivo = motivoRestricao(ficha, proprioPapel === 'passivo' ? 'defender' : 'teste');
            rolar.disabled = aguardaVez || Boolean(motivo);
            acoes.append(rolar);
            if (motivo) acoes.append(no('small', motivo));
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
            const totais = registro.totais.map(t => t.nome +
                (t.dado == null ? ' ' : ' · d' + teste.faces_dado + ' → ' + t.dado + ' = ') + t.total +
                (t.efeitos_aplicados?.length ? ' (E' + t.efeitos_aplicados.join(',E') + ')' : '')).join(' · ');
            item.append(no('strong', 'Etapa ' + registro.etapa + ' · ' + nomesDecisao[registro.decisao] +
                (registro.margem != null ? ' · +' + registro.margem : '')));
            if (registro.soma_grupo != null) item.append(no('p','Soma do grupo · ' + registro.soma_grupo));
            if (totais) {
                const resumo = no('p');
                textoComEfeitos(mesa, resumo, totais);
                item.append(resumo);
            }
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
        campo('Bônus aprovado', bonus, 'Aplique ajustes manuais aqui. A mesa acrescenta os efeitos quando o dado roda.')
    ], 'Liberar d' + (teste.faces_dado ?? 10), () => mesa.operar('liberar', {
        ...dadosEtapa(teste), id: jogada.id, bonus: numero(bonus), bonus_anterior: jogada.bonus,
        atributo: jogada.atributo, descricao: jogada.descricao
    }));
}

function rolarNpc(mesa, teste) {
    const obterFicha = () => mesa.estado.fichas.find(f => f.id === teste.npc_id);
    const { atributo, bonus, elemento } = camposBonus(obterFicha, teste.atributo_npc, teste.bonus_npc);
    const cartas = mesa.estado.cartas.filter(c => obterFicha()?.cartas.includes(c.id));
    const carta = seletor([['', 'Nenhuma'], ...cartas.map(c => [c.id, c.nome])], '');
    const aviso = no('output');
    const indicar = () => { aviso.textContent = motivoRestricao(obterFicha(), 'defender', cartas.find(c => c.id === carta.value)); };
    carta.addEventListener('change', indicar);
    indicar();
    const campos = [elemento, ...(cartas.length ? [campo('Carta ou habilidade do NPC', carta)] : []), aviso];
    mesa.abrirFormulario('Defesa de ' + teste.npc, campos, 'Rolar d' + (teste.faces_dado ?? 10),
        () => mesa.operar('rolar_npc', {
            ...dadosEtapa(teste), atributo: atributo.value, bonus: numero(bonus), carta_id: carta.value || null
        }));
}

function fecharEtapa(mesa, teste) {
    const resultados = teste.jogadas.filter(j => j.dado).map(j => j.nome + ' ' + totalDaJogada(j));
    const opcoes = [['concluido', 'Concluir o teste'], ['encerrado', 'Encerrar tentativa']];
    if (teste.meta != null || teste.regras_grupo?.todos || teste.regras_grupo?.minimo) opcoes.unshift(['continuar', 'Abrir próxima etapa']);
    const decisao = seletor(opcoes, resultados.length ? opcoes[0][0] : 'encerrado');
    const margem = entrada('number', null, {
        min: teste.modo === 'disputa_acumulada' ? 1 : 0, required: true
    });
    const margemCampo = campo('Margem a somar', margem, 'Anote a margem determinada pelo mestre.');
    const nota = entrada('textarea', '', { maxLength: 1000, rows: 4 });
    function atualizar() {
        margemCampo.hidden = margem.disabled = teste.meta == null || teste.regras_grupo?.automatico || decisao.value === 'encerrado';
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
