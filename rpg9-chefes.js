import { atributos, botao, campo, entrada, grupo, marcar, no, seletor } from './rpg9-ui.js?v=8';

const eventos = [
    ['acao_aplicada','Ação do chefe confirmada'], ['acao_recebida','Ação recebida confirmada'],
    ['teste_sucesso','Teste confirmado: sucesso'], ['teste_falha','Teste confirmado: falha'],
    ['acertar','Acertar'], ['errar','Errar'], ['receber_dano','Receber dano'],
    ['defender','Defender'], ['avancar_turno','Avançar turno']
];
const cores = [['neutra','Neutra'],['ouro','Dourada'],['vermelho','Vermelha'],
    ['azul','Azul'],['roxo','Roxa'],['verde','Verde']];
const vazio = () => ({ nome:'', visual:'', cor:'neutra', publica:false, gatilhos:[], cartas:[], bonus:{}, sugestoes:[] });

export function faseVisivel(mesa, id) {
    const b = mesa.estado.chefes?.find(h => h.ficha_id === id);
    if (!b) return null;
    return mesa.estado.mestre ? b.fases?.[b.atual-1] : { nome:b.fase, visual:b.visual, cor:b.cor };
}

export function seloFase(mesa, id) {
    const fase = faseVisivel(mesa,id);
    if (!fase) return null;
    const selo = no('span', fase.nome, 'rpg9-chefe-fase');
    selo.dataset.cor = fase.cor;
    selo.title = fase.visual || fase.nome;
    return selo;
}

function comando(mesa, ficha, estado, op, dados) {
    const cena = mesa.cenaId, sessao = mesa.estado.sessao_ativa_id;
    return async () => {
        if (!cena || mesa.trocaPendente || cena!==mesa.cenaId || sessao!==mesa.estado.sessao_ativa_id)
            throw Error('A cena mudou. Reabra Chefes.');
        await mesa.rpc('rpg9_chefe',{ op, ficha_id:ficha.id, revisao:estado?.revisao ?? 0, sessao_id:sessao, ...dados() });
        mesa.dialogo.close();
        await mesa.atualizar();
    };
}

export function editarFases(mesa, ficha, estado, salvar) {
    const e = mesa.estado;
    const reservaveis = e.cartas.filter(c => ficha.mao?.includes(c.id) && !c.basica && c.tipo!=='Proteção'
        && !c.uso?.empunhar && !c.uso?.local_equipamento && !c.efeito_equipado && !ficha.estoque?.[c.id]?.empunhada);
    // Uma carta já configurada pode estar no Monte após uso; conserve a seleção.
    for (const p of estado?.fases ?? []) for (const id of p.cartas) {
        const c=e.cartas.find(k=>k.id===id);
        if (c && !reservaveis.some(k=>k.id===id)) reservaveis.push(c);
    }
    const opcoes = e.cartas.filter(c => [...(ficha.mao??[]),...(ficha.monte??[]),...(ficha.acoes_basicas??[])].includes(c.id));
    for (const m of e.estruturas ?? []) if ([ficha.raca_id,ficha.arquetipo_id,...(ficha.modelos_adquiridos ?? [])].includes(m.id)) opcoes.push(...m.habilidades);
    const lista = grupo('rpg9-pilha');
    const linhas = [];
    function escolhas(cartas, ids, texto) {
        const itens = cartas.map(c => marcar(c.nome,c.id,ids.includes(c.id)));
        const detalhe=no('details',null,'rpg9-bloco');
        detalhe.append(no('summary',texto), ...(itens.length?itens:[no('small','Nenhuma carta compatível.')]));
        return { detalhe, ler:() => itens.filter(i=>i.querySelector('input').checked).map(i=>i.querySelector('input').value) };
    }
    function atualizar() {
        linhas.forEach((l,i)=>{
            l.titulo.textContent='Fase '+(i+1);
            l.gatilhos.hidden=i===0;
            l.subir.disabled=i===0;
            l.descer.disabled=i===linhas.length-1;
            l.remover.disabled=linhas.length<=2;
            lista.append(l.elemento);
        });
    }
    function adicionar(p=vazio()) {
        const nome=entrada('text',p.nome,{required:true,maxLength:60});
        const visual=entrada('text',p.visual,{maxLength:180});
        const cor=seletor(cores,p.cor);
        const publica=marcar('Mostrar nome, cor e descrição da fase ao grupo (se o pino estiver visível)','',p.publica);
        const gList=grupo('rpg9-pilha');
        const gatilhos=[];
        function gatilho(g={tipo:'reserva',reserva:'FV',limiar:5}) {
            const tipo=seletor([['reserva','Queda de reserva'],['evento','Evento confirmado']],g.tipo);
            const reserva=seletor(['FV','FM','FE'].map(r=>[r,r]),g.reserva);
            const limiar=entrada('number',g.limiar??5,{required:true,min:-9999999,max:9999999,step:1});
            const evento=seletor(eventos,g.evento);
            const r=grupo('rpg9-grade',campo('Reserva',reserva),campo('Até (inclusive)',limiar));
            const ev=campo('Evento',evento);
            const linha=grupo('rpg9-bloco',campo('Gatilho',tipo),r,ev,botao('Remover gatilho',()=>{
                gatilhos.splice(gatilhos.indexOf(ler),1); linha.remove();
            }));
            const mostrar=()=>{r.hidden=tipo.value!=='reserva'; ev.hidden=!r.hidden;};
            tipo.onchange=mostrar; mostrar();
            const ler=()=> tipo.value==='reserva'
                ? {tipo:tipo.value,reserva:reserva.value,limiar:limiar.valueAsNumber}
                : {tipo:tipo.value,evento:evento.value};
            gatilhos.push(ler);gList.append(linha);
        }
        for (const g of p.gatilhos) gatilho(g);
        const gs=grupo('rpg9-pilha',no('small','Qualquer gatilho satisfeito permite entrar nesta fase. Sem gatilhos: apenas mudança manual.'),gList,
            botao('Adicionar gatilho',()=>{if(gatilhos.length<8) gatilho();}));
        const cs=escolhas(reservaveis,p.cartas,'Cartas liberadas a partir desta fase');
        const ss=escolhas(opcoes,p.sugestoes,'Ações sugeridas nesta fase');
        const valores=atributos.map(([k,n])=>[k,entrada('number',p.bonus[k]??0,{min:-9999,max:9999,step:1})]);
        const bonus=no('details',null,'rpg9-bloco');
        bonus.append(no('summary','Bônus e redutores efetivos de atributos'),
            grupo('rpg9-grade',...valores.map(([k,v])=>campo(k,v))));
        const titulo=no('h3');
        const l={titulo,gatilhos:gs,ler:i=>({
            nome:nome.value.trim(),visual:visual.value.trim(),cor:cor.value,publica:publica.querySelector('input').checked,
            gatilhos:i===0?[]:gatilhos.map(f=>f()),cartas:cs.ler(),sugestoes:ss.ler(),
            bonus:Object.fromEntries(valores.filter(([,v])=>v.valueAsNumber!==0&&Number.isFinite(v.valueAsNumber)).map(([k,v])=>[k,v.valueAsNumber]))
        })};
        const mover=d=>{const i=linhas.indexOf(l); [linhas[i],linhas[i+d]]=[linhas[i+d],linhas[i]]; atualizar();};
        l.subir=botao('Subir',()=>mover(-1));l.descer=botao('Descer',()=>mover(1));
        l.remover=botao('Remover fase',()=>{linhas.splice(linhas.indexOf(l),1);l.elemento.remove();atualizar();});
        l.elemento=grupo('rpg9-bloco',grupo('rpg9-linha',titulo,grupo('rpg9-acoes',l.subir,l.descer,l.remover)),
            campo('Nome',nome),campo('Apresentação visual (descrição breve)',visual),campo('Cor do indicador',cor),publica,gs,cs,bonus,ss);
        linhas.push(l);atualizar();
    }
    for (const p of estado?.fases ?? [vazio(),vazio(),vazio()]) adicionar(p);
    const painel=grupo('rpg9-pilha',no('p','Prepare as cartas comuns na Mão antes de configurar. As cartas das fases futuras ficam indisponíveis; bônus e sugestões são substituídos a cada fase. A primeira fase começa imediatamente.'),
        lista,botao('Adicionar fase',()=>{if(linhas.length<12) adicionar();}));
    mesa.abrirFormulario('Fases · '+ficha.nome,[painel],'Salvar fases',salvar?()=>salvar({fases:linhas.map((l,i)=>l.ler(i))}):comando(mesa,ficha,estado,'salvar',()=>({fases:linhas.map((l,i)=>l.ler(i))})));
}

function abrir(mesa) {
    const e=mesa.estado;
    const painel=grupo('rpg9-pilha');
    const atualizar=()=>mesa.dialogo.close();
    painel.dataset.rpg9Ficha='';
    painel.addEventListener('mesa:estado',atualizar,{once:true});
    const chefes=e.chefes??[];
    for (const h of chefes) {
        const fase=faseVisivel(mesa,h.ficha_id);
        const linha=grupo('rpg9-bloco',no('strong',h.nome),seloFase(mesa,h.ficha_id),
            ...(fase.visual?[no('p',fase.visual)]:[]),
            botao('Abrir ficha',()=>{mesa.dialogo.close();mesa.sistema.abrirFichaDeJogo(mesa,h.ficha_id,'cartas');}));
        if(e.mestre){
            const ficha=e.fichas.find(f=>f.id===h.ficha_id);
            if(!ficha) continue;
            linha.append(no('small','Fase '+h.atual+' de '+h.fases.length+' · Automação '+(h.automatica?'ativada':'desativada')),
                grupo('rpg9-acoes',botao('Editar fases',()=>editarFases(mesa,ficha,h)),
                    botao(h.automatica?'Desativar automação':'Ativar automação', b=>mesa.executar(b,comando(mesa,ficha,h,'automacao',()=>({automatica:!h.automatica}))))));
            const destino=seletor(h.fases.map((p,i)=>[String(i+1),(i+1)+' · '+p.nome]),String(h.atual));
            linha.append(campo('Fase de destino',destino),grupo('rpg9-acoes',
                botao('Mudar fase',b=>mesa.executar(b,comando(mesa,ficha,h,'mudar',()=>({fase:Number(destino.value)})))),
                botao('Corrigir transição',()=>mesa.abrirDialogo('Corrigir · '+h.nome,grupo('rpg9-pilha',
                    no('p','A correção substitui bônus e sugestões, reavalia a disponibilidade de cartas e desativa a automação. Não estorna ações ou custos anteriores.'),
                    botao('Confirmar correção',b=>mesa.executar(b,comando(mesa,ficha,h,'corrigir',()=>({fase:Number(destino.value)})))))))));
            const hist=no('details',null,'rpg9-bloco');
            hist.append(no('summary','Histórico das fases'),...h.historico.map(x=>no('p',
                (x.anterior??'—')+' → '+x.atual+' · '+x.motivo+' · '+new Date(x.criado_em).toLocaleString('pt-BR'))));
            linha.append(hist);
        }
        painel.append(linha);
    }
    if(e.mestre){
        const npcs=e.fichas.filter(f=>f.tipo==='npc'&&f.na_cena&&!chefes.some(h=>h.ficha_id===f.id)
            && !e.invocacoes?.ativas.some(i=>i.ficha_id===f.id));
        if(npcs.length){
            const escolha=seletor(npcs.map(f=>[f.id,f.nome]));
            painel.append(campo('NPC da cena',escolha),botao('Configurar chefe',()=>editarFases(mesa,npcs.find(f=>f.id===escolha.value))));
        }
    }
    mesa.abrirDialogo('Chefes · Fases de combate',painel);
}

export function montarChefes(cena) {
    const mesa=cena.mesa;
    cena.abrirChefes=()=>abrir(mesa);
    const atalho=botao('Chefes',cena.abrirChefes);
    cena.palco.before(atalho);
    return ()=>{
        const e=mesa.estado,n=e.chefes?.length??0;
        atalho.hidden=!mesa.cenaId||!e.chefes||(!e.mestre&&!n)||e.pode_agir_cena===false;
        atalho.textContent='Chefes'+(n?' · '+n:'');
        for(const [id,pino] of cena.botoes){
            const antigo=pino.querySelector('.rpg9-chefe-fase');
            const selo=seloFase(mesa,id);
            if(antigo) antigo.remove();
            if(selo) pino.append(selo);
        }
    };
}

