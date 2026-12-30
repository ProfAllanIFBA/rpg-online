import { abrirHistorico } from './rpg9-historico.js?v=3';
import { atributos, botao, campo, entrada, grupo, marcar, no, seletor } from './rpg9-ui.js?v=8';

const estados = {proposta:'Aguarda arbitragem',preparada:'Preparada · aguarda confirmação',executada:'Executada',cancelada:'Cancelada'};
const niveis = {original:'Original',manual:'Manual',hibrido:'Híbrido',maximo:'Máximo'};
const tipos = {acao:'Ação independente',defesa:'Substituir defesa',resistencia:'Substituir resistência'};
const disponivel = m => m.estado.modo==='rpg9' && m.estado.pode_agir_cena!==false && !m.trocaPendente && m.sessaoConsultada===undefined;
const contexto = m => ({cena_id:m.cenaId??null,sessao_id:m.estado.sessao_ativa_id??null});
const elenco = m => m.estado.fichas.filter(f=>f.na_cena && f.tipo!=='modelo');
const atores = m => elenco(m).filter(f=>m.estado.mestre || f.dono_id===m.estado.eu);
const opcoes = fs => fs.map(f=>[f.id,f.nome]);
const nome = (m,id) => elenco(m).find(f=>f.id===id)?.nome ?? 'Ficha';
const inteiro = (valor=0,min=0,max=9999) => entrada('number',valor,{min,max,step:1,required:true});
const fila = m => [
    ...(m.estado.defesas_pendentes??[]).filter(p=>!p.avulsa&&p.na_cena).map(p=>({origem:'defesa',id:p.id,ficha:p.alvo_id,rotulo:p.carta??'Defesa pendente'})),
    ...(m.estado.testes_pendentes??[]).filter(p=>!p.avulsa&&p.na_cena&&p.resistencia).map(p=>({origem:'resistencia',id:p.id,ficha:p.ficha_id,rotulo:p.titulo??'Resistência pendente'}))
];
function verificar(m,ctx) {
    const atual=contexto(m);
    if (!disponivel(m)||atual.cena_id!==ctx.cena_id||atual.sessao_id!==ctx.sessao_id) throw Error('Abra novamente as improvisações da cena atual.');
}
const enviar = (m,ctx,d) => { verificar(m,ctx); return m.operar('improvisacao',{...ctx,...d}); };
const ler = (m,ctx) => { verificar(m,ctx); return m.rpc('rpg9_operar',{p_acao:'improvisacao',p_dados:{...ctx,acao:'listar'}}); };
const acao = (m,rotulo,fn,classe) => botao(rotulo,b=>m.executar(b,fn),classe);
export function podeImprovisar(m,f) { return disponivel(m)&&f?.na_cena&&atores(m).some(a=>a.id===f.id); }

export function proporImproviso(m,fichaId,modelo=null,pendenciaInicial=null,objetoInicial=null,alvoInicial=null,textoInicial='') {
    if (!disponivel(m)||!atores(m).length) return;
    const ctx=contexto(m), id=crypto.randomUUID();
    const ator=seletor(opcoes(atores(m)),fichaId??modelo?.ficha_id??m.barraCombate?.dataset.ficha);
    if (!ator.value) ator.selectedIndex=0;
    const origem=seletor(Object.entries(tipos),pendenciaInicial?.origem??modelo?.origem??'acao');
    if (modelo) origem.disabled=true;
    const pendencia=seletor([]), campoPendencia=campo('Jogada pendente',pendencia);
    const titulo=entrada('text',modelo?.titulo??'',{maxLength:80,placeholder:'Opcional · título visível no resultado'});
    const descricao=entrada('textarea',modelo?.descricao??textoInicial.slice(0,1000),{required:true,maxLength:1000,rows:3});
    const mapa=m.interfaceCena?.acoesMapa;
    const selecao=new Set((mapa?.controles??[]).filter(c=>!c.disabled&&c.isConnected).map(c=>c.value).filter(Boolean));
    if(alvoInicial) {selecao.clear();selecao.add(alvoInicial);}
    if(!selecao.size && m.cena?.selecionado!==ator.value) selecao.add(m.cena?.selecionado);
    const visiveis=new Map([...opcoes(elenco(m)),...opcoes(m.estado.alvos_ataque??[])]);
    const alvos=seletor([...visiveis]);
    alvos.multiple=true;
    alvos.size=Math.min(4,Math.max(2,alvos.length));
    for(const opt of alvos.options) opt.selected=selecao.has(opt.value);
    const objetos=(m.cena?.estado?.objetos??[]).filter(o=>!o.somente_consulta);
    const objeto=seletor([['','Nenhum'],...objetos.map(o=>[o.id,o.nome])],objetoInicial??'');
    const atualizar=()=>{
        const p=fila(m).filter(p=>p.ficha===ator.value&&p.origem===origem.value);
        const atual=pendencia.value||pendenciaInicial?.id;
        pendencia.replaceChildren(new Option('Selecione a pendência',''),...p.map(x=>new Option(x.rotulo+' · '+x.id.slice(0,6),x.id)));
        if (p.some(x=>x.id===atual)) pendencia.value=atual;
        campoPendencia.hidden=origem.value==='acao';
        pendencia.required=origem.value!=='acao';
    };
    ator.onchange=origem.onchange=atualizar; atualizar();
    m.abrirFormulario('Propor improvisação',[
        campo('Executor',ator),campo('Tipo',origem),campoPendencia,campo('Descrição para o mestre',descricao),campo('Nome da ação',titulo),
        grupo('rpg9-grade',campo('Alvos sugeridos',alvos,'Opcional · Ctrl ou ⌘ para vários'),campo('Objeto envolvido',objeto,'Referência apenas. Descreva outros objetos ou aliados no texto.')),
        no('small','Propor não cobra recursos nem rola dados. Uma reação substitui a resposta original; uma ação independente tem resolução própria.')
    ],'Enviar proposta',()=>enviar(m,ctx,{acao:'propor',id,ficha_id:ator.value,origem:origem.value,
        pendencia:origem.value==='acao'?null:pendencia.value,titulo:titulo.value.trim()||'Tentativa improvisada',descricao:descricao.value.trim(),
        sugestao:{alvos:[...alvos.selectedOptions].map(o=>o.value),objeto:objeto.value||null},...(modelo?{modelo:modelo.id}:{})}));
}
function desfecho(rotulo,valor={}) {
    const texto=entrada('textarea',valor.texto??'',{rows:2,maxLength:500});
    const reserva=seletor([['','Nenhuma'],...['FV','FM','FE'].map(k=>[k,k])],valor.reserva??'');
    const delta=inteiro(valor.delta??0,-9999);
    const condicao=seletor([['','Nenhuma'],['movimento','Impedir movimento'],['recuperacao','Impedir recuperação'],['teste','Impedir teste'],
        ['usar','Impedir uso'],['reagir','Impedir reação'],['defender','Impedir defesa']],valor.condicao??'');
    const turnos=inteiro(valor.turnos??1,1);
    return {elemento:grupo('rpg9-bloco rpg9-pilha',no('h4',rotulo),campo('Narrativa',texto),
        grupo('rpg9-grade',campo('Reserva dos alvos',reserva),campo('Ajuste (+ recuperação / − dano direto)',delta),
            campo('Condição',condicao),campo('Duração em turnos',turnos))),
        dados:()=>({texto:texto.value.trim(),reserva:reserva.value,delta:delta.valueAsNumber,condicao:condicao.value,turnos:turnos.valueAsNumber})};
}
function sugestoes(m,p) {
    const ids=p.sugestao?.alvos;
    const alvos=elenco(m).filter(f=>Array.isArray(ids)&&ids.includes(f.id));
    const objeto=m.cena?.estado?.objetos?.find(o=>o.id===p.sugestao?.objeto);
    return {alvos,objeto,texto:[...alvos.map(f=>f.nome),objeto?.nome].filter(Boolean).join(' · ')};
}

function solicitar(m,p,ctx) {
    const f=elenco(m).find(f=>f.id===p.ficha_id);
    if(!f) throw Error('Executor ausente da cena.');
    const atr=seletor(atributos,'F'), nd=inteiro(10,1), bonus=inteiro(0,-9999);
    const base={acao:'solicitar',id:p.id,revisao:p.revisao,revisao_ficha:f.revisao,
        turno:m.estado.turno,cena_acoes:m.estado.cena_acoes};
    m.abrirFormulario('Solicitar teste · '+f.nome,[
        no('strong',p.titulo),no('p',p.descricao),
        grupo('rpg9-grade',campo('Atributo',atr),campo('ND',nd),campo('Modificador',bonus)),
        no('small','O título vai para o chat. A descrição fica reservada. O jogador rola uma vez. Depois, arbitre custos e consequências sem outra rolagem.')
    ],'Enviar teste à Cena',()=>enviar(m,ctx,{...base,atributo:atr.value,nd:nd.valueAsNumber,bonus:bonus.valueAsNumber}));
}

function preparar(m,p,ctx) {
    const sugestao=sugestoes(m,p);
    const feito=p.dirigido?.feito&&!p.dirigido.cancelado;
    const r={...p.regra};
    if(feito) {
        r.modo='narrativa';
        if(p.estado==='proposta') r.narrativa_sucesso=p.dirigido.sucesso;
    }

    const ator=seletor(opcoes(atores(m)),p.ficha_id); ator.disabled=feito||p.origem!=='acao';
    const modo=seletor([['teste','Teste de atributo'],...(p.origem==='acao'?[['disputa','Disputa entre atributos']]:[]),['narrativa','Narrativa / dado avulso']],r.modo??'teste');
    modo.disabled=feito;
    const atr=seletor(atributos,r.atributo??'F'), nd=inteiro(r.nd??10,1), bonus=inteiro(r.bonus??0,-9999);
    const oponente=seletor([['','Selecione'],...opcoes(elenco(m))],r.oponente??''), outroAtr=seletor(atributos,r.atributo_oponente??'F');
    const narrativa=seletor([['sim','Sucesso'],['nao','Falha']],r.narrativa_sucesso===false?'nao':'sim');
    const pa=inteiro(r.pa??0), minutos=inteiro(r.minutos??0), esforco=entrada('text',r.esforco??'',{maxLength:240});
    const custos=Object.fromEntries(['FV','FM','FE'].map(k=>[k,inteiro(r.custos?.[k]??0)]));
    const alvos=seletor(opcoes(elenco(m))); alvos.multiple=true; alvos.size=Math.min(5,Math.max(2,alvos.options.length));
    for (const opt of alvos.options) opt.selected=(r.alvos??(sugestao.alvos.length?sugestao.alvos.map(f=>f.id):[p.ficha_id])).includes(opt.value);
    const objetos=m.cena?.estado?.objetos??[];
    const objeto=seletor([['','Nenhum'],...objetos.filter(o=>!o.resolvido&&!o.teste_id).map(o=>[o.id,o.nome])],r.objeto??'');
    const cartas=new Map((m.estado.cartas??[]).map(k=>[k.id,k.nome]));
    for(const est of m.estado.estruturas??[]) for(const k of est.habilidades??[]) cartas.set(k.id,k.nome+' · '+est.nome);
    const carta=seletor([['','Nenhuma'],...cartas],r.carta_ref??'');
    const sim=desfecho('Desfecho adicional de sucesso',r.sucesso), nao=desfecho('Desfecho adicional de falha',r.falha);
    const auto=marcar('Executar ao autorizar se a automação for Máxima','sim',false);
    const imediato=auto.querySelector('input');
    const fAtr=grupo('rpg9-grade',campo('Atributo',atr),campo('Modificador',bonus));
    const fNd=campo('ND',nd), fDisputa=grupo('rpg9-grade',campo('Oponente',oponente),campo('Atributo do oponente',outroAtr));
    const fNarrativa=campo('Resultado decidido pelo mestre',narrativa);
    function atualizar() {
        fAtr.hidden=modo.value==='narrativa'; fNd.hidden=modo.value!=='teste'||p.origem!=='acao';
        fDisputa.hidden=modo.value!=='disputa'; fNarrativa.hidden=modo.value!=='narrativa';
    }
    modo.onchange=atualizar; atualizar();
    const regra=()=>({
        modo:modo.value,atributo:atr.value,nd:nd.valueAsNumber,bonus:bonus.valueAsNumber,oponente:oponente.value||null,
        atributo_oponente:outroAtr.value,narrativa_sucesso:narrativa.value==='sim',pa:pa.valueAsNumber,
        custos:Object.fromEntries(Object.entries(custos).map(([k,v])=>[k,v.valueAsNumber])),
        minutos:minutos.valueAsNumber,esforco:esforco.value.trim(),alvos:[...alvos.selectedOptions].map(o=>o.value),
        objeto:objeto.value||null,carta_ref:carta.value||null,sucesso:sim.dados(),falha:nao.dados()
    });
    const previa=grupo('rpg9-bloco rpg9-pilha u08-previa');
    function mostrar() {
        const v=regra();
        previa.replaceChildren(no('strong','Prévia · '+nome(m,ator.value)+' → '+(v.alvos.map(id=>nome(m,id)).join(', ')||'Escolha os alvos')),
            no('span',resumo(v,p.origem)),no('small',[
                v.objeto?'Também resolve '+objeto.selectedOptions[0].text+' e suas consequências.':'Sem resolver objeto.',
                imediato.checked?'Executa se a automação for Máxima.':'Aguarda confirmação.',
                'O resultado e o texto do desfecho podem aparecer no chat.'
            ].join(' ')));
    }
    const dobra=(rotulo,...nos)=>{
        const d=no('details',null,'rpg9-categoria');
        d.append(no('summary',rotulo),...nos);
        return d;
    };
    const decisao=grupo('u08-decisao',campo('Executor',ator),campo('Resolução',modo),fAtr,fNd,fDisputa,fNarrativa);
    const detalhesRegra=grupo('u08-opcoes',
        dobra('Custos, esforço e tempo',grupo('rpg9-grade',campo('PA',pa),...Object.entries(custos).map(([k,v])=>campo('Custo '+k,v)),campo('Minutos narrativos',minutos)),campo('Esforço',esforco)),
        dobra('Objeto ou carta de referência',campo('Objeto da cena',objeto,'Ao selecionar, resolve também as consequências próprias do objeto.'),
            campo('Carta ou habilidade de referência',carta,'Referência narrativa. Não usa nem cobra a carta novamente.')),
        dobra('Sucesso · consequências',sim.elemento),dobra('Falha · consequências',nao.elemento));
    const {formulario}=m.abrirFormulario('Arbitrar · '+p.titulo,[
        ...(feito?[no('strong','Teste realizado · '+p.dirigido.total+' / '+p.dirigido.nd+' · sem nova rolagem')]:[]),
        ...(sugestao.texto?[no('small','Sugestão · '+sugestao.texto)]:[]),
        no('p',p.descricao),
        ...(p.origem==='acao'?[]:[no('small',tipos[p.origem]+' · usa o dado e a meta da pendência original.')]),
        decisao,
        campo('Alvos dos desfechos adicionais',alvos,'Os ajustes são aplicados a cada alvo.'),
        detalhesRegra,
        auto,
        previa
    ],'Autorizar regra',async()=>{
        await enviar(m,ctx,{acao:'preparar',id:p.id,revisao:p.revisao,ficha_id:ator.value,executar_agora:imediato.checked,regra:regra()});
        if(m.atividades && formulario.isConnected) {
            try { await abrirImprovisacoes(m,p.id); }
            catch { m.informar('Regra registrada. Consulte o resultado em Improvisações.'); }
        }
    });
    formulario.classList.add('u08-arbitrar');
    formulario.addEventListener('input',mostrar);
    formulario.addEventListener('change',mostrar);
    mostrar();
}
function resumo(r,origem='acao') {
    if(!r) return '';
    const alvos=r.alvos?.length??0;
    const modo=r.modo==='narrativa'?'Arbitragem narrativa · '+(r.narrativa_sucesso?'sucesso':'falha'):
        '1d + '+r.atributo+' + '+r.bonus+(r.modo==='disputa'?' vs 1d + '+r.atributo_oponente:origem==='acao'?' · ND '+r.nd:' · meta da pendência');
    const d=x=>[x.texto,x.delta?x.reserva+' '+x.delta:'',x.condicao?'impedir '+x.condicao+' ('+x.turnos+' turno(s))':''].filter(Boolean).join(' · ')||'Sem consequência extra';
    return [modo,r.pa+' PA',...Object.entries(r.custos??{}).filter(([,v])=>v).map(([k,v])=>v+' '+k),r.minutos+' min',r.esforco,alvos+(alvos===1?' alvo':' alvos'),
        'Sucesso: '+d(r.sucesso),'Falha: '+d(r.falha)].filter(Boolean).join(' · ');
}
export async function abrirImprovisacoes(m,prioridade) {
    if(!disponivel(m)) return;
    const ctx=contexto(m);
    const atual=m.dialogo?.firstElementChild, aberto=m.dialogo?.open;
    const dados=await ler(m,ctx);
    verificar(m,ctx);
    if(atual!==m.dialogo?.firstElementChild || aberto!==m.dialogo?.open) return;
    const painel=grupo('rpg9-pilha',no('p','Propostas não cobram recursos. O mestre autoriza a regra antes da resolução.'));
    const recarregar=()=>painel.isConnected&&abrirImprovisacoes(m,prioridade);
    painel.append(grupo('rpg9-acoes',botao('Propor ação ou reação',()=>proporImproviso(m)),acao(m,'Atualizar',recarregar)));
    const command=(p,a,rotulo,classe)=>acao(m,rotulo,async()=>{
        await enviar(m,ctx,{acao:a,id:p.id,revisao:p.revisao}); await recarregar();
    },classe);
    const modelos=dados.modelos??dados.itens.filter(p=>p.modelo);
    if(m.estado.mestre&&modelos.length) {
        const sec=no('details'); sec.append(no('summary','Regras reutilizáveis ('+modelos.length+')'));
        for(const p of modelos) sec.append(grupo('rpg9-bloco',no('strong',p.titulo),no('p',resumo(p.regra)),
            botao('Reutilizar com nova validação',()=>proporImproviso(m,p.ficha_id,p))));
        painel.append(sec);
    }
    if(!dados.itens.length) painel.append(no('p','Nenhuma proposta nesta cena.'));
    for(const p of [...dados.itens].sort((a,b)=>Number(b.id===prioridade)-Number(a.id===prioridade))) {
        const item=grupo('rpg9-bloco rpg9-pilha',no('strong',p.titulo+' · '+nome(m,p.ficha_id)),no('small',tipos[p.origem]+' · '+estados[p.estado]),no('p',p.descricao));
        if(p.regra) item.append(no('p',resumo(p.regra,p.origem)),no('small','Alvos · '+p.regra.alvos.map(id=>nome(m,id)).join(', ')+
            (p.regra.objeto?' · Resolve '+(m.cena?.estado?.objetos?.find(o=>o.id===p.regra.objeto)?.nome??'objeto da cena'):'')));
        const sugestao=sugestoes(m,p);
        if(sugestao.texto) item.append(no('small','Sugestão · '+sugestao.texto));
        if(p.dirigido) item.append(no('strong',p.dirigido.cancelado?'Teste cancelado':p.dirigido.feito?
            'Teste do jogador · '+p.dirigido.total+' / '+p.dirigido.nd:'Aguarda o teste na Cena'));
        if(p.resultado) item.append(no('strong',p.resultado.sucesso?'Sucesso':'Falha'),
            no('small',p.resultado.teste?'d'+p.resultado.teste.faces+' → '+p.resultado.teste.dado+' · Total '+p.resultado.teste.total+' / '+p.resultado.teste.nd:
                p.resultado.narrativa?'Arbitragem narrativa':''));
        if(m.estado.mestre) {
            const botoes=grupo('rpg9-acoes');
            const aguardando=p.dirigido&&!p.dirigido.feito&&!p.dirigido.cancelado;
            if(p.estado==='proposta'&&p.origem==='acao'&&!p.teste_u08)
                botoes.append(acao(m,'Solicitar teste ao jogador',()=>solicitar(m,p,ctx)));
            if(!aguardando&&['proposta','preparada'].includes(p.estado)) {
                botoes.append(botao(p.estado==='proposta'?'Arbitrar':'Revisar regra',()=>preparar(m,p,ctx)),
                    command(p,'cancelar','Cancelar'));
                if(p.estado==='preparada') botoes.append(no('small','Automação '+(niveis[p.nivel]??p.nivel)),command(p,'executar','Confirmar e executar','rpg9-primario'));
            } else if(p.estado==='executada') {
                botoes.append(botao('Conferir ou corrigir',()=>abrirHistorico(m,'',{recurso:p.id,tipo:'improvisos'})));
                if(!p.modelo) botoes.append(command(p,'salvar','Salvar na cena'));
                if(!p.carta_id) botoes.append(command(p,'carta','Criar carta de regra'));
                if(!p.evento_id) botoes.append(command(p,'evento','Converter em evento'));
                if(p.modelo) botoes.append(botao('Reutilizar',()=>proporImproviso(m,p.ficha_id,p)));
            }
            const fila=m.interfaceCena?.acoesMapa?.fila;
            for(const i of (p.estado==='proposta'||p.estado==='preparada'?fila?.itens??[]:[])) {
                if(i.p.id!==(p.dirigido?.id??p.pendencia) && !(p.regra?.alvos??sugestao.alvos.map(f=>f.id)).includes(i.afetado)) continue;
                botoes.append(botao(i.tipo+' · '+i.alvo,()=>{
                    m.dialogo.close();
                    if(m.interfaceCena.aberto!=='fila') m.interfaceCena.alternar('fila');
                    fila.selecionar(i.chave);
                }));
            }
            if(m.sistema?.abrirFichaDeJogo && p.estado!=='cancelada') for(const id of new Set([p.ficha_id,...(p.regra?.alvos??sugestao.alvos.map(f=>f.id))])) {
                if(!elenco(m).some(f=>f.id===id)) continue;
                botoes.append(botao('Intervir · '+nome(m,id),()=>{
                    m.dialogo.close();
                    m.sistema.abrirFichaDeJogo(m,id,'intervencao');
                }));
            }
            item.append(botoes);
        }
        painel.append(item);
    }
    m.abrirDialogo('Improvisações',painel);
}
