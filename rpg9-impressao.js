import { legendaImpressa } from './rpg9-simbolos.js?v=6';
import { botao, marcar, no } from './rpg9-ui.js?v=7';

export function escolherImpressao(mesa, montar) {
    const lista = no('fieldset', null, 'rpg9-fichas-destino');
    lista.append(no('legend','Cartas para imprimir'));
    for (const c of mesa.estado.cartas) lista.append(marcar(c.nome + ' · ' + c.tipo,c.id,false));
    const todas = botao('Marcar todas', () => lista.querySelectorAll('input').forEach(i => { i.checked=true; }));
    mesa.abrirFormulario('Imprimir cartas', [todas,lista], 'Preparar impressão', async () => {
        const ids = [...lista.querySelectorAll('input:checked')].map(i => i.value);
        if (!ids.length) throw new Error('Marque pelo menos uma carta.');
        const cartas=[];
        for (let i=0;i<ids.length;i+=6) cartas.push(...await Promise.all(ids.slice(i,i+6).map(p_carta => mesa.rpc('rpg9_carta',{p_carta}))));
        await imprimirCartas(cartas, carta => montar(carta, mesa.estado));
    });
}

export async function imprimirCartas(cartas,montar) {
    const frame = document.createElement('iframe');
    frame.title='Impressão das cartas RPG 9';
    frame.style.cssText='position:fixed;left:-200vw;top:0;width:210mm;height:297mm;border:0';
    document.body.append(frame);
    try {
        const doc=frame.contentDocument;
        doc.documentElement.lang = 'pt-BR';
        doc.title = 'Cartas RPG 9';
        const codificacao = doc.createElement('meta');
        codificacao.setAttribute('charset', 'utf-8');
        doc.head.prepend(codificacao);
        const carregar = Promise.all(['rpg9-cartas.css', 'rpg9-impressao.css?v=3'].map(arquivo => new Promise((resolve, reject) => {
            const css = doc.createElement('link');
            css.rel = 'stylesheet';
            css.href = new URL(arquivo, import.meta.url).href;
            css.onload = resolve;
            css.onerror = () => reject(new Error('Não foi possível carregar o molde de impressão.'));
            doc.head.append(css);
        })));
        const folhas=[], extras=[];
        for (const [i,c] of cartas.entries()) {
            if (i%9===0) { const folha=doc.createElement('main'); doc.body.append(folha); folhas.push(folha); }
            const artigo=montar(c);
            folhas.at(-1).append(artigo);
            if (i===0) doc.title=cartas.length===1 ? c.nome+' · RPG 9' : 'Cartas RPG 9';
        }
        for (const folha of folhas) {
            folha.dataset.legenda = legendaImpressa();
            folha.style.gridTemplateRows = 'repeat('+Math.ceil(folha.children.length/3)+',89mm) auto';
        }
        await carregar;
        await Promise.all([...doc.images].map(img=>img.decode().catch(()=>{})));
        for (const artigo of doc.querySelectorAll('article')) {
            const regras = artigo.querySelector('.rpg9-carta-visual-regras');
            if (regras.scrollHeight <= regras.clientHeight + 1) continue;
            const anexo = doc.createElement('section');
            const codigo = artigo.querySelector('.rpg9-carta-visual-rodape small').textContent;
            anexo.append(no('h2', artigo.querySelector('h3').textContent + (codigo ? ' · ' + codigo : '')));
            for (const seletor of ['.rpg9-carta-visual-custos', '.rpg9-carta-visual-tarja',
                '.rpg9-carta-visual-detalhes', '.rpg9-carta-visual-regras']) {
                const parte = artigo.querySelector(seletor);
                if (parte) anexo.append(...[...parte.children].map(linha => linha.cloneNode(true)));
            }
            extras.push(anexo);
            regras.after(no('strong', 'Regras completas no anexo.', 'rpg9-carta-nota-anexo'));
            while (regras.lastElementChild && regras.scrollHeight > regras.clientHeight + 1) {
                regras.lastElementChild.remove();
            }
        }
        if (extras.length) {
            const anexo = doc.createElement('aside');
            anexo.append(no('h1', 'Anexo de regras das cartas'), ...extras, no('p', legendaImpressa()));
            doc.body.append(anexo);
        }
        const janela=frame.contentWindow;
        janela.addEventListener('afterprint',()=>setTimeout(()=>frame.remove(),1000),{once:true});
        janela.focus(); janela.print();
    } catch(e) { frame.remove(); throw e; }
}


// Consulta integral em folha, sem fixar dimensões das cartas estruturais (Etapa 49).
export async function imprimirConsulta(titulo,conteudo) {
    const frame=document.createElement('iframe');
    frame.title=titulo;frame.style.cssText='position:fixed;left:-200vw;top:0;width:210mm;height:297mm;border:0';
    document.body.append(frame);
    try {
        const doc=frame.contentDocument;doc.title=titulo;doc.documentElement.lang='pt-BR';
        const estilo=doc.createElement('style');
        estilo.textContent='@page{size:A4;margin:14mm}body{font:11pt/1.4 Arial,sans-serif;color:#222}h1,h2,h3{break-after:avoid}p{white-space:pre-wrap;overflow-wrap:anywhere}table{border-collapse:collapse;width:100%}td,th{padding:4px;border:1px solid #888;text-align:left}article{padding:10px;border:1px solid #aaa;margin:8px 0;break-inside:auto}article img{max-width:50mm;max-height:45mm}article small{display:block}.rpg9-carta-visual-regras>*{display:block;white-space:normal}';
        doc.head.append(estilo);doc.body.append(conteudo.cloneNode(true));
        await Promise.all([...doc.images].map(i=>i.decode().catch(()=>{})));
        const janela=frame.contentWindow;
        janela.addEventListener('afterprint',()=>setTimeout(()=>frame.remove(),1000),{once:true});
        janela.focus();janela.print();
    }catch(e){frame.remove();throw e;}
}
