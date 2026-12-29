import { abrirBestiario, imprimirFicha, salvarComoModelo, inserirModelo } from './rpg9-bestiario.js?v=2';
import { abrirIdentificacao, rotuloIdentificacao } from './rpg9-identificacao.js?v=1';
import { abrirComercio } from './rpg9-comercio.js?v=3';
import { abrirReputacao } from './rpg9-reputacao.js?v=1';
import { abrirExperiencia, resumoXP } from './rpg9-xp.js?v=1';
import { configurarInvocacao } from './rpg9-invocacoes.js?v=1';
import { regraTatica } from './rpg9-tatica.js?v=1';
import { editorAnatomia, ocupacaoDoEquipamento, painelRecompensas, requisitosDoItem, tiposModelo } from './rpg9-inventario.js?v=1';
import { frequenciasNarrativas, intervalo } from './rpg9-tempo.js?v=1';
import { editorAfinidades, resumoAfinidades, resumoTipos } from './rpg9-afinidades.js?v=1';
import { resumoGatilhos } from './rpg9-gatilhos.js?v=7';
import { resumoIndependentes } from './rpg9-consequencias.js?v=12';
import {
    atributos, botao, campo, limitesDeUso, entrada, formulaDeAcerto, formulaDeEfeito, grupo, marcar, no, numero, rotuloDoEfeito, reservas, reservaPa, saldoPa, paPorTurno, seletor, seletorAtributo, textoVazio
} from './rpg9-ui.js?v=8';

import { codigoValido, exportarFichaExcel, lerFichaExcel, maxCartas, modeloRpg9, normalizarCodigo } from './rpg9-excel.js?v=5';
import { abrirBanco, guardarNoBanco } from './rpg9-banco.js?v=1';
import { fotoDaFicha } from './rpg9-midia.js?v=3';
import { editorDeAjustes, efeitosNaFicha, textoComEfeitos } from './rpg9-efeitos.js?v=14';

import { abrirArvore } from './rpg9-arvores.js?v=3';
import { catalogoEstrutural, estruturasDaFicha, seletoresEstruturais } from './rpg9-estruturas.js?v=27';

import { condicoesNaFicha, motivoRestricao } from './rpg9-condicoes.js?v=7';

const regraPE = estado => ({modo:estado.pe_modo ?? 'proporcional', minimo:estado.pe_minimo ?? 2, divisor:estado.pe_divisor ?? 2});
const ganhoPE = (n,r) => r.modo === 'fixo' ? r.minimo : Math.max(r.minimo,Math.floor(n/r.divisor));
const peAteNivel = (n,r) => Array.from({length:Math.max(0,Math.min(999,n)-1)},(_,i)=>ganhoPE(i+2,r)).reduce((a,b)=>a+b,0);
const custoEvolucao = (de, para) => para <= de ? 0 : Math.max(0,Math.min(para,0)-de) + (Math.max(0,para)*(Math.max(0,para)+1)-Math.max(0,de)*(Math.max(0,de)+1))/2;
const nivelCarta = c => c?.uso?.nivel_minimo ?? 1;
const tiposCarta = ['Arma', 'Proteção', 'Magia', 'Armadilha', 'Item', 'Técnica', 'Outro'];

const categoriasAbertas = new WeakMap();

import { editorUso, modosVinculoObrigatorio, resumoConsumo, situacaoFicha } from './rpg9-aventura.js?v=28';
import { ajustesComSinal, custoDaCarta, legendaDaCarta, detalhesComSimbolos, linhaComSimbolo, limitesDaCarta, reacaoDaCarta } from './rpg9-simbolos.js?v=7';
import { imprimirCartas, escolherImpressao } from './rpg9-impressao.js?v=8';

function agruparCartas(mesa, cartas) {
    const grupos = new Map();
    const nomes = new Map((mesa.estado.categorias_cartas ?? []).map(c => [c.id, c.nome]));
    for (const carta of cartas) {
        const id = carta.categoria_id ?? carta.tipo;
        if (!grupos.has(id)) grupos.set(id, [nomes.get(id) ?? carta.tipo, []]);
        grupos.get(id)[1].push(carta);
    }
    return [...grupos].sort((a, b) => a[1][0].localeCompare(b[1][0]));
}

function listarPorCategoria(mesa, contexto, cartas, montarLinha) {
    if (!categoriasAbertas.has(mesa)) categoriasAbertas.set(mesa, new Set());
    const abertas = categoriasAbertas.get(mesa);
    return grupo('rpg9-pilha', ...agruparCartas(mesa, cartas).map(([id, [categoria, itens]]) => {
        const chave = contexto + '/' + id;
        const painel = no('details', null, 'rpg9-categoria');
        painel.open = abertas.has(chave);
        const resumo = no('summary', categoria);
        resumo.append(no('small', ' (' + itens.length + ')'));
        const lista = no('ul', null, 'rpg9-itens-cartas');
        lista.append(...itens.map(montarLinha));
        painel.append(resumo, lista);
        painel.addEventListener('toggle', () => {
            if (painel.open) abertas.add(chave);
            else abertas.delete(chave);
        });
        return painel;
    }));
}

function resumoForcas(ficha, turnosAtivos) {
    const forcas = reservas.map(([sigla]) => {
        const { atual, maximo } = ficha.forcas[sigla];
        const emJogo = atual == null ? '—' : atual + (ficha.ajustes_ativos?.[sigla]?.delta ?? 0);
        return sigla + ' ' + emJogo + '/' + (maximo ?? '—');
    });
    if (turnosAtivos) {
        forcas.push('PA disponíveis ' + saldoPa(ficha) + '/' + paPorTurno(ficha));
        if (ficha.pa_reservado > 0) forcas.push(ficha.pa_reservado + ' PA reservados por proteções');
    }
    return forcas.join(' · ');
}

function tabela(rotulos, linhas) {
    const elemento = no('table', null, 'rpg9-tabela');
    const cabecalho = elemento.createTHead().insertRow();
    for (const rotulo of rotulos) {
        const coluna = no('th', rotulo);
        coluna.scope = 'col';
        cabecalho.append(coluna);
    }
    const corpo = elemento.createTBody();
    for (const [rotulo, ...valores] of linhas) {
        const linha = corpo.insertRow();
        const titulo = no('th', rotulo);
        titulo.scope = 'row';
        linha.append(titulo);
        for (const valor of valores) linha.insertCell().append(valor ?? '—');
    }
    return elemento;
}

function cardFicha(mesa, ficha) {
    const titulo = no('h4', ficha.nome);
    const detalhe = no('small', 'Nível ' + ficha.nivel + ' · ' + resumoForcas(ficha, mesa.estado.turnos_ativos !== false) + (ficha.xp_progressao?' · '+resumoXP(ficha.xp_progressao):''));
    const abrir = botao('Ver ficha', () => abrirFicha(mesa, ficha.id));
    const cartao = grupo('rpg9-bloco', grupo('rpg9-linha', titulo, abrir), detalhe);
    if (situacaoFicha(ficha)) cartao.append(no('strong',situacaoFicha(ficha)));
    cartao.classList.toggle('rpg9-fora',Boolean(ficha.condicao?.fora));
    cartao.addEventListener('dblclick', evento => { if (!evento.target.closest('button')) mesa.abrirFicha(ficha.id); });
    return cartao;
}

export function abrirBibliotecaPersonagens(mesa) {
    return abrirBestiario(mesa,{criar:()=>editarFicha(mesa,{tipo:'modelo'}),ver:f=>abrirFicha(mesa,f.id),editar:f=>editarFicha(mesa,{ficha:f}),
        estruturas:()=>catalogoEstrutural(mesa,(origem,habilidade)=>editarCarta(mesa,habilidade,{origem}))});
}

export function mostrarFichas(mesa) {
    const { mestre, fichas, eu } = mesa.estado;
    const minha = fichas.find(f => f.dono_id === eu);
    const modelos = fichas.filter(f => f.tipo === 'modelo');
    const modelosPersonagem = mestre ? modelos.filter(f => (f.modelo_tipo ?? 'jogador') === 'jogador' && !mesa.estado.conjuntos_inativos?.includes(f.id))
        : mesa.estado.modelos_personagem ?? [mesa.estado.modelo_ficha].filter(Boolean);
    const painel = no('section', null, 'rpg9-pilha');
    const pessoais = grupo('rpg9-linha', no('h3', 'Minha ficha'));

    if (!minha) pessoais.append(botao('Criar minha ficha', () => editarFicha(mesa), 'rpg9-primario'));
    const modeloExcel = no('a', 'Baixar modelo Excel', 'rpg9-link');
    modeloExcel.href = modeloRpg9;
    modeloExcel.download = 'Modelo RPG 9.xlsx';
    painel.append(grupo('rpg9-acoes', modeloExcel));
    if (!minha) painel.append(botao('Importar ficha Excel', () => importarFicha(mesa)));
    painel.append(pessoais);
    if (mestre) painel.append(grupo('rpg9-acoes',
        botao('Árvores de habilidades', () => abrirArvore(mesa)),
        botao('Experiência e progressão', () => abrirExperiencia(mesa)),
        botao('Comércio e mercadores', () => abrirComercio(mesa)),
        botao('Reputação e facções', () => abrirReputacao(mesa)),
        botao('Identificação e raridade', () => abrirIdentificacao(mesa,null,null,c=>regrasDaCarta(c,mesa.estado))),
        botao('Bestiário e biblioteca', b => mesa.executar(b,()=>abrirBibliotecaPersonagens(mesa)), 'rpg9-primario'),
        botao('Cartas estruturais', () => catalogoEstrutural(mesa,
            (origem, habilidade) => editarCarta(mesa, habilidade, { origem }))),
        botao('Regras de formação', () => abrirRegrasFormacao(mesa)),
        botao('Regras da Mão', () => abrirRegrasMao(mesa))));
    if (minha) painel.append(cardFicha(mesa, minha), botao('Minha árvore de habilidades', () => abrirArvore(mesa, minha.id)),
        ...(minha.formacao_confirmada?[botao('Minha experiência', () => abrirExperiencia(mesa,minha.id)),botao('Meus relacionamentos', () => abrirReputacao(mesa)),botao('Comércio e mercadores', () => abrirComercio(mesa,minha.id)),botao('Identificar itens', () => abrirIdentificacao(mesa,minha.id,null,c=>regrasDaCarta(c,mesa.estado)))]:[]));
    else if (modelosPersonagem.length) painel.append(grupo('rpg9-acoes', ...modelosPersonagem.map(modelo =>
        botao('Criar a partir de ' + modelo.nome, () => editarFicha(mesa, { modelo })))));

    if (mestre) {
        painel.append(grupo('rpg9-linha', no('h3', 'Modelos de ficha'),
            botao('Cadastrar modelo', () => editarFicha(mesa, { tipo: 'modelo' }))));
        for (const modelo of modelos) painel.append(cardFicha(mesa, modelo));
    }

    if (mestre) {
        const jogadores = fichas.filter(f => f.tipo === 'jogador' && f.dono_id !== eu);
        const npcs = fichas.filter(f => f.tipo === 'npc');
        painel.append(no('h3', 'Fichas dos jogadores'));
        if (!jogadores.length) painel.append(textoVazio('As fichas aparecem aqui quando os jogadores as cadastrarem.'));
        for (const ficha of jogadores) {
            const cartao = cardFicha(mesa, ficha);
            cartao.append(no('small', 'Jogador · ' + mesa.nomeJogador(ficha.dono_id)));
            painel.append(cartao);
        }
        painel.append(grupo('rpg9-linha', no('h3', 'NPCs'), botao('Cadastrar NPC', () => editarFicha(mesa, { tipo: 'npc' }))));
        painel.append(botao('Importar NPC do Excel', () => importarFicha(mesa,{tipo:'npc'})));
        for (const ficha of npcs) painel.append(cardFicha(mesa, ficha));
    }
    return painel;
}

export function abrirRegrasFormacao(mesa) {
    const pontos = entrada('number', mesa.estado.pontos_iniciais ?? 6, { min: 0, max: 9999, required: true });
    const cartas = entrada('number', mesa.estado.pa_cartas_iniciais ?? 4, { min: 0, max: 9999, required: true });
    const regra = regraPE(mesa.estado);
    const modo = seletor([['proporcional','Proporcional ao nível'],['fixo','Quantidade fixa']],regra.modo);
    const minimo = entrada('number',regra.minimo,{min:1,max:999,required:true});
    const divisor = entrada('number',regra.divisor,{min:1,max:999,required:true});
    const painelDivisor = campo('Divisor do nível',divisor,'Arredonda para baixo.');
    const resumo = no('small');
    function atualizarPE() {
        painelDivisor.hidden = modo.value === 'fixo';
        const r = {modo:modo.value,minimo:numero(minimo) ?? 2,divisor:Math.max(1,numero(divisor) ?? 2)};
        resumo.textContent = 'Ganhos do nível 2 ao 10: ' + Array.from({length:9},(_,i)=>ganhoPE(i+2,r)).join(' / ') + ' PE. A alteração vale somente para novos níveis ou formações ainda não confirmadas.';
    }
    modo.addEventListener('change',atualizarPE); minimo.addEventListener('input',atualizarPE); divisor.addEventListener('input',atualizarPE); atualizarPE();
    mesa.abrirFormulario('Regras de formação e evolução', [
        campo('Pontos iniciais de atributos', pontos, 'Cada aumento custa o valor pretendido (mínimo 1).'),
        campo('Ganho de PE por nível',modo),
        campo('Ganho mínimo ou fixo de PE',minimo), painelDivisor, resumo,
        campo('Orçamento de PA das cartas iniciais', cartas, 'Some os custos base das cartas escolhidas na formação.'),
        no('small', 'O padrão por turno é 2 PA no nível 1 e +1 PA nos níveis 4, 7, 10…')
    ], 'Salvar regras', () => mesa.operar('regras_formacao', {
        pontos_iniciais: numero(pontos), pa_cartas_iniciais: numero(cartas), pe_modo:modo.value, pe_minimo:numero(minimo), pe_divisor:numero(divisor)
    }));
}

function abrirRegrasMao(mesa) {
    const limites = Object.entries(mesa.estado.limites_mao ?? { 1: 4 })
        .map(([nivel, pa]) => nivel + ':' + pa).join('\n');
    const faixas = entrada('textarea', limites, { required: true, rows: 4 });
    const intervalo = entrada('number', mesa.estado.sorteio_intervalo, { min: 1, max: 999, required: true });
    const modo = seletor([['escolha', 'Escolha do jogador ou mestre'], ['escolha_mestre', 'Escolha só do mestre'],
        ['mestre', 'Sorteio liberado pelo mestre'],
        ['intervalo', 'Sorteio por intervalo']], mesa.estado.modo_monte ?? (mesa.estado.sorteio_intervalo ? 'intervalo' : 'escolha'));
    const maxMao=entrada('number',mesa.estado.max_cartas_mao,{min:1,max:100,placeholder:'Livre'});
    const maxEquipadas=entrada('number',mesa.estado.max_equipadas,{min:1,max:100,placeholder:'Livre'});
    const campoIntervalo = campo('Intervalo em turnos', intervalo, 'Ative as trocas por turno em Turnos e efeitos para usar o intervalo.');
    const atualizar = () => { campoIntervalo.hidden = intervalo.disabled = modo.value !== 'intervalo'; };
    modo.addEventListener('change', atualizar);
    atualizar();
    mesa.abrirFormulario('Regras da Mão', [
        campo('Limite de PA por nível', faixas,
            'Uma regra por linha. Ex.: 1:4 e 4:5 dão 4 PA nos níveis 1 a 3 e 5 PA a partir do nível 4.'),
        campo('Como puxar do Monte', modo), campoIntervalo,
        campo('Máximo de cartas na Mão (opcional)',maxMao),campo('Máximo de equipamentos em uso (opcional)',maxEquipadas),
        no('small', 'O sorteio considera as cartas que cabem na Mão.')
    ], 'Salvar regras', () => {
        const regras = {};
        for (const linha of faixas.value.split(/\r?\n/).map(l => l.trim()).filter(Boolean)) {
            const partes = linha.match(/^([1-9][0-9]{0,2})\s*:\s*([0-9]{1,4})$/);
            if (!partes || Object.hasOwn(regras, partes[1])) throw new Error('Use nível:PA, com cada nível em uma única linha.');
            regras[partes[1]] = Number(partes[2]);
        }
        return mesa.operar('regras_mao', { limites_mao: regras, modo_monte: modo.value,max_cartas_mao:numero(maxMao),max_equipadas:numero(maxEquipadas),
            sorteio_intervalo: intervalo.disabled ? null : numero(intervalo) });
    });
}

function cartasPossuidas(ficha) {
    return new Set([...(ficha?.mao ?? ficha?.cartas ?? []), ...(ficha?.monte ?? []), ...(ficha?.descarte ?? [])]);
}

function custoCartasIniciais(mesa, ficha) {
    const ids = cartasPossuidas(ficha);
    return mesa.estado.cartas.filter(c => !c.basica && ids.has(c.id))
        .reduce((total, c) => total + (c.pa ?? 0), 0);
}

function mostrarFormacao(mesa, ficha, podeEditar) {
    if (ficha.tipo !== 'jogador') return null;
    if (ficha.formacao_confirmada !== false) {
        if (!podeEditar) return null;
        const saldo=ficha.pontos_evolucao ?? 0;
        return grupo('rpg9-acoes', no('small', 'Pontos de evolução disponíveis: ' + saldo),
            ...(saldo>0 ? [botao('Distribuir pontos de evolução', () => editarFicha(mesa, { ficha, evoluir: true }))] : []));
    }
    const teto = mesa.estado.pa_cartas_iniciais ?? 4;
    const custo = custoCartasIniciais(mesa, ficha);
    const bloco = grupo('rpg9-bloco', no('strong', 'Formação em rascunho'),
        no('p', 'Cartas iniciais: ' + custo + '/' + teto + ' PA.'),
        no('small', 'Escolha as cartas liberadas pelo mestre e organize a Mão antes de confirmar a formação.'));
    if (podeEditar) bloco.append(botao('Confirmar formação', () => mesa.abrirFormulario('Confirmar formação', [
        no('p', 'Os atributos Base serão travados após a confirmação. Você poderá mudar o campo Atual e distribuir novos pontos quando subir de nível.')
    ], 'Confirmar escolhas', async () => {
        await mesa.operar('confirmar_formacao', { id: ficha.id, revisao: ficha.revisao });
        mesa.informar('Formação confirmada. Os atributos Base foram travados.');
    })));
    return bloco;
}

export function abrirFicha(mesa, id) {
    const { mestre, eu, fichas } = mesa.estado;
    const ficha = fichas.find(f => f.id === id);
    if (!ficha) return;
    const podeEditar = mestre || ficha.dono_id === eu;
    const pagina = no('div', null, 'rpg9-pilha');
    pagina.dataset.rpg9Ficha = id;
    const estadoInicial = mesa.estado;
    pagina.addEventListener('mesa:estado', () => {
        if (!mesa.dialogo.open || pagina.querySelector('[aria-busy="true"]')) return;
        const atual = mesa.estado;
        if (atual.turno !== estadoInicial.turno || atual.vez !== estadoInicial.vez
            || atual.trocas_por_turno !== estadoInicial.trocas_por_turno || atual.turnos_ativos !== estadoInicial.turnos_ativos
            || atual.modo_monte !== estadoInicial.modo_monte
            || atual.dado_livre !== estadoInicial.dado_livre || atual.pode_agir_cena !== estadoInicial.pode_agir_cena
            || ['estruturas','alvos_ataque','testes_pendentes'].some(k => JSON.stringify(atual[k]) !== JSON.stringify(estadoInicial[k]))
            || JSON.stringify(atual.fichas.find(f => f.id === id)) !== JSON.stringify(ficha)) abrirFicha(mesa, id);
    });
    if (situacaoFicha(ficha)) pagina.append(no('strong',situacaoFicha(ficha),'rpg9-condicao-ficha'));
    const formacao = mostrarFormacao(mesa, ficha, podeEditar);
    if (formacao) pagina.append(formacao);
    if (ficha.tipo !== 'modelo') pagina.append(fotoDaFicha(mesa, ficha, podeEditar));
    const temAjuste = campos => campos.some(([sigla]) => ficha.ajustes_ativos?.[sigla]);
    function linha(sigla, nome, base, atual, mostrarEmJogo) {
        const valores = [sigla + ' · ' + nome, base, atual];
        if (!mostrarEmJogo) return valores;
        const ajuste = ficha.ajustes_ativos?.[sigla];
        if (atual == null || !ajuste) return [...valores, atual];
        const efetivo = no('span');
        textoComEfeitos(mesa, efetivo, String(atual + ajuste.delta) + ' (E' + ajuste.numeros.join(',E') + ')');
        return [...valores, efetivo];
    }
    const ajudaEmJogo = (titulo, lista, valores) => {
        const mostrar = temAjuste(lista);
        return tabela([titulo, 'Base', 'Atual', ...(mostrar ? ['Em jogo'] : [])],
            lista.map(([sigla, nome]) => linha(sigla, nome, ...valores(sigla), mostrar)));
    };
    pagina.append(
        no('p', 'Nível ' + ficha.nivel + ' · ' + resumoForcas(ficha, mesa.estado.turnos_ativos !== false), 'rpg9-resultado'),
        ajudaEmJogo('Atributo', atributos, sigla => [
            ficha.atributos[sigla], ficha.atuais[sigla] ?? ficha.atributos[sigla]
        ]),
        ajudaEmJogo('Força', reservas, sigla => [ficha.forcas[sigla].maximo, ficha.forcas[sigla].atual])
    );
    const afinidadesProprias = resumoAfinidades(ficha.afinidades);
    if (afinidadesProprias.length) pagina.append(grupo('rpg9-bloco', no('h4', 'Afinidades próprias'),
        ...afinidadesProprias.map(linha => no('small', linha))));
    pagina.append(estruturasDaFicha(mesa, ficha, carta => regrasDaCarta(carta, mesa.estado)));
    if (mestre && ficha.tipo === 'modelo') {
        const inserir = botao('Inserir exemplares na cena', () => inserirModelo(mesa, ficha));
        inserir.disabled = !mesa.cenaId || mesa.estado.pode_agir_cena === false;
        pagina.append(inserir);
    } else if (mestre && ficha.tipo === 'npc') {
        pagina.append(botao('Criar NPC a partir desta ficha', () => editarFicha(mesa, { tipo: 'npc', modelo: ficha })));
    }
    if (mestre) {
        const recompensas = painelRecompensas(mesa, ficha);
        if (recompensas) pagina.append(recompensas);
    }
    const efeitos = efeitosNaFicha(mesa, ficha, () => abrirFicha(mesa, id));
    if (efeitos) pagina.append(efeitos);
    const condicoes = condicoesNaFicha(mesa, ficha, () => abrirFicha(mesa, id));
    if (condicoes) pagina.append(condicoes);
    if (mestre && ficha.tipo !== 'modelo') {
        const ajustes = atributos.flatMap(([sigla, nome]) => {
            const atual = ficha.atuais[sigla];
            const base = ficha.atributos[sigla];
            const delta = atual != null && base != null ? atual - base : 0;
            if (delta) return [nome + ' ' + (delta > 0 ? '+' : '−') + Math.abs(delta)];
            return atual != null && base == null ? [nome + ' ' + atual + ' (sem Base)'] : [];
        });
        if (ajustes.length) pagina.append(no('small', 'Ajustes atuais · ' + ajustes.join(' · ')));
    }
    if (ficha.itens_livres) pagina.append(no('h3', 'Itens livres'), no('p', ficha.itens_livres, 'rpg9-texto'));
    if (ficha.notas) pagina.append(no('h3', 'Anotações'), no('p', ficha.notas, 'rpg9-texto'));
    pagina.append(grupo('rpg9-acoes',
        ...(podeEditar ? [
            botao('Editar ficha', () => editarFicha(mesa, { ficha })),
            ...(mestre&&ficha.tipo!=='modelo'?[botao('Salvar como modelo',()=>salvarComoModelo(mesa,ficha))]:[]),
            botao('Imprimir ficha / PDF',b=>mesa.executar(b,()=>imprimirFicha(mesa,ficha))),
            botao('Importar para esta ficha', () => importarFicha(mesa,{ficha}))
        ] : []),
        botao('Exportar Excel', b => mesa.executar(b, () => exportarFichaExcel(ficha, codigosDaFicha(mesa,ficha), mesa.estado.pontos_iniciais, posicoesDaFicha(mesa,ficha), regraPE(mesa.estado))))
    ));
    pagina.append(cartasDaFicha(mesa, ficha, podeEditar));
    mesa.abrirDialogo(ficha.nome, pagina);
}

function cartasDaFicha(mesa, ficha, podeEditar) {
    const { cartas, turno, trocas_por_turno: porTurno, mestre, vez, eu, modo_monte: modoMonte = 'escolha' } = mesa.estado;
    const { id, tipo } = ficha;
    const rascunho = tipo === 'jogador' && ficha.formacao_confirmada === false;
    const usaTurnos = porTurno && !rascunho && tipo !== 'modelo';
    const escolheDoMonte = rascunho || tipo === 'modelo' || modoMonte === 'escolha'
        || (mestre && modoMonte === 'escolha_mestre');
    const trocou = usaTurnos && ficha.ultima_troca_cartas === turno;
    const podeTrocar = podeEditar && (mestre || (mesa.estado.pode_agir_cena !== false && ficha.na_cena !== false)) && !trocou && (!usaTurnos || mestre || !vez || vez === eu);
    const mao = new Set(ficha.mao ?? ficha.cartas);
    const monte = new Set(ficha.monte ?? []);
    const descarte = new Set(ficha.descarte ?? []);
    const prontas = new Set(ficha.cartas);
    const podeEquipar = podeEditar && (mestre || (mesa.estado.pode_agir_cena !== false && ficha.na_cena !== false));
    const equipadas = cartas.filter(c => mao.has(c.id) && ficha.estoque?.[c.id]?.empunhada);
    const permitidas = new Set(ficha.cartas_disponiveis ?? []);
    const painel = grupo('rpg9-pilha');
    const limite = ficha.limite_mao;
    const custo = ficha.custo_mao ?? 0;
    const nivelOk = carta => tipo !== 'jogador' || carta.basica || ficha.nivel >= nivelCarta(carta);
    const cabe = carta => nivelOk(carta) && (limite == null || custo + (carta.pa ?? 0) <= limite);
    const mover = async (b, carta, movimento) => mesa.executar(b, async () => {
        await mesa.operar('vinculo', { ficha_id: id, carta_id: carta, movimento, turno, revisao: ficha.revisao });
        abrirFicha(mesa, id);
    });
    const botaoMover = (texto, carta, movimento, habilitado = true) => {
        const botaoCarta = botao(texto, b => mover(b, carta.id, movimento));
        botaoCarta.disabled = !habilitado;
        botaoCarta.setAttribute('aria-label', texto + ' ' + carta.nome);
        return botaoCarta;
    };
    const peca = (carta, naMao, descartada = false) => {
        const linha = no('li');
        linha.append(botao(carta.nome, b => abrirCarta(mesa, carta.id, b, { voltar: () => abrirFicha(mesa, id) }), 'rpg9-link'));
        if (carta.identificacao) linha.append(no('small',rotuloIdentificacao(carta)),botao('Identificar',()=>abrirIdentificacao(mesa,id,carta.id,c=>regrasDaCarta(c,mesa.estado))));
        if (carta.pa != null) linha.append(no('small', carta.pa + ' PA'));
        if (!carta.basica) linha.append(no('small', 'Nv. ' + nivelCarta(carta) + (nivelOk(carta) ? '' : ' · Nível insuficiente')));
        if (naMao && !prontas.has(carta.id)) linha.append(no('small', 'Pronta no próximo turno'));
        const bloqueio = motivoRestricao(ficha, 'usar', carta);
        if (naMao && bloqueio) linha.append(no('small', bloqueio));
        if (naMao && prontas.has(carta.id) && reservaPa(carta)) linha.append(no('small', 'Reserva por turno'));
        const estoque = ficha.estoque?.[carta.id] ?? {};
        linha.append(...requisitosDoItem(carta.uso).map(requisito => no('small', requisito)));
        if (estoque.excecao_equipamento) linha.append(no('small', 'Exceção autorizada pelo mestre'));
        if (naMao && estoque.empunhada && prontas.has(carta.id)) {
            linha.append(...resumoAfinidades(carta.uso?.afinidades).map(linha => no('small', linha)));
        }
        const vinculada = Boolean(estoque.vinculo_obrigatorio);
        if (vinculada) linha.append(no('strong', 'Vínculo obrigatório ativo'),
            no('small', 'Só o mestre pode liberar. A carta fica com este personagem.'));
        if (podeEditar) {
            if (mestre && vinculada) linha.append(botaoMover('Liberar vínculo', carta, 'liberar_vinculo'));
            else if (mestre && tipo !== 'modelo' && !descartada && estoque.quantidade > 0 && carta.uso?.vinculo_obrigatorio) {
                linha.append(botaoMover('Vincular por ordem do mestre', carta, 'vincular_obrigatorio'));
            }
            const limitado=carta.uso?.consumo || carta.uso?.cargas || carta.uso?.destino === 'consumir';
            if (carta.uso?.estrutura || carta.uso?.desgaste) {
                const partes = [];
                if (carta.uso.estrutura) partes.push('Estrutura '+(estoque.estrutura ?? carta.uso.estrutura)+'/'+carta.uso.estrutura);
                if (carta.uso.desgaste) partes.push('Desgaste '+(estoque.desgaste ?? 0));
                linha.append(no('small',partes.join(' · ')));
                if (mestre) linha.append(botao('Reparar ou ajustar', () => {
                    const vida=entrada('number',estoque.estrutura ?? carta.uso.estrutura,{min:0,max:carta.uso.estrutura}), uso=entrada('number',estoque.desgaste ?? 0,{min:0,max:9999});
                    mesa.abrirFormulario(carta.nome,[...(carta.uso.estrutura ? [campo('Estrutura atual',vida)] : []),...(carta.uso.desgaste ? [campo('Desgaste acumulado',uso)] : [])],
                        'Salvar reparo',()=>mesa.operar('vinculo',{ficha_id:id,carta_id:carta.id,movimento:'reparar',estrutura:numero(vida),desgaste:numero(uso),revisao_estoque:ficha.revisao}));
                }));
            }
            if (mestre && !vinculada && estoque.quantidade!==0 && ficha.tipo!=='modelo' && !rascunho) linha.append(botao('Transferir', () => {
                const disponiveis=mesa.estado.fichas.filter(f => f.id!==id && f.tipo!=='modelo' && (!f.estoque?.[carta.id] || (f.estoque[carta.id].quantidade===0 && f.descarte?.includes(carta.id))) && (f.tipo!=='jogador' || f.formacao_confirmada));
                if (!disponiveis.length) {mesa.abrirDialogo('Transferir '+carta.nome,no('p','Nenhuma outra ficha está disponível para receber esta carta.'));return;}
                const nova=seletor(disponiveis.map(f=>[f.id,f.nome]));
                mesa.abrirFormulario('Transferir '+carta.nome,[campo('Ficha que recebe no Monte',nova)],'Transferir carta',()=>mesa.operar('vinculo',{ficha_id:id,carta_id:carta.id,movimento:'transferir',destino:nova.value}));
            }));
            if (!limitado && estoque.quantidade===0) linha.append(no('small','Sem exemplar nesta ficha'));
            if (limitado) linha.append(no('small',(estoque.quantidade ?? 1)+' dose(s) ou carga(s)'));
            if (!limitado && estoque.quantidade > 1) linha.append(no('small', 'Quantidade · ' + estoque.quantidade));
            if (mestre && estoque.quantidade != null) linha.append(botao('Ajustar quantidade', () => {
                const qt=entrada('number',estoque.quantidade ?? 1,{min:0,max:9999,required:true});
                mesa.abrirFormulario('Quantidade · '+carta.nome,[campo('Quantidade desta ficha',qt)],'Salvar',() => mesa.operar('vinculo',
                    {ficha_id:id,carta_id:carta.id,movimento:'quantidade',quantidade:numero(qt),revisao_estoque:ficha.revisao}));
            }));
            if (mestre && tipo !== 'modelo' && estoque.quantidade > 0 && !descartada && requisitosDoItem(carta.uso).length) {
                linha.append(botao(estoque.excecao_equipamento ? 'Retirar exceção' : 'Autorizar exceção', () => {
                    const autorizar = !estoque.excecao_equipamento;
                    mesa.abrirFormulario((autorizar ? 'Autorizar' : 'Retirar') + ' exceção · ' + carta.nome,
                        [no('p', 'A exceção deste exemplar abrange capacidade corporal e atributos Base. O vínculo obrigatório continua ativo.')],
                        'Salvar exceção', () => mesa.operar('vinculo', {
                            ficha_id: id, carta_id: carta.id, movimento: 'excecao_equipamento', revisao: ficha.revisao, autorizar
                        }));
                }));
            }
            if (naMao && prontas.has(carta.id) && carta.uso?.empunhar) {
                const habilitado = podeEquipar && (estoque.empunhada ? !vinculada : nivelOk(carta) && estoque.quantidade !== 0);
                linha.append(botaoMover(estoque.empunhada ? 'Desequipar' : 'Equipar', carta,
                    estoque.empunhada ? 'desequipar' : 'empunhar', habilitado));
                const substituiveis = equipadas.filter(c => c.id !== carta.id && !ficha.estoque[c.id].vinculo_obrigatorio);
                if (!estoque.empunhada && habilitado && substituiveis.length) linha.append(botao('Trocar equipamento', () => {
                    const retirar = seletor(substituiveis.map(c => [c.id, c.nome]));
                    mesa.abrirFormulario('Equipar ' + carta.nome, [campo('Retirar equipamento em uso', retirar)],
                        'Trocar', () => mesa.operar('vinculo', { ficha_id: id, carta_id: carta.id,
                            movimento: 'empunhar', trocar_carta_id: retirar.value, turno, revisao: ficha.revisao }));
                }));
            }
            if (descartada) linha.append(botaoMover('Recuperar', carta, 'recuperar', podeTrocar && cabe(carta) && estoque.quantidade!==0));
            else if (naMao) linha.append(botaoMover('Guardar', carta, 'guardar', podeTrocar && !vinculada), botaoMover('Descartar',carta,'descartar',podeTrocar && !vinculada));
            else if (escolheDoMonte) linha.append(botaoMover(!nivelOk(carta) ? 'Nível insuficiente' : cabe(carta) ? 'Preparar' : 'Sem espaço na Mão',
                carta, 'preparar', podeTrocar && cabe(carta)));
            if (rascunho) linha.append(botaoMover('Retirar da formação', carta, 'retirar', !vinculada));
        }
        return linha;
    };
    painel.append(no('small', ocupacaoDoEquipamento(ficha, equipadas)));
    painel.append(grupo('rpg9-linha', no('h3', 'Mão'), no('strong', limite == null ? custo + ' PA' : custo + '/' + limite + ' PA')),
        no('small', usaTurnos ? 'Guarde ou prepare uma carta por turno. Uma carta preparada fica pronta no próximo turno.'
            : 'As cartas preparadas ficam prontas imediatamente.'));
    if (trocou) painel.append(no('small', 'Esta ficha já trocou uma carta neste turno.'));
    else if (usaTurnos && !podeTrocar && podeEditar) painel.append(no('small', 'Aguarde a sua vez para trocar cartas.'));
    for (const [posicao, ids, naMao] of [['mao', mao, true], ['monte', monte, false]]) {
        const lista = cartas.filter(carta => ids.has(carta.id));
        if (!naMao) {
            const instrucao = escolheDoMonte ? 'Cartas que você pode consultar e preparar.'
                : {
                    escolha_mestre: 'O mestre escolhe qual carta vai para a Mão.',
                    mestre: 'O mestre libera o sorteio para esta ficha.',
                    intervalo: 'As cartas podem ser sorteadas no avanço dos turnos.'
                }[modoMonte];
            painel.append(no('h3', 'Monte'), no('small', instrucao));
        }
        painel.append(lista.length ? listarPorCategoria(mesa, id + '/' + posicao, lista, carta => peca(carta, naMao))
            : textoVazio(naMao ? 'A Mão está vazia.' : ficha.monte_quantidade ? 'Monte oculto · ' + ficha.monte_quantidade + ' carta(s).' : 'O Monte está vazio.'));
    }

    painel.append(no('h3','Descarte visível'));
    if (mestre && descarte.size) painel.append(botao('Reembaralhar no Monte', () => {
        mesa.abrirFormulario('Reembaralhar descarte',[no('p','Devolver ao Monte as cartas disponíveis do descarte de '+ficha.nome+'?')],
            'Reembaralhar',()=>mesa.operar('reembaralhar',{ficha_id:id,revisao:ficha.revisao}));
    }));
    const descartadas=cartas.filter(c => descarte.has(c.id));
    painel.append(descartadas.length ? listarPorCategoria(mesa,id+'/descarte',descartadas,c=>peca(c,false,true)) : textoVazio('Nenhuma carta descartada.'));
    const disponiveis = cartas.filter(carta => permitidas.has(carta.id) && !mao.has(carta.id) && !monte.has(carta.id) && !descarte.has(carta.id));
    if (podeEditar && disponiveis.length) {
        const escolher = seletor([['', 'Escolha uma carta']], '');
        for (const [, [categoria, itens]] of agruparCartas(mesa, disponiveis)) {
            const opcoes = no('optgroup');
            opcoes.label = categoria;
            opcoes.append(...itens.map(c => new Option(c.nome + ' · ' + c.codigo + ' · ' + (c.pa ?? 0) + ' PA · Nv. ' + nivelCarta(c), c.id)));
            escolher.append(opcoes);
        }
        escolher.required = true;
        const formulario = no('form', null, 'rpg9-grade');
        const receber = no('button', rascunho ? 'Acrescentar à formação' : 'Receber no Monte');
        receber.type = 'submit';
        formulario.append(campo(rascunho ? 'Cartas liberadas para a formação' : 'Cartas liberadas pelo mestre', escolher), receber);
        formulario.addEventListener('submit', evento => {
            evento.preventDefault();
            const carta = disponiveis.find(c => c.id === escolher.value);
            if (carta && rascunho && !nivelOk(carta)) { mesa.informar('Esta carta exige nível ' + nivelCarta(carta) + '.'); return; }
            if (carta) mover(receber, carta.id, rascunho && cabe(carta) ? 'preparar' : 'receber');
        });
        painel.append(formulario);
    }
    return painel;
}

function codigosDaFicha(mesa, ficha) {
    const ids = cartasPossuidas(ficha);
    return mesa.estado.cartas.filter(c => ids.has(c.id)).map(c => c.codigo);
}

function posicoesDaFicha(mesa,ficha) {
    const mao = new Set(ficha.mao ?? []), descarte = new Set(ficha.descarte ?? []);
    return Object.fromEntries(mesa.estado.cartas.filter(c => ficha.estoque?.[c.id]).map(c => [c.codigo, {
        ...ficha.estoque[c.id], zona: mao.has(c.id) ? 'mao' : descarte.has(c.id) ? 'descarte' : 'monte'
    }]));
}

function importarFicha(mesa, {ficha, tipo} = {}) {
    const arquivo = entrada('file','',{accept:'.xlsx', required:true});
    const form = no('form', null, 'rpg9-pilha');
    const ler = no('button','Ler Excel');
    ler.type = 'submit';
    form.append(campo('Arquivo Excel do RPG 9',arquivo),ler);
    form.addEventListener('submit', evento => {
        evento.preventDefault();
        mesa.executar(ler,async () => editarFicha(mesa,{ficha,tipo,importada:await lerFichaExcel(arquivo.files[0])}));
    });
    mesa.abrirDialogo(ficha ? 'Importar para ' + ficha.nome : 'Importar ficha Excel',form);
}

function editorDeCartas(mesa, iniciais) {
    const linhas = no('div',null,'rpg9-pilha');
    const adiciona = botao('Adicionar ID', () => inserir('').focus());
    const painel = grupo('rpg9-pilha', linhas, adiciona);
    const campos = () => [...linhas.querySelectorAll('input')];
    function verificar() {
        const cards = new Map(mesa.estado.cartas.filter(c => !c.basica).map(c => [c.codigo, c]));
        const usados = new Set();
        let erro = false;
        for (const input of campos()) {
            const id = normalizarCodigo(input.value);
            const item = input.closest('.rpg9-bloco');
            const msg = item.querySelector('output');
            const consulta = item.querySelector('[data-consultar-carta]');
            const previa = item.querySelector('[data-previa-carta]');
            const carta = cards.get(id);
            if (consulta.dataset.consultarCarta !== (carta?.id ?? '')) {
                consulta.dataset.consultarCarta = carta?.id ?? '';
                consulta.setAttribute('aria-expanded', 'false');
                previa.hidden = true;
                previa.replaceChildren();
            }
            consulta.hidden = !carta;
            const falha = id && (usados.has(id) ? 'ID repetido' : !cards.has(id) ? 'Carta inexistente ou indisponível' : '');
            if (id) usados.add(id);
            input.setAttribute('aria-invalid', String(Boolean(falha)));
            msg.textContent = falha ? '⚠ ' + falha : carta?.nome ?? '';
            erro ||= Boolean(falha);
        }
        return !erro;
    }
    function inserir(valor) {
        if (campos().length >= maxCartas) return campos().at(-1);
        const input = entrada('text',valor,{maxLength:40});
        const status = no('output');
        status.setAttribute('aria-live','polite');
        const item = grupo('rpg9-bloco');
        const previa = grupo('rpg9-pilha');
        previa.dataset.previaCarta = '';
        previa.hidden = true;
        const consulta = botao('Consultar carta', controle => {
            if (!previa.hidden) {
                previa.hidden = true;
                controle.setAttribute('aria-expanded', 'false');
                return;
            }
            const id = controle.dataset.consultarCarta;
            if (!id) return;
            mesa.executar(controle, async () => {
                const carta = await mesa.rpc('rpg9_carta', { p_carta: id });
                if (controle.dataset.consultarCarta !== id || !item.isConnected) return;
                previa.replaceChildren(no('h4', carta.nome), conteudoCarta(carta, mesa.estado));
                previa.hidden = false;
                controle.setAttribute('aria-expanded', 'true');
            });
        });
        consulta.dataset.consultarCarta = '';
        consulta.setAttribute('aria-expanded', 'false');
        item.append(grupo('rpg9-linha',campo('ID da carta',input),botao('Remover ID',() => {
            item.remove();
            adiciona.disabled=false;
            verificar();
        })), grupo('rpg9-linha', status, consulta), previa);
        linhas.append(item);
        input.addEventListener('input',verificar);
        adiciona.disabled=campos().length >= maxCartas;
        verificar();
        return input;
    }
    iniciais.forEach(inserir);
    return {painel, ler:() => {
        if (!verificar()) throw new Error('Corrija os IDs de cartas marcados com ⚠ antes de salvar.');
        return campos().map(c => normalizarCodigo(c.value)).filter(Boolean);
    }};
}

export function editarFicha(mesa, { ficha, modelo, tipo = 'jogador', importada, evoluir = false, incluirNaCena } = {}) {
    const base = importada ?? ficha ?? modelo;
    const { mestre, pontos_iniciais: pontosIniciais = 6 } = mesa.estado;
    const jogador = (ficha?.tipo ?? tipo) === 'jogador';
    const rascunho = jogador && (!ficha || ficha.formacao_confirmada === false);
    const nivelTravado = evoluir || !mestre;
    const basesTravadas = jogador && !rascunho && !mestre && !evoluir;
    const sugestao = basesTravadas || evoluir ? ficha : base;
    const cartas = !jogador || rascunho || importada?.codigos?.length
        ? editorDeCartas(mesa, importada?.codigos ?? codigosDaFicha(mesa, ficha??modelo))
        : null;
    const recuperar = mestre && Object.keys(importada?.posicoes ?? {}).length ? marcar('Restaurar as zonas, o preparo e as quantidades do Excel', 'sim', !ficha) : null;
    const nome = entrada('text', base?.nome, { required: true, maxLength: 80 });
    const nomeMapa = mestre && (ficha?.tipo ?? tipo) === 'npc'
        ? entrada('text', ficha?.nome_mapa, { maxLength: 18 }) : null;
    const afinidades = mestre && !jogador && ['npc','modelo'].includes(ficha?.tipo ?? tipo)
        ? editorAfinidades(ficha?.afinidades ?? modelo?.afinidades, 'Estas regras fazem parte da criatura e se somam às fontes vinculadas e equipadas.') : null;
    const modeloEmEdicao = (ficha?.tipo ?? tipo) === 'modelo';
    const tipoModelo = modeloEmEdicao ? seletor(tiposModelo, ficha?.modelo_tipo ?? modelo?.modelo_tipo ?? 'jogador') : null;
    const anatomia = mestre && !evoluir ? editorAnatomia(ficha?.anatomia ?? modelo?.anatomia) : null;
    const estruturas = !ficha && mestre ? seletoresEstruturais(mesa.estado, modelo) : null;
    if (modelo?.tipo === 'npc') nome.value = modelo.nome + ' (cópia)';
    const nivelInicial = nivelTravado ? ficha?.nivel ?? 1 : base?.nivel ?? 1;
    const nivel = entrada('number', nivelInicial, { min: 1, max: 999, required: true, readOnly: nivelTravado });
    const paPadrao = n => 2 + Math.floor((n - 1) / 3);
    const paAnterior = ficha?.pa_turno ?? base?.pa_turno ?? paPadrao(nivelInicial);
    const pa = entrada('number', base?.pa === paAnterior && mestre && !evoluir ? null : ficha?.pa ?? base?.pa,
        { readOnly: !mestre || evoluir });
    if (importada && mestre && !evoluir) pa.value = importada.pa ?? '';
    let paEditado = Boolean(importada);
    pa.addEventListener('input', () => { paEditado = true; });
    const podeAjustarBase = mestre && !evoluir;
    const paManual = entrada('number', base?.pa_turno_manual ?? (!ficha && importada && base.pa_turno !== paPadrao(nivelInicial)
        ? base.pa_turno : null), { min: 0 });
    const paTurno = no('output');
    const pontos = no('output', null, 'rpg9-orcamento');
    pontos.setAttribute('aria-live', 'polite');
    const notas = entrada('textarea', base?.notas, { maxLength: 4000, rows: 4 });
    const itens = entrada('textarea', base?.itens_livres ?? ficha?.itens_livres, { maxLength: 4000, rows: 3 });

    const camposAtributos = atributos.map(([sigla, rotulo]) => {
        const anterior = ficha?.atributos[sigla] ?? 0;
        const original = entrada('number', sugestao ? sugestao.atributos[sigla] : 0,
            { min: evoluir ? anterior : -9999, max: 9999, readOnly: basesTravadas });
        const atual = entrada('number', base?.atuais[sigla], { min: -9999, max: 9999 });
        original.setAttribute('aria-label', rotulo + ' base');
        atual.setAttribute('aria-label', rotulo + ' atual');
        return { sigla, rotulo, original, atual, anterior };
    });
    const camposForcas = reservas.map(([sigla, , conjunto]) => {
        const forca = base?.forcas[sigla];
        const acompanha = !importada && forca?.atual === forca?.maximo;
        const atual = entrada('number', acompanha ? null : forca?.atual);
        const limite = entrada('number', podeAjustarBase ? forca?.limite : ficha?.forcas[sigla]?.limite, { min: 1 });
        const maximo = no('output');
        atual.setAttribute('aria-label', sigla + ' atual');
        limite.setAttribute('aria-label', sigla + ' base manual');
        return { sigla, conjunto, atual, limite, maximo };
    });

    function atualizarForcas() {
        for (const forca of camposForcas) {
            const valores = forca.conjunto.map(sigla => numero(camposAtributos.find(a => a.sigla === sigla).original));
            const calculado = valores.includes(null) || numero(nivel) == null
                ? null
                : Math.max(1, 2 * (valores.reduce((soma, valor) => soma + valor, 0) + numero(nivel)));
            const maximo = numero(forca.limite) ?? calculado;
            forca.maximo.textContent = maximo ?? '—';
            forca.atual.placeholder = maximo ?? '—';
        }
        const n = numero(nivel) ?? 1;
        const basePa = (podeAjustarBase ? numero(paManual) : ficha?.pa_turno_manual) ?? paPadrao(n);
        paTurno.value = String(basePa);
        pa.placeholder = String(basePa);
        const valores = camposAtributos.map(a => numero(a.original) ?? 0);
        const gastos = valores.reduce((total, v) => total + custoEvolucao(0,Math.max(0,v)), 0)
            - Math.min(4, valores.reduce((total, v) => total + Math.max(0,-v), 0));
        const orcamento = pontosIniciais + peAteNivel(n,regraPE(mesa.estado));
        const ganhos = camposAtributos.reduce((total, a) => total + custoEvolucao(a.anterior,numero(a.original) ?? a.anterior), 0);
        const saldo = evoluir ? ficha.pontos_evolucao - ganhos : orcamento - gastos;
        pontos.value = evoluir ? 'Pontos de evolução restantes: ' + saldo
            : 'Saldo de atributos: ' + saldo + ' · ' + gastos + ' de ' + orcamento + ' pontos usados';
        pontos.dataset.excedido = String(saldo < 0);
        for (const atributo of camposAtributos) atributo.atual.placeholder = atributo.original.value || '—';
    }

    const painelAtributos = tabela(['Atributo', 'Base', 'Atual'], camposAtributos.map(a => [
        a.sigla + ' · ' + a.rotulo + (evoluir ? ' (próximo: ' + Math.max(1,a.anterior+1) + ' PE)' : ''), a.original, a.atual
    ]));
    const painelForcas = tabela(['Força', 'Base', 'Atual'], camposForcas.map(f => [
        f.sigla, f.maximo, f.atual
    ]));
    const ajustes = no('details', null, 'rpg9-categoria');
    ajustes.append(no('summary','Ajustar bases manualmente'), grupo('rpg9-grade',
        ...camposForcas.map(f => campo(f.sigla + ' base manual', f.limite)), campo('PA por turno manual', paManual)));
    ajustes.addEventListener('input', atualizarForcas);
    painelAtributos.addEventListener('input', atualizarForcas);
    painelForcas.addEventListener('input', atualizarForcas);
    nivel.addEventListener('input', atualizarForcas);
    atualizarForcas();

    function cartasDoFormulario() {
        if (!cartas) return {};
        const codigos = cartas.ler();
        if (!recuperar?.querySelector('input').checked) return {codigos_cartas:codigos};
        return {codigos_cartas:codigos, posicoes_cartas:Object.fromEntries(codigos.filter(id => importada.posicoes[id]).map(id => [id,importada.posicoes[id]]))};
    }

    const titulo = evoluir ? 'Distribuir pontos · ' + ficha.nome
        : ficha ? 'Editar ' + ficha.nome : modeloEmEdicao ? 'Cadastrar modelo'
            : tipo === 'npc' ? (incluirNaCena ? 'Cadastrar NPC nesta cena' : 'Cadastrar NPC') : 'Criar personagem';
    mesa.abrirFormulario(titulo, [
        campo(modeloEmEdicao ? 'Nome do modelo' : 'Nome do personagem', nome),
        ...(nomeMapa ? [campo('Nome curto no mapa', nomeMapa,
            'Opcional. Aparece na vista compacta para quem já pode ver o pino. Em branco, o mapa abrevia quando necessário.')] : []),
        ...(tipoModelo ? [campo('Modelo de', tipoModelo)] : []), ...(estruturas ? [estruturas.painel] : []),
        grupo('rpg9-grade', campo('Nível', nivel), campo('PA por turno', paTurno), campo('PA atual', pa, 'Saldo antes de descontar as proteções equipadas.')),
        no('h3', 'Forças'), painelForcas, ...(podeAjustarBase ? [ajustes] : []),
        no('h3', 'Atributos'),
        no('small', 'Atual em branco acompanha a base. Base em branco indica atributo ausente.'),
        ...(rascunho ? [pontos, no('small', pontosIniciais + ' PE no nível 1; ganhos adicionais conforme a regra da mesa. Aumentar para 1 custa 1, para 2 custa 2 etc. Limitações devolvem até quatro pontos.')] : []),
        ...(basesTravadas ? [no('small', 'Formação confirmada. Você pode editar os valores atuais.')] : []),
        ...(evoluir ? [pontos, no('small', 'Aumente os valores Base: 4 → 5 custa 5 PE; 5 → 6 custa 6 PE. Cada passo custa pelo menos 1. Os pontos restantes ficam guardados.')] : []),
        painelAtributos,
        ...(afinidades ? [afinidades.painel] : []),
        ...(anatomia ? [anatomia.painel] : []),
        campo('Itens livres', itens, 'Ex.: tocha, corda ou mapa do lago.'),
        campo('Anotações', notas),
        ...(ficha ? [botao('Ver Mão e Monte', () => abrirFicha(mesa, ficha.id))] : []),
        ...(cartas ? [no('h3', 'Cartas por ID'),
            no('small', rascunho || !jogador
                ? 'Consulte as cartas pelo ID. A aba Cartas lista os IDs disponíveis.'
                : 'Os novos IDs liberados entram no Monte. A Mão e as cartas já recebidas são mantidas.'),
            cartas.painel, ...(recuperar ? [recuperar] : [])] : [])
    ], evoluir ? 'Aplicar pontos de evolução' : rascunho ? 'Salvar rascunho' : 'Salvar ficha', () => mesa.operar('ficha', {
        id: ficha?.id, revisao: ficha?.revisao, tipo, nome: nome.value, evoluir, incluir_na_cena: incluirNaCena,
        ...(nomeMapa && { nome_mapa: nomeMapa.value }),
        modelo_id: modelo?.id, ...(tipoModelo && { modelo_tipo: tipoModelo.value }), ...(anatomia && { anatomia: anatomia.ler() }),
        nivel: numero(nivel), pa: paEditado ? numero(pa) : null, pa_turno: numero(paManual),
        notas: notas.value, itens_livres: itens.value, ...(afinidades && { afinidades: afinidades.ler() }), ...cartasDoFormulario(), ...(estruturas && { estruturas: estruturas.ler() }),
        atributos: Object.fromEntries(camposAtributos.map(a => [a.sigla, numero(a.original)])),
        atuais: Object.fromEntries(camposAtributos.map(a => [a.sigla, numero(a.atual)])),
        forcas: Object.fromEntries(camposForcas.map(f => [f.sigla, { limite: numero(f.limite), atual: numero(f.atual) }]))
    }));
}

export function mostrarCartas(mesa) {
    const { mestre, cartas, administrador } = mesa.estado;
    const painel = no('section', null, 'rpg9-pilha');
    const cabecalho = grupo('rpg9-linha', no('h3', mestre ? 'Acervo de cartas' : 'Cartas disponíveis'));
    if (mestre) cabecalho.append(grupo('rpg9-acoes',
        botao('Cadastrar carta', () => editarCarta(mesa), 'rpg9-primario'),
        botao('Cadastrar ação básica', () => editarCarta(mesa, null, { basica: true })),
        botao('Categorias', () => editarCategorias(mesa))));
    if (cartas.length) cabecalho.append(botao('Imprimir cartas', () => escolherImpressao(mesa,visualDaCarta)));
    if (mestre) cabecalho.append(botao('Banco de cartas', b => mesa.executar(b, () => abrirBanco(mesa))));
    painel.append(cabecalho);
    if (mestre && administrador) {
        const modelo = no('a','Baixar molde TXT','rpg9-link');
        modelo.href = './modelo-cartas-rpg9.txt?v=4';
        modelo.download = 'modelo-cartas-rpg9.txt';
        painel.append(grupo('rpg9-acoes',modelo,botao('Importar cartas por TXT', () => importarCartas(mesa))));
    } else if (mestre) {
        painel.append(botao('Ativar administração da plataforma', () => ativarAdministracao(mesa)));
    }
    if (!cartas.length) painel.append(textoVazio('Nenhuma carta disponível por enquanto.'));
    else painel.append(listarPorCategoria(mesa, 'acervo', cartas, carta => {
        const linha = no('li');
        linha.append(
            botao(carta.nome, b => abrirCarta(mesa, carta.id, b, { editar: mestre }), 'rpg9-link'),
            no('small', carta.codigo + (mesa.estado.conjuntos_inativos?.includes(carta.id) ? ' · Expansão desabilitada' : '') + (carta.basica ? ' · Ação básica' : carta.inicial && mestre ? ' · Na criação' : ''))
        );
        return linha;
    }));
    return painel;
}

function editarCategorias(mesa) {
    const categorias = mesa.estado.categorias_cartas ?? [];
    const selecao = seletor([['', 'Nova categoria'], ...categorias.map(c => [c.id, c.nome])], '');
    const nome = entrada('text', '', { required: true, maxLength: 60 });
    const selecionada = () => categorias.find(c => c.id === selecao.value);
    selecao.addEventListener('change', () => { nome.value = selecionada()?.nome ?? ''; });
    mesa.abrirFormulario('Categorias de cartas', [
        campo('Categoria', selecao),
        campo('Nome da categoria', nome)
    ], 'Salvar categoria', () => mesa.operar('categoria', {
        id: selecao.value || null, nome: nome.value.trim(), nome_anterior: selecionada()?.nome
    }));
}

function ativarAdministracao(mesa) {
    const codigo = entrada('password','',{required:true, minLength:48,maxLength:48,autocomplete:'off'});
    mesa.abrirFormulario('Ativar administração da plataforma', [campo('Chave de ativação',codigo)],
        'Ativar', async () => {
            const {error} = await mesa.banco.rpc('rpg9_ativar_administracao',{p_codigo:codigo.value.trim()});
            if (error) throw error;
            await mesa.atualizar();
            mesa.informar('Administração da plataforma ativada.');
        });
}

function importarCartas(mesa) {
    const arquivo = entrada('file','',{accept:'.txt',required:true});
    mesa.abrirFormulario('Importar cartas por TXT', [
        campo('Arquivo TXT das cartas',arquivo),
        no('small','Use o molde. A importação cadastra cartas novas nesta sala.')
    ],'Cadastrar cartas', async () => {
        const ficheiro = arquivo.files[0];
        if (!/\.txt$/i.test(ficheiro.name) || ficheiro.size > 786432) throw new Error('Escolha um TXT de até 768 KB.');
        const conteudo = new TextDecoder('utf-8',{fatal:true}).decode(await ficheiro.arrayBuffer());
        const cartas = conteudo.split(/\r?\n/).flatMap((linha,i) => {
            if (!linha.trim() || linha.trimStart().startsWith('#')) return [];
            try { return [JSON.parse(linha)]; }
            catch { throw new Error('Linha ' + (i+1) + ' fora do formato do molde.'); }
        });
        const quantidade = await mesa.rpc('rpg9_importar_cartas',{p_cartas:cartas});
        await mesa.atualizar();
        mesa.informar(quantidade + ' carta(s) cadastrada(s).');
    });
}

export function regrasDaCarta(carta, estado) {
    const corpo = requisitosDoItem(carta.uso).map(requisito => no('strong', requisito));
    if (carta.tatica) corpo.push(no('strong', regraTatica(carta.tatica)));
    if (!carta.basica && nivelCarta(carta) > 1) corpo.push(no('small', 'Nível mínimo · ' + nivelCarta(carta)));
    const r = carta.invocacao ?? estado?.cartas?.find(k => k.id === carta.id)?.invocacao;
    if (r) {
        const unidade = r.quantidade === 1 ? r.unidade.slice(0,-1) : r.unidade;
        corpo.push(no('strong', 'Invoca ' + r.especie + ' · ' + r.quantidade + ' ' + unidade),
            no('small', 'Controle inicial do ' + (r.controle === 'mestre' ? 'mestre' : 'controlador da origem') +
                '. Começa ao confirmar o desfecho na cena aberta. Se houver resistência principal, exige falha. Termina também ao encerrar a cena ou trocar de sessão.'));
    }
    const cons = carta.uso?.consequencia ?? {};
    if (carta.rolar_acerto) corpo.push(no('strong','Acerto · '+formulaDeAcerto(carta),'rpg9-carta-visual-faixas'));
    if (carta.faixas) {
        const nome = rotuloDoEfeito(carta) + (cons.reserva_dano ? ' à '+cons.reserva_dano : '');
        corpo.push(no('strong',nome+' · '+formulaDeEfeito(carta),'rpg9-carta-visual-faixas'));
    } else if (cons.reserva_dano) {
        corpo.push(no('strong','Dano à '+cons.reserva_dano));
    }
    if (cons.resistencia) {
        const r = cons.resistencia;
        corpo.push(no('strong','Resistência · 1d + '+r.atributo+(r.bonus ? (r.bonus > 0 ? ' + ' : ' − ')+Math.abs(r.bonus) : '')+' ≥ '+r.nd));
        corpo.push(no('small','Efeitos abaixo somente se falhar.'));
    }
    if (cons.latencia?.quantidade) corpo.push(no('small', 'Ativa após ' + intervalo(cons.latencia.quantidade, cons.latencia.unidade)));
    if (carta.uso?.recarga) corpo.push(no('small', frequenciasNarrativas[carta.uso.recarga]));
    if (carta.uso?.defesa_alvo) corpo.push(no('small', 'Defesa do alvo · 1d + ' + carta.uso.defesa_alvo));
    if (carta.uso?.respostas) corpo.push(no('small', carta.uso.respostas === 'atributo'
        ? 'Contra o acerto · somente atributo' : 'Contra o acerto · atributo ou bloqueio'));
    if (carta.defesa_estrutural) corpo.push(no('small', 'Defesa do alvo · 1d + ' + carta.defesa_estrutural));
    if (carta.pa != null && !(carta.tipo === 'Proteção' && carta.pa > 0)) {
        const modo = carta.limite_uso ?? (carta.pa === 0 ? 'livre' : 'repetir');
        corpo.push(no('small', modo === 'livre' ? 'PA fixos por uso.'
            : carta.pa === 0 ? 'Em turnos, o primeiro uso da categoria custa 0 PA. As repetições têm custo progressivo.'
            : 'Em turnos, repetir a categoria multiplica o custo base por 2, 4, 8…'));
    }
    if (cons.ajustes?.imediato) corpo.push(no('small','Efeito · '+ajustesComSinal(cons.ajustes.imediato)));
    if (cons.ajustes?.modificador) corpo.push(no('small','Efeito · '+ajustesComSinal(cons.ajustes.modificador)));
    if (cons.ajustes?.por_turno) corpo.push(linhaComSimbolo('↻',ajustesComSinal(cons.ajustes.por_turno)));
    corpo.push(...resumoTipos(cons).map(linha => no('small', linha)));
    corpo.push(...resumoAfinidades(carta.uso?.afinidades).map(linha => no('small', (carta.estrutural?'Enquanto vinculada · ':'Enquanto equipado · ') + linha)));
    corpo.push(...[...resumoIndependentes(cons,estado), ...resumoGatilhos(carta.uso,estado)].map(linha => no('small',linha)));
    const equipamento = ajustesComSinal(carta.efeito_equipado ?? {});
    if (equipamento) corpo.push(no('small',equipamento+' enquanto '+(carta.estrutural?'vinculada':carta.uso?.empunhar ? 'equipado' : 'pronta na Mão')));
    const reacao = reacaoDaCarta(carta);
    if (reacao) corpo.push(reacao);
    const limite = limitesDaCarta(carta);
    if (limite) {
        const linha = no('small',limite);
        linha.setAttribute('aria-label','Limite de usos: '+limite.replaceAll('×',' usos ').replaceAll('/T',' por turno').replaceAll('/cena',' por cena'));
        corpo.push(linha);
    }
    if (cons.titulo) corpo.push(no('small',cons.titulo));
    if (cons.texto && !carta.texto?.includes(cons.texto)) corpo.push(no('p',cons.texto,'rpg9-texto'));
    if (carta.uso?.estrutura) corpo.push(no('small','Estrutura · '+carta.uso.estrutura));
    if (carta.uso?.desgaste) corpo.push(no('small','1 natural ao aparar · reduz '+(carta.uso.desgaste==='faixas' ? 'cada faixa em 1' : 'o bônus em 1')));
    corpo.push(...resumoConsumo(carta.uso).map(texto => no('small', texto)));
    if (carta.uso?.destino==='monte' || carta.uso?.destino==='descarte') corpo.push(no('small','Após usar · '+(carta.uso.destino==='monte'?'Monte':'Descarte')));
    const vinculo = modosVinculoObrigatorio[carta.uso?.vinculo_obrigatorio];
    if (vinculo) corpo.push(no('small', 'Maldição · ' + vinculo + '. Enquanto vinculada, esta carta não pode ser desequipada, guardada, descartada ou transferida. Só o mestre pode liberar.'));
    if (cons.reaplicar==='renovar') corpo.push(no('small','Renova a condição no mesmo alvo'));
    return corpo;
}

function conteudoCarta(carta, estado) {
    const pagina = no('article', null, 'rpg9-carta');
    if (carta.imagem) {
        const foto = no('img', null, 'rpg9-carta-arte');
        foto.alt = 'Imagem de ' + carta.nome;
        foto.src = carta.imagem;
        pagina.append(foto);
    }
    const custo = custoDaCarta(carta);
    pagina.append(grupo('rpg9-linha', no('strong', carta.codigo + ' · ' + carta.tipo +
        (carta.categoria_nome && carta.categoria_nome!==carta.tipo ? ' · '+carta.categoria_nome : '')),
        ...(custo ? [linhaComSimbolo('◆',custo)] : []), ...(!carta.basica ? [no('strong','Nv. ' + nivelCarta(carta))] : [])));
    pagina.append(grupo('rpg9-carta-texto', ...detalhesComSimbolos(carta), ...regrasDaCarta(carta, estado),
        no('p',carta.texto,'rpg9-texto')));
    return pagina;
}

export function visualDaCarta(carta, estado, { formato = carta.estrutural, regras = null } = {}) {
    const visual = no('article', null, 'rpg9-carta-visual');
    visual.dataset.tipo = carta.tipo;
    if (formato) visual.dataset.formato = formato;
    visual.setAttribute('aria-label', 'Carta de ' + carta.nome);
    const interior = grupo('rpg9-carta-visual-interior');
    const custo = custoDaCarta(carta);
    const rotulos = grupo('rpg9-carta-visual-custos', ...(custo ? [linhaComSimbolo('◆', custo, 'strong')] : []),
        ...(!carta.basica && (!formato || formato === 'habilidade') ? [no('small', 'Nv. ' + nivelCarta(carta))] : []));
    interior.append(grupo('rpg9-carta-visual-topo', no('h3', carta.nome), rotulos));
    if(carta.identificacao) interior.append(no('small',rotuloIdentificacao(carta)));

    const moldura = grupo('rpg9-carta-visual-imagem');
    if (carta.imagem) {
        const imagem = no('img');
        imagem.alt = 'Ilustração de ' + carta.nome;
        imagem.src = carta.imagem;
        moldura.append(imagem);
    } else {
        moldura.setAttribute('aria-hidden', 'true');
    }
    if (carta.imagem || !formato || formato === 'habilidade') interior.append(moldura);
    interior.append(grupo('rpg9-carta-visual-tarja', no('strong', carta.tipo),
        no('small', carta.subtitulo || (carta.categoria_nome !== carta.tipo ? carta.categoria_nome : ''))));

    const corpo = regras ?? [...regrasDaCarta(carta, estado), no('p', carta.texto, 'rpg9-texto')];
    interior.append(grupo('rpg9-carta-visual-regras', ...corpo));
    const detalhes = detalhesComSimbolos(carta);
    if (detalhes.length) interior.append(grupo('rpg9-carta-visual-detalhes', ...detalhes));
    interior.append(grupo('rpg9-carta-visual-rodape', no('strong', 'RPG 9'), no('small', carta.codigo)));
    visual.append(interior);
    return visual;
}

export function abrirCarta(mesa, id, controle, { voltar, editar = false, reveladaPor } = {}) {
    const contexto = mesa.cenaId;
    const podeConsultar = () => !reveladaPor || (mesa.cenaId === contexto
        && mesa.estado.cartas_em_jogo?.some(c => c.ficha_id === reveladaPor && c.carta_id === id));
    return mesa.executar(controle, async () => {
        const carta = await mesa.rpc('rpg9_carta', { p_carta: id });
        if (!podeConsultar()) return;
        if (editar && mesa.estado.mestre) {
            editarCarta(mesa, carta);
            return;
        }
        const dados = conteudoCarta(carta, mesa.estado);
        if(carta.identificacao) dados.prepend(no('small',rotuloIdentificacao(carta)));
        const visual = visualDaCarta(carta, mesa.estado);
        visual.hidden = true;
        const opcoes = grupo('rpg9-acoes');
        const alternar = botao('Ver carta', () => {
            visual.hidden = !visual.hidden;
            dados.hidden = !visual.hidden;
            alternar.textContent = visual.hidden ? 'Ver carta' : 'Ver detalhes';
        });
        opcoes.append(alternar,botao('Imprimir / PDF',b => mesa.executar(b,() => imprimirCartas([carta], c => visualDaCarta(c, mesa.estado)))));
        if (mesa.estado.mestre && !carta.estrutural) opcoes.append(botao('Editar carta e acesso', () => editarCarta(mesa, carta)));
        if (!carta.basica && !carta.estrutural && (mesa.estado.mestre || carta.identificacao)) opcoes.append(botao('Identificação',()=>abrirIdentificacao(mesa,null,id,c=>regrasDaCarta(c,mesa.estado))));
        if (mesa.estado.mestre && !carta.basica && !carta.estrutural && mesa.estado.invocacoes && mesa.estado.pode_agir_cena) {
            opcoes.append(botao('Configurar invocação', b => mesa.executar(b, () => configurarInvocacao(mesa, id))));
        }
        if (mesa.estado.mestre && !carta.estrutural && carta.autor && !carta.identificacao) opcoes.append(botao(carta.guardada ? 'Atualizar modelo no banco' : 'Guardar no banco',
            () => guardarNoBanco(mesa, carta)));
        const conteudo = grupo('rpg9-pilha', opcoes, dados, visual, legendaDaCarta());
        if (reveladaPor) {
            conteudo.dataset.rpg9Ficha = '';
            conteudo.addEventListener('mesa:estado', () => {
                if (!podeConsultar()) mesa.dialogo.close();
            });
        }
        mesa.abrirDialogo(carta.nome, conteudo, { carta: true, voltar });
    });
}

function editarCarta(mesa, carta, { basica = Boolean(carta?.basica), origem } = {}) {
    const codigo = entrada('text', carta?.codigo, { required:true,maxLength:40,readOnly:Boolean(carta) });
    const nome = entrada('text', carta?.nome, { required: true, maxLength: 80 });
    const tipos = basica || origem ? tiposCarta.filter(t => t !== 'Proteção') : tiposCarta;
    const tipo = seletor(tipos.map(t => [t, t]), carta?.tipo ?? (basica || origem ? 'Técnica' : 'Item'));
    const categoria = seletor([
        ['', 'Automática pelo tipo'],
        ...(mesa.estado.categorias_cartas ?? []).map(c => [c.id, c.nome])
    ], carta?.categoria_id ?? '');
    const pa = entrada('number', carta?.pa ?? (basica || origem ? 1 : null), { min: 0, required: Boolean(basica || origem) });
    const nivelMinimo = entrada('number',nivelCarta(carta),{min:1,max:999,required:true});
    const usoComNivel = (u) => ({...u,...(!basica ? {nivel_minimo:numero(nivelMinimo) ?? 1}: {})});
    const limite = seletor(limitesDeUso, carta?.limite_uso ?? 'repetir');
    const maxTurno = entrada('number', carta?.max_usos_turno, { min: 1, max: 2147483647 });
    const maxCena = entrada('number', carta?.max_usos_cena, { min: 1, max: 2147483647 });
    let limiteEscolhido = Boolean(carta);
    limite.addEventListener('change', () => { limiteEscolhido = true; });
    pa.addEventListener('input', () => {
        if (!limiteEscolhido) limite.value = numero(pa) === 0 ? 'turno' : 'repetir';
    });
    const texto = entrada('textarea', carta?.texto, { required: true, maxLength: 4000, rows: 5 });
    const faixas = [0, 1, 2].map(i => entrada('number', carta?.faixas?.[i], { min: 0 }));
    const rolarAcerto = marcar('Rolar 1d para o acerto', 'sim', Boolean(carta?.rolar_acerto));
    const acertoAtivo = rolarAcerto.querySelector('input');
    const atributoAcerto = seletorAtributo(carta?.atributo_acerto ?? '', true);
    const bonusAcerto = entrada('number', carta?.bonus_acerto || null, { min: -9999, max: 9999, placeholder: '0' });
    const nivelAcerto = marcar('Somar nível ao acerto', 'sim', Boolean(carta?.nivel_acerto));
    const somaNivelAcerto = nivelAcerto.querySelector('input');
    const painelAcerto = grupo('rpg9-grade', campo('Atributo de acerto', atributoAcerto),
        campo('Bônus fixo de acerto', bonusAcerto), nivelAcerto);
    const atributo = seletorAtributo(carta?.atributo ?? '', true);
    const bonusEfeito = entrada('number', carta?.bonus_efeito || null, { min: -9999, max: 9999, placeholder: '0' });
    const nivelEfeito = marcar('Somar nível ao dano ou efeito', 'sim', Boolean(carta?.nivel_efeito));
    const somaNivelEfeito = nivelEfeito.querySelector('input');
    const resultadoEfeito = seletor([['', 'Padrão do tipo'], ['dano', 'Dano'], ['efeito', 'Efeito']], carta?.resultado_efeito ?? '');
    const painelEfeito = grupo('rpg9-grade', campo('Resultado da faixa', resultadoEfeito),
        campo('Atributo de dano ou efeito', atributo), campo('Bônus fixo de dano ou efeito', bonusEfeito), nivelEfeito);
    function atualizarCamposDeRolagem() {
        painelAcerto.hidden = !acertoAtivo.checked;
        painelEfeito.hidden = faixas.every(f => f.value === '');
        for (const campo of [atributoAcerto, bonusAcerto, somaNivelAcerto]) campo.disabled = painelAcerto.hidden;
        for (const campo of [atributo, bonusEfeito, somaNivelEfeito, resultadoEfeito]) campo.disabled = painelEfeito.hidden;
    }
    acertoAtivo.addEventListener('change', atualizarCamposDeRolagem);
    for (const faixa of faixas) faixa.addEventListener('input', atualizarCamposDeRolagem);
    atualizarCamposDeRolagem();

    function dadosDeRolagem(valores) {
        const temFaixas = valores.every(valor => valor != null);
        return {
            rolar_acerto: acertoAtivo.checked,
            atributo_acerto: acertoAtivo.checked ? atributoAcerto.value || null : null,
            bonus_acerto: acertoAtivo.checked ? numero(bonusAcerto) ?? 0 : 0,
            nivel_acerto: acertoAtivo.checked && somaNivelAcerto.checked,
            faixas: temFaixas ? valores : null,
            atributo: temFaixas ? atributo.value || null : null,
            bonus_efeito: temFaixas ? numero(bonusEfeito) ?? 0 : 0,
            nivel_efeito: temFaixas && somaNivelEfeito.checked,
            resultado_efeito: temFaixas ? resultadoEfeito.value || null : null
        };
    }
    const uso=editorUso(carta,basica || Boolean(origem),Boolean(origem),mesa.estado);
    const foto = entrada('file', '', { accept: 'image/jpeg,image/png,image/webp' });
    const tirarFoto = marcar('Remover foto atual', 'sim', false);
    const inicial = marcar('Disponível na criação do personagem', 'sim', Boolean(carta?.inicial));
    const subtitulo = entrada('text', carta?.subtitulo, { maxLength: 60 });
    const alvo = entrada('text', carta?.alvo, { maxLength: 60 });
    const duracao = entrada('text', carta?.duracao, { maxLength: 60 });
    const previa = no('details', null, 'rpg9-categoria');
    previa.append(no('summary', 'Ver carta'));
    const passivos = !origem && !basica && editorDeAjustes({ equipamento: true, aoMudar: atualizarPrevia });
    if (passivos && carta?.efeito_equipado) passivos.preencher({ modificador: carta.efeito_equipado });
    const editarEquipamento = no('details', null, 'rpg9-categoria');
    if (passivos) editarEquipamento.append(no('summary', 'Efeito enquanto equipada'),
        no('small', 'Os ajustes valem na Mão. Marque “Exigir equipar” para ativá-los apenas enquanto o equipamento está em uso.'), passivos.painel);
    const defesa = seletorAtributo(carta?.defesa_estrutural ?? '', true);
    function atualizarPrevia() {
        if (!previa.open) return;
        const valores = faixas.map(numero);
        const imagem = foto.files?.[0] ? URL.createObjectURL(foto.files[0])
            : tirarFoto.querySelector('input').checked ? null : carta?.imagem;
        const visual = visualDaCarta({
            codigo: codigo.value, nome: nome.value || 'Carta sem nome', tipo: tipo.value,
            texto: texto.value, pa: numero(pa), subtitulo: subtitulo.value, alvo: alvo.value, duracao: duracao.value,
            limite_uso: limite.value, max_usos_turno: numero(maxTurno), max_usos_cena: numero(maxCena),
            ...dadosDeRolagem(valores), uso:usoComNivel(uso.ler(true)), imagem, basica,
            efeito_equipado: passivos ? passivos.ler({ previa: true }).modificador : undefined,
            categoria_nome: categoria.value ? categoria.selectedOptions[0].textContent : null,
            estrutural: origem ? 'habilidade' : undefined, defesa_estrutural: defesa.value || null
        }, mesa.estado);
        previa.querySelector('article')?.remove();
        const fotoPrevia = visual.querySelector('img');
        if (imagem?.startsWith('blob:')) {
            fotoPrevia.addEventListener('load', () => URL.revokeObjectURL(imagem), { once: true });
            fotoPrevia.addEventListener('error', () => URL.revokeObjectURL(imagem), { once: true });
        }
        previa.append(visual);
    }
    previa.addEventListener('toggle', atualizarPrevia);
    uso.elemento.addEventListener('change', atualizarPrevia);
    uso.elemento.addEventListener('click', evento => { if (evento.target.closest('button')) atualizarPrevia(); });
    for (const controle of [codigo, nome, tipo, texto, pa, nivelMinimo, defesa, subtitulo, alvo, duracao, limite, maxTurno, maxCena, ...faixas, atributo, categoria, foto, tirarFoto,
        acertoAtivo, atributoAcerto, bonusAcerto, somaNivelAcerto, bonusEfeito, somaNivelEfeito, resultadoEfeito]) {
        controle.addEventListener('change', atualizarPrevia);
    }
    const destinos = no('fieldset', null, 'rpg9-fichas-destino');
    destinos.append(no('legend', basica ? 'Ação básica por personagem' : 'Acesso por ficha'));
    const bloqueadas = new Set(carta?.bloqueios_basicas ?? []);
    const permitidas = new Set(carta?.fichas ?? []);
    const bloqueios = new Set(carta?.bloqueios_cartas ?? []);
    const opcoes = [['automatico', 'Conforme a criação'], ['disponivel', 'Liberar para esta ficha'], ['bloqueada', 'Bloquear']];
    const acessos = mesa.personagens.map(f => {
        const dono = f.dono_id ? mesa.nomeJogador(f.dono_id) : 'NPC';
        const estado = basica ? (bloqueadas.has(f.id) ? 'bloqueada' : 'disponivel')
            : bloqueios.has(f.id) ? 'bloqueada' : permitidas.has(f.id) ? 'disponivel' : 'automatico';
        const controle = seletor(basica ? [['disponivel','Habilitada'], ['bloqueada','Desabilitada']] : opcoes, estado);
        const vinculada = mesa.estado.fichas.find(ficha => ficha.id === f.id)?.estoque?.[carta?.id]?.vinculo_obrigatorio;
        if (vinculada) [...controle.options].find(o => o.value === 'bloqueada').disabled = true;
        destinos.append(campo(f.nome + ' · ' + dono, controle, vinculada ? 'Libere o vínculo na ficha antes de bloquear esta carta.' : undefined));
        return { ficha:f.id, estado, controle };
    });
    if (!acessos.length) destinos.append(no('small','Cadastre uma ficha de jogador ou NPC nesta campanha.'));
    destinos.append(no('small', basica ? 'As novas fichas recebem esta ação por padrão.'
        : 'A liberação por ficha vale durante a aventura. Bloquear retira a carta da Mão ou do Monte da ficha.'));

    mesa.abrirFormulario(origem ? 'Habilidade de ' + origem.nome : basica ? (carta ? 'Editar ação básica' : 'Cadastrar ação básica') : (carta ? 'Editar carta' : 'Cadastrar carta'), [
        previa, legendaDaCarta(), ...(carta ? [botao('Imprimir carta salva / PDF',b=>mesa.executar(b,()=>imprimirCartas([carta], c => visualDaCarta(c, mesa.estado))))] : []),
        campo('ID da carta', codigo, 'Use letras sem acento, números, hífens ou sublinhados.'),
        campo('Nome da carta', nome),
        grupo('rpg9-grade', campo('Tipo', tipo), campo('Custo em PA', pa, 'Em Proteção, é a reserva por turno enquanto equipada. Nos demais tipos, é o custo da ação.')),
        ...(!basica ? [campo('Nível mínimo',nivelMinimo,'Requisito de jogadores para preparar, equipar e usar; NPCs são isentos. A carta pode ficar no Monte.')] : []),
        campo('Categoria de uso', categoria, 'As cartas da mesma categoria compartilham a progressão de PA no turno.'),
        campo('Limite de uso', limite, 'Livre mantém o custo fixo. Os demais usos seguem o multiplicador da categoria.'),
        grupo('rpg9-grade',
            campo('Máximo de usos por turno', maxTurno, 'Em branco, vale a regra escolhida acima.'),
            campo('Máximo de usos por cena', maxCena, 'Em branco, vale a regra escolhida acima.')),
        campo('Informações da carta', texto),
        grupo('rpg9-grade', campo('Subtítulo', subtitulo, 'Ex.: corpo a corpo'),
            campo('Alvo', alvo), campo('Duração', duracao, 'Ex.: 1T, 1h, 1 dia, 1 cena ou até a cura. Defina os turnos automáticos na consequência.')),
        no('h3', 'Acerto'), rolarAcerto, painelAcerto,
        no('h3', 'Dano ou efeito'),
        no('small', 'Preencha os três valores de 1d*. A faixa converte uma nova rolagem do dado da mesa.'),
        grupo('rpg9-grade', ...faixas.map((f, i) => campo(['Valor I', 'Valor II', 'Valor III'][i], f))),
        painelEfeito, uso.elemento,
        ...(passivos ? [editarEquipamento] : []),
        ...(origem ? [campo('Atributo de defesa obrigatória do alvo', defesa, 'Selecione um atributo para exigir um ataque direcionado.')] :
            [campo('Foto da carta', foto, 'JPG, PNG ou WebP. A foto ocupa o quadro superior da carta.')]),
        ...(carta?.imagem ? [tirarFoto] : []),
        ...(origem ? [] : [...(basica ? [] : [inicial]), destinos]),
        ...(carta?.autor ? [botao(carta.guardada ? 'Atualizar modelo no banco' : 'Guardar no banco',
            () => guardarNoBanco(mesa, carta))] : [])
    ], 'Salvar carta', async () => {
        const valores = faixas.map(numero);
        if (valores.some(valor => valor != null) && valores.includes(null)) {
            throw new Error('Preencha as três faixas para incluir uma rolagem.');
        }
        const idPublico = normalizarCodigo(codigo.value);
        if (!codigoValido(idPublico)) throw new Error('Informe um ID de carta válido.');
        const dados = {
            basica, limite_uso: limite.value, categoria_id: categoria.value || null,
            inicial: inicial.querySelector('input').checked, subtitulo: subtitulo.value, alvo: alvo.value, duracao: duracao.value,
            max_usos_turno: numero(maxTurno), max_usos_cena: numero(maxCena),
            ...(basica ? { bloqueios_basicas: acessos.filter(a => a.controle.value === 'bloqueada').map(a => a.ficha) }
                : { fichas_acesso: acessos.filter(a => a.controle.value !== a.estado)
                    .map(a => ({ ficha:a.ficha, estado:a.controle.value })) }),
            codigo:idPublico, id: carta?.id, revisao: carta?.revisao, nome: nome.value, tipo: tipo.value, texto: texto.value,
            pa: numero(pa), uso:usoComNivel(uso.ler()), ...dadosDeRolagem(valores)
        };
        if (passivos) dados.efeito_equipado = passivos.ler().modificador ?? {};
        if (foto.files.length) Object.assign(dados, await prepararFoto(foto.files[0]));
        else if (tirarFoto.querySelector('input').checked) dados.imagem = null;
        if (origem) {
            await mesa.operar('estrutura', { ...dados, estrutural: 'habilidade', origem_estrutural: origem.id,
                defesa_estrutural: defesa.value || null });
        } else await mesa.operar('carta', dados);
    });
}

async function prepararFoto(arquivo) {
    if (!['image/jpeg', 'image/png', 'image/webp'].includes(arquivo.type) || arquivo.size > 20 * 1024 * 1024) {
        throw new Error('Escolha uma imagem JPG, PNG ou WebP de até 20 MB.');
    }
    const url = URL.createObjectURL(arquivo);
    try {
        const imagem = new Image();
        imagem.src = url;
        await imagem.decode();
        const canvas = document.createElement('canvas');
        canvas.width = 700;
        canvas.height = 500;
        const ctx = canvas.getContext('2d');
        const escala = Math.max(canvas.width / imagem.naturalWidth, canvas.height / imagem.naturalHeight);
        const largura = imagem.naturalWidth * escala;
        const altura = imagem.naturalHeight * escala;
        ctx.fillStyle = '#28231c';
        ctx.fillRect(0, 0, canvas.width, canvas.height);
        ctx.drawImage(imagem, (canvas.width - largura) / 2, (canvas.height - altura) / 2, largura, altura);
        for (const qualidade of [0.87, 0.73, 0.58, 0.42]) {
            const dados = canvas.toDataURL('image/jpeg', qualidade);
            if (dados.length <= 240000) {
                const miniatura = document.createElement('canvas');
                miniatura.width = 112;
                miniatura.height = 80;
                miniatura.getContext('2d').drawImage(canvas, 0, 0, miniatura.width, miniatura.height);
                return { imagem: dados, miniatura: miniatura.toDataURL('image/jpeg', 0.65) };
            }
        }
        throw new Error('A foto ficou grande demais. Escolha uma imagem menor.');
    } finally {
        URL.revokeObjectURL(url);
    }
}

