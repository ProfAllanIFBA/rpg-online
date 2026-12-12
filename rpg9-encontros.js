import { botao, campo, entrada, grupo, marcar, no, numero, seletor, textoVazio } from './rpg9-ui.js?v=8';
import { horarioNarrativo } from './rpg9-tempo.js?v=1';

const opcoes = lista => lista.map(item => [item.id, item.nome]);
const marcado = rotulo => rotulo.querySelector('input').checked;
const origens = {
    sorteio: 'Sorteio sob demanda', manual: 'Escolha manual', relogio: 'Relógio narrativo',
    viagem: 'Conclusão da viagem', fixo: 'Encontro fixo da rota'
};

function hora(minuto) {
    if (minuto == null) return '';
    return [Math.floor(minuto / 60), minuto % 60].map(n => String(n).padStart(2, '0')).join(':');
}

function minutoDoDia(controle) {
    if (!controle.value) return null;
    const [horas, minutos] = controle.value.split(':').map(Number);
    return horas * 60 + minutos;
}

function secao(titulo, conteudo) {
    const detalhe = no('details', null, 'rpg9-bloco');
    detalhe.append(no('summary', titulo), conteudo);
    return detalhe;
}

function editorDeLinhas(titulo, rotulo, registros, montar, limite) {
    const linhas = no('div', null, 'rpg9-pilha');
    const adicionar = botao(rotulo, () => inserir({}));
    const itens = new Map();
    function inserir(registro) {
        const { campos, ler } = montar(registro);
        const remover = botao('Remover', () => {
            itens.delete(linha);
            linha.remove();
            adicionar.disabled = false;
            adicionar.focus();
        });
        const linha = grupo('rpg9-bloco rpg9-pilha', ...campos, grupo('rpg9-acoes', remover));
        itens.set(linha, ler);
        linhas.append(linha);
        adicionar.disabled = itens.size >= limite;
    }
    const area = no('fieldset', null, 'rpg9-bloco rpg9-pilha');
    area.append(no('legend', titulo), linhas, grupo('rpg9-acoes', adicionar));
    registros.forEach(inserir);
    return { area, ler: () => [...itens.values()].map(ler => ler()) };
}

function escolher(lista, vazio, valor = '') {
    return seletor([['', vazio], ...opcoes(lista)], valor ?? '');
}

export class EncontrosRpg9 {
    constructor(mesa) {
        this.mesa = mesa;
    }

    atalho(rotulo = 'Encontros e eventos') {
        return botao(rotulo, controle => this.mesa.executar(controle, () => this.abrir()));
    }

    rpc(acao, dados = {}) {
        return this.mesa.rpc('rpg9_encontros', { p_cena: this.mesa.cenaId, p_acao: acao, p_dados: dados });
    }

    async abrir() {
        const cena = this.mesa.cenaId;
        const dados = await this.rpc('consultar');
        if (this.mesa.estado.mestre && this.mesa.cenaId === cena) {
            this.mesa.abrirDialogo('Encontros e eventos · Mestre', this.painel(dados));
        }
    }

    editarEvento(dados, evento = {}) {
        const nome = entrada('text', evento.nome, { required: true, maxLength: 100 });
        const notas = entrada('textarea', evento.notas, { maxLength: 2000, rows: 3 });
        const relato = entrada('textarea', evento.relato, { maxLength: 1000, rows: 3 });
        const ativo = marcar('Evento ativo', 'ativo', evento.ativo ?? true);
        const elenco = editorDeLinhas('Elenco', 'Adicionar NPC ou criatura', evento.elenco ?? [], item => {
            const npcs = [...dados.npcs];
            if (item.ficha_id && !npcs.some(n => n.id === item.ficha_id)) npcs.push({ id: item.ficha_id, nome: 'Ficha removida' });
            const ficha = escolher(npcs, 'Selecione uma ficha', item.ficha_id);
            ficha.required = true;
            const visivel = marcar('Revelar na confirmação', 'visivel', item.visivel ?? false);
            return {
                campos: [campo('NPC ou criatura', ficha), visivel],
                ler: () => ({ ficha_id: ficha.value, visivel: marcado(visivel) })
            };
        }, 30);
        const id = evento.id ?? crypto.randomUUID();
        this.mesa.abrirFormulario(evento.id ? 'Editar evento preparado' : 'Novo evento preparado', [
            campo('Nome reservado', nome), campo('Notas do mestre', notas),
            campo('Relato público', relato, 'Deixe vazio para conduzir o evento sem mensagem automática.'),
            elenco.area, ativo
        ], 'Salvar evento', () => this.rpc('salvar_evento', {
            id, nome: nome.value, notas: notas.value, relato: relato.value, elenco: elenco.ler(), ativo: marcado(ativo)
        }));
    }

    editarTabela(dados, tabela = {}) {
        const nome = entrada('text', tabela.nome, { required: true, maxLength: 100 });
        const regiao = escolher(dados.regioes, 'Selecione uma localidade', tabela.local_id ?? dados.local_id);
        regiao.required = true;
        const inicio = entrada('time', hora(tabela.inicio));
        const fim = entrada('time', hora(tabela.fim));
        const intervalo = entrada('number', tabela.intervalo ?? 0, { min: 0, max: 999999, required: true });
        const relogio = marcar('Verificar ao avançar o relógio', 'relogio', tabela.relogio ?? false);
        const viagem = marcar('Verificar ao concluir viagem', 'viagem', tabela.viagem ?? false);
        const ativa = marcar('Tabela ativa', 'ativa', tabela.ativa ?? true);
        const intervalos = editorDeLinhas('Resultados de 1d' + dados.faces, 'Adicionar intervalo', tabela.entradas ?? [], item => {
            const de = entrada('number', item.de ?? 1, { min: 1, max: dados.faces, required: true });
            const ate = entrada('number', item.ate ?? dados.faces, { min: 1, max: dados.faces, required: true });
            const evento = escolher(dados.eventos, 'Sem encontro', item.evento_id);
            return {
                campos: [grupo('rpg9-grade', campo('De', de), campo('Até', ate)), campo('Evento', evento)],
                ler: () => ({ de: numero(de), ate: numero(ate), evento_id: evento.value || null })
            };
        }, 200);
        const id = tabela.id ?? crypto.randomUUID();
        this.mesa.abrirFormulario(tabela.id ? 'Editar tabela de encontros' : 'Nova tabela de encontros', [
            campo('Nome reservado', nome), campo('Região', regiao),
            grupo('rpg9-grade', campo('Horário inicial', inicio), campo('Horário final', fim)),
            textoVazio('Deixe os dois horários em branco para verificar a qualquer hora. O horário final fica fora da janela.'),
            campo('Intervalo mínimo em minutos', intervalo, '0 permite verificar a cada avanço ou chegada habilitados.'),
            relogio, viagem, ativa, intervalos.area, textoVazio('Resultados sem faixa correspondente dão Sem encontro.')
        ], 'Salvar tabela', () => this.rpc('salvar_tabela', {
            id, nome: nome.value, local_id: regiao.value, inicio: minutoDoDia(inicio), fim: minutoDoDia(fim),
            intervalo: numero(intervalo), relogio: marcado(relogio), viagem: marcado(viagem), ativa: marcado(ativa), entradas: intervalos.ler()
        }));
    }

    confirmar(proposta) {
        const relato = entrada('textarea', proposta.evento.relato, { rows: 4, maxLength: 1000 });
        this.mesa.abrirFormulario('Confirmar · ' + proposta.evento.nome, [
            campo('Relato público', relato, 'Este texto vai ao chat da cena. Deixe vazio para conduzir o evento sem mensagem automática.')
        ], 'Confirmar encontro', async () => {
            await this.rpc('confirmar', { id: proposta.id, relato: relato.value });
            await this.mesa.atualizar();
            this.mesa.informar('Encontro confirmado.');
        });
    }

    painel(dados) {
        const nomes = new Map(dados.npcs.map(f => [f.id, f.nome]));
        const regioes = new Map(dados.regioes.map(l => [l.id, l.nome]));
        const eventos = dados.eventos.filter(e => e.ativo);
        const tabelas = dados.tabelas.filter(t => t.ativa && t.local_id === dados.local_id);
        const painel = grupo('rpg9-pilha');
        const executar = (rotulo, acao, ler) => botao(rotulo, b => this.mesa.executar(b, async () => {
            await this.rpc(acao, ler());
            const novosDados = await this.rpc('consultar');
            if (painel.isConnected && this.mesa.estado.mestre) {
                const novo = this.painel(novosDados);
                painel.replaceWith(novo);
                novo.querySelector('[data-encontro-pendencias]').focus();
            }
        }));
        const resultado = p => {
            const origem = origens[p.origem] + ' · ' + p.origem_nome;
            const dado = p.rolagem == null ? '' : ' · 1d' + p.faces + ' → ' + p.rolagem;
            const cena = this.mesa.estado.cenas?.find(c => c.id === p.cena_id)?.nome;
            const resumo = [origem + dado, p.sorteado, horarioNarrativo(p.minuto)];
            if (cena) resumo.push(cena);
            return resumo.join(' · ');
        };
        painel.append(no('p', [
            regioes.get(dados.local_id) ?? 'Sem região definida', horarioNarrativo(dados.minuto), '1d' + dados.faces
        ].join(' · ')));
        const escolherTabela = escolher(tabelas, 'Selecione uma tabela');
        const sortear = executar('Sortear encontro', 'sortear', () => ({ id: sorteio, tabela_id: escolherTabela.value }));
        let sorteio = crypto.randomUUID();
        sortear.disabled = true;
        escolherTabela.addEventListener('change', () => {
            sorteio = crypto.randomUUID();
            sortear.disabled = !escolherTabela.value;
        });
        if (tabelas.length) painel.append(grupo('rpg9-acoes', campo('Tabela da região', escolherTabela), sortear));

        const escolha = escolher(eventos, 'Selecione um evento');
        const escolherEvento = executar('Preparar escolha manual', 'escolher', () => ({ id: manual, evento_id: escolha.value }));
        let manual = crypto.randomUUID();
        escolherEvento.disabled = true;
        escolha.addEventListener('change', () => {
            manual = crypto.randomUUID();
            escolherEvento.disabled = !escolha.value;
        });
        if (eventos.length) painel.append(grupo('rpg9-acoes', campo('Evento preparado', escolha), escolherEvento));

        const tituloPendencias = no('h3', 'Resultados pendentes');
        tituloPendencias.tabIndex = -1;
        tituloPendencias.dataset.encontroPendencias = '';
        painel.append(tituloPendencias);
        if (!dados.propostas.length) painel.append(textoVazio('Nenhum resultado pendente nesta sessão.'));
        for (const proposta of dados.propostas) {
            const item = grupo('rpg9-bloco rpg9-pilha', no('strong', resultado(proposta)));
            const evento = proposta.evento;
            if (evento && evento.nome !== proposta.sorteado) item.append(no('p', 'Escolha do mestre · ' + evento.nome));
            if (evento?.notas) item.append(no('p', evento.notas, 'rpg9-texto'));
            if (evento?.elenco.length) {
                const lista = no('ul');
                for (const integrante of evento.elenco) {
                    lista.append(no('li', (nomes.get(integrante.ficha_id) ?? 'Ficha removida') +
                        (integrante.visivel ? ' · Revelar na confirmação' : ' · Oculto')));
                }
                item.append(lista);
            }
            const acoes = grupo('rpg9-acoes');
            if (evento) acoes.append(botao('Revisar confirmação', () => this.confirmar(proposta), 'rpg9-primario'));
            acoes.append(executar('Ignorar', 'ignorar', () => ({ id: proposta.id })));
            if (proposta.fonte_cena_id) {
                acoes.append(botao('Consultar cena preparada', b => this.mesa.executar(b,
                    () => this.mesa.trocarCena(proposta.fonte_cena_id))));
            }
            item.append(acoes);
            if (eventos.length) {
                const outro = escolher(eventos, 'Selecione outro evento');
                const substituir = executar('Escolher outro evento', 'substituir', () => ({ id: proposta.id, evento_id: outro.value }));
                substituir.disabled = true;
                outro.addEventListener('change', () => { substituir.disabled = !outro.value; });
                item.append(grupo('rpg9-acoes', campo('Substituir resultado', outro), substituir));
            }
            painel.append(item);
        }
        const preparacaoEventos = grupo('rpg9-pilha', grupo('rpg9-acoes', botao('Novo evento preparado', () => this.editarEvento(dados))),
            ...dados.eventos.map(e => grupo('rpg9-linha', no('span', e.nome + (e.ativo ? '' : ' · Inativo')),
                botao('Editar evento', () => this.editarEvento(dados, e)))));
        painel.append(secao('Eventos preparados', preparacaoEventos));
        const preparacaoTabelas = grupo('rpg9-pilha');
        if (dados.regioes.length) preparacaoTabelas.append(grupo('rpg9-acoes', botao('Nova tabela', () => this.editarTabela(dados))));
        else preparacaoTabelas.append(textoVazio('Cadastre uma localidade no Mapa-múndi para criar tabelas por região.'));
        for (const tabela of dados.tabelas) {
            preparacaoTabelas.append(grupo('rpg9-linha',
                no('span', tabela.nome + ' · ' + regioes.get(tabela.local_id) + (tabela.ativa ? '' : ' · Inativa')),
                botao('Editar tabela', () => this.editarTabela(dados, tabela))));
        }
        painel.append(secao('Tabelas de encontros', preparacaoTabelas));
        if (dados.historico.length) {
            const itens = dados.historico.map(p => {
                const estado = p.estado === 'confirmado' ? 'Confirmado' : 'Ignorado';
                const escolha = p.evento && p.evento.nome !== p.sorteado ? ' · Escolha do mestre · ' + p.evento.nome : '';
                return no('p', estado + ' · ' + resultado(p) + escolha);
            });
            painel.append(secao('Histórico reservado', grupo('rpg9-pilha', ...itens)));
        }
        return painel;
    }
}
