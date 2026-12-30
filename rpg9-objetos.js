import { abrirHistorico } from './rpg9-historico.js?v=3';
import { editorVisual, imagensDaCena, posicionarZona } from "./rpg9-visuais.js?v=2";
import { podeImprovisar, proporImproviso } from "./rpg9-improvisacao.js?v=3";
import { botao, campo, entrada, grupo, no, numero, seletor, seletorAtributo } from './rpg9-ui.js?v=8';
import { editorDeAjustes } from './rpg9-efeitos.js?v=14';
import { editorRecompensas } from './rpg9-inventario.js?v=2';
import { editorSegredo } from './rpg9-segredos.js?v=1';

const tipos = [['porta', 'Porta'], ['bau', 'Baú'], ['armadilha', 'Armadilha']];
const tiposPorId = Object.fromEntries(tipos);
const icones = { porta: '🚪', bau: '🧰', armadilha: '⚠️' };
const contexto = mesa => ({ cena_id: mesa.cenaId, sessao_id: mesa.estado.sessao_ativa_id ?? null });
const porcentagem = valor => entrada('number', valor / 100, { min: 0, max: 100, step: 0.01, required: true });

function estadoObjeto(o) {
    if (o.somente_consulta) return 'Consulta reservada';
    if (o.pendente) return 'Teste no chat';
    if (o.resolvido) return { porta: 'Aberta', bau: 'Aberto', armadilha: 'Desarmada' }[o.tipo];
    return { porta: 'Fechada', bau: 'Fechado', armadilha: 'Armada' }[o.tipo];
}

function editorDesfecho(titulo, dados = {}) {
    const painel = no('details');
    const narrativa = entrada('text', dados.narrativa, { maxLength: 400 });
    const duracao = entrada('number', dados.duracao, { min: 1, max: 9999, placeholder: 'Até encerrar' });
    const ajustes = editorDeAjustes();
    ajustes.preencher(dados.ajustes ?? {});
    painel.append(no('summary', titulo), campo('Texto no chat', narrativa), ajustes.painel, campo('Duração do ajuste em turnos', duracao));
    return { painel, ler: () => ({ narrativa: narrativa.value, duracao: numero(duracao), ajustes: ajustes.ler() }) };
}

function editar(cena, objeto = {}) {
    const mesa = cena.mesa;
    const local = contexto(mesa);
    const id = objeto.id ?? crypto.randomUUID();
    const nome = entrada('text', objeto.nome, { required: true, maxLength: 80 });
    const tipo = seletor(tipos, objeto.tipo);
    const visual = editorVisual(cena,objeto,nome);
    const raio = porcentagem(objeto.raio ?? 1000);
    const modo = seletor([['direta', 'Direta'], ['perto', 'Por aproximação']], objeto.raio ? 'perto' : 'direta');
    function mostrarRaio() { raio.disabled = modo.value === 'direta'; }
    mostrarRaio();
    raio.min = 0.01;
    modo.onchange = mostrarRaio;
    const cartas = mesa.estado.cartas.filter(c => !c.basica && !c.estrutural);
    const solucoes = grupo('rpg9-pilha');
    const linhas = new Map();
    const adicionar = botao('Adicionar solução', () => linha());
    function linha(regra = {}) {
        const titulo = entrada('text', regra.nome, { required: true, maxLength: 80 });
        const carta = seletor([['', 'Nenhuma'], ...cartas.map(c => [c.id, c.nome])], regra.carta_id);
        const atributo = seletorAtributo(regra.atributo ?? '', true);
        const nd = entrada('number', regra.nd ?? 10, { required: true, min: 1, max: 9999 });
        atributo.onchange = () => { nd.disabled = !atributo.value; };
        atributo.onchange();
        const item = grupo('rpg9-bloco', campo('Nome da solução', titulo), campo('Carta ou item exigido', carta),
            grupo('rpg9-grade', campo('Atributo do teste', atributo), campo('ND', nd)),
            botao('Retirar solução', () => { linhas.delete(item); item.remove(); adicionar.disabled = false; }));
        linhas.set(item, () => ({ nome: titulo.value, carta_id: carta.value || null,
            atributo: atributo.value || null, nd: atributo.value ? numero(nd) : null }));
        solucoes.append(item);
        adicionar.disabled = linhas.size >= 12;
    }
    for (const regra of objeto.solucoes ?? [{}]) linha(regra);
    const sucesso = editorDesfecho('Consequência do sucesso', objeto.sucesso);
    const falha = editorDesfecho('Consequência da falha', objeto.falha);
    const recompensas = editorRecompensas(cartas, objeto.itens);
    const segredo = mesa.cenaId && editorSegredo(mesa, cena.segredos?.regra(objeto.id));
    mesa.abrirFormulario(objeto.id ? 'Configurar ' + objeto.nome : 'Novo objeto de cenário', [
        grupo('rpg9-grade',campo('Nome público', nome,'Também aparece no chat.'), campo('Tipo de objeto', tipo)), visual.painel,
        campo('Interação', modo), campo('Alcance (% do mapa)', raio), ...(segredo ? [segredo.painel] : []),
        no('h3', 'Soluções preparadas'), solucoes, adicionar, sucesso.painel, falha.painel,
        no('h3', 'Recompensas ao resolver'), ...recompensas.campos
    ], 'Salvar objeto', async () => {
        if (mesa.cenaId!==local.cena_id || mesa.trocaPendente) throw Error('A cena mudou. Reabra o objeto.');
        await mesa.operar('salvar_objeto', { ...local, id, revisao: objeto.revisao, tipo: tipo.value, nome: nome.value,
            ...visual.ler(), raio: raio.disabled ? 0 : Math.round(numero(raio)*100),
            solucoes: [...linhas.values()].map(ler => ler()), sucesso: sucesso.ler(), falha: falha.ler(), itens: recompensas.ler(),
            segredo: segredo ? segredo.ler() : null });
        await cena.carregar();
    });
}

function atores(cena, objeto) {
    const { estado } = cena.mesa;
    if (estado.pode_agir_cena === false) return [];
    return estado.fichas.filter(f => (f.tipo === 'npc' || (f.tipo === 'jogador' && f.formacao_confirmada))
        && f.na_cena !== false && !f.condicao?.fora && (estado.mestre || f.dono_id === estado.eu)
        && (!objeto.raio || cena.estado?.pinos.some(p => p.id === f.id && Math.hypot(p.x-objeto.x,p.y-objeto.y) <= objeto.raio)));
}

function improvisar(cena, o, ficha, dados) {
    const mesa = cena.mesa;
    const nome = entrada('text', '', { required: true, maxLength: 80, placeholder: 'Ex.: Arrombar a porta' });
    const modo = seletor([['teste', 'Teste no chat'], ['sucesso', 'Confirmar sucesso'], ['falha', 'Confirmar falha']]);
    const atributo = seletorAtributo('F');
    const nd = entrada('number', 10, { required: true, min: 1, max: 9999 });
    const tempo = entrada('number', 0, { required: true, min: 0, max: 9999 });
    modo.onchange = () => { atributo.disabled = nd.disabled = modo.value !== 'teste'; };
    mesa.abrirFormulario('Arbitrar tentativa · ' + o.nome, [no('p', ficha.nome), campo('Ação improvisada', nome),
        campo('Resolução', modo), grupo('rpg9-grade', campo('Atributo', atributo), campo('ND', nd)),
        campo('Minutos no relógio narrativo', tempo, 'O tempo avança quando a tentativa é resolvida, inclusive na falha.')],
    'Confirmar tentativa', async () => {
        await mesa.operar('improvisar_objeto', { ...dados, ficha_id: ficha.id, minutos: numero(tempo),
            desfecho: modo.value, improviso: { nome: nome.value, ...(modo.value === 'teste' && { atributo: atributo.value, nd: numero(nd) }) } });
        await cena.carregar();
    });
}

const rotulo = o => o.visual?.rotulo === 'nenhum' ? 'Examinar local' : o.nome;
const discreto = o => o.visual && o.visual.rotulo !== 'sempre';
const situacao = o => !o.visual || o.pendente || o.somente_consulta ? estadoObjeto(o)
    : o.resolvido ? 'Resolvido' : 'Em observação';

function abrir(cena, o, descricao) {
    if (!o) return;
    const mesa = cena.mesa;
    const dados = { ...contexto(mesa), id:o.id, revisao:o.revisao };
    const painel = grupo('rpg9-pilha u05-consulta');
    const mestre = mesa.estado.mestre;
    if (mestre && mesa.cenaId && mesa.estado.pode_agir_cena!==false) {
        const seg=cena.segredos?.regra?.(o.id);
        const op=grupo('rpg9-acoes',botao('Histórico do objeto',()=>abrirHistorico(mesa,'',{recurso:o.id})));
        if (seg && !seg.grupo) op.append(botao('Revelar ao grupo',()=>cena.segredos.revelar(seg,true)),
            botao('Revelar a um personagem',()=>cena.segredos.revelar(seg,false)));
        if (mesa.sistema?.abrirFluxos) op.append(botao('Eventos da cena',b=>mesa.executar(b,()=>mesa.sistema.abrirFluxos(mesa,{conducao:true,origem:'objeto:'+o.id}))));
        if (o.tipo==='porta' && cena.direcao && mesa.interfaceCena) op.append(botao('Conduzir passagem',()=>{
            mesa.dialogo.close();
            if (mesa.interfaceCena.aberto!=='direcao') mesa.interfaceCena.alternar('direcao');
            cena.direcao.selecionar('navegacao');
        }));
        painel.append(op);
    }
    if (mestre && o.visual?.interno) painel.append(no('small','Só mestre · '+o.visual.interno));
    for (const texto of [descricao,o.visual?.descricao]) if (texto) painel.append(no('p',texto,'rpg9-texto'));
    if (!o.visual || o.resolvido || o.pendente || o.somente_consulta)
        painel.append(no('strong',(!o.visual ? tiposPorId[o.tipo]+' · ' : '')+situacao(o)));
    if (o.ultimo_resultado) painel.append(no('p',o.ultimo_resultado));
    if (o.pendente) painel.append(no('p','Teste aguardando resolução no chat.'));
    const atual = () => cena.estado?.objetos?.find(i=>i.id===o.id);
    const fichas = atores(cena,{raio:0});
    const ativo = mesa.barraCombate?.dataset.ficha ?? cena.selecionado;
    const ficha = seletor([['','Escolha o executor'],...fichas.map(f=>[f.id,f.nome])],
        fichas.some(f=>f.id===ativo) ? ativo : !ativo && fichas.length===1 ? fichas[0].id : '');
    const comandos = grupo('rpg9-pilha');
    let ocupado=false;
    const pronto = () => !mesa.trocaPendente && mesa.cenaId===dados.cena_id &&
        (mesa.estado.sessao_ativa_id??null)===dados.sessao_id && atual()?.revisao===o.revisao &&
        atual()?.somente_consulta===o.somente_consulta;
    let anterior;
    function atualizar() {
        if (!pronto()) {
            if (ocupado) return;
            const aviso = no('p','A interação mudou ou deixou de estar disponível. Consulte a cena novamente.');
            mesa.dialogo.querySelector('h2').textContent='Cena';
            painel.replaceChildren(aviso);
            return;
        }
        if (o.pendente || o.resolvido || o.somente_consulta) return;
        const pessoas=atores(cena,{raio:0});
        const selecionada = pessoas.find(f=>f.id===ficha.value);
        const perto=selecionada && atores(cena,o).some(f=>f.id===selecionada.id);
        const preparo=mesa.interfaceCena?.acoesMapa?.preparo;
        const chave=JSON.stringify([pessoas.map(f=>[f.id,f.nome,f.revisao]),ficha.value,perto,!!preparo,mesa.estado.pode_agir_cena]);
        if (anterior===chave || ocupado) return;
        anterior=chave;
        ficha.replaceChildren(new Option('Escolha o executor',''),...pessoas.map(f=>new Option(f.nome,f.id)));
        ficha.value=selecionada?.id??'';
        comandos.replaceChildren();
        if (preparo) comandos.append(no('small','A carta preparada continua na mão. Esta interação é independente.'));
        if (!selecionada) {
            comandos.append(no('p',pessoas.length?'Selecione quem vai agir.':'Sem participante autorizado nesta cena.'));
            return;
        }
        if (o.raio) comandos.append(no('small',(perto?'Ao alcance':'Aproxime o personagem')+' · raio de '+o.raio/100+'% do mapa.'));
        (o.solucoes??[]).forEach((regra,indice)=>{
            const carta=mesa.estado.cartas.find(c=>c.id===regra.carta_id);
            const texto=[regra.nome,regra.carta_id && 'Requer '+(carta?.nome??'item da solução'),
                regra.atributo && '1d + '+regra.atributo+' ≥ '+regra.nd+' · teste no chat'].filter(Boolean).join(' · ');
            const b=botao(texto,controle=>mesa.executar(controle,async()=>{
                if (ocupado || !pronto() || !atores(cena,o).some(f=>f.id===ficha.value)) throw Error('Confira o executor e reabra a interação.');
                ocupado=true;
                try {
                    await mesa.operar('interagir_objeto',{...dados,ficha_id:ficha.value,solucao:indice});
                    if (painel.isConnected) mesa.dialogo.close();
                    await cena.carregar();
                    const depois=atual();
                    if (depois && depois.revisao!==o.revisao && !depois.somente_consulta)
                        cena.objetos.retorno(depois);
                } finally { ocupado=false; if (painel.isConnected) atualizar(); }
            }),'rpg9-primario');
            b.disabled=!perto;
            comandos.append(b);
        });
        if (mestre) comandos.append(botao('Intervir · '+selecionada.nome,()=>mesa.sistema.abrirFichaDeJogo(mesa,selecionada.id,'intervencao')));
        if (mestre && perto) comandos.append(botao('Arbitrar tentativa',()=>improvisar(cena,o,selecionada,dados)));
        if (podeImprovisar(mesa,selecionada)) comandos.append(botao('Improvisar ação',()=>proporImproviso(mesa,ficha.value,null,null,o.id)));
    }
    if (!o.resolvido && !o.pendente) {
        if (o.somente_consulta) painel.append(no('p','Interação liberada após a revelação ao grupo.'));
        else {
            painel.append(campo('Personagem que interage',ficha),comandos);
            ficha.onchange=atualizar;
        }
        if (mestre && !cena.objetos.novo.disabled) painel.append(botao('Configurar objeto',()=>editar(cena,o)));
    }
    if (cena.segredos && !cena.segredos.painel.hidden) painel.append(grupo('rpg9-acoes',...cena.segredos.acoesDeBusca()));
    if (mesa.atividades && !o.somente_consulta && o.visual?.atividade &&
        (o.visual.atividade!=='recompensas'||o.resolvido)) {
        painel.prepend(mesa.atividades.atalho(o.visual.atividade,()=>{if(pronto()) mesa.atividades.abrir(o.visual.atividade,{objeto:o.id});}));
    }
    mesa.abrirDialogo(rotulo(o),painel);
    cena.objetos.consulta={painel,atualizar};
    atualizar();
}

function diagnostico(o,regras) {
    const estado=regras.some(k=>!k.grupo) ? (regras.some(k=>k.fichas.length)?'Individual':'Secreto')
        : regras.length?'Descoberto':discreto(o)?'Discreto':'Visível';
    return [estado,o.nome,(o.resolvido||o.pendente) && situacao(o)].filter(Boolean).join(' · ');
}

export function objetosDaCena(cena) {
    const m=cena.mesa;
    const novo=botao('Novo objeto de cenário',()=>editar(cena));
    const proximidade=grupo('rpg9-acoes');
    proximidade.setAttribute('aria-live','polite');
    const lista=no('details'), atalhos=grupo('rpg9-acoes');
    lista.append(no('summary','Objetos da cena'),atalhos);
    const painel=grupo('rpg9-pilha',lista,proximidade);
    let versaoLista, exibir=false, contextoAnterior, simular='';
    const botoes=new Map(), raios=new Map(), imagens=imagensDaCena(m);
    const obter=id=>cena.estado?.objetos?.find(o=>o.id===id);
    const mostrar=botao('Regiões',()=>{
        exibir=!simular && !exibir;
        simular='';
        atualizar();
        m.interfaceCena?.fechar?.();
    });
    const previa=seletor([]);
    previa.onchange=()=>{simular=previa.value; exibir=false; atualizar();m.interfaceCena?.fechar?.();};
    const controle=campo('Prévia visual por personagem',previa,'Simulação local das descobertas da ficha. Sua conta continua sendo mestre.');
    painel.prepend(controle);
    const nav=cena.palco.querySelector('.rpg9-cena-navegacao');
    nav.prepend(mostrar);
    const explorar=botao('Explorar',()=>{
        const busca=cena.segredos;
        const menu=grupo('rpg9-pilha u05-consulta');
        if (busca && !busca.painel.hidden) menu.append(grupo('rpg9-acoes',...busca.acoesDeBusca(),botao('Descobertas',()=>busca.descobertas())));
        if (m.estado.mestre && !novo.disabled) menu.append(botao('Novo objeto de cenário',()=>editar(cena)));
        const opcoes=no('details');
        opcoes.append(no('summary','Explorar por lista'));
        const a=grupo('rpg9-acoes');
        opcoes.append(a);menu.append(opcoes);
        m.abrirDialogo('Explorar a cena',menu);
        let ultima;
        const listar=()=>{
            if (ultima===versaoLista) return;
            ultima=versaoLista;
            a.replaceChildren(...(cena.estado?.objetos??[]).map(o=>botao(m.estado.mestre?o.nome:rotulo(o),()=>abrir(cena,obter(o.id)))));
        };
        listar();
        cena.objetos.consulta={painel:menu,atualizar:listar};
    });
    nav.prepend(explorar);
    cena.quadro.addEventListener('click',e=>{
        if (!e.detail || cena.arrasteConcluido || !e.target.closest('[data-pino],[data-objeto]')) return;
        const elementos=new Set(document.elementsFromPoint(e.clientX,e.clientY)
            .map(el=>el.closest('[data-pino],[data-objeto]')).filter(el=>el && cena.quadro.contains(el)));
        if (elementos.size<2 || ![...elementos].some(el=>el.dataset.objeto)) return;
        e.stopImmediatePropagation();
        const escolhas=grupo('rpg9-pilha u05-consulta');
        for (const el of elementos) {
            const o=obter(el.dataset.objeto);
            const p=cena.estado.pinos.find(p=>p.id===el.dataset.pino);
            if (o || p) escolhas.append(botao(o?rotulo(o):p.nome,()=>{
                m.dialogo.close();
                if (el.isConnected && !el.hidden) el.click();
            }));
        }
        m.abrirDialogo('Escolher neste ponto',escolhas);
        cena.objetos.consulta={painel:escolhas,atualizar(){
            if ([...elementos].some(el=>!el.isConnected || el.hidden)) {m.dialogo.close();escolhas.replaceChildren();}
        }};
    },true);
    function atualizar() {
        const objetos=cena.estado?.objetos??[];
        const ids=new Set(objetos.map(o=>o.id));
        if (contextoAnterior!==m.cenaId || !m.estado.mestre) {contextoAnterior=m.cenaId;exibir=false;simular='';}
        const admin=m.estado.mestre && exibir;
        controle.hidden=!m.estado.mestre;
        mostrar.hidden=!m.estado.mestre || !objetos.length;
        mostrar.setAttribute('aria-pressed',String(admin));
        mostrar.textContent=simular?'Sair da prévia':admin?'Ocultar regiões':'Regiões';
        if (m.estado.mestre) {
            const fichas=m.estado.fichas.filter(f=>f.tipo==='jogador' && f.na_cena);
            previa.replaceChildren(new Option('Mestre',''),...fichas.map(f=>new Option(f.nome,f.id)));
            if (!fichas.some(f=>f.id===simular)) simular='';
            previa.value=simular;
        } else previa.replaceChildren();
        const perto=[];
        const pontos=new Map(cena.estado?.exploracao?.pontos.map(p=>[p.objeto_id,p.id]));
        const segredos=new Map(cena.estado?.segredos?.elementos?.map(k=>[k.id,k]));
        for (const o of objetos) {
            const v=o.visual;
            const normal=!v || v.modo==='marcador';
            let b=botoes.get(o.id);
            if (!b || b.dataset.modo!==(v?.modo??'marcador')) {
                b?.remove();
                b=botao('',()=>abrir(cena,obter(o.id)),normal?'rpg9-cena-pino rpg9-objeto-cena':'u05-zona');
                b.dataset.objeto=o.id;
                b.dataset.modo=v?.modo??'marcador';
                b.addEventListener('click',e=>e.stopPropagation());
                if (normal) b.append(no('span','','rpg9-avatar'),no('span','','rpg9-cena-nome'),no('span','','rpg9-cena-nome rpg9-cena-nome-curto'));
                else {
                    if (v.modo==='imagem') {
                        const img=no('img');img.alt='';img.draggable=false;img.hidden=true;
                        img.onload=()=>{img.hidden=false;};
                        img.onerror=()=>{img.hidden=true;};
                        b.append(img);
                    }
                    b.append(no('span','','u05-etiqueta'));
                }
                botoes.set(o.id,b);
                cena.quadro.append(b);
            }
            const regras=[segredos.get(o.id),segredos.get(pontos.get(o.id))].filter(Boolean);
            b.hidden=!!simular && (regras.some(k=>!k.grupo && !k.fichas.includes(simular)) ||
                cena.estado.exploracao?.pontos.some(p=>p.objeto_id===o.id && p.ambiente!==cena.estado.exploracao.atual));
            const texto=admin?diagnostico(o,regras):discreto(o)?'':o.nome+(!v?' · '+situacao(o):'');
            b.setAttribute('aria-label',texto||rotulo(o));
            b.classList.toggle('u05-admin',admin);
            if (normal) {
                b.firstChild.textContent=icones[o.tipo]??'◆';
                b.children[1].textContent=texto;
                b.children[2].textContent=admin?texto:texto?cena.rotulosCurtos?.get(o.id)??o.nome:'';
                b.title=texto;
                cena.posicionar(b,o);
            } else {
                posicionarZona(b,{...v,x:o.x,y:o.y});
                b.querySelector('.u05-etiqueta').textContent=texto;
                if (b.firstChild.tagName==='IMG') b.firstChild.style.objectFit=v.ajustar?'contain':'fill';
            }
            if (admin && o.raio) {
                let raio=raios.get(o.id);
                if (!raio) {raio=grupo('u05-raio');raios.set(o.id,raio);cena.quadro.append(raio);}
                posicionarZona(raio,{x:o.x,y:o.y,altura:o.raio*2,largura:o.raio*2,ordem:0,forma:'elipse'});
            } else {raios.get(o.id)?.remove();raios.delete(o.id);}
            if (!discreto(o) && o.raio && !o.resolvido && !o.pendente && !o.somente_consulta && atores(cena,o).length)
                perto.push(botao('Interagir por proximidade · '+o.nome,()=>abrir(cena,obter(o.id))));
        }
        for (const [id,b] of botoes) if (!ids.has(id)) {
            m.feedback?.limparSelo?.(b);b.remove();botoes.delete(id);raios.get(id)?.remove();raios.delete(id);
        }
        imagens(objetos,botoes);
        proximidade.replaceChildren(...perto);
        proximidade.hidden=!perto.length;
        const versao=JSON.stringify([m.estado.mestre,objetos.map(o=>[o.id,o.revisao,o.somente_consulta,o.nome])]);
        if (versao!==versaoLista) {
            versaoLista=versao;
            atalhos.replaceChildren(...objetos.map(o=>botao(m.estado.mestre?o.nome:rotulo(o),()=>abrir(cena,obter(o.id)))));
        }
        painel.hidden=!objetos.length;
        novo.disabled=!cena.estado || m.estado.cenas?.some(c=>c.id===m.cenaId && c.estado==='encerrada');
        const consulta=cena.objetos?.consulta;
        if (consulta && m.dialogo.open && consulta.painel.isConnected) consulta.atualizar();
        else if (consulta) cena.objetos.consulta=null;
    }
    function retorno(o) {
        const b=botoes.get(o.id);
        if (!b || b.hidden || cena.palco.hidden || cena.quadro.dataset.indicadores==='ocultos') return;
        m.feedback?.mostrar?.(b,[o.pendente?'Teste no chat':o.resolvido?'Resolvido':'Atualizado'],'estado');
    }
    return { painel, novo, mostrar, atualizar, retorno, abrir:(o,d)=>abrir(cena,o,d) };
}
