import { botao, grupo, no } from './rpg9-ui.js?v=8';

// Um diálogo modal torna o restante do documento inerte. Trazer a fila
// autorizada para o primeiro plano mantém a consulta e seus campos montados.
export class RespostaCena {
    constructor(mesa) {
        this.m = mesa;
        this.texto = '';
        this.painel = no('dialog', null, 'rpg9-dialogo resposta-cena');
        this.painel.setAttribute('aria-label', 'Responder na Cena');
        this.confirmacao = no('dialog', null, 'rpg9-dialogo resposta-confirmacao');
        this.confirmacao.setAttribute('aria-labelledby', 'resposta-titulo');
        this.confirmacao.addEventListener('cancel', e => {
            if (this.confirmacao.querySelector('[aria-busy=true]')) e.preventDefault();
        });
        this.painel.append(grupo('rpg9-linha', no('h2', 'Pendências'),
            botao('Voltar à consulta', () => this.fechar())));
        this.painel.addEventListener('cancel', e => { e.preventDefault(); this.fechar(); });
        mesa.raiz.append(this.painel, this.confirmacao);
        // A consulta de carta é um aside, independente do diálogo da mesa.
        new MutationObserver(() => this.avisar()).observe(mesa.raiz, { childList:true });
    }

    avisar() {
        const m = this.m;
        for (const topo of [m.dialogo.querySelector('.rpg9-dialogo-cabecalho'),
            m.consultaCartaJogo?.painel.firstElementChild, m.raiz.querySelector('.rpg9-preferencias .rpg9-dialogo-cabecalho')]) {
            if (!topo) continue;
            let b = topo.querySelector('.resposta-aviso');
            if (!b) {
                b = botao('', () => this.abrir(), 'resposta-aviso');
                b.setAttribute('aria-live','polite');
                topo.append(b);
            }
            b.hidden = !this.texto;
            if (b.textContent !== this.texto) b.textContent = this.texto;
        }
    }

    atualizar(fila) {
        const itens = fila.itens;
        // Dar prioridade à nova solicitação só ao abrir. Uma fila já em
        // leitura não muda de opção quando outra jogada chega.
        if (this.chaves && !this.painel.open) {
            const nova = itens.find(i => !this.chaves.has(i.chave));
            if (nova) this.nova = nova.chave;
        }
        this.chaves = new Set(itens.map(i => i.chave));
        const tipos = [...new Set(itens.map(i => i.tipo))];
        this.texto = itens.length ? tipos.join(' / ') + ' · ' + itens.length : '';
        this.avisar();
        if (this.painel.open && (!itens.length || this.contexto !== fila.contexto)) this.fechar();
    }

    abrir() {
        const { testesChat, interfaceCena } = this.m;
        const fila = interfaceCena.acoesMapa.fila;
        if (!interfaceCena.ativa || !fila.itens.length || this.painel.open || testesChat.hidden) return;
        this.contexto = fila.contexto;
        this.origem = document.activeElement;
        this.posicao = testesChat.scrollTop;
        this.rota = this.m.atividades?.rota;
        this.rolagem = this.m.dialogo.scrollTop;
        this.lugar = document.createComment('fila da cena');
        testesChat.before(this.lugar);
        this.painel.append(testesChat);
        if (this.chaves.has(this.nova)) fila.selecionar(this.nova);
        this.nova = null;
        this.painel.showModal();
        testesChat.scrollTop = 0;
    }

    fechar() {
        if (!this.painel.open) return;
        const m = this.m;
        this.confirmacao.close();
        this.confirmacao.replaceChildren();
        this.lugar.replaceWith(m.testesChat);
        this.painel.close();
        this.painel.scrollTop = 0;
        m.testesChat.scrollTop = this.posicao;
        const destino = this.origem?.isConnected && !this.origem.hidden ? this.origem :
            m.raiz.querySelector('dialog[open] .rpg9-dialogo-cabecalho button:not([hidden])') ??
            m.consultaCartaJogo?.painel ?? m.interfaceCena.botoes.acoes;
        destino.focus({ preventScroll:true });
        if (m.dialogo.open && this.rota && this.rota === m.atividades?.rota) {
            m.dialogo.scrollTop = this.rolagem;
        }
        this.origem = this.rota = null;
    }
}
