import { abrirImprovisacoes } from './rpg9-improvisacao.js?v=3';
import { abrirHistorico } from './rpg9-historico.js?v=3';
import { PainelDirecao } from "./rpg9-direcao.js?v=9";
import { abrirBiblioteca } from "./rpg9-biblioteca.js?v=2";
import { montarChefes } from './rpg9-chefes.js?v=4';
import { montarInvocacoes } from './rpg9-invocacoes.js?v=2';
import { montarDuplas } from './rpg9-duplas.js?v=3';
import { montarTatica } from './rpg9-tatica.js?v=2';
import { botao, campo, entrada, grupo, marcar, no, reservas, textoVazio } from './rpg9-ui.js?v=8';
import { formatosImagem, mostrarAvatar } from './rpg9-midia.js?v=4';
import { AmbientacaoRpg9 } from './rpg9-ambientacao.js?v=5';
import { SegredosRpg9 } from './rpg9-segredos.js?v=5';
import { DialogosRpg9 } from './rpg9-dialogos.js?v=3';
import { pinosNoPonto, rotulosCurtos, seletorDePinos, siglaNoMapa } from './rpg9-pinos.js?v=2';

const limite = 10000;
const ajustar = valor => Math.max(0, Math.min(limite, Math.round(valor)));
const escalas = [.5, .75, 1, 1.5, 2, 3];
const zoomInicial = escalas.indexOf(1);
const setas = { ArrowLeft: [-250, 0], ArrowRight: [250, 0], ArrowUp: [0, -250], ArrowDown: [0, 250] };

function indicadoresDoPino(pino) {
    const indicadores = no('span', null, 'rpg9-pino-indicadores');
    const estados = [pino.da_vez && 'Da vez', pino.fora && 'Fora de combate',
        !pino.forcas && !pino.fora && pino.estado].filter(Boolean);
    const condicoes = pino.condicoes ?? [];
    const rotulos = [...estados, ...condicoes];
    for (const texto of [...estados, ...condicoes.slice(0, 2)]) {
        indicadores.append(no('span', texto, 'rpg9-pino-estado'));
    }
    if (condicoes.length > 2) indicadores.append(no('span', '+' + (condicoes.length - 2) + ' condições', 'rpg9-pino-estado'));
    for (const [sigla] of reservas) {
        const reserva = pino.forcas?.[sigla];
        if (!reserva) continue;
        const { atual, maximo } = reserva;
        const barra = no('progress');
        barra.max = Math.max(1, maximo);
        barra.value = Math.max(0, Math.min(barra.max, atual));
        const texto = sigla + ' ' + atual + '/' + maximo;
        const linha = no('span', texto, 'rpg9-pino-reserva');
        linha.dataset.reserva = sigla;
        linha.append(barra);
        indicadores.append(linha);
        rotulos.push(texto);
    }
    indicadores.hidden = !indicadores.childElementCount;
    indicadores.setAttribute('aria-hidden', 'true');
    return { indicadores, rotulos };
}

export class CenaRpg9 {
    constructor(mesa) {
        this.mesa = mesa;
        this.estado = null;
        this.revisaoRecebida = -1;
        this.ativo = false;
        this.carregando = null;
        this.recarregar = false;
        this.geracao = 0;
        this.proporcao = 16 / 9;
        this.zoom = zoomInicial;
        this.botoes = new Map();
        this.movendo = new Set();
        this.arraste = null;
        this.selecionado = null;

        this.aviso = no('p', 'Carregando cena…', 'rpg9-aviso');
        this.aviso.setAttribute('role', 'status');
        this.tentar = botao('Atualizar cena', () => this.carregar());
        this.tentar.hidden = true;
        this.imagem = no('img', null, 'rpg9-cena-fundo');
        this.imagem.alt = '';
        this.imagem.draggable = false;
        this.imagem.hidden = true;
        this.imagem.addEventListener('load', () => {
            this.proporcao = this.imagem.naturalWidth / this.imagem.naturalHeight;
            this.imagem.hidden = false;
            this.dimensionar();
            this.atualizarMapasDeAlvos();
        });
        this.imagem.addEventListener('error', () => this.erroFundo());
        this.quadro = grupo('rpg9-cena-quadro', this.imagem);
        this.quadro.addEventListener('click', evento => this.moverParaPonto(evento));
        this.area = grupo('rpg9-cena-area', grupo('rpg9-cena-area-interna', this.quadro));
        this.area.setAttribute('role', 'region');
        this.area.id = 'rpg9-mapa-cena';
        this.area.setAttribute('aria-label', 'Tabuleiro da cena');
        new ResizeObserver(() => this.dimensionar()).observe(this.area);

        this.diminuir = botao('−', () => this.mudarZoom(this.zoom - 1));
        this.diminuir.setAttribute('aria-label', 'Diminuir zoom');
        this.aumentar = botao('+', () => this.mudarZoom(this.zoom + 1));
        this.aumentar.setAttribute('aria-label', 'Aumentar zoom');
        this.telaCheia = botao('Tela cheia do mapa', () => this.alternarTelaCheia());
        const navegacao = grupo('rpg9-acoes rpg9-cena-navegacao', this.diminuir, this.aumentar, this.telaCheia);
        this.palco = grupo('rpg9-cena-palco', this.area, navegacao);
        document.addEventListener('fullscreenchange', () => this.atualizarTelaCheia());
        this.palco.addEventListener('keydown', evento => {
            if (evento.key === 'Escape' && this.palco.classList.contains('rpg9-cena-expandida')) {
                evento.preventDefault();
                this.atualizarTelaCheia(false);
            }
        });

        this.enviarImagem = botao('Enviar imagem', () => this.escolherImagem(), 'rpg9-primario');
        this.apagarImagem = botao('Apagar imagem', controle => {
            if (confirm('Apagar o fundo atual da cena?')) this.mesa.executar(controle, async () => {
                await this.mesa.midias.salvar(this.mesa.sala, null, null, this.mesa.cenaId);
                await this.carregar();
            });
        });
        this.abrirFicha = botao('Abrir ficha', () => this.abrirFichaDoPino(this.selecionado));
        this.abrirFicha.hidden = true;
        navegacao.prepend(this.abrirFicha);
        if (mesa.sistema.opcoesDoAvatar) {
            const preferencias = mesa.preferencias;
            this.habilitarDeslocamento();
            this.indicadores = botao('Mostrar indicadores', () => {
                preferencias.definir('indicadores', !preferencias.valores.indicadores);
            });
            preferencias.addEventListener('change', () => {
                if (preferencias.valores.indicadores !== (this.quadro.dataset.indicadores === 'visiveis')) {
                    this.mostrarIndicadores(preferencias.valores.indicadores);
                }
            });
            this.mostrarIndicadores(preferencias.valores.indicadores);
            this.enquadrar = botao('Enquadrar', () => this.mudarZoom(zoomInicial));
            this.enquadrar.setAttribute('aria-label', 'Enquadrar mapa');
            this.telaCheia.textContent = 'Tela cheia';
            this.telaCheia.setAttribute('aria-label', 'Tela cheia do mapa');
            this.escala = no('output');
            this.escala.setAttribute('aria-label', 'Zoom da cena');
            this.escala.title = 'Abaixo de 100%, o mapa permanece enquadrado e os pinos diminuem.';
            this.escala.setAttribute('aria-live', 'polite');
            navegacao.insertBefore(this.indicadores, this.diminuir);
            navegacao.insertBefore(this.escala, this.aumentar);
            navegacao.insertBefore(this.enquadrar, this.telaCheia);
            this.seletorPinos = seletorDePinos('Escolher personagem');
            this.palco.append(this.seletorPinos.painel);
            mesa.raiz.addEventListener('change', () => this.atualizarAlvosPreparados());
            this.menuAvatar = grupo('rpg9-menu-avatar');
            this.menuAvatar.hidden = true;
            this.menuAvatar.setAttribute('role', 'group');
            this.menuAvatar.id = 'rpg9-menu-avatar';
            this.opcoesAvatar = botao('Opções', () => {
                if (this.menuAvatar.hidden) this.abrirOpcoesAvatar(this.selecionado);
                else this.fecharOpcoesAvatar();
            });
            this.opcoesAvatar.hidden = true;
            this.opcoesAvatar.setAttribute('aria-controls', this.menuAvatar.id);
            this.opcoesAvatar.setAttribute('aria-expanded', 'false');
            navegacao.prepend(this.opcoesAvatar);
            this.palco.append(this.menuAvatar);
            mesa.raiz.addEventListener('click', evento => {
                if (!evento.target.closest('.rpg9-cena-pino')) this.seletorPinos.fechar();
                if (this.menuAvatar.hidden || this.menuAvatar.contains(evento.target)
                    || this.opcoesAvatar.contains(evento.target)
                    || (mesa.atividades && evento.target.closest('[data-pino]')?.dataset.pino===this.selecionado)) return;
                this.fecharOpcoesAvatar();
            });
            this.menuAvatar.addEventListener('keydown', evento => {
                if (evento.key !== 'Escape') return;
                evento.stopPropagation();
                this.fecharOpcoesAvatar();
                this.opcoesAvatar.focus();
            });
        }
        this.personagens = botao('Personagens da cena', () => this.escolherPersonagens());
        this.elencoEmJogo = mesa.sistema.abrirFichaDeJogo && botao('Personagens da cena', () => mesa.sistema.personagensDaCena(mesa));
        this.editarElenco = botao('Editar elenco da cena', () => {
            const cena = this.mesa.estado.cenas?.find(c => c.id === this.mesa.cenaId);
            if (cena) this.mesa.sistema.editarCena(this.mesa, cena);
        });
        this.novoNpc = botao('Cadastrar NPC nesta cena', () => this.mesa.sistema.cadastrarNpcNaCena(this.mesa));
        this.controlesMestre = grupo('rpg9-acoes', this.enviarImagem, this.apagarImagem, this.editarElenco, this.novoNpc, this.personagens);
        if (mesa.estado.modo === 'rpg9' && mesa.estado.mestre) this.controlesMestre.append(
            ...(mesa.sistema.abrirMesaFisica?[botao('Mesa física e digital',()=>mesa.sistema.abrirMesaFisica(mesa))]:[]),
            botao('Simulador de regras', () => mesa.sistema.abrirSimulador(mesa)), botao('Conjuntos e expansões', b=>mesa.executar(b,()=>mesa.sistema.abrirConjuntos(mesa))), botao('Bestiário', b=>mesa.executar(b,()=>mesa.sistema.abrirBibliotecaPersonagens(mesa))), botao('Histórico', () => abrirHistorico(mesa)), botao('Aventuras', b => mesa.executar(b, () => abrirBiblioteca(mesa))));
        if (this.elencoEmJogo) this.controlesMestre.prepend(this.elencoEmJogo);
        if (mesa.sistema.criarPino) this.controlesMestre.append(botao('Novo pino', () => mesa.sistema.criarPino(mesa)));
        this.painel = grupo('rpg9-pilha rpg9-cena',
            grupo('rpg9-linha', no('h2', 'Cena'), this.controlesMestre,
                ...(mesa.estado.modo==='rpg9' ? [botao('Improvisações', b=>mesa.executar(b,()=>abrirImprovisacoes(mesa)))] : []),
                ...(mesa.sistema.abrirFluxos ? [botao('Eventos', () => mesa.sistema.abrirFluxos(mesa))] : []),
                ...(mesa.sistema.abrirMundo?[botao('Mundo',()=>mesa.sistema.abrirMundo(mesa))]:[]), ...(mesa.sistema.abrirAcampamento?[botao('Acampamento',()=>mesa.sistema.abrirAcampamento(mesa))]:[]), ...(mesa.sistema.abrirReputacao?[botao('Reputação',()=>mesa.sistema.abrirReputacao(mesa))]:[]), ...(mesa.sistema.abrirComercio?[botao('Mercadores',()=>mesa.sistema.abrirComercio(mesa))]:[])),
            grupo('rpg9-cena-retorno', this.aviso, this.tentar),
            this.palco);
        this.objetos = mesa.sistema.objetosDaCena?.(this);
        if (this.objetos) {
            this.controlesMestre.append(this.objetos.novo);
            this.painel.insertBefore(this.objetos.painel, this.palco);
        }
        this.npcs = mesa.sistema.painelNpcs?.(mesa);
        if (this.npcs) this.painel.insertBefore(this.npcs.elemento, this.palco);
        this.cartasEmJogo = mesa.sistema.cartasEmJogo?.(mesa);
        if (this.cartasEmJogo) this.painel.append(this.cartasEmJogo.condicoesDoJogador, this.cartasEmJogo.elemento);
        if (mesa.sistema.abrirFichaDeJogo) {
            this.resultados = no('section');
            this.painel.append(this.resultados);
        }
        if (mesa.estado.modo === 'rpg9') {
            this.atualizarInvocacoes = montarInvocacoes(this);
            this.atualizarChefes = montarChefes(this);
            this.atualizarDuplas = montarDuplas(this);
            this.atualizarTatica = montarTatica(this);
            this.atualizarElementos = mesa.sistema.montarElementos?.(this);
            this.ambientacao = new AmbientacaoRpg9(this);
            this.dialogos = new DialogosRpg9(this);
            this.segredos = new SegredosRpg9(this);
            this.controlesMestre.append(this.segredos.editar, mesa.encontros.atalho());
            this.controlesMestre.prepend(this.ambientacao.modo, this.ambientacao.exploracao.modo, this.ambientacao.exploracao.editar, this.ambientacao.editar);
            this.palco.after(this.ambientacao.painel);
            this.palco.before(this.segredos.painel, this.dialogos.painel);
        }
        this.atualizarControles();
    }

    limparContexto() {
        this.mesa.feedback?.limparMapa();
        this.seletorPinos?.fechar();
        this.soltarSemMover();
        this.selecionar(null);
        this.dimensoes = null;
        this.geracao++;
        this.carregando = null;
        this.recarregar = false;
        this.movendo = new Set();
        this.mostrar({ revisao: -1, fundo: null, pinos: [] });
        this.revisaoRecebida = -1;
    }

    exibir(ativo) {
        if (this.ativo === ativo) return;
        this.ativo = ativo;
        if (ativo) {
            if (!this.mesa.trocaPendente) this.carregar();
        } else {
            this.ambientacao?.mostrar(null);
            this.mesa.feedback?.limparMapa();
            this.seletorPinos?.fechar();
            this.soltarSemMover();
            if (!this.mesa.interfaceCena) this.selecionar(null);
            else this.fecharOpcoesAvatar();
        }
    }

    async carregar(atualizar = false) {
        if (!this.ativo) return;
        if (this.carregando) {
            this.recarregar ||= atualizar;
            return this.carregando;
        }
        const alvo = this.revisaoRecebida, geracao = this.geracao;
        this.carregando = this.mesa.rpc('rpg9_cena').then(estado => {
            if (geracao === this.geracao && !this.recarregar
                && estado.revisao >= (this.estado?.revisao ?? -1)) this.mostrar(estado);
        }).catch(erro => {
            if (geracao !== this.geracao) return;
            if (erro.code === 'P0002') this.ambientacao?.mostrar(null);
            this.avisar('Não foi possível carregar a cena. ' + erro.message, true);
        }).finally(() => {
            if (geracao !== this.geracao) return;
            const novamente = this.recarregar;
            this.recarregar = false;
            this.carregando = null;
            if (this.ativo && (novamente || (this.revisaoRecebida > alvo &&
                this.revisaoRecebida > (this.estado?.revisao ?? -1)))) return this.carregar();
        });
        return this.carregando;
    }

    receber(evento) {
        if (!evento || !Number.isInteger(evento.revisao) || (evento.cena_id ?? null) !== (this.mesa.cenaId ?? null)) return;
        if (evento.pinos && this.cartasEmJogo) this.mesa.atualizar();
        this.revisaoRecebida = Math.max(this.revisaoRecebida, evento.revisao);
        if (!this.ativo || evento.revisao <= (this.estado?.revisao ?? -1)) return;
        const pino = this.estado?.pinos.find(item => item.id === evento.id);
        if (!pino || evento.revisao !== this.estado.revisao + 1) {
            return this.carregar();
        }
        pino.x = evento.x;
        pino.y = evento.y;
        this.estado.revisao = evento.revisao;
        this.objetos?.atualizar();
        if (this.arraste?.id !== pino.id) this.posicionar(this.botoes.get(pino.id), pino);
        this.atualizarMapasDeAlvos();
    }

    mostrar(estado) {
        const fundoAnterior = this.estado?.fundo;
        this.estado = estado;
        this.revisaoRecebida = Math.max(this.revisaoRecebida, estado.revisao);
        if (estado.fundo !== fundoAnterior || (estado.fundo && this.imagem.hidden)) {
            this.soltarSemMover();
            if (fundoAnterior && fundoAnterior !== estado.fundo) this.mesa.midias.liberar(fundoAnterior);
            this.imagem.hidden = true;
            this.imagem.removeAttribute('src');
            if (estado.fundo) {
                this.mesa.midias.carregar(estado.fundo).then(url => {
                    if (this.estado?.fundo === estado.fundo) this.imagem.src = url;
                }, () => {
                    if (this.estado?.fundo === estado.fundo) this.erroFundo();
                });
            } else {
                this.proporcao = 16 / 9;
                this.dimensionar();
            }
        }
        this.quadro.classList.toggle('mapa-denso', estado.pinos.length + (estado.objetos?.length ?? 0) >= 20);
        const ids = new Set(estado.pinos.map(pino => pino.id));
        if (this.menuAvatar) this.rotulosCurtos = rotulosCurtos([...estado.pinos, ...(estado.objetos ?? [])]);
        if (this.arraste && !estado.pinos.some(pino => pino.id === this.arraste.id && pino.movel)) this.soltarSemMover();
        for (const [id, elemento] of this.botoes) {
            if (ids.has(id)) continue;
            this.seletorPinos?.fechar();
            this.mesa.feedback?.limparSelo(elemento);
            elemento.remove();
            this.botoes.delete(id);
        }
        for (const pino of estado.pinos) this.mostrarPino(pino);
        this.mesa.feedback?.atualizarPinos(estado.pinos);
        this.ambientacao?.mostrar(estado.ambientacao);
        if (!ids.has(this.selecionado)) this.selecionar(null);
        this.mesa.sistema.atualizarFichaDeJogo?.(this.mesa);
        this.atualizarAlvosPreparados();
        this.atualizarMapasDeAlvos();
        this.atualizarControles();
        this.avisar('');
    }

    avisar(texto, tentar = false) {
        this.aviso.hidden = !texto;
        this.aviso.textContent = texto;
        this.tentar.hidden = !tentar;
    }

    erroFundo() {
        this.imagem.hidden = true;
        this.atualizarMapasDeAlvos();
        if (this.estado?.fundo) this.mesa.midias.liberar(this.estado.fundo);
        this.avisar('Não foi possível abrir o fundo da cena.', true);
    }

    mostrarPino(pino) {
        let elemento = this.botoes.get(pino.id);
        if (!elemento) {
            elemento = no('button', null, 'rpg9-cena-pino');
            elemento.type = 'button';
            elemento.dataset.pino = pino.id;
            elemento.addEventListener('click', evento => {
                if (!evento.detail) {
                    this.seletorPinos?.fechar();
                    return this.ativarAvatar(pino.id);
                }
                if (!this.seletorPinos) return;
                const arrastou = this.arrasteConcluido === pino.id;
                this.arrasteConcluido = null;
                if (!arrastou) this.escolherPino(elemento, evento, id => {
                    this.ativarAvatar(id);
                    if (id !== pino.id) this.botoes.get(id)?.focus({ preventScroll: true });
                });
            });
            elemento.addEventListener('dblclick', evento => {
                evento.stopPropagation();
                if (this.mesa.interfaceCena?.acoesMapa?.mirando) return;
                if (this.seletorPinos && (!this.seletorPinos.painel.hidden
                    || pinosNoPonto(this.quadro, '.rpg9-cena-pino[data-pino]', evento).length > 1)) return;
                this.abrirFichaDoPino(pino.id);
            });
            elemento.addEventListener('keydown', evento => {
                if (evento.key === 'Enter') {
                    evento.preventDefault();
                    if (this.mesa.interfaceCena?.acoesMapa?.mirando) this.ativarAvatar(pino.id);
                    else this.abrirFichaDoPino(pino.id);
                }
            });
            if (this.menuAvatar) {
                elemento.addEventListener('contextmenu', evento => {
                    evento.preventDefault();
                    const local = elemento.getBoundingClientRect();
                    const abrir = id => this.abrirOpcoesAvatar(id, true,
                        { x: evento.clientX || local.left, y: evento.clientY || local.bottom });
                    if (evento.pointerType) this.escolherPino(elemento, evento, abrir);
                    else abrir(pino.id);
                });
            }
            elemento.addEventListener('pointerdown', evento => this.iniciarArraste(pino.id, evento));
            elemento.addEventListener('pointermove', evento => this.arrastar(evento));
            elemento.addEventListener('pointerup', evento => this.soltar(evento));
            elemento.addEventListener('pointercancel', evento => this.cancelar(evento));
            elemento.addEventListener('lostpointercapture', evento => this.cancelar(evento));
            elemento.addEventListener('keydown', evento => this.moverComTeclado(pino.id, evento));
            this.botoes.set(pino.id, elemento);
            this.quadro.append(elemento);
        }
        if (elemento.dataset.nome !== pino.nome || elemento.dataset.avatar !== (pino.avatar ?? '')) {
            const avatar = mostrarAvatar(this.mesa.midias, pino.nome, pino.avatar);
            elemento.replaceChildren(avatar, no('span', pino.nome, 'rpg9-cena-nome'));
            if (this.menuAvatar) {
                avatar.firstElementChild.classList.add('rpg9-iniciais-completas');
                avatar.append(no('span', null, 'rpg9-iniciais-curtas'));
                const nomeCurto = no('span', null, 'rpg9-cena-nome rpg9-cena-nome-curto');
                nomeCurto.setAttribute('aria-hidden', 'true');
                elemento.append(nomeCurto);
            }
            elemento.dataset.nome = pino.nome;
            elemento.dataset.avatar = pino.avatar ?? '';
        }
        elemento.dataset.movel = String(pino.movel);
        elemento.dataset.tipo = pino.tipo;
        elemento.classList.toggle('rpg9-fora', Boolean(pino.fora));
        elemento.setAttribute('aria-disabled', String(!this.menuAvatar && !pino.movel && !pino.motivo_movimento && !this.mesa.estado.mestre));
        elemento.tabIndex = this.menuAvatar || pino.movel || pino.motivo_movimento || this.mesa.estado.mestre ? 0 : -1;
        if (this.menuAvatar) {
            const rotulo = this.rotulosCurtos.get(pino.id);
            elemento.querySelector('.rpg9-cena-nome-curto').textContent = rotulo;
            elemento.querySelector('.rpg9-iniciais-curtas').textContent = siglaNoMapa(rotulo);
            if (!elemento.querySelector('.rpg9-pino-alvo')) {
                const alvo = no('span', 'Alvo preparado', 'rpg9-pino-alvo');
                alvo.hidden = true;
                alvo.setAttribute('aria-hidden', 'true');
                elemento.append(alvo);
            }
            const anteriores = elemento.querySelector('.rpg9-pino-indicadores');
            const chave = JSON.stringify([pino.da_vez,pino.fora,pino.estado,pino.condicoes,pino.forcas]);
            if (!anteriores || elemento.chaveIndicadores !== chave) {
                const { indicadores, rotulos } = indicadoresDoPino(pino);
                if (anteriores) anteriores.replaceWith(indicadores);
                else elemento.append(indicadores);
                elemento.rotulosDoPino = rotulos;
                elemento.chaveIndicadores = chave;
                elemento.classList.toggle('rpg9-pino-da-vez', Boolean(pino.da_vez));
            }
            this.rotularPino(elemento, pino);
        } else {
            elemento.setAttribute('aria-label', pino.movel ? 'Mover ' + pino.nome : pino.nome);
            elemento.title = pino.movel ? 'Duplo clique ou Enter para abrir a ficha' : pino.nome;
        }
        if (this.arraste?.id !== pino.id) this.posicionar(elemento, pino);
    }

    escolherPino(elemento, evento, escolher) {
        const ids = pinosNoPonto(this.quadro, '.rpg9-cena-pino[data-pino]', evento);
        const pinos = this.estado.pinos.filter(pino => ids.includes(pino.id));
        this.seletorPinos.fechar();
        if (pinos.length < 2) return escolher(elemento.dataset.pino);
        this.fecharOpcoesAvatar();
        this.seletorPinos.abrir(pinos, elemento, escolher);
    }

    mostrarIndicadores(visiveis) {
        this.quadro.dataset.indicadores = visiveis ? 'visiveis' : 'ocultos';
        this.indicadores.setAttribute('aria-pressed', String(!visiveis));
        this.indicadores.textContent = visiveis ? 'Visão geral' : 'Mostrar detalhes';
        this.indicadores.title = visiveis ? 'Usar nomes curtos e ocultar indicadores' : 'Mostrar indicadores autorizados';
        for (const pino of this.estado?.pinos ?? []) this.rotularPino(this.botoes.get(pino.id), pino);
    }

    rotularPino(elemento, pino, rotulos) {
        if (rotulos) elemento.rotulosDoPino = rotulos;
        const indicadores = this.quadro.dataset.indicadores === 'ocultos' ? [] : [
            ...elemento.rotulosDoPino, pino.motivo_movimento,
            elemento.classList.contains('rpg9-pino-alvo-preparado') && 'Alvo preparado'
        ];
        const dados = [pino.nome, ...indicadores,
            elemento.classList.contains('mira-elegivel') && 'Escolher como alvo',
            elemento.classList.contains('mira-pendente') && 'Resposta em consulta'].filter(Boolean);
        elemento.setAttribute('aria-label', dados.join(' · '));
        elemento.setAttribute('aria-pressed', String(pino.id === this.selecionado));
        elemento.title = [...dados, elemento.classList.contains('mira-elegivel') ? 'Clique ou Enter para apontar' : 'Duplo clique para consultar', 'Clique direito ou Opções para o menu'].join(' · ');
    }

    atualizarAlvosPreparados() {
        if (!this.menuAvatar || !this.estado) return;
        const mapa = this.mesa.interfaceCena?.acoesMapa;
        const controles = mapa?.preparo ? mapa.controles : this.mesa.raiz.querySelectorAll('select[data-rpg9-alvo-preparado="true"]');
        mapa?.sincronizarMira(controles);
        const alvos = new Set(Array.from(controles).filter(selecao => !selecao.disabled && !selecao.closest('[hidden]')
            && !selecao.closest('dialog:not([open])')).map(selecao => selecao.value));
        for (const pino of this.estado.pinos) {
            const elemento = this.botoes.get(pino.id);
            const alvo = elemento.querySelector('.rpg9-pino-alvo');
            elemento.classList.toggle('mira-elegivel', Boolean(mapa?.elegiveis.has(pino.id)));
            const preparado = alvos.has(pino.id);
            alvo.hidden = !preparado;
            elemento.classList.toggle('rpg9-pino-alvo-preparado', preparado);
            this.rotularPino(elemento, pino);
        }
        this.mesa.interfaceCena?.marcar();
    }

    atualizarMapasDeAlvos() {
        for (const mapa of this.mesa.raiz.querySelectorAll('.rpg9-seletor-alvos[open]')) {
            mapa.dispatchEvent(new Event('rpg9:mapa'));
        }
    }

    posicionar(elemento, pino) {
        if (!elemento) return;
        elemento.style.left = pino.x / 100 + '%';
        elemento.style.top = pino.y / 100 + '%';
        if (this.mesa.interfaceCena) {
            elemento.style.setProperty('--pos-x', pino.x / 100 + 'cqw');
            elemento.style.setProperty('--pos-y', pino.y / 100 + 'cqh');
        }
    }

    ativarAvatar(id) {
        const acoes = this.mesa.interfaceCena?.acoesMapa;
        if (acoes?.mirando) return acoes.apontar(id);
        this.selecionar(id);
        if (acoes?.preparo) return;
        const { sistema, fichaJogo, consultaFichaJogo, interfaceCena } = this.mesa;
        // Só o clique direto assume o controle. Consultas, menus, arraste e
        // escolha de alvo continuam independentes da mão do executor.
        if (!sistema.atualizarBarra || this.mesa.trocaPendente || consultaFichaJogo?.secao === 'preparo'
            || fichaJogo?.querySelector('select[data-rpg9-alvo-preparado="true"]:enabled')) return;
        if (this.mesa.atividades?.interagir(id)) return;
        if (sistema.atualizarBarra(this.mesa, id)) {
            interfaceCena?.minimizarFicha();
            if (!interfaceCena?.mostrarMao && interfaceCena?.ampliada) this.mesa.barraCombate.classList.add('mao-ampliada');
        }
    }

    selecionar(id) {
        const pino = this.estado?.pinos.find(item => item.id === id);
        const anterior = this.botoes.get(this.selecionado);
        anterior?.classList.remove('rpg9-pino-selecionado');
        if (this.menuAvatar) anterior?.setAttribute('aria-pressed', 'false');
        if (id !== this.selecionado) this.fecharOpcoesAvatar();
        this.selecionado = pino && (this.menuAvatar || pino.movel) ? pino.id : null;
        this.abrirFicha.hidden = !this.selecionado;
        if (this.opcoesAvatar) {
            this.opcoesAvatar.hidden = !this.selecionado;
            this.opcoesAvatar.setAttribute('aria-label', pino ? 'Opções · ' + pino.nome : 'Opções');
        }
        const atual = this.botoes.get(this.selecionado);
        atual?.classList.add('rpg9-pino-selecionado');
        if (this.menuAvatar) atual?.setAttribute('aria-pressed', 'true');
        this.mesa.interfaceCena?.marcar();
    }

    async abrirFichaDoPino(id, secao, abrirResposta) {
        const { sistema } = this.mesa;
        if (!sistema.abrirFichaDeJogo) return this.mesa.abrirFicha(id);
        this.fecharOpcoesAvatar();
        if (document.fullscreenElement === this.palco) await document.exitFullscreen();
        if (this.palco.classList.contains('rpg9-cena-expandida')) this.atualizarTelaCheia(false);
        if (abrirResposta) abrirResposta();
        else sistema.abrirFichaDeJogo(this.mesa, id, secao);
    }

    abrirOpcoesAvatar(id, focar = true, ponto) {
        const pino = this.estado?.pinos.find(item => item.id === id);
        if (!pino || !this.menuAvatar) return;
        this.seletorPinos.fechar();
        this.selecionar(id);
        this.menuAvatar.setAttribute('aria-label', 'Opções · ' + pino.nome);
        const menu = this.mesa.sistema.opcoesDoAvatar(this.mesa, pino,
            (secao, resposta) => this.abrirFichaDoPino(id, secao, resposta), () => this.fecharOpcoesAvatar());
        this.menuAvatar.replaceChildren(no('strong', pino.nome), ...(this.direcao?.opcoes(id) ?? []), ...(this.mesa.atividades?.opcoes(id) ?? []), menu, botao('Fechar opções', () => {
            this.fecharOpcoesAvatar();
            this.opcoesAvatar.focus();
        }));
        this.menuAvatar.hidden = false;
        this.opcoesAvatar.setAttribute('aria-expanded', 'true');
        if (ponto) {
            this.menuAvatar.classList.add('rpg9-menu-avatar-flutuante');
            const { offsetWidth, offsetHeight } = this.menuAvatar;
            this.menuAvatar.style.left = Math.max(8, Math.min(ponto.x, window.innerWidth - offsetWidth - 8)) + 'px';
            this.menuAvatar.style.top = Math.max(8, Math.min(ponto.y, window.innerHeight - offsetHeight - 8)) + 'px';
        } else if (focar) {
            this.menuAvatar.scrollIntoView({ block: 'nearest' });
        }
        if (focar) this.menuAvatar.querySelector('button')?.focus({ preventScroll: true });
    }

    fecharOpcoesAvatar() {
        if (!this.menuAvatar) return;
        this.menuAvatar.hidden = true;
        this.menuAvatar.classList.remove('rpg9-menu-avatar-flutuante');
        this.menuAvatar.removeAttribute('style');
        this.menuAvatar.replaceChildren();
        this.opcoesAvatar.setAttribute('aria-expanded', 'false');
    }

    habilitarDeslocamento() {
        const area = this.area;
        area.tabIndex = 0;
        this.imagem.draggable = false;
        let gesto;
        // Toque no fundo usa a rolagem nativa. No mouse, só capturar após
        // ultrapassar a tolerância, sem converter o fim de um arraste em
        // clique de movimento, seleção de alvo ou investigação.
        area.addEventListener('pointerdown', e => {
            if (!e.isPrimary || e.button !== 0) return;
            gesto = null;
            if (e.target.closest('button,input,select,a')) return;
            gesto = { id:e.pointerId, x:e.clientX, y:e.clientY, esquerda:area.scrollLeft, topo:area.scrollTop };
        }, true);
        area.addEventListener('pointermove', e => {
            if (gesto?.id !== e.pointerId || !e.buttons) return;
            const dx = e.clientX - gesto.x, dy = e.clientY - gesto.y;
            if (!gesto.moveu && Math.hypot(dx,dy) < 6) return;
            gesto.moveu = true;
            if (e.pointerType === 'touch') return;
            if (!area.hasPointerCapture(e.pointerId)) area.setPointerCapture(e.pointerId);
            area.scrollTo(gesto.esquerda - dx, gesto.topo - dy);
        });
        area.addEventListener('pointercancel', () => { gesto = null; });
        area.addEventListener('click', e => {
            if (gesto?.moveu && e.detail) {
                e.stopImmediatePropagation();
                e.preventDefault();
            }
            gesto = null;
        }, true);
    }

    iniciarArraste(id, evento) {
        if (this.mesa.interfaceCena?.acoesMapa?.mirando) return;
        if (evento.button !== 0 || !evento.isPrimary || this.arraste || this.movendo.has(id)) return;
        this.arrasteConcluido = null;
        const pino = this.estado.pinos.find(item => item.id === id);
        if (!pino?.movel) {
            if (!this.seletorPinos) this.selecionar(id);
            return;
        }
        const { clientX, clientY, pointerId, currentTarget: elemento } = evento;
        const area = this.quadro.getBoundingClientRect();
        this.arraste = { tolerancia: this.mesa.interfaceCena ? (evento.pointerType === 'touch' ? 12 : 6) : 4, id, pointerId, clientX, clientY, x: pino.x, y: pino.y, area, destino: null };
        elemento.focus({ preventScroll: true });
        elemento.setPointerCapture(pointerId);
    }

    arrastar(evento) {
        const arraste = this.arraste;
        if (!arraste || evento.pointerId !== arraste.pointerId) return;
        const dx = evento.clientX - arraste.clientX;
        const dy = evento.clientY - arraste.clientY;
        if (!arraste.destino && Math.hypot(dx, dy) < arraste.tolerancia) return;
        arraste.destino = {
            x: ajustar(arraste.x + dx / arraste.area.width * limite),
            y: ajustar(arraste.y + dy / arraste.area.height * limite)
        };
        this.posicionar(evento.currentTarget, arraste.destino);
    }

    soltar(evento) {
        if (this.arraste?.pointerId !== evento.pointerId) return;
        this.arrastar(evento);
        const { id, destino } = this.arraste;
        this.arraste = null;
        if (destino) {
            this.arrasteConcluido = id;
            this.seletorPinos?.fechar();
            this.selecionar(null);
            this.salvarPosicao(id, destino);
        } else if (!this.seletorPinos) this.selecionar(id);
    }

    cancelar(evento) {
        if (this.arraste?.pointerId === evento.pointerId) this.soltarSemMover();
    }

    soltarSemMover() {
        const id = this.arraste?.id;
        if (!id) return;
        this.arraste = null;
        const pino = this.estado?.pinos.find(item => item.id === id);
        if (pino) this.posicionar(this.botoes.get(id), pino);
    }

    moverParaPonto(evento) {
        if (this.mesa.interfaceCena?.acoesMapa?.mirando || evento.defaultPrevented) return;
        if (this.seletorPinos && !this.seletorPinos.painel.hidden) return;
        if (!this.estado?.pinos.some(p => p.id===this.selecionado && p.movel) || evento.target.closest('.rpg9-cena-pino')) return;
        const { left, top, width, height } = this.quadro.getBoundingClientRect();
        this.salvarPosicao(this.selecionado, {
            x: ajustar((evento.clientX - left) / width * limite),
            y: ajustar((evento.clientY - top) / height * limite)
        });
        this.selecionar(null);
    }

    moverComTeclado(id, evento) {
        if (this.mesa.interfaceCena?.acoesMapa?.mirando) return;
        const vetor = setas[evento.key];
        if (!vetor) return;
        evento.preventDefault();
        const pino = this.estado?.pinos.find(item => item.id === id);
        if (pino?.movel && !evento.repeat) this.salvarPosicao(id, {
            x: ajustar(pino.x + vetor[0]), y: ajustar(pino.y + vetor[1])
        });
    }

    async salvarPosicao(id, destino) {
        const pino = this.estado?.pinos.find(item => item.id === id);
        if (!pino?.movel || this.movendo.has(id) || this.mesa.trocaPendente) return;
        const elemento = this.botoes.get(id);
        if (pino.x === destino.x && pino.y === destino.y) {
            this.posicionar(elemento, pino);
            return;
        }
        const movimentos = this.movendo;
        movimentos.add(id);
        this.posicionar(elemento, destino);
        try {
            await this.receber(await this.mesa.rpc('rpg9_alterar_cena', {
                p_acao: 'mover', p_dados: { id, ...destino }
            }));
        } catch (erro) {
            if (this.movendo === movimentos) this.avisar(erro.message || 'Não foi possível mover o pino.', true);
        } finally {
            movimentos.delete(id);
            const atual = this.estado?.pinos.find(item => item.id === id);
            if (atual) this.posicionar(elemento, atual);
        }
    }

    atualizarControles() {
        this.atualizarInvocacoes?.();
        this.atualizarChefes?.();
        this.atualizarDuplas?.();
        this.atualizarTatica?.();
        if (this.mesa.interfaceCena && !this.estado?.fundo) {
            const t = this.mesa.estado.tatica;
            const proporcao = t ? t.largura / t.altura : null;
            if (this.proporcaoTatica !== proporcao) {
                this.proporcaoTatica = proporcao;
                this.dimensionar();
            }
        }
        this.atualizarElementos?.();
        if (this.resultados && this.painel.isConnected && this.estadoResultados !== this.mesa.estado) {
            const aberto = this.resultados.firstChild?.open;
            const painel = this.mesa.sistema.painelResolucao(this.mesa);
            painel.open = Boolean(aberto);
            this.resultados.replaceChildren(painel);
            this.estadoResultados = this.mesa.estado;
        }
        this.objetos?.atualizar();
        if (this.painel.isConnected) this.npcs?.atualizar();
        if (this.painel.isConnected) this.cartasEmJogo?.atualizar(this.estado);
        this.controlesMestre.hidden = !this.mesa.estado.mestre;
        const temImagem = Boolean(this.estado?.fundo);
        this.enviarImagem.disabled = !this.estado;
        this.enviarImagem.textContent = temImagem ? 'Trocar imagem' : 'Enviar imagem';
        this.apagarImagem.hidden = !temImagem;
        this.personagens.disabled = !this.estado;
        const cena = this.mesa.estado.cenas?.find(c => c.id === this.mesa.cenaId);
        this.personagens.textContent = cena || this.mesa.estado.modo === 'rpg9' ? 'Pinos visíveis' : 'Personagens da cena';
        this.editarElenco.hidden = !cena;
        this.novoNpc.hidden = !cena || cena.estado === 'encerrada' || cena.sessao_id !== (this.mesa.estado.sessao_ativa_id ?? null);
        if (this.menuAvatar && !this.menuAvatar.hidden && this.estadoOpcoes !== this.mesa.estado) {
            this.estadoOpcoes = this.mesa.estado;
            this.abrirOpcoesAvatar(this.selecionado, false);
        }
        this.diminuir.disabled = this.zoom <= (this.enquadrar ? 0 : zoomInicial);
        this.aumentar.disabled = this.zoom === escalas.length - 1;
        if (this.enquadrar) {
            this.enquadrar.disabled = this.zoom === zoomInicial;
            this.escala.value = escalas[this.zoom] * 100 + '%';
            this.quadro.dataset.escala = escalas[this.zoom] * 100;
        }
        this.ambientacao?.controles();
        this.dialogos?.atualizar();
        this.mesa.atividades?.sincronizar(true);
        this.segredos?.atualizar();
        if (this.mesa.estado.modo === 'rpg9' && this.mesa.estado.mestre) {
            this.direcao ??= new PainelDirecao(this);
            this.direcao.atualizar();
        } else if (this.direcao) {
            this.direcao.sair();
            this.direcao.painel.remove();
            this.direcao = null;
        }
        this.mesa.interfaceCena?.atualizar();
    }

    dimensionar() {
        const w = this.area.clientWidth, h = this.area.clientHeight;
        if (!w || !h) return;
        // Sem ilustração nem escala tática, o tabuleiro pode ocupar toda a área.
        if (this.mesa.interfaceCena && !this.estado?.fundo) {
            this.proporcao = this.proporcaoTatica ?? w / h;
        }
        const largura = Math.min(w, h * this.proporcao);
        // Abaixo de 100%, afastar reduz os pinos sem aproximar seus centros.
        const escala = Math.max(1, escalas[this.zoom]);
        // Conservar o centro relativo quando o chat ou a janela mudam de tamanho.
        const anterior = this.dimensoes;
        const ajustarCentro = this.mesa.interfaceCena && anterior && (w !== anterior.w || h !== anterior.h);
        // Um painel maior pode limitar o deslocamento. Guardar o centro
        // desejado até o usuário voltar a deslocar ou alterar a escala.
        const x = ajustarCentro && (anterior.esquerda === this.area.scrollLeft ? anterior.x
            : (this.area.scrollLeft + anterior.w / 2) / anterior.totalX);
        const y = ajustarCentro && (anterior.topo === this.area.scrollTop ? anterior.y
            : (this.area.scrollTop + anterior.h / 2) / anterior.totalY);
        this.quadro.style.width = largura * escala + 'px';
        this.quadro.style.height = largura / this.proporcao * escala + 'px';
        if (this.mesa.interfaceCena) {
            const totalX = this.area.scrollWidth, totalY = this.area.scrollHeight;
            if (ajustarCentro) this.area.scrollTo(x * totalX - w / 2, y * totalY - h / 2);
            if (ajustarCentro || !anterior || totalX !== anterior.totalX || totalY !== anterior.totalY) {
                this.dimensoes = { w, h, totalX, totalY };
                if (ajustarCentro) Object.assign(this.dimensoes, {
                    x, y, esquerda: this.area.scrollLeft, topo: this.area.scrollTop
                });
            }
        }
    }

    mudarZoom(destino) {
        if (destino < (this.enquadrar ? 0 : zoomInicial) || destino >= escalas.length) return;
        this.seletorPinos?.fechar();
        this.soltarSemMover();
        const x = (this.area.scrollLeft + this.area.clientWidth / 2) / this.area.scrollWidth || 0.5;
        const y = (this.area.scrollTop + this.area.clientHeight / 2) / this.area.scrollHeight || 0.5;
        this.zoom = destino;
        this.dimensionar();
        this.area.scrollTo(x * this.area.scrollWidth - this.area.clientWidth / 2,
            y * this.area.scrollHeight - this.area.clientHeight / 2);
        this.atualizarControles();
    }

    async alternarTelaCheia() {
        const painel = this.mesa.interfaceCena;
        if (painel) return painel.ampliar(!painel.ampliada);
        if (document.fullscreenElement === this.palco) {
            await document.exitFullscreen();
        } else if (this.palco.classList.contains('rpg9-cena-expandida')) {
            this.atualizarTelaCheia(false);
        } else if (this.palco.requestFullscreen) {
            try {
                await this.palco.requestFullscreen();
            } catch {
                this.atualizarTelaCheia(true);
            }
        } else {
            this.atualizarTelaCheia(true);
        }
    }

    atualizarTelaCheia(expandida = false) {
        if (this.mesa.interfaceCena) return;
        this.palco.classList.toggle('rpg9-cena-expandida', expandida);
        this.telaCheia.textContent = expandida || document.fullscreenElement === this.palco ? 'Sair da tela cheia do mapa' : 'Tela cheia do mapa';
    }

    escolherImagem() {
        const arquivo = entrada('file', '', { accept: formatosImagem, required: true });
        const trocando = Boolean(this.estado.fundo);
        this.mesa.abrirFormulario(trocando ? 'Trocar imagem' : 'Enviar imagem', [
            campo('Imagem da cena', arquivo, trocando
                ? 'O novo fundo substitui o anterior. Os pinos mantêm suas posições.'
                : 'Escolha um mapa ou outra imagem em JPG, PNG ou WebP.')
        ], 'Publicar imagem', async () => {
            await this.mesa.midias.salvar(this.mesa.sala, null, arquivo.files[0], this.mesa.cenaId);
            await this.carregar();
        });
    }

    escolherPersonagens() {
        const elenco = this.mesa.estado.cenas?.find(c => c.id === this.mesa.cenaId)?.fichas;
        const fichas = this.mesa.personagens.filter(f => !elenco || elenco.includes(f.id));
        const visiveis = new Set(this.estado.pinos.map(pino => pino.id));
        const lista = no('fieldset', null, 'rpg9-cena-selecao');
        lista.append(no('legend', 'Quem aparece na cena'));
        for (const ficha of fichas) {
            lista.append(marcar(ficha.nome + (ficha.tipo === 'npc' ? ' · NPC' : ''), ficha.id, visiveis.has(ficha.id)));
        }
        if (!fichas.length) lista.append(textoVazio('Cadastre personagens ou NPCs na aba Fichas.'));
        this.mesa.abrirFormulario(elenco ? 'Pinos visíveis' : 'Personagens da cena', [lista], 'Aplicar seleção', async () => {
            const selecionados = Array.from(lista.querySelectorAll('input:checked'), item => item.value);
            const evento = await this.mesa.rpc('rpg9_alterar_cena', {
                p_acao: 'pinos', p_dados: { fichas: selecionados }
            });
            await this.receber(evento);
        });
    }
}

