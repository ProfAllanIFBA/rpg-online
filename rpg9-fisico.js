import { no, botao, grupo, campo, entrada, seletor, marcar, atributos, reservas } from './rpg9-ui.js?v=8';
import { legendaImpressa } from './rpg9-simbolos.js?v=6';
import { limitesFaixas } from './rpg9-simulador-motor.js?v=1';
import { paginasComuns, dimensoesEstruturais, conferirEstado } from './rpg9-fisico-motor.js?v=1';
import { montarFichaImpressa } from './rpg9-bestiario.js?v=3';
import { abrirDadoFisico } from './rpg9-dado-fisico.js?v=1';
import { baixarCampanha } from './backup.js?v=2';

const linhas=(...itens)=>grupo('rpg9-acoes',...itens);
const pilha=(...itens)=>grupo('rpg9-pilha',...itens);
const rotulos={carta:'Carta comum',estrutura:'Estrutural',ficha:'Ficha / modelo',basica:'Ação básica (referência)'};
const classe=(n,c)=>no(n,null,c);
const baixar=(nome,texto,tipo)=>{
    const a=no('a');a.download=nome;a.href=URL.createObjectURL(new Blob([texto],{type:tipo}));
    a.click();setTimeout(()=>URL.revokeObjectURL(a.href),30000);
};
const contexto=m=>JSON.stringify([m.sala,m.cenaId??null,m.estado.sessao_ativa_id??null]);
const validar=m=>{if(!m.estado.mestre||m.estado.modo!=='rpg9')throw Error('Somente o mestre RPG 9 pode preparar este material.');};

function referencia(faces) {
    const l=limitesFaixas(faces);
    const p=classe('div','folha-consulta');
    p.append(no('h1','RPG 9 · Referência da mesa física'),no('p','Dado fundamental: d'+faces+' · Preserve o dado iniciado em cada ação ou teste.'),
        no('h2','Testes e dano'),no('p','1d + atributo + ajustes contra a ND ou disputa. 1d é o resultado natural. 1d* usa o valor da faixa da carta.'),
        no('p',['I','II','III'].map((v,i)=>v+': '+(l[i]+1)+'–'+l[i+1]).join('  |  ')),
        no('p','Repetição progressiva por categoria: 1, 2, 4, 8… PA (quando aplicável). Defesa de custo base zero progressivo: 0, 1, 2, 4… . Ações livres, limites, cargas e recargas seguem a carta.'),
        no('p','Cartas estruturais permanecem expostas fora do baralho. Mão, Monte e Descarte são zonas das cartas comuns. O mestre arbitra ações sem carta.'),
        no('p',legendaImpressa()),no('h2','Registro manual da sessão'),
        no('p','Sessão: ____________________   Cena: ____________________   Turno: ____________________'));
    const t=no('table'); const topo=t.insertRow();for(const h of ['Personagem / ação','d natural','Ajustes / total','ND / oposição','PA / reservas / efeito'])topo.append(no('th',h));
    for(let i=0;i<9;i++){const r=t.insertRow();for(let j=0;j<5;j++)r.insertCell().textContent=' ';}
    p.append(t,no('h2','Calibração'),no('p','Imprima em A4, tamanho real (100%), sem cabeçalho/rodapé do navegador. A linha abaixo deve medir 50 mm. Para versos: duplex pela borda longa; confira uma folha antes do lote.'),
        no('div','50 mm','calibracao'));
    return p;
}

function catalogoEstado(e) {
    return [
        ...(e.cartas??[]).filter(c=>!c.estrutural).map(c=>({id:c.id,tipo:c.basica?'basica':'carta',nome:c.nome,obj:c})),
        ...(e.estruturas??[]).filter(c=>['raca','arquetipo'].includes(c.estrutural)).map(c=>({id:c.id,tipo:'estrutura',nome:c.nome,obj:c})),
        ...(e.fichas??[]).map(f=>({id:f.id,tipo:'ficha',nome:f.nome,obj:f}))
    ];
}

export function catalogoConjunto(p) {
    const partes=p.partes??[];
    const cartas=partes.filter(x=>['cartas','basicas'].includes(x.tipo)).map(x=>({...x.dados,...(x.tipo==='basicas'?{basica:true}:{})}));
    const estruturas=cartas.filter(c=>['raca','arquetipo'].includes(c.estrutural)).map(c=>({...c,
        habilidades:cartas.filter(h=>h.origem_estrutural===c.id)}));
    const fichas=partes.filter(x=>x.tipo==='fichas').map(x=>({...x.dados,
        pa:x.dados.pa_turno,atuais:x.dados.atributos,mao:[],monte:partes.filter(v=>v.tipo==='vinculos'&&v.dados.ficha_id===x.dados.id).map(v=>v.dados.carta_id)}));
    return {cartas,estruturas,fichas};
}

function estrutura(mesa,c,e,w,h) {
    const p=classe('div','folha-estrutural');
    p.style.setProperty('--largura',w+'mm');p.style.setProperty('--altura',h+'mm');
    p.append(no('h1',c.nome),no('strong',(c.estrutural==='raca'?'Raça':'Arquétipo')+' · Estrutural permanente · Fora do baralho'),
        mesa.sistema.visualDaCarta({...c,habilidades:undefined},e));
    for(const habilidade of c.habilidades??[])p.append(mesa.sistema.visualDaCarta(habilidade,e,{formato:'habilidade'}));
    return p;
}

function fichaDeEdicao(mesa,f,e){
    const p=classe('div','folha-consulta');
    p.append(no('h1',f.nome),no('p','Modelo · Nível '+f.nivel+' · PA '+f.pa_turno));
    const tabela=no('table');for(const [k,n] of atributos){const r=tabela.insertRow();r.insertCell().textContent=k+' · '+n;r.insertCell().textContent=f.atributos?.[k]??'—';}
    for(const [k,n] of reservas){const r=tabela.insertRow();r.insertCell().textContent=k+' · '+n;r.insertCell().textContent=f.forcas?.[k]?.maximo??'—';}
    p.append(tabela,no('p',f.notas??''),no('p',f.itens_livres??''));
    for(const m of e.estruturas.filter(c=>[f.raca_id,f.arquetipo_id].includes(c.id)))p.append(estrutura(mesa,m,e,180,90));
    for(const c of e.cartas.filter(c=>f.monte.includes(c.id)&&!c.estrutural))p.append(mesa.sistema.visualDaCarta(c,e));
    return p;
}

async function cssImpressao(){
    const arquivos=['rpg9-cartas.css','rpg9-fisico.css?v=1'];
    return (await Promise.all(arquivos.map(async a=>{const r=await fetch(new URL(a,import.meta.url));if(!r.ok)throw Error('Molde de impressão indisponível.');return r.text();}))).join('\n');
}

export async function montarKit(mesa,frame,{itens,versos,largura,altura,folha,edicao=null,faces}) {
    validar(mesa);
    const inicio=contexto(mesa), e=edicao??mesa.estado;
    const d=frame.contentDocument;
    d.documentElement.lang='pt-BR';d.title='RPG 9 · Kit físico';
    d.head.replaceChildren();d.body.replaceChildren();
    const meta=d.createElement('meta');meta.charset='utf-8';d.head.append(meta);
    const estilo=d.createElement('style');estilo.textContent=await cssImpressao();d.head.append(estilo);
    const nova=(cl='')=>{const p=classe('section','pagina '+cl);d.body.append(p);return p;};
    // Resolve apenas as cartas selecionadas, em lotes pequenos. As definições da edição
    // exportada já foram autorizadas e congeladas pelo servidor da Etapa 47.
    const comuns=itens.filter(i=>i.tipo==='carta');
    const referencias=itens.filter(i=>i.tipo==='basica');
    const buscar=[...comuns,...referencias];
    const cartas=new Map();
    for(let i=0;i<buscar.length;i+=6) {
        const lote=buscar.slice(i,i+6);
        const completas=edicao?lote.map(x=>x.obj):await Promise.all(lote.map(x=>mesa.rpc('rpg9_carta',{p_carta:x.id})));
        completas.forEach((c,j)=>cartas.set(lote[j].id,c));
    }
    const anexos=[];
    for(const pag of paginasComuns(comuns,versos)) {
        const p=nova('grade-cartas');
        for(const item of pag.itens) {
            if(!item){p.append(no('div'));continue;}
            if(pag.tipo==='verso'){const v=classe('div','verso');v.append(no('strong','RPG 9'),no('span','Carta de jogo'));p.append(v);continue;}
            p.append(mesa.sistema.visualDaCarta(cartas.get(item.id),e));
        }
    }
    for(const i of itens.filter(i=>i.tipo!=='carta'))for(let j=0;j<i.quantidade;j++){
        const p=nova('folha-consulta');
        if(i.tipo==='estrutura')p.append(estrutura(mesa,i.obj,e,largura,altura));
        else if(i.tipo==='basica')p.append(no('h1','Ação básica · Referência'),mesa.sistema.visualDaCarta(cartas.get(i.id),e));
        else p.append(edicao?fichaDeEdicao(mesa,i.obj,e):await montarFichaImpressa(mesa,i.obj,{regrasInventario:true}));
    }
    if(folha)nova().append(referencia(faces));
    if(contexto(mesa)!==inicio||!mesa.estado.mestre)throw Error('O contexto mudou. Reabra o kit.');
    await Promise.all([...d.images].map(async img=>{
        if(!img.src.startsWith('data:')){
            try {
                const r=await fetch(img.src);if(!r.ok)throw Error('Imagem indisponível.');
                const blob=await r.blob();if(!blob.type.startsWith('image/'))throw Error('Imagem inválida.');
                img.src=await new Promise((resolve,reject)=>{const l=new FileReader();l.onload=()=>resolve(l.result);l.onerror=reject;l.readAsDataURL(blob);});
            }catch{img.replaceWith(no('small','Imagem indisponível no arquivo offline.'));return;}
        }
        await img.decode().catch(()=>{img.replaceWith(no('small','Imagem indisponível.'));});
    }));
    // Preserva todas as regras: em cartas comuns extensas, reduz a imagem antes de
    // criar a referência integral identificada pelo mesmo código (Etapa 14).
    for(const a of d.querySelectorAll('.grade-cartas article')){
        const regras=a.querySelector('.rpg9-carta-visual-regras');
        if(!regras||regras.scrollHeight<=regras.clientHeight+1)continue;
        const img=a.querySelector('.rpg9-carta-visual-imagem');if(img)img.style.height='12mm';
        if(regras.scrollHeight<=regras.clientHeight+1)continue;
        const copia=a.cloneNode(true), anexo=classe('div','folha-consulta');
        anexo.append(no('h2','Regras integrais · '+(a.querySelector('h3')?.textContent??'Carta')),copia);
        anexos.push(anexo);
        if(img)img.style.display='none';
        regras.append(no('strong','Regras integrais no anexo pelo nome e código.'));
        while(regras.children.length>1&&regras.scrollHeight>regras.clientHeight+1)regras.firstElementChild.remove();
    }
    if(anexos.length)nova('folha-consulta').append(no('h1','Anexo de regras das cartas'),...anexos,no('p',legendaImpressa()));
    return {paginas:d.querySelectorAll('section.pagina').length, anexos:anexos.length};
}

export async function abrirKitFisico(mesa,pacote=null) {
    validar(mesa);const inicio=contexto(mesa), e=pacote?catalogoConjunto(pacote):mesa.estado;
    const catalogo=catalogoEstado(e), selecionados=new Map();
    const busca=entrada('search','',{placeholder:'Nome ou tipo'});
    const filtro=seletor([['','Todos'],...Object.entries(rotulos)],'');
    const lista=pilha(), selecionadosPainel=pilha(), total=no('p');
    const correspondentes=()=>catalogo.filter(i=>(!filtro.value||i.tipo===filtro.value)&&(i.nome+' '+rotulos[i.tipo]).toLocaleLowerCase().includes(busca.value.trim().toLocaleLowerCase()));
    const largura=entrada('number',148,{min:70,max:196,step:1,required:true});
    const altura=entrada('number',105,{min:90,max:267,step:1,required:true});
    const versos=marcar('Versos idênticos para cartas comuns (duplex)', '', true);
    const folha=marcar('Incluir referência do dX, registro manual e régua de calibração','',true);
    const selecao=()=>[...selecionados.values()];
    function render(){
        total.textContent=selecionados.size+' tipos selecionados · '+selecao().reduce((s,i)=>s+i.quantidade,0)+' exemplares';
        lista.replaceChildren();
        const filtrados=correspondentes();
        for(const i of filtrados){
            const ck=marcar(rotulos[i.tipo]+' · '+i.nome,i.id,selecionados.has(i.id));
            ck.querySelector('input').onchange=ev=>{if(ev.target.checked)selecionados.set(i.id,{...i,quantidade:1});else selecionados.delete(i.id);render();};
            lista.append(ck);
        }
        if(!filtrados.length)lista.append(no('p','Nenhum item correspondente.'));
        selecionadosPainel.replaceChildren();
        const arr=selecao();
        arr.forEach((i,idx)=>{
            const q=entrada('number',i.quantidade,{min:1,max:i.tipo==='carta'?99:10,step:1,required:true});
            q.addEventListener('input',()=>{i.quantidade=q.valueAsNumber;total.textContent=selecionados.size+' tipos selecionados';});
            const mover=delta=>{const a=selecao();[a[idx],a[idx+delta]]=[a[idx+delta],a[idx]];selecionados.clear();a.forEach(v=>selecionados.set(v.id,v));render();};
            const cima=botao('↑',()=>mover(-1)),baixo=botao('↓',()=>mover(1));cima.disabled=idx===0;baixo.disabled=idx===arr.length-1;
            cima.setAttribute('aria-label','Subir '+i.nome);baixo.setAttribute('aria-label','Descer '+i.nome);
            selecionadosPainel.append(grupo('rpg9-bloco',no('strong',i.nome),campo('Exemplares',q),linhas(cima,baixo,botao('Retirar',()=>{selecionados.delete(i.id);render();}))));
        });
    }
    const preparar=async()=>{
        if(contexto(mesa)!==inicio||!mesa.estado.mestre)throw Error('A campanha ou cena mudou. Reabra o kit.');
        const dimensoes=dimensoesEstruturais(largura.valueAsNumber,altura.valueAsNumber);
        const itens=selecao();
        if(!itens.length&&!folha.querySelector('input').checked)throw Error('Selecione material para imprimir.');
        if(itens.some(i=>!Number.isInteger(i.quantidade)||i.quantidade<1||i.quantidade>(i.tipo==='carta'?99:10)))throw Error('Confira as quantidades.');
        if(itens.filter(i=>i.tipo!=='carta').reduce((s,i)=>s+i.quantidade,0)>60)throw Error('Divida fichas e estruturas em lotes de até 60.');
        const frame=no('iframe');frame.title='Prévia do material A4';frame.style.cssText='width:100%;height:65vh;border:1px solid #888;background:white';
        const aviso=no('p','Preparando material…');const botoes=linhas();
        const painel=pilha(aviso,botoes,frame);
        mesa.abrirDialogo('Prévia · Kit físico',painel);
        let resultado;try{resultado=await montarKit(mesa,frame,{itens,versos:versos.querySelector('input').checked,folha:folha.querySelector('input').checked,...dimensoes,edicao:pacote?e:null,faces:mesa.estado.faces_dado??20});}catch(err){aviso.textContent=err.message||'Falha na montagem do kit.';botoes.append(botao('Reorganizar',()=>mesa.abrirDialogo('Preparar kit físico',editor)));return;}
        aviso.textContent=resultado.paginas+' folha(s) lógicas A4 · '+resultado.anexos+' anexo(s) de regras. Estruturas e fichas longas podem ocupar folhas adicionais. Veja a prévia de impressão antes de confirmar.';
        botoes.append(botao('Imprimir / salvar PDF',()=>{validar(mesa);if(contexto(mesa)!==inicio)throw Error('O contexto mudou.');frame.contentWindow.focus();frame.contentWindow.print();},'rpg9-primario'),
            botao('Baixar HTML para uso offline',()=>{validar(mesa);if(contexto(mesa)!==inicio)return;baixar('RPG9-kit-fisico.html','<!doctype html>'+frame.contentDocument.documentElement.outerHTML,'text/html;charset=utf-8');}),
            botao('Reorganizar',()=>mesa.abrirDialogo('Preparar kit físico',editor)));
    };
    const editor=pilha(no('p',pacote?'Edição congelada: '+pacote.meta.nome+' · v'+pacote.edicao+'. Não altera o acervo instalado.':'Material privado do mestre. Selecione somente as cartas e fichas que devem circular; confira segredos antes de distribuir.'),
        campo('Buscar',busca),campo('Tipo de material',filtro),linhas(botao('Marcar filtrados',()=>{for(const i of correspondentes())if(!selecionados.has(i.id))selecionados.set(i.id,{...i,quantidade:1});render();}),botao('Limpar seleção',()=>{selecionados.clear();render();})),lista,total,no('h3','Ordem e cópias (por tipo)'),selecionadosPainel,
        grupo('rpg9-grade',campo('Largura estrutural (mm)',largura),campo('Altura mínima estrutural (mm)',altura)),
        no('small','Medidas experimentais, não aprovadas como padrão. Cartas comuns permanecem 64 × 89 mm. Estruturas e fichas não recebem versos de baralho.'),
        versos,folha,botao('Visualizar kit',b=>mesa.executar(b,preparar),'rpg9-primario'));
    busca.oninput=render;filtro.onchange=render;render();mesa.abrirDialogo('Preparar kit físico',editor);
}

async function importarEstado(mesa) {
    const arquivo=entrada('file','',{accept:'.json,application/json',required:true});
    const painel=pilha(no('p','Leitura local de arquivo privado. A verificação SHA-256 detecta alteração acidental; não autentica o autor. Não sobrescreve nenhuma campanha.'),campo('Arquivo de estado',arquivo));
    painel.append(botao('Conferir e consultar',b=>mesa.executar(b,async()=>{
        validar(mesa);
        const f=arquivo.files[0];if(!f||f.size>100*1024*1024)throw Error('Escolha arquivo de até 100 MB.');
        const e=await conferirEstado(JSON.parse(await f.text()));
        const busca=entrada('search','',{placeholder:'Nome de ficha, carta ou cena'}),lista=pilha();
        const tipos=[['fichas','Fichas'],['cartas','Cartas'],['estado_cenas','Cenas']];
        function render(){
            lista.replaceChildren();const termo=busca.value.trim().toLocaleLowerCase();
            for(const [k,n] of tipos){
                const dados=Array.isArray(e[k])?e[k]:[];
                lista.append(no('h3',n+' · '+dados.length));
                for(const i of dados.filter(i=>String(i.nome??'').toLocaleLowerCase().includes(termo)).slice(0,100)){
                    const item=no('details');item.append(no('summary',String(i.nome??'Sem nome')));
                    const pre=no('pre',JSON.stringify(i,(k,v)=>['imagem','miniatura','arquivo'].includes(k)?(v?'(mídia incluída)':null):v,2));
                    pre.style.cssText='white-space:pre-wrap;overflow-wrap:anywhere';item.append(pre);lista.append(item);
                }
            }
        }
        busca.oninput=render;render();
        mesa.abrirDialogo('Estado importado · somente consulta',pilha(
            no('strong','Integridade SHA-256 conferida.'),no('p',e.sala.nome+' · '+(e.exportado_em??'')+' · '+e.chat.length+' registros de chat.'),
            no('p','Arquivo local, sem conexão ao estado autoritativo. Até 100 resultados por tipo; não há restauração ou alteração na campanha.'),campo('Filtrar',busca),lista));
    }),'rpg9-primario'));
    mesa.abrirDialogo('Importar estado para consulta',painel);
}

export function abrirMesaFisica(mesa) {
    validar(mesa);const acao=(nome,fn)=>botao(nome,b=>mesa.executar(b,fn));
    mesa.abrirDialogo('Mesa física e digital',pilha(
        no('p','Escolha como conduzir a sessão. A modalidade não modifica as regras nem o dado da mesa.'),
        no('h3','Digital'),no('p','Continue usando Cena, fichas, cartas, dados e automação como antes.'),
        no('h3','Presencial'),no('p','Prepare e imprima cartas comuns, cartas estruturais, fichas e referência de mesa. Use o HTML offline ou PDF, dados físicos e anotações.'),
        no('h3','Híbrida · somente mestre conectado'),no('p','Use os próprios controles de Cena, Intervenção rápida e Direção. Registre o natural de dado físico avulso ou nos testes pendentes do chat; as demais ações podem ser digitais ou arbitradas manualmente.'),
        linhas(acao('Preparar kit físico',()=>abrirKitFisico(mesa)),botao('Registrar dado físico',()=>abrirDadoFisico(mesa))),
        linhas(acao('Conjuntos e expansões',()=>mesa.sistema.abrirConjuntos(mesa)),acao('Aventuras',()=>import('./rpg9-biblioteca.js?v=1').then(m=>m.abrirBiblioteca(mesa)))),
        no('h3','Estado e portabilidade'),no('p','O arquivo de estado inclui dados privados do backup existente. Guarde-o com segurança. A conferência local não restaura a campanha. Para transferir conteúdo, use a importação validada de Aventuras e Conjuntos.'),
        linhas(acao('Baixar estado verificado',()=>baixarCampanha(mesa.banco,mesa.sala,t=>mesa.informar(t),{selado:true})),acao('Importar estado para consulta',()=>importarEstado(mesa)))
    ));
}
