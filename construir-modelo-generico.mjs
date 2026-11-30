import { Workbook, SpreadsheetFile } from '@oai/artifact-tool';

import { normalizarModelo } from './normalizar-modelo.mjs';

const pasta = Workbook.create();
const aba = pasta.worksheets.add('Ficha');
aba.showGridLines = false;
aba.getRange('A:A').format.columnWidth = 72;
function faixa(endereco, texto) {
    const celula = aba.getRange(endereco);
    celula.values = [[texto]];
    celula.format.fill = '#504133';
    celula.format.font = { bold:true, color:'#FFFFFF' };
    celula.format.rowHeight = 28;
}
faixa('A1', 'RPG Online | Ficha genérica | 1');
aba.getRange('A2').values = [['Preencha os dois campos amarelos. Use quebras de linha nas anotações.']];
faixa('A4','Nome do personagem');
faixa('A7','Ficha e anotações');
for (const [ref, altura] of [['A5',32],['A8',250]]) {
    const celula = aba.getRange(ref);
    celula.format.fill = '#FFF2D8';
    celula.format.rowHeight = altura;
    celula.format.wrapText = true;
    celula.format.verticalAlignment = 'top';
    celula.setNumberFormat('@');
}
await (await SpreadsheetFile.exportXlsx(pasta)).save(process.argv[2]);
normalizarModelo(process.argv[2]);
