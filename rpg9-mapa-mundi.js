import { editorRecompensas } from './rpg9-inventario.js?v=2';
import { horarioNarrativo, intervalo } from './rpg9-tempo.js?v=1';
import { botao, campo, entrada, grupo, marcar, no, numero, seletor, textoVazio } from './rpg9-ui.js?v=8';

const unidades = [['minutos', 'Minutos'], ['horas', 'Horas'], ['dias', 'Dias']];
const fatores = { minutos: 1, horas: 60, dias: 1440 };
const opcoes = lista => lista.map(i => [i.id, i.nome]);
const marcado = label => label.querySelector('input').checked;
const duracao = rota => intervalo(rota.duracao, rota.unidade);

function seletorOpcional(lista, selecionado, rotulo) {
    const escolhas = opcoes(lista);
    if (selecionado && !lista.some(i => i.id === selecionado)) escolhas.push([selecionado, 'Vínculo anterior']);
    return seletor([['', rotulo], ...escolhas], selecionado ?? '');
}

function conexao(origem, destino, publica) {
    const linha = no('span', null, 'rpg9-mundi-conexao');
    const x = destino.x - origem.x;
    const y = destino.y - origem.y;
    linha.style.left = (origem.x + x / 2) + '%';
    linha.style.top = (origem.y + y / 2) + '%';
    linha.style.width = Math.hypot(x, y) + '%';
    linha.style.setProperty('--rpg9-mundi-angulo', Math.atan2(y, x) + 'rad');
    linha.classList.toggle('rpg9-mundi-oculto', !publica);
    return linha;
}

export class MapaMundiRpg9 {
    constructor(mesa) {
        this.mesa = mesa;
        this.painel = no('section', null, 'rpg9-pilha rpg9-mundi');
    }

    abrir() {
        if (!this.painel.isConnected || this.mestre !== this.mesa.estado.mestre) {
            this.assinatura = null;
            this.painel.replaceChildren(no('h2', 'Mapa-múndi'), textoVazio('Carregando mapa-múndi…'));
            this.atualizar(true);
        }
        return this.painel;
    }

    atualizar(abrindo = false) {
        if (!abrindo && !this.painel.isConnected) return;
        this.pendente = true;
        if (!this.carregamento) {
            this.carregamento = this.carregar().finally(() => { this.carregamento = null; });
        }
        return this.carregamento;
    }

    async carregar() {
        while (this.pendente) {
            this.pendente = false;
            const mestre = this.mesa.estado.mestre;
            try {
                const mapa = await this.mesa.rpc('rpg9_mapa_mundi');
                if (mestre !== this.mesa.estado.mestre) continue;
                const assinatura = JSON.stringify(mapa);
                if (this.mestre === mestre && this.assinatura === assinatura) continue;
                this.mestre = mestre;
                this.assinatura = assinatura;
                this.apresentar(mapa);
            } catch (erro) {
                this.assinatura = null;
                this.painel.replaceChildren(no('h2', 'Mapa-múndi'),
                    no('p', erro.message || 'Não foi possível carregar o mapa-múndi.'),
                    botao('Tentar novamente', () => this.atualizar()));
            }
        }
    }

    acao(rotulo, agir) {
        return botao(rotulo, b => this.mesa.executar(b, agir));
    }

    async salvar(acao, p_dados) {
        try {
            await this.mesa.rpc('rpg9_alterar_mapa_mundi', { p_acao: acao, p_dados });
        } finally {
            await this.atualizar();
        }
    }

    abrirCena(id) {
        const mesa = this.mesa;
        if (!mesa.estado.cenas?.some(c => c.id === id)) throw new Error('Esta cena está indisponível.');
        mesa.abrirAba(mesa.abas.findIndex(([nome]) => nome === 'Cena'));
        return mesa.trocarCena(id);
    }

    async editarLocal(mapa, local = {}) {
        const { cenas } = await this.mesa.rpc('rpg9_mapa_mundi', { p_catalogo: true });
        if (!this.painel.isConnected || !this.mesa.estado.mestre) return;
        const nome = entrada('text', local.nome, { maxLength: 100, required: true });
        const descricao = entrada('textarea', local.descricao, { maxLength: 2000, rows: 3 });
        const x = entrada('number', local.x ?? 50, { min: 5, max: 95, required: true });
        const y = entrada('number', local.y ?? 50, { min: 5, max: 95, required: true });
        const cena = seletorOpcional(cenas, local.cena_id, 'Sem cena associada');
        const visivel = marcar('Localidade revelada', 'visivel', local.visivel ?? false);
        const campos = [campo('Nome', nome), campo('Descrição da localidade', descricao),
            grupo('rpg9-grade', campo('Posição horizontal (%)', x, 'Da esquerda para a direita.'),
                campo('Posição vertical (%)', y, 'De cima para baixo.')),
            campo('Cena de ambientação', cena), visivel];
        const id = local.id ?? crypto.randomUUID();
        this.mesa.abrirFormulario(local.id ? 'Editar localidade' : 'Nova localidade', campos, 'Salvar localidade',
            () => this.salvar('localidade', { id, revisao: mapa.revisao, nome: nome.value, descricao: descricao.value,
                x: numero(x), y: numero(y), cena_id: cena.value || null, visivel: marcado(visivel) }));
    }

    async editarRota(mapa, rota = {}) {
        const { cartas, fichas, cenas } = await this.mesa.rpc('rpg9_mapa_mundi', { p_catalogo: true });
        if (!this.painel.isConnected || !this.mesa.estado.mestre) return;
        const nome = entrada('text', rota.nome, { maxLength: 100, required: true });
        const origem = seletorOpcional(mapa.localidades, rota.origem_id ?? mapa.local_id, 'Selecione a origem');
        const destino = seletorOpcional(mapa.localidades, rota.destino_id, 'Selecione o destino');
        origem.required = destino.required = true;
        const tempo = entrada('number', rota.duracao ?? 1, { min: 1, max: 9999, required: true });
        const unidade = seletor(unidades, rota.unidade ?? 'horas');
        const idaEVolta = marcar('Permitir ida e volta', 'ida_e_volta', rota.ida_e_volta ?? true);
        const visivel = marcar('Rota revelada', 'visivel', rota.visivel ?? false);
        const pagador = seletorOpcional(fichas, rota.pagador_id, 'Selecione a ficha');
        const itens = editorRecompensas(cartas, rota.itens);
        const custos = no('fieldset', null, 'rpg9-bloco rpg9-pilha');
        custos.append(no('legend', 'Recursos da viagem'), campo('Ficha que fornece os recursos', pagador),
            ...itens.campos);
        const encontro = seletorOpcional(cenas, rota.encontro_id, 'Sem encontro');
        const campos = [campo('Nome da rota', nome), grupo('rpg9-grade', campo('Origem', origem), campo('Destino', destino)),
            grupo('rpg9-grade', campo('Duração', tempo), campo('Unidade de tempo', unidade)), idaEVolta, visivel,
            custos, campo('Cena do encontro preparado', encontro, 'O mestre decide quando conduzir o encontro.')];
        const id = rota.id ?? crypto.randomUUID();
        this.mesa.abrirFormulario(rota.id ? 'Editar rota' : 'Nova rota', campos, 'Salvar rota', () => {
            const lista = itens.ler();
            if (lista.length && !pagador.value) throw new Error('Selecione a ficha que vai fornecer os recursos.');
            return this.salvar('rota', { id, revisao: mapa.revisao, nome: nome.value, origem_id: origem.value,
                destino_id: destino.value, duracao: numero(tempo), unidade: unidade.value, ida_e_volta: marcado(idaEVolta),
                visivel: marcado(visivel), itens: lista, pagador_id: pagador.value || null, encontro_id: encontro.value || null });
        });
    }

    ajustarLocalizacao(mapa) {
        const local = seletorOpcional(mapa.localidades, mapa.local_id, 'Sem localização definida');
        this.mesa.abrirFormulario('Ajustar localização do grupo',
            [campo('Localização', local, 'O ajuste manual mantém o horário e o estoque.')],
            'Salvar localização', () => this.salvar('localizacao', { id: local.value || null, revisao: mapa.revisao }));
    }

    async prepararViagem(rota) {
        const mesa = this.mesa;
        const cena = mesa.cenaId;
        const viagem = await mesa.rpc('rpg9_mapa_mundi', { p_rota: rota.id });
        if (!this.painel.isConnected || !mesa.estado.mestre || cena !== mesa.cenaId) return;
        const pedido = {
            id: crypto.randomUUID(), rota_id: rota.id, revisao: viagem.revisao, minuto: viagem.minuto,
            sessao_id: viagem.sessao_id,
            cena_id: mesa.estado.cenas?.some(c => c.id === cena && c.estado === 'aberta'
                && c.sessao_id === viagem.sessao_id) ? cena : null
        };
        const chegada = viagem.minuto + viagem.duracao * fatores[viagem.unidade];
        const campos = [no('p', viagem.origem + ' → ' + viagem.destino),
            no('p', 'Duração · ' + duracao(viagem)), no('p', 'Chegada · ' + horarioNarrativo(chegada))];
        if (viagem.custos.length) {
            const lista = no('ul');
            for (const item of viagem.custos) {
                lista.append(no('li', item.quantidade + ' × ' + item.nome + ' · Disponível: ' + item.saldo));
            }
            campos.push(no('p', 'Recursos de ' + (viagem.pagador ?? 'ficha indisponível')), lista);
        } else {
            campos.push(no('p', 'Sem consumo de recursos.'));
        }
        if (viagem.encontro) campos.push(no('p', 'Encontro preparado · ' + viagem.encontro + '. Revise o resultado em Encontros e eventos após confirmar a viagem.'));
        const cancelar = botao('Cancelar viagem', () => mesa.dialogo.close());
        campos.push(cancelar);
        mesa.abrirFormulario('Confirmar viagem · ' + viagem.nome, campos, 'Confirmar viagem', async () => {
            cancelar.disabled = true;
            try {
                await mesa.rpc('rpg9_confirmar_viagem', { p_dados: pedido });
                await this.atualizar();
                await mesa.atualizar();
            } finally {
                cancelar.disabled = false;
            }
        });
    }

    apresentar(mapa) {
        const locais = new Map(mapa.localidades.map(l => [l.id, l]));
        const atual = locais.get(mapa.local_id);
        const abertos = new Set([...this.painel.querySelectorAll('details[data-local][open]')].map(e => e.dataset.local));
        const cabecalho = grupo('rpg9-linha', no('h2', 'Mapa-múndi'));
        const posicao = no('p', 'Localização do grupo · ' + (atual?.nome ?? 'Sem localização revelada'));
        posicao.setAttribute('role', 'status');
        if (this.mestre) {
            cabecalho.append(grupo('rpg9-acoes', this.mesa.encontros.atalho(), this.acao('Nova localidade', () => this.editarLocal(mapa)),
                ...(locais.size > 1 ? [this.acao('Nova rota', () => this.editarRota(mapa))] : []),
                ...(locais.size ? [botao('Ajustar localização', () => this.ajustarLocalizacao(mapa))] : [])));
            if (!atual) posicao.textContent = 'Localização do grupo · Sem localização definida';
        }
        this.painel.replaceChildren(cabecalho, posicao);
        if (mapa.exploracao_id) this.painel.append(grupo("rpg9-acoes",
            this.acao("Explorar localidade", () => this.abrirCena(mapa.exploracao_id))));
        if (mapa.encontro_ultima_viagem) {
            const encontro = mapa.encontro_ultima_viagem;
            this.painel.append(grupo('rpg9-bloco rpg9-linha', no('p', 'Encontro da última viagem · ' + encontro.nome),
                this.mesa.encontros.atalho('Revisar encontros'),
                this.acao('Abrir cena do encontro', () => this.abrirCena(encontro.id))));
        }
        if (!locais.size) {
            this.painel.append(textoVazio('Ainda não há localidades disponíveis.'));
            return;
        }

        const mapaVisual = grupo('rpg9-mundi-quadro');
        mapaVisual.setAttribute('role', 'group');
        mapaVisual.setAttribute('aria-label', 'Localidades no mapa');
        const ligacoes = grupo('rpg9-mundi-ligacoes', ...mapa.rotas.map(r =>
            conexao(locais.get(r.origem_id), locais.get(r.destino_id), !this.mestre || r.publica)));
        ligacoes.setAttribute('aria-hidden', 'true');
        const grafico = grupo('rpg9-mundi-grafico', ligacoes);
        mapaVisual.append(grafico);
        const lista = grupo('rpg9-pilha', no('h3', 'Localidades'));
        for (const local of locais.values()) {
            const titulo = local.nome + (local.id === atual?.id ? ' · Grupo aqui' : '')
                + (this.mestre && !local.visivel ? ' · Oculta' : '');
            const detalhe = no('details', null, 'rpg9-bloco');
            detalhe.dataset.local = local.id;
            detalhe.open = abertos.has(local.id) || local.id === atual?.id;
            const resumo = no('summary', titulo);
            const corpo = grupo('rpg9-pilha');
            if (local.descricao) corpo.append(no('p', local.descricao, 'rpg9-texto'));
            if (this.mestre) {
                const acoes = grupo('rpg9-acoes', this.acao('Editar localidade', () => this.editarLocal(mapa, local)),
                    this.acao(local.visivel ? 'Ocultar localidade' : 'Revelar localidade', () =>
                        this.salvar('revelar_localidade', { id: local.id, revisao: mapa.revisao, visivel: !local.visivel })));
                if (local.cena_id) acoes.append(this.acao('Abrir cena de ambientação', () => this.abrirCena(local.cena_id)));
                corpo.append(acoes);
            }
            const rotas = mapa.rotas.filter(r => r.origem_id === local.id || r.destino_id === local.id);
            for (const rota of rotas) {
                const de = locais.get(rota.origem_id);
                const para = locais.get(rota.destino_id);
                const item = grupo('rpg9-mundi-rota', no('strong', rota.nome),
                    no('span', de.nome + (rota.ida_e_volta ? ' ↔ ' : ' → ') + para.nome + ' · ' + duracao(rota)));
                if (this.mestre) {
                    if (!rota.publica) item.append(no('small', rota.visivel ? 'Aguardando revelação das localidades' : 'Rota oculta'));
                    const acoes = grupo('rpg9-acoes', this.acao('Editar rota', () => this.editarRota(mapa, rota)),
                        this.acao(rota.visivel ? 'Ocultar rota' : 'Revelar rota', () =>
                            this.salvar('revelar_rota', { id: rota.id, revisao: mapa.revisao, visivel: !rota.visivel })));
                    if (local.id === atual?.id && (rota.origem_id === local.id || rota.ida_e_volta)) {
                        acoes.append(this.acao('Revisar viagem', () => this.prepararViagem(rota)));
                    }
                    item.append(acoes);
                }
                corpo.append(item);
            }
            detalhe.append(resumo, corpo);
            lista.append(detalhe);
            const pino = botao(local.nome, () => {
                detalhe.open = true;
                resumo.focus();
            }, 'rpg9-mundi-pino');
            pino.title = titulo;
            pino.setAttribute('aria-label', titulo);
            pino.style.left = local.x + '%';
            pino.style.top = local.y + '%';
            pino.classList.toggle('rpg9-mundi-oculto', this.mestre && !local.visivel);
            pino.classList.toggle('rpg9-mundi-atual', local.id === atual?.id);
            if (local.x > 65) pino.classList.add('rpg9-mundi-rotulo-esquerda');
            grafico.append(pino);
        }
        this.painel.append(grupo('rpg9-mundi-grade', mapaVisual, lista));
    }
}
