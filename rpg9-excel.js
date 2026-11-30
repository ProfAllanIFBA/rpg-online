import { atributos, reservas } from './rpg9-ui.js?v=2';
import { abrirPastaExcel, biblioteca } from './gurps/excel.js?v=3';

export const tituloModelo = 'RPG Online | Ficha RPG 9 | 1';
export const modeloRpg9 = new URL('./modelo-rpg9.xlsx?v=1', import.meta.url).href;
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
    if (!aba || valor(aba,'A1') !== tituloModelo) throw new Error('Use o modelo Excel do RPG 9.');
    const nome = String(valor(aba,campos.nome) ?? '').trim();
    const notas = String(valor(aba,campos.notas) ?? '');
    if (nome.length > 80 || notas.length > 4000) throw new Error('Revise o tamanho do nome e das anotações.');
    const lerAtributos = col => Object.fromEntries(atributos.map(([sigla], i) => [sigla, inteiro(aba,col + (11+i))]));
    const codigos = [];
    aba.eachRow((linha, i) => {
        if (i < primeiraCarta || linha.getCell(6).value == null) return;
        const codigo = String(valor(aba,'F'+i)).trim();
        if (!codigo) return;
        if (i >= primeiraCarta + maxCartas) throw new Error('Use as 100 linhas reservadas aos IDs.');
        codigos.push(codigo);
    });
    return {
        nome, notas, nivel:inteiro(aba,campos.nivel,1), pa:inteiro(aba,campos.pa,2),
        pa_turno:inteiro(aba,campos.pa_turno,2), atributos:lerAtributos('B'), atuais:lerAtributos('C'),
        forcas:Object.fromEntries(reservas.map(([sigla],i) => [sigla,{
            atual:inteiro(aba,'B'+(28+i)), limite:inteiro(aba,'C'+(28+i))
        }])),
        codigos
    };
}

export async function exportarFichaExcel(ficha, codigos) {
    const [Excel, resposta] = await Promise.all([biblioteca(),fetch(modeloRpg9)]);
    if (!resposta.ok) throw new Error('Não foi possível carregar o modelo Excel.');
    const pasta = new Excel.Workbook();
    await pasta.xlsx.load(await resposta.arrayBuffer());
    pasta.calcProperties.fullCalcOnLoad = true;
    const aba = pasta.getWorksheet('Ficha');
    const set = (endereco, v) => { aba.getCell(endereco).value = v ?? null; };
    for (const [chave, endereco] of Object.entries(campos)) set(endereco,ficha[chave]);
    atributos.forEach(([sigla],i) => {
        set('B'+(11+i),ficha.atributos[sigla]);
        set('C'+(11+i),ficha.atuais[sigla]);
    });
    reservas.forEach(([sigla],i) => {
        const forca = ficha.forcas[sigla];
        set('B'+(28+i),forca?.atual);
        set('C'+(28+i),forca?.limite);
        const calculo = aba.getCell('D'+(28+i));
        calculo.value = {formula:calculo.formula,result:forca?.maximo ?? ''};
    });
    codigos.forEach((codigo,i) => set('F'+(primeiraCarta+i),codigo));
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
