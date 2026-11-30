import { botao, campo, entrada, grupo, marcar, no, numero, textoVazio } from './rpg9-ui.js?v=2';

export async function sistemaLivre(gurps) {
    const fichas = gurps ? await import('./gurps/mesa.js?v=4') : await import('./fichas-genericas.js?v=1');
    return { abas: [['Fichas', fichas.mostrarFichas]], editar: fichas.editarFicha, criarPino: fichas.criarPino, tarefas, jogadas };
}

function notacao(acao) {
    const mod = acao.bonus > 0 ? '+' + acao.bonus : acao.bonus || '';
    return acao.quantidade + 'd' + acao.faces + mod;
}

function preparar(mesa, modelo, base = {}) {
    const gurps = mesa.estado.modo === 'gurps';
    const sessao = mesa.estado.sessao_ativa_id;
    const titulo = entrada('text', base.titulo, { required: true, maxLength: 120 });
    const notas = entrada('textarea', base.notas, { rows: 2, maxLength: 1000 });
    const quantidade = entrada('number', base.quantidade ?? (gurps ? 3 : 1), { min: 1, max: 20, required: true });
    const faces = entrada('number', base.faces ?? 6, { min: 2, max: 1000000, required: true });
    const bonus = entrada('number', base.bonus ?? 0, { min: -9999, max: 9999 });
    const pessoas = no('fieldset', null, 'rpg9-fichas-destino');
    pessoas.append(no('legend', 'Quem vai rolar'));
    for (const j of mesa.estado.jogadores) pessoas.append(marcar(j.nome, j.id, base.jogadores?.includes(j.id)));
    const campos = [campo('Nome da ação', titulo), campo('Instruções (opcional)', notas),
        grupo('rpg9-grade', campo('Quantidade', quantidade), campo('Faces do dado', faces), campo('Bônus ou redutor', bonus))];
    if (!modelo) campos.push(pessoas);
    mesa.abrirFormulario(modelo ? 'Preparar ação' : 'Liberar ação', campos, modelo ? 'Guardar na campanha' : 'Liberar rolagem', async () => {
        const jogadores = [...pessoas.querySelectorAll('input:checked')].map(c => c.value);
        if (!modelo && !jogadores.length) throw new Error('Escolha pelo menos um participante.');
        await mesa.operar(modelo ? 'preparar_acao' : 'liberar_acao', {
            sessao_id: sessao, titulo: titulo.value.trim(), notas: notas.value.trim(), quantidade: numero(quantidade),
            faces: numero(faces), bonus: numero(bonus) ?? 0, jogadores
        });
        mesa.informar(modelo ? 'Ação guardada na campanha.' : 'Ação liberada na aba Jogadas.');
    });
}

function tarefas(mesa, painel) {
    painel.append(grupo('rpg9-linha', no('h3', 'Ações preparadas da campanha'),
        botao('Preparar ação', () => preparar(mesa, true))));
    if (!mesa.estado.tarefas.length) painel.append(textoVazio('Guarde uma ação aqui para usá-la em qualquer sessão desta mesa.'));
    for (const t of mesa.estado.tarefas) {
        painel.append(grupo('rpg9-bloco', grupo('rpg9-linha', no('h4', t.titulo),
            botao('Usar ação', () => preparar(mesa, false, t))), no('small', notacao(t))));
    }
}

function jogadas(mesa) {
    const { mestre, eu, acoes, vez, sessao_ativa_id } = mesa.estado;
    const painel = grupo('rpg9-pilha', no('h3', 'Ações da sessão'));
    if (mestre) painel.append(botao('Liberar ação na hora', () => preparar(mesa, false)));
    if (!acoes.length) painel.append(textoVazio('As ações liberadas pelo mestre aparecem aqui.'));
    for (const a of acoes) {
        const bloco = grupo('rpg9-bloco', grupo('rpg9-linha', no('h4', a.titulo), no('strong', notacao(a))));
        if (a.notas) bloco.append(no('p', a.notas, 'rpg9-texto'));
        bloco.append(no('p', a.jogadores.map(id => mesa.nomeJogador(id) + (a.rolaram.includes(id) ? ' ✓' : '')).join(' · ')));
        if (a.encerrada) bloco.append(no('small', a.resultado ? 'Resultado · ' + a.resultado : 'Ação encerrada'));
        else {
            if (a.jogadores.includes(eu) && !a.rolaram.includes(eu)) {
                const rolar = botao('Rolar ' + notacao(a), b => mesa.executar(b, () => mesa.operar('rolar_acao', { id:a.id, sessao_id:sessao_ativa_id })), 'rpg9-primario');
                rolar.disabled = Boolean(!mestre && vez && vez !== eu);
                bloco.append(rolar);
            }
            if (mestre) bloco.append(botao('Encerrar ação', () => {
                const resultado = entrada('textarea', '', { maxLength:500, rows:2 });
                mesa.abrirFormulario('Encerrar ação', [campo('Resultado (opcional)', resultado)], 'Concluir', () =>
                    mesa.operar('encerrar_acao', { id:a.id, sessao_id:sessao_ativa_id, resultado:resultado.value.trim() }));
            }));
        }
        if (mestre) bloco.append(botao('Repetir ação', () => preparar(mesa, false, a)));
        painel.append(bloco);
    }
    return painel;
}
