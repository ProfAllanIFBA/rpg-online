import { execFileSync } from 'node:child_process';

// Mantém o namespace OOXML como padrão para leitores que esperam workbook e worksheet sem prefixo.
export function normalizarModelo(destino) {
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
}
