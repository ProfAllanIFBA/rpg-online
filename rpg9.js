import { botao, campo, entrada, grupo, no, numero, seletor, textoVazio } from './rpg9-ui.js?v=2';
import { CenaRpg9 } from './rpg9-cena.js?v=3';
import { MidiasRpg9 } from './rpg9-midia.js?v=2';

const mostrarCena = mesa => mesa.cena.painel;
const sessaoInicial = { id: null, titulo: 'Sessão inicial' };

export class MesaCampanha {
    constructor({ banco, sala, elemento, estado, mostrar, mudarChat, mudarCena, atualizarAtalhos, sistema }) {
        this.sistema = sistema;
        this.atualizarAtalhos = atualizarAtalhos;
        this.abas = [...sistema.abas, ['Turnos e efeitos', mostrarTurnos], ['Jogadas', sistema.jogadas], ['Sessões', mostrarSessoes], ['Cena', mostrarCena]];
        const abas = this.abas;
        this.banco = banco;
        this.sala = sala;
        this.raiz = elemento;
        this.estado = estado;
        this.mostrarEvento = mostrar;
        this.mudarChat = mudarChat;
        this.mudarCena = mudarCena;
        this.sessaoConsultada = undefined;
        this.aba = 0;
        this.atualizacao = null;
        this.pendente = false;
        this.midias = new MidiasRpg9(banco);
        this.cena = new CenaRpg9(this);

        this.tituloTurno = no('span', null, 'rpg9-turno');
        this.tituloTurno.setAttribute('aria-live', 'polite');
        const irAoChat = no('a', 'Ir ao chat', 'rpg9-ir-chat');
        irAoChat.href = '#tituloChat';
        const cabecalho = grupo('rpg9-linha rpg9-cabecalho', this.tituloTurno, irAoChat);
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

        this.dialogo = no('dialog', null, 'rpg9-dialogo');
        if (estado.modo === 'gurps') this.dialogo.classList.add('gurps-dialogo');
        this.dialogo.setAttribute('aria-labelledby', 'rpg9-dialogo-titulo');
        this.dialogo.addEventListener('cancel', evento => {
            if (this.dialogo.querySelector('[aria-busy="true"]')) evento.preventDefault();
        });
        this.raiz.replaceChildren(cabecalho, menu, this.aviso, this.conteudo, this.dialogo);
        this.raiz.hidden = false;
        this.renderizar();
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
        this.mudarChat(sessao, id !== ativa);
        this.tituloTurno.textContent = 'Turno ' + turno + ' · ' + (vez ? 'Vez de ' + this.nomeJogador(vez) : 'Vez livre');
        this.botoes.forEach((aba, i) => {
            aba.setAttribute('aria-selected', String(i === this.aba));
            aba.tabIndex = i === this.aba ? 0 : -1;
        });
        this.conteudo.setAttribute('aria-labelledby', this.botoes[this.aba].id);
        const mostrarAba = this.abas[this.aba][1];
        const emCena = mostrarAba === mostrarCena;
        if (!emCena || this.conteudo.firstElementChild !== this.cena.painel) {
            const faltamFichas = this.aba === 0 && this.estado.fichas_completas === false;
            this.conteudo.replaceChildren(faltamFichas ? textoVazio('Carregando fichas…') : mostrarAba(this));
        }
        this.mudarCena(emCena, emCena ? this.sistema.dados?.(this) : null);
        this.cena.atualizarControles();
        this.cena.exibir(emCena);
        this.dialogo.querySelector('form')?.dispatchEvent(new Event('mesa:estado'));
        this.dialogo.querySelector('[data-rpg9-ficha]')?.dispatchEvent(new Event('mesa:estado'));
    }

    async rpc(nome, dados = {}) {
        const { data, error } = await this.banco.rpc(nome, { p_sala: this.sala, ...dados });
        if (error) throw error;
        return data;
    }

    atualizar() {
        this.pendente = true;
        if (!this.atualizacao) {
            this.atualizacao = this.carregarEstado().finally(() => { this.atualizacao = null; });
        }
        return this.atualizacao;
    }

    async carregarEstado() {
        while (this.pendente) {
            this.pendente = false;
            try {
                const resumir = this.aba !== 0 && this.estado.modo !== 'rpg9';
                const estado = await this.rpc(resumir ? 'mesa_resumo' : 'estado_da_mesa');
                if (resumir && this.aba === 0) { this.pendente = true; continue; }
                if (JSON.stringify(estado) !== JSON.stringify(this.estado)) {
                    const mudouMestre = this.estado.mestre !== estado.mestre;
                    if (mudouMestre) {
                        this.pedidoFicha = null;
                        if (this.dialogo.open) this.dialogo.close();
                        this.dialogo.replaceChildren();
                    }
                    this.estado = estado;
                    this.renderizar();
                    if (mudouMestre) {
                        this.informar(estado.mestre ? 'Você assumiu a mestria desta mesa.' : 'Você agora participa como jogador.');
                    }
                }
                if (this.aviso.dataset.erro === 'sincronizacao') this.informar('');
            } catch (erro) {
                this.informar('Não foi possível atualizar a mesa. ' + erro.message, 'sincronizacao');
            }
        }
    }

    informar(texto, erro = '') {
        this.aviso.textContent = texto;
        this.aviso.dataset.erro = erro;
    }

    async operar(acao, dados) {
        const resultado = await this.rpc(this.estado.modo === 'rpg9' ? 'rpg9_operar' : 'mesa_operar', { p_acao: acao, p_dados: dados ?? {} });
        if (resultado.evento) {
            this.mostrarEvento(resultado.evento);
            this.informar(resultado.evento.conteudo);
        }
        if (acao !== 'rolar') await this.atualizar();
        return resultado;
    }

    async executar(controle, agir) {
        if (controle.disabled) return false;
        controle.disabled = true;
        controle.setAttribute('aria-busy', 'true');
        this.informar('');
        const avisoDialogo = this.dialogo.contains(controle) && this.dialogo.querySelector('.rpg9-aviso');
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

    abrirDialogo(titulo, conteudo, { voltar, carta } = {}) {
        const nome = no('h2', titulo);
        nome.id = 'rpg9-dialogo-titulo';
        const fechar = botao('Fechar', () => {
            if (!this.dialogo.querySelector('[aria-busy="true"]')) this.dialogo.close();
        });
        const cabecalho = grupo('rpg9-linha rpg9-dialogo-cabecalho', nome, fechar);
        const aviso = no('p', null, 'rpg9-aviso');
        aviso.setAttribute('role', 'status');
        this.dialogo.replaceChildren(cabecalho, aviso, conteudo);
        if (voltar) this.dialogo.append(botao('Voltar à ficha', voltar));
        this.dialogo.classList.toggle('rpg9-dialogo-carta', Boolean(carta));
        this.dialogo.scrollTop = 0;
        if (!this.dialogo.open) this.dialogo.showModal();
    }

    abrirFormulario(titulo, campos, rotulo, salvar) {
        const formulario = no('form', null, 'rpg9-formulario');
        const enviar = no('button', rotulo);
        enviar.type = 'submit';
        formulario.append(...campos, enviar);
        formulario.addEventListener('submit', async evento => {
            evento.preventDefault();
            if (await this.executar(enviar, salvar)) this.dialogo.close();
        });
        this.abrirDialogo(titulo, formulario);
    }
}

function mostrarSessoes(mesa) {
    const { campanha, mestre, sessoes = [] } = mesa.estado;
    const ativa = mesa.estado.sessao_ativa_id ?? null;
    const painel = no('section', null, 'rpg9-pilha');
    const cabecalho = grupo('rpg9-linha', no('h3', campanha ? 'Campanha · ' + campanha : 'Campanha'));
    if (mestre) cabecalho.append(botao('Nova sessão', () => {
        const titulo = entrada('text', '', { required: true, maxLength: 120 });
        mesa.abrirFormulario('Nova sessão', [
            campo('Nome da sessão', titulo, 'A nova sessão começa com chat próprio e fica ativa para a mesa.')
        ], 'Criar e ativar', () => mesa.operar('criar_sessao', { titulo: titulo.value }));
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
        painel.append(item);
    }

    if (mestre) mesa.sistema.tarefas(mesa, painel);
    return painel;
}

function mostrarTurnos(mesa) {
    const { turno, vez, mestre, jogadores, efeitos } = mesa.estado;
    const painel = no('section', null, 'rpg9-pilha');
    if (mestre) {
        const jogador = seletor([['', 'Vez livre'], ...jogadores.map(p => [p.id, p.nome])], vez ?? '');
        const definir = botao('Liberar vez', b => mesa.executar(b, () => mesa.operar('vez', { vez: jogador.value || null })));
        const avancar = botao('Avançar turno', b => mesa.executar(b,
            () => mesa.operar('avancar', { turno, vez: jogador.value || null })), 'rpg9-primario');
        painel.append(grupo('rpg9-turnos-controles', campo('Quem pode agir', jogador), grupo('rpg9-acoes', definir, avancar)));
        if (mesa.estado.modo === 'rpg9' && mesa.estado.cena_acoes != null) {
            const cena = mesa.estado.cena_acoes;
            const trocas = mesa.estado.trocas_por_turno;
            const modo = botao(trocas ? 'Liberar preparo fora de turno' : 'Ativar trocas por turno', b => mesa.executar(b,
                () => mesa.operar('modo_preparo', { turno, usar_turnos: !trocas })));
            const iniciar = botao('Iniciar nova cena', () => mesa.abrirFormulario('Iniciar nova cena', [
                no('p', 'As ações de uso único por cena voltam a ficar disponíveis. O turno e os PA continuam como estão.')
            ], 'Confirmar nova cena', () => mesa.operar('nova_cena_acoes', { cena_acoes: cena })));
            painel.append(grupo('rpg9-linha', no('small', 'Cena ' + cena), iniciar));
            painel.append(grupo('rpg9-linha', no('small', trocas ? 'Cartas: uma troca por turno' : 'Cartas: preparo imediato'), modo));
        }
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
