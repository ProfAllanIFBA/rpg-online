import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { execFileSync } from 'node:child_process';
import { Workbook, SpreadsheetFile } from '@oai/artifact-tool';

// Execute este arquivo com o runtime de planilhas e informe os caminhos de regras.js e do XLSX.
const [regrasPath, destino] = process.argv.slice(2);
const {
    campos, colunas, abasDados, primeiraLinha, maxLinhas, linhaNotas, formato, indicadores,
    dificuldades, atributos, tiposPericia, tiposTraco, tiposItem, danos, chances
} = await import(pathToFileURL(path.resolve(regrasPath)).href);

const workbook = Workbook.create();
const ficha = workbook.worksheets.add('Ficha');
const tabelas = Object.fromEntries(Object.entries(abasDados).map(([chave, nome]) => [chave, workbook.worksheets.add(nome)]));
const ref = workbook.worksheets.add('Referência');
const fundo = '#EAF3F5';
const calculado = '#E8EFE2';
const corTitulo = '#173A3F';
const corSub = '#28565B';
const tinta = '#162D32';
const texto = '#546A6D';
const simNao = ['Sim','Não'];
const letra = i => String.fromCharCode(65 + i);
const fim = chave => primeiraLinha + maxLinhas[chave] - 1;

function valor(aba, celula, dado) { aba.getRange(celula).values = [[dado]]; }
function formula(aba, celula, expressao) { aba.getRange(celula).formulas = [[expressao]]; }
function faixa(aba, endereco, dado, cor = corSub) {
    const r = aba.getRange(endereco);
    r.merge();
    r.values = [[dado]];
    r.format.fill = cor;
    r.format.font = { bold: true, color: '#FFFFFF', size: 11 };
    r.format.rowHeight = 25;
}
function nota(aba, endereco, dado) {
    const r = aba.getRange(endereco);
    r.merge();
    r.values = [[dado]];
    r.format.font = { italic: true, color: texto };
    r.format.wrapText = true;
    r.format.rowHeight = 32;
}
function escolha(aba, endereco, values) {
    aba.getRange(endereco).dataValidation = { rule: { type:'list', values } };
}
function larguras(aba, valores) {
    valores.forEach((v, i) => { aba.getRange(letra(i) + ':' + letra(i)).format.columnWidth = v; });
}
for (const aba of [ficha, ...Object.values(tabelas), ref]) aba.showGridLines = false;

larguras(ficha, [31, 27, 4, 29, 22]);
faixa(ficha, 'A1:E1', formato, corTitulo);
nota(ficha, 'A2:E2', 'Preencha os campos azul-claros. Os valores em verde são calculados.');
faixa(ficha, 'A4:B4', 'Identificação');
faixa(ficha, 'A16:B16', 'Atributos e ajustes');
faixa(ficha, 'D4:E4', 'Valores calculados');
ficha.getRange('A5:E40').format.font.color = tinta;
for (const [chave, rotulo, linha, padrao] of Object.values(campos).flat()) {
    valor(ficha, 'A' + linha, rotulo);
    if (padrao !== '') valor(ficha, 'B' + linha, padrao);
    ficha.getRange('B' + linha).format.fill = fundo;
    if (chave === 'dinheiro' || chave === 'vel_extra') ficha.getRange('B' + linha).setNumberFormat('0.00');
}
escolha(ficha, 'B37', ['kg','lb']);
faixa(ficha, 'A39:E39', 'Anotações');
const notas = ficha.getRange('A' + linhaNotas + ':E' + linhaNotas);
notas.merge();
notas.format.fill = fundo;
notas.format.wrapText = true;
notas.format.verticalAlignment = 'top';
notas.format.rowHeight = 70;
nota(ficha, 'A42:E42', 'Use uma linha por perícia, traço ou item nas outras abas. Marque uma referência para Aparar e outra para Bloqueio nas perícias.');

const adicional = {
    pericias: [['Nível relativo', 15], ['NH', 10], ['Sucesso em 3d6', 18]],
    tracos: [],
    itens: [['Peso carregado', 16], ['Custo total', 14]]
};
const guias = {
    pericias: 'Informe F, M, D ou MD e o custo em pontos. Com zero pontos, preencha o padrão relativo quando a perícia tiver um teste por pré-definição.',
    tracos: 'Informe o custo final em pontos, com sinal negativo para desvantagens e peculiaridades.',
    itens: 'Use a mesma unidade da ficha. Marque os itens carregados e as proteções que entram na RD geral.'
};
for (const [chave, aba] of Object.entries(tabelas)) {
    const cab = [...colunas[chave].map(([, label, width]) => [label, width]), ...adicional[chave]];
    const ultima = letra(cab.length - 1);
    larguras(aba, cab.map(([, width]) => width));
    faixa(aba, 'A1:' + ultima + '1', abasDados[chave], corTitulo);
    nota(aba, 'A2:' + ultima + '2', guias[chave]);
    const r = aba.getRange('A4:' + ultima + '4');
    r.values = [cab.map(([label]) => label)];
    r.format.fill = corSub;
    r.format.font = { bold: true, color: '#FFFFFF' };
    r.format.rowHeight = 22;
    aba.getRange('A5:' + letra(colunas[chave].length - 1) + fim(chave)).format.fill = fundo;
    if (adicional[chave].length) {
        aba.getRange(letra(colunas[chave].length) + '5:' + ultima + fim(chave)).format.fill = calculado;
    }
    aba.freezePanes.freezeRows(4);
}
const pericias = tabelas.pericias;
escolha(pericias, 'B5:B' + fim('pericias'), tiposPericia);
escolha(pericias, 'C5:C' + fim('pericias'), atributos);
escolha(pericias, 'D5:D' + fim('pericias'), Object.keys(dificuldades));
escolha(pericias, 'H5:H' + fim('pericias'), simNao);
escolha(pericias, 'I5:I' + fim('pericias'), simNao);
escolha(tabelas.tracos, 'B5:B' + fim('tracos'), tiposTraco);
escolha(tabelas.itens, 'B5:B' + fim('itens'), tiposItem);
escolha(tabelas.itens, 'F5:F' + fim('itens'), simNao);
escolha(tabelas.itens, 'H5:H' + fim('itens'), simNao);

larguras(ref, [17, 17, 4, 14, 18, 18, 4, 11, 19]);
for (const [endereco, titulo] of [['A1:B1','Dificuldades'],['D1:F1','Dano por ST'],['H1:I1','Sucesso em 3d6']]) faixa(ref, endereco, titulo);
ref.getRange('A2:B5').values = Object.entries(dificuldades);
ref.getRange('D2:F' + (1 + danos.length)).values = danos;
ref.getRange('H2:I' + (1 + chances.length)).values = chances.map((quantia, nh) => [nh, quantia / 216]);
ref.getRange('I2:I' + (1 + chances.length)).setNumberFormat('0.0%');

for (let linha = primeiraLinha; linha <= fim('pericias'); linha++) {
    const [a,c,d,e,f,g,j,k] = ['A','C','D','E','F','G','J','K'].map(col => col + linha);
    const base = 'IF(' + c + '="ST",Ficha!$B$17,IF(' + c + '="DX",Ficha!$B$18,IF(' + c +
        '="IQ",Ficha!$B$19,IF(' + c + '="HT",Ficha!$B$20,IF(' + c +
        '="Vont",Ficha!$E$9,IF(' + c + '="Per",Ficha!$E$10,""))))))';
    formula(pericias, j, '=IF(' + a + '="","",IF(' + e + '>0,IFERROR(VLOOKUP(' + d +
        ",'Referência'!$A$2:$B$5,2,FALSE)+IF(" + e + '<4,IF(' + e + '>=2,1,0),INT(' + e +
        '/4)+1),""),IF(ISNUMBER(' + g + '),' + g + ',"")))');
    formula(pericias, k, '=IF(AND(ISNUMBER(' + j + '),ISNUMBER(' + base + ')),' + base + '+' + j + '+' + f + ',"")');
    formula(pericias, 'L' + linha, '=IF(ISNUMBER(' + k + '),VLOOKUP(MAX(0,MIN(16,' + k +
        ")),'Referência'!$H$2:$I$18,2,FALSE),\"\")");
}
pericias.getRange('L5:L' + fim('pericias')).setNumberFormat('0.0%');
for (let linha = primeiraLinha; linha <= fim('itens'); linha++) {
    formula(tabelas.itens, 'L' + linha, '=IF(A' + linha + '="","",IF(F' + linha + '="Sim",C' + linha + '*D' + linha + ',0))');
    formula(tabelas.itens, 'M' + linha, '=IF(A' + linha + '="","",C' + linha + '*E' + linha + ')');
}
tabelas.itens.getRange('D5:D' + fim('itens')).setNumberFormat('0.###');
tabelas.itens.getRange('E5:E' + fim('itens')).setNumberFormat('0.00');
tabelas.itens.getRange('L5:L' + fim('itens')).setNumberFormat('0.###');
tabelas.itens.getRange('M5:M' + fim('itens')).setNumberFormat('0.00');

function refDefesa(coluna, modificador) {
    const nh = "INDEX('Perícias'!K5:K" + fim('pericias') + ",MATCH(\"Sim\",'Perícias'!" + coluna + '5:' + coluna + fim('pericias') + ',0))';
    return 'IFERROR(IF(ISNUMBER(' + nh + '),INT(' + nh + '/2)+3+B' + modificador + '+B35,""),"")';
}
const tabelaDanos = "'Referência'!$D$2:$F$" + (1 + danos.length);
const expressoes = {
    pv:'B17+B21', pv_atual:'E5-B27', pf:'B20+B22', pf_atual:'E7-B28',
    vontade:'B19+B23', percepcao:'B19+B24', velocidade:'(B18+B20)/4+B25', movimento:'MAX(0,INT(E11)+B26)',
    st_carga:'B17+B29', st_golpe:'B17+B30', carga_basica:'MAX(0,E13)^2/IF(B37="lb",5,10)',
    peso_carregado:'SUM(Equipamento!L5:L'+fim('itens')+')',
    carga:'IF(E17<=E16+0.000000001,0,IF(E17<=2*E16+0.000000001,1,IF(E17<=3*E16+0.000000001,2,IF(E17<=6*E16+0.000000001,3,IF(E17<=10*E16+0.000000001,4,5)))))',
    movimento_carga:'IF(OR(E18=5,E12=0),0,MAX(1,INT(E12*(5-E18)/5)))',
    esquiva:'IF(E18=5,"",INT(E11)+3-E18+B32+B35)', aparar:refDefesa('H',33), bloqueio:refDefesa('I',34),
    rd:'B36+SUMIF(Equipamento!H5:H'+fim('itens')+',"Sim",Equipamento!G5:G'+fim('itens')+')',
    gdp:'IF(AND(E14>=1,E14<=100),VLOOKUP(E14,'+tabelaDanos+',2,TRUE),"")',
    geb:'IF(AND(E14>=1,E14<=100),VLOOKUP(E14,'+tabelaDanos+',3,TRUE),"")',
    pontos_gastos:"(B17+B20-20)*10+(B18+B19-20)*20+B31+SUM('Perícias'!E5:E"+fim('pericias')+")+SUM('Traços'!C5:C"+fim('tracos')+')',
    pontos_restantes:'B14-E29', custo_equipamento:'SUM(Equipamento!M5:M'+fim('itens')+')'
};
for (const [chave, label, linha] of indicadores) {
    valor(ficha, 'D' + linha, label);
    formula(ficha, 'E' + linha, '=' + expressoes[chave]);
    ficha.getRange('E' + linha).format.fill = calculado;
}
ficha.getRange('E11').setNumberFormat('0.00');
ficha.getRange('E16:E17').setNumberFormat('0.###');
ficha.getRange('E31').setNumberFormat('0.00');
workbook.recalculate();
const checks = ficha.getRange('E5:E31').values.map(row => row[0]);
if (checks[0] !== 10 || checks[16] !== 8 || checks[25] !== 100) {
    throw new Error('Falha na verificação da ficha vazia: ' + JSON.stringify(checks));
}
const arquivo = await SpreadsheetFile.exportXlsx(workbook);
await arquivo.save(destino);
// Mantém o namespace OOXML como padrão para leitores que esperam workbook e worksheet sem prefixo.
execFileSync('python3', ['-c', `
import io, pathlib, sys, zipfile
path = pathlib.Path(sys.argv[1])
buffer = io.BytesIO()
with zipfile.ZipFile(path) as original, zipfile.ZipFile(buffer, 'w', zipfile.ZIP_DEFLATED) as final:
    for nome in original.namelist():
        dados = original.read(nome)
        if nome.startswith('xl/') and nome.endswith('.xml'):
            namespace = b'xmlns:x="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
            if namespace in dados:
                dados = dados.replace(namespace, namespace.replace(b'xmlns:x', b'xmlns'))
                dados = dados.replace(b'<x:', b'<').replace(b'</x:', b'</')
        final.writestr(nome, dados)
path.write_bytes(buffer.getvalue())
`, destino]);
if (process.env.GURPS_RENDER) {
    const fs = await import('node:fs/promises');
    const imagem = await workbook.render({sheetName:'Ficha', range:'A1:E42', scale:1, format:'png'});
    await fs.writeFile(process.env.GURPS_RENDER, new Uint8Array(await imagem.arrayBuffer()));
}
