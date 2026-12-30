import { botao, campo, entrada, grupo, marcar, no, seletor } from './rpg9-ui.js?v=8';

const especies = ['Espírito', 'Familiar', 'Mercenário', 'Clone', 'Companheiro'];

function comando(mesa, texto, dados, classe) {
    const cena = mesa.cenaId;
    const sessao_id = mesa.estado.sessao_ativa_id;
    return botao(texto, b => mesa.executar(b, async () => {
        if (mesa.trocaPendente || !cena || cena !== mesa.cenaId || sessao_id !== mesa.estado.sessao_ativa_id)
            throw Error('A cena mudou. Reabra Invocações.');
        await mesa.rpc('rpg9_invocacao', { ...dados(), sessao_id });
        mesa.dialogo.close();
        await mesa.atualizar();
    }), classe);
}

export function configurarInvocacao(mesa, id) {
    const regra = mesa.estado.invocacoes.regras.find(r => r.carta_id === id);
    editar(mesa, regra ?? { carta_id: id });
}

function editar(mesa, regra) {
    const e = mesa.estado;
    const modelos = e.fichas.filter(f => f.tipo === 'modelo' && ['npc', 'criatura'].includes(f.modelo_tipo));
    const cartas = e.cartas.filter(k => !k.basica && (regra ? k.id === regra.carta_id :
        !e.invocacoes.regras.some(r => r.carta_id === k.id)));
    if (!modelos.length || !cartas.length) throw Error('Cadastre um modelo de NPC ou criatura e uma carta comum sem regra de invocação.');
    const carta = seletor(cartas.map(k => [k.id, k.nome + ' · ' + k.codigo]), regra?.carta_id);
    carta.disabled = Boolean(regra);
    const modelo = seletor(modelos.map(f => [f.id, f.nome]), regra?.modelo_id);
    const resumo = no('small');
    const atualizar = () => {
        const f = modelos.find(f => f.id === modelo.value);
        const nomes = e.cartas.filter(k => f?.mao.includes(k.id) || f?.monte.includes(k.id)).map(k => k.nome);
        resumo.textContent = f ? [f.pa + '/' + f.pa_turno + ' PA', ...['FV','FM','FE'].map(r => r + ' ' + (f.forcas[r]?.atual ?? '—')),
            'Inventário inicial · ' + (nomes.join(', ') || 'sem cartas adicionais')].join(' · ') : 'Selecione um modelo.';
    };
    modelo.onchange = atualizar;
    atualizar();
    const especie = seletor(especies.map(n => [n,n]), regra?.especie);
    const controle = seletor([['origem','Controlador de quem usa a carta'],['mestre','Mestre']], regra?.controle);
    const quantidade = entrada('number', regra?.quantidade ?? 1, { min: 1, max: 999999, step: 1, required: true });
    const unidade = seletor([['turnos','Turnos da cena'],['minutos','Minutos narrativos']], regra?.unidade);
    const ativa = marcar('Invocar ao confirmar a consequência', '', regra?.ativa ?? true);
    const painel = grupo('rpg9-pilha', campo('Carta da campanha', carta), campo('Modelo autorizado', modelo,
        'Em Fichas, edite o modelo e seus IDs de cartas. Cada criação copia os valores atuais. O grupo verá o nome do modelo.'), resumo,
        grupo('rpg9-grade', campo('Entidade', especie), campo('Controle inicial', controle),
            campo('Duração', quantidade), campo('Unidade', unidade)), ativa,
        no('small', 'A duração começa na criação. Encerrar a cena ou trocar de sessão encerra a entidade. A resistência principal precisa falhar.'),
        comando(mesa, 'Salvar invocação', () => {
            if (!quantidade.reportValidity() || !modelo.value || !carta.value) throw Error('Confira o modelo e a duração.');
            return { op: 'salvar', carta_id: carta.value, modelo_id: modelo.value, especie: especie.value,
                controle: controle.value, unidade: unidade.value, quantidade: quantidade.valueAsNumber,
                ativa: ativa.querySelector('input').checked, revisao: regra?.revisao ?? 0 };
        }, 'rpg9-primario'));
    mesa.abrirDialogo('Invocação da carta', painel);
}

function abrir(mesa) {
    const e = mesa.estado;
    const painel = grupo('rpg9-pilha');
    for (const i of e.invocacoes.ativas) {
        const f = e.fichas.find(f => f.id === i.ficha_id);
        if (!f) continue;
        const prazo = i.unidade === 'turnos' ? 'Até o início do turno ' : 'Até o minuto narrativo ';
        const linha = grupo('rpg9-bloco', no('strong', f.nome), no('small', i.especie + ' · ' + prazo + i.fim),
            grupo('rpg9-acoes', botao('Abrir ficha', () => mesa.sistema.abrirFichaDeJogo(mesa, f.id)),
                botao('Usar carta', () => mesa.sistema.abrirFichaDeJogo(mesa, f.id, 'acoes'))));
        if (e.mestre) {
            const pedido = { ficha_id: f.id, revisao: i.revisao };
            const jogadores = e.jogadores.filter(j => j.mestre || j.na_cena);
            const controle = seletor(jogadores.map(j => [j.id, j.mestre ? 'Mestre' : j.nome]), i.controlador);
            if (!controle.value) controle.add(new Option('Escolha outro participante', '', true, true), 0);
            linha.append(campo('Controlador', controle), grupo('rpg9-acoes',
                comando(mesa, 'Transferir controle', () => ({ ...pedido, op: 'controle', controlador: controle.value })),
                comando(mesa, 'Assumir controle', () => ({ ...pedido, op: 'controle', controlador: e.eu })),
                botao('Encerrar invocação', () => mesa.abrirDialogo(f.nome, grupo('rpg9-pilha',
                    no('p', 'Retirar o pino e dispensar ações pendentes da entidade? O histórico será preservado.'),
                    comando(mesa, 'Confirmar encerramento', () => ({ ...pedido, op: 'encerrar' })))))));
        }
        painel.append(linha);
    }
    if (e.mestre) {
        painel.append(no('h3', 'Cartas da campanha'), botao('Configurar carta', b => mesa.executar(b, () => editar(mesa))));
        for (const r of e.invocacoes.regras) {
            const nome = e.cartas.find(k => k.id === r.carta_id)?.nome;
            painel.append(botao('Editar · ' + nome + (r.ativa ? '' : ' (inativa)'), b => mesa.executar(b, () => editar(mesa,r))));
        }
    }
    painel.dataset.rpg9Ficha = '';
    painel.addEventListener('mesa:estado', () => mesa.dialogo.close(), { once: true });
    mesa.abrirDialogo('Invocações', painel);
}

export function montarInvocacoes(cena) {
    const mesa = cena.mesa;
    cena.abrirInvocacoes=()=>abrir(mesa);
    const abrirPainel = botao('Invocações', cena.abrirInvocacoes);
    cena.palco.before(abrirPainel);
    return () => {
        const e = mesa.estado;
        const n = e.invocacoes?.ativas.length ?? 0;
        abrirPainel.hidden = !mesa.cenaId || !e.invocacoes || (!e.mestre && !n) || e.pode_agir_cena === false;
        abrirPainel.textContent = 'Invocações' + (n ? ' · ' + n : '');
    };
}
