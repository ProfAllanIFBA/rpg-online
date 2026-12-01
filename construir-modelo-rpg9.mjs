import { Workbook, SpreadsheetFile } from '@oai/artifact-tool';
import { normalizarModelo } from './normalizar-modelo.mjs';

const wb=Workbook.create();
const aba=wb.worksheets.add('Ficha');
aba.showGridLines=false;
const destino=process.argv[2];
function valor(a,v) { aba.getRange(a).values=[[v]]; }
function faixa(str, label) {
    const r=aba.getRange(str);
    r.merge();
    r.values=[[label]];
    r.format.fill='#574433';
    r.format.font={bold:true,color:'#FFFFFF'};
    r.format.rowHeight=23;
}
function editavel(a) { aba.getRange(a).format.fill='#FFF2D8'; }
for(const [col,largura] of [['A',26],['B',17],['C',19],['D',22],['E',5],['F',33],['G',18],['H',16],['I',18],['J',18]]) {
    aba.getRange(col+':'+col).format.columnWidth=largura;
}
faixa('A1:J1','RPG Online | Ficha RPG 9 | 4');
aba.getRange('A2:J2').merge();
valor('A2','Informe um ID por linha. Use Mão, Monte ou Descarte. Nos campos opcionais, indique quantidade, turnos de preparo restantes e Sim ou Não para equipada.');
faixa('A4:D4','Personagem');
aba.getRange('F4:J4').values=[['ID da carta','Zona','Quantidade','Preparo restante','Equipada?']];
aba.getRange('F4:J4').format.fill='#574433';
aba.getRange('F4:J4').format.font={bold:true,color:'#FFFFFF'};
aba.getRange('A5:A8').values=[['Nome'],['Nível'],['PA atual'],['PA por turno']];
valor('B6',1);
aba.getRange('B8').formulas=[['=IF(D8<>"",D8,2+INT((B6-1)/3))']];
valor('C8','PA base manual');
editavel('B5:B7');
editavel('D8');
aba.getRange('B8').format.fill='#E1EDDD';
faixa('A9:D9','Atributos');
aba.getRange('A10:C10').values=[['Atributo','Base','Atual']];
aba.getRange('A11:A19').values=['F · Força','A · Agilidade','V · Vigor','I · Intelecto','P · Percepção','D · Determinação','E · Essência','C · Carisma','S · Sorte'].map(x=>[x]);
aba.getRange('B11:B19').values=Array.from({length:9},()=>[0]);
editavel('B11:C19');
aba.getRange('A21:D21').merge();
valor('A21','Atual em branco acompanha a base. Base em branco indica ausência.');
aba.getRange('A21:D21').format.wrapText=true;
aba.getRange('A21:D21').format.rowHeight=28;
faixa('A23:D23','Anotações');
aba.getRange('A24:D24').merge();
aba.getRange('A24:D24').format.rowHeight=68;
aba.getRange('A24:D24').format.wrapText=true;
editavel('A24:D24');
faixa('A26:D26','Forças');
aba.getRange('A27:D27').values=[['Força','Base','Atual','Base manual']];
aba.getRange('A28:A30').values=[['FV'],['FM'],['FE']];
for(let i=0;i<3;i++) {
    const lin=28+i;
    const base='B'+(11+3*i)+':B'+(13+3*i);
    aba.getRange('B'+lin).formulas=[['=IF(D'+lin+'<>"",D'+lin+',IF(COUNT('+base+')=3,MAX(1,2*(SUM('+base+')+$B$6)),""))']];
}
editavel('C28:D30');
aba.getRange('B28:B30').format.fill='#E1EDDD';
faixa('A32:D32','Pontos de atributo do jogador');
valor('A33','Orçamento do nível');
aba.getRange('B33').formulas=[['=D33+B6-1']];
valor('C33','Pontos iniciais');
valor('D33',6);
editavel('D33');
valor('A34','Saldo');
aba.getRange('B34').formulas=[['=B33-SUMIF(B11:B19,">0",B11:B19)+MIN(4,-SUMIF(B11:B19,"<0",B11:B19))']];
aba.getRange('A36:D36').merge();
valor('A36','Atual em branco começa na base. Use a base manual para uma exceção.');
aba.getRange('A36:D36').format.wrapText=true;
aba.getRange('A36:D36').format.rowHeight=30;
faixa('A38:D38','Itens livres');
aba.getRange('A39:D39').merge();
aba.getRange('A39:D39').format.rowHeight=68;
aba.getRange('A39:D39').format.wrapText=true;
editavel('A39:D39');
editavel('F5:J104');
aba.getRange('F5:F104').setNumberFormat('@');
aba.freezePanes.freezeRows(4);
wb.recalculate();
if(aba.getRange('B28').values[0][0]!==2) throw new Error('Máximo de FV incorreto.');
await (await SpreadsheetFile.exportXlsx(wb)).save(destino);
normalizarModelo(destino);
