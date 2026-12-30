import { botao, campo, entrada, grupo, marcar, no, numero, seletor, seletorAtributo, textoVazio } from './rpg9-ui.js?v=8';
import { horarioNarrativo } from './rpg9-tempo.js?v=1';
const tipos=[['descanso','Descanso'],['fabricacao','Fabricação'],['reparacao','Reparação'],['estudo','Estudo'],['treinamento','Treinamento'],['conversa','Conversa'],['condicao','Remoção de condição']];
const estados={andamento:'Em andamento',concluida:'Concluída',falhou:'Falhou',interrompida:'Interrompida',cancelada:'Cancelada'};
const nomeTipo=t=>tipos.find(x=>x[0]===t)?.[1]??t;
const checked=n=>n.querySelector('input').checked;
const reservas=['FV','FM','FE'];
const campoNum=(v,min=0,max=9999)=>entrada('number',v,{min,max,step:1,required:true});
async function alterar(mesa,cena,acao,dados) {
    if(mesa.cenaId!==cena) throw new Error('A cena mudou. Reabra o acampamento.');
    await mesa.rpc('rpg9_alterar_acampamento',{p_cena:cena,p_acao:acao,p_dados:dados});
    await mesa.atualizar();
}
function editar(mesa,cena,d,a,voltar) {
    const r=a?.regra??{};
    const nome=entrada('text',a?.nome,{required:true,maxLength:100});
    const tipo=seletor(tipos,a?.tipo??'descanso');
    const visivel=marcar('Disponível para jogadores','sim',a?.visivel??false);
    const minutos=campoNum(r.minutos??30,1,999999);
    const nivel=campoNum(r.nivel??1,1);
    const carta=seletor([['','Nenhuma'],...d.cartas.map(x=>[x.id,x.nome])],r.carta_id??'');
    const receita=seletor([],r.receita_id);
    const atributo=seletorAtributo(r.teste?.atributo??'',true);
    const nd=campoNum(r.teste?.nd??10,-99999,99999);
    const xp=campoNum(r.xp??0,0,999999);
    const condicao=entrada('text',r.condicao??'',{maxLength:80});
    const sucesso=entrada('textarea',r.sucesso??'',{rows:2,maxLength:1000});
    const falha=entrada('textarea',r.falha??'',{rows:2,maxLength:1000});
    const custos=reservas.map(k=>[k,campoNum(r.custos?.[k]??0)]);
    const recupera=reservas.map(k=>[k,campoNum(r.recupera?.[k]??0)]);
    const duracao=campo('Duração (minutos narrativos)',minutos);
    const oficina=campo('Receita da Oficina',receita,'A receita determina ingredientes, teste, duração e produto ou Estrutura.');
    const test=grupo('rpg9-grade',campo('Atributo do teste',atributo),campo('ND',nd));
    const cond=campo('Tipo de condição a remover',condicao,'Mesmo tipo configurado nas condições do RPG 9.');
    function atualizar() {
        const trabalho=['fabricacao','reparacao'].includes(tipo.value);
        oficina.hidden=!trabalho; duracao.hidden=trabalho; test.hidden=trabalho; cond.hidden=tipo.value!=='condicao';
        const anterior=receita.value||r.receita_id;
        receita.replaceChildren(new Option('Selecione a receita',''),...d.receitas.filter(x=>x.regra.tipo===(tipo.value==='fabricacao'?'fabricar':'reparar')&&x.regra.duracao>0).map(x=>new Option(x.nome,x.id)));
        if(anterior) receita.value=anterior;
        nd.disabled=!atributo.value;
    }
    tipo.addEventListener('change',atualizar); atributo.addEventListener('change',()=>nd.disabled=!atributo.value); atualizar();
    mesa.abrirFormulario(a?'Editar atividade':'Nova atividade de acampamento',[
        campo('Nome',nome),campo('Tipo',tipo),visivel,duracao,oficina,
        grupo('rpg9-grade',campo('Nível mínimo',nivel),campo('Carta comum exigida',carta)),
        no('h4','Consumo ao iniciar'),grupo('rpg9-grade',...custos.map(([k,v])=>campo(k,v))),
        no('h4','Recuperação no sucesso'),grupo('rpg9-grade',...recupera.map(([k,v])=>campo(k,v))),
        test,cond,campo('XP no sucesso (somente jogadores)',xp),campo('Consequência narrativa de sucesso',sucesso),campo('Consequência narrativa de falha',falha),
        no('small','Custos e ingredientes não são devolvidos na falha, interrupção ou cancelamento. A conclusão aplica a regra gravada no início.')
    ],'Salvar atividade',async()=>{
        const trabalho=['fabricacao','reparacao'].includes(tipo.value);
        await alterar(mesa,cena,'atividade',{id:a?.id??crypto.randomUUID(),revisao:a?.revisao??0,nome:nome.value.trim(),tipo:tipo.value,visivel:checked(visivel),regra:{
            ...(trabalho?{receita_id:receita.value}:{minutos:numero(minutos),...(atributo.value?{teste:{atributo:atributo.value,nd:numero(nd)}}:{})}),
            nivel:numero(nivel),...(carta.value?{carta_id:carta.value}:{}),
            custos:Object.fromEntries(custos.map(([k,v])=>[k,numero(v)])),recupera:Object.fromEntries(recupera.map(([k,v])=>[k,numero(v)])),
            xp:numero(xp),...(tipo.value==='condicao'&&condicao.value.trim()?{condicao:condicao.value.trim()}:{}),sucesso:sucesso.value.trim(),falha:falha.value.trim()
        }});setTimeout(voltar,0);
    });
}
function iniciar(mesa,cena,d,a,voltar) {
    const fichas=d.fichas.filter(f=>!f.ocupada);
    if(!fichas.length){mesa.informar('Nenhuma ficha disponível nesta cena.');return;}
    const ficha=seletor(fichas.map(f=>[f.id,f.nome]),fichas.find(f=>f.id===mesa.atividades?.ficha?.id)?.id??fichas[0].id);
    const equip=seletor([],null);
    const reparo=a.tipo==='reparacao';
    function atualizar(){equip.replaceChildren(new Option('Selecione',''),...(fichas.find(f=>f.id===ficha.value)?.equipamentos??[]).map(x=>new Option(x.nome,x.id)));}
    ficha.addEventListener('change',atualizar);atualizar();
    const id=crypto.randomUUID();
    mesa.abrirFormulario('Iniciar · '+a.nome,[campo('Personagem',ficha),...(reparo?[campo('Equipamento danificado',equip)]:[]),no('p','Confirme os custos e requisitos. A atividade termina pelo relógio narrativo.')],
        'Iniciar',async()=>{
            const f=fichas.find(x=>x.id===ficha.value);
            await alterar(mesa,cena,'iniciar',{id,ficha_id:f.id,ficha_revisao:f.revisao,atividade_id:a.id,revisao:a.revisao,...(reparo?{equipamento_id:equip.value}:{})});
            setTimeout(voltar,0);
        });
}
function gerir(mesa,cena,t,acao,rotulo,voltar) {
    const motivo=entrada('textarea','',{required:true,maxLength:500,rows:3});
    const restante=campoNum(1,1,999999);
    mesa.abrirFormulario(rotulo+' · '+t.nome,[campo('Motivo',motivo),...(acao==='corrigir'?[campo('Novo tempo restante (minutos)',restante)]:[]),
        no('small',acao==='corrigir'?'A correção altera o prazo, sem repetir custos.':'A conclusão respeita o teste já gravado; interrupção e cancelamento não devolvem custos.')],
        rotulo,async()=>{await alterar(mesa,cena,acao,{id:t.id,revisao:t.revisao,motivo:motivo.value.trim(),...(acao==='corrigir'?{restante:numero(restante)}:{})});setTimeout(voltar,0);});
}
export async function abrirAcampamento(mesa) {
    const cena=mesa.cenaId;
    if(!cena){mesa.informar('Abra uma cena da sessão para usar o acampamento.');return;}
    const painel=grupo('rpg9-pilha',no('p','Carregando acampamento…'));
    mesa.abrirDialogo('Acampamento e atividades',painel);
    const voltar=()=>abrirAcampamento(mesa);
    try {
        const d=await mesa.rpc('rpg9_acampamento',{p_cena:cena});
        if(!painel.isConnected||!mesa.dialogo.open||mesa.cenaId!==cena)return;
        const mestre=mesa.estado.mestre;
        painel.dataset.rpg9Acampamento='';
        painel.addEventListener('mesa:estado',()=>{if(painel.isConnected&&mesa.estado.minuto_narrativo!==d.minuto&&mesa.cenaId===cena) voltar();});
        const camp=d.camp;
        painel.replaceChildren(grupo('rpg9-linha',no('strong',horarioNarrativo(d.minuto)),botao('Atualizar',voltar)));
        if(mestre) painel.append(grupo('rpg9-acoes',botao(camp?.aberto?'Ocultar novas atividades':'Disponibilizar acampamento',b=>mesa.executar(b,async()=>{
            await alterar(mesa,cena,'camp',{aberto:!camp?.aberto,revisao:camp?.revisao??0});await voltar();
        })),...(camp?[botao('Nova atividade',()=>editar(mesa,cena,d,null,voltar))]:[])));
        if(!camp?.aberto)painel.append(textoVazio('Acampamento indisponível para novos inícios.'));
        if(d.atividades.length)painel.append(no('h3','Atividades disponíveis'));
        for(const a of d.atividades){
            const r=a.regra,receita=d.receitas.find(x=>x.id===r.receita_id);
            const resumo=[nomeTipo(a.tipo),receita?receita.nome+' · '+receita.regra.duracao+' '+(receita.regra.duracao===1?receita.regra.unidade.slice(0,-1):receita.regra.unidade):r.minutos+' min',r.nivel>1?'Nível '+r.nivel+'+':null,r.teste?'1d + '+r.teste.atributo+' contra ND '+r.teste.nd:null,r.xp?'XP '+r.xp:null,...reservas.flatMap(k=>[r.custos?.[k]?'−'+r.custos[k]+' '+k:null,r.recupera?.[k]?'+'+r.recupera[k]+' '+k:null]),r.condicao?'Remover: '+r.condicao:null,r.carta_id?(d.cartas.find(x=>x.id===r.carta_id)?.nome??'Carta exigida'):null].filter(Boolean).join(' · ');
            const acoes=grupo('rpg9-acoes',...(mestre?[botao('Editar',()=>editar(mesa,cena,d,a,voltar))]:[]));
            if(camp?.aberto&&d.fichas.some(f=>!f.ocupada))acoes.append(botao('Iniciar atividade',()=>iniciar(mesa,cena,d,a,voltar),'rpg9-primario'));
            painel.append(grupo('rpg9-bloco rpg9-pilha',no('h4',a.nome),no('small',resumo+(mestre&&!a.visivel?' · Oculta':'')),...(receita?[no('p','Ingredientes: '+(receita.ingredientes??receita.regra.ingredientes??[]).map(i=>i.quantidade+' × '+(i.nome??d.cartas.find(x=>x.id===i.carta_id)?.nome??'material da Oficina')).join(', '))]:[]),...(r.sucesso?[no('p',r.sucesso)]:[]),...(r.falha?[no('small','Falha: '+r.falha)]:[]),acoes));
        }
        painel.append(no('h3','Atividades em andamento e histórico'));
        if(!d.tarefas.length)painel.append(textoVazio('Nenhuma atividade registrada para suas fichas nesta cena.'));
        for(const t of d.tarefas){
            const p=grupo('rpg9-bloco rpg9-pilha',no('h4',t.nome+' · '+t.ficha),no('small',estados[t.estado]+' · '+(t.estado==='andamento'?Math.max(0,t.prazo-d.minuto)+' min restantes · '+horarioNarrativo(t.prazo):horarioNarrativo(t.prazo))));
            if(t.teste)p.append(no('p','d'+t.teste.faces+' · '+t.teste.texto+' · ND '+t.teste.nd+' · '+(t.teste.sucesso?'Sucesso':'Falha')));
            if(t.desfecho)p.append(no('p',t.desfecho));
            if(mestre&&t.estado==='andamento')p.append(grupo('rpg9-acoes',...([['corrigir','Corrigir prazo'],['interromper','Interromper'],['cancelar','Cancelar'],['concluir','Concluir agora']].map(([a,l])=>botao(l,()=>gerir(mesa,cena,t,a,l,voltar))))));
            painel.append(p);
        }
    }catch(e){painel.replaceChildren(no('p',e.message??String(e),'rpg9-erro'));}
}
