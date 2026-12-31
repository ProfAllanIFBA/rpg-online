import { botao, campo, entrada, grupo, no, numero, seletor, textoVazio } from './rpg9-ui.js?v=7';
import { CenaRpg9 } from './rpg9-cena.js?v=57';
import { InterfaceCena } from './rpg9-interface-cena.js?v=6';
import { MidiasRpg9 } from './rpg9-midia.js?v=5';

import { EncontrosRpg9 } from './rpg9-encontros.js?v=2';
import { DiarioRpg9 } from './rpg9-diario.js?v=4';
import { MapaMundiRpg9 } from './rpg9-mapa-mundi.js?v=3';

const mostrarDiario = mesa => mesa.diario.abrir();
const mostrarMapaMundi = mesa => mesa.mapaMundi.abrir();
const mostrarCena = mesa => mesa.cena.painel;
const sessaoInicial = { id: null, titulo: 'Sessão inicial' };

export class MesaCampanha {
    constructor({ banco, sala, elemento, estado, mostrar, mudarChat, mudarCena, atualizarAtalhos, testesChat, feedbackChat, usuario, sistema }) {
        this.sistema = sistema;
        this.atualizarAtalhos = atualizarAtalhos;
        this.abas = [...sistema.abas, ['Turnos e efeitos', mostrarTurnos], ['Jogadas', sistema.jogadas], ['Sessões', mostrarSessoes], ['Cena', mostrarCena]];
        if (estado.modo === 'rpg9') {
            this.encontros = new EncontrosRpg9(this);
            this.diario = new DiarioRpg9(this);
            this.mapaMundi = new MapaMundiRpg9(this);
            this.abas.push(['Diário', mostrarDiario], ['Mapa-múndi', mostrarMapaMundi]);
        }
        const abas = this.abas;
        this.banco = banco;
        this.sala = sala;
        this.raiz = elemento;
        this.estado = estado;
        this.preferencias = sistema.criarPreferencias?.(usuario ?? estado.eu);
        this.mostrarEvento = mostrar;
        this.mudarChat = mudarChat;
        this.testesChat = testesChat;
        this.mudarCena = mudarCena;
        this.sessaoConsultada = undefined;
        this.aba = 0;
        this.cenaId = null;
        this.trocaPendente = false;
        this.menuCenas = grupo('rpg9-seletor-cenas');
        this.atualizacao = null;
        this.pendente = false;
        this.midias = new MidiasRpg9(banco);
        this.cena = new CenaRpg9(this);

        this.tituloTurno = no('span', null, 'rpg9-turno');
        this.tituloTurno.setAttribute('aria-live', 'polite');
        const irAoChat = no('a', 'Ir ao chat', 'rpg9-ir-chat');
        irAoChat.href = '#tituloChat';
        const cabecalho = grupo('rpg9-linha rpg9-cabecalho', this.tituloTurno, irAoChat);
        this.feedback = sistema.criarFeedback?.(this, feedbackChat);
        const menu = no('div', null, 'rpg9-abas');
        menu.setAttribute('role', 'tablist');
        menu.setAttribute('aria-label', 'Menu da campanha');
        this.botoes = abas.map(([nome], i) => {
            const aba = botao(nome, () => this.abrirAba(i), 'rpg9-aba');
            aba.id = 'rpg9-aba-' + i;
            aba.setAttribute('role', 'tab');
            aba.setAttribute('aria-controls', 'rpg9-conteudo');
            aba.addEventListener('keydown', evento => {
                const destinos = { ArrowLeft: i - 1, ArrowRight: i + 1, Home: 0, End: abas.length - 1 };
                if (!(evento.key in destinos)) return;
                evento.preventDefault();
                const indice = (destinos[evento.key] + abas.length) % abas.length;
                this.abrirAba(indice);
                this.botoes[indice].focus();
            });
            return aba;
        });
        menu.append(...this.botoes);

        this.aviso = no('p', null, 'rpg9-aviso');
        this.aviso.setAttribute('role', 'status');
        this.conteudo = no('div', null, 'rpg9-conteudo');
        this.conteudo.id = 'rpg9-conteudo';
        this.conteudo.setAttribute('role', 'tabpanel');

        let areaJogo = this.conteudo;
        if (sistema.abrirFichaDeJogo) {
            this.fichaJogo = no('aside', null, 'rpg9-ficha-visual rpg9-pilha');
            this.fichaJogo.setAttribute('aria-labelledby', 'rpg9-ficha-visual-titulo');
            this.fichaJogo.hidden = true;
            areaJogo = grupo('rpg9-area-jogo', this.conteudo, this.fichaJogo);
        }
        this.dialogo = no('dialog', null, 'rpg9-dialogo');
        if (estado.modo === 'gurps') this.dialogo.classList.add('gurps-dialogo');
        this.dialogo.setAttribute('aria-labelledby', 'rpg9-dialogo-titulo');
        this.dialogo.addEventListener('close', () => {
            if (!this.dialogo.open && this.dialogo.querySelector('.u05-consulta,.u05-editor')) this.dialogo.replaceChildren();
        });
        if (sistema.opcoesDoAvatar) this.dialogo.addEventListener('close', () => this.cena.atualizarAlvosPreparados());
        this.dialogo.addEventListener('cancel', evento => {
            if (this.dialogo.querySelector('[aria-busy="true"]')) evento.preventDefault();
        });
        this.raiz.replaceChildren(cabecalho, this.menuCenas, menu, this.aviso, areaJogo, this.dialogo);
        if (this.preferencias) cabecalho.append(this.preferencias.montar(this));
        this.raiz.hidden = false;
        if (estado.modo === 'rpg9' && document.body.classList.contains('mesa-rpg9')) {
            if (sistema.Atividades) this.atividades = new sistema.Atividades(this);
            this.interfaceCena = new InterfaceCena(this, cabecalho, menu);
            this.aba = abas.findIndex(([, mostrar]) => mostrar === mostrarCena);
        }
        if (sistema.menuCenas) {
            let id;
            try { id = sessionStorage.getItem(this.chaveDaCena()); } catch {}
            const cenas = estado.cenas ?? [];
            const inicial = cenas.find(c => c.id === id && c.sessao_id === (estado.sessao_ativa_id ?? null))
                ?? (id === '' ? null : cenas.find(c => c.minha && c.estado === 'aberta' && c.sessao_id === (estado.sessao_ativa_id ?? null)));
            if (inicial) this.trocarCena(inicial.id);
        }
        this.renderizar();
    }

    chaveDaCena() { return 'rpg9-cena:' + this.sala + ':' + this.estado.eu; }

    async trocarCena(id) {
        if (this.trocaPendente) {
            this.proximaCena = id;
            return;
        }
        if (this.dialogo.open) this.dialogo.close();
        this.interfaceCena?.acoesMapa.cancelar();
        const anterior = this.cenaId;
        this.trocaPendente = true;
        this.cena.direcao?.atualizar();
        this.sistema.fecharCartaDeJogo?.(this);
        this.sistema.fecharFichaDeJogo?.(this);
        try {
            const { data, error } = await this.banco.rpc('rpg9_na_cena', {
                p_sala: this.sala, p_cena: id, p_pedido: 'estado_da_mesa', p_dados: {}
            });
            if (error) throw error;
            this.cenaId = id;
            try { sessionStorage.setItem(this.chaveDaCena(),id ?? ''); } catch {}
            this.estado = data;
            this.sessaoConsultada = undefined;
            this.feedback?.limparSelos();
            this.cena.limparContexto();
            this.renderizar();
            this.diario?.atualizar();
            if (this.cena.ativo) await this.cena.carregar();
        } catch (e) {
            this.cenaId = anterior;
            this.renderizar();
            if (this.cena.ativo && !this.cena.estado) this.cena.carregar();
            this.informar(e.message || 'Não foi possível abrir a cena.', 'acao');
        } finally {
            this.trocaPendente = false;
            this.interfaceCena?.acoesMapa.fila.renderizar();
            this.interfaceCena?.acoesMapa.atualizar();
            this.cena.direcao?.atualizar(true);
            const proxima = this.proximaCena;
            this.proximaCena = undefined;
            if (proxima !== undefined && proxima !== this.cenaId) await this.trocarCena(proxima);
            else if (this.relerAposTroca) {
                this.relerAposTroca = false;
                this.atualizar();
            }
        }
    }

    abrirAba(indice) {
        this.aba = indice;
        this.pedidoFicha = null;
        if (indice === 0 && this.estado.fichas_completas === false) this.atualizar();
        if (this.abas[indice][1] === mostrarCena) this.sessaoConsultada = undefined;
        this.renderizar();
    }

    abrirJogadas() {
        this.abrirAba(this.abas.findIndex(([, mostrar]) => mostrar === this.sistema.jogadas));
    }

    get personagens() {
        return this.estado.fichas.filter(f => f.tipo !== 'modelo').map(f => ({
            id: f.id, nome: f.nome ?? f.dados.nome, dono_id: f.dono_id, tipo: f.dono_id ? 'jogador' : 'npc'
        }));
    }

    async abrirFicha(id) {
        let ficha = this.estado.fichas.find(f => f.id === id);
        if (!ficha || (!this.estado.mestre && ficha.dono_id !== this.estado.eu)) return;
        const pedido = this.pedidoFicha = Symbol();
        try {
            if (this.estado.fichas_completas === false) ficha = await this.rpc('mesa_ler_ficha', { p_ficha: id });
            if (pedido === this.pedidoFicha) this.sistema.editar(this, ficha);
        } catch (erro) { this.informar(erro.message || 'Não foi possível abrir a ficha.', 'acao'); }
    }

    abrirFichasDoJogador(nome) {
        const dono = this.estado.jogadores.find(j => j.nome === nome)?.id;
        const fichas = dono ? this.personagens.filter(f => f.dono_id === dono) : [];
        if (!fichas.length) return this.informar('Este participante ainda não tem ficha.');
        if (fichas.length === 1) return this.abrirFicha(fichas[0].id);
        this.abrirDialogo('Fichas de ' + nome, grupo('rpg9-pilha', ...fichas.map(f => botao(f.nome, () => this.abrirFicha(f.id)))));
    }

    nomeJogador(id) {
        return this.estado.jogadores.find(pessoa => pessoa.id === id)?.nome ?? 'Jogador ausente';
    }

    verSessao(id) {
        this.sessaoConsultada = id;
        this.renderizar();
    }

    renderizar() {
        const { turno, vez, sessao_ativa_id, sessoes = [] } = this.estado;
        this.atualizarAtalhos?.(this);
        const ativa = sessao_ativa_id ?? null;
        if (this.sessaoConsultada === ativa) this.sessaoConsultada = undefined;
        const id = this.sessaoConsultada === undefined ? ativa : this.sessaoConsultada;
        const sessao = sessoes.find(item => item.id === id) ?? sessaoInicial;
        const cena = this.estado.cenas?.find(c => c.id === this.cenaId);
        const verCena = cena && this.sessaoConsultada === undefined;
        const consulta = id !== ativa || this.estado.pode_agir_cena === false;
        this.mudarChat(verCena ? {id: cena.id, titulo: cena.nome} : sessao, consulta);
        if (this.testesChat) this.sistema.testesNoChat?.(this, this.testesChat, consulta || (this.cenaId && !verCena));
        if (this.sistema.menuCenas) this.menuCenas.replaceChildren(this.sistema.menuCenas(this));
        this.tituloTurno.textContent = this.estado.turnos_ativos === false ? 'Sem contagem de turnos'
            : 'Turno ' + turno + ' · ' + (vez ? 'Vez de ' + this.nomeJogador(vez) : 'Vez livre');
        this.feedback?.atualizarTurno(consulta);
        this.botoes.forEach((aba, i) => {
            aba.setAttribute('aria-selected', String(i === this.aba));
            aba.tabIndex = i === this.aba ? 0 : -1;
        });
        this.conteudo.setAttribute('aria-labelledby', this.botoes[this.aba].id);
        const mostrarAba = this.abas[this.aba][1];
        const emCena = mostrarAba === mostrarCena;
        const painelPermanente = emCena ? this.cena.painel
            : mostrarAba === mostrarDiario || mostrarAba === mostrarMapaMundi ? mostrarAba(this) : null;
        if (!painelPermanente || this.conteudo.firstElementChild !== painelPermanente) {
            const faltamFichas = this.aba === 0 && this.estado.fichas_completas === false;
            this.conteudo.replaceChildren(faltamFichas ? textoVazio('Carregando fichas…') : painelPermanente ?? mostrarAba(this));
        }
        this.mudarCena(emCena, emCena ? this.sistema.dados?.(this) : null);
        this.interfaceCena?.exibir(emCena);
        if (emCena) this.interfaceCena?.integrarDado();
        this.cena.exibir(emCena);
        if (emCena) this.sistema.atualizarBarra?.(this);
        this.sistema.atualizarCartaDeJogo?.(this);
        this.sistema.atualizarFichaDeJogo?.(this);
        this.cena.atualizarControles();
        this.atividades?.sincronizar();
        this.interfaceCena?.resposta?.confirmacao.querySelector('form')?.dispatchEvent(new Event('mesa:estado'));
        this.dialogo.querySelector('form')?.dispatchEvent(new Event('mesa:estado'));
        this.dialogo.querySelector('[data-rpg9-ficha]')?.dispatchEvent(new Event('mesa:estado'));
        this.dialogo.querySelector('[data-rpg9-acampamento]')?.dispatchEvent(new Event('mesa:estado'));
    }

    async rpc(nome, dados = {}) {
        if (this.hibrido49 && this.estado.modo === 'rpg9' && this.estado.mestre) {
            const { consultarDado, resolverHibrido } = await import('./rpg9-hibrido.js?v=1');
            if (consultarDado(this,nome,dados)) return resolverHibrido(this,nome,dados);
        }
        const contextual = this.estado.modo === 'rpg9' && (this.cenaId || nome === 'rpg9_elementos') && ['rpg9_chefe','rpg9_invocacao','rpg9_dupla','rpg9_elementos','estado_da_mesa','rpg9_operar','rpg9_tatica','rpg9_alterar_cena','rpg9_cena','rpg9_carta','rpg9_consultar_efeito','rpg9_miniaturas_cena','rpg9_ambientar','rpg9_explorar','rpg9_investigar'].includes(nome);
        const { data, error } = contextual ? await this.banco.rpc('rpg9_na_cena', {p_sala:this.sala,p_cena:this.cenaId ?? null,p_pedido:nome,p_dados:dados})
            : await this.banco.rpc(nome, { p_sala: this.sala, ...dados });
        if (error) throw error;
        return data;
    }

    atualizar() {
        // A resposta antiga seria descartada. Agrupar os avisos no último destino.
        if (this.trocaPendente) {
            this.relerAposTroca = true;
            return Promise.resolve();
        }
        this.pendente = true;
        if (!this.atualizacao) {
            // Agrupar apenas avisos do mesmo ciclo. Um aviso durante a RPC pede nova leitura.
            this.atualizacao = Promise.resolve().then(() => this.carregarEstado()).finally(() => {
                this.atualizacao = null;
                if (this.pendente) return this.atualizar();
            });
        }
        return this.atualizacao;
    }

    async carregarEstado() {
        while (this.pendente) {
            this.pendente = false;
            try {
                const resumir = this.aba !== 0 && this.estado.modo !== 'rpg9';
                const cenaPedida = this.cenaId;
                const estado = await this.rpc(resumir ? 'mesa_resumo' : 'estado_da_mesa');
                if (this.trocaPendente || cenaPedida !== this.cenaId) continue;
                if (resumir && this.aba === 0) { this.pendente = true; continue; }
                const mudou = JSON.stringify(estado) !== JSON.stringify(this.estado);
                if (mudou) {
                    const mudouMestre = this.estado.mestre !== estado.mestre;
                    if (mudouMestre || estado.pode_agir_cena !== this.estado.pode_agir_cena) {
                        this.feedback?.limparSelos();
                        this.feedback?.limparMapa();
                    }
                    if (mudouMestre) {
                        if (this.cena.ambientacao) this.cena.limparContexto();
                        this.pedidoFicha = null;
                        if (this.dialogo.open) this.dialogo.close();
                        this.dialogo.replaceChildren();
                        this.sistema.fecharFichaDeJogo?.(this);
                    }
                    if (this.cenaId && (estado.sessao_ativa_id !== this.estado.sessao_ativa_id || !estado.cenas?.some(c => c.id === this.cenaId))) {
                        await this.trocarCena(null);
                        continue;
                    }
                    this.estado = estado;
                    this.renderizar();

                    if (mudouMestre) {
                        this.informar(estado.mestre ? 'Você assumiu a mestria desta mesa.' : 'Você agora participa como jogador.');
                    }
                }
                // A cena recebe também avisos próprios, inclusive de movimento.
                // Sem revisão conhecida, preservar a leitura completa.
                if (this.cena.ativo && estado.modo === 'rpg9') {
                    const revisao = this.cena.estado?.revisao;
                    if (mudou || !Number.isInteger(estado.cena_revisao) || revisao !== estado.cena_revisao ||
                        revisao < this.cena.revisaoRecebida) {
                        this.cena.carregar(true);
                    }
                }
                if (this.aviso.dataset.erro === 'sincronizacao') this.informar('');
            } catch (erro) {
                if (this.cenaId && erro.code === 'P0002') { await this.trocarCena(null); continue; }
                this.informar('Não foi possível atualizar a mesa. ' + erro.message, 'sincronizacao');
            }
        }
    }

    informar(texto, erro = '') {
        this.aviso.textContent = texto;
        this.aviso.dataset.erro = erro;
    }

    async operar(acao, dados) {
        // A mesma pendência pode estar aberta no mapa, na ficha e no chat.
        // Serializar localmente só essa origem. A transação continua no servidor.
        const chave = this.interfaceCena?.acoesMapa.fila.chaveOperacao(acao, dados);
        if (!chave) return this.enviarOperacao(acao, dados);
        const ocupadas = this.operacoesEmCurso ??= new Set();
        if (ocupadas.has(chave)) throw Error('Esta jogada já está em andamento.');
        ocupadas.add(chave);
        const fila = this.interfaceCena.acoesMapa.fila, contexto = fila.contexto;
        try {
            const resultado = await this.enviarOperacao(acao, dados);
            if (contexto === fila.contexto) {
                fila.concluida(acao, dados);
                if (!fila.itens.some(i => i.chave === chave) && /^(defesa|resistencia):/.test(chave)) {
                    this.interfaceCena.resposta?.fechar();
                }
            }
            return resultado;
        } finally {
            ocupadas.delete(chave);
        }
    }

    async enviarOperacao(acao, dados) {
        if (this.trocaPendente) throw new Error('Aguarde a abertura da cena.');
        const consulta = this.consultaFichaJogo;
        // Preservar a intervenção da Etapa 43 também no preparo compacto do mestre.
        // A operação interna conserva integralmente os argumentos e o fluxo normal de uso.
        const rapido = acao === 'usar_cartas' && this.estado.modo === 'rpg9' && this.estado.mestre
            && ((consulta?.id === dados?.ficha_id && ['acoes','preparo'].includes(consulta.secao))
                || this.interfaceCena?.acoesMapa.preparo?.executor === dados?.ficha_id)
            && this.estado.pode_agir_cena !== false && this.sessaoConsultada === undefined;
        const assinatura = rapido ? JSON.stringify(dados) : null;
        if (rapido && this.intervencaoUso?.assinatura !== assinatura)
            this.intervencaoUso = { assinatura, id:crypto.randomUUID() };
        const pedido = rapido ? { pedido: this.intervencaoUso.id, operacao:'usar', ficha_id:dados.ficha_id, revisao:dados.revisao,
            cena_id:this.cenaId??null,sessao_id:this.estado.sessao_ativa_id??null,cena_acoes:this.estado.cena_acoes,turno:this.estado.turno,dados } : dados;
        const resultado = await this.rpc(this.estado.modo === 'rpg9' ? 'rpg9_operar' : 'mesa_operar', { p_acao: rapido?'intervencao_rapida':acao, p_dados: pedido ?? {} });
        if (rapido) this.intervencaoUso = null;
        if (resultado.evento) {
            this.mostrarEvento(resultado.evento);
            this.informar(resultado.evento.conteudo?.split('\nDetalhes da jogada\n')[0]);
        }
        if (acao !== 'rolar') await this.atualizar();
        if (resultado.aguarda_automacao) {
            this.informar('Avanço pendente em Direção do mestre → Automação.');
            if (this.cena?.ativo) this.cena.direcao?.selecionar('automacao');
        }
        return resultado;
    }

    async executar(controle, agir) {
        if (controle.disabled) return false;
        controle.disabled = true;
        controle.setAttribute('aria-busy', 'true');
        this.informar('');
        const avisoDialogo = controle.closest('dialog')?.querySelector('.rpg9-aviso');
        if (avisoDialogo) avisoDialogo.textContent = '';
        try {
            await agir();
            return true;
        } catch (erro) {
            const texto = erro.message || 'A ação não foi concluída.';
            if (avisoDialogo) {
                avisoDialogo.textContent = texto;
                avisoDialogo.dataset.erro = 'acao';
            } else {
                this.informar(texto, 'acao');
            }
            return false;
        } finally {
            controle.removeAttribute('aria-busy');
            controle.disabled = false;
        }
    }

    abrirDialogo(titulo, conteudo, { voltar, carta, janela = this.dialogo } = {}) {
        const nome = no('h2', titulo);
        const principal = janela === this.dialogo;
        nome.id = principal ? 'rpg9-dialogo-titulo' : 'resposta-titulo';
        const fechar = botao('Fechar', () => {
            if (!janela.querySelector('[aria-busy="true"]')) janela.close();
        });
        const cabecalho = grupo('rpg9-linha rpg9-dialogo-cabecalho', nome, fechar);
        const aviso = no('p', null, 'rpg9-aviso');
        aviso.setAttribute('role', 'status');
        janela.replaceChildren(cabecalho, aviso, conteudo);
        if (voltar) janela.append(botao('Voltar à ficha', voltar));
        janela.classList.toggle('rpg9-dialogo-carta', Boolean(carta));
        janela.scrollTop = 0;
        if (!janela.open) janela.showModal();
        if (principal) {
            this.atividades?.cabecalho(cabecalho, conteudo);
            this.interfaceCena?.resposta?.avisar();
        }
    }

    abrirFormulario(titulo, campos, rotulo, salvar) {
        const resposta = this.interfaceCena?.resposta;
        const janela = resposta?.painel.open
            ? resposta.confirmacao : this.dialogo;
        const formulario = no('form', null, 'rpg9-formulario');
        const enviar = no('button', rotulo);
        enviar.type = 'submit';
        formulario.append(...campos, enviar);
        formulario.addEventListener('submit', async evento => {
            evento.preventDefault();
            if (await this.executar(enviar, salvar) && (!this.atividades || formulario.isConnected)) janela.close();
        });
        this.abrirDialogo(titulo, formulario, { janela });
        return { formulario, enviar, cabecalho: janela.querySelector('h2') };
    }
}

function mostrarSessoes(mesa) {
    const { campanha, mestre, sessoes = [] } = mesa.estado;
    const ativa = mesa.estado.sessao_ativa_id ?? null;
    const painel = no('section', null, 'rpg9-pilha');
    const cabecalho = grupo('rpg9-linha', no('h3', campanha ? 'Campanha · ' + campanha : 'Campanha'));
    if (mestre) cabecalho.append(botao('Nova sessão', () => {
        const titulo = entrada('text', '', { required: true, maxLength: 120 });
        const primeira=mesa.estado.modo==='rpg9' ? entrada('text','',{maxLength:100,placeholder:'Ex.: Briga da taverna'}) : null;
        mesa.abrirFormulario('Nova sessão', [
            campo('Nome da sessão', titulo, 'A nova sessão começa com chat próprio e fica ativa para a mesa.'),
            ...(primeira ? [campo('Preparar a primeira cena (opcional)',primeira)] : [])
        ], 'Criar e ativar', () => mesa.operar('criar_sessao', { titulo: titulo.value, ...(primeira?.value.trim() && {primeira_cena:primeira.value.trim()}) }));
    }, 'rpg9-primario'));
    painel.append(cabecalho);

    for (const sessao of [...sessoes, sessaoInicial]) {
        const atual = sessao.id === ativa;
        const rotulo = atual ? 'Sessão ativa' : mesa.sessaoConsultada === sessao.id ? 'Em consulta' : '';
        const item = grupo('rpg9-bloco',
            grupo('rpg9-linha', no('h4', sessao.titulo), ...(rotulo ? [no('small', rotulo)] : [])));
        const chat = no('a', 'Ver chat');
        chat.href = '#tituloChat';
        chat.addEventListener('click', () => mesa.verSessao(sessao.id));
        const acoes = grupo('rpg9-acoes', chat);
        if (mestre && !atual) acoes.append(botao('Ativar sessão', b => mesa.executar(b,
            () => mesa.operar('ativar_sessao', { sessao_id: sessao.id }))));
        item.append(acoes);
        const cenas=(mesa.estado.cenas ?? []).filter(c => c.sessao_id===sessao.id);
        for (const c of cenas) item.append(botao('Ver cena · '+c.nome, () => mesa.trocarCena(c.id),'rpg9-link'));
        painel.append(item);
    }

    if (mestre) mesa.sistema.tarefas(mesa, painel);
    return painel;
}

function mostrarTurnos(mesa) {
    if (mesa.sistema.turnos) return mesa.sistema.turnos(mesa);
    const { turno, vez, mestre, jogadores, efeitos } = mesa.estado;
    const painel = no('section', null, 'rpg9-pilha');
    if (mestre) {
        const jogador = seletor([['', 'Vez livre'], ...jogadores.map(p => [p.id, p.nome])], vez ?? '');
        const definir = botao('Liberar vez', b => mesa.executar(b, () => mesa.operar('vez', { vez: jogador.value || null })));
        const avancar = botao('Avançar turno', b => mesa.executar(b,
            () => mesa.operar('avancar', { turno, vez: jogador.value || null })), 'rpg9-primario');
        painel.append(grupo('rpg9-turnos-controles', campo('Quem pode agir', jogador), grupo('rpg9-acoes', definir, avancar)));
    }
    const cabecalho = grupo('rpg9-linha', no('h3', 'Efeitos por turno'));
    if (mestre) cabecalho.append(botao('Anotar efeito', () => {
        const texto = entrada('textarea', '', { required: true, maxLength: 2000, rows: 4 });
        const duracao = entrada('number', 3, { required: true, min: 1, max: 9999 });
        mesa.abrirFormulario('Anotar efeito', [
            campo('Efeito e alvo', texto), campo('Duração em turnos', duracao)
        ], 'Iniciar contagem', () => mesa.operar('efeito', { texto: texto.value, duracao: numero(duracao) }));
    }));
    painel.append(cabecalho, textoVazio('Cada efeito perde um turno quando o mestre usa “Avançar turno”.'));
    if (!efeitos.length) painel.append(textoVazio('Nenhum efeito anotado.'));
    for (const efeito of [...efeitos].sort((a, b) => Number(b.restam > 0) - Number(a.restam > 0))) {
        const status = efeito.restam > 0
            ? efeito.restam + ' de ' + efeito.duracao + ' turno(s)'
            : efeito.fim_manual ? 'Encerrado pelo mestre' : 'Duração cumprida';
        const cartao = no('article', null, 'rpg9-bloco');
        const topo = grupo('rpg9-linha', no('strong', status), no('small', 'Início no turno ' + efeito.inicio));
        cartao.append(topo, no('p', efeito.texto, 'rpg9-texto'));
        if (mestre && efeito.restam > 0) {
            cartao.append(botao('Encerrar efeito', b => mesa.executar(b,
                () => mesa.operar('encerrar_efeito', { id: efeito.id }))));
        }
        painel.append(cartao);
    }
    return painel;
}

