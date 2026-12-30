import { imprimirFicha } from './rpg9-bestiario.js?v=2';
import { podeImprovisar, proporImproviso } from './rpg9-improvisacao.js?v=3';
import { abrirHistorico } from './rpg9-historico.js?v=3';
import { painelIntervencao, podeIntervir } from './rpg9-intervencao.js?v=5';
import { abrirIdentificacao } from './rpg9-identificacao.js?v=1';
import { abrirComercio, resumoComercio } from './rpg9-comercio.js?v=2';
import { abrirExperiencia, resumoXP } from './rpg9-xp.js?v=1';
import { seloFase } from './rpg9-chefes.js?v=3';
import { atributos, botao, grupo, no, paPorTurno, reservas, saldoPa, textoVazio } from './rpg9-ui.js?v=8';
import { mostrarAvatar } from './rpg9-midia.js?v=3';
import { editarFicha, regrasDaCarta, visualDaCarta } from './rpg9-fichas.js?v=56';
import { habilidades } from './rpg9-disponibilidade.js?v=18';
import { habilidade, miniaturaModelo, estruturasDaFicha } from './rpg9-estruturas.js?v=29';
import { acoesDaFicha } from './rpg9-jogadas.js?v=55';
import { abrirEfeito, efeitosNaFicha, ajudaNaCondicao, nomeDoEfeito } from './rpg9-efeitos.js?v=15';
import { condicoesNaFicha } from './rpg9-condicoes.js?v=7';
import { situacaoFicha } from './rpg9-aventura.js?v=29';
import { mostrarDefesas } from './rpg9-defesas.js?v=23';
import { testesNoChat } from './rpg9-testes-direcionados.js?v=22';

function fichaAutorizada(mesa, id) {
    const { fichas, mestre, eu } = mesa.estado;
    return fichas.find(f => f.id === id && f.tipo !== 'modelo' && (mestre || f.delegada || f.dono_id === eu));
}

function podeEditarNaCena(mesa, ficha) {
    return Boolean(!ficha?.delegada && ficha?.na_cena && mesa.estado.pode_agir_cena !== false && !mesa.trocaPendente);
}

function abrirEditorDaFicha(mesa, id) {
    const ficha = fichaAutorizada(mesa, id);
    if (!podeEditarNaCena(mesa, ficha)) return;
    const pino = mesa.cena.botoes.get(id);
    if (pino) {
        mesa.cena.selecionar(id);
        pino.focus({ preventScroll: true });
    }
    editarFicha(mesa, { ficha });
}

function barra(sigla, nome, atual, total) {
    const indicador = no('progress');
    indicador.max = Math.max(1, total);
    indicador.value = Math.min(indicador.max, Math.max(0, atual));
    indicador.setAttribute('aria-label', nome + ' · ' + atual + ' de ' + total);
    const linha = grupo('rpg9-reserva-visual', grupo('rpg9-linha', no('strong', sigla), no('span', atual + '/' + total)), indicador);
    linha.dataset.reserva = sigla;
    return linha;
}

function resumo(mesa, ficha) {
    const barras = reservas.map(([sigla, nome]) => {
        const forca = ficha.forcas[sigla];
        const atual = forca.atual + (ficha.ajustes_ativos?.[sigla]?.delta ?? 0);
        return barra(sigla, nome, atual, forca.maximo);
    });
    if (mesa.estado.turnos_ativos !== false) barras.push(barra('PA', 'Pontos de ação disponíveis', saldoPa(ficha), paPorTurno(ficha)));
    const status = [situacaoFicha(ficha), mesa.estado.turnos_ativos === false && 'Sem contagem de PA',
        ficha.pa_reservado > 0 && ficha.pa_reservado + ' PA reservados'].filter(Boolean);
    const valores = no('dl', null, 'rpg9-atributos-visuais');
    for (const [sigla, nome] of atributos) {
        const atual = ficha.atuais?.[sigla] ?? ficha.atributos?.[sigla];
        const efetivo = atual == null ? '—' : atual + (ficha.ajustes_ativos?.[sigla]?.delta ?? 0);
        valores.append(grupo('rpg9-atributo-visual', no('dt', nome), no('dd', efetivo)));
    }
    return grupo('rpg9-pilha', no('p', 'Nível ' + ficha.nivel + ' · ' + (ficha.pontos_evolucao ?? 0) + ' PE'),
        ...(ficha.xp_progressao?[no('small',resumoXP(ficha.xp_progressao))]:[]),
        ...(ficha.comercio_saldos?.length?[no('small','Saldo: '+resumoComercio(ficha.comercio_saldos))]:[]),
        grupo('rpg9-reservas-visuais', ...barras), ...status.map(texto => no('small', texto)),
        no('h3', 'Atributos efetivos'), valores);
}

function cartasReveladas(mesa, id) {
    const cartas = (mesa.estado.cartas_em_jogo ?? []).filter(c => c.ficha_id === id);
    const painel = grupo('rpg9-pilha', no('h3', 'Cartas reveladas'));
    if (cartas.length) painel.append(grupo('rpg9-miniaturas', ...cartas.map(c => {
        const miniatura = mesa.sistema.miniaturaCarta(mesa, c, { reveladaPor: id });
        if (!mesa.estado.mestre) return miniatura;
        const { cena_acoes, sessao_ativa_id } = mesa.estado;
        return grupo('rpg9-pilha', miniatura, botao('Ocultar', b => mesa.executar(b, async () => {
            await mesa.operar('ocultar_carta', { ficha_id: id, carta_id: c.carta_id, cena_acoes, sessao_id: sessao_ativa_id });
            atualizarFichaDeJogo(mesa, true);
        })));
    })));
    else painel.append(textoVazio('Nenhuma carta revelada por este personagem na cena.'));
    return painel;
}

function visibilidade(mesa, ficha, opcoes) {
    const e = mesa.estado;
    const painel = grupo('rpg9-pilha', no('h3', 'Visibilidade na cena'),
        no('small', 'Vale para os outros jogadores desta cena. O mestre e o dono mantêm acesso à ficha.'));
    const pedido = { ficha_id: ficha.id, revisao: opcoes.revisao, cena_id: mesa.cenaId ?? null,
        sessao_id: e.sessao_ativa_id, cena_acoes: e.cena_acoes };
    for (const [campo, nome] of [['geral', 'Estado geral'], ['reservas', 'FV, FM e FE'],
        ['atributos', 'Atributos Base e Atual'], ['estruturas', 'Raça, arquétipo e habilidades'],
        ['usos', 'Revelar cartas ao usar']]) {
        const aberto = opcoes[campo];
        const alternar = botao(aberto ? 'Sim' : 'Não', b => mesa.executar(b, async () => {
            await mesa.operar('visibilidade_ficha', { ...pedido, campo, mostrar: !aberto });
            atualizarFichaDeJogo(mesa, true);
            mesa.fichaJogo.querySelector('[data-visibilidade="' + campo + '"]')?.focus({ preventScroll: true });
        }));
        alternar.setAttribute('role', 'switch');
        alternar.setAttribute('aria-label', nome);
        alternar.setAttribute('aria-checked', String(aberto));
        alternar.dataset.visibilidade = campo;
        painel.append(grupo('rpg9-linha', no('span', nome), alternar));
    }
    painel.append(no('small', 'A última opção vale para os próximos usos. Para retirar cartas já expostas, use Cartas reveladas.'),
        no('h3', 'Condições'));
    const efeitos = e.efeitos.filter(x => x.ativo && !x.carta_id && (x.cena_id ?? null) === (mesa.cenaId ?? null)
        && x.alvos.some(a => a.id === ficha.id && a.ativo));
    for (const x of efeitos) {
        const alternar = botao(x.publico ? 'Ocultar da Cena' : 'Mostrar na Cena', b => mesa.executar(b, async () => {
            await mesa.operar('visibilidade_efeito', { id: x.id, publico: !x.publico });
            atualizarFichaDeJogo(mesa, true);
        }));
        painel.append(grupo('rpg9-linha', no('span', nomeDoEfeito(x)), alternar));
    }
    painel.append(no('small', efeitos.length ? 'A alteração vale para todos os alvos desta condição.' : 'Nenhuma condição ativa da cena.'));
    return painel;
}

function dadosPublicos(painel, dados) {
    if (dados.estado) painel.append(no('strong', dados.estado));
    if (dados.forcas) painel.append(grupo('rpg9-reservas-visuais', ...reservas.map(([sigla, nome]) =>
        barra(sigla, nome, dados.forcas[sigla].atual, dados.forcas[sigla].maximo))));
    if (dados.atributos) {
        const lista = no('dl', null, 'rpg9-atributos-visuais');
        for (const [sigla, nome] of atributos) {
            const base = dados.atributos[sigla] ?? '—';
            const atual = dados.atuais?.[sigla] ?? base;
            lista.append(grupo('rpg9-atributo-visual', no('dt', nome), no('dd', base + ' / ' + atual)));
        }
        painel.append(no('h3', 'Atributos · Base / Atual'), lista);
    }
}

function condicaoAtual(mesa, id, ficha, voltar) {
    const painel = grupo('rpg9-pilha', no('h3', 'Condição atual'));
    if (ficha) {
        const efeitos = efeitosNaFicha(mesa, ficha, voltar);
        const condicoes = condicoesNaFicha(mesa, ficha, voltar);
        const situacao = situacaoFicha(ficha);
        if (situacao) painel.append(no('strong', situacao));
        if (efeitos) painel.append(efeitos);
        if (condicoes) painel.append(condicoes);
    } else {
        dadosPublicos(painel, mesa.estado.consultas[id]);
        for (const efeito of mesa.estado.efeitos ?? []) {
            if (!efeito.ativo || !efeito.visivel_na_cena || !efeito.alvos.some(a => a.id === id && a.ativo)) continue;
            const abrir = botao(nomeDoEfeito(efeito), b => abrirEfeito(mesa, efeito.numero, b, voltar), 'rpg9-link');
            const ajuda = ajudaNaCondicao(mesa, efeito);
            painel.append(grupo('rpg9-bloco', abrir, ...(ajuda ? [ajuda] : [])));
        }
    }
    if (painel.childElementCount === 1) painel.append(textoVazio('Nenhuma condição disponível para consulta.'));
    return painel;
}

function miniaturaPersonagem(mesa, ficha) {
    const { id } = ficha;
    return mesa.sistema.miniaturaCarta(mesa, ficha, {
        personagem: id, tipo: 'Personagem',
        montar: atual => visualDaCarta({ nome: atual.nome, tipo: 'Personagem' }, mesa.estado, {
            formato: 'personagem', regras: [resumo(mesa, atual)]
        })
    });
}

export function cartasPermanentes(mesa, ficha) {
    const cartas = [miniaturaPersonagem(mesa, ficha)];
    for (const [id, tipo] of [[ficha.raca_id, 'Raça'], [ficha.arquetipo_id, 'Arquétipo']]) {
        const modelo = id && mesa.estado.estruturas?.find(m => m.id === id);
        if (modelo) cartas.push(miniaturaModelo(mesa, ficha, modelo, tipo));
    }
    return cartas;
}

export function fecharFichaDeJogo(mesa) {
    const painel = mesa.fichaJogo;
    if (!painel) return;
    mesa.consultaFichaJogo = null;
    painel.hidden = true;
    painel.replaceChildren();
    mesa.cena.atualizarAlvosPreparados();
}

export function abrirFichaDeJogo(mesa, id, secao = 'personagem', preparo) {
    const ficha = fichaAutorizada(mesa, id);
    const pino = mesa.cena.estado?.pinos.find(p => p.id === id);
    if (!ficha && (!pino || !mesa.estado.consultas?.[id])) return;
    if (mesa.dialogo.open) mesa.dialogo.close();
    if (!ficha && !['cartas', 'condicoes'].includes(secao)) secao = 'condicoes';
    if (ficha?.na_cena && ['acoes', 'preparo'].includes(secao)) {
        mesa.interfaceCena?.acoesMapa?.cancelar();
        mesa.sistema.atualizarBarra(mesa, id);
    }
    mesa.interfaceCena?.retomarFicha();
    if (secao === 'preparo' && !preparo?.length) secao = 'acoes';
    const mesma = !preparo && mesa.consultaFichaJogo?.id === id && mesa.consultaFichaJogo.cena === mesa.cenaId;
    if (!mesma) mesa.consultaFichaJogo = { id, cena: mesa.cenaId };
    const consulta = mesa.consultaFichaJogo;
    const anterior = consulta.secao;
    consulta.secao = secao;
    consulta.preparo = preparo;
    atualizarFichaDeJogo(mesa);
    if (!mesma || anterior !== secao) {
        const titulo = mesa.fichaJogo.querySelector('h2');
        titulo?.focus({ preventScroll: true });
        mesa.fichaJogo.scrollIntoView({ block: 'nearest' });
    }
}

export function atualizarFichaDeJogo(mesa, concluiu = false) {
    const consulta = mesa.consultaFichaJogo;
    if (!consulta) return;
    const { id, cena, secao } = consulta;
    const ficha = fichaAutorizada(mesa, id);
    const pino = mesa.cena.estado?.pinos.find(p => p.id === id);
    const dados = mesa.estado.consultas?.[id];
    const administrar = mesa.estado.mestre && ficha?.na_cena && dados && mesa.estado.pode_agir_cena;
    if ((secao === 'intervencao' && !podeIntervir(mesa, ficha)) || cena !== mesa.cenaId || (!ficha && (!pino || !dados)) || (secao === 'visibilidade' && !administrar)) return fecharFichaDeJogo(mesa);
    if (!ficha && !['cartas', 'condicoes'].includes(secao)) return fecharFichaDeJogo(mesa);
    const painel = mesa.fichaJogo;
    if (ficha && painel.querySelector('[aria-busy="true"]') && !concluiu) {
        return;
    }
    const e = mesa.estado;
    const nome = ficha?.nome ?? pino.nome;
    const retrato = ficha?.avatar_ficha ?? pino?.avatar;
    const contexto = [e.mestre, e.sessao_ativa_id, e.turno, e.cena_acoes, e.turnos_ativos];
    const mesmosControles = consulta.contexto === JSON.stringify(contexto) && consulta.body?.dataset.secao === secao;
    const acervo = new Set([...(ficha?.mao ?? ficha?.cartas ?? []), ...(ficha?.acoes_basicas ?? [])]);
    const assinatura = JSON.stringify([contexto, secao, nome, retrato, ficha, dados, pino?.fora, mesa.cena.ativo, e.dado_livre, e.vez,
        e.chefes?.find(h => h.ficha_id===id), e.pode_agir_cena, e.alvos_ataque, e.testes_pendentes?.map(t => t.pode_rolar),
        e.cartas_em_jogo?.filter(c => c.ficha_id === id),
        e.efeitos?.filter(efeito => efeito.alvos.some(a => a.id === id)),
        ficha && e.cartas.filter(c => secao === 'intervencao' || acervo.has(c.id)),
        e.estruturas?.filter(m => [(ficha ?? dados).raca_id, (ficha ?? dados).arquetipo_id, ...((ficha ?? dados).modelos_adquiridos ?? [])].includes(m.id))]);
    if (!concluiu && assinatura === consulta.assinatura) return;
    consulta.assinatura = assinatura;
    consulta.contexto = JSON.stringify(contexto);
    const rascunho = mesmosControles && !concluiu ? lerRascunho(consulta.body) : null;
    const ordem = rascunho && consulta.body.querySelector('form')?.lerOrdem?.();
    const rolagem = rascunho && painel.scrollTop;
    const voltar = () => abrirFichaDeJogo(mesa, id, secao);
    const titulo = no('h2', nome);
    titulo.id = 'rpg9-ficha-visual-titulo';
    titulo.tabIndex = -1;
    const fechar = botao('Fechar ficha', () => fecharFichaDeJogo(mesa));
    const cabecalho = grupo('rpg9-ficha-visual-cabecalho', mostrarAvatar(mesa.midias, nome, retrato), titulo, fechar);
    const fase = seloFase(mesa,id);
    if (fase) cabecalho.append(fase);
    const links = [];
    if (ficha) links.push(['personagem', 'Personagem'], ['acoes', 'Cartas e habilidades']);
    links.push(['condicoes', 'Condição atual'], ['cartas', 'Cartas reveladas']);
    if (administrar) links.push(['visibilidade', 'Visibilidade']);
    if (podeIntervir(mesa, ficha)) links.unshift(['intervencao','Intervenção rápida']);
    const nav = no('nav', null, 'rpg9-acoes');
    nav.setAttribute('aria-label', 'Seções da ficha de jogo');
    for (const [chave, rotulo] of links) {
        const abrir = botao(rotulo, () => abrirFichaDeJogo(mesa, id, chave));
        if (chave === secao) abrir.setAttribute('aria-current', 'true');
        nav.append(abrir);
    }
    if (podeIntervir(mesa, ficha)) nav.append(botao('Histórico', () => abrirHistorico(mesa, id)));
    if (podeImprovisar(mesa,ficha)) nav.append(botao('Improvisar',()=>proporImproviso(mesa,id)));
    const mapa = no('a', 'Ir ao mapa');
    mapa.href = '#rpg9-mapa-cena';
    mapa.addEventListener('click', evento => {
        evento.preventDefault();
        mesa.cena.area.tabIndex = -1;
        mesa.cena.area.focus();
        mesa.cena.area.scrollIntoView({ block: 'nearest' });
    });
    const chat = no('a', 'Ir ao chat');
    chat.href = '#tituloChat';
    const atalhos = grupo('rpg9-acoes', ...(mesa.cena.ativo ? [mapa] : []), chat);
    if(ficha&&(e.mestre||ficha.dono_id===e.eu||ficha.delegada)) atalhos.prepend(botao('Imprimir ficha / PDF',b=>mesa.executar(b,()=>imprimirFicha(mesa,ficha))));
    if (ficha && (e.mestre || ficha.dono_id===e.eu || ficha.delegada)) atalhos.prepend(botao('Identificar itens',()=>abrirIdentificacao(mesa,ficha.id,null,c=>regrasDaCarta(c,e))));
    if (ficha?.comercio_saldos) atalhos.prepend(botao('Comércio',()=>abrirComercio(mesa,ficha.id)));
    if (ficha?.xp_progressao) atalhos.prepend(botao('Experiência',()=>abrirExperiencia(mesa,ficha.id)));
    if (podeEditarNaCena(mesa, ficha)) atalhos.prepend(botao('Editar ficha', () => abrirEditorDaFicha(mesa, id)));
    const corpo = grupo('rpg9-pilha');
    corpo.dataset.secao = secao;
    consulta.body = corpo;
    if (secao === 'personagem') corpo.append(miniaturaPersonagem(mesa, ficha), resumo(mesa, ficha),
        estruturasDaFicha(mesa, ficha, h => regrasDaCarta(h, e), true));
    if (secao === 'preparo') {
        const config = consulta.preparo;
        const h = habilidades(e, ficha).find(h => h.id === config[0].id);
        corpo.append(grupo('rpg9-linha', no('h3', 'Revisar ação'),
            botao('Cancelar preparo', () => fecharFichaDeJogo(mesa))),
            no('small', e.turnos_ativos ? saldoPa(ficha) + '/' + paPorTurno(ficha) + ' PA' : 'Sem contagem de PA'),
            h ? habilidade(mesa, ficha, h, c => regrasDaCarta(c, e), true, config[0])
                : acoesDaFicha(mesa, ficha, () => {
                    if (mesa.consultaFichaJogo === consulta) fecharFichaDeJogo(mesa);
                }, config));
    }
    if (secao === 'acoes') corpo.append(acoesDaFicha(mesa, ficha, () => {
        if (mesa.consultaFichaJogo === consulta) atualizarFichaDeJogo(mesa, true);
    }), estruturasDaFicha(mesa, ficha, h => regrasDaCarta(h, e), true));
    if (secao === 'intervencao') corpo.append(painelIntervencao(mesa, ficha));
    if (secao === 'condicoes') corpo.append(condicaoAtual(mesa, id, ficha, voltar));
    if (secao === 'visibilidade') corpo.append(visibilidade(mesa, ficha, dados));
    if (secao === 'cartas') {
        corpo.append(cartasReveladas(mesa, id));
        if (!ficha && (dados.raca_id || dados.arquetipo_id || dados.modelos_adquiridos?.length)) {
            corpo.append(estruturasDaFicha(mesa, dados, h => regrasDaCarta(h, e), true));
        }
    }
    if (e.mestre && ficha?.na_cena && e.pode_agir_cena !== false && secao === 'personagem') {
        corpo.append(grupo('rpg9-bloco', no('h3', 'Intervenção do mestre'),
            botao('Intervenção rápida', () => abrirFichaDeJogo(mesa,id,'intervencao'))));
    }
    const focoDentro = painel.contains(document.activeElement);
    painel.replaceChildren(cabecalho, nav, atalhos, corpo);
    painel.hidden = false;
    restaurarRascunho(corpo, rascunho);
    if (ordem) corpo.querySelector('form')?.restaurarOrdem?.(ordem);
    if (rascunho) painel.scrollTop = rolagem;
    mesa.cena.atualizarAlvosPreparados();
    if (focoDentro && !painel.contains(document.activeElement)) titulo.focus({ preventScroll: true });
}

function controlesDoRascunho(corpo) {
    const pares = [];
    for (const bloco of corpo.querySelectorAll('[data-rpg9-acao]')) {
        const controles = bloco.querySelectorAll('input, select, details');
        controles.forEach((campo, i) => pares.push([bloco.dataset.rpg9Acao + ':' + i, campo]));
    }
    return pares;
}

function lerRascunho(corpo) {
    return new Map(controlesDoRascunho(corpo).map(([chave, c]) => [chave, {
        valor: c.value, marcado: c.checked, aberto: c.open, preparo: c.dataset.rpg9AlvoPreparado,
        foco: document.activeElement === c
    }]));
}

function restaurarRascunho(corpo, rascunho) {
    if (!rascunho) return;
    for (const [chave, c] of controlesDoRascunho(corpo)) {
        const salvo = rascunho.get(chave);
        if (!salvo) continue;
        if (c.tagName === 'DETAILS') { c.open = salvo.aberto; continue; }
        if (c.disabled || (c.tagName === 'SELECT' && !Array.from(c.options).some(o => o.value === salvo.valor && !o.disabled))) continue;
        if (c.type === 'checkbox') c.checked = salvo.marcado;
        else c.value = salvo.valor;
        if (salvo.preparo) c.dataset.rpg9AlvoPreparado = salvo.preparo;
        c.dispatchEvent(new Event('change', { bubbles: true }));
        if (salvo.foco) c.focus({ preventScroll: true });
    }
}

function pendenciasDoAvatar(mesa, id) {
    const e = mesa.estado;
    if (e.pode_agir_cena === false || mesa.sessaoConsultada !== undefined) return [];
    const relacionado = (p, alvo, origem) => p.na_cena && (alvo === id || origem === id);
    const defesas = (e.defesas_pendentes ?? []).filter(p => relacionado(p, p.alvo_id, p.atacante_id)
        && (p.minha || e.mestre)).map(p => ({
        p, mostrar: mostrarDefesas,
        rotulo: 'Defesa #' + p.id.slice(0, 6) + ' · ' + p.atacante + ' → ' + p.alvo + ' · ' + p.carta + ' (acerto ' + p.acerto + ')'
    }));
    const resistencias = (e.testes_pendentes ?? []).filter(p => (p.resistencia || p.avulsa)
        && relacionado(p, p.ficha_id, p.origem_id) && (p.pode_rolar || e.mestre)).map(p => ({
        p, mostrar: testesNoChat, rotulo: (p.secundaria ? 'Secundária' : 'Resistência') + ' #' + p.id.slice(0, 6) + ' · ' + (p.origem_nome ?? 'Origem reservada') + ' → ' + p.personagem + ' · ' + p.titulo
    }));
    return [...defesas, ...resistencias];
}

export function respostasDaBarra(mesa, id) {
    const lista = grupo('rpg9-acoes');
    for (const { p, rotulo } of pendenciasDoAvatar(mesa, id)) {
        const responder = botao('Responder · ' + rotulo, () => abrirResposta(mesa, id, p.id));
        responder.dataset.pendencia = p.id;
        lista.append(responder);
    }
    lista.hidden = !lista.childElementCount;
    if (lista.childElementCount < 2) return lista;
    const painel = no('details', null, 'rpg9-pendencias-barra');
    painel.append(no('summary', 'Responder · ' + lista.childElementCount + ' pendências'), lista);
    return painel;
}

function abrirResposta(mesa, fichaId, id) {
    const conteudo = grupo('rpg9-pilha');
    const cena = mesa.cenaId;
    function atualizar() {
        const pendencia = cena === mesa.cenaId && pendenciasDoAvatar(mesa, fichaId).find(({ p }) => p.id === id);
        if (pendencia) pendencia.mostrar(mesa, conteudo, false, [pendencia.p]);
        else conteudo.replaceChildren(textoVazio('Esta jogada já foi resolvida ou saiu da cena.'));
    }
    conteudo.dataset.rpg9Ficha = '';
    conteudo.addEventListener('mesa:estado', atualizar);
    atualizar();
    mesa.abrirDialogo('Responder jogada', conteudo);
}

export function opcoesDoAvatar(mesa, pino, abrirFicha, fechar) {
    const menu = grupo('rpg9-pilha');
    const ficha = fichaAutorizada(mesa, pino.id);
    if (podeIntervir(mesa,ficha)) menu.append(botao('Intervenção rápida',()=>abrirFicha('intervencao')));
    if (podeIntervir(mesa,ficha)) menu.append(botao('Corrigir operação',()=>{fechar();abrirHistorico(mesa,ficha.id);}));
    const ativo=mesa.estado.fichas.find(f=>f.id===mesa.barraCombate?.dataset.ficha);
    if(ativo && ativo.id!==pino.id && podeImprovisar(mesa,ativo))
        menu.append(botao('Improvisar com '+ativo.nome,()=>{fechar();proporImproviso(mesa,ativo.id,null,null,null,pino.id);}));
    if (podeImprovisar(mesa,ficha)) menu.append(botao('Improvisar ação ou reação',()=>{ fechar(); proporImproviso(mesa,ficha.id); }));
    if (ficha) menu.append(botao('Ver ficha completa', () => abrirFicha('personagem')));
    if (podeEditarNaCena(mesa, ficha)) {
        menu.append(botao('Editar ficha', () => abrirFicha(null, () => abrirEditorDaFicha(mesa, pino.id))));
    }
    menu.append(botao('Ver cartas reveladas', () => abrirFicha('cartas')),
        botao('Ver condição atual', () => abrirFicha('condicoes')));
    if (ficha?.na_cena && mesa.estado.pode_agir_cena !== false) {
        menu.append(botao('Executar ação', () => abrirFicha('acoes')));
    }
    const alvos = mesa.fichaJogo.querySelectorAll('select[data-rpg9-alvo-preparado="true"]');
    for (const controle of alvos) {
        if (controle.disabled || controle.closest('[hidden]') || !Array.from(controle.options).some(o => o.value === pino.id && !o.disabled)) continue;
        menu.append(botao('Selecionar como alvo · ' + controle.dataset.rpg9Alvo, () => {
            if (!controle.isConnected || controle.disabled) return;
            controle.value = pino.id;
            controle.dispatchEvent(new Event('change', { bubbles: true }));
            fechar();
            controle.focus();
        }));
    }
    const pendencias = pendenciasDoAvatar(mesa, pino.id);
    if (pendencias.length) menu.append(no('strong', 'Responder jogada pendente'));
    for (const [indice, { p, rotulo, mostrar }] of pendencias.entries()) {
        const texto = pendencias.length > 1 ? 'Pendência ' + (indice + 1) + ' · ' + rotulo : rotulo;
        const respostas = no('details', null, 'rpg9-categoria');
        const opcoes = grupo('rpg9-pilha');
        mostrar(mesa, opcoes, false, [p]);
        respostas.append(no('summary', texto), opcoes);
        respostas.open = pendencias.length === 1;
        menu.append(respostas);
    }
    return menu;
}

