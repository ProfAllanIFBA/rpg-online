import { horarioNarrativo, intervalo } from './rpg9-tempo.js?v=1';
import { botao, campo, entrada, grupo, marcar, no, numero, seletor, seletorAtributo, textoVazio } from './rpg9-ui.js?v=8';

const unidades = [['minutos', 'Minutos'], ['horas', 'Horas'], ['dias', 'Dias']];
const tipos = [['fabricar', 'Fabricação'], ['reparar', 'Reparação']];
const estados = {
    pendente: 'Em andamento', pronto: 'Pronto para recolher',
    concluido: 'Concluído', falhou: 'Encerrado sem resultado'
};

function contexto(mesa) {
    return { cena_id: mesa.cenaId ?? null, sessao_id: mesa.estado.sessao_ativa_id ?? null };
}

function fichasDaOficina(mesa) {
    return mesa.estado.fichas.filter(f => f.na_cena && !f.condicao?.fora
        && (f.tipo === 'npc' || (f.tipo === 'jogador' && f.formacao_confirmada)));
}

function equipamentos(mesa, ficha) {
    return mesa.estado.cartas.filter(c => {
        const item = ficha.estoque?.[c.id];
        return ['Arma', 'Proteção'].includes(c.tipo) && c.uso?.estrutura
            && item?.quantidade > 0 && item.estrutura != null && item.estrutura < c.uso.estrutura
            && !ficha.descarte?.includes(c.id);
    });
}

function opcoesCartas(cartas) {
    return [['', 'Escolha uma carta'], ...cartas.map(c => [c.id, c.nome])];
}

function editarReceita(mesa, receita) {
    const regra = receita?.regra ?? {};
    const cartas = mesa.estado.cartas.filter(c => !c.basica && !c.estrutural);
    const opcoesIngredientes = opcoesCartas(cartas.filter(c => !c.uso?.estrutura));
    const nome = entrada('text', receita?.nome, { required: true, maxLength: 100 });
    const tipo = seletor(tipos, regra.tipo ?? 'fabricar');
    const duracao = entrada('number', regra.duracao ?? 1, { min: 0, max: 9999, required: true });
    const unidade = seletor(unidades, regra.unidade ?? 'horas');
    const disponivel = marcar('Disponibilizar para jogadores', 'sim', receita?.disponivel ?? false);
    const atributo = seletorAtributo(regra.teste?.atributo ?? '', true);
    const nd = entrada('number', regra.teste?.nd, { min: 1, max: 9999, required: true });
    const resultado = seletor(opcoesCartas(cartas), regra.resultado_id ?? '');
    resultado.required = true;
    const quantidade = entrada('number', regra.quantidade ?? 1, { min: 1, max: 9999, required: true });
    const estrutura = entrada('number', regra.estrutura ?? 1, { min: 1, max: 9999, required: true });
    const produto = grupo('rpg9-grade', campo('Carta produzida', resultado), campo('Quantidade produzida', quantidade));
    const reparo = campo('Estrutura restaurada', estrutura, 'Até o máximo indicado no equipamento.');
    const dificuldade = campo('ND', nd, 'O dado da mesa é rolado ao iniciar. O resultado sai na conclusão.');
    const ingredientes = grupo('rpg9-pilha');
    const linhas = new Map();
    const adicionar = botao('Adicionar ingrediente', () => inserirIngrediente());
    function inserirIngrediente(item = {}) {
        const carta = seletor(opcoesIngredientes, item.carta_id ?? '');
        carta.required = true;
        const conta = entrada('number', item.quantidade ?? 1, { min: 1, max: 9999, required: true });
        const linha = grupo('rpg9-bloco', grupo('rpg9-grade', campo('Ingrediente', carta), campo('Quantidade', conta)),
            botao('Remover ingrediente', () => {
                linhas.delete(linha);
                linha.remove();
                adicionar.disabled = false;
            }));
        linhas.set(linha, { carta, conta });
        ingredientes.append(linha);
        adicionar.disabled = linhas.size >= 20;
    }
    function atualizar() {
        produto.hidden = resultado.disabled = quantidade.disabled = tipo.value !== 'fabricar';
        reparo.hidden = estrutura.disabled = tipo.value !== 'reparar';
        dificuldade.hidden = nd.disabled = !atributo.value;
    }
    tipo.addEventListener('change', atualizar);
    atributo.addEventListener('change', atualizar);
    for (const item of regra.ingredientes ?? []) inserirIngrediente(item);
    atualizar();

    mesa.abrirFormulario(receita ? 'Editar receita' : 'Nova receita', [
        campo('Nome', nome), campo('Tipo de trabalho', tipo),
        grupo('rpg9-grade', campo('Duração', duracao), campo('Unidade', unidade)),
        produto, reparo, campo('Atributo do teste (opcional)', atributo), dificuldade,
        no('h3', 'Ingredientes'), ingredientes, adicionar, disponivel
    ], 'Salvar receita', () => mesa.operar('salvar_receita', {
        id: receita?.id, revisao: receita?.revisao, nome: nome.value,
        disponivel: disponivel.querySelector('input').checked,
        regra: {
            tipo: tipo.value, duracao: numero(duracao), unidade: unidade.value,
            ingredientes: Array.from(linhas.values(), i => ({ carta_id: i.carta.value, quantidade: numero(i.conta) })),
            ...(atributo.value && { teste: { atributo: atributo.value, nd: numero(nd) } }),
            ...(tipo.value === 'fabricar'
                ? { resultado_id: resultado.value, quantidade: numero(quantidade) }
                : { estrutura: numero(estrutura) })
        }
    }));
}

function iniciarTrabalho(mesa, receita, fichas) {
    const regra = receita.regra;
    const reparar = regra.tipo === 'reparar';
    const participantes = reparar ? fichas.filter(f => equipamentos(mesa, f).length) : fichas;
    const ficha = seletor(participantes.map(f => [f.id, f.nome]), participantes[0].id);
    const item = seletor([]);
    const saldo = no('ul');
    const id = crypto.randomUUID();
    const origem = contexto(mesa);
    function atualizar() {
        const personagem = participantes.find(f => f.id === ficha.value);
        saldo.replaceChildren(...receita.ingredientes.map(ingrediente => {
            const estoque = personagem.estoque?.[ingrediente.carta_id];
            const bloqueado = estoque?.vinculo_obrigatorio || personagem.descarte?.includes(ingrediente.carta_id);
            const disponivel = bloqueado ? ' · indisponível' : estoque ? ' · saldo ' + estoque.quantidade : '';
            return no('li', ingrediente.quantidade + ' × ' + (ingrediente.nome ?? 'Carta removida') + disponivel);
        }));
        if (reparar) {
            item.replaceChildren(...equipamentos(mesa, personagem).map(c => new Option(
                c.nome + ' · Estrutura ' + personagem.estoque[c.id].estrutura + '/' + c.uso.estrutura, c.id)));
        }
    }
    ficha.addEventListener('change', atualizar);
    atualizar();
    const campos = [campo('Personagem', ficha), ...(reparar ? [campo('Equipamento', item)] : [])];
    if (receita.ingredientes.length) campos.push(no('p', 'Ingredientes consumidos ao iniciar'), saldo);
    if (regra.teste) campos.push(no('small', 'Em caso de falha no teste, os ingredientes usados são perdidos.'));
    mesa.abrirFormulario(receita.nome, campos, 'Iniciar trabalho', () => mesa.operar('iniciar_trabalho', {
        ...origem, id, receita_id: receita.id, receita_revisao: receita.revisao, ficha_id: ficha.value,
        ficha_revisao: participantes.find(f => f.id === ficha.value).revisao, equipamento_id: reparar ? item.value : null
    }));
}

export function mostrarOficina(mesa, executor) {
    const { mestre, oficina, pode_agir_cena: podeAgir } = mesa.estado;
    const receitas = oficina?.receitas ?? [];
    const trabalhos = oficina?.trabalhos ?? [];
    const fichas = fichasDaOficina(mesa).filter(f=>!executor || f.id===executor && (mestre || f.dono_id===mesa.estado.eu));
    const painel = grupo('rpg9-pilha');
    const topo = grupo('rpg9-linha', no('h3', 'Receitas'));
    if (mestre) topo.append(botao('Nova receita', () => editarReceita(mesa), 'rpg9-primario'));
    painel.append(topo);
    if (!receitas.length) painel.append(textoVazio('Nenhuma receita disponível.'));
    for (const receita of receitas) {
        const regra = receita.regra;
        const fabricar = regra.tipo === 'fabricar';
        const acoes = grupo('rpg9-acoes');
        const iniciar = botao(fabricar ? 'Fabricar' : 'Reparar', () => iniciarTrabalho(mesa, receita, fichas));
        iniciar.disabled = podeAgir === false || !fichas.some(f => fabricar || equipamentos(mesa, f).length);
        acoes.append(iniciar);
        if (mestre) acoes.append(botao('Editar receita', () => editarReceita(mesa, receita)));
        const dados = [
            fabricar ? regra.quantidade + ' × ' + (receita.resultado_nome ?? 'Carta removida') : '+' + regra.estrutura + ' Estrutura até o máximo',
            regra.duracao ? intervalo(regra.duracao, regra.unidade) : 'Imediato',
            regra.teste && '1d + ' + regra.teste.atributo + ' ≥ ' + regra.teste.nd,
            mestre && !receita.disponivel && 'Só o mestre pode iniciar'
        ].filter(Boolean);
        const bloco = grupo('rpg9-bloco', no('h4', receita.nome), no('p', dados.join(' · ')));
        if (receita.ingredientes.length) bloco.append(no('small', receita.ingredientes.map(i =>
            i.quantidade + ' × ' + (i.nome ?? 'Carta removida')).join(' · ')));
        bloco.append(acoes);
        painel.append(bloco);
    }
    painel.append(no('h3', 'Trabalhos'));
    if (!trabalhos.length) painel.append(textoVazio('Nenhum trabalho registrado.'));
    for (const trabalho of trabalhos) {
        const dados = [trabalho.ficha, estados[trabalho.estado], horarioNarrativo(trabalho.prazo)];
        const bloco = grupo('rpg9-bloco', no('h4', trabalho.nome), no('small', dados.join(' · ')));
        if (trabalho.desfecho) bloco.append(no('p', trabalho.desfecho));
        if (trabalho.estado === 'pronto' && podeAgir !== false && fichas.some(f => f.id === trabalho.ficha_id)) {
            bloco.append(botao('Recolher resultado', b => mesa.executar(b,
                () => mesa.operar('recolher_trabalho', { ...contexto(mesa), id: trabalho.id }))));
        }
        painel.append(bloco);
    }
    return painel;
}
