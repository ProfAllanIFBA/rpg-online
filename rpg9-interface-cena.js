import { botao, grupo, no } from './rpg9-ui.js?v=8';
import { RespostaCena } from './rpg9-resposta-cena.js?v=1';
import { horarioNarrativo } from './rpg9-tempo.js?v=1';

// Apenas apresentação. Cada controle continua na instância que já conhece as
// permissões, a revisão e a cena. Nenhum painel faz uma leitura própria.
export class InterfaceCena {
    constructor(mesa, cabecalho, abas) {
        this.mesa = mesa;
        const { cena, raiz } = mesa;
        this.estreita = matchMedia('(max-width: 900px)');
        this.conversa = document.getElementById('conversaMesa');
        this.historico = document.getElementById('historicoChat');
        this.chat = document.getElementById('chat');
        this.origens = new Map();
        this.paineis = {};
        this.botoes = {};
        const criar = (id, nome, destino) => {
            const b = botao(nome, () => this.alternar(id));
            this.botoes[id] = b;
            b.setAttribute('aria-controls', destino);
            b.dataset.painel = id;
            return b;
        };
        this.nome = no('strong');
        this.tempo = no('span');
        const situacao = grupo('cena-situacao', this.nome);
        this.dado = no('span');
        this.status = document.getElementById('status');
        this.conexao = no('small', null, 'cena-conexao');
        this.conexao.setAttribute('role', 'status');
        const informar = () => {
            const texto = this.status.textContent;
            this.conexao.textContent = texto.startsWith('Erro') || texto.startsWith('Conexão:') ? texto : '';
        };
        new MutationObserver(informar).observe(this.status, { childList: true });
        informar();
        this.alerta = criar('fila', '', 'testesChat');
        this.alerta.setAttribute('aria-live', 'polite');
        this.topo = grupo('cena-topo', criar('menu', 'Mesa', 'cena-menu'),
            grupo('cena-contexto', situacao, this.alerta),
            criar('mao', 'Mão', 'mao-cena'), criar('acoes', 'Ações', 'cena-acoes'), criar('grupo', 'Grupo', 'cena-grupo'),
            criar('direcao', 'Direção', 'cena-direcao'), this.dado,
            criar('chat', 'Chat', 'conversaMesa'));
        this.horizontal = matchMedia('(max-height:530px) and (orientation:landscape)');
        this.horizontal.addEventListener('change', () => { this.maoHorizontal = false; this.disporMao(); });
        this.semChat = mesa.preferencias.valores.semChat;
        mesa.preferencias.addEventListener('change', () => {
            this.semChat = mesa.preferencias.valores.semChat;
            if (this.ativa) this.dispor();
        });
        this.topo.hidden = true;
        this.situacao = situacao;
        this.turno = grupo('cena-turno', this.tempo);
        situacao.append(this.turno);
        this.botoes.grupo.title = 'Participantes da mesa';
        this.botoes.menu.title = 'Campanha, cenas, controles e preferências';
        this.botoes.direcao.title = 'Direção do mestre';
        this.ficha = botao('Retomar ficha', () => {
            this.retomarFicha();
            this.fechar();
            mesa.fichaJogo.querySelector('h2')?.focus({ preventScroll: true });
        });
        this.ficha.hidden = true;
        this.ficha.classList.add('cena-retomar');
        this.ficha.setAttribute('aria-controls', 'rpg9-ficha-visual');
        mesa.fichaJogo.id = 'rpg9-ficha-visual';
        raiz.append(this.ficha);
        this.menu = this.painel('menu', 'Mesa e campanha');
        this.grupo = this.painel('grupo', 'Participantes');
        this.acoes = this.painel('acoes', 'Ações da cena');
        raiz.prepend(this.topo, this.conexao, this.menu, this.grupo);
        this.comuns = [
            [this.turno, mesa.tituloTurno],
            [this.menu, mesa.menuCenas, abas, cabecalho, document.getElementById('painelControle'),
                this.status, document.querySelector('.mesa-voltar')],
            [this.grupo, document.querySelector('.lateral-participantes')]
        ];
        // Os componentes de direção podem tomar emprestadas seções de Ações.
        // Mantemos os nós originais e suas posições de retorno.
        const fixos = [cena.palco, cena.ambientacao.painel, cena.direcao?.painel, cena.aviso.parentNode];
        const extras = Array.from(cena.painel.children).filter(el => !fixos.includes(el));
        const linha = extras.shift();
        linha.querySelector('h2')?.remove();
        this.acoes.append(cena.cartasEmJogo.condicoesDoJogador, cena.dialogos.painel, linha);
        this.acoes.append(...extras.filter(el => !this.acoes.contains(el)));
        this.resposta = new RespostaCena(mesa);
        this.acoesMapa = new mesa.sistema.AcoesMapa(mesa, this);
        cena.painel.append(this.acoes);
        this.marca = no('span', '', 'cena-marca');
        cena.palco.querySelector('.rpg9-cena-navegacao').prepend(this.marca);
        this.outras = grupo('cena-outras');
        this.outras.hidden = true;
        mesa.testesChat.before(this.outras);
        this.estreita.addEventListener('change', () => {
            if (this.ativa) { this.dispor(); this.atualizar(); }
        });
        this.conversa.addEventListener('click', evento => {
            if (evento.target.id === 'alternarHistoricoChat' && !this.historico.hidden) this.abrirChat();
        });
        raiz.addEventListener('click', evento => {
            const link = evento.target.closest('a[href="#tituloChat"],a[href="#rpg9-mapa-cena"]');
            if (!this.ativa || !link) return;
            evento.preventDefault();
            if (link.closest('.rpg9-consulta-carta')) mesa.sistema.fecharCartaDeJogo(mesa);
            if (link.hash === '#tituloChat') this.abrirChat();
            else {
                this.minimizarFicha();
                this.fechar();
            }
        });
        document.addEventListener('keydown', evento => {
            if (evento.target.closest?.('input,textarea,select,[contenteditable=true]')) return;
            if (!this.ativa || evento.key !== 'Escape' || evento.defaultPrevented ||
                document.querySelector('dialog[open],.rpg9-consulta-carta')) return;
            if (this.aberto) this.fechar(true);
            else if (this.acoesMapa.preparo) this.acoesMapa.cancelar(true);
            else if (this.ampliada) this.ampliar(false);
            else return;
            evento.preventDefault();
        });
        document.addEventListener('fullscreenchange', () => {
            if (this.nativa && document.fullscreenElement !== document.body) this.ampliar(false);
        });
        // A ficha de jogo pode ser aberta por qualquer atalho, inclusive da direção.
        new MutationObserver(mudancas => {
            if (!this.ativa || (!mesa.fichaJogo.hidden && mudancas.every(m => m.oldValue === null))) return;
            this.retomarFicha();
            if (!mesa.fichaJogo.hidden) this.fechar();
        }).observe(mesa.fichaJogo, { attributeOldValue: true, attributeFilter: ['hidden'] });
        // Uma troca de executor pela barra não é uma nova seleção no tabuleiro.
        new MutationObserver(() => {
            this.marcar();
            if (this.ativa) this.acoesMapa.atualizar();
        }).observe(cena.painel, {
            subtree: true, attributes: true, attributeFilter: ['data-ficha']
        });
    }

    integrarDado() {
        // O comando vem de dadosAvulsos, inclusive quando bloqueado.
        const rolar = document.querySelector('#dadosCena button');
        if (!rolar) { this.dado.hidden = true; return; }
        rolar.classList.add('cena-dado');
        rolar.setAttribute('aria-label', rolar.textContent);
        rolar.title = rolar.textContent;
        rolar.textContent = 'd' + (this.mesa.estado.faces_dado ?? 20);
        this.dado.replaceWith(rolar);
        this.dado = rolar;
    }

    painel(id, titulo) {
        const el = no('section', null, 'cena-painel rpg9-pilha');
        el.id = 'cena-' + id;
        el.hidden = true;
        el.setAttribute('aria-label', titulo);
        const fechar = botao('Fechar', () => this.fechar(true));
        fechar.setAttribute('aria-label', 'Fechar ' + titulo.toLowerCase());
        el.append(grupo('rpg9-linha', no('h2', titulo), fechar));
        this.paineis[id] = el;
        return el;
    }

    minimizarFicha() {
        if (this.mesa.fichaJogo.hidden) return;
        // A escolha de alvo continua associada ao formulário recolhido.
        this.mesa.fichaJogo.classList.add('cena-minimizada');
        this.ficha.hidden = false;
        this.mesa.cena.atualizarAlvosPreparados();
    }

    retomarFicha() {
        this.mesa.fichaJogo.classList.remove('cena-minimizada');
        this.ficha.hidden = true;
        this.mesa.cena.atualizarAlvosPreparados();
    }

    exibir(ativa) {
        if (this.ativa === ativa) return;
        this.ativa = ativa;
        if (!ativa) {
            this.resposta.fechar();
            this.resposta.texto = '';
            this.resposta.avisar();
        }
        this.topo.hidden = !ativa;
        document.body.classList.toggle('cena-jogo', ativa);
        if (ativa) {
            for (const [destino, ...itens] of this.comuns) for (const el of itens) {
                const origem = document.createComment('controles fora da cena');
                el.before(origem);
                this.origens.set(el, origem);
                destino.append(el);
            }
            this.turno.prepend(this.mesa.tituloTurno);
            this.dispor();
        } else {
            this.fechar();
            this.retomarFicha();
            if (this.ampliada) this.ampliar(false);
            for (const [el, origem] of this.origens) origem.replaceWith(el);
            this.origens.clear();
            this.outras.hidden = true;
            this.conversa.hidden = false;
            this.conversa.classList.remove('cena-fila');
        }
    }

    fechar(foco = false) {
        const anterior = this.aberto;
        this.aberto = null;
        this.dispor();
        if (foco) this.botoes[anterior]?.focus({ preventScroll: true });
    }

    disporMao() {
        const barra = this.mesa.barraCombate;
        const b = this.botoes.mao;
        b.hidden = !barra || barra.hidden;
        if (!barra) return;
        barra.id = 'mao-cena';
        const mostrar = this.ampliada ? barra.classList.contains('mao-ampliada') :
            this.horizontal.matches ? this.maoHorizontal : !this.mesa.preferencias.valores.semMao;
        barra.classList.toggle('mao-recolhida', !mostrar);
        b.setAttribute('aria-expanded', String(Boolean(mostrar)));
        b.title = mostrar ? 'Recolher mão' : 'Mostrar mão';
    }

    mostrarMao(ativa = true) {
        if (this.ampliada) this.mesa.barraCombate.classList.toggle('mao-ampliada', ativa);
        else if (this.horizontal.matches) this.maoHorizontal = ativa;
        else if (this.mesa.preferencias.valores.semMao === ativa) this.mesa.preferencias.definir('semMao', !ativa);
        this.disporMao();
    }

    alternar(id) {
        if (id === 'mao') {
            if (this.sobreposto && this.aberto) this.fechar();
            return this.mostrarMao(this.botoes.mao.getAttribute('aria-expanded') !== 'true');
        }
        if (id === 'chat') {
            if (this.conversa.hidden || this.historico.hidden || this.aberto === 'fila' || (!this.mesa.fichaJogo.hidden && this.ficha.hidden)) return this.abrirChat();
            if (!this.sobreposto) this.mesa.preferencias.definir('semChat', true);
            return this.fechar();
        }
        if (id === 'fila' && this.resposta.texto && (this.mesa.consultaCartaJogo || this.aberto === 'direcao' ||
            (!this.mesa.fichaJogo.hidden && this.ficha.hidden))) return this.resposta.abrir();
        if (id === this.aberto) return this.fechar(true);
        const { cena } = this.mesa;
        if (this.mesa.consultaCartaJogo) this.mesa.sistema.fecharCartaDeJogo(this.mesa);
        if (id === 'direcao' && !cena.direcao.aberto) cena.direcao.recolher.click();
        if (id === 'acoes' && cena.direcao?.movidos.size) {
            // Devolver NPCs, diálogos e resultados emprestados à direção.
            cena.direcao.liberar();
            cena.direcao.assinatura = null;
        }
        if (id === 'direcao' && !cena.direcao.ultimaSecao) cena.direcao.atualizar(true);

        this.aberto = id;
        this.dispor();
        if (id === 'fila') this.mesa.testesChat.scrollTop = 0;
        const painel = this.paineis[id] ?? (id === 'direcao' ? cena.direcao.painel : this.conversa);
        painel.tabIndex = -1;
        painel.focus({ preventScroll: true });
    }

    get sobreposto() { return this.estreita.matches || this.ampliada; }

    abrirChat() {
        if (this.mesa.consultaCartaJogo) this.mesa.sistema.fecharCartaDeJogo(this.mesa);
        if (this.historico.hidden) this.mesa.preferencias.definir('chatRecolhido', false);
        this.minimizarFicha();
        if (!this.sobreposto && this.semChat) this.mesa.preferencias.definir('semChat', false);
        this.aberto = this.sobreposto ? 'chat' : null;
        this.dispor();
        this.chat.tabIndex = 0;
        this.chat.focus({ preventScroll: true });
    }

    dispor() {
        const { cena } = this.mesa;
        const id = this.aberto;
        for (const [k, el] of Object.entries(this.paineis)) el.hidden = k !== id;
        if (cena.direcao) cena.direcao.painel.classList.toggle('cena-aberta', id === 'direcao');
        const ocultar = this.sobreposto ? !['chat', 'fila'].includes(id) : this.semChat && id !== 'fila';
        if (ocultar && !this.conversa.hidden) this.noFim = this.chat.scrollTop + this.chat.clientHeight >= this.chat.scrollHeight - 24;
        this.conversa.hidden = Boolean(ocultar);
        if (id === 'fila') this.conversa.scrollTop = 0;

        this.conversa.classList.toggle('cena-fila', id === 'fila');
        this.disporMao();
        this.acoesMapa.fila.destacar();
        if (!ocultar && this.noFim) {
            this.chat.scrollTop = this.chat.scrollHeight;
            this.noFim = false;
        }
        for (const [k, b] of Object.entries(this.botoes)) {
            if (k === 'mao') continue;
            b.setAttribute('aria-expanded', String(k === 'chat' ? !ocultar && id !== 'fila' : k === id));
        }
    }

    async ampliar(ativa) {
        this.ampliada = ativa;
        this.mesa.barraCombate?.classList.remove('mao-ampliada');
        this.nativa = false;
        document.body.classList.toggle('cena-ampliada', ativa);
        this.mesa.cena.telaCheia.textContent = ativa ? 'Sair da tela cheia' : 'Tela cheia';
        this.mesa.cena.telaCheia.setAttribute('aria-label', ativa ? 'Sair da tela cheia do mapa' : 'Tela cheia do mapa');
        this.fechar();
        // O palco sozinho exclui os avisos e diálogos da árvore de tela cheia.
        if (ativa && !document.fullscreenElement && document.body.requestFullscreen) {
            try {
                await document.body.requestFullscreen();
                this.nativa = document.fullscreenElement === document.body;
                if (!this.ampliada && this.nativa) this.ampliar(false);
            } catch { /* A composição ampliada também funciona sem API nativa. */ }
        } else if (!ativa && document.fullscreenElement === document.body) {
            await document.exitFullscreen().catch(() => {});
        }
    }

    marcar() {
        if (!this.ativa) return;
        const { cena, barraCombate } = this.mesa;
        const id = barraCombate?.dataset.ficha;
        const nomes = [];
        for (const [chave, el] of cena.botoes) {
            el.classList.toggle('cena-executor', chave === id);
            if (el.classList.contains('rpg9-pino-alvo-preparado')) nomes.push(cena.rotulosCurtos.get(chave));
        }
        const selecionado = cena.rotulosCurtos?.get(cena.selecionado);
        const ativo = cena.rotulosCurtos?.get(id);
        this.marca.textContent = [ativo && 'Ativo · ' + ativo, selecionado && cena.selecionado !== id && 'Consulta · ' + selecionado,
            nomes.length && 'Alvo · ' + nomes.join(', ')].filter(Boolean).join('   /   ');
        this.marca.title = this.marca.textContent;
        cena.direcao?.identificar();
    }

    atualizar() {
        if (!this.ativa) return;
        const { estado: e, cena, cenaId, testesChat } = this.mesa;
        if (this.contexto !== cenaId || this.mestre !== e.mestre) {
            this.contexto = cenaId;
            this.mestre = e.mestre;
            this.fechar();
        }
        if (cena.palco.hidden && this.ampliada) this.ampliar(false);
        if (cena.direcao && !cena.direcao.painel.id) {
            cena.direcao.painel.id = 'cena-direcao';
            cena.direcao.recolher.addEventListener('click', () => {
                if (!cena.direcao.aberto) this.fechar(true);
            });
        }
        this.botoes.direcao.hidden = !cena.direcao;
        this.nome.textContent = e.cenas?.find(c => c.id === cenaId)?.nome ?? 'Mesa principal';
        this.tempo.textContent = e.pode_agir_cena === false ? ' · Em consulta'
            : Number.isInteger(e.minuto_narrativo) ? ' · ' + horarioNarrativo(e.minuto_narrativo) : '';
        this.situacao.title = this.nome.textContent + ' · ' + this.turno.textContent;
        if (this.aberto === 'acoes' && cena.direcao?.movidos.size) {
            cena.direcao.liberar();
            cena.direcao.assinatura = null;
        }
        this.acoesMapa.atualizar();
        this.disporMao();
        this.resposta.atualizar(this.acoesMapa.fila);
        const avisos = [];
        const curtos = [];
        const outros = [];
        const registrar = (quantos, nome, destino) => {
            if (!quantos) return;
            avisos.push(nome + ' · ' + quantos);
            const abreviado = { Defesa: 'Def', Resistência: 'Res', Investigação: 'Invest', 'Teste aberto': 'Teste' };
            curtos.push((abreviado[nome] ?? nome) + ' ' + quantos);
            if (destino) outros.push(botao(avisos.at(-1), () => {
                if (typeof destino === 'string') {
                    if (this.aberto!=='direcao') this.alternar('direcao');
                    cena.direcao.selecionar(destino);
                } else {
                    this.alternar('acoes');
                    if (destino === cena.resultados && destino.firstElementChild) destino.firstElementChild.open = true;
                    destino.scrollIntoView({ block: 'nearest' });
                }
            }));
        };
        if (!testesChat.hidden) {
            const testes = e.testes_pendentes ?? [];
            registrar(e.defesas_pendentes?.length, 'Defesa');
            registrar(testes.filter(t => t.resistencia).length, 'Resistência');
            registrar(testes.filter(t => !t.resistencia).length, 'Teste');
            registrar(e.investigacao?.investigacoes?.filter(h => ['teste','proposta'].includes(h.estado)).length, 'Investigação');
        }
        const destino = el => e.mestre ? 'pendencias' : el;
        registrar(e.propostas_taticas?.length, 'Tática', destino(cena.pendenciasTaticas));
        registrar(e.duplas?.propostas?.length, 'Técnica', destino(cena.pendenciasDuplas));
        registrar(e.acoes_recentes?.filter(a => a.situacao === 'pendente' && !e.defesas_pendentes?.some(d => d.id === a.id)).length, 'Ação');
        if (e.mestre) {
            registrar(e.testes?.filter(t => t.situacao === 'aberto').length, 'Teste aberto', 'pendencias');
            registrar(e.direcao?.filter(x=>x.tipo==='improviso').length,'Improviso','pendencias');
            registrar(e.direcao?.filter(x=>x.tipo!=='improviso'&&(x.prazo==null || x.estado==='pronto')).length, 'Pendências', 'pendencias');
            registrar(e.automacao?.fila?.length, 'Automação', 'automacao');
        }
        registrar(cena.estado?.dialogos?.filter(d => ['aberto','proposta','teste'].includes(d.estado)).length,
            'Diálogo', e.mestre ? 'eventos' : cena.dialogos.painel);
        this.outras.replaceChildren(...outros);
        this.outras.hidden = !outros.length;
        this.alerta.hidden = !avisos.length;
        const texto = avisos.join(' / ');
        const rotulo = this.estreita.matches && avisos.length > 1 ? curtos.join(' · ') : texto;
        const resumo = this.estreita.matches && avisos.length > 3 ? 'Pendências · ' + avisos.length + ' tipos' : rotulo;
        if (this.alerta.textContent !== resumo) this.alerta.textContent = resumo;
        this.alerta.title = texto;
        this.alerta.setAttribute('aria-label', 'Pendências · ' + texto);
        if (!avisos.length && this.aberto === 'fila') this.fechar();
        this.marcar();
    }
}
