import { abrirDadoFisico } from './rpg9-dado-fisico.js?v=1';
import { iniciarResistencia, controlesDaTentativa } from './rpg9-resistencia.js?v=20';
import { motivoRestricao } from './rpg9-condicoes.js?v=7';
import { atributos, botao, campo, entrada, grupo, marcar, no, numero, seletor, sinal, textoVazio } from './rpg9-ui.js?v=8';
import { editorDeAjustes } from './rpg9-efeitos.js?v=14';

function contexto(mesa) {
    return { cena_id: mesa.cenaId, sessao_id: mesa.estado.sessao_ativa_id ?? null };
}

function descricao(tarefa) {
    const regra = tarefa.teste_direcionado ?? tarefa;
    const notacao = tarefa.faces_dado ? '1d (d' + tarefa.faces_dado + ')' : '1d';
    return notacao + ' + ' + regra.atributo + (regra.bonus ? ' ' + sinal(regra.bonus) : '') + ' ≥ ' + tarefa.nd;
}

export function testeDirecionadoPendente(estado) {
    return !estado.mestre && estado.testes_pendentes?.some(t => t.pode_rolar);
}

function selecaoDeAlvos(mesa) {
    const fichas = mesa.estado.fichas.filter(f => f.na_cena !== false
        && (f.tipo === 'npc' || (f.tipo === 'jogador' && f.formacao_confirmada && mesa.estado.jogadores.some(j => j.id === f.dono_id))));
    const lista = no('fieldset', null, 'rpg9-fichas-destino');
    lista.append(no('legend', 'Quem faz o teste'));
    if (!fichas.length) lista.append(textoVazio('Adicione NPCs ou personagens com a formação confirmada à cena.'));
    for (const f of fichas) lista.append(marcar(f.nome + (f.tipo === 'npc' ? ' · NPC' : ''), f.id, false));
    const todos = botao('Marcar todos', () => lista.querySelectorAll('input').forEach(i => { i.checked = true; }));
    todos.disabled = !fichas.length;
    return {
        campos: [lista, todos],
        ler() {
            const ids = [...lista.querySelectorAll('input:checked')].map(i => i.value);
            if (!ids.length) throw new Error('Selecione pelo menos um personagem ou NPC.');
            return ids;
        }
    };
}

export function abrirTesteDirecionado(mesa, alvo, enviarIntervencao) {
    const ficha = alvo && mesa.estado.fichas.find(f=>f.id===alvo && f.na_cena);
    if (alvo && !ficha) return;
    editarTeste(mesa, null, ficha ? { campos:[no('strong','Alvo · '+ficha.nome)], ler:()=>[alvo] } : selecaoDeAlvos(mesa), enviarIntervencao);
}

function editarTeste(mesa, tarefa, alvos, enviarIntervencao) {
    const regra = tarefa?.teste_direcionado ?? {};
    const titulo = entrada('text', tarefa?.titulo, { required: true, maxLength: 200 });
    const instrucao = entrada('textarea', regra.instrucao, { maxLength: 1000, rows: 2 });
    const atributo = seletor(atributos, regra.atributo ?? 'F');
    const nd = entrada('number', tarefa?.nd ?? 13, { required: true, min: 1, max: 9999 });
    const bonus = entrada('number', regra.bonus, { min: -9999, max: 9999, placeholder: '0' });
    const sucesso = entrada('textarea', regra.sucesso, { maxLength: 400, rows: 2 });
    const narrativa = entrada('textarea', regra.narrativa, { maxLength: 400, rows: 2 });
    const duracao = entrada('number', regra.duracao, { min: 1, max: 9999, placeholder: 'Até encerrar' });
    const ajuste = editorDeAjustes();
    ajuste.preencher(regra.ajustes ?? {});
    const falha = no('details', null, 'rpg9-categoria');
    falha.open = Boolean(regra.narrativa || Object.keys(regra.ajustes ?? {}).length);
    falha.append(no('summary', 'Consequência da falha (opcional)'), campo('O que acontece', narrativa),
        campo('Duração em turnos', duracao, 'Para ajustes enquanto ativos ou a cada avanço de turno.'),
        ajuste.painel);
    const local = contexto(mesa);
    const lote = alvos ? crypto.randomUUID() : null;
    const cabecalho = alvos ? 'Enviar teste ao chat' : tarefa ? 'Editar teste direcionado' : 'Preparar teste direcionado';
    mesa.abrirFormulario(cabecalho, [
        campo('Nome do teste', titulo), campo('Instrução (opcional)', instrucao),
        grupo('rpg9-grade', campo('Atributo', atributo), campo('ND', nd), campo('Bônus do teste', bonus)),
        ...(alvos?.campos ?? []), campo('Mensagem em caso de sucesso (opcional)', sucesso), falha
    ], alvos ? 'Enviar ao chat' : 'Salvar teste', () => {
        const teste = {
            titulo: titulo.value, instrucao: instrucao.value, atributo: atributo.value, nd: numero(nd),
            bonus: numero(bonus), sucesso: sucesso.value, narrativa: narrativa.value,
            duracao: numero(duracao), ajustes: ajuste.ler()
        };
        if (enviarIntervencao) return enviarIntervencao(teste);
        return alvos
            ? mesa.operar('liberar_teste_direcionado', { ...local, teste, fichas: alvos.ler(), lote })
            : mesa.operar('salvar_teste_direcionado', { ...teste, id: tarefa?.id });
    });
}

function liberarTeste(mesa, tarefa) {
    const local = contexto(mesa);
    const alvos = selecaoDeAlvos(mesa);
    const lote = crypto.randomUUID();
    mesa.abrirFormulario(tarefa.titulo, [no('p', descricao(tarefa)),
        ...[tarefa.teste_direcionado.instrucao].filter(Boolean).map(texto => no('p', texto, 'rpg9-texto')),
        ...alvos.campos], 'Enviar ao chat', () => mesa.operar('liberar_teste_direcionado', {
        ...local, tarefa_id: tarefa.id, fichas: alvos.ler(), lote
    }));
}

export function precisaAbrirCenaDoTeste(mesa) {
    return !mesa.cenaId && mesa.estado.cenas?.some(c => c.estado === 'aberta'
        && c.sessao_id === (mesa.estado.sessao_ativa_id ?? null));
}

export function catalogoTestesDirecionados(mesa) {
    const tarefas = mesa.estado.tarefas.filter(t => t.teste_direcionado);
    const secao = grupo('rpg9-pilha', grupo('rpg9-linha', no('h3', 'Testes direcionados'),
        botao('Preparar teste direcionado', () => editarTeste(mesa), 'rpg9-primario')));
    const semCena = precisaAbrirCenaDoTeste(mesa);
    if (semCena) secao.append(no('p', 'Para liberar um teste, abra a cena dos participantes.'));
    for (const tarefa of tarefas) {
        const liberar = botao('Escolher participantes', () => liberarTeste(mesa, tarefa));
        liberar.disabled = semCena || mesa.estado.pode_agir_cena === false;
        const botoes = grupo('rpg9-acoes', liberar, botao('Editar teste', () => editarTeste(mesa, tarefa)));
        secao.append(grupo('rpg9-bloco', no('strong', tarefa.titulo), no('small', descricao(tarefa)), botoes));
    }
    return secao;
}

export function testesNoChat(mesa, destino, consulta, pendentes = mesa.estado.testes_pendentes ?? []) {
    destino.hidden = consulta || !pendentes.length;
    if (destino.hidden) {
        destino.replaceChildren();
        return;
    }
    const aviso = no('p', '', 'rpg9-aviso');
    aviso.setAttribute('role', 'status');
    const local = contexto(mesa);

    async function agir(botaoAcao, acao, id) {
        botaoAcao.disabled = true;
        aviso.textContent = '';
        try {
            await mesa.operar(acao, { ...local, id });
        } catch (erro) {
            aviso.textContent = erro.message || 'Não foi possível concluir o teste.';
            if (!aviso.isConnected) mesa.informar(aviso.textContent, 'acao');
        } finally {
            botaoAcao.disabled = false;
        }
    }

    const cards = pendentes.map(t => {
        const ficha = mesa.estado.fichas.find(f => f.id === t.ficha_id);
        const acoes = grupo('rpg9-acoes');
        const impedimento = !t.na_cena ? 'Personagem saiu da cena'
            : ficha?.condicao?.fora ? 'Fora de jogo' : motivoRestricao(ficha, 'teste');
        const titulo = t.resistencia ? (t.secundaria ? 'Resistência secundária' : 'Resistência') + ' #' + t.id.slice(0,6)
            + ' · ' + (t.origem_nome ?? 'Origem reservada') + ' → ' + t.personagem + ' · ' + t.titulo : t.titulo + ' · ' + t.personagem;
        if (t.avulsa) return grupo('rpg9-bloco', no('strong', titulo), no('small', descricao(t)),
            no('p', 'Resistência Avulsa · Total ' + t.avulsa.total), controlesDaTentativa(mesa, t, 'resistencia'));
        if (t.pode_rolar || (mesa.hibrido49 && mesa.estado.mestre)) {
            if (t.resistencia) acoes.append(iniciarResistencia(mesa, t, 'resistencia'));
            const rolar = botao(t.resistencia ? 'Resistir · 1d + ' + t.atributo + ' · 0 PA' : 'Realizar teste', b => agir(b, 'rolar_teste_direcionado', t.id), 'rpg9-primario');
            rolar.disabled = Boolean(impedimento);
            rolar.setAttribute('aria-label', rolar.textContent + ' · ' + t.titulo + ' · ' + t.personagem + ' · ' + descricao(t));
            acoes.append(rolar, botao('Abrir ficha', () => mesa.sistema.abrirFichaDeJogo(mesa, t.ficha_id)));
        }
        if (mesa.estado.mestre) {
            const fisico = botao('Registrar dado físico', () => abrirDadoFisico(mesa,t));
            fisico.disabled=Boolean(impedimento)||!t.faces_dado;
            acoes.append(fisico);
            const cancelar = botao('Cancelar teste', b => agir(b, 'cancelar_teste_direcionado', t.id));
            cancelar.setAttribute('aria-label', 'Cancelar teste · ' + t.titulo + ' · ' + t.personagem);
            acoes.append(cancelar);
        }
        return grupo('rpg9-bloco', no('strong', titulo), no('p', descricao(t)),
            ...(t.instrucao ? [no('p', t.instrucao, 'rpg9-texto')] : []),
            ...(impedimento ? [no('small', impedimento)] : []), acoes);
    });
    const bloqueio = testeDirecionadoPendente(mesa.estado)
        ? [no('small', 'Realize o teste para liberar as outras rolagens. Você ainda pode preparar cartas.')]
        : [];
    destino.replaceChildren(no('h3', 'Testes pendentes'), ...bloqueio, aviso, ...cards);
}
