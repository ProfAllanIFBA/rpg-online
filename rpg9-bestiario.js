import { atributos, reservas, botao, campo, entrada, grupo, marcar, no, numero, seletor } from './rpg9-ui.js?v=8';
import { editorDeAjustes } from './rpg9-efeitos.js?v=14';
import { editorRestricoes } from './rpg9-condicoes.js?v=7';
import { editorEtiquetas } from './rpg9-afinidades.js?v=1';
import { configurarComportamento } from './rpg9-npcs.js?v=4';
import { editarFases } from './rpg9-chefes.js?v=3';
import { imprimirConsulta } from './rpg9-impressao.js?v=8';

const tipos = { jogador:'Personagem completo', npc:'NPC', criatura:'Criatura' };
const pedido = () => crypto.randomUUID();
const rpc = (mesa,d) => mesa.rpc('rpg9_operar',{p_acao:'bestiario',p_dados:d});
const acao = (mesa,f,op,d={},id=pedido()) => mesa.operar('bestiario',{op,pedido:id,ficha_id:f.id,revisao:f.revisao,...d});

function formularioNome(mesa,f,op) {
    const nome=entrada('text',f.nome+' · cópia',{required:true,maxLength:80});
    const id=pedido();
    mesa.abrirFormulario(op==='capturar'?'Salvar ficha como modelo':'Duplicar modelo',[
        campo('Nome do novo modelo',nome),
        no('small','Copia os valores atuais, inventário e configuração, sem copiar o histórico, usos ou condições de jogo. Configure efeitos iniciais separadamente.')
    ],'Salvar modelo',()=>acao(mesa,f,op,{nome:nome.value.trim()},id));
}

export function salvarComoModelo(mesa,f) {
    if(mesa.estado.mestre && f.tipo!=='modelo') formularioNome(mesa,f,'capturar');
}

export function inserirModelo(mesa,f) {
    if(!mesa.estado.mestre||!mesa.cenaId||mesa.estado.pode_agir_cena===false) throw Error("Abra uma cena disponível para inserir o modelo.");
    const cena=mesa.cenaId??null,sessao=mesa.estado.sessao_ativa_id??null;
    const nome=entrada('text',f.nome,{required:true,maxLength:80});
    const quantidade=entrada('number',1,{required:true,min:1,max:20,step:1});
    const id=pedido();
    mesa.abrirFormulario('Inserir exemplares · '+f.nome,[
        campo('Nome ou prefixo',nome),campo('Quantidade (1–20)',quantidade),
        no('p','Cada exemplar recebe uma ficha de NPC própria, sua posição, reservas, estoque, efeitos e histórico. A biblioteca não é alterada.'),
        no('small','As cartas estruturais são copiadas para o lote. As definições de cartas comuns continuam pertencendo ao acervo da mesa.')
    ],'Inserir na cena',async()=>{
        if(cena!==mesa.cenaId||sessao!==mesa.estado.sessao_ativa_id) throw Error('A cena mudou. Reabra a biblioteca.');
        const r=await acao(mesa,f,'inserir',{cena_id:cena,sessao_id:sessao,nome:nome.value.trim(),quantidade:numero(quantidade)},id);
        mesa.informar((r.ids?.length??0)+' exemplar(es) inseridos.');
    });
}

async function jpeg(arquivo) {
    if(!arquivo || !['image/jpeg','image/png','image/webp'].includes(arquivo.type) || arquivo.size>12*1024*1024)
        throw Error('Escolha JPG, PNG ou WebP de até 12 MB.');
    const bitmap=await createImageBitmap(arquivo);
    try {
        const escala=Math.min(1,480/Math.max(bitmap.width,bitmap.height));
        const tela=document.createElement('canvas');
        tela.width=Math.max(1,Math.round(bitmap.width*escala));tela.height=Math.max(1,Math.round(bitmap.height*escala));
        const ctx=tela.getContext('2d');ctx.fillStyle='#eee';ctx.fillRect(0,0,tela.width,tela.height);
        ctx.drawImage(bitmap,0,0,tela.width,tela.height);
        const dados=tela.toDataURL('image/jpeg',.75);
        if(dados.length>240000) throw Error('A imagem ficou grande demais.');
        return dados;
    } finally { bitmap.close(); }
}

async function editarOrganizacao(mesa,f,meta) {
    const grupoNome=entrada('text',meta.grupo??'',{maxLength:80});
    const foto=entrada('file','',{accept:'image/jpeg,image/png,image/webp'});
    const remover=marcar('Remover o retrato atual','',false);
    const retrato=no('img'); retrato.alt='Retrato do modelo';retrato.style.cssText='max-width:190px;max-height:190px;object-fit:contain';
    const r=await rpc(mesa,{op:'imagem',ficha_id:f.id});
    if(r.imagem) retrato.src=r.imagem; else retrato.hidden=true;
    const id=pedido();
    mesa.abrirFormulario('Organizar · '+f.nome,[campo('Grupo ou coleção',grupoNome),retrato,campo('Retrato experimental (opcional)',foto),
        ...(r.imagem?[remover]:[]),no('small','O retrato privado fica associado ao modelo; o lote conserva sua própria cópia.')],'Salvar organização',async()=>{
        const d={grupo:grupoNome.value.trim()};
        if(foto.files.length) d.imagem=await jpeg(foto.files[0]);
        else if(remover.querySelector('input').checked) d.imagem=null;
        return acao(mesa,f,'configurar',d,id);
    });
}

function editarEfeitos(mesa,f,meta) {
    const lista=grupo('rpg9-pilha'), itens=new Map();
    function adicionar(e={}) {
        if(itens.size>=12)return;
        const titulo=entrada('text',e.titulo,{required:true,maxLength:80});
        const texto=entrada('textarea',e.texto,{rows:2,maxLength:2000});
        const dur=entrada('number',e.duracao,{min:1,max:9999,step:1});
        const unidade=seletor([['turnos','Turnos'],['minutos','Minutos'],['horas','Horas'],['dias','Dias']],e.duracao_unidade??'turnos');
        const publico=marcar('Visível ao grupo','',e.publico??false);
        const ajustes=editorDeAjustes();ajustes.preencher(e.ajustes??{});
        const restricoes=editorRestricoes(mesa.estado,e.restricoes??{});
        const etiquetas=editorEtiquetas('Etiquetas do efeito',e.etiquetas??[]);
        const bloco=grupo('rpg9-bloco',campo('Nome',titulo),campo('Descrição',texto),
          grupo('rpg9-grade',campo('Duração (vazio: manual)',dur),campo('Unidade',unidade)),publico,
          ajustes.painel,restricoes.painel,etiquetas.painel,botao('Retirar efeito',()=>{itens.delete(bloco);bloco.remove();}));
        itens.set(bloco,()=>({titulo:titulo.value,texto:texto.value,duracao:numero(dur),duracao_unidade:unidade.value,
            publico:publico.querySelector('input').checked,ajustes:ajustes.ler(),restricoes:restricoes.ler(),etiquetas:etiquetas.ler()}));
        lista.append(bloco);
    }
    for(const e of meta.efeitos??[])adicionar(e);
    const id=pedido();
    mesa.abrirFormulario('Condições e efeitos iniciais · '+f.nome,[
        no('p','São aplicados pelo motor ao entrar na cena, separadamente em cada exemplar. Não são efeitos de uma ficha já em jogo.'),
        lista,botao('Adicionar efeito inicial',()=>adicionar())],'Salvar efeitos',()=>acao(mesa,f,'configurar',{efeitos:[...itens.values()].map(ler=>ler())},id));
}

export async function montarFichaImpressa(mesa,ficha,{regrasInventario=false}={}) {
    const atual=mesa.estado.fichas.find(f=>f.id===ficha.id);
    if(!atual||(!mesa.estado.mestre && atual.dono_id!==mesa.estado.eu && !atual.delegada)) throw Error('Ficha indisponível.');
    const e=mesa.estado;
    const corpo=grupo('rpg9-ficha-impressa');
    corpo.append(no('h1',atual.nome),no('p','RPG 9 · Nível '+atual.nivel+' · PA '+atual.pa+'/'+atual.pa_turno));
    if(e.mestre) {
        const r=await rpc(mesa,{op:'imagem',ficha_id:atual.id});
        if(r.imagem){const img=no('img');img.src=r.imagem;img.alt='Retrato';img.style.cssText='max-width:45mm;max-height:45mm';corpo.append(img);}
    }
    const tabela=no('table');
    const topo=tabela.insertRow();for(const v of ['Atributo/reserva','Base','Atual'])topo.append(no('th',v));
    for(const [k,n] of atributos){const linha=tabela.insertRow();for(const v of [k+' · '+n,atual.atributos?.[k],atual.atuais?.[k]??atual.atributos?.[k]])linha.insertCell().textContent=v??'—';}
    for(const [k,n] of reservas){const linha=tabela.insertRow();for(const v of [k+' · '+n,atual.forcas?.[k]?.maximo,atual.forcas?.[k]?.atual])linha.insertCell().textContent=v??'—';}
    corpo.append(tabela);
    if(atual.notas)corpo.append(no('h2','Descrição e anotações'),no('p',atual.notas));
    if(atual.itens_livres)corpo.append(no('h2','Itens livres'),no('p',atual.itens_livres));
    const vinculos=[atual.raca_id,atual.arquetipo_id,...(atual.modelos_adquiridos??[])];
    for(const m of e.estruturas??[])if(vinculos.includes(m.id)){
       corpo.append(no('h2',m.nome),no('p',m.texto),...mesa.sistema.regrasDaCarta(m,e));
       for(const h of m.habilidades??[])corpo.append(mesa.sistema.visualDaCarta(h,e));
    }
    const cartas=new Set([...(atual.mao??[]),...(atual.monte??[]),...(atual.descarte??[])]);
    if(cartas.size)corpo.append(no('h2','Inventário'),...e.cartas.filter(c=>cartas.has(c.id)).map(c=>no('p',c.nome+' · '+(atual.estoque?.[c.id]?.quantidade??1)+' exemplar(es)')));
    if(regrasInventario&&e.mestre) {
        const ids=e.cartas.filter(c=>cartas.has(c.id)).map(c=>c.id);
        for(let i=0;i<ids.length;i+=6){
            const lote=await Promise.all(ids.slice(i,i+6).map(p_carta=>mesa.rpc('rpg9_carta',{p_carta})));
            for(const c of lote)corpo.append(mesa.sistema.visualDaCarta(c,e));
        }
    }
    return corpo;
}

export async function imprimirFicha(mesa,ficha) {
    await imprimirConsulta(ficha.nome+' · RPG 9',await montarFichaImpressa(mesa,ficha));
}

export async function abrirBestiario(mesa,controles) {
    if(!mesa.estado.mestre || mesa.estado.modo!=='rpg9') return;
    const contexto=JSON.stringify([mesa.sala,mesa.cenaId,mesa.estado.sessao_ativa_id]);
    const dados=await rpc(mesa,{op:'listar'});
    if(contexto!==JSON.stringify([mesa.sala,mesa.cenaId,mesa.estado.sessao_ativa_id])||!mesa.estado.mestre)return;
    const metas=new Map((dados.modelos??[]).map(m=>[m.ficha_id,m]));
    const tipo=seletor([['todos','Todos'],['raca','Raças'],['arquetipo','Arquétipos'],...Object.entries(tipos)]);
    const buscar=entrada('search','',{placeholder:'Nome ou grupo'});
    const lista=grupo('rpg9-pilha');
    const painel=grupo('rpg9-pilha',no('p','Modelos reutilizáveis, editáveis e sem classes obrigatórias.'),
        grupo('rpg9-acoes',botao('Cadastrar modelo de ficha',controles.criar),botao('Cartas estruturais',controles.estruturas)),
        grupo('rpg9-grade',campo('Tipo de conteúdo',tipo),campo('Pesquisar',buscar)),lista);
    function render(){
        const termo=buscar.value.trim().toLocaleLowerCase('pt-BR'),selecionado=tipo.value;
        lista.replaceChildren();
        for(const m of mesa.estado.estruturas??[]){
            if(m.em_arvore||m.bestiario_copia||!['todos',m.estrutural].includes(selecionado)||!m.nome.toLocaleLowerCase('pt-BR').includes(termo))continue;
            lista.append(grupo('rpg9-bloco',no('strong',m.nome),no('small',(m.estrutural==='raca'?'Raça':'Arquétipo')+' · '+m.habilidades.length+' habilidade(s)'+(mesa.estado.conjuntos_inativos?.includes(m.id)?' · Expansão desabilitada':'')),
                no('p',m.texto),botao('Consultar e editar cartas estruturais',controles.estruturas)));
        }
        const fichas=mesa.estado.fichas.filter(f=>f.tipo==='modelo').sort((a,b)=>a.nome.localeCompare(b.nome,'pt-BR'));
        for(const f of fichas){
            const meta=metas.get(f.id)??{};
            if(!['todos',f.modelo_tipo??'jogador'].includes(selecionado)||!(f.nome+' '+(meta.grupo??'')).toLocaleLowerCase('pt-BR').includes(termo))continue;
            const inserirBotao=botao('Inserir na cena',()=>inserirModelo(mesa,f),'rpg9-primario');
            inserirBotao.disabled=!mesa.cenaId||mesa.estado.pode_agir_cena===false||mesa.estado.conjuntos_inativos?.includes(f.id);
            const bloco=grupo('rpg9-bloco',no('h4',f.nome),no('small',[tipos[f.modelo_tipo]??tipos.jogador,meta.grupo,mesa.estado.conjuntos_inativos?.includes(f.id)?'Expansão desabilitada':'','Nível '+f.nivel,'PA '+f.pa+' / '+f.pa_turno].filter(Boolean).join(' · ')),
                ...(f.notas?[no('p',f.notas)]:[]),
                grupo('rpg9-acoes',botao('Ver ficha',()=>controles.ver(f)),botao('Editar ficha',()=>controles.editar(f)),
                botao('Duplicar',()=>formularioNome(mesa,f,'duplicar')),inserirBotao,
                botao('Imprimir ficha / PDF',b=>mesa.executar(b,()=>imprimirFicha(mesa,f)))),
                grupo('rpg9-acoes',botao('Grupo e retrato',b=>mesa.executar(b,()=>editarOrganizacao(mesa,f,meta))),
                botao('Comportamento',()=>configurarComportamento(mesa,{...f,comportamento:meta.comportamento},d=>acao(mesa,f,'configurar',{comportamento:d}))),
                botao('Fases de combate',()=>editarFases(mesa,f,meta.fases?.length?{fases:meta.fases}:null, d=>acao(mesa,f,'configurar',{fases:d.fases}))),
                ...(meta.fases?.length?[botao(meta.automatica===false?'Ativar transição automática':'Desativar transição automática',b=>mesa.executar(b,async()=>{await acao(mesa,f,'configurar',{automatica:meta.automatica===false});mesa.dialogo.close();})),botao('Retirar fases',b=>mesa.executar(b,async()=>{await acao(mesa,f,'configurar',{fases:[]});mesa.dialogo.close();}))]:[]),
                botao('Efeitos iniciais',()=>editarEfeitos(mesa,f,meta))));
            lista.append(bloco);
        }
        if(!lista.children.length)lista.append(no('p','Nenhum modelo encontrado.'));
    }
    tipo.addEventListener('change',render);buscar.addEventListener('input',render);render();
    mesa.abrirDialogo('Bestiário e biblioteca de personagens',painel);
}
