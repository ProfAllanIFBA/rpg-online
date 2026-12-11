import { mapaDeAlvos } from './rpg9-alvos.js?v=13';
import { seletorPessoaAtendida } from './rpg9-tempo.js?v=1';
import { editorAfinidades, resumoAfinidades } from './rpg9-afinidades.js?v=1';
import { editorGatilhos, resumoGatilhos } from './rpg9-gatilhos.js?v=6';
import { botao, campo, entrada, grupo, no, saldoPa, seletor } from './rpg9-ui.js?v=8';
import { editorDeAjustes } from './rpg9-efeitos.js?v=11';
import { ajustesComSinal, custoDaCarta, detalhesComSimbolos } from './rpg9-simbolos.js?v=6';
import { testeDirecionadoPendente } from './rpg9-testes-direcionados.js?v=14';
import { calcularUso } from './rpg9-jogadas.js?v=40';

import { motivoRestricao } from './rpg9-condicoes.js?v=6';

const tipos = [['raca', 'Raça'], ['arquetipo', 'Arquétipo']];

export function seletoresEstruturais(estado, ficha) {
    const escolhas = tipos.map(([tipo, rotulo]) => {
        const modelos = (estado.estruturas ?? []).filter(m => m.estrutural === tipo);
        const chave = tipo + '_id';
        const controle = seletor([['', 'Sem ' + rotulo.toLowerCase()], ...modelos.map(m => [m.id, m.nome])], ficha?.[chave] ?? '');
        return { chave, controle, elemento: campo(rotulo, controle) };
    });
    return {
        painel: grupo('rpg9-grade', ...escolhas.map(e => e.elemento)),
        ler: () => Object.fromEntries(escolhas.map(e => [e.chave, e.controle.value || null]))
    };
}

function editarModelo(mesa, modelo) {
    const tipo = seletor(tipos, modelo?.estrutural);
    tipo.disabled = Boolean(modelo);
    const nome = entrada('text', modelo?.nome, { required: true, maxLength: 80 });
    const texto = entrada('textarea', modelo?.texto, { required: true, maxLength: 4000, rows: 5 });
    const ajustes = editorDeAjustes({ equipamento: true });
    const afinidades = editorAfinidades(modelo?.uso?.afinidades, 'Estas regras valem enquanto a raça ou o arquétipo estiver vinculado à ficha.');
    const gatilhos = editorGatilhos(modelo?.uso?.gatilhos, 'modelo', mesa.estado);
    ajustes.preencher({ modificador: modelo?.efeito_equipado ?? {} });
    mesa.abrirFormulario(modelo ? 'Editar ' + modelo.nome : 'Cadastrar carta estrutural', [
        campo('Tipo de vínculo', tipo), campo('Nome', nome),
        campo('Descrição e regras passivas', texto, 'Descreva alvo, condição, duração e efeito de cada característica.'),
        no('strong', 'Modificadores enquanto vinculada'), ajustes.painel, afinidades.painel, gatilhos.painel
    ], 'Salvar modelo', () => {
        const regras = gatilhos.ler();
        const porTipo = afinidades.ler();
        return mesa.operar('estrutura', {
            id: modelo?.id, revisao: modelo?.revisao, estrutural: tipo.value, nome: nome.value, texto: texto.value,
            uso: { ...(regras.length && { gatilhos: regras }), ...(Object.keys(porTipo).length && { afinidades: porTipo }) }, efeito_equipado: ajustes.ler().modificador ?? {}
        });
    });
}

export function catalogoEstrutural(mesa, editarHabilidade) {
    const painel = grupo('rpg9-pilha', botao('Cadastrar raça ou arquétipo', () => editarModelo(mesa)));
    for (const m of mesa.estado.estruturas ?? []) {
        const linha = grupo('rpg9-bloco', no('strong', m.nome),
            grupo('rpg9-acoes', botao('Editar modelo', () => editarModelo(mesa, m)),
                botao('Adicionar habilidade ativa', () => editarHabilidade(m, null))));
        for (const h of m.habilidades) linha.append(botao('Editar ' + h.nome, () => editarHabilidade(m, h)));
        painel.append(linha);
    }
    mesa.abrirDialogo('Cartas estruturais', painel);
}

function motivoBloqueio(estado, ficha, h, custo, limite, alvos) {
    if (ficha.tipo === 'modelo') return 'Ficha de exemplo.';
    if (ficha.formacao_confirmada === false) return 'Confirme a formação.';
    if (ficha.condicao?.fora) return 'Personagem fora de ação.';
    if (ficha.na_cena === false || estado.pode_agir_cena === false) return 'Abra a cena do personagem.';
    if (!estado.mestre && estado.vez && estado.vez !== estado.eu) return 'Aguarde a sua vez.';
    if (!estado.mestre && !estado.dado_livre) return 'Ação bloqueada pelo mestre.';
    if (ficha.tipo === 'jogador' && ficha.nivel < (h.uso?.nivel_minimo ?? 1)) return 'Nível insuficiente.';
    if ((h.rolar_acerto || h.faixas) && testeDirecionadoPendente(estado)) return 'Realize o teste pendente no chat.';
    const motivo = motivoRestricao(ficha, 'usar', h);
    if (motivo) return motivo;
    if (limite) return 'Limite de usos atingido ' + limite + '.';
    if (custo > saldoPa(ficha)) return 'PA insuficiente.';
    for (const [k, v] of Object.entries(h.uso?.custo ?? {})) {
        if ((ficha.forcas[k]?.atual ?? -1) < v) return k + ' insuficiente.';
    }
    if (h.defesa_estrutural && !alvos.length) return 'Nenhum alvo disponível nesta cena.';
    return '';
}

function habilidade(mesa, ficha, h, regrasDaCarta, emJogo) {
    const e = mesa.estado;
    const categoria = h.categoria_id ?? h.tipo.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
    const usos = ficha.usos_cartas_turno?.[h.id] ?? 0;
    const usosCena = ficha.usos_cartas_cena?.[h.id] ?? 0;
    const { custo, limite } = calcularUso(e.turnos_ativos, h, usos, usosCena === true ? Math.max(1, usos) : usosCena,
        ficha.usos_categorias_turno?.[categoria] ?? 0);
    const alvos = (e.alvos_ataque ?? []).filter(a => a.id !== ficha.id);
    const alvo = seletor([['', 'Escolha o alvo'], ...alvos.map(a => [a.id, a.nome])]);
    const direcionavel = h.rolar_acerto && Object.keys(h.uso?.consequencia ?? {}).length > 0;
    const cena = mesa.cenaId ?? null;
    const pessoa = h.uso?.recarga === 'pessoa_dia' ? seletorPessoaAtendida(e) : null;
    const usar = botao('Usar ' + h.nome, b => mesa.executar(b, async () => {
        await mesa.operar('usar_cartas', {
            ficha_id: ficha.id, revisao: ficha.revisao, turno: e.turno, sessao_id: e.sessao_ativa_id,
            cena_id: cena, cena_acoes: e.cena_acoes, turnos_ativos: e.turnos_ativos,
            acoes: [{ id: h.id, revisao: h.revisao, rolar: Boolean(h.rolar_acerto || h.faixas),
                ...(pessoa && { pessoa_recarga: pessoa.value }),
                ...(direcionavel && alvo.value && { alvo_id: alvo.value, atributo_defesa: h.defesa_estrutural ?? 'A' }) }]
        });
        if (!emJogo) mesa.sistema.abrirMao(mesa, ficha.id);
        else if (mesa.consultaFichaJogo?.id === ficha.id) mesa.sistema.atualizarFichaDeJogo(mesa, true);
    }), 'rpg9-primario');
    const bloco = grupo('rpg9-bloco', no('h4', h.nome), no('p', h.texto, 'rpg9-texto'),
        no('small', 'Custo base · ' + custoDaCarta(h) + ' · Nível mínimo ' + (h.uso?.nivel_minimo ?? 1)),
        ...detalhesComSimbolos(h), ...regrasDaCarta(h));
    bloco.dataset.rpg9Acao = h.id;
    if (emJogo) bloco.prepend(mesa.sistema.miniaturaCarta(mesa, h, { ficha: ficha.id }));
    if (e.mestre || ficha.dono_id === e.eu) {
        if (direcionavel) bloco.append(campo('Alvo de ' + h.nome, alvo), mapaDeAlvos(mesa, alvo, emJogo ? h.nome : null));
        if (pessoa) bloco.append(campo('Pessoa atendida', pessoa));
        const motivo = motivoBloqueio(e, ficha, h, custo, limite, alvos);
        const status = no('small');
        function atualizar() {
            const minutos = h.recargas?.[pessoa ? pessoa.value : ficha.id];
            const bloqueio = motivo || (minutos > 0 ? 'Recarga em ' + minutos + ' min de jogo.' : '') || (h.defesa_estrutural && !alvo.value ? 'Escolha um alvo.' : '')
                || (pessoa && !pessoa.value ? 'Escolha a pessoa atendida.' : '')
                || (pessoa && alvo.value && alvo.value !== pessoa.value ? 'Escolha a mesma pessoa nos dois campos.' : '');
            usar.disabled = Boolean(bloqueio);
            status.textContent = (e.turnos_ativos ? 'Este uso custa ' + custo + ' PA.' : 'Modo narrativo · sem cobrança de PA.') + ' ' + bloqueio;
        }
        alvo.addEventListener('change', atualizar);
        pessoa?.addEventListener('change', atualizar);
        atualizar();
        bloco.append(status, usar);
    }
    return bloco;
}

export function estruturasDaFicha(mesa, ficha, regrasDaCarta, emJogo = false) {
    const painel = grupo('rpg9-pilha', no('h3', 'Cartas estruturais'));
    for (const [tipo, rotulo] of tipos) {
        const m = mesa.estado.estruturas?.find(m => m.id === ficha[tipo + '_id']);
        if (!m) { painel.append(no('small', rotulo + ' · sem vínculo')); continue; }
        const regras = modelo => {
            const modificador = ajustesComSinal(modelo.efeito_equipado);
            return [no('p', modelo.texto, 'rpg9-texto'),
                ...(modificador ? [no('small', modificador + ' enquanto vinculada · 0 PA')] : []),
                ...resumoAfinidades(modelo.uso?.afinidades).map(linha => no('small', linha)),
                ...resumoGatilhos(modelo.uso, mesa.estado).map(linha => no('small', linha))];
        };
        const bloco = grupo('rpg9-bloco', no('h4', rotulo + ' · ' + m.nome), ...regras(m));
        if (emJogo) bloco.prepend(mesa.sistema.miniaturaCarta(mesa, m, { ficha: ficha.id, modelo: true, tipo: rotulo,
            montar: modelo => mesa.sistema.visualDaCarta({ ...modelo, tipo: rotulo }, mesa.estado, {
                regras: [...regras(modelo), ...modelo.habilidades.map(h => mesa.sistema.visualDaCarta(h, mesa.estado))]
            })
        }));
        for (const h of m.habilidades) bloco.append(habilidade(mesa, ficha, h, regrasDaCarta, emJogo));
        painel.append(bloco);
    }
    if (!emJogo && mesa.estado.mestre && ficha.tipo !== 'modelo') painel.append(botao('Alterar vínculos estruturais', () => {
        const selecao = seletoresEstruturais(mesa.estado, ficha);
        mesa.abrirFormulario('Vínculos de ' + ficha.nome, [selecao.painel], 'Salvar vínculos', () =>
            mesa.operar('vinculo_estrutural', { ficha_id: ficha.id, revisao: ficha.revisao, ...selecao.ler() }));
    }));
    return painel;
}
