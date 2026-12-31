import { botao, campo, entrada, grupo, marcar, no, seletor } from './rpg9-ui.js?v=8';

const temas = [['escuro', 'Escuro'], ['claro', 'Claro'], ['medieval', 'Medieval']];
const tamanhos = [['pequeno', 'Pequeno'], ['padrao', 'Padrão'], ['grande', 'Grande']];
const fontesChat = [['13', 'Compacta'], ['16', 'Padrão'], ['19', 'Grande'], ['22', 'Maior']];
const animacoes = [['completo', 'Completo'], ['reduzido', 'Reduzido'], ['desligado', 'Desligado']];

const rotulos = [['auto','Automático'], ['curto','Apelidos curtos'], ['sigla','Só siglas'], ['nome','Nomes completos']];
const padroes = {
    rotulos: 'auto', barras:true, semChat:false, semMao:false,
    tema: 'escuro', fonte: 'padrao', fonteChat: '16', cartas: 'padrao',
    compacto: false, telaCheia: false, participantesRecolhidos: false, larguraParticipantes: 220,
    chatRecolhido: false, alturaChat: 0, indicadores: true,
    som: true, volume: 50, feedback: 'completo'
};

function ler(chave) {
    try { return localStorage.getItem(chave); } catch { return null; }
}

function validar(dados) {
    const opcoes = { rotulos, tema: temas, fonte: tamanhos, fonteChat: fontesChat, cartas: tamanhos, feedback: animacoes };
    const limites = { larguraParticipantes: [180, 320], alturaChat: [0, 520], volume: [0, 100] };
    const preferencias = { ...padroes };
    for (const [chave, padrao] of Object.entries(padroes)) {
        const valor = dados?.[chave];
        if (opcoes[chave]?.some(([opcao]) => opcao === valor) ||
            (typeof padrao === 'boolean' && typeof valor === 'boolean')) {
            preferencias[chave] = valor;
        } else if (limites[chave] && Number.isInteger(valor)) {
            const [minimo, maximo] = limites[chave];
            if (valor >= minimo && valor <= maximo && (chave !== 'alturaChat' || valor === 0 || valor >= 180)) {
                preferencias[chave] = valor;
            }
        }
    }
    return preferencias;
}

function decodificar(texto) {
    try { return JSON.parse(texto); } catch { return null; }
}

export class PreferenciasRpg9 extends EventTarget {
    constructor(usuario) {
        super();
        this.chave = 'rpg9-preferencias:' + usuario;
        const existente = decodificar(ler(this.chave));
        this.valores = validar(existente ?? {
            fonteChat: ler('rpg-online-fonte-chat'),
            feedback: ler('rpg9-feedback:' + usuario),
            participantesRecolhidos: ler('rpg9-painel-participantes:' + usuario) === 'recolhido',
            indicadores: ler('rpg9-indicadores:' + usuario) !== 'ocultos'
        });
        if (!existente) this.gravar();
        window.addEventListener('storage', evento => {
            if (evento.key !== this.chave) return;
            this.valores = validar(decodificar(evento.newValue));
            this.dispatchEvent(new Event('change'));
        });
    }

    gravar() {
        try { localStorage.setItem(this.chave, JSON.stringify(this.valores)); } catch {}
    }

    definir(chave, valor) {
        this.atualizar({ ...this.valores, [chave]: valor });
    }

    atualizar(dados) {
        this.valores = validar(dados);
        this.gravar();
        this.dispatchEvent(new Event('change'));
    }

    montar(mesa) {
        const participantes = document.getElementById('alternarParticipantes');
        const layout = participantes.closest('.layout-mesa');
        const conversa = document.getElementById('conversaMesa');
        const chat = document.getElementById('alternarHistoricoChat');
        const movimento = matchMedia('(prefers-reduced-motion: reduce)');
        const raiz = document.documentElement;
        const corpo = document.body;

        const painel = no('dialog', null, 'rpg9-dialogo rpg9-preferencias');
        const titulo = no('h2', 'Preferências da interface');
        titulo.id = 'rpg9-preferencias-titulo';
        painel.setAttribute('aria-labelledby', titulo.id);
        const avisoMovimento = no('small', 'O sistema está usando movimento reduzido.');
        const botaoAbrir = botao('Preferências', () => painel.showModal());
        botaoAbrir.setAttribute('aria-haspopup', 'dialog');
        const botaoTela = botao('Tela cheia da mesa', () => alternarTela());
        const controles = [];

        const acompanhar = (chave, escrever) => controles.push(() => escrever(this.valores[chave]));
        const selecionar = (chave, rotulo, opcoes) => {
            const controle = seletor(opcoes);
            controle.addEventListener('change', () => {
                this.definir(chave, typeof padroes[chave] === 'number' ? Number(controle.value) : controle.value);
            });
            acompanhar(chave, valor => { controle.value = String(valor); });
            return campo(rotulo, controle);
        };
        const marcarOpcao = (chave, rotulo) => {
            const grupo = marcar(rotulo, 'sim', false);
            const controle = grupo.querySelector('input');
            controle.addEventListener('change', () => this.definir(chave, controle.checked));
            acompanhar(chave, valor => { controle.checked = valor; });
            return grupo;
        };
        const volume = entrada('range', '', { min: '0', max: '100', step: '5' });
        const volumeTexto = no('output');
        volume.addEventListener('input', () => this.definir('volume', volume.valueAsNumber));
        acompanhar('volume', valor => {
            volume.value = String(valor);
            volumeTexto.value = valor + '%';
            volume.setAttribute('aria-valuetext', volumeTexto.value);
        });
        acompanhar('som', ativo => { volume.disabled = !ativo; });

        function secao(nome, ...campos) {
            const bloco = no('fieldset', null, 'rpg9-bloco');
            bloco.append(no('legend', nome), ...campos);
            return bloco;
        }

        painel.append(
            grupo('rpg9-linha rpg9-dialogo-cabecalho', titulo, botao('Fechar preferências', () => painel.close())),
            grupo('rpg9-preferencias-grade',
                secao('Aparência',
                    selecionar('tema', 'Tema', temas),
                    selecionar('fonte', 'Fonte da interface', tamanhos),
                    selecionar('fonteChat', 'Fonte do chat', fontesChat),
                    selecionar('cartas', 'Tamanho das cartas', tamanhos),
                    marcarOpcao('compacto', 'Modo compacto'),
                    selecionar('rotulos', 'Nomes no mapa', rotulos),
                    marcarOpcao('indicadores', 'Mostrar indicadores no mapa'),
                    marcarOpcao('barras', 'Barras de reservas nos indicadores')),
                secao('Painéis',
                    marcarOpcao('semMao', 'Recolher mão na Cena'),
                    marcarOpcao('semChat', 'Recolher chat lateral na Cena'),
                    marcarOpcao('participantesRecolhidos', 'Recolher participantes'),
                    selecionar('larguraParticipantes', 'Largura dos participantes (desktop)',
                        [['180', 'Estreita'], ['220', 'Padrão'], ['270', 'Larga'], ['320', 'Maior']]),
                    marcarOpcao('chatRecolhido', 'Recolher histórico do chat'),
                    selecionar('alturaChat', 'Altura do histórico do chat',
                        [['0', 'Automática'], ['180', 'Baixa'], ['350', 'Média'], ['520', 'Alta']])),
                secao('Áudio e movimento',
                    marcarOpcao('som', 'Sons do ambiente'),
                    campo('Volume do ambiente', volume), volumeTexto,
                    selecionar('feedback', 'Feedback visual', animacoes), avisoMovimento)),
            grupo('rpg9-acoes', botaoTela, botao('Restaurar padrões', () => this.atualizar(padroes))));

        function recolher(botao, alvo, recolhido, nome, manterResumo = false) {
            const acao = (recolhido ? 'Expandir ' : 'Recolher ') + nome;
            alvo.hidden = recolhido;
            botao.setAttribute('aria-expanded', String(!recolhido));
            botao.setAttribute('aria-label', acao);
            botao.title = acao;
            if (!manterResumo) botao.textContent = acao;
        }

        let telaNativa = false;
        let pediuTelaNativa = false;
        const aplicar = () => {
            const p = this.valores;
            for (const controle of controles) controle();
            avisoMovimento.hidden = !movimento.matches;
            corpo.dataset.temaRpg9 = p.tema;
            raiz.dataset.fonteRpg9 = p.fonte;
            corpo.dataset.cartasRpg9 = p.cartas;
            corpo.dataset.rotulos = p.rotulos;
            corpo.classList.toggle('sem-barras', !p.barras);
            corpo.classList.toggle('rpg9-compacta', p.compacto);
            corpo.classList.toggle('rpg9-tela-cheia', p.telaCheia);
            if (!p.telaCheia && document.fullscreenElement === raiz) document.exitFullscreen().catch(() => {});
            botaoTela.setAttribute('aria-pressed', String(p.telaCheia));
            botaoTela.textContent = p.telaCheia ? 'Sair da tela cheia da mesa' : 'Tela cheia da mesa';
            conversa.style.setProperty('--fonte-chat', p.fonteChat + 'px');
            conversa.style.setProperty('--altura-chat-rpg9', p.alturaChat ? p.alturaChat + 'px' : '');
            layout.style.setProperty('--largura-participantes', p.larguraParticipantes + 'px');
            layout.classList.toggle('participantes-recolhidos', p.participantesRecolhidos);
            recolher(participantes, document.getElementById('painelParticipantes'), p.participantesRecolhidos, 'participantes', true);
            recolher(chat, document.getElementById('historicoChat'), p.chatRecolhido, 'histórico do chat');
            mesa.feedback?.configurar(movimento.matches && p.feedback === 'completo' ? 'reduzido' : p.feedback);
        };
        const alternarTela = async () => {
            const ativar = !this.valores.telaCheia;
            this.definir('telaCheia', ativar);
            if (!ativar || !raiz.requestFullscreen || document.fullscreenElement) return;
            pediuTelaNativa = true;
            try {
                await raiz.requestFullscreen();
            } catch {
                // O layout ampliado também funciona em navegadores sem tela cheia nativa.
            } finally {
                pediuTelaNativa = false;
                if (!this.valores.telaCheia && document.fullscreenElement === raiz) {
                    document.exitFullscreen().catch(() => {});
                }
            }
        };
        document.addEventListener('fullscreenchange', () => {
            if (document.fullscreenElement === raiz) telaNativa = true;
            if (!document.fullscreenElement && telaNativa) {
                telaNativa = false;
                if (this.valores.telaCheia) this.definir('telaCheia', false);
            }
        });
        document.addEventListener('keydown', evento => {
            if (evento.key !== 'Escape' || evento.defaultPrevented || painel.open || mesa.dialogo.open ||
                evento.target.closest?.('.rpg9-consulta-carta') ||
                document.fullscreenElement || pediuTelaNativa || telaNativa) return;
            if (this.valores.telaCheia) this.definir('telaCheia', false);
        });
        participantes.addEventListener('click', () => this.definir('participantesRecolhidos', !this.valores.participantesRecolhidos));
        chat.addEventListener('click', () => this.definir('chatRecolhido', !this.valores.chatRecolhido));
        this.addEventListener('change', aplicar);
        movimento.addEventListener('change', aplicar);
        participantes.hidden = chat.hidden = false;
        aplicar();
        mesa.raiz.append(painel);
        return botaoAbrir;
    }
}
