import { consumoPorUso } from './rpg9-simbolos.js?v=6';
import { editorLocalEquipamento, requisitosDoItem } from './rpg9-inventario.js?v=1';
import { editorTempo, frequenciasNarrativas, resumoTempo, seletorPessoaAtendida } from './rpg9-tempo.js?v=1';
import { editorAfinidades, editorEtiquetas, resumoAfinidades, resumoTipos } from './rpg9-afinidades.js?v=1';
import { motivoRestricao } from './rpg9-condicoes.js?v=5';
import { editorGatilhos, resumoGatilhos } from './rpg9-gatilhos.js?v=6';
import { editorIndependentes, resumoIndependentes } from './rpg9-consequencias.js?v=10';
import { atributos, reservas, botao, campo, entrada, grupo, marcar, no, numero, seletor, sinal, textoVazio } from './rpg9-ui.js?v=8';
import { editorDeAjustes, resumoDosAjustes } from './rpg9-efeitos.js?v=10';

const siglas = reservas.map(([k]) => k);
const estados = [['preparada', 'Em preparação'], ['aberta', 'Liberada'], ['encerrada', 'Encerrada']];
const marcarFicha = (f, escolhidas) => marcar(f.nome + (f.tipo === 'npc' ? ' · NPC' : ''), f.id, escolhidas.includes(f.id));
const selecionadas = lista => [...lista.querySelectorAll('input:checked')].map(i => i.value);
const checado = label => label.querySelector('input').checked;
export function custoDeAparo(aparar, ficha, turnosAtivos) {
    if (turnosAtivos === false) return 0;
    const base = aparar.pa ?? 0;
    const usos = ficha.usos_categorias_turno?.defesa ?? 0;
    if (!aparar.progressivo || usos === 0) return base;
    return base === 0 ? 2 ** (Math.min(usos, 31) - 1) : base * 2 ** Math.min(usos, 31);
}

export const situacaoFicha = f => f.condicao?.fora ? 'Fora de jogo' : f.condicao?.redutor ? 'Forças negativas · ' + sinal(f.condicao.redutor) : '';

export function menuCenas(mesa) {
    const { cenas = [], cena_id, sessao_ativa_id, mestre } = mesa.estado;
    const opcoes = cenas.filter(c => c.sessao_id === (sessao_ativa_id ?? null) || c.id === cena_id);
    const seletorCena = seletor([['', 'Mesa principal'], ...opcoes.map(c => [c.id, c.nome + (c.minha ? ' · meu grupo' : '')])], cena_id ?? '');
    seletorCena.addEventListener('change', () => mesa.trocarCena(seletorCena.value || null));
    const itens = [campo('Cena em exibição', seletorCena)];
    if (!mestre && !cena_id) {
        const minha=opcoes.find(c => c.minha && c.estado==='aberta');
        if (minha) itens.push(botao('Entrar em '+minha.nome,()=>mesa.trocarCena(minha.id),'rpg9-primario'));
    }
    if (mestre) itens.push(botao('Gerenciar cenas', () => gerenciarCenas(mesa)));
    const observando = mesa.estado.pode_agir_cena === false;
    if (observando) itens.push(no('small', mestre ? 'Em consulta ou preparação' : 'Observando · chat e dados em leitura'));
    return grupo('rpg9-acoes rpg9-menu-cenas', ...itens);
}

export function gerenciarCenas(mesa) {
    const painel = grupo('rpg9-pilha', botao('Criar nova cena', () => editarCena(mesa), 'rpg9-primario'));
    const abertas=(mesa.estado.cenas ?? []).filter(c => c.estado==='aberta' && c.sessao_id===(mesa.estado.sessao_ativa_id ?? null));
    if (abertas.length>1) painel.append(botao('Mover personagens entre cenas', () => moverElenco(mesa,abertas)));
    const sessoes = mesa.estado.sessoes ?? [];
    for (const c of mesa.estado.cenas ?? []) {
        const sessao = sessoes.find(s => s.id === c.sessao_id)?.titulo ?? 'Sessão inicial';
        const abrir = botao('Abrir cena', () => mesa.trocarCena(c.id));
        painel.append(grupo('rpg9-bloco', no('strong', c.nome), no('small', sessao + ' · ' + estados.find(([k]) => k === c.estado)[1]),
            grupo('rpg9-acoes', abrir, botao('Editar elenco e liberação', () => editarCena(mesa, c)))));
    }
    mesa.abrirDialogo('Cenas da campanha', painel);
}

function invocada(mesa, id) {
    return mesa.estado.invocacoes?.ativas.some(i => i.ficha_id === id);
}

function moverElenco(mesa,cenas) {
    const opcoes=cenas.map(c => [c.id,c.nome]);
    const origem=seletor(opcoes,mesa.cenaId ?? cenas[0].id), destino=seletor([]), lista=no('fieldset',null,'rpg9-fichas-destino');
    function mostrar() {
        const de=cenas.find(c => c.id===origem.value);
        destino.replaceChildren(...cenas.filter(c => c.id!==de.id).map(c => new Option(c.nome,c.id)));
        lista.replaceChildren(no('legend','Personagens que vão mudar'), ...mesa.personagens.filter(f => de.fichas.includes(f.id) && !invocada(mesa, f.id)).map(f => marcarFicha(f,[])));
    }
    origem.addEventListener('change',mostrar); mostrar();
    mesa.abrirFormulario('Mover personagens entre cenas', [campo('Cena de origem',origem),campo('Cena de destino',destino),lista], 'Mover personagens', async () => {
        const de=cenas.find(c => c.id===origem.value), para=cenas.find(c => c.id===destino.value), ids=selecionadas(lista);
        if (!ids.length) throw new Error('Selecione pelo menos um personagem.');
        await mesa.operar('editar_cena',{id:para.id,revisao:para.revisao,nome:para.nome,estado:para.estado,
            fichas:[...new Set([...para.fichas,...ids])],mover_de:de.id,revisao_origem:de.revisao,mover_fichas:ids});
    });
}

export function editarCena(mesa, cena) {
    const nome = entrada('text', cena?.nome, { required: true, maxLength: 100 });
    const estado = seletor(cena && cena.estado !== 'preparada' ? estados.slice(1) : estados, cena?.estado ?? 'preparada');
    const lista = no('fieldset', null, 'rpg9-fichas-destino');
    const sessao = cena ? cena.sessao_id : (mesa.estado.sessao_ativa_id ?? null);
    const outrasCenas = (mesa.estado.cenas ?? []).filter(c => c.id !== cena?.id && c.estado === 'aberta' && c.sessao_id === sessao);
    const indisponiveis = new Map();
    lista.append(no('legend', 'Quem participa'));
    // Preservar também as entidades de outras cenas, ausentes da consulta atual.
    const editaveis = mesa.personagens.filter(f => !invocada(mesa, f.id));
    const vinculadas = (cena?.fichas ?? []).filter(id => !editaveis.some(f => f.id === id));
    if (vinculadas.length) lista.append(no('small', 'As invocações ficam na cena de origem até o encerramento.'));
    for (const ficha of editaveis) {
        const outra = outrasCenas.find(c => c.fichas.includes(ficha.id));
        const rotulo = marcarFicha(ficha, cena?.fichas ?? []);
        if (outra) {
            rotulo.append(no('small', 'Em ' + outra.nome));
            indisponiveis.set(rotulo.querySelector('input'), outra);
        }
        lista.append(rotulo);
    }
    function atualizarSelecao() {
        for (const controle of indisponiveis.keys()) {
            controle.disabled = estado.value === 'aberta';
            if (controle.disabled) controle.checked = false;
        }
    }
    estado.addEventListener('change', atualizarSelecao);
    atualizarSelecao();
    mesa.abrirFormulario(cena ? 'Editar cena' : 'Criar nova cena', [
        campo('Nome da cena', nome), campo('Situação', estado, 'Prepare o mapa e o elenco. Ao liberar, os integrantes podem agir e os demais podem assistir.'), lista
    ], 'Salvar cena', async () => {
        const r = await mesa.operar(cena ? 'editar_cena' : 'criar_cena', { nome: nome.value, estado: estado.value,
            id: cena?.id, revisao: cena?.revisao, fichas: [...selecionadas(lista), ...vinculadas] });
        if (mesa.cenaId !== r.id) await mesa.trocarCena(r.id);
        else await mesa.cena.carregar();
    });
}

export const modosVinculoObrigatorio = {
    receber: 'Ao receber',
    equipar: 'Ao equipar',
    usar: 'Ao usar',
    mestre: 'Por ordem do mestre'
};

export function editorUso(carta, basica, estrutural = false, estado) {
    const uso = carta?.uso ?? {};
    const secao = no('details', null, 'rpg9-categoria');
    const custos = siglas.map(k => [k, entrada('number', uso.custo?.[k], { min: 0, max: 9999, placeholder: '0' })]);
    const empunhar = marcar('Exigir equipar na Mão para usar e receber o bônus', 'sim', uso.empunhar);
    const equipamento = !basica && !estrutural ? editorLocalEquipamento(uso, empunhar.querySelector('input'),
        Boolean(carta?.id && uso.empunhar && !uso.local_equipamento)) : null;
    const vinculo = seletor([['', 'Sem vínculo obrigatório'], ...Object.entries(modosVinculoObrigatorio)], uso.vinculo_obrigatorio ?? '');
    const reacao = marcar('Permitir como reação autorizada', 'sim', uso.reacao);
    const aparar = marcar('Oferecer uma defesa separada com esta carta', 'sim', Boolean(uso.aparar));
    const respostas = seletor([['', 'Atributo, aparo ou bloqueio'], ['bloqueio', 'Atributo ou bloqueio'],
        ['atributo', 'Só o atributo']], uso.respostas ?? '');
    const atributoAlvo = seletor([['', 'Escolher na jogada'], ...atributos], uso.defesa_alvo ?? '');
    const bloqueio = seletor([['', 'Padrão pelo tipo'], ['sim', 'Bloquear'], ['nao', 'Aparar']],
        uso.aparar?.bloqueio == null ? '' : uso.aparar.bloqueio ? 'sim' : 'nao');
    const defesa = seletor(atributos, uso.aparar?.atributo ?? 'F');
    const pa = entrada('number', uso.aparar?.pa ?? 0, { min: 0, max: 9999 });
    const bonus = entrada('number', uso.aparar?.bonus ?? 0, { min: -9999, max: 9999 });
    const progressivo = marcar('Aumentar PA ao repetir defesas com carta no turno', 'sim', uso.aparar?.progressivo);
    const painelDefesa = grupo('rpg9-grade', campo('Atributo da defesa', defesa), campo('PA base da defesa', pa),
        campo('Bônus da defesa', bonus), campo('Modalidade', bloqueio, 'Por padrão, Proteção bloqueia e as demais cartas aparam.'), progressivo);
    const destino = seletor([['mao','Ficar na Mão'],['monte','Voltar ao Monte'],['descarte','Ir ao Descarte'],['consumir','Consumir uma dose']], uso.destino ?? 'mao');
    const estrutura = entrada('number',uso.estrutura,{min:1,max:9999,placeholder:'Sem estrutura'});
    const desgaste = seletor([['','Sem desgaste'],['faixas','Reduzir as três faixas da arma'],['defesa','Reduzir o bônus de defesa']],uso.desgaste ?? '');
    const cargas = marcar('Gastar uma carga por uso', 'sim', uso.cargas);
    const consumo = entrada('number', uso.consumo, { min: 1, max: 9999, placeholder: 'Conforme a opção acima' });
    const esgotamento = seletor([['','Padrão da carta'],['mao','Ficar na Mão'],['monte','Voltar ao Monte'],['descarte','Ir ao Descarte']],
        uso.destino_esgotado ?? '');
    const atualizarEsgotamento = () => { esgotamento.disabled = !consumo.value && !checado(cargas) && destino.value !== 'consumir'; };
    consumo.addEventListener('input', atualizarEsgotamento);
    cargas.addEventListener('change', atualizarEsgotamento);
    destino.addEventListener('change', atualizarEsgotamento);
    atualizarEsgotamento();
    const cons = uso.consequencia ?? {};
    const recarga = seletor([['', 'Sem recarga pelo relógio'], ...Object.entries(frequenciasNarrativas)], uso.recarga ?? '');
    const tempo = editorTempo(cons);
    const gatilhos = editorGatilhos(uso.gatilhos, estrutural ? 'habilidade' : basica ? 'basica' : 'comum', estado);
    const afinidades = !basica && !estrutural ? editorAfinidades(uso.afinidades, 'A carta concede estas regras enquanto equipada.') : null;
    const tiposDano = editorEtiquetas('Etiquetas do dano', cons.etiquetas_dano);
    const tiposEfeito = editorEtiquetas('Etiquetas do efeito principal', cons.etiquetas);
    const tiposResistencia = editorEtiquetas('Etiquetas da resistência', cons.resistencia?.etiquetas);
    const extras = editorIndependentes(cons.independentes, estado);
    const resistencia = marcar('Exigir teste de resistência do alvo', 'sim', Boolean(cons.resistencia));
    const atributoRes = seletor(atributos, cons.resistencia?.atributo ?? 'V');
    const ndRes = entrada('number', cons.resistencia?.nd ?? 11, { min: 1, max: 9999, required: true });
    const bonusRes = entrada('number', cons.resistencia?.bonus ?? 0, { min: -9999, max: 9999 });
    const sucessoRes = entrada('textarea', cons.resistencia?.sucesso, { maxLength: 400, rows: 2, placeholder: 'Resistiu. Nenhuma consequência.' });
    const painelRes = grupo('rpg9-pilha', grupo('rpg9-grade', campo('Atributo do alvo', atributoRes), campo('ND da resistência', ndRes), campo('Bônus do teste', bonusRes)),
        tiposResistencia.painel, campo('Mensagem em caso de sucesso', sucessoRes),
        no('small','Após confirmar a exposição, o mestre libera o teste no chat. Os ajustes abaixo só serão aplicados se o alvo falhar. Use ajustes fixos, sem dano da rolagem.'));
    const alternarRes = () => {
        painelRes.hidden = !checado(resistencia);
        for (const controle of [atributoRes, ndRes, bonusRes, sucessoRes]) controle.disabled = painelRes.hidden;
    };
    resistencia.addEventListener('change', alternarRes);
    alternarRes();
    if (uso.local_equipamento || uso.atributos_minimos || cons.resistencia || cons.latencia || cons.duracao_unidade || uso.recarga || cons.independentes?.length || uso.vinculo_obrigatorio || uso.gatilhos?.length
        || cons.etiquetas?.length || cons.etiquetas_dano?.length || Object.keys(uso.afinidades ?? {}).length) secao.open = true;
    const titulo = entrada('text', cons.titulo, { maxLength: 80 });
    const texto = entrada('textarea', cons.texto, { maxLength: 2000, rows: 2 });
    const dano = seletor([['','Sem dano à reserva'], ...siglas.map(k => [k,k])], cons.reserva_dano ?? '');
    const alternarTiposDano = () => { tiposDano.painel.hidden = tiposDano.controle.disabled = !dano.value; };
    dano.addEventListener('change', alternarTiposDano);
    alternarTiposDano();
    const publico = marcar('Exibir a condição na cena', 'sim', cons.publico);
    const repetir = seletor([['somar','Acumular'],['renovar','Renovar a duração para o mesmo alvo']],cons.reaplicar ?? 'somar');
    const ajustes = editorDeAjustes();
    ajustes.preencher(cons.ajustes ?? {});
    const alternar = () => { painelDefesa.hidden = !checado(aparar); };
    aparar.addEventListener('change', alternar);
    alternar();
    secao.append(no('summary', basica ? 'Custo, reação, consequência e resistência' : 'Custo, maldição, reação e consequência'), no('h3','Custo ao usar'),
        grupo('rpg9-grade', ...custos.map(([k,i]) => campo(k, i))), campo('Frequência pelo relógio narrativo', recarga),
        ...(!basica ? [empunhar, ...(equipamento ? [equipamento.painel] : []),
            campo('Ativação do vínculo obrigatório', vinculo, 'Enquanto vinculada, a carta fica com o personagem até o mestre liberar este exemplar. Equipar, usar e gastar cargas seguem as regras da carta.'),
            campo('Após o uso', destino), cargas, campo('Doses ou cargas por uso', consumo), campo('Ao esgotar', esgotamento), campo('Estrutura máxima',estrutura),campo('Ao tirar 1 natural aparando', desgaste), ...(afinidades ? [afinidades.painel] : [])] : []), ...(estrutural ? [] : [reacao]), aparar, painelDefesa,
        no('h3', 'Defesa contra o acerto desta ação'), campo('Respostas automáticas', respostas),
        ...(estrutural ? [] : [campo('Atributo do alvo', atributoAlvo)]),
        no('h3','Consequência confirmada pelo mestre'), resistencia, painelRes, campo('Aplicar o dano da rolagem em', dano), tiposDano.painel, tiposEfeito.painel,
        campo('Nome da condição', titulo), campo('Descrição', texto), tempo.ativacao, tempo.vigencia,
        ajustes.painel, campo('Ao reaplicar a condição com esta carta',repetir), publico, extras.painel, gatilhos.painel);
    return { elemento: secao, ler(previa = false) {
        const custo = Object.fromEntries(custos.map(([k,i]) => [k,numero(i)]).filter(([,v]) => v > 0));
        const efeitos = ajustes.ler({ previa });
        const exigeRes = checado(resistencia);
        const tempos = tempo.ler();
        if (!previa && !basica && vinculo.value === 'equipar' && !checado(empunhar)) {
            throw new Error('Marque “Exigir equipar” para ativar a maldição ao equipar.');
        }
        if (!previa && exigeRes && dano.value) throw new Error('Para exigir resistência, selecione Sem dano à reserva e configure os ajustes fixos.');
        if (!previa && exigeRes && (!Number.isInteger(numero(ndRes)) || numero(ndRes) < 1 || numero(ndRes) > 9999)) throw new Error('Informe a ND da resistência (1 a 9.999).');
        if (!previa && exigeRes && tempos.duracao && !efeitos.modificador && !efeitos.por_turno) throw new Error('Para usar duração na resistência, adicione um ajuste enquanto ativo ou por avanço.');
        const regraRes = exigeRes ? { atributo: atributoRes.value, nd: numero(ndRes), bonus: numero(bonusRes) ?? 0, sucesso: sucessoRes.value.trim() } : null;
        const etiquetasRes = exigeRes ? tiposResistencia.ler(previa) : [];
        if (etiquetasRes.length) regraRes.etiquetas = etiquetasRes;
        const etiquetasDano = dano.value ? tiposDano.ler(previa) : [];
        const etiquetasEfeito = tiposEfeito.ler(previa);
        const regrasAfinidade = afinidades?.ler(previa) ?? {};
        if (!previa && Object.keys(regrasAfinidade).length && !checado(empunhar)) {
            throw new Error('Marque Exigir equipar para conceder as afinidades deste equipamento.');
        }
        const consequencia = { ...(regraRes && { resistencia: regraRes }), ...(dano.value && { reserva_dano: dano.value }), ...(titulo.value.trim() && { titulo: titulo.value.trim() }),
            ...(texto.value.trim() && { texto: texto.value.trim() }), ...tempos,
            ...(repetir.value==='renovar' && {reaplicar:'renovar'}), ...(Object.keys(efeitos).length && { ajustes: efeitos }), ...(checado(publico) && { publico: true }) };
        if (etiquetasDano.length) consequencia.etiquetas_dano = etiquetasDano;
        if (etiquetasEfeito.length) consequencia.etiquetas = etiquetasEfeito;
        const independentes = extras.ler(previa);
        if (independentes.length) consequencia.independentes = independentes;
        const regras = gatilhos.ler(previa);
        if (!previa && recarga.value === 'pessoa_dia' && (checado(aparar) || !Object.keys(consequencia).length)) {
            throw new Error('Uso por pessoa precisa de uma consequência e deve ser configurado sem aparo.');
        }
        return { ...equipamento?.ler(previa), ...(recarga.value && { recarga: recarga.value }), ...(regras.length && { gatilhos: regras }), ...(Object.keys(regrasAfinidade).length && { afinidades: regrasAfinidade }), ...(Object.keys(custo).length && { custo }), ...(!basica && checado(empunhar) && { empunhar: true }),
            ...(!basica && vinculo.value && { vinculo_obrigatorio: vinculo.value }),
            ...(!basica && numero(estrutura) && {estrutura:numero(estrutura)}), ...(!basica && checado(aparar) && desgaste.value && {desgaste:desgaste.value}), ...(!basica && checado(cargas) && { cargas: true }),
            ...(!basica && !estrutural && consumo.value && { consumo: numero(consumo) }),
            ...(!basica && !estrutural && !esgotamento.disabled && esgotamento.value && { destino_esgotado: esgotamento.value }), ...(!basica && destino.value !== 'mao' && { destino: destino.value }),
            ...(respostas.value && { respostas: respostas.value }),
            ...(!estrutural && atributoAlvo.value && { defesa_alvo: atributoAlvo.value }),
            ...(checado(reacao) && { reacao: true }), ...(checado(aparar) && { aparar: {
                ...(bloqueio.value && { bloqueio: bloqueio.value === 'sim' }),
                atributo: defesa.value, bonus: numero(bonus) ?? 0, pa: numero(pa) ?? 0,
                ...(checado(progressivo) && { progressivo: true })
            } }),
            ...(Object.keys(consequencia).length && { consequencia }) };
    } };
}

export function resumoUso(carta, estado) {
    const u = carta.uso ?? {}, c = u.consequencia ?? {};
    const lista = [], custo = Object.entries(u.custo ?? {}).map(([k,v]) => v + ' ' + k).join(' + ');
    if (custo) lista.push('Custo ao usar · ' + custo);
    if (u.empunhar) lista.push('Requer equipamento em uso');
    lista.push(...requisitosDoItem(u));
    if (u.estrutura) lista.push('Estrutura · ' + u.estrutura);
    if (u.desgaste) lista.push('1 natural ao aparar · reduz ' + (u.desgaste==='faixas' ? 'cada faixa em 1' : 'o bônus de defesa em 1'));
    if (u.reacao) lista.push('Reação autorizada');
    if (u.aparar) lista.push(((u.aparar.bloqueio ?? carta.tipo === 'Proteção') ? 'Bloquear' : 'Aparar') + ' · 1d + ' + u.aparar.atributo + (u.aparar.bonus ? ' ' + sinal(u.aparar.bonus) : '') + ' · ' + (u.aparar.pa ?? 0) + ' PA' + (u.aparar.progressivo ? ' base, progressivo' : ''));
    if (c.resistencia) lista.push('Resistência do alvo · 1d + ' + c.resistencia.atributo + (c.resistencia.bonus ? ' ' + sinal(c.resistencia.bonus) : '') + ' ≥ ' + c.resistencia.nd + ' · ajustes somente na falha');
    if (c.reserva_dano) lista.push('Dano à ' + c.reserva_dano);
    if (c.titulo || c.texto) lista.push([c.titulo,c.texto].filter(Boolean).join(' · '));
    for (const [k,n] of [['imediato','Uma vez'],['por_turno','Por turno'],['modificador','Enquanto ativo']]) {
        if (c.ajustes?.[k]) lista.push(n + ' · ' + resumoDosAjustes(c.ajustes[k]));
    }
    if (c.reaplicar==='renovar') lista.push('Renova a condição no mesmo alvo');
    lista.push(...resumoTempo(c));
    if (u.recarga) lista.push(frequenciasNarrativas[u.recarga]);
    lista.push(...resumoTipos(c), ...resumoAfinidades(u.afinidades));
    lista.push(...resumoIndependentes(c, estado), ...resumoGatilhos(carta.uso, estado));
    lista.push(...resumoConsumo(u));
    if (['monte','descarte'].includes(u.destino)) lista.push('Após o uso · ' + (u.destino === 'monte' ? 'Monte' : 'Descarte'));
    return lista;
}

export function resumoConsumo(uso = {}) {
    const consumo = consumoPorUso({ uso });
    const destino = uso.destino_esgotado ?? (uso.destino === 'consumir' ? 'descarte' : null);
    const zonas = { mao: 'Mão', monte: 'Monte', descarte: 'Descarte' };
    return [
        ...(consumo ? ['Doses ou cargas por uso · ' + consumo] : []),
        ...(destino ? ['Ao esgotar · ' + zonas[destino]] : [])
    ];
}

export function painelResolucao(mesa) {
    const painel = no('details', null, 'rpg9-categoria');
    const lista = mesa.estado.acoes_recentes ?? [];
    const pendentes = lista.filter(a => a.situacao === 'pendente');
    painel.append(no('summary', 'Resultados das cartas' + (pendentes.length ? ' · ' + pendentes.length + ' pendente(s)' : '')));
    if (!lista.length) painel.append(textoVazio('As cartas confirmadas nesta cena aparecerão aqui.'));
    for (const a of [...pendentes,...lista.filter(a => a.situacao !== 'pendente')]) {
        const linha = grupo('rpg9-bloco', no('strong', a.personagem + ' · ' + a.nome),
            no('small', 'Turno ' + a.turno + ' · ' + ({pendente:'Aguardando o mestre',aplicada:a.dados?.resistencia_liberada ? 'Teste de resistência liberado' : 'Consequência confirmada',dispensada:'Sem consequência',registrada:'Uso registrado'})[a.situacao]));
        for (const i of a.interacoes ?? []) {
            linha.append(no('small', [i.alvo, 'Reação ' + i.passo, i.nome, i.bloqueio].filter(Boolean).join(' · ')));
        }
        if (a.situacao === 'pendente' && a.alvejado_id && !a.defesa) linha.append(no('small', 'Aguardando defesa de ' + a.dados.alvo_direcionado));
        if (a.situacao === 'pendente' && (!a.dados.alvo_direcionado || (a.alvejado_id && a.defesa?.acertou)) && mesa.estado.mestre && mesa.estado.pode_agir_cena !== false) {
            linha.append(botao('Resolver', () => {
                const alvos = no('fieldset', null, 'rpg9-fichas-destino');
                const taticos = a.dados.alvos_taticos;
                const invocar = a.consequencia.invocacao;
                const somenteInvocar = invocar && !taticos && Object.keys(a.consequencia).length === 1;
                const alvoFixo = a.alvejado_id ?? a.dados.pessoa_recarga ?? (somenteInvocar ? a.ficha_id : null);
                alvos.append(no('legend', a.dados.pessoa_recarga ? 'Pessoa atendida' : a.consequencia.resistencia ? 'Alvos expostos' : 'Alvos atingidos'),
                    ...mesa.estado.fichas.filter(f => f.tipo !== 'modelo' && f.na_cena !== false && (!taticos || taticos.includes(f.id)) && (!alvoFixo || alvoFixo === f.id))
                        .map(f => marcarFicha(f, taticos ?? (alvoFixo ? [alvoFixo] : []))));
                const alvoSelecionado = alvos.querySelector('input');
                if (taticos) alvos.disabled = true;
                if (alvoFixo && alvoSelecionado) alvoSelecionado.disabled = true;
                const independentes = a.consequencia.independentes ?? [];
                alvos.hidden = (somenteInvocar && alvoFixo === a.ficha_id) || !alvoFixo && Object.keys(a.consequencia).every(k => k === 'independentes')
                    && independentes.length > 0 && independentes.every(item => item.alvo !== 'atingidos');
                const manual = entrada('number', '', { min:0, max:9999 });
                const escudo = seletor([['','Aplicar diretamente à FV']]);
                const campoEscudo = campo('Proteção que interceptou o golpe',escudo);
                const atualizar = () => {
                    const ids=selecionadas(alvos), f=mesa.estado.fichas.find(f => f.id===ids[0]);
                    const opcoes=ids.length===1 && a.consequencia.reserva_dano==='FV' ? mesa.estado.cartas.filter(c => c.uso?.estrutura && f?.cartas.includes(c.id)
                        && (f.estoque[c.id]?.estrutura ?? c.uso.estrutura)>0 && (!c.uso.empunhar || f.estoque[c.id]?.empunhada)) : [];
                    escudo.replaceChildren(new Option('Aplicar diretamente à FV',''), ...opcoes.map(c => {
                        const motivo = motivoRestricao(f, 'defender', c, Boolean(c.uso.aparar));
                        const opcao = new Option(c.nome + ' · ' + (motivo || (f.estoque[c.id]?.estrutura ?? c.uso.estrutura)), c.id);
                        opcao.disabled = Boolean(motivo);
                        return opcao;
                    }));
                    campoEscudo.hidden=!opcoes.length;
                };
                alvos.addEventListener('change',atualizar); atualizar();
                const escolhas = new Map();
                for (const [indice, item] of (a.consequencia.independentes ?? []).entries()) {
                    if (item.alvo !== 'escolher') continue;
                    const controle = no('fieldset', null, 'rpg9-fichas-destino');
                    const nome = item.efeito?.titulo ?? item.falha?.titulo ?? item.sucesso?.titulo;
                    controle.append(no('legend','Alvos · ' + nome), ...mesa.estado.fichas
                        .filter(f => f.tipo !== 'modelo' && f.na_cena !== false).map(f => marcarFicha(f, [])));
                    escolhas.set(indice + 1,controle);
                }
                const precisa = a.consequencia.reserva_dano && a.dados.potencia == null;
                const pedido = () => ({
                    id: a.id, decisao: 'aplicar', alvos: alvoFixo ? [alvoFixo] : selecionadas(alvos),
                    alvos_independentes: Object.fromEntries([...escolhas].map(([i,c]) => [i,selecionadas(c)])),
                    valor_manual: numero(manual), protecao: escudo.value || null
                });
                const elemental = mesa.sistema.revisaoElemental?.(mesa, a, pedido);
                mesa.abrirFormulario(a.nome, [no('p', a.dados.texto ?? 'Resultado narrado à mesa.'),
                    ...(invocar ? [no('strong', a.consequencia.resistencia ? 'A primeira falha de resistência cria uma entidade.' : 'A confirmação cria uma entidade na cena.')] : []),
                    ...resumoUso({uso:{consequencia:a.consequencia}}, mesa.estado).map(s => no('small',s)), alvos, campoEscudo, ...escolhas.values(),
                    ...(precisa ? [campo('Dano informado pelo mestre',manual)] : []),
                    ...(elemental ? [elemental.painel] : []),
                    botao(a.consequencia.resistencia ? 'Cancelar exposição' : 'Errou ou resistiu', b => mesa.executar(b, async () => { await mesa.operar('resolver_acao',{id:a.id,decisao:'dispensar'});mesa.dialogo.close(); }))
                ], a.consequencia.resistencia ? 'Confirmar exposição e liberar teste' : invocar ? 'Confirmar invocação' : 'Aplicar aos alvos', () => mesa.operar('resolver_acao', elemental ? elemental.confirmar() : pedido()));
            }));
        }
        painel.append(linha);
    }
    return painel;
}

export function gestaoAcoes(mesa) {
    const fichas = mesa.estado.fichas.filter(f => f.tipo !== 'modelo' && f.na_cena !== false);
    const acoes = grupo('rpg9-acoes');
    if (!fichas.length) return acoes;
    const opcoes = fichas.map(f => [f.id,f.nome]);
    acoes.append(botao('Autorizar reação', () => {
        const ficha = seletor(opcoes), permitir = seletor([['sim','Uma reação'],['nao','Retirar autorização']]);
        mesa.abrirFormulario('Reação fora da vez', [campo('Personagem',ficha),campo('Autorização',permitir)],
        'Confirmar', () => mesa.operar('reacao',{ficha_id:ficha.value,permitir:permitir.value==='sim'}));
    }), botao('Registrar descanso', () => {
        const ficha = seletor(opcoes), reserva = seletor(siglas.map(r => [r,r])), pontos = entrada('number',1,{required:true,min:1,max:9999}), id=crypto.randomUUID();
        const aviso = no('output');
        const informar = () => { aviso.textContent = motivoRestricao(fichas.find(f => f.id === ficha.value), 'recuperacao'); };
        ficha.addEventListener('change', informar);
        informar();
        mesa.abrirFormulario('Recuperar durante o descanso',[campo('Personagem',ficha),campo('Reserva',reserva),campo('Pontos a recuperar',pontos),aviso],
            'Recuperar até a Base',()=>mesa.operar('descanso',{id,ficha_id:ficha.value,reserva:reserva.value,pontos:numero(pontos)}));
    }));
    return acoes;
}

export function botaoReacao(mesa) {
    const e = mesa.estado;
    if (e.pode_agir_cena === false || (!e.mestre && e.dados_bloqueados)) return null;
    const fichas = e.fichas.filter(f => f.tipo !== 'modelo' && !f.condicao?.fora && f.na_cena !== false && (e.mestre || f.reacao));
    if (!fichas.length) return null;
    return botao('Reagir / aparar', () => {
        const ficha = seletor(fichas.map(f => [f.id,f.nome])), carta = seletor([]), ajuda = no('output'), ajuste = entrada('number',0,{min:-9999,max:9999});
        const pessoa = seletorPessoaAtendida(e);
        const campoPessoa = campo('Pessoa atendida', pessoa);
        const atual = () => e.cartas.find(c => c.id === carta.value);
        function listar() {
            const f=fichas.find(f => f.id === ficha.value);
            const ids=new Set([...f.cartas,...(f.acoes_basicas ?? [])]);
            const cartas=e.cartas.filter(c => ids.has(c.id) && (c.uso?.reacao || c.uso?.aparar) && (!c.uso?.empunhar || f.estoque?.[c.id]?.empunhada));
            carta.replaceChildren(...cartas.map(c => new Option(c.nome,c.id))); carta.required=true; explicar();
        }
        function explicar() {
            const c = atual();
            campoPessoa.hidden = pessoa.disabled = c?.uso?.recarga !== 'pessoa_dia';
            pessoa.required = !pessoa.disabled;
            if (!c) { ajuda.textContent = 'Nenhuma carta de reação pronta.'; return; }
            const f = fichas.find(f => f.id === ficha.value);
            const custo = c.uso.aparar ? custoDeAparo(c.uso.aparar, f, e.turnos_ativos) : c.pa ?? 0;
            ajuda.textContent = motivoRestricao(f, 'reagir', c, Boolean(c.uso.aparar)) ||
                [c.uso.aparar ? 'Aparar' : 'Reagir', custo + ' PA', ...resumoUso(c, e)].join(' · ');
        }
        ficha.addEventListener('change',listar); carta.addEventListener('change',explicar); listar();
        mesa.abrirFormulario('Reagir ou aparar',[campo('Personagem',ficha),campo('Carta de reação',carta),campo('Ajuste',ajuste),campoPessoa,ajuda], 'Confirmar reação', () => {
            const f=fichas.find(f => f.id===ficha.value), c=atual();
            return mesa.operar('usar_cartas',{ficha_id:f.id,revisao:f.revisao,turno:e.turno,turnos_ativos:e.turnos_ativos,sessao_id:e.sessao_ativa_id,cena_acoes:e.cena_acoes,
                reagir:true,acoes:[{id:c.id,revisao:c.revisao,...(!pessoa.disabled && { pessoa_recarga: pessoa.value }),rolar:Boolean(c.uso.aparar || c.rolar_acerto || c.faixas),bonus:numero(ajuste) ?? 0}]});
        });
    });
}
