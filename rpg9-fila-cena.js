import { botao, grupo, no, seletor } from './rpg9-ui.js?v=8';
import { acervo } from './rpg9-disponibilidade.js?v=18';
import { mostrarDefesas } from './rpg9-defesas.js?v=23';
import { testesNoChat } from './rpg9-testes-direcionados.js?v=22';
import { podeImprovisar, proporImproviso } from './rpg9-improvisacao.js?v=1';

// Uma entrada por resposta, não por carta. A defesa e os testes da mesma
// jogada têm identificadores próprios e não se encerram em conjunto.
function pendencias(e) {
    const defesas = (e.defesas_pendentes ?? []).map(p => ({
        p, origem: 'defesa', tipo: 'Defesa', nome: p.carta, alvo: p.alvo,
        executor: p.atacante_id, afetado: p.alvo_id, render: mostrarDefesas
    }));
    const testes = (e.testes_pendentes ?? []).map(p => ({
        p, origem: 'resistencia', nome: p.titulo, alvo: p.personagem,
        tipo: !p.resistencia ? 'Teste' : p.secundaria ? 'Resistência secundária' : 'Resistência',
        executor: p.origem_id, afetado: p.ficha_id, render: testesNoChat
    }));
    const ids = new Set(defesas.map(i => i.p.id));
    const acoes = (e.acoes_recentes ?? []).filter(a => a.situacao === 'pendente' && !ids.has(a.id)).map(p => ({
        p, origem: 'acao', tipo: 'Ação', nome: p.nome, alvo: p.dados?.alvo_direcionado ?? p.personagem,
        executor: p.ficha_id, afetado: p.alvejado_id,
        render(m, corpo) {
            const painel = m.sistema.painelResolucao(m, [p]);
            painel.open = true;
            corpo.replaceChildren(painel);
        }
    }));
    return [...testes, ...defesas, ...acoes].map(item => ({
        ...item, chave: item.origem + ':' + item.p.id,
        rotulo: [item.tipo, item.alvo, item.nome, '#' + item.p.id.slice(0, 6)].filter(Boolean).join(' · ')
    }));
}

export class FilaCena {
    constructor(mesa, ui) {
        this.mesa = mesa;
        this.ui = ui;
        this.escolher = seletor([]);
        this.escolher.setAttribute('aria-label', 'Resposta em consulta');
        this.escolher.onchange = () => this.selecionar(this.escolher.value);
        const mover = delta => {
            const n = this.itens.length;
            this.selecionar(this.itens[(this.escolher.selectedIndex + n + delta) % n].chave);
        };
        this.anterior = botao('‹', () => mover(-1));
        this.proxima = botao('›', () => mover(1));
        this.anterior.setAttribute('aria-label', 'Pendência anterior');
        this.proxima.setAttribute('aria-label', 'Próxima pendência');
        this.contador = no('strong');
        this.aviso = no('small');
        this.aviso.setAttribute('role', 'status');
        this.nav = grupo('fila-navegacao', this.contador, this.anterior, this.escolher, this.proxima);
        this.corpo = no('section');
        this.investigacoes = no('section');
        this.itens = [];
    }

    selecionar(chave) {
        this.chave = chave;
        this.escolher.value = chave;
        this.mesa.testesChat.scrollTop = 0;
        this.renderizar();
    }

    respostas(destino, consulta) {
        const { estado: e, sala, cenaId, cena } = this.mesa;
        const contexto = JSON.stringify([sala, cenaId, e.sessao_ativa_id, e.eu, e.mestre, consulta]);
        if (this.contexto !== contexto) {
            this.contexto = contexto;
            this.chave = this.assinatura = null;
            this.itens = [];
            this.aviso.textContent = '';
            this.ultimoAlvo = new Map();
        }
        if (!destino.contains(this.nav)) {
            destino.classList.add('fila-mapa');
            destino.replaceChildren(this.nav, this.aviso, this.corpo, this.investigacoes);
        }
        const itens = consulta ? [] : pendencias(e);
        const anterior = this.itens.find(i => i.chave === this.chave);
        if (anterior && !itens.some(i => i.chave === anterior.chave)) {
            this.aviso.textContent = anterior.tipo + ' #' + anterior.p.id.slice(0, 6) + ' saiu da fila. Confira o resultado no chat.';
        }
        for (const i of this.itens) if (!itens.some(n => n.chave === i.chave)) {
            this.ultimoAlvo.set(i.chave, i.afetado);
            if (this.ultimoAlvo.size > 12) this.ultimoAlvo.delete(this.ultimoAlvo.keys().next().value);
        }
        this.itens = itens;
        const opcoes = JSON.stringify(itens.map(i => [i.chave, i.rotulo]));
        if (opcoes !== this.opcoes) {
            this.opcoes = opcoes;
            this.escolher.replaceChildren(...itens.map(i => new Option(i.rotulo, i.chave)));
        }
        this.nav.hidden = this.corpo.hidden = !itens.length;
        this.anterior.hidden = this.proxima.hidden = itens.length < 2;
        if (!itens.some(i => i.chave === this.chave)) {
            this.chave = itens[0]?.chave;
            destino.scrollTop = 0;
        }
        this.escolher.value = this.chave ?? '';
        this.renderizar();
        if (cena.segredos) cena.segredos.noChat(this.investigacoes, consulta);
        else this.investigacoes.hidden = true;
        destino.hidden = !itens.length && this.investigacoes.hidden;
    }

    renderizar() {
        const m = this.mesa, e = m.estado;
        const item = this.atual = this.itens.find(i => i.chave === this.chave);
        this.destacar();
        if (!item) {
            this.assinatura = null;
            this.corpo.replaceChildren();
            return;
        }
        this.contador.textContent = (this.escolher.selectedIndex + 1) + '/' + this.itens.length;
        const f = e.fichas.find(f => f.id === item.afetado);
        const assinatura = JSON.stringify([item.p, item.origem, f, e.turno, e.turnos_ativos, e.dados_bloqueados,
            m.trocaPendente, m.hibrido49, f && acervo(e, f), e.automacao?.acoes, e.testes_pendentes?.some(t => t.pode_rolar)]);
        if (this.assinatura === assinatura) return;
        this.assinatura = assinatura;
        item.render(m, this.corpo, false, [item.p]);
        if (!item.p.avulsa && (item.p.resistencia || item.origem === 'defesa') && podeImprovisar(m, f) && item.p.na_cena) {
            this.corpo.append(botao('Improvisar reação', () => proporImproviso(m, f.id, null,
                { id: item.p.id, origem: item.origem })));
        }
    }

    destacar() {
        const mostrar = this.ui.ativa && this.ui.aberto === 'fila';
        for (const [id, el] of this.mesa.cena.botoes) {
            const ligado = mostrar && (id === this.atual?.executor || id === this.atual?.afetado);
            if (el.classList.contains('mira-pendente') !== ligado) {
                el.classList.toggle('mira-pendente', ligado);
                const pino = this.mesa.cena.estado?.pinos.find(p => p.id === id);
                if (pino) this.mesa.cena.rotularPino(el, pino);
            }
            el.classList.toggle('mira-afetado', ligado && id === this.atual.afetado);
        }
    }

    chaveOperacao(acao, d) {
        if (!d) return;
        if (acao === 'usar_cartas') return 'uso:' + d.ficha_id;
        if (['escapar_condicao','ajudar_condicao'].includes(acao)) return 'condicao:' + d.efeito_id + ':' + (d.alvo_id ?? d.ficha_id);
        if (['rolar_avulsa','validar_avulsa','refazer_avulsa'].includes(acao)) return d.origem + ':' + d.id;
        if (['responder_ataque','defesa_npc','resolver_acao'].includes(acao)) return 'defesa:' + d.id;
        if (['rolar_teste_direcionado','cancelar_teste_direcionado'].includes(acao)) return 'resistencia:' + d.id;
    }

    concluida(acao, d) {
        if (acao === 'ajudar_condicao' && this.ui.acoesMapa.preparo?.alvo === d.alvo_id) this.ui.acoesMapa.cancelar();
        if (!d.id || ['refazer_avulsa','rolar_avulsa','resolver_acao'].includes(acao)) return;
        const chave = this.chaveOperacao(acao, d);
        if (this.itens.some(i => i.chave === chave)) return;
        const nome = chave.startsWith('defesa:') ? 'Defesa' : 'Teste';
        const pino = this.mesa.cena.botoes.get(this.ultimoAlvo?.get(chave));
        if (pino && !this.mesa.feedback?.selos.has(pino)) this.mesa.feedback?.mostrar(pino, [nome], 'turno');
        this.aviso.textContent = nome + ' #' + d.id.slice(0, 6) +
            (acao === 'cancelar_teste_direcionado' ? ' cancelado.' : ' · Resolução confirmada.');
    }
}
