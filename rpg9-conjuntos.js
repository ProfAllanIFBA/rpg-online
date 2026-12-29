import { no, botao, grupo, campo, entrada } from './rpg9-ui.js?v=8';

const camposMeta = [
    ['nome','Nome'], ['descricao','Descrição'], ['autoria','Autoria'],
    ['categoria','Categoria (básico, expansão...)'], ['tema','Tema'],
    ['licenca','Licenciamento e uso'], ['direitos_imagens','Direitos das imagens']
];
const tipos = {cartas:'Cartas e habilidades', fichas:'Modelos de ficha', passivos:'Passivos',
    bestiario_config:'Configurações de bestiário', categorias_cartas:'Categorias', basicas:'Ações básicas de referência',
    vinculos:'Inventários', comportamentos_npc:'Comportamentos', espolios:'Espólios', regras_invocacao:'Invocações',
    raridades_itens:'Raridades', identificacao_itens:'Identificação', arvore_nos:'Nós de habilidade'};
const resumo = r => Object.entries(r??{}).map(([k,v])=>v+' '+(tipos[k]??k)).join(' · ');
const rotulo = x => x.especie==='raca'?'Raça':x.especie==='arquetipo'?'Arquétipo':
    x.tipo==='fichas'?({jogador:'Personagem completo',npc:'NPC',criatura:'Criatura'}[x.modelo_tipo]??'Modelo'):'Carta comum';
const ref = m => ({conjunto:m.conjunto,edicao:m.edicao});

function baixar(arquivo) {
    const a=no('a');
    a.download=(arquivo.conteudo.meta.nome.replace(/[^\p{L}\d_-]+/gu,'-')||'conjunto')+'-v'+arquivo.conteudo.edicao+'.rpg9-conjunto.json';
    a.href=URL.createObjectURL(new Blob([JSON.stringify(arquivo)],{type:'application/json'}));
    a.click();setTimeout(()=>URL.revokeObjectURL(a.href),30000);
}
export async function abrirConjuntos(mesa) {
    if (!mesa.estado.mestre || mesa.estado.modo!=='rpg9') return;
    const sala=mesa.sala, rpc=async(op,d={})=>{
        if(mesa.sala!==sala||!mesa.estado.mestre) throw Error('A campanha mudou. Reabra os conjuntos.');
        return mesa.rpc('rpg9_operar',{p_acao:'conjuntos',p_dados:{op,...d}});
    };
    const acao=(nome,fn,primario=false)=>botao(nome,b=>mesa.executar(b,fn),primario?'rpg9-primario':undefined);
    const pilha=(...filhos)=>grupo('rpg9-pilha',...filhos);
    const linha=(...filhos)=>grupo('rpg9-acoes',...filhos);
    const tela=(titulo,...filhos)=>mesa.abrirDialogo(titulo,pilha(...filhos));
    const voltar=()=>acao('Voltar aos conjuntos',()=>listar());
    let modulos=[];
    function itensPrevios(p) {
        return [no('p',resumo(p.resumo)),grupo('rpg9-bloco',...((p.itens??[]).map(x=>no('p',typeof x==='string'?x:(x.nome??x.tipo)))) )];
    }
    async function listar(aviso='') {
        modulos=await rpc('listar');
        const busca=entrada('search','',{placeholder:'Nome, categoria, tema ou autoria'});
        const lista=pilha();
        const render=()=>{
            const termo=busca.value.trim().toLocaleLowerCase();
            lista.replaceChildren();
            for(const m of modulos.filter(m=>Object.values(m.meta).join(' ').toLocaleLowerCase().includes(termo))){
                const ultima=Math.max(...modulos.filter(o=>o.conjunto===m.conjunto).map(o=>o.edicao));
                lista.append(grupo('rpg9-bloco',no('h4',m.meta.nome+' · v'+m.edicao),
                    no('small',[m.meta.categoria,m.meta.tema,m.meta.autoria].filter(Boolean).join(' · ')),
                    no('strong','Nesta campanha: '+m.estado),no('p',m.meta.descricao),no('small',resumo(m.resumo)),
                    linha(acao('Consultar',()=>consultar(m)),acao('Exportar',async()=>baixar(await rpc('exportar',ref(m)))),
                        acao('Duplicar',()=>editar(m,true)),...(m.edicao===ultima?[acao('Nova versão / editar',()=>editar(m,false))]:[])),
                    linha(m.estado==='ativa'?acao('Desabilitar',()=>desativar(m)):acao('Habilitar nesta campanha',()=>previaAtivar(m),true))));
            }
            if(!lista.children.length)lista.append(no('p','Nenhum conjunto encontrado.'));
        };
        busca.addEventListener('input',render);render();
        tela('Conjuntos de cartas e expansões',no('p',aviso||'Coleções privadas, não baralhos sorteáveis. Habilitar disponibiliza o conteúdo para novas escolhas; cartas e fichas em uso permanecem.'),
            linha(acao('Novo conjunto',()=>editar(),true),acao('Importar conjunto',importar)),
            campo('Pesquisar',busca),lista);
    }
    async function consultar(m){
        const arquivo=await rpc('exportar',ref(m));
        const p=arquivo.conteudo;
        const partes=p.partes??[];
        const fichas=partes.filter(x=>['cartas','fichas','basicas'].includes(x.tipo));
        const detalhes=fichas.map(x=>{
            const d=x.dados, extra=partes.filter(o=>o!==x&&(o.dados?.carta_id===d.id||o.dados?.ficha_id===d.id));
            const painel=grupo('rpg9-bloco',no('h4',d.nome),no('small',d.estrutural??d.modelo_tipo??d.tipo),no('p',d.texto??d.notas??''));
            const imagem=d.imagem??extra.find(o=>o.tipo==='bestiario_config')?.dados?.imagem;
            if(imagem?.startsWith('data:image/jpeg;base64,')){const img=no('img');img.src=imagem;img.alt=d.nome;img.style.cssText='max-width:180px;max-height:180px;object-fit:contain';painel.append(img);}
            const regras=no('details');regras.append(no('summary','Propriedades e referências completas'));
            const pre=no('pre',JSON.stringify([x,...extra],(k,v)=>['imagem','miniatura'].includes(k)?(v?'(imagem incluída)':null):v,2));pre.style.cssText='white-space:pre-wrap;overflow-wrap:anywhere';
            regras.append(pre);painel.append(regras);return painel;
        });
        tela(m.meta.nome+' · v'+m.edicao,
            ...camposMeta.map(([k,n])=>grupo('rpg9-bloco',no('strong',n),no('p',p.meta[k]||'—'))),
            no('h4','Conteúdo e dependências incluídas'),no('p',resumo(m.resumo)),acao('Preparar kit físico desta edição',()=>import('./rpg9-fisico.js?v=2').then(f=>f.abrirKitFisico(mesa,p))),...detalhes,voltar());
    }
    async function editar(m,duplicar=false){
        const base=m?await rpc('consultar',ref(m)):null;
        const entradas=new Map(camposMeta.map(([k,n])=>[k,entrada(['descricao','licenca','direitos_imagens'].includes(k)?'textarea':'text',
            (k==='nome'&&duplicar?'Cópia de ':'')+(base?.meta[k]??''),{maxLength:['descricao','licenca','direitos_imagens'].includes(k)?2000:100,
                required:['nome','autoria','licenca','direitos_imagens'].includes(k)})]));
        const id=m&&!duplicar?m.conjunto:crypto.randomUUID();
        const edicao=m&&!duplicar?m.edicao+1:1;
        const catalogo=await rpc('catalogo');
        const selecao=new Set((base?.selecao??[]).filter(id=>catalogo.some(c=>c.id===id)));
        const escolha=entrada('checkbox','');escolha.checked=!m;escolha.disabled=!m;
        const busca=entrada('search','',{placeholder:'Nome ou tipo'});
        const lista=pilha(), bloco=pilha(campo('Filtrar conteúdo da campanha',busca),lista);
        const render=()=>{
            bloco.hidden=!escolha.checked;
            lista.replaceChildren();
            const termo=busca.value.trim().toLocaleLowerCase();
            for(const c of catalogo.filter(c=>(c.nome+' '+rotulo(c)).toLocaleLowerCase().includes(termo))){
                const ck=entrada('checkbox','');ck.checked=selecao.has(c.id);
                ck.addEventListener('change',()=>ck.checked?selecao.add(c.id):selecao.delete(c.id));
                const label=no('label',null,'rpg9-checkbox');label.append(ck,no('span',rotulo(c)+' · '+c.nome));lista.append(label);
            }
        };
        escolha.addEventListener('change',render);busca.addEventListener('input',render);render();
        const dados=()=>{
            const meta=Object.fromEntries([...entradas].map(([k,e])=>[k,e.value.trim()]));
            if(!meta.nome||!meta.autoria||!meta.licenca||!meta.direitos_imagens)throw Error('Informe nome, autoria, licença e direitos das imagens.');
            const p={conjunto:id,edicao,meta};
            if(escolha.checked){
                if(!selecao.size)throw Error('Selecione ao menos um conteúdo.');
                p.selecao=[...selecao];
            }else Object.assign(p,{origem:m.conjunto,origem_edicao:m.edicao});
            return p;
        };
        const mostrarEdicao=()=>tela((duplicar?'Duplicar conjunto':m?'Nova edição':'Novo conjunto')+' · v'+edicao,
            ...camposMeta.map(([k,n])=>campo(n,entradas.get(k))),
            ...(m?[campo('Recapturar conteúdo da campanha atual',escolha,'Desmarcado: conserva o conteúdo exato da edição anterior; permitido alterar só os metadados.')]:[]),
            bloco,no('small','As cartas estruturais incluem as habilidades vinculadas. Modelos incluem as dependências acessíveis; a prévia recusa referências ausentes.'),
            linha(voltar(),acao('Prévia da edição',async()=>{
                const d=dados(),p=await rpc('preparar',d);
                tela('Confirmar edição · v'+edicao,no('p',p.meta.nome),...itensPrevios(p),
                    no('p',p.conflito?'Conflito de versão. Retorne à biblioteca.':'A edição anterior e as fichas existentes serão preservadas.'),
                    linha(acao('Voltar à edição',()=>mostrarEdicao()),...(!p.conflito?[acao('Salvar edição',async()=>{
                        await rpc('salvar',{...d,previa:p.previa});await listar('Edição salva.');
                    },true)]:[])));
            },true)));
        mostrarEdicao();
    }
    async function importar(){
        const arquivo=entrada('file','',{accept:'.json,application/json'});
        tela('Importar conjunto',campo('Arquivo .rpg9-conjunto.json (até 10 MB)',arquivo),
            no('small','Use um arquivo emitido pela plataforma. Reveja a autorização para compartilhar regras, segredos e imagens.'),
            linha(voltar(),acao('Prévia de importação',async()=>{
                const f=arquivo.files[0];if(!f||f.size>10000000)throw Error('Escolha um arquivo JSON de até 10 MB.');
                let a;try{a=JSON.parse(await f.text());}catch{throw Error('Arquivo JSON inválido.');}
                const p=await rpc('previa_importar',{arquivo:a});
                tela('Prévia de importação',no('h4',p.meta.nome+' · v'+p.edicao),no('p',p.meta.autoria+' · '+p.meta.licenca),
                    no('p','Direitos das imagens: '+p.meta.direitos_imagens),...itensPrevios(p),
                    no('p',p.conflito?'Conflito: mesma identidade e versão, conteúdo diferente. Não será sobrescrito.':
                        p.existente?'Esta versão já está na biblioteca. A confirmação não duplica conteúdo.':'Será adicionada à biblioteca privada, sem alterar a campanha.'),
                    linha(voltar(),...(!p.conflito?[acao('Confirmar importação',async()=>{
                        const r=await rpc('importar',{arquivo:a,previa:p.previa});await listar(r.reenvio?'Edição já existente; nenhuma duplicação.':'Conjunto importado.');
                    },true)]:[])));
            },true)));
    }
    async function previaAtivar(m){
        const p=await rpc('previa_ativar',ref(m));
        tela('Habilitar · '+m.meta.nome+' v'+m.edicao,no('p',resumo(p.resumo)),
            no('p',p.ja_instalada?'Reutilizará os IDs já instalados, sem criar novas cartas.':
                p.reutilizar?'Conteúdo integralmente idêntico já existe nesta campanha; nenhuma cópia será criada.':
                'Serão criadas definições independentes com prefixo de edição. Nenhuma carta existente será substituída.'),
            ...(p.edicoes_ativas?.length?[no('p','A edição ativa anterior ficará desabilitada para novas escolhas. Instâncias, acessos concedidos e referências existentes serão preservados.')]:[]),
            linha(voltar(),acao('Confirmar habilitação',async()=>{
                await rpc('ativar',{...ref(m),previa:p.previa});await mesa.atualizar?.();await listar('Edição habilitada.');
            },true)));
    }
    async function desativar(m){
        tela('Desabilitar · '+m.meta.nome+' v'+m.edicao,
            no('p','Bloqueia novas escolhas de conteúdo sem excluir as cartas ou retirar fichas, estoque, acessos, ações em curso e recompensas já preparadas.'),
            linha(voltar(),acao('Confirmar desabilitação',async()=>{
                await rpc('desativar',{...ref(m),revisao:m.revisao});await mesa.atualizar?.();await listar('Edição desabilitada.');
            },true)));
    }
    await listar();
}
