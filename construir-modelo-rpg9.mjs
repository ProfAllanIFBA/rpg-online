import { Workbook, SpreadsheetFile } from '@oai/artifact-tool';
import { execFileSync } from 'node:child_process';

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
for(const [col,largura] of [['A',26],['B',17],['C',19],['D',16],['E',5],['F',33]]) {
    aba.getRange(col+':'+col).format.columnWidth=largura;
}
faixa('A1:F1','RPG Online | Ficha RPG 9 | 1');
aba.getRange('A2:F2').merge();
valor('A2','Edite os campos amarelos. Em F, informe um ID de carta por linha.');
faixa('A4:D4','Personagem');
valor('F4','IDs de cartas da sala');
aba.getRange('F4').format.fill='#574433';
aba.getRange('F4').format.font={bold:true,color:'#FFFFFF'};
aba.getRange('A5:A8').values=[['Nome'],['Nível'],['PA atual'],['PA por turno']];
aba.getRange('B6:B8').values=[[1],[2],[2]];
editavel('B5:B8');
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
aba.getRange('A27:D27').values=[['Força','Atual','Máximo manual','Máximo']];
aba.getRange('A28:A30').values=[['FV'],['FM'],['FE']];
for(let i=0;i<3;i++) {
    const lin=28+i;
    const base='B'+(11+3*i)+':B'+(13+3*i);
    aba.getRange('D'+lin).formulas=[['=IF(C'+lin+'<>"",C'+lin+',IF(COUNT('+base+')=3,MAX(1,2*(SUM('+base+')+$B$6)),""))']];
}
editavel('B28:C30');
aba.getRange('D28:D30').format.fill='#E1EDDD';
editavel('F5:F104');
aba.getRange('F5:F104').setNumberFormat('@');
aba.freezePanes.freezeRows(4);
wb.recalculate();
if(aba.getRange('D28').values[0][0]!==2) throw new Error('Máximo de FV incorreto.');
await (await SpreadsheetFile.exportXlsx(wb)).save(destino);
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
