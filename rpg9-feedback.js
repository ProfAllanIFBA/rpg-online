import { campo, no, reservas, seletor } from './rpg9-ui.js?v=8';

const modos = [
    ['completo', 'Completo'],
    ['reduzido', 'Reduzido'],
    ['desligado', 'Desligado']
];

const duracao = 1050;

export class FeedbackRpg9 {
    constructor(mesa, chat) {
        this.mesa = mesa;
        this.chat = chat;
        this.selos = new Map();
        this.pinos = new Map();
        this.turno = null;

        const chave = 'rpg9-feedback:' + mesa.estado.eu;
        let modo;
        try { modo = localStorage.getItem(chave); } catch {}
        const escolha = seletor(modos, modos.some(([valor]) => valor === modo) ? modo : 'completo');
        const aplicar = () => {
            mesa.raiz.dataset.feedback = escolha.value;
            if (chat) chat.dataset.feedback = escolha.value;
            if (escolha.value === 'desligado') this.limparSelos();
        };
        aplicar();
        escolha.addEventListener('change', () => {
            aplicar();
            try { localStorage.setItem(chave, escolha.value); } catch {}
        });
        this.controle = campo('Feedback visual', escolha);
        this.controle.classList.add('rpg9-controle-feedback');
    }

    limparSelo(destino) {
        const registro = this.selos.get(destino);
        if (!registro) return;
        clearTimeout(registro.timer);
        registro.selo.remove();
        this.selos.delete(destino);
    }

    limparSelos() {
        for (const destino of this.selos.keys()) this.limparSelo(destino);
    }

    limparMapa() {
        for (const destino of this.mesa.cena.botoes.values()) this.limparSelo(destino);
        this.pinos.clear();
    }

    mostrar(destino, textos, tipo, siglas = []) {
        this.limparSelo(destino);
        if (!destino?.isConnected || document.hidden || this.mesa.raiz.dataset.feedback === 'desligado') return;
        const selo = no('span', textos.join(' · '), 'rpg9-feedback-selo');
        selo.setAttribute('aria-hidden', 'true');
        selo.dataset.tipo = tipo;
        selo.dataset.reservas = siglas.join(' ');
        destino.append(selo);
        const timer = setTimeout(() => this.limparSelo(destino), duracao);
        this.selos.set(destino, { selo, timer });
    }

    atualizarTurno(consulta) {
        const { cenaId, sessaoConsultada, estado, tituloTurno } = this.mesa;
        const contexto = JSON.stringify([cenaId, estado.sessao_ativa_id, sessaoConsultada, estado.mestre]);
        const anterior = this.turno;
        this.turno = { contexto, numero: estado.turno, vez: estado.vez, ativo: estado.turnos_ativos !== false && !consulta };
        if (anterior?.contexto !== contexto || !this.turno.ativo) this.limparSelo(tituloTurno.parentElement);
        if (anterior?.ativo && this.turno.ativo && anterior.contexto === contexto &&
            (anterior.numero !== this.turno.numero || anterior.vez !== this.turno.vez)) {
            this.mostrar(tituloTurno.parentElement,
                [anterior.numero !== this.turno.numero ? 'Novo turno' : 'Vez atualizada'], 'turno');
        }
    }

    atualizarPinos(pinos) {
        const { cena, estado, sessaoConsultada } = this.mesa;
        if (!cena.ativo || estado.pode_agir_cena === false || sessaoConsultada !== undefined) {
            this.limparMapa();
            return;
        }
        const novos = new Map(pinos.map(pino => [pino.id, pino]));
        for (const [id, pino] of novos) {
            const anterior = this.pinos.get(id);
            if (!anterior) continue;
            const destino = cena.botoes.get(id);
            const perdeuReserva = anterior.forcas && !pino.forcas;
            const perdeuEstado = anterior.estado && !pino.estado;
            const condicoes = new Set(pino.condicoes ?? []);
            const anteriores = new Set(anterior.condicoes ?? []);
            const entrou = [...condicoes].some(nome => !anteriores.has(nome));
            const saiu = [...anteriores].some(nome => !condicoes.has(nome));
            if (perdeuReserva || perdeuEstado || saiu) this.limparSelo(destino);

            const deltas = [];
            for (const [sigla] of reservas) {
                const antes = anterior.forcas?.[sigla];
                const depois = pino.forcas?.[sigla];
                if (!Number.isFinite(antes?.atual) || !Number.isFinite(depois?.atual) || antes.maximo !== depois.maximo) continue;
                const delta = depois.atual - antes.atual;
                if (delta) deltas.push([sigla, delta]);
            }

            const textos = deltas.map(([sigla, delta]) => (delta > 0 ? '+' : '−') + Math.abs(delta) + ' ' + sigla);
            // Ocultar uma condição e encerrá-la têm a mesma projeção para
            // terceiros. Esse aviso descreve somente a mudança visível.
            if (entrou || saiu) textos.push(entrou && !saiu ? 'Condição visível' : 'Condições atualizadas');
            if (anterior.fora !== pino.fora || anterior.estado !== pino.estado) textos.push('Estado atualizado');
            if (textos.length) {
                const fv = deltas.find(([sigla]) => sigla === 'FV')?.[1];
                this.mostrar(destino, textos, fv < 0 ? 'dano' : fv > 0 ? 'cura' : 'estado', deltas.map(([sigla]) => sigla));
            }
        }
        this.pinos = novos;
    }

    rolagens(eventos) {
        // O chat já recebeu a versão autorizada. Usamos somente o marcador
        // de rolagem, sem exibir resultado ou associá-lo a uma ficha.
        const total = eventos.filter(e => e.tipo === 'dado' && e.conteudo.startsWith('🎲 ')).length;
        if (total) this.mostrar(this.chat, [total === 1 ? 'Rolagem no chat' : total + ' rolagens no chat'], 'teste');
    }
}
