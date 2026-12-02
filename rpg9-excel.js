import { atributos, reservas } from './rpg9-ui.js?v=2';
import { abrirPastaExcel, biblioteca } from './gurps/excel.js?v=4';

export const tituloModelo = 'RPG Online | Ficha RPG 9 | 4';
export const modeloRpg9 = new URL('./modelo-rpg9.xlsx?v=4', import.meta.url).href;
export const maxCartas = 100;
export const normalizarCodigo = valor => valor.trim().toLowerCase();
export const codigoValido = codigo => /^[a-z0-9][a-z0-9_-]{0,39}$/.test(codigo);
const campos = { nome:'B5', nivel:'B6', pa:'B7', pa_turno:'B8', notas:'A24' };
const primeiraCarta = 5;
const mime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

function valor(aba, endereco) {
    const valor = aba.getCell(endereco).value;
    if (valor != null && typeof valor === 'object') {
        if (valor.richText) return valor.richText.map(parte => parte.text).join('');
        throw new Error('Preencha ' + endereco + ' com um valor simples.');
    }
    return valor;
}

function inteiro(aba, endereco, vazio = null) {
    const v = valor(aba, endereco);
    if (v == null || String(v).trim() === '') return vazio;
    if (!/^[+-]?\d+$/.test(String(v).trim()) || !Number.isSafeInteger(Number(v))) {
        throw new Error('Informe um número inteiro em ' + endereco + '.');
    }
    return Number(v);
}

export async function lerFichaExcel(arquivo) {
    const pasta = await abrirPastaExcel(arquivo, true);
    const aba = pasta.getWorksheet('Ficha');
    const versao = aba && valor(aba,'A1');
    const antiga = versao === 'RPG Online | Ficha RPG 9 | 1';
    const versao3 = versao === 'RPG Online | Ficha RPG 9 | 3';
    if (!antiga && !versao3 && versao !== 'RPG Online | Ficha RPG 9 | 2' && versao !== tituloModelo) throw new Error('Use o modelo Excel do RPG 9.');
    const nome = String(valor(aba,campos.nome) ?? '').trim();
    const notas = String(valor(aba,campos.notas) ?? '');
    const itens = versao3 || versao === tituloModelo ? String(valor(aba,'A39') ?? '') : undefined;
    if (nome.length > 80 || notas.length > 4000 || (itens?.length ?? 0) > 4000) throw new Error('Revise o tamanho do nome e das anotações.');
    const lerAtributos = col => Object.fromEntries(atributos.map(([sigla], i) => [sigla, inteiro(aba,col + (11+i))]));
    const codigos = [], posicoes = Object.create(null);
    aba.eachRow((linha, i) => {
        if (i < primeiraCarta || linha.getCell(6).value == null) return;
        const codigo = String(valor(aba,'F'+i)).trim();
        if (!codigo) return;
        if (i >= primeiraCarta + maxCartas) throw new Error('Use as 100 linhas reservadas aos IDs.');
        const id = normalizarCodigo(codigo);
        if (!codigoValido(id) || codigos.includes(id)) throw new Error('ID inválido ou repetido em F' + i + '.');
        codigos.push(id);
        if (versao === tituloModelo) {
            const opcao = col => String(valor(aba,col+i) ?? '').trim().toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'');
            const zona = opcao('G'), equipada = opcao('J');
            const quantidade = inteiro(aba,'H'+i), preparo = inteiro(aba,'I'+i);
            if (!zona && quantidade == null && preparo == null && !equipada) return;
            if (!['mao','monte','descarte'].includes(zona) || !['','sim','nao'].includes(equipada)
                || quantidade < 0 || quantidade > 9999 || preparo < 0 || preparo > 999
                || (zona !== 'mao' && (preparo > 0 || equipada === 'sim')) || (preparo > 0 && equipada === 'sim')) {
                throw new Error('Confira zona, quantidade, preparo e equipamento da carta na linha ' + i + '.');
            }
            posicoes[id] = { zona, ...(quantidade != null && {quantidade}), ...(preparo && {preparo}), equipada: equipada === 'sim' };
        }
    });
    const nivel = inteiro(aba,campos.nivel,1);
    const manualAntigo = inteiro(aba, antiga ? 'B8' : 'D8');
    const padraoAntigo = 2 + Math.floor((nivel - 1) / 2);
    const paManual = antiga && manualAntigo === padraoAntigo ? null : manualAntigo;
    const paBase = paManual ?? 2 + Math.floor((nivel - 1) / 3);
    return {
        nome, notas, nivel, pa:inteiro(aba,campos.pa,paBase),
        pa_turno:paBase, pa_turno_manual:paManual, itens_livres:itens, atributos:lerAtributos('B'), atuais:lerAtributos('C'),
        forcas:Object.fromEntries(reservas.map(([sigla],i) => [sigla,{
            atual:inteiro(aba,(antiga ? 'B' : 'C')+(28+i)), limite:inteiro(aba,(antiga ? 'C' : 'D')+(28+i))
        }])),
        codigos, posicoes
    };
}

export async function exportarFichaExcel(ficha, codigos, pontosIniciais = 6, posicoes = {}, regra = {modo:'proporcional',minimo:2,divisor:2}) {
    const [Excel, resposta] = await Promise.all([biblioteca(),fetch(modeloRpg9)]);
    if (!resposta.ok) throw new Error('Não foi possível carregar o modelo Excel.');
    const pasta = new Excel.Workbook();
    await pasta.xlsx.load(await resposta.arrayBuffer());
    pasta.calcProperties.fullCalcOnLoad = true;
    const aba = pasta.getWorksheet('Ficha');
    const set = (endereco, v) => { aba.getCell(endereco).value = v ?? null; };
    for (const [chave, endereco] of Object.entries(campos)) {
        if (chave !== 'pa_turno') set(endereco,ficha[chave]);
    }
    set('D8', ficha.pa_turno_manual);
    set('D33', pontosIniciais);
    set('A39', ficha.itens_livres);
    aba.getCell('B8').value = {formula:aba.getCell('B8').formula,result:ficha.pa_turno};
    atributos.forEach(([sigla],i) => {
        set('B'+(11+i),ficha.atributos[sigla]);
        set('C'+(11+i),ficha.atuais[sigla]);
    });
    reservas.forEach(([sigla],i) => {
        const forca = ficha.forcas[sigla];
        set('C'+(28+i),forca?.atual);
        set('D'+(28+i),forca?.limite);
        const calculo = aba.getCell('B'+(28+i));
        calculo.value = {formula:calculo.formula,result:forca?.maximo ?? ''};
    });
    const valores = Object.values(ficha.atributos).map(v => v ?? 0);
    const gastos = valores.reduce((t,v) => t + Math.max(0,v)*(Math.max(0,v)+1)/2,0) - Math.min(4, valores.reduce((t,v) => t + Math.max(0,-v),0));
    const orcamento = pontosIniciais + Array.from({length:Math.max(0,ficha.nivel-1)},(_,i)=>regra.modo==='fixo'?regra.minimo:Math.max(regra.minimo,Math.floor((i+2)/regra.divisor))).reduce((a,b)=>a+b,0);
    // Fichas confirmadas podem ter saldo histórico diferente do orçamento teórico.
    set('B33', ficha.formacao_confirmada && ficha.tipo==='jogador' ? gastos+(ficha.pontos_evolucao ?? 0) : orcamento);
    set('B34', ficha.formacao_confirmada && ficha.tipo==='jogador' ? ficha.pontos_evolucao ?? 0 : orcamento-gastos);
    codigos.forEach((codigo,i) => {
        const linha = primeiraCarta+i, p = posicoes[codigo];
        set('F'+linha,codigo);
        if (!p) return;
        set('G'+linha, {mao:'Mão', monte:'Monte', descarte:'Descarte'}[p.zona]);
        set('H'+linha,p.quantidade);
        set('I'+linha,p.preparo ?? 0);
        set('J'+linha,p.empunhada ? 'Sim' : 'Não');
    });
    const blob = new Blob([await pasta.xlsx.writeBuffer()],{type:mime});
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href=url;
    a.download=(ficha.nome.replace(/[^\p{L}\p{N} _-]/gu,'').trim() || 'Ficha') + ' - RPG 9.xlsx';
    document.body.append(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url),1500);
}
