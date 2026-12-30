// U07 · Atalhos da Direção. Nenhuma operação é disparada pela montagem da prévia.
import { botao, campo, entrada, grupo, marcar, no, seletor } from './rpg9-ui.js?v=8';
import { horarioNarrativo } from './rpg9-tempo.js?v=1';
import { abrirHistorico } from './rpg9-historico.js?v=3';
import { abrirImprovisacoes } from './rpg9-improvisacao.js?v=3';
import { mostrarOficina } from './rpg9-oficina.js?v=3';
import { nivelVisivel } from './rpg9-automacao.js?v=2';

export const linha = (...itens) => grupo('rpg9-acoes', ...itens);
const pilha = (...itens) => grupo('rpg9-pilha', ...itens);
const nota = t => no('small', t);
const buscar = (lista,id) => lista?.find(v => v.id === id);
const nome = (m,id) => buscar(m.estado.fichas,id)?.nome;
const atual = m => buscar(m.estado.cenas, m.cenaId);
const pode = m => m.estado.mestre && m.estado.modo === 'rpg9' && !m.trocaPendente && m.sessaoConsultada === undefined;
const falaPublica = (m,id) => m.estado.pinos_visiveis?.includes(id) && buscar(m.cena.estado.pinos,id);
const daSessao = (m,c) => c && c.sessao_id === (m.estado.sessao_ativa_id ?? null);
const ativa = m => pode(m) && m.estado.pode_agir_cena !== false && daSessao(m,atual(m)) && atual(m).estado === 'aberta';
export const tarefa = (m,rotulo,agir) => botao(rotulo,b => m.executar(b,agir));
export function dobrar(rotulo,...nos) {
    const d = no('details',null,'u07-detalhe');
    d.append(no('summary',rotulo),pilha(...nos));
    return d;
}

function vigia(m) {
    const { cenaId, sala, estado:{ eu, sessao_ativa_id } } = m;
    return () => {
        if (!pode(m) || sala !== m.sala || m.cenaId !== cenaId || eu !== m.estado.eu ||
            m.estado.sessao_ativa_id !== sessao_ativa_id) throw Error('O contexto mudou. Abra novamente a prévia.');
    };
}

export function politica(m,k) {
    const regra = nivelVisivel(m.estado.automacao?.regras ?? {},m.cenaId,k);
    return ({manual:'Manual',hibrido:'Híbrido',maximo:'Máximo'})[regra] ?? 'Procedimento original';
}

export function narrar(m,voz) {
    if (!ativa(m)) return;
    const conferir = vigia(m), cena = atual(m);
    const a = { ...m.cena.estado.ambientacao };
    // Uma nota, uma opção e uma descrição oculta nunca alimentam o campo público.
    const atores = m.estado.fichas.filter(f=>f.na_cena && f.tipo==='npc' && falaPublica(m,f.id));
    if (voz && !buscar(atores,voz)) return;
    const falante = seletor([['','Narrador'],...atores.map(f=>[f.id,f.nome_mapa || f.nome])],voz ?? '');
    const texto = entrada('textarea','',{rows:4,required:true,maxLength:985});
    const previa = no('p',null,'rpg9-texto u07-publico');
    const compor = () => {
        const npc = buscar(atores,falante.value);
        return '[' + (npc ? npc.nome_mapa || npc.nome : 'Narrador') + '] ' + texto.value.trim();
    };
    const atualizar = () => {
        previa.textContent = compor();
        texto.setCustomValidity(!texto.value.trim() ? 'Escreva a fala.' : compor().length > 1000 ? 'Reduza a fala a 1.000 caracteres com a identificação.' : '');
    };
    const campos = [campo('Falar como',falante,'A autoria continua na conta do mestre.')];
    if (a?.descricao && a.descricao_visivel === true) {
        const usar = () => { texto.value=a.descricao; falante.value=''; atualizar(); };
        campos.push(botao('Usar descrição pública do ambiente',usar));
        if (!voz) usar();
    }
    campos.push(campo('Mensagem pública',texto),no('strong','Todos com acesso ao chat de ' + cena.nome),previa);
    texto.oninput=falante.onchange=atualizar;
    atualizar();
    m.abrirFormulario('Narração pública',campos,'Publicar no chat da cena',async()=>{
        conferir();
        const ambiente=m.cena.estado.ambientacao;
        if (a?.descricao_visivel && (ambiente?.descricao_visivel!==true || a.descricao!==ambiente.descricao))
            throw Error('A descrição mudou. Confira novamente o texto público.');
        const ficha=buscar(m.estado.fichas,falante.value);
        if (!ativa(m) || (falante.value && (!ficha?.na_cena || ficha.tipo!=='npc' || !falaPublica(m,falante.value)
                || (ficha.nome_mapa || ficha.nome)!==falante.selectedOptions[0].text)))
            throw Error('A cena ou o interlocutor mudou.');
        await m.rpc('mesa_enviar_evento',{p_sessao:cena.id,p_tipo:'chat',p_conteudo:compor()});
    });
}

export function tempoRapido(m,minutos,recargas) {
    const conferir = vigia(m), e = m.estado, inicio = e.minuto_narrativo;
    const mudancas = [];
    for (const x of e.efeitos ?? []) {
        const t = x.pendente ? x.ativar_em_minutos : x.ativo ? x.restam_minutos : null;
        if (t != null && t <= minutos) mudancas.push((x.pendente?'Ativação':'Fim')+' · '+(x.texto || x.nome || 'Efeito')+' · '+t+' min');
    }
    for (const x of recargas) if (x.tempo<=minutos) mudancas.push('Recarga · '+x.nome+' · '+x.tempo+' min');
    for (const x of e.direcao ?? []) if (x.prazo != null && x.prazo<=inicio+minutos)
        mudancas.push('Prazo · '+x.nome+' · '+horarioNarrativo(x.prazo));
    m.abrirFormulario('Avançar '+minutos+' min',[
        no('strong',horarioNarrativo(inicio)+' → '+horarioNarrativo(inicio+minutos)),
        nota('Relógio de toda a mesa · '+politica(m,'tempo')+'. Os turnos não avançam.'),
        ...mudancas.map(nota), nota('Estimativa dos prazos conhecidos. Outros gatilhos e encontros podem ocorrer no servidor.')
    ],'Confirmar avanço',()=>{
        conferir();
        if (m.estado.minuto_narrativo!==inicio) throw Error('O relógio mudou. Revise o intervalo.');
        return m.operar('avancar_relogio',{cena_id:m.cenaId ?? null,sessao_id:e.sessao_ativa_id ?? null,
            minuto:inicio,quantidade:minutos,unidade:'minutos'});
    });
}

export function dialogar(d,id) {
    const { mesa:m, cena } = d;
    if (!pode(m)) return;
    cena.fecharOpcoesAvatar?.();
    if (m.interfaceCena && m.interfaceCena.aberto!=='direcao') m.interfaceCena.alternar('direcao');
    d.selecionar('eventos');
    const item = [...cena.dialogos.painel.querySelectorAll('[data-dialogo]')].find(a=>a.dataset.dialogo===id);
    if (item) {
        item.open=true;
        item.querySelector('summary').focus({preventScroll:true});
        item.scrollIntoView({block:'nearest'});
    }
}

export function opcoesNpc(d,f) {
    const { mesa:m,cena }=d;
    if (!pode(m) || f?.tipo!=='npc' || !f.na_cena) return [];
    const falas = (cena.estado?.dialogos ?? []).filter(a=>a.npc_id===f.id && a.estado!=='arquivado');
    const controles = falas.map(a=>botao('Diálogo · '+a.interlocutor+(falas.length>1?' · '+a.enunciado.slice(0,36):''),()=>dialogar(d,a.id)));
    if (!ativa(m)) return controles;
    const agir = botao('Agir como '+(f.nome_mapa || f.nome),()=>{
        if (!ativa(m) || !buscar(m.estado.fichas,f.id)?.na_cena) return;
        const preparo=m.interfaceCena?.acoesMapa.preparo;
        if (preparo && preparo.executor!==f.id) {
            m.informar('Conclua ou cancele a ação preparada antes de trocar o executor.');
            return;
        }
        if (m.sistema.atualizarBarra(m,f.id)) {
            cena.selecionar(f.id);
            cena.fecharOpcoesAvatar();
            m.interfaceCena?.minimizarFicha();
            m.interfaceCena?.fechar();
            if (m.interfaceCena?.ampliada) m.barraCombate.classList.add('mao-ampliada');
            m.mao?.escolher?.focus({preventScroll:true});
        }
    },'rpg9-primario');
    controles.unshift(agir);
    if (falaPublica(m,f.id)) controles.push(botao('Falar no chat',()=>{cena.fecharOpcoesAvatar();narrar(m,f.id);}));
    const chefe=m.estado.chefes?.find(h=>h.ficha_id===f.id);
    if (chefe && cena.abrirChefes) controles.push(botao('Fases · '+chefe.atual,()=>{
        cena.fecharOpcoesAvatar();
        cena.abrirChefes();
    }));
    if (cena.abrirInvocacoes && m.estado.invocacoes?.ativas?.some(a=>a.ficha_id===f.id))
        controles.push(botao('Controle da invocação',()=>{cena.fecharOpcoesAvatar();cena.abrirInvocacoes();}));
    if (f.comportamento?.ativo) controles.push(botao('Comportamento',()=>{
        cena.fecharOpcoesAvatar();
        if (m.interfaceCena && m.interfaceCena.aberto!=='direcao') m.interfaceCena.alternar('direcao');
        d.selecionar('elenco');
        const el=cena.npcs.elemento, s=el.querySelector('select');
        const detalhe=el.closest('details');
        if (detalhe) detalhe.open=true;
        if (s && s.value!==f.id) {s.value=f.id; s.dispatchEvent(new Event('change'));}
        el.querySelector('select')?.focus();
    }));
    return controles;
}

export function abrirOficina(m) {m.abrirDialogo('Oficina',mostrarOficina(m));}

const rotulos = {
    improviso:'Arbitrar improvisação',encontro:'Conferir encontro',fluxo:'Acompanhar evento',
    comercio:'Autorizar negociação',recompensa:'Entregar recompensa da campanha',
    oficina:'Consultar oficina',acampamento:'Consultar acampamento'
};
const prazo = x => x.prazo!=null && x.estado!=='pronto';
export function referencias(m) {
    return (m.estado.direcao ?? []).filter(x=>rotulos[x.tipo] && !prazo(x));
}
export function encaminhar(d,x) {
    const m=d.mesa;
    const destinos = {
        improviso:()=>abrirImprovisacoes(m,x.id),
        encontro:()=>m.encontros.abrir(true,x.id),
        fluxo:()=>m.sistema.abrirFluxos(m,{conducao:true,execucao:x.id}),
        comercio:()=>m.sistema.abrirComercio(m,null,x.id),
        recompensa:async()=>{
            d.selecionar('missoes');
            await m.diario.carregamento;
            if (!pode(m) || !d.corpo.contains(m.diario.painel)) return;
            const item=[...m.diario.painel.querySelectorAll('[data-entrada]')].find(i=>i.dataset.entrada===x.id);
            if (item) {item.open=true;item.querySelector('summary').focus();}
        },
        oficina:()=>abrirOficina(m),
        acampamento:()=>m.sistema.abrirAcampamento(m)
    };
    const abrir=tarefa(m,[rotulos[x.tipo],x.nome,nome(m,x.ficha),prazo(x)&&horarioNarrativo(x.prazo)].filter(Boolean).join(' · '),destinos[x.tipo]);
    if(x.tipo==='fluxo') return linha(abrir,botao('Histórico do evento',()=>abrirHistorico(m,'',{recurso:x.id})));
    return abrir;
}

export function filaDirecao(d) {
    const m=d.mesa,e=m.estado,fila=m.interfaceCena?.acoesMapa.fila;
    const mestre=[], jogadores=[], sistema=[];

    for (const i of fila?.itens ?? []) {
        const f=buscar(e.fichas,i.afetado);
        const quem = f?.tipo==='jogador' && f.dono_id!==e.eu && i.origem!=='acao' ? jogadores : mestre;
        quem.push(botao([i.tipo,nome(m,i.executor),i.alvo,i.nome].filter(Boolean).join(' · '),()=>{
            fila.selecionar(i.chave);
            m.interfaceCena.alternar('fila');
        }));
    }
    for (const a of d.cena.estado?.dialogos ?? []) if (['teste','proposta','aberto'].includes(a.estado)) {
        const revisar=a.estado==='proposta';
        (revisar || a.teste?.pode_rolar ? mestre : jogadores).push(botao([revisar?'Arbitrar resposta':a.estado==='teste'?'Teste social':'Responder',a.interlocutor,a.personagem].filter(Boolean).join(' · '),()=>dialogar(d,a.id)));
    }
    for (const h of e.investigacao?.investigacoes ?? []) {
        if (h.estado==='proposta') mestre.push(botao('Arbitrar investigação · '+h.personagem,()=>{
            const s=d.cena.segredos;
            s.arbitrar(h,s.estado.elementos);
        }));
    }
    for (const x of referencias(m)) (x.tipo==='fluxo' && x.estado==='aberta'?jogadores:mestre).push(encaminhar(d,x));
    for (const q of e.automacao?.fila ?? []) mestre.push(botao('Revisar · '+q.titulo,()=>{
        d.selecionar('automacao');
        const bloco=[...d.corpo.querySelectorAll('[data-decisao]')].find(n=>n.dataset.decisao===q.id);
        if (bloco?.querySelector('details')) bloco.querySelector('details').open=true;
        bloco?.querySelector('button')?.focus();
    }));
    for (const x of (e.direcao ?? []).filter(prazo)) sistema.push(encaminhar(d,x));
    const pedidos=pilha();
    for (const [titulo,itens] of [['Mestre',mestre],['Aguardando resposta',jogadores],['Sistema · prazos do relógio',sistema]]) {
        if (itens.length) pedidos.append(no('strong',titulo),...itens);
    }
    return pedidos;
}

// Destino consultado sem mudar o contexto do chat, mapa, mão ou sessão.
async function espiar(m,destino) {
    const conferir=vigia(m);
    const dados=await m.banco.rpc('rpg9_na_cena',{p_sala:m.sala,p_cena:destino.id,p_pedido:'rpg9_cena',p_dados:{}});
    conferir();
    if (dados.error || !dados.data) throw Error('Não foi possível consultar o destino.');
    const {fundo,ambientacao:a}=dados.data;
    const corpo=pilha(nota('Só o mestre está consultando. Ninguém será transferido.'),
        no('p',a?.descricao || 'Sem descrição preparada.','rpg9-texto'));
    if (a?.descricao && !a.descricao_visivel) corpo.prepend(nota('Descrição reservada ao mestre'));
    if (fundo) {
        const img=no('img',null,'u07-destino');
        img.alt='Prévia de '+destino.nome;
        corpo.prepend(img);
        m.midias.carregar(fundo).then(url=>{if(img.isConnected && pode(m)) img.src=url;},()=>img.remove());
    }
    m.abrirDialogo(destino.nome,corpo);
}

function transferir(m,de,para) {
    const conferir=vigia(m);
    const fichas=m.estado.fichas.filter(f=>f.tipo!=='modelo' && de.fichas.includes(f.id)
        && !m.estado.invocacoes?.ativas?.some(a=>a.ficha_id===f.id));
    const lista=no('fieldset',null,'rpg9-fichas-destino');
    lista.append(no('legend','Quem vai para '+para.nome+'?'),...fichas.map(f=>marcar(f.nome,f.id,false)));
    const checks=[...lista.querySelectorAll('input')];
    const ler=()=>checks.filter(i=>i.checked).map(i=>i.value);
    const previa=no('p',null,'rpg9-texto');
    previa.setAttribute('role','status');
    const mostrar=()=>{
        const ids=ler(), resumir=a=>a.map(id=>nome(m,id)||'Participante vinculado').join(', ')||'ninguém';
        previa.textContent='Transferir · '+resumir(ids)+'\nPermanecem em '+de.nome+' · '+resumir(de.fichas.filter(id=>!ids.includes(id)));
    };
    lista.onchange=mostrar;
    mostrar();
    const todos=botao('Selecionar jogadores',()=>{for(const i of checks) i.checked=buscar(fichas,i.value)?.tipo==='jogador';mostrar();});
    m.abrirFormulario('Transferir · '+de.nome+' → '+para.nome,[
        nota('Altera os dois elencos. Sem avanço de tempo ou viagem. A visão do mestre permanece na origem.'),
        todos,lista,previa
    ],'Confirmar transferência',async()=>{
        conferir();
        const ids=ler();
        if (!ids.length) throw Error('Escolha quem deve mudar de cena.');
        await m.operar('editar_cena',{id:para.id,revisao:para.revisao,nome:para.nome,estado:'aberta',
            fichas:[...new Set([...para.fichas,...ids])],mover_de:de.id,revisao_origem:de.revisao,mover_fichas:ids});
    });
}

function liberar(m,c) {
    const conferir=vigia(m), fichas=c.fichas ?? [];
    const ocupadas=new Map();
    for (const outra of m.estado.cenas.filter(a=>daSessao(m,a)&&a.estado==='aberta'))
        for (const id of outra.fichas ?? []) ocupadas.set(id,outra.nome);
    const ficam=fichas.filter(id=>ocupadas.has(id));
    const entram=fichas.filter(id=>!ocupadas.has(id));
    m.abrirFormulario('Liberar '+c.nome,[
        no('strong','A cena ficará aberta para consulta. Sem avanço de tempo.'),
        no('p','Participam · '+(entram.map(id=>nome(m,id)).join(', ')||'ninguém')),
        ...ficam.map(id=>nota((nome(m,id) || 'Participante')+' permanece em '+ocupadas.get(id)+'. Use Transferir na origem.'))
    ],'Confirmar liberação',async()=>{
        conferir();
        await m.operar('editar_cena',{id:c.id,nome:c.nome,revisao:c.revisao,estado:'aberta',fichas:entram});
        if (m.cenaId===c.id) await m.cena.carregar();
    });
}

export function navegar(d) {
    const m=d.mesa, de=atual(m);
    const cenas=(m.estado.cenas ?? []).filter(c=>daSessao(m,c) && c.estado!=='encerrada');
    if (!cenas.length) return;
    const destino=seletor(cenas.map(c=>[c.id,c.nome+(c.estado==='preparada'?' · preparada':' · aberta')]),buscar(cenas,d.destino)?.id ?? de?.id ?? cenas[0].id);
    const comandos=linha();
    const mostrar=()=>{
        const c=buscar(cenas,destino.value);
        comandos.replaceChildren();
        if (!c) return;
        if (de!==c) comandos.append(tarefa(m,'Prévia do destino',()=>espiar(m,c)),botao('Ver como mestre',()=>m.trocarCena(c.id)));
        if (c.estado==='preparada') comandos.append(botao('Liberar cena',()=>liberar(m,c)));
        else if (ativa(m) && de!==c) comandos.append(botao('Transferir participantes',()=>transferir(m,de,c),'rpg9-primario'));
    };
    destino.onchange=()=>{ d.destino=destino.value; mostrar(); };
    mostrar();
    d.corpo.append(campo('Destino',destino,'Consultar ou ver outra cena mantém os participantes onde estão.'),comandos);
}
