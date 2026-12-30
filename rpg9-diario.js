import { abrirExperiencia } from './rpg9-xp.js?v=1';
import { editorRecompensas } from './rpg9-inventario.js?v=2';
import { botao, campo, entrada, grupo, no, numero, seletor, textoVazio } from './rpg9-ui.js?v=8';

const objetivos = [['principal', 'Objetivos principais'], ['secundario', 'Objetivos secundários']];
const anotacoes = [['descoberta', 'Descobertas'], ['local', 'Locais visitados']];

function configurarFonte(fontes, registro) {
    const chave = fonte => fonte.tipo + ':' + fonte.id;
    const atual = registro.fonte_id ? registro.fonte_tipo + ':' + registro.fonte_id : '';
    const escolhas = fontes.map(f => [chave(f), f.local + ' · ' + f.nome]);
    if (atual && !escolhas.some(([id]) => id === atual)) escolhas.push([atual, 'Vínculo anterior']);
    const fonte = seletor([['', 'Somente manual'], ...escolhas], atual);
    const opcao = seletor([]);
    const desfecho = seletor([['true', 'Sucesso'], ['false', 'Falha']], String(registro.desfecho ?? true));
    const avanco = entrada('number', registro.avanco, { min: 1, max: 9999, placeholder: 'Concluir objetivo' });
    const campoOpcao = campo('Opção do diálogo', opcao);
    const ajustes = grupo('rpg9-grade', campoOpcao, campo('Desfecho confirmado', desfecho),
        campo('Quanto avançar', avanco, 'Deixe vazio para concluir o objetivo.'));
    const atualizar = () => {
        const escolhida = fontes.find(f => chave(f) === fonte.value);
        const dialogo = fonte.value.startsWith('dialogo:');
        const opcoes = [['', 'Qualquer decisão']];
        if (escolhida && dialogo) opcoes.push(...(escolhida.opcoes ?? []).map(o => [o.id, o.nome]),
            [escolhida.id, 'Ação livre arbitrada']);
        const anterior = fonte.value === atual ? registro.opcao_id : null;
        if (anterior && !opcoes.some(([id]) => id === anterior)) opcoes.push([anterior, 'Opção vinculada anteriormente']);
        opcao.replaceChildren(...opcoes.map(([id, nome]) => new Option(nome, id)));
        opcao.value = anterior ?? '';
        ajustes.hidden = !fonte.value;
        campoOpcao.hidden = !dialogo;
        opcao.disabled = !dialogo;
        avanco.disabled = desfecho.disabled = !fonte.value;
    };
    fonte.addEventListener('change', atualizar);
    atualizar();
    return {
        campos: [campo('Vincular a objeto ou diálogo', fonte), ajustes],
        ler() {
            const [tipo, id] = fonte.value.split(':');
            return { fonte_tipo: tipo || null, fonte_id: id || null, opcao_id: opcao.disabled ? null : opcao.value || null,
                desfecho: id ? desfecho.value === 'true' : null, avanco: id ? numero(avanco) : null };
        }
    };
}

export class DiarioRpg9 {
    constructor(mesa) {
        this.mesa = mesa;
        this.painel = no('section', null, 'rpg9-pilha');
    }

    abrir() {
        if (!this.painel.isConnected || this.mestre !== this.mesa.estado.mestre) {
            this.lista = null;
            this.painel.replaceChildren(no('h2', 'Diário da aventura'), textoVazio('Carregando diário…'));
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
                const { entradas } = await this.mesa.rpc('rpg9_diario');
                if (mestre !== this.mesa.estado.mestre) continue;
                const assinatura = JSON.stringify(entradas);
                if (this.mestre === mestre && this.lista === assinatura) continue;
                this.mestre = mestre;
                this.lista = assinatura;
                this.apresentar(entradas);
            } catch (erro) {
                this.lista = null;
                this.painel.replaceChildren(no('h2', 'Diário da aventura'),
                    no('p', erro.message || 'Não foi possível carregar o diário.'),
                    botao('Tentar novamente', () => this.atualizar()));
            }
        }
    }

    async salvar(acao, registro, campos) {
        try {
            await this.mesa.rpc('rpg9_alterar_diario', { p_acao: acao,
                p_dados: { id: registro.id, revisao: registro.revisao, ...campos } });
        } finally {
            await this.atualizar();
        }
    }

    async editar(registro, objetivo) {
        const { mesa } = this;
        const { entradas, fontes, cartas, destinos } = objetivo && !registro.concluido_em
            ? await mesa.rpc('rpg9_diario', { p_catalogo: true }) : {};
        if (!this.painel.isConnected || !mesa.estado.mestre) return;
        const tipo = seletor(objetivo ? [['principal', 'Principal'], ['secundario', 'Secundário']]
            : [['descoberta', 'Descoberta'], ['local', 'Local visitado']], registro.tipo);
        const titulo = entrada('text', registro.titulo, { maxLength: 100, required: true });
        const descricao = entrada('textarea', registro.descricao, { maxLength: 2000, rows: 3 });
        const campos = [campo('Tipo', tipo), campo('Título', titulo), campo('Descrição para os jogadores', descricao)];
        const requisitos = objetivo ? entrada('textarea', registro.requisitos, { maxLength: 1000, rows: 2 }) : null;
        if (requisitos) campos.push(campo('Requisitos reservados ao mestre', requisitos));

        let lerObjetivo = () => ({});
        if (objetivo && !registro.concluido_em) {
            const minimo = (registro.progresso ?? 0) + 1;
            const meta = entrada('number', registro.meta ?? 1, { min: minimo, max: 9999, required: true });
            const proximos = entradas.filter(e => e.meta && e.id !== registro.id).map(e => [e.id, e.titulo]);
            const proximo = seletor([['', 'Nenhum'], ...proximos], registro.proximo_id ?? '');
            const automacao = configurarFonte(fontes, registro);
            const itens = editorRecompensas(cartas, registro.itens);
            const destino = seletor([['', 'Personagem que resolver o desfecho'], ...destinos.map(f => [f.id, f.nome])],
                registro.destino_id ?? '');
            const recompensa = no('fieldset', null, 'rpg9-bloco rpg9-pilha');
            recompensa.append(no('legend', 'Recompensa de conclusão'), ...itens.campos,
                campo('Destinatário da recompensa', destino, 'Em conclusão manual, selecione uma ficha ou entregue depois.'));
            campos.push(grupo('rpg9-grade', campo('Meta de progresso', meta), campo('Revelar objetivo ao concluir', proximo)),
                ...automacao.campos, recompensa);
            lerObjetivo = () => {
                const cartas = itens.ler();
                return { meta: numero(meta), proximo_id: proximo.value || null, ...automacao.ler(),
                    itens: cartas, destino_id: cartas.length ? destino.value || null : null };
            };
        }
        const id = registro.id ?? crypto.randomUUID();
        mesa.abrirFormulario(registro.id ? 'Editar entrada' : objetivo ? 'Preparar objetivo' : 'Preparar anotação',
            campos, 'Salvar no diário', () => this.salvar('salvar', { ...registro, id }, {
                tipo: tipo.value, titulo: titulo.value, descricao: descricao.value, requisitos: requisitos?.value, ...lerObjetivo()
            }));
    }

    progresso(registro) {
        const valor = entrada('number', registro.progresso, { min: 0, max: registro.meta, required: true });
        this.mesa.abrirFormulario('Atualizar progresso', [campo('Progresso atual', valor, 'Meta ' + registro.meta)],
            'Salvar progresso', () => this.salvar('progresso', registro, { progresso: numero(valor) }));
    }

    async entregar(registro) {
        const { destinos } = await this.mesa.rpc('rpg9_diario', { p_catalogo: true });
        if (!this.painel.isConnected || !this.mesa.estado.mestre) return;
        const destino = seletor([['', 'Selecione uma ficha'], ...destinos.map(f => [f.id, f.nome])], registro.destino_id ?? '');
        destino.required = true;
        this.mesa.abrirFormulario('Entregar recompensa', [no('strong',registro.titulo),
            ...registro.recompensas.map(r=>no('p',r.quantidade+' × '+r.nome)),
            campo('Ficha que recebe', destino,'Os itens serão entregues ao inventário desta ficha.')],
            'Confirmar entrega', () => this.salvar('recompensa', registro, { destino_id: destino.value }));
    }

    apresentar(entradas) {
        const abertos = new Set([...this.painel.querySelectorAll('details[data-entrada][open]')].map(e => e.dataset.entrada));
        const emCena=this.mestre && this.mesa.cena?.direcao?.corpo.contains(this.painel);
        const cabecalho = grupo('rpg9-linha', no('h2', 'Diário da aventura'));
        const acao = (rotulo, agir) => botao(rotulo, b => this.mesa.executar(b, agir));
        if (this.mestre) {
            const editar=grupo('rpg9-acoes',acao('Preparar objetivo', () => this.editar({}, true)),
                acao('Preparar anotação', () => this.editar({}, false)));
            if (emCena) {
                const op=no('details');
                op.append(no('summary','Preparar diário'),editar);
                cabecalho.append(op);
            } else cabecalho.append(editar);
        }
        this.painel.replaceChildren(cabecalho);
        if (emCena) {
            const mapa=this.mesa.cena.estado;
            const vinculos=new Set([...(mapa?.dialogos??[]),...(mapa?.objetos??[])].map(a=>a.id));
            const relevantes=entradas.filter(e=>vinculos.has(e.fonte_id) || e.visivel && e.concluido_em && e.itens.length && !e.entregue_em);
            if (relevantes.length) {
                this.painel.append(no('h3','Nesta cena ou com entrega pendente'),
                    ...relevantes.map(e=>this.apresentarEntrada(e,abertos.has(e.id),acao)));
                entradas=entradas.filter(e=>!relevantes.includes(e));
            }
        }
        if (!entradas.length && this.painel.childElementCount===1) this.painel.append(textoVazio('Ainda não há entradas disponíveis no diário.'));
        for (const [tipo, rotulo] of [...objetivos, ...anotacoes]) {
            const grupoTipo = entradas.filter(e => e.tipo === tipo);
            if (!grupoTipo.length) continue;
            this.painel.append(no('h3', rotulo), ...grupoTipo.map(e => this.apresentarEntrada(e, abertos.has(e.id), acao)));
        }
    }

    apresentarEntrada(e, aberto, acao) {
        const item = no('details', null, 'rpg9-bloco');
        item.dataset.entrada = e.id;
        item.open = aberto;
        const estado = [e.titulo, e.meta && (e.concluido_em ? 'Concluído' : e.progresso + ' de ' + e.meta),
            this.mestre && !e.visivel && 'Oculto'].filter(Boolean).join(' · ');
        const corpo = grupo('rpg9-pilha');
        if (e.descricao) corpo.append(no('p', e.descricao, 'rpg9-texto'));
        if (e.requisitos) corpo.append(no('p', 'Reservado ao mestre · ' + e.requisitos, 'rpg9-texto'));
        if (e.historico.length) {
            const lista = no('ul');
            for (const h of e.historico) lista.append(no('li', (h.conclusao ? 'Concluído' : 'Progresso ' + h.progresso)
                + ' · ' + new Date(h.registrado_em).toLocaleString('pt-BR')));
            corpo.append(no('h4', 'Histórico'), lista);
        }
        if (e.entregue_em || (this.mestre && e.itens.length)) {
            corpo.append(no('h4', e.entregue_em ? 'Recompensa entregue' : 'Recompensa de conclusão'));
            if (e.recompensas.length) {
                const lista = no('ul');
                for (const r of e.recompensas) lista.append(no('li', r.nome + ' × ' + r.quantidade));
                corpo.append(lista);
            }
        }
        if (this.mestre && e.itens.length && this.mesa.sistema?.miniaturaCarta && this.mesa.cena?.direcao?.corpo.contains(this.painel)) {
            const miniaturas=grupo('rpg9-acoes');
            corpo.append(miniaturas);
            item.addEventListener('toggle',()=>{
                if (!item.open || !item.isConnected || !this.mesa.estado.mestre || miniaturas.childElementCount) return;
                for (const i of e.itens) {
                    const carta=this.mesa.estado.cartas?.find(c=>c.id===i.carta_id);
                    if (carta) miniaturas.append(this.mesa.sistema.miniaturaCarta(this.mesa,carta));
                }
            });
        }
        if (this.mestre && acao) {
            const acoes = grupo('rpg9-acoes',
                acao('Editar entrada', () => this.editar(e, Boolean(e.meta))),
                acao(e.visivel ? 'Ocultar' : 'Revelar', () => {
                    const aplicar=()=>this.salvar('visibilidade', e, { visivel: !e.visivel });
                    if (e.visivel || !this.mesa.interfaceCena) return aplicar();
                    this.mesa.abrirFormulario('Revelar no diário',[
                        no('strong',e.titulo),no('p',e.descricao ?? '','rpg9-texto'),
                        no('small','A entrada ficará disponível aos participantes da campanha.')
                    ],'Confirmar revelação',aplicar);
                }));
            if (e.destino_id) corpo.append(no('small','Destinatário · '+(this.mesa.estado.fichas.find(f=>f.id===e.destino_id)?.nome || 'Ficha vinculada')));
            if (e.meta) acoes.append(botao('XP de conclusão',()=>abrirExperiencia(this.mesa,null,e.id)));
            if (e.meta && !e.concluido_em) acoes.append(botao('Atualizar progresso', () => this.progresso(e)),
                acao('Concluir objetivo', () => this.mesa.abrirFormulario('Concluir objetivo',[
                    no('strong',e.titulo),no('p','Progresso · '+e.progresso+' → '+e.meta),
                    no('small','A conclusão é persistente e pode ativar entregas, XP e próximos objetivos.'),
                    ...e.recompensas.map(r=>no('p',r.quantidade+' × '+r.nome))
                ],'Confirmar conclusão',()=>this.salvar('progresso', e, { progresso: e.meta }))));
            if (e.visivel && e.concluido_em && e.itens.length && !e.entregue_em) {
                acoes.append(acao('Entregar recompensa pendente', () => this.entregar(e)));
            }
            corpo.append(acoes);
        }
        item.append(no('summary', estado), corpo);
        return item;
    }
}
