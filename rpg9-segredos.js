import { botao, campo, entrada, grupo, no, numero, seletor, seletorAtributo, sinal, textoVazio } from './rpg9-ui.js?v=8';

const metodos = [['percepcao', 'Percepção'], ['conhecimento', 'Conhecimento']];
const tipos = { saida: 'Saída', ponto: 'Ponto de inspeção', objeto: 'Objeto', informacao: 'Informação' };
const nomeMetodo = Object.fromEntries(metodos);
const acoes = (...itens) => grupo('rpg9-acoes', ...itens);
const opcoes = itens => itens.map(item => [item.id, item.nome]);

export function editorSegredo(mesa, regra, obrigatorio = false) {
    const metodo = seletor([
        ...(!regra && !obrigatorio ? [['', 'Sem regra de descoberta']] : []),
        ['manual', 'Revelação manual'], ...metodos
    ], regra?.metodo);
    const publico = seletor([['grupo', 'Grupo'], ['individual', 'Individual']], regra?.publico);
    const atributo = seletorAtributo(regra?.atributo ?? '', true);
    const nd = entrada('number', regra?.nd ?? 10, { min: 1, max: 9999, required: true });
    const cartas = mesa.estado.cartas.filter(c => !c.basica && !c.estrutural);
    const carta = seletor([['', 'Nenhuma'], ...opcoes(cartas)], regra?.carta_id);
    const requisitos = grupo('rpg9-pilha', grupo('rpg9-grade', campo('Atributo da descoberta', atributo), campo('ND da descoberta', nd)),
        campo('Carta ou item para descobrir', carta, 'O personagem deve possuir o item. A descoberta não o consome.'));
    const detalhes = grupo('rpg9-pilha', campo('Público da descoberta', publico,
        'Saídas e objetos de uso compartilhado ficam disponíveis após a revelação ao grupo.'), requisitos);
    function atualizar() {
        detalhes.hidden = !metodo.value;
        requisitos.hidden = !nomeMetodo[metodo.value];
        atributo.disabled = carta.disabled = requisitos.hidden;
        nd.disabled = requisitos.hidden || !atributo.value;
    }
    metodo.onchange = () => {
        if (nomeMetodo[metodo.value] && !atributo.value && !carta.value) atributo.value = metodo.value === 'percepcao' ? 'P' : 'I';
        atualizar();
    };
    atributo.onchange = atualizar;
    atualizar();
    return {
        painel: grupo('rpg9-pilha', campo('Descoberta', metodo), detalhes),
        ler: () => metodo.value ? { metodo: metodo.value, publico: publico.value,
            atributo: atributo.disabled ? null : atributo.value || null, nd: nd.disabled ? null : numero(nd),
            carta_id: carta.disabled ? null : carta.value || null } : null
    };
}

function resultado(r) {
    const estado = r.encontrou ? 'Descoberta registrada.' : 'Nada de novo foi descoberto.';
    const rolagem = r.dado == null ? '' : '1d' + r.faces + ' → ' + r.dado + ' ' + sinal(r.valor) +
        ' (' + r.atributo + ')' + (r.ajuste ? ' ' + sinal(r.ajuste) : '') +
        (r.redutor ? ' ' + sinal(r.redutor) : '') + ' = ' + r.total + '. ';
    return rolagem + (r.parecer || estado);
}

export class SegredosRpg9 {
    constructor(cena) {
        this.cena = cena;
        this.mesa = cena.mesa;
        this.painel = acoes();
        this.painel.hidden = true;
        this.painel.append(...this.acoesDeBusca(), botao('Descobertas', () => this.descobertas()));
        this.editar = botao('Segredos da cena', () => this.configurar());
        this.editar.hidden = true;
    }

    get estado() { return this.cena.estado?.segredos; }

    regra(id) { return this.estado?.elementos.find(k => k.id === id); }

    atualizar() {
        const { estado, cenaId } = this.mesa;
        const cena = estado.cenas?.find(c => c.id === cenaId);
        const vigente = cena && cena.sessao_id === (estado.sessao_ativa_id ?? null);
        this.editar.hidden = !this.estado || !estado.mestre || !vigente || cena.estado === 'encerrada';
        this.painel.hidden = !this.estado || !vigente || cena.estado !== 'aberta' || estado.pode_agir_cena === false;
    }

    fichas(controle = false) {
        const { estado } = this.mesa;
        return estado.fichas.filter(f => f.na_cena === true &&
            ((f.tipo === 'npc' && estado.mestre) || (f.tipo === 'jogador' && f.formacao_confirmada &&
                (estado.mestre && (!controle || this.mesa.hibrido49) || f.dono_id === estado.eu))));
    }

    acoesDeBusca() {
        return [
            botao('Procurar', () => this.abrirBusca('percepcao')),
            botao('Investigar', () => this.abrirBusca('conhecimento'))
        ];
    }

    async enviar(dados, cena = this.mesa.cenaId) {
        if (!cena || this.mesa.trocaPendente || cena !== this.mesa.cenaId) throw new Error('A cena mudou.');
        await this.mesa.rpc('rpg9_investigar', dados);
        await this.mesa.atualizar();
        if (this.cena.ativo) await this.cena.carregando;
    }

    abrirBusca(metodo) {
        const mesa = this.mesa;
        const cena = mesa.cenaId;
        const contexto = this.cena.ativo ? this.estado : mesa.estado.investigacao;
        if (!contexto) return;
        const fichas = this.fichas(true).filter(f => !f.condicao?.fora);
        const titulo = metodo === 'percepcao' ? 'Procurar na cena' : 'Investigar a cena';
        if (!fichas.length) {
            mesa.abrirDialogo(titulo, textoVazio('Escolha uma cena com um personagem seu em jogo.'));
            return;
        }
        const ativo = mesa.barraCombate?.dataset.ficha;
        const ficha = seletor(opcoes(fichas), fichas.some(f=>f.id===ativo) ? ativo : undefined);
        const proposta = entrada('textarea', '', { rows: 3, maxLength: 500 });
        const id = crypto.randomUUID();
        mesa.abrirFormulario(titulo, [
            campo('Personagem', ficha),
            campo('Como pretende agir? (opcional)', proposta,
                'Uma descrição envia a tentativa ao mestre. Deixe em branco para fazer uma busca geral.')
        ], 'Confirmar tentativa', () => this.enviar({
            acao: proposta.value.trim() ? 'propor' : 'buscar', id, ficha_id: ficha.value, metodo,
            proposta: proposta.value, origem: contexto.origem, em_exploracao: contexto.em_exploracao
        }, cena));
    }

    descobertas() {
        const itens = this.estado?.elementos.filter(k => k.tipo === 'informacao' &&
            (!this.mesa.estado.mestre || k.grupo || k.fichas.length)) ?? [];
        const nomes = new Map(this.fichas().map(f => [f.id, f.nome]));
        const painel = grupo('rpg9-pilha', ...itens.map(k => grupo('rpg9-bloco rpg9-pilha',
            no('strong', k.nome), no('small', k.grupo ? 'Compartilhada com o grupo' :
                'Individual · ' + k.fichas.map(id => nomes.get(id)).filter(Boolean).join(', ')),
            no('p', k.descricao, 'rpg9-texto'))));
        if (!itens.length) painel.append(textoVazio('Nenhuma informação descoberta aqui.'));
        this.mesa.abrirDialogo('Descobertas', painel);
    }

    noChat(destino, consulta) {
        const { mesa } = this;
        const dados = !consulta && mesa.cenaId && mesa.estado.investigacao;
        destino.hidden = !dados;
        if (!dados) {
            destino.replaceChildren();
            this.assinaturasChat?.delete(destino);
            return;
        }
        const assinatura = JSON.stringify([mesa.cenaId, mesa.estado.mestre, mesa.hibrido49, dados.investigacoes]);
        // A direção do mestre e o chat são destinos independentes da mesma projeção.
        this.assinaturasChat ??= new WeakMap();
        if (assinatura === this.assinaturasChat.get(destino)) return;
        this.assinaturasChat.set(destino, assinatura);
        const historico = no('details');
        historico.open = destino.querySelector('details')?.open ?? false;
        const pendentes = dados.investigacoes.filter(h => h.estado === 'teste' || h.estado === 'proposta');
        const concluidas = dados.investigacoes.filter(h => h.resultado);
        historico.append(no('summary', 'Histórico reservado de investigações'));
        for (const h of concluidas) historico.append(no('p', h.personagem + ' · ' + resultado(h.resultado)));
        const itens = [acoes(...this.acoesDeBusca())];
        for (const h of pendentes) {
            const linha = grupo('rpg9-bloco rpg9-pilha', no('strong', h.personagem + ' · ' + nomeMetodo[h.metodo]));
            if (h.estado === 'teste') {
                linha.append(no('p', 'Teste de investigação · 1d' + h.faces + ' + ' + h.atributo));
                if (h.pode_rolar || (mesa.estado.mestre && mesa.hibrido49)) linha.append(this.comando('Realizar teste de investigação', { acao: 'rolar', id: h.id }));
            } else {
                linha.append(no('p', h.proposta, 'rpg9-texto'));
                if (mesa.estado.mestre) linha.append(botao('Arbitrar tentativa', b => mesa.executar(b, async () => {
                    const cena = mesa.cenaId;
                    const estado = await mesa.rpc('rpg9_cena');
                    if (cena === mesa.cenaId && !mesa.trocaPendente) this.arbitrar(h, estado.segredos.elementos);
                })));
                else linha.append(no('small', 'Aguardando o mestre.'));
            }
            if (mesa.estado.mestre) linha.append(this.comando('Encerrar tentativa', { acao: 'encerrar', id: h.id }));
            itens.push(linha);
        }
        if (concluidas.length) itens.push(historico);
        destino.replaceChildren(...itens);
    }

    comando(rotulo, dados) {
        const cena = this.mesa.cenaId;
        return botao(rotulo, b => this.mesa.executar(b, () => this.enviar(dados, cena)));
    }

    configurar() {
        const painel = grupo('rpg9-pilha', acoes(botao('Nova informação oculta', () => this.editarRegra())));
        const nomes = new Map(this.fichas().map(f => [f.id, f.nome]));
        const ambientes = new Map((this.cena.estado?.exploracao?.ambientes ?? []).map(a => [a.id, a.nome]));
        const { elementos = [], investigacoes = [] } = this.estado ?? {};
        for (const k of elementos) {
            const lugar = ambientes.get(k.ambiente_id);
            const leitores = k.fichas.map(id => nomes.get(id)).filter(Boolean);
            const estado = k.grupo ? 'Revelado ao grupo' : leitores.length ? 'Individual · ' + leitores.join(', ') : 'Oculto';
            const botoes = acoes(botao('Editar regra', () => this.editarRegra(k)));
            const cena = this.mesa.estado.cenas?.find(c => c.id === this.mesa.cenaId);
            if (cena?.estado === 'aberta' && !k.grupo) {
                botoes.append(botao('Solicitar teste', () => this.dirigir([k])),
                    botao('Revelar a um personagem', () => this.revelar(k, false)),
                    botao(k.fichas.length ? 'Compartilhar com o grupo' : 'Revelar ao grupo', () => this.revelar(k, true)));
            }
            painel.append(grupo('rpg9-bloco rpg9-pilha', no('strong', tipos[k.tipo] + ' · ' + k.nome),
                no('small', [lugar, estado, nomeMetodo[k.metodo] ?? 'Manual'].filter(Boolean).join(' · ')), botoes));
        }
        if (!elementos.length) painel.append(textoVazio('Configure uma regra ao salvar uma saída, ponto de inspeção ou objeto.'));
        for (const h of investigacoes.filter(h => h.estado === 'proposta')) {
            painel.append(grupo('rpg9-bloco rpg9-pilha', no('strong', h.personagem + ' · ' + nomeMetodo[h.metodo]),
                no('p', h.proposta, 'rpg9-texto'), botao('Arbitrar tentativa', () => this.arbitrar(h, elementos))));
        }
        const detalhes = investigacoes.filter(h => h.avaliacoes?.length || h.nd && h.resultado);
        if (detalhes.length) {
            const lista = no('details');
            lista.append(no('summary', 'Resultados para o mestre'));
            const nomesSegredos = new Map(elementos.map(k => [k.id, k.nome]));
            for (const h of detalhes) {
                const avaliacoes = h.avaliacoes ?? [{ segredo_id: h.segredo_id, nd: h.nd, rolagem: h.resultado,
                    sucesso: h.resultado.total >= h.nd }];
                for (const a of avaliacoes) {
                    const teste = a.rolagem ? ' · Total ' + a.rolagem.total + ' / ND ' + a.nd : '';
                    lista.append(no('p', h.personagem + ' · ' + (nomesSegredos.get(a.segredo_id) ?? 'Elemento removido') +
                        teste + (a.sucesso ? ' · Sucesso' : ' · Falha')));
                }
            }
            painel.append(lista);
        }
        this.mesa.abrirDialogo('Segredos da cena', painel);
    }

    editarRegra(k) {
        const id = k?.id ?? crypto.randomUUID();
        const cena = this.mesa.cenaId;
        const editor = editorSegredo(this.mesa, k, true);
        const campos = [editor.painel];
        let ler = () => ({});
        if (!k || k.tipo === 'informacao') {
            const nome = entrada('text', k?.nome, { required: true, maxLength: 90 });
            const descricao = entrada('textarea', k?.descricao, { required: true, maxLength: 3000, rows: 4 });
            const ambiente = seletor([['', 'Cena inteira'], ...opcoes(this.cena.estado?.exploracao?.ambientes ?? [])], k?.ambiente_id);
            campos.unshift(campo('Título da informação', nome), campo('Informação descoberta', descricao), campo('Local da informação', ambiente));
            ler = () => ({ nome: nome.value, descricao: descricao.value, ambiente_id: ambiente.value || null });
        }
        this.mesa.abrirFormulario(k ? 'Editar · ' + k.nome : 'Nova informação oculta', campos, 'Salvar segredo',
            () => this.enviar({ acao: k ? 'atualizar_regra' : 'salvar_informacao', id, segredo_id: k?.id, ...editor.ler(), ...ler() }, cena));
    }

    revelar(k, grupoTodo) {
        const cena = this.mesa.cenaId;
        const fichas=this.fichas();
        const ficha = seletor([['','Escolha quem recebe'],...fichas.map(f=>[f.id,f.nome+(f.dono_id?' · '+this.mesa.nomeJogador(f.dono_id):' · NPC')])]);
        ficha.required = true;
        const pedido=crypto.randomUUID();
        const texto = grupoTodo ? 'Revelar ao grupo' : 'Revelar a um personagem';
        const campos = [no('strong', k.nome),no('p',k.descricao || 'Elemento de cenário','rpg9-texto'),
            no('small',grupoTodo?'Todos do grupo poderão consultar a descoberta.':'Descoberta individual da ficha selecionada. O mestre conserva acesso.')];
        if (!grupoTodo) campos.push(campo('Personagem', ficha));
        this.mesa.abrirFormulario(texto, campos, 'Confirmar revelação', () => {
            const atual=this.regra(k.id);
            if (!this.mesa.estado.mestre || !atual || atual.revisao!==k.revisao || atual.grupo ||
                (!grupoTodo && !this.fichas().some(f=>f.id===ficha.value))) throw Error('Revise a descoberta e o destinatário.');
            return this.enviar({acao:grupoTodo?'revelar_grupo':'revelar_ficha',id:pedido,segredo_id:k.id,
                ficha_id:grupoTodo?null:ficha.value}, cena);
        });
    }

    dirigir(elementos, proposta) {
        if (!elementos.length) return;
        const cena = this.mesa.cenaId;
        const segredo = seletor(opcoes(elementos));
        const ficha = seletor(opcoes(this.fichas()), proposta?.ficha_id);
        ficha.required = true;
        ficha.disabled = Boolean(proposta);
        const metodo = seletor(metodos);
        const atributo = seletorAtributo('P');
        const nd = entrada('number', 10, { required: true, min: 1, max: 9999 });
        const preencher = () => {
            const k = elementos.find(item => item.id === segredo.value);
            metodo.value = proposta?.metodo ?? (nomeMetodo[k.metodo] ? k.metodo : 'percepcao');
            atributo.value = k.atributo ?? (metodo.value === 'percepcao' ? 'P' : 'I');
            nd.value = k.nd ?? 10;
        };
        segredo.onchange = preencher;
        preencher();
        const id = crypto.randomUUID();
        this.mesa.abrirFormulario('Solicitar teste de investigação', [campo('Elemento oculto', segredo),
            campo('Personagem', ficha), campo('Forma de investigar', metodo),
            grupo('rpg9-grade', campo('Atributo do teste', atributo), campo('ND do teste (reservada)', nd))
        ], 'Liberar teste no chat', () => this.enviar({ acao: 'dirigir', id, segredo_id: segredo.value,
            ficha_id: ficha.value, proposta_id: proposta?.id, metodo: metodo.value, atributo: atributo.value, nd: numero(nd) }, cena));
    }

    arbitrar(h, elementos) {
        const cena = this.mesa.cenaId;
        const candidatos = elementos.filter(k => !k.grupo);
        const segredo = seletor([['', 'Nenhum'], ...opcoes(candidatos)]);
        const parecer = entrada('textarea', '', { rows: 3, maxLength: 500 });
        const campos = [no('p', h.proposta, 'rpg9-texto')];
        if (candidatos.length) campos.push(botao('Solicitar teste direcionado', () => this.dirigir(candidatos, h)));
        campos.push(campo('Revelar elemento (opcional)', segredo, 'Usa o público configurado para o elemento.'),
            campo('Resposta reservada ao personagem', parecer));
        this.mesa.abrirFormulario('Arbitrar tentativa', campos, 'Concluir tentativa', () => this.enviar({
            acao: 'arbitrar', id: h.id, segredo_id: segredo.value || null, proposta: parecer.value
        }, cena));
    }
}
