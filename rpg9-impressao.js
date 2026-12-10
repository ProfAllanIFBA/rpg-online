import { legendaImpressa } from './rpg9-simbolos.js?v=5';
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
        await imprimirCartas(cartas,montar);
    });
}

export async function imprimirCartas(cartas,montar) {
    const frame = document.createElement('iframe');
    frame.title='Impressão das cartas RPG 9';
    frame.style.cssText='position:fixed;left:-200vw;top:0;width:210mm;height:297mm;border:0';
    document.body.append(frame);
    try {
        const doc=frame.contentDocument;
        doc.documentElement.lang='pt-BR'; doc.title='Cartas RPG 9';
        const css=doc.createElement('link');
        css.rel='stylesheet'; css.href=new URL('./rpg9-impressao.css?v=2',import.meta.url).href;
        const carregar = new Promise((resolve,reject) => {
            css.onload=resolve; css.onerror=()=>reject(new Error('Não foi possível carregar o molde de impressão.'));
        });
        doc.head.append(css);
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
            const regras=artigo.querySelector('.rpg9-carta-visual-regras');
            const subtitulo=artigo.querySelector('h3').textContent;
            for (const tamanho of [8,7.5,7,6.5]) {
                regras.style.fontSize=tamanho+'pt'; if (regras.scrollHeight<=regras.clientHeight+1) break;
            }
            if (regras.scrollHeight>regras.clientHeight+1) {
                const anexo=doc.createElement('section');
                anexo.append(no('h2',subtitulo),no('p',artigo.querySelector('.rpg9-carta-visual-rodape small').textContent),
                    ...[...regras.children].map(p=>p.cloneNode(true)));
                extras.push(anexo);
                const nota=no('strong','Regras completas no anexo.');
                regras.append(nota);
                while(regras.children.length>1 && regras.scrollHeight>regras.clientHeight+1) nota.previousElementSibling.remove();
            }
        }
        if(extras.length) { const anexo=doc.createElement('aside'); anexo.append(...extras); doc.body.append(anexo); }
        const janela=frame.contentWindow;
        janela.addEventListener('afterprint',()=>setTimeout(()=>frame.remove(),1000),{once:true});
        janela.focus(); janela.print();
    } catch(e) { frame.remove(); throw e; }
}
