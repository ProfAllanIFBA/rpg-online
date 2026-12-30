import {botao,campo,entrada,grupo,marcar,no,seletor} from './rpg9-ui.js?v=8';
import {formatosImagem} from './rpg9-midia.js?v=4';

const url=d=>'data:image/webp;base64,'+d;
const pct=n=>n/100+'%';
const medida=(n,min=0)=>entrada('number',n/100,{min,max:100,step:0.01,required:true});
const valor=input=>Math.round(input.valueAsNumber*100);

export function posicionarZona(el,z) {
    Object.assign(el.style,{left:pct(z.x),top:pct(z.y),width:pct(z.largura),height:pct(z.altura),
        zIndex:z.ordem,borderRadius:z.forma==='elipse'?'50%':'0'});
    el.classList.toggle('u05-realce',z.destaque);
}

const ler=(m,ids,editar=false)=>m.rpc('rpg9_visuais',{p_cena:m.cenaId??null,p_ids:ids,p_editar:editar});

// A revisão identifica a variante autorizada. Descartar respostas de contextos antigos.
export function imagensDaCena(m) {
    const cache=new Map();
    async function carregar(lote) {
        const dados=await ler(m,lote.map(i=>i.id)).catch(()=>null);
        for (const i of lote) {
            if (cache.get(i.id)!==i) continue;
            const arq=dados?.[i.id];
            if (arq?.imagem && arq.revisao===i.revisao) i.img.src=url(arq.imagem);
            else {i.img.hidden=true;cache.delete(i.id);}
        }
    }
    return (objetos,botoes)=>{
        const presentes=new Set(),fila=[];
        for (const o of objetos) {
            if (o.visual?.modo!=='imagem') continue;
            presentes.add(o.id);
            const img=botoes.get(o.id).querySelector('img');
            const anterior=cache.get(o.id);
            if (anterior?.img===img && anterior.revisao===o.revisao && anterior.cena===m.cenaId) continue;
            img.hidden=true;
            img.removeAttribute('src');
            const item={img,id:o.id,revisao:o.revisao,cena:m.cenaId};
            cache.set(o.id,item);
            fila.push(item);
        }
        for (const id of cache.keys()) if (!presentes.has(id)) cache.delete(id);
        while (fila.length) carregar(fila.splice(0,100));
    };
}

async function compactar(file) {
    if (!formatosImagem.split(',').includes(file.type) || !file.size || file.size>20*1024*1024) throw Error();
    const img=await createImageBitmap(file);
    try {
        if (img.width*img.height>50000000) throw Error();
        const tela=no('canvas');
        for (const lado of [768,512,384,256]) {
            const fator=Math.min(1,lado/Math.max(img.width,img.height));
            tela.width=Math.max(1,Math.round(img.width*fator));
            tela.height=Math.max(1,Math.round(img.height*fator));
            tela.getContext('2d').drawImage(img,0,0,tela.width,tela.height);
            const dados=tela.toDataURL('image/webp',.85);
            if (dados.startsWith('data:image/webp;') && dados.split(',')[1].length<=131072) return dados.split(',')[1];
        }
        throw Error();
    } finally {img.close();}
}

// A prévia no formulário usa o mesmo fundo e o mesmo referencial do mapa.
// Saídas e inspeções guardam uma zona opcional independente da posição do pino.
export function editorVisual(cena,item,nome,ambiente=null) {
    const vista=Boolean(ambiente),v=(vista?item.zona:item.visual)??{};
    const modo=seletor([['marcador',vista?'Convencional':'Marcador'],['regiao','Região na ilustração'],
        ...(!vista?[['imagem','Imagem própria']]:[])],v.modo??(item.zona?'regiao':'marcador'));
    const atividade=seletor([['','Sem atalho'],['oficina','Oficina'],['acampamento','Acampamento'],
        ['viagens','Mapa-múndi'],['diario','Diário'],['mundo','Acontecimentos'],['comercio','Comércio'],
        ['recompensas','Recompensas após resolução']],v.atividade??'');
    const rotulo=seletor([['sempre','Permanente'],['consulta','Só na consulta'],['nenhum','Sem rótulo']],v.rotulo);
    const interno=entrada('text',v.interno,{maxLength:80});
    const descricao=entrada('textarea',v.descricao,{rows:2,maxLength:600});
    const x=medida(v.x??(vista?(item.x??50)*100:item.x??5000));
    const y=medida(v.y??(vista?(item.y??50)*100:item.y??5000));
    const w=medida(v.largura??1400,.01),h=medida(v.altura??1800,.01);
    const ordem=entrada('number',v.ordem??1,{min:0,max:9,required:true});
    const forma=seletor([['retangulo','Retângulo'],['elipse','Elipse']],v.forma);
    const destaque=marcar('Realçar ao apontar','sim',Boolean(v.destaque));
    const ajustar=marcar('Manter proporção','sim',v.ajustar!==false);
    const depois=marcar('Ver estado resolvido','sim',false);
    const limites=marcar('Mostrar limites na prévia','sim',true);
    const alvo=no('span',null,'u05-alca'),foto=no('img'),etiqueta=no('span',null,'u05-etiqueta');
    foto.alt='';foto.draggable=false;
    const marca=grupo('u05-amostra',foto,etiqueta,alvo);
    const base=grupo('u05-base');
    const fundo=vista?cena.ambientacao.elementos.get('vista-'+ambiente.id)?.elemento.querySelector('img'):cena.imagem;
    base.style.aspectRatio=vista?480/216:cena.proporcao;
    if (fundo?.naturalWidth && !fundo.hidden) {
        base.style.aspectRatio=fundo.naturalWidth/fundo.naturalHeight;
        base.append(fundo.cloneNode());
    } else if (vista && ambiente.fundo!=='nenhum') base.append(ambiente.desenhar());
    base.append(marca);
    const arquivos={},tarefas=new Map(),mensagem=no('small');
    mensagem.setAttribute('role','status');
    function processar(k,tarefa) {
        tarefas.set(k,tarefa);
        mensagem.textContent='Preparando imagem…';
        tarefa.then(d=>{
            if (tarefas.get(k)!==tarefa) return;
            arquivos[k]=d;
            tarefas.delete(k);
            mensagem.textContent=tarefas.size?'Preparando imagem…':'';
            desenhar();
        }).catch(()=>{
            if (tarefas.get(k)===tarefa) mensagem.textContent='Falha ao ler imagem. Substitua o arquivo ou cancele.';
        });
    }
    if (!vista && v.modo==='imagem') {
        const pedido=ler(cena.mesa,[item.id],true).then(d=>{
            if (!d[item.id]?.imagem || d[item.id].revisao!==item.revisao) throw Error();
            return d[item.id];
        });
        for (const k of ['imagem','final']) processar(k,pedido.then(d=>d[k]));
    }
    function arquivo(k,titulo) {
        const input=entrada('file','',{accept:formatosImagem});
        input.onchange=()=>{if (input.files[0]) processar(k,compactar(input.files[0]));};
        return grupo('rpg9-pilha',campo(titulo,input),botao('Retirar '+titulo.toLowerCase(),()=>{
            input.value='';tarefas.delete(k);delete arquivos[k];mensagem.textContent='';desenhar();
        }));
    }
    const imagens=grupo('rpg9-pilha',grupo('rpg9-grade',arquivo('imagem','Imagem inicial'),arquivo('final','Imagem após resolução')),
        no('small','PNG, WebP ou JPG até 20 MB. A imagem final é opcional.'),ajustar,depois,mensagem);
    const dimensoes=grupo('rpg9-grade',campo('Largura (%)',w),campo('Altura (%)',h),campo('Recorte',forma),campo('Camada (0–9)',ordem),destaque);
    const previa=grupo('rpg9-pilha',base,limites,no('small','Toque para posicionar. Arraste o centro para mover ou o canto para dimensionar. O desenho do fundo compartilhado continua visível mesmo sob um segredo.'),
        grupo('rpg9-grade',campo('Horizontal (%)',x),campo('Vertical (%)',y)),dimensoes,imagens);
    const painel=grupo('rpg9-pilha u05-editor',campo('Apresentação',modo),previa,
        ...(!vista?[grupo('rpg9-grade',campo('Nome no mapa',rotulo),campo('Nota só do mestre',interno)),campo('Descrição pública',descricao),campo('Atividade na Cena',atividade,'Atalho público na consulta autorizada. Não executa a solução.')]:[]));
    const zona=()=>({x:valor(x),y:valor(y),largura:valor(w),altura:valor(h),ordem:ordem.valueAsNumber,
        forma:forma.value,destaque:destaque.firstChild.checked});
    function desenhar() {
        const convencional=modo.value==='marcador';
        previa.hidden=vista && convencional;
        dimensoes.hidden=alvo.hidden=convencional;
        imagens.hidden=modo.value!=='imagem';
        for (const input of [w,h,ordem]) input.disabled=convencional;
        posicionarZona(marca,zona());
        if (convencional) marca.style.width=marca.style.height='32px';
        marca.classList.toggle('u05-limites',limites.firstChild.checked);
        marca.classList.toggle('u05-marcador',convencional);
        etiqueta.textContent=!vista && rotulo.value==='sempre'?nome.value:'';
        const dados=depois.firstChild.checked && arquivos.final || arquivos.imagem;
        foto.hidden=imagens.hidden || !dados;
        if (!foto.hidden && foto.src!==url(dados)) foto.src=url(dados);
        foto.style.objectFit=ajustar.firstChild.checked?'contain':'fill';
    }
    let gesto;
    const local=e=>{
        const r=base.getBoundingClientRect();
        return [100*(e.clientX-r.left)/r.width,100*(e.clientY-r.top)/r.height];
    };
    function mover(e) {
        if (gesto?.id!==e.pointerId) return;
        const [a,b]=local(e),limitar=(n,min=0)=>Math.max(min,Math.min(100,n)).toFixed(2);
        if (gesto.tamanho) {
            w.value=limitar(gesto.w+2*(a-gesto.a),.01);
            h.value=limitar(gesto.h+2*(b-gesto.b),.01);
        } else {
            x.value=limitar(a-gesto.dx);y.value=limitar(b-gesto.dy);
        }
        desenhar();
    }
    base.onpointerdown=e=>{
        if (!e.isPrimary || e.button!==0) return;
        const [a,b]=local(e);
        gesto={id:e.pointerId,tamanho:e.target===alvo,a,b,w:+w.value,h:+h.value,
            dx:marca.contains(e.target)?a-x.value:0,dy:marca.contains(e.target)?b-y.value:0};
        base.setPointerCapture(e.pointerId);mover(e);
    };
    base.onpointermove=mover;
    base.onlostpointercapture=()=>{gesto=null;};
    modo.onchange=()=>{rotulo.value=modo.value==='marcador'?'sempre':'consulta';desenhar();};
    painel.oninput=nome.oninput=desenhar;
    desenhar();
    return {painel,ler(){
        if (vista) return modo.value==='marcador'?null:zona();
        const {x,y,...dim}=zona();
        if (modo.value==='imagem' && (tarefas.size || !arquivos.imagem)) throw Error('Aguarde ou selecione uma imagem inicial válida.');
        const visual={...dim,modo:modo.value,rotulo:rotulo.value,descricao:descricao.value,interno:interno.value,
            ajustar:ajustar.firstChild.checked};
        if (modo.value==='imagem') {
            visual.imagem=arquivos.imagem;
            if (arquivos.final) visual.final=arquivos.final;
        }
        if (atividade.value) visual.atividade=atividade.value;
        const padrao=!visual.atividade && modo.value==='marcador' && rotulo.value==='sempre' && !visual.descricao && !visual.interno;
        return {x,y,visual:padrao?null:visual};
    }};
}
