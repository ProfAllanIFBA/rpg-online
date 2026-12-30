import { editorDeAjustes } from './rpg9-efeitos.js?v=14';
import { botao, campo, entrada, grupo, marcar, no, numero, seletor, seletorAtributo, textoVazio } from './rpg9-ui.js?v=8';

const situacoes = {
    rascunho: 'Rascunho', aberto: 'Aberto', proposta: 'Aguarda o mestre',
    teste: 'Aguarda teste', resolvido: 'Resolvido', encerrado: 'Encerrado', arquivado: 'Arquivado'
};

import { mostrarAvatar } from './rpg9-midia.js?v=5';

function editorDoDesfecho(rotulo, dados = {}) {
    const painel = no('details', null, 'rpg9-categoria');
    const narrativa = entrada('textarea', dados.narrativa, { maxLength: 400, rows: 2 });
    const duracao = entrada('number', dados.duracao, { min: 1, max: 9999, placeholder: 'Até encerrar' });
    const publico = marcar('Revelar o desfecho', 'publico', dados.publico ?? true);
    const ajuste = editorDeAjustes();
    ajuste.preencher(dados.ajustes ?? {});
    painel.append(no('summary', rotulo), campo('Narração', narrativa), publico,
        campo('Duração em turnos', duracao, 'Use com ajustes ativos ou recorrentes.'), ajuste.painel);
    return {
        painel,
        mostrar(visivel) {
            painel.hidden = !visivel;
            for (const controle of painel.querySelectorAll('input, select, textarea, button')) {
                controle.disabled = !visivel;
            }
        },
        ler: () => painel.hidden ? { publico: false } : {
            narrativa: narrativa.value, publico: publico.firstElementChild.checked,
            ajustes: ajuste.ler(), duracao: numero(duracao)
        }
    };
}

function editorDoTeste(dados = {}) {
    const atributo = seletorAtributo(dados.atributo ?? 'C');
    const nd = entrada('number', dados.nd ?? 12, { required: true, min: 1, max: 9999 });
    const sigilo = marcar('Reservar ND ao mestre', 'nd', dados.nd_reservada ?? true);
    const painel = grupo('rpg9-grade', campo('Atributo', atributo), campo('ND', nd), sigilo);
    return {
        painel,
        mostrar(visivel) {
            painel.hidden = !visivel;
            atributo.disabled = nd.disabled = !visivel;
        },
        ler() {
            return { atributo: nd.disabled ? null : atributo.value, nd: nd.disabled ? null : numero(nd),
                nd_reservada: sigilo.firstElementChild.checked };
        }
    };
}

function editorDaOpcao(dados, itens, remover) {
    const painel = no('fieldset', null, 'rpg9-bloco rpg9-pilha');
    const nome = entrada('text', dados.nome, { required: true, maxLength: 80 });
    const requisito = entrada('text', dados.requisito, { maxLength: 240 });
    const carta = seletor([['', 'Nenhum'], ...itens], dados.carta_id ?? '');
    const pa = entrada('number', dados.pa ?? 0, { required: true, min: 0, max: 9999 });
    const visivel = marcar('Revelar esta opção', 'visivel', dados.visivel ?? true);
    const modo = seletor([['direto', 'Direta'], ['teste', 'Teste direcionado']], dados.atributo ? 'teste' : 'direto');
    const teste = editorDoTeste(dados);
    const sucesso = editorDoDesfecho('Consequência de sucesso', dados.sucesso);
    const falha = editorDoDesfecho('Consequência de falha', dados.falha);
    const atualizar = () => {
        teste.mostrar(modo.value === 'teste');
        falha.mostrar(modo.value === 'teste');
    };
    modo.addEventListener('change', atualizar);
    atualizar();
    painel.append(no('legend', 'Opção preparada'),
        campo('Nome da opção', nome), campo('Requisitos conhecidos', requisito, 'Texto apresentado ao jogador.'),
        grupo('rpg9-grade', campo('Carta ou item exigido', carta), campo('Custo fixo em PA', pa), campo('Resolução', modo)),
        visivel, teste.painel, sucesso.painel, falha.painel,
        botao('Remover opção', () => remover()));
    return {
        painel,
        ler: () => ({
            id: dados.id, nome: nome.value, requisito: requisito.value, carta_id: carta.value || null,
            pa: numero(pa), visivel: visivel.firstElementChild.checked, ...teste.ler(),
            sucesso: sucesso.ler(), falha: falha.ler()
        })
    };
}

export class DialogosRpg9 {
    constructor(cena) {
        this.cena = cena;
        this.mesa = cena.mesa;
        this.painel = no('section', null, 'rpg9-pilha');
        this.painel.setAttribute('aria-label', 'Diálogos');
        this.painel.hidden = true;
    }

    contexto() {
        const { cenaId, estado } = this.mesa;
        const cena = estado.cenas?.find(c => c.id === cenaId);
        return { cena_id: cenaId, sessao_id: cena?.sessao_id ?? null };
    }

    async operar(acao, dados) {
        if (dados.cena_id !== this.mesa.cenaId) throw new Error('A cena mudou. Abra o diálogo novamente.');
        await this.mesa.operar(acao, dados);
        await this.cena.carregar(true);
    }

    editar(dialogo) {
        const { mesa } = this;
        const local = this.contexto();
        const npcs = mesa.estado.fichas.filter(f => f.tipo === 'npc' && f.na_cena !== false);
        if (!npcs.length) return mesa.informar('Inclua um NPC no elenco para preparar o diálogo.', 'acao');
        const npc = seletor(npcs.map(f => [f.id, f.nome]), dialogo?.npc_id ?? npcs[0].id);
        npc.required = true;
        const enunciado = entrada('textarea', dialogo?.enunciado, { rows: 3, required: true, maxLength: 2000 });
        const cartas = mesa.estado.cartas.filter(c => !c.basica && !c.estrutural).map(c => [c.id, c.nome]);
        const lista = grupo('rpg9-pilha');
        const opcoes = new Map();
        const adicionar = botao('Adicionar opção', () => inserir({ id: crypto.randomUUID() }));
        function inserir(dados) {
            const opcao = editorDaOpcao(dados, cartas, () => {
                opcao.painel.remove();
                opcoes.delete(dados.id);
                adicionar.disabled = false;
            });
            opcoes.set(dados.id, opcao);
            lista.append(opcao.painel);
            adicionar.disabled = opcoes.size >= 12;
        }
        for (const o of dialogo?.opcoes ?? []) inserir(o);
        const id = dialogo?.id ?? crypto.randomUUID();
        mesa.abrirFormulario(dialogo ? 'Editar diálogo' : 'Preparar diálogo', [
            campo('NPC do diálogo', npc), campo('Enunciado', enunciado), lista, adicionar
        ], 'Salvar diálogo', () => this.operar('salvar_dialogo', {
            ...local, id, revisao: dialogo?.revisao, npc_id: npc.value, enunciado: enunciado.value,
            opcoes: [...opcoes.values()].map(o => o.ler())
        }));
    }

    propor(dados, ficha) {
        const proposta = entrada('textarea', '', { rows: 3, maxLength: 1000, required: true });
        this.mesa.abrirFormulario('Propor ação livre', [campo('O que seu personagem tenta fazer?', proposta,
            'O mestre recebe a proposta e decide como resolvê-la.')], 'Enviar proposta',
        () => this.operar('propor_dialogo', { ...dados, ficha_id: ficha, proposta: proposta.value }));
    }

    arbitrar(dados, dialogo) {
        const modo = seletor([['sucesso', 'Resolver narrativamente · sucesso'],
            ['falha', 'Resolver narrativamente · falha'], ['teste', 'Pedir um teste']]);
        const teste = editorDoTeste();
        const sucesso = editorDoDesfecho('Consequência de sucesso');
        const falha = editorDoDesfecho('Consequência de falha');
        const atualizar = () => {
            teste.mostrar(modo.value === 'teste');
            sucesso.mostrar(modo.value !== 'falha');
            falha.mostrar(modo.value !== 'sucesso');
        };
        modo.addEventListener('change', atualizar);
        atualizar();
        this.mesa.abrirFormulario('Arbitrar ação livre', [
            no('p', dialogo.personagem), no('p', dialogo.proposta, 'rpg9-texto'),
            campo('Resolução', modo), teste.painel, sucesso.painel, falha.painel
        ], 'Confirmar arbitragem', () => this.operar('arbitrar_dialogo', {
            ...dados, modo: modo.value, ...teste.ler(), sucesso: sucesso.ler(), falha: falha.ler()
        }));
    }

    apresentar(dialogo, local, fichas, mestre, cenaAberta, editavel) {
        const { mesa } = this;
        const dados = { ...local, id: dialogo.id, revisao: dialogo.revisao };
        const acao = (rotulo, pedido, parametros = () => dados) =>
            botao(rotulo, b => mesa.executar(b, () => this.operar(pedido, parametros())));
        const item = no('details', null, 'rpg9-bloco');
        item.open = ['aberto', 'proposta', 'teste'].includes(dialogo.estado);
        item.dataset.dialogo = dialogo.id;
        const resumo = no('summary', dialogo.interlocutor + ' · ' + situacoes[dialogo.estado]);
        const corpo = grupo('rpg9-pilha', no('p', dialogo.enunciado, 'rpg9-texto'));
        const acoes = grupo('rpg9-acoes');
        if (mestre && ['rascunho','aberto','proposta','teste'].includes(dialogo.estado)) {
            const npc=mesa.estado.fichas.find(f=>f.id===dialogo.npc_id);
            if (npc) corpo.prepend(grupo('rpg9-linha',mostrarAvatar(mesa.midias,npc.nome,npc.avatar_ficha),no('strong',dialogo.interlocutor)));
            const privado=no('details',null,'u07-detalhe');
            privado.append(no('summary','Só mestre · alternativas e consequências'));
            for (const o of dialogo.opcoes) {
                const linhas=[o.visivel===false?'Reservada':'Pública',o.nome,o.requisito,o.atributo && '1d + '+o.atributo+' · ND '+o.nd,o.pa+' PA'];
                privado.append(no('p',linhas.filter(Boolean).join(' · ')));
                for (const [k,t] of [['sucesso','Sucesso'],['falha','Falha']]) {
                    const r=o[k];
                    if (!r) continue;
                    const ajustes=Object.entries(r.ajustes??{}).map(([a,v])=>a+' '+v).join(', ');
                    if (r.narrativa || ajustes) privado.append(no('p',[t,r.publico?'Público':'Reservado',r.narrativa,ajustes].filter(Boolean).join(' · ')));
                }
            }
            corpo.append(privado);
            if (dialogo.estado==='rascunho') corpo.append(no('small','Ao liberar, a fala e as opções públicas ficam disponíveis na cena.'));
            if (cenaAberta && mesa.sistema?.abrirFluxos) acoes.append(botao('Eventos relacionados',b=>mesa.executar(b,
                ()=>mesa.sistema.abrirFluxos(mesa,{conducao:true,origem:'dialogo:'+dialogo.id}))));
        }
        if (mestre && editavel && ['rascunho','aberto'].includes(dialogo.estado)) {
            acoes.append(botao('Editar diálogo', () => this.editar(dialogo)));
        }
        if (mestre && cenaAberta && dialogo.estado === 'rascunho') {
            acoes.append(acao('Liberar diálogo', 'liberar_dialogo'));
        }
        if (mestre && ((editavel && dialogo.estado === 'rascunho') ||
            (cenaAberta && ['aberto', 'proposta'].includes(dialogo.estado)))) {
            acoes.append(acao(dialogo.estado === 'rascunho' ? 'Arquivar rascunho' : 'Encerrar diálogo', 'encerrar_dialogo'));
        }
        if (dialogo.estado === 'aberto') {
            const ficha = fichas.length ? seletor(fichas.map(f => [f.id, f.nome])) : null;
            if (ficha) corpo.append(campo('Quem responde', ficha));
            else if (cenaAberta) corpo.append(textoVazio('É necessária uma ficha disponível no elenco para responder.'));
            for (const opcao of dialogo.opcoes) {
                const itemExigido = opcao.item ?? mesa.estado.cartas.find(c => c.id === opcao.carta_id)?.nome;
                const nd = opcao.nd == null ? 'ND reservada' : 'ND ' + opcao.nd;
                const detalhes = [
                    mesa.estado.turnos_ativos === false && opcao.pa ? 'PA pausado' : opcao.pa + ' PA',
                    opcao.atributo && '1d + ' + opcao.atributo + ' · ' + nd,
                    itemExigido && 'Exige ' + itemExigido, opcao.requisito,
                    mestre && opcao.visivel === false && 'Opção reservada',
                    mestre && opcao.atributo && opcao.nd_reservada && 'ND reservada'
                ].filter(Boolean).join(' · ');
                const escolha = grupo('rpg9-bloco rpg9-pilha', no('strong', opcao.nome), no('small', detalhes));
                if (ficha) escolha.append(acao('Escolher ' + opcao.nome, 'escolher_dialogo', () =>
                    ({ ...dados, ficha_id: ficha.value, opcao_id: opcao.id })));
                corpo.append(escolha);
            }
            if (ficha) acoes.append(botao('Propor ação livre', () => this.propor(dados, ficha.value), 'rpg9-primario'));
        }
        if (dialogo.proposta) corpo.append(no('p', dialogo.personagem + ' propôs: ' + dialogo.proposta, 'rpg9-texto'));
        if (mestre && cenaAberta && dialogo.estado === 'proposta') {
            acoes.append(botao('Arbitrar ação livre', () => this.arbitrar(dados, dialogo), 'rpg9-primario'),
                acao('Reabrir opções', 'devolver_dialogo'));
        }
        if (dialogo.estado === 'teste') {
            const teste = dialogo.teste;
            if (teste) {
                const nd = teste.nd == null ? 'ND reservada' : 'ND ' + teste.nd;
                corpo.append(no('p', teste.ficha + ' · 1d (d' + teste.faces + ') + ' + teste.atributo + ' · ' + nd));
                const parametros = () => ({ ...local, id: teste.id });
                if (cenaAberta && teste.pode_rolar) acoes.append(acao('Rolar teste do diálogo', 'rolar_teste_direcionado', parametros));
                if (cenaAberta && mestre) acoes.append(acao('Cancelar teste', 'cancelar_teste_direcionado', parametros));
            } else corpo.append(textoVazio('Aguardando a rolagem do personagem selecionado.'));
        }
        if (dialogo.resultado) {
            corpo.append(no('p', dialogo.resultado.relato, 'rpg9-texto'));
            if (dialogo.resultado.reservado?.narrativa) {
                corpo.append(no('p', 'Desfecho reservado: ' + dialogo.resultado.reservado.narrativa, 'rpg9-texto'));
            }
        }
        if (acoes.childElementCount) corpo.append(acoes);
        item.append(resumo, corpo);
        return item;
    }

    atualizar() {
        const { estado, cenaId, sessaoConsultada } = this.mesa;
        const cena = estado.cenas?.find(c => c.id === cenaId);
        const dialogos = this.cena.estado?.dialogos;
        const mestre = estado.mestre;
        const cenaAberta = cena?.estado === 'aberta' && cena.sessao_id === (estado.sessao_ativa_id ?? null)
            && sessaoConsultada === undefined;
        const editavel = mestre && (cenaAberta || cena?.estado === 'preparada');
        const fichas = cenaAberta ? estado.fichas.filter(f => f.na_cena !== false && !f.condicao?.fora
            && ((f.tipo === 'npc' && mestre) || (f.tipo === 'jogador' && f.formacao_confirmada && f.dono_id === estado.eu))) : [];
        const visiveis = dialogos?.filter(d => d.estado !== 'arquivado');
        this.painel.hidden = !cena || !dialogos || (!editavel && !visiveis.length);
        const assinatura = JSON.stringify([cenaId, mestre, cenaAberta, editavel, estado.turnos_ativos,
            fichas.map(f => [f.id, f.nome]), visiveis]);
        if (assinatura === this.assinatura) return;
        this.assinatura = assinatura;
        if (this.painel.hidden) {
            this.painel.replaceChildren();
            return;
        }
        const anterior = new Map([...this.painel.querySelectorAll('[data-dialogo]')].map(e => [e.dataset.dialogo, e]));
        const cabecalho = grupo('rpg9-linha', no('h3', 'Diálogos'));
        if (editavel) cabecalho.append(botao('Preparar diálogo', () => this.editar(), 'rpg9-primario'));
        const local = this.contexto();
        this.painel.replaceChildren(cabecalho, ...visiveis.map(d => {
            const item = this.apresentar(d, local, fichas, mestre, cenaAberta, editavel);
            const previo = anterior.get(d.id);
            if (previo && previo.firstElementChild.textContent === item.firstElementChild.textContent) item.open = previo.open;
            return item;
        }));
    }
}
