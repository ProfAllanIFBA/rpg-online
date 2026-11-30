import {
    abasDados, atributos, calcular, campos, colunas, dificuldades, fichaVazia, formato, indicadores,
    linhaNotas, maxLinhas, primeiraLinha, tiposItem, tiposPericia, tiposTraco
} from './regras.js?v=1';

const mime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
let bibExcel;
let modelo;

export function biblioteca() {
    if (globalThis.ExcelJS) return Promise.resolve(globalThis.ExcelJS);
    if (!bibExcel) {
        bibExcel = new Promise((resolve, reject) => {
            const script = document.createElement('script');
            script.src = 'https://cdn.jsdelivr.net/npm/exceljs@4.4.0/dist/exceljs.min.js';
            script.integrity = 'sha384-Pqp51FUN2/qzfxZxBCtF0stpc9ONI6MYZpVqmo8m20SoaQCzf+arZvACkLkirlPz';
            script.crossOrigin = 'anonymous';
            script.onload = () => resolve(globalThis.ExcelJS);
            script.onerror = () => { script.remove(); reject(new Error('A biblioteca do Excel não carregou. Tente novamente.')); };
            document.head.append(script);
        }).catch(erro => { bibExcel = null; throw erro; });
    }
    return bibExcel;
}

export const enderecoModelo = new URL('./modelo-gurps.xlsx?v=2', import.meta.url).href;

function conferirZip(bytes, restrito) {
    const d = new DataView(bytes);
    let fim = d.byteLength - 22;
    for (; fim >= Math.max(0, d.byteLength - 65557); fim--) {
        if (d.getUint32(fim, true) === 0x06054b50 && fim + 22 + d.getUint16(fim + 20, true) === d.byteLength) break;
    }
    if (fim < Math.max(0, d.byteLength - 65557)) throw new Error('O arquivo não é um Excel .xlsx válido.');
    const entradas = d.getUint16(fim + 10, true);
    let offset = d.getUint32(fim + 16, true);
    let total = 0;
    for (let i = 0; i < entradas; i++) {
        if (offset + 46 > fim || d.getUint32(offset, true) !== 0x02014b50) {
            throw new Error('A estrutura do arquivo Excel está incompleta.');
        }
        const tamanhoNome = d.getUint16(offset + 28, true);
        if (offset + 46 + tamanhoNome > fim) throw new Error('Arquivo Excel incompleto.');
        if (restrito) {
            const nome = new TextDecoder().decode(new Uint8Array(bytes, offset + 46, tamanhoNome)).toLowerCase();
            if (/vbaproject|activex|embeddings|externallinks|connections\.xml|macrosheets/.test(nome)) {
                throw new Error('Use um modelo .xlsx sem macros, objetos incorporados ou conexões externas.');
            }
        }
        total += d.getUint32(offset + 24, true);
        if (total > (restrito ? 6 : 120) * 1024 * 1024) throw new Error('A pasta de trabalho é grande demais. Exporte só a aba do personagem.');
        offset += 46 + d.getUint16(offset + 28, true) + d.getUint16(offset + 30, true) + d.getUint16(offset + 32, true);
    }
}

function valor(aba, endereco) {
    const v = aba.getCell(endereco).value;
    if (v == null || typeof v !== 'object') return v;
    if ('result' in v) return typeof v.result === 'object' ? null : v.result;
    if (v.richText) return v.richText.map(parte => parte.text).join('');
    return v.text ?? null;
}

function texto(v) {
    const s = String(v ?? '').trim();
    return s === '-' || s === '—' ? '' : s;
}

function numero(v, padrao = 0) {
    const s = texto(v);
    if (!s) return padrao;
    const n = typeof v === 'number' ? v : Number(s.includes(',') ? s.replaceAll('.', '').replace(',', '.') : s);
    if (!Number.isFinite(n)) throw new Error('Esperava um número e encontrei "' + s.slice(0, 30) + '".');
    return n;
}

const normal = v => texto(v).normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();
const sim = v => v === true || ['sim','s','true','1'].includes(normal(v));

function opcao(lista, v, padrao) {
    if (!texto(v)) return padrao;
    const achou = lista.find(item => normal(item) === normal(v));
    if (achou == null) throw new Error('Opção inválida "' + texto(v).slice(0, 40) + '".');
    return achou;
}

function atributo(v) {
    const aliases = { will: 'Vont', vontade: 'Vont', percepcao: 'Per' };
    return opcao(atributos, aliases[normal(v)] ?? v, 'DX');
}

function linhas(wb, chave, ler) {
    const aba = wb.getWorksheet(abasDados[chave]);
    if (!aba) throw new Error('A aba ' + abasDados[chave] + ' está faltando no modelo.');
    const resultados = [];
    aba.eachRow((row, linha) => {
        if (linha < primeiraLinha || !texto(valor(aba, 'A' + linha))) return;
        if (linha >= primeiraLinha + maxLinhas[chave]) {
            throw new Error('O conteúdo da aba ' + abasDados[chave] + ' ultrapassa as linhas do modelo.');
        }
        const v = col => valor(aba, col + linha);
        try { resultados.push(ler(v)); }
        catch (erro) { throw new Error(abasDados[chave] + ', linha ' + linha + '. ' + erro.message); }
    });
    return resultados;
}

function lerModelo(wb) {
    const aba = wb.getWorksheet('Ficha');
    const ficha = fichaVazia();
    for (const [chave, , linha, padrao, passo] of Object.values(campos).flat()) {
        const v = valor(aba, 'B' + linha);
        ficha[chave] = passo == null ? (chave === 'unidade' ? opcao(['kg','lb'], v, padrao) : texto(v)) : numero(v, padrao);
    }
    ficha.notas = texto(valor(aba, 'A' + linhaNotas));
    ficha.pericias = linhas(wb, 'pericias', v => ({
        nome: texto(v('A')), tipo: opcao(tiposPericia, v('B'), 'Perícia'), atributo: atributo(v('C')),
        dificuldade: opcao(Object.keys(dificuldades), v('D'), 'F'), pontos: numero(v('E')),
        mod: numero(v('F')), padrao: numero(v('G'), null), aparar: sim(v('H')), bloqueio: sim(v('I'))
    }));
    ficha.tracos = linhas(wb, 'tracos', v => ({
        nome: texto(v('A')), tipo: opcao(tiposTraco, v('B'), 'Outro'), pontos: numero(v('C')), notas: texto(v('D'))
    }));
    ficha.itens = linhas(wb, 'itens', v => ({
        nome: texto(v('A')), tipo: opcao(tiposItem, v('B'), 'Outro'), quantidade: numero(v('C'), 1),
        peso: numero(v('D')), custo: numero(v('E')), carregado: texto(v('F')) === '' || sim(v('F')), rd: numero(v('G')),
        usar_rd: sim(v('H')), dano: texto(v('I')), alcance: texto(v('J')), notas: texto(v('K'))
    }));
    return ficha;
}

function linhaBaseLegada(aba) {
    for (let i = 4; i <= 16; i++) {
        if (normal(valor(aba, 'H' + (i - 3))) !== 'ficha do personagem') continue;
        if (atributos.slice(0, 4).every((key, j) => valor(aba, 'H' + (i + j)) === key)) return i;
    }
    return null;
}

function lerLegado(aba, base) {
    const ficha = fichaVazia();
    const v = (col, desloc) => valor(aba, col + (base + desloc));
    const n = (col, desloc, padrao = 0) => numero(v(col, desloc), padrao);
    const s = (col, desloc) => texto(v(col, desloc));
    ficha.jogador = s('L',-2);
    ficha.nome = s('I',-2) || (ficha.jogador === 'Jogador 1' ? '' : ficha.jogador);
    ficha.raca = s('P',-2);
    ficha.profissao = s('S',-2);
    ficha.genero = s('Q',7);
    ficha.altura = s('Q',3);
    ficha.peso = s('Q',4);
    ficha.idade = s('Q',5);
    ficha.dinheiro = n('Q',2);
    ficha.pontos = n('U',2,100);
    ficha.unidade = 'lb'; // A ficha de origem usa ST²/5 na tabela de carga.
    for (const [i, key] of ['st','dx','iq','ht'].entries()) ficha[key] = n('I', i, 10);
    [ficha.pv_extra, ficha.pf_extra] = [n('I',4),n('I',5)];
    [ficha.vont_extra, ficha.per_extra] = [n('L',4)+n('M',4),n('L',5)+n('M',5)];
    [ficha.pv_perdidos, ficha.pf_perdidos] = [n('O',0),n('O',1)];
    [ficha.st_carga, ficha.st_golpe] = [n('J',6),n('J',7)];
    [ficha.mod_esquiva, ficha.mod_aparar, ficha.mod_bloqueio, ficha.bd] = [n('O',4),n('O',6),n('O',8),n('J',66)];
    ficha.notas = Array.from({length:11}, (_, i) => s('A',42+i)).filter(Boolean).join('\n');

    function lerPericias(inicio, fim, [nome, dif, rel, attr, mod, custo], tipo) {
        for (let i = inicio; i <= fim; i++) {
            const nomePericia = s(nome,i);
            if (!nomePericia) continue;
            const dificuldade = opcao(Object.keys(dificuldades), v(dif,i), 'F');
            const relativo = n(rel,i);
            const degrau = relativo - dificuldades[dificuldade];
            const calculados = degrau < 0 ? 0 : degrau === 0 ? 1 : degrau === 1 ? 2 : (degrau - 1) * 4;
            const pontos = n(custo,i,calculados) || calculados;
            ficha.pericias.push({
                nome:nomePericia, tipo, atributo:atributo(v(attr,i)), dificuldade, pontos,
                mod:n(mod,i), padrao:pontos ? null : relativo,
                aparar:inicio === 12 && i === 13, bloqueio:inicio === 12 && i === 12
            });
        }
    }
    lerPericias(12,52,['N','Q','S','T','V','U'],'Perícia');
    lerPericias(104,241,['H','K','M','N','P','O'],'Perícia');

    for (const [ini, fim, positivo] of [[11,33,true],[35,51,false]]) {
        for (let i=ini; i<=fim; i++) {
            const nome = s('H',i);
            if (!nome) continue;
            const pontos = n('M',i);
            const tipo = positivo ? (pontos === 1 ? 'Qualidade' : 'Vantagem') :
                (pontos === -1 ? 'Peculiaridade' : 'Desvantagem');
            ficha.tracos.push({ nome, pontos, tipo, notas:'' });
        }
    }
    const detalhe = (i, colunas) => colunas.flatMap(([col, label]) => {
        const a = s(col,i);
        return a && a !== '0' ? [label + ' ' + a] : [];
    }).join(' · ');
    function item(i, nomeCol, tipo, pesoCol, custoCol, complemento = {}) {
        const nome = s(nomeCol,i);
        if (!nome) return;
        const peso = n(pesoCol,i), custo = n(custoCol,i);
        if (/^(arma principal|escudo principal|armadura completa \(se for o caso\))$/i.test(nome)
            && !peso && !custo && !complemento.rd && !complemento.dano && !complemento.notas) return;
        ficha.itens.push({
            nome, tipo, quantidade:1, carregado:true, peso, custo, rd:0, usar_rd:false,
            dano:'', alcance:'', notas:'', ...complemento
        });
    }
    for (let i=55;i<=57;i++) item(i,'H','Corpo a corpo','U','S',{
        dano:detalhe(i,[['J','Corte'],['K','Perf.'],['L','Cont.']]),
        alcance:s('M',i), notas:[s('P',i),detalhe(i,[['O','Aparar']])].filter(Boolean).join(' · ')
    });
    for (let i=61;i<=63;i++) item(i,'H','À distância','U','S',{
        dano:s('J',i), alcance:s('L',i), notas:detalhe(i,[['M','Prec.'],['N','CdT'],['O','Tiros'],['P','ST'],['Q','Magnitude']])
    });
    for (let i=66;i<=67;i++) item(i,'H','Escudo','U','S',{
        rd:n('L',i), notas:detalhe(i,[['I','Bloqueio'],['J','BD'],['M','PV'],['N','PV perdidos'],['P','CL'],['Q','Local']])
    });
    for (let i=71;i<=76;i++) item(i,'H','Armadura','M','L',{
        rd:n('J',i), usar_rd:true, notas:detalhe(i,[['K','Local']])
    });
    for (let i=71;i<=97;i++) {
        if (i !== 78) item(i,'N','Outro','U','S');
    }
    return ficha;
}

export function detectarFichas(wb) {
    const folha = wb.getWorksheet('Ficha');
    if (folha && valor(folha,'A1') === formato) return [{ nome:'Ficha', ler:() => lerModelo(wb) }];
    const fichas = wb.worksheets.flatMap(aba => {
        const base = linhaBaseLegada(aba);
        return base == null ? [] : [{ nome:aba.name, ler:() => lerLegado(aba, base), legada:true }];
    });
    if (!fichas.length) throw new Error('Nenhuma ficha reconhecida. Use o modelo da mesa ou um .xlsx exportado de GURPS 4ed - Fantasia.');
    return fichas;
}

export async function abrirPastaExcel(arquivo, restrito = false) {
    if (!arquivo || !/\.xlsx$/i.test(arquivo.name) || arquivo.size > (restrito ? 2 : 25) * 1024 * 1024) {
        throw new Error('Escolha um arquivo .xlsx de até ' + (restrito ? 2 : 25) + ' MB.');
    }
    const dados = await arquivo.arrayBuffer();
    conferirZip(dados, restrito);
    const Excel = await biblioteca();
    const wb = new Excel.Workbook();
    await wb.xlsx.load(dados);
    return wb;
}

export async function abrirExcel(arquivo) {
    return detectarFichas(await abrirPastaExcel(arquivo));
}

async function obterModelo() {
    if (!modelo) {
        modelo = fetch(enderecoModelo).then(r => {
            if (!r.ok) throw new Error('O modelo Excel não pôde ser carregado.');
            return r.arrayBuffer();
        }).catch(erro => { modelo = null; throw erro; });
    }
    return modelo;
}

export async function gerarExcel(dados, Excel, bytes) {
    const wb = new Excel.Workbook();
    await wb.xlsx.load(bytes);
    wb.calcProperties.fullCalcOnLoad = true;
    const folha = wb.getWorksheet('Ficha');
    const valores = calcular(dados);
    const set = (aba, endereco, v) => { aba.getCell(endereco).value = v === '' ? null : v; };
    const cache = (aba, endereco, result) => {
        const cell = aba.getCell(endereco);
        cell.value = { formula:cell.formula, result:result ?? '' };
    };
    for (const [chave, , linha] of Object.values(campos).flat()) set(folha, 'B' + linha, dados[chave]);
    set(folha, 'A'+linhaNotas, dados.notas);
    for (const [chave, , linha] of indicadores) cache(folha, 'E'+linha, valores[chave]);
    for (const [chave, nome] of Object.entries(abasDados)) {
        const aba = wb.getWorksheet(nome);
        dados[chave].forEach((r, i) => {
            const linha = i + primeiraLinha;
            colunas[chave].forEach(([key], j) => {
                const v = r[key];
                aba.getCell(linha,j+1).value = typeof v === 'boolean' ? (v ? 'Sim' : 'Não') : (v === '' ? null : v);
            });
            if (chave === 'pericias') {
                const { relativo, nh, chance } = valores.pericias[i];
                cache(aba, 'J'+linha, relativo);
                cache(aba, 'K'+linha, nh);
                cache(aba, 'L'+linha, chance);
            } else if (chave === 'itens') {
                cache(aba, 'L'+linha, r.carregado ? r.peso * r.quantidade : 0);
                cache(aba, 'M'+linha, r.custo * r.quantidade);
            }
        });
    }
    return wb.xlsx.writeBuffer();
}

export async function baixarExcel(dados) {
    const [Excel, bytes] = await Promise.all([biblioteca(), obterModelo()]);
    const buf = await gerarExcel(dados, Excel, bytes);
    const url = URL.createObjectURL(new Blob([buf], {type:mime}));
    const link = document.createElement('a');
    link.href = url;
    const nome = dados.nome.replace(/[^\p{L}\p{N} _-]/gu,'').trim() || 'personagem';
    link.download = nome + ' - GURPS.xlsx';
    document.body.append(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1500);
}
