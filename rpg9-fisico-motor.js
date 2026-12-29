// Geometria de impressão e verificação de arquivos, independentes do DOM.
export function paginasComuns(itens,versos=true) {
    const pilha=[];
    for(const item of itens) {
        if(!Number.isSafeInteger(item.quantidade)||item.quantidade<1||item.quantidade>99)throw Error('Quantidade: 1 a 99.');
        for(let i=0;i<item.quantidade;i++)pilha.push(item);
        if(pilha.length>450)throw Error('Divida o baralho em lotes de até 450 exemplares.');
    }
    const paginas=[];
    for(let i=0;i<pilha.length;i+=9){
        const frente=Array.from({length:9},(_,j)=>pilha[i+j]??null);
        paginas.push({tipo:'frente',itens:frente});
        // Duplex borda longa: refletir colunas, inclusive espaços vazios.
        if(versos)paginas.push({tipo:'verso',itens:frente.map((_,j)=>frente[Math.floor(j/3)*3+2-j%3])});
    }
    return paginas;
}
export function dimensoesEstruturais(largura,altura) {
    if(!Number.isInteger(largura)||largura<70||largura>196||!Number.isInteger(altura)||altura<90||altura>267)
        throw Error('Dimensões experimentais: 70–196 × 90–267 mm, inteiros.');
    return {largura,altura};
}
export async function selarEstado(conteudo,versao=1) {
    const bytes=new TextEncoder().encode(JSON.stringify(conteudo));
    const hash=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),v=>v.toString(16).padStart(2,'0')).join('');
    return {formato:'rpg9.estado-fisico',versao,sha256:hash,conteudo};
}
export async function conferirEstado(arquivo) {
    if(arquivo?.formato!=='rpg9.estado-fisico'||![1,2].includes(arquivo.versao)||!arquivo.conteudo)throw Error('Arquivo de estado incompatível.');
    if((await selarEstado(arquivo.conteudo,arquivo.versao)).sha256!==arquivo.sha256)throw Error('Integridade inválida: o conteúdo foi alterado ou corrompido.');
    if(arquivo.versao===1) {
        const c=arquivo.conteudo;
        if(!c.sala?.id||!Array.isArray(c.chat))throw Error('Arquivo de estado incompatível.');
        return c;
    }
    // A string original preserva números do PostgreSQL além da precisão do JS.
    const {retrato}=arquivo.conteudo;
    const doc=JSON.parse(retrato), t=doc.tabelas;
    if(doc.versao!==2||!doc.sala||t?.salas?.[0]?.id!==doc.sala||t.salas[0].modo!=='rpg9'||
       !['fichas','cartas','cenas','eventos','mesas','sessoes','vinculos','participantes'].every(k=>Array.isArray(t[k])))
        throw Error('Campanha v2 incompleta ou incompatível.');
    return {retrato,sala:t.salas[0],exportado_em:doc.exportado_em,fichas:t.fichas,cartas:t.cartas,estado_cenas:t.cenas,chat:t.eventos};
}
