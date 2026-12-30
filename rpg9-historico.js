import { atributos, botao, campo, entrada, grupo, no, seletor, textoVazio } from './rpg9-ui.js?v=8';
import { horarioNarrativo } from './rpg9-tempo.js?v=1';

const tipos = {
    improvisos:'Improvisações', transferir:'Condições transferidas',
    acoes_cartas:'Ações de cartas', intervencao:'Intervenções', desfazer:'Reversões', redirecionar:'Alvos corrigidos',
    ajustar:'Compensações', encerrar:'Condições encerradas', anotar:'Arbitragens', fichas:'Valores da ficha',
    efeitos:'Efeitos', efeitos_alvos:'Alvos dos efeitos', recuperacoes_condicao:'Recuperações', rolagem:'Dado avulso',
    automacao:'Automação', automacao_fila:'Fila de automação', cartas:'Cartas', vinculos:'Inventário e equipamento',
    recargas_narrativas:'Recargas', elenco:'Elenco e usos', mesas:'Mesa e relógio', cenas:'Cenas e turnos',
    testes:'Testes', testes_direcionados:'Testes dirigidos', objetos_cena:'Objetos', trabalhos:'Trabalhos',
    espolios:'Espólios', arvore_aquisicoes:'Habilidades', comercio_transacoes:'Comércio', diario:'Missões',
    diario_historico:'Progresso da missão', xp_lotes:'Lotes de XP', xp_historico:'Experiência', mundo_historico:'Mundo',
    reputacao_historico:'Reputação', chefes:'Chefes', invocacoes:'Invocações', duplas:'Técnicas combinadas',
    reacoes_elementais:'Reações elementais', propostas_encontros:'Encontros', fluxo_execucoes:'Eventos',
    fluxo_premios:'Recompensas', acampamento_tarefas:'Acampamento'
};
const modos = { transferir:'Corrigir alvo da condição', desfazer:'Desfazer', redirecionar:'Corrigir alvo', ajustar:'Compensar valor',
    encerrar:'Encerrar condição', anotar:'Registrar arbitragem' };
const podeConsultar = m => m.estado.modo==='rpg9' && m.estado.mestre===true && !m.trocaPendente && m.sessaoConsultada===undefined;
const data = em => new Date(em).toLocaleString('pt-BR');
const bloco = (...nos) => grupo('rpg9-bloco rpg9-pilha',...nos);
function expansivel(titulo,...nos) {
    const detalhes = no('details',null,'rpg9-categoria');
    detalhes.append(no('summary',titulo),...nos);
    return detalhes;
}
const bruto = valor => no('pre', JSON.stringify(valor,null,2) ?? 'Sem registro','rpg9-intervencao-dados');
const texto = x => x == null ? '—' : String(x);
function diferencas(h) {
    const linhas = [];
    for (const k of ['FV','FM','FE','pa',...atributos.map(([a])=>a)]) {
        const ler = x => k==='pa'? x?.pa : x?.forcas?.[k]?.atual ?? x?.atuais?.[k] ?? x?.atributos?.[k];
        const a = ler(h.antes), b = ler(h.depois);
        if (a!==b) linhas.push(k.toUpperCase()+' '+texto(a)+' → '+texto(b));
    }
    return linhas.join(' · ');
}

export function abrirHistorico(mesa,fichaId='',contexto=null) {
    if (!podeConsultar(mesa)) return;
    const e=mesa.estado;
    const ctx={cena_id:mesa.cenaId??null,sessao_id:e.sessao_ativa_id??null,cena_acoes:e.cena_acoes,turno:e.turno};
    const nomes = new Map(e.fichas.filter(f=>f.tipo!=='modelo').map(f=>[f.id,f.nome]));
    const presentes = e.fichas.filter(f=>f.na_cena && nomes.has(f.id)).map(f=>[f.id,f.nome]);
    const personagem = seletor([['','Todo o elenco'], ...nomes],fichaId);
    const tipo = seletor([['','Todos os tipos'],...Object.entries(tipos)]);
    const origem = seletor([['','Todas'],['manual','Manual'],['automática','Automática'],['legado','Legado']]);
    const escopo = seletor([['','Cena atual'],['geral','Sem cena · sessão atual']]);
    const inicio = entrada('date'), fim = entrada('date');
    const raiz = grupo('rpg9-pilha rpg9-historico');
    const lista = grupo('rpg9-pilha');
    let geracao = 0;
    const valido = () => podeConsultar(mesa) && mesa.dialogo.open && mesa.dialogo.contains(raiz)
        && e.eu===mesa.estado.eu && ctx.cena_id===(mesa.cenaId??null) && ctx.sessao_id===(mesa.estado.sessao_ativa_id??null);
    const consultar = async dados => {
        if (!valido()) throw Error('Reabra o histórico nesta cena.');
        const r=await mesa.rpc('rpg9_operar',{p_acao:'historico',p_dados:{...ctx,...dados}});
        if (!valido()) throw Error('A cena mudou durante a consulta.');
        return r;
    };
    const acao = (nome,fn,classe) => botao(nome,b=>mesa.executar(b,fn),classe);
    const geral = () => escopo.value==='geral';
    const carregar = acao('Filtrar',()=>{contexto=null;return listar();},'rpg9-primario');
    const filtros = grupo('rpg9-pilha', grupo('rpg9-grade',campo('Personagem',personagem),campo('Operação',tipo),carregar),
        expansivel('Período, origem e contexto',grupo('rpg9-grade',campo('De',inicio),campo('Até',fim),campo('Origem',origem),
            ...(ctx.cena_id?[campo('Contexto',escopo)]:[]))));
    const voltar = botao('Voltar à lista',()=>{ geracao++; raiz.replaceChildren(filtros,lista); mesa.dialogo.scrollTop=0; });
    const contextual=grupo('rpg9-acoes',no('strong',contexto?.evento?'Operações desta mensagem':'Registros deste elemento'),
        botao('Ver todo o histórico',()=>{personagem.value='';carregar.click();}));
    if(contexto) filtros.prepend(contextual);
    const nome = id => nomes.get(id) ?? 'Ficha '+id.slice(0,8);
    const autor = h => h.autor===e.eu?'Mestre':e.jogadores?.find(j=>j.id===h.autor)?.nome ?? h.autor ?? 'Autoria ausente';
    const rotulo = h => '#'+h.id+' · '+(h.titulo===h.tipo.replaceAll('_',' ')?tipos[h.tipo]:h.titulo);
    const quando = h => [data(h.em),h.origem,autor(h),h.turno!=null?'Turno '+h.turno:'',h.minuto!=null?horarioNarrativo(h.minuto):''].filter(Boolean).join(' · ');
    const ver = id => acao('Ver #'+id,()=>detalhe(id));
    const vinculos = itens => expansivel('Operações relacionadas ('+itens.length+')',...itens.map(v=>
        grupo('rpg9-linha',no('small',[v.vinculo,v.titulo,v.motivo].filter(Boolean).join(' · ')),ver(v.id))));
    function periodo(c,proximo=false) {
        if (!c.value) return null;
        const dia=new Date(c.value+'T00:00:00');
        if (proximo) dia.setDate(dia.getDate()+1);
        return dia.toISOString();
    }
    let busca;
    async function listar(cursor=null) {
        const turno=++geracao;
        if (!cursor) {
            if (inicio.value && fim.value && inicio.value>fim.value) throw Error('Confira a ordem das datas.');
            contextual.hidden=!contexto;
            busca={acao:'listar',geral:geral(),tipo:tipo.value||null,ficha:personagem.value||null,
                origem:origem.value||null,inicio:periodo(inicio),fim:periodo(fim,true),...contexto};
        }
        const { itens }=await consultar({...busca,cursor});
        if (turno!==geracao) return;
        if (!cursor) lista.replaceChildren();
        lista.querySelector('[data-mais]')?.remove();
        if (!itens.length) lista.append(textoVazio(contexto?'Sem vínculo registrado nesta cena. Consulte o histórico ou intervenha no personagem.':'Nenhuma operação neste período e contexto.'));
        for (const h of itens.slice(0,25)) {
            const linha=acao(rotulo(h),()=>detalhe(h.id),'rpg9-secundario rpg9-registro');
            linha.append(no('small',[...new Set(h.fichas.map(nome)), h.correcoes?h.correcoes+' correção(ões)':'',h.motivo].filter(Boolean).join(' · ')),
                no('small',quando(h)));
            lista.append(linha);
        }
        if (!cursor && contexto && itens.length<=25) {
            // Nunca escolher automaticamente entre vários ataques ou vários alvos.
            const preferidos=itens.filter(h=>h.tipo==='acoes_cartas'&&h.situacao==='aplicada');
            const condicoes=itens.filter(h=>h.tipo==='efeitos_alvos');
            const principal=preferidos.length?preferidos:condicoes.length?condicoes:itens;
            if(contexto.tipo==='improvisos'&&itens.length) return detalhe(itens[0].id);
            if(principal.length===1) return detalhe(principal[0].id);
        }
        if (itens.length>25) {
            const {id,em}=itens[24];
            const mais=acao('Mais antigas',()=>listar({id,em}));
            mais.dataset.mais=''; lista.append(mais);
        }
    }
    async function detalhe(id) {
        const turno=++geracao;
        const {registro:h,vinculos:itens,bloqueio}=await consultar({acao:'detalhe',id,geral:busca.geral});
        if (turno!==geracao) return;
        const cabecalho=bloco(no('h3',rotulo(h)),no('small',quando(h)),
            no('small',[tipos[h.tipo],h.comando,h.revisao_auto!=null?'Automação r'+h.revisao_auto:''].filter(Boolean).join(' · ')));
        if (h.fichas.length) cabecalho.append(no('strong',[...new Set(h.fichas.map(nome))].join(' · ')));
        if (h.motivo) cabecalho.append(no('p',h.motivo),ver(h.referencia));
        const resumo=diferencas(h);
        if (resumo) cabecalho.append(no('strong',resumo));
        const a=h.depois;
        if (h.tipo==='acoes_cartas' && a) {
            const perda = a.dados?.dano_recebido;
            cabecalho.append(no('p',[a.personagem, a.alvos?.length?'→ '+a.alvos.map(nome).join(', '):'',
                perda!=null?'Dano '+perda+' '+a.consequencia?.reserva_dano:'',a.dados?.faces_dado?'d'+a.dados.faces_dado:'',
                ...Object.entries(a.custo??{}).map(([k,v])=>k+' '+v)].filter(Boolean).join(' · ')),
                expansivel('Rolagem, defesa e consequências',bruto(a.dados),bruto(a.defesa),bruto(a.consequencia)));
        }
        for (const m of a?.mudancas??[]) cabecalho.append(no('p',m.nome+' · '+m.campo+' '+m.antes+' → '+m.depois));
        const objeto=a?.regra?.objeto??(h.tipo==='objetos_cena'?h.recurso:null);
        if(objeto) cabecalho.append(no('small','Objeto · '+(mesa.cena?.estado?.objetos?.find(o=>o.id===objeto)?.nome??'indisponível')));
        const efeito=e.efeitos?.find(x=>x.id===h.recurso);
        if(efeito) cabecalho.append(no('strong',efeito.titulo||'Condição ativa'));
        const extras=grupo('rpg9-acoes');
        for(const link of itens.filter(v=>v.tipo==='efeitos_alvos'&&v.vinculo==='Mesma operação'))
            extras.append(acao('Rever condição #'+link.id,()=>detalhe(link.id)));
        if(mesa.sistema?.abrirFichaDeJogo && !busca.geral && e.pode_agir_cena!==false)
            for(const id of new Set(h.fichas)) if(presentes.some(([i])=>i===id))
                extras.append(botao('Intervir · '+nome(id),()=>{
                    if(!valido()) return;
                    mesa.dialogo.close();
                    mesa.sistema.abrirFichaDeJogo(mesa,id,'intervencao');
                }));
        if(extras.childElementCount) cabecalho.append(extras);
        const registros=expansivel('Antes, depois e contexto',no('h4','Antes'),bruto(h.antes),no('h4','Depois'),bruto(a),
            bruto({sala:h.sala_id,sessao:h.sessao_id,cena:h.cena_id,rodada:h.rodada,autor:h.autor,elemento:h.recurso,grupo:h.grupo}));
        raiz.replaceChildren(voltar,cabecalho);
        if (busca.geral || e.pode_agir_cena===false) raiz.append(textoVazio('Consulta. Abra o contexto de origem para corrigir.'));
        else {
            raiz.append(no('p',bloqueio?'Desfazer bloqueado. '+bloqueio:'Reversão segura disponível para esta reserva.', 'rpg9-suave'));
            const opcoes=[];
            if (!bloqueio) opcoes.push('desfazer');
            if (h.tipo==='acoes_cartas' && a?.situacao==='aplicada' && a.consequencia?.reserva_dano) opcoes.push('redirecionar');
            if ((h.tipo==='efeitos_alvos'&&!h.antes || h.tipo==='intervencao'&&h.comando==='aplicar') &&
                efeito?.ativo && !efeito.instantaneo && efeito.alvos.length===1 && efeito.alvos.some(a=>!a.encerrado&&h.fichas.includes(a.id))) opcoes.push('transferir');
            if (['efeitos','efeitos_alvos'].includes(h.tipo) || a?.efeito?.id || a?.efeito_id) opcoes.push('encerrar');
            opcoes.push('ajustar','anotar');
            const modo=seletor(opcoes.map(k=>[k,modos[k]]));
            const campos=grupo('rpg9-grade');
            function montar() {
                const op=modo.value;
                const inicial=h.tipo==='acoes_cartas'?a?.alvos?.[0]:h.fichas[0];
                const alvo=seletor([['','Selecione…'],...presentes],inicial??'');
                const destino=seletor([['','Selecione…'],...presentes.filter(([id])=>id!==(op==='transferir'?inicial:a?.alvos?.[0]))]);
                const valor=seletor([['FV','FV'],['FM','FM'],['FE','FE'],['PA','PA bruto'],...atributos.map(([k,n])=>[k,n+' atual'])]);
                const delta=entrada('number','',{min:-9999,max:9999,step:1,placeholder:'Ex. −2 ou 3'});
                campos.replaceChildren(campo('Correção',modo));
                if (op==='transferir') campos.append(no('strong','De · '+nome(inicial)));
                if (op==='redirecionar'||op==='transferir') campos.append(campo('Novo alvo',destino));
                if (op==='ajustar'||op==='encerrar') campos.append(campo('Ficha afetada',alvo));
                if (op==='ajustar') campos.append(campo('Valor',valor),campo('Diferença (+/−)',delta));
                campos.append(acao('Ver prévia',async()=>{
                    const dados={acao:'prever',id,modo:op};
                    if (op==='redirecionar'||op==='transferir') {
                        if(op==='transferir') dados.ficha=inicial;
                        if (!destino.value) throw Error('Selecione outro alvo.');
                        dados.destino=destino.value;
                    }
                    if (op==='ajustar'||op==='encerrar') {
                        if(!alvo.value) throw Error('Selecione a ficha afetada.');
                        dados.ficha=alvo.value;
                    }
                    if (op==='ajustar') Object.assign(dados,{campo:valor.value,delta:delta.valueAsNumber});
                    const p=await consultar(dados);
                    if (turno===geracao && op===modo.value) previa(h,p);
                },'rpg9-primario'));
            }
            modo.onchange=montar;
            montar();
            raiz.append(campos);
        }
        raiz.append(vinculos(itens),registros);
        mesa.dialogo.scrollTop=0;
    }
    function previa(h,p) {
        const resumo=bloco(no('h3',modos[p.modo]+' · #'+h.id),no('small',h.titulo+' · '+quando(h)),no('small',[...new Set(h.fichas.map(nome))].join(' · ')));
        const identificacao={desfazer:'Reversão da alteração isolada de reserva.',ajustar:'Compensação parcial. O lançamento original permanece.',
            encerrar:'Encerramento parcial. Ajustes imediatos permanecem.',transferir:'Só muda o vínculo da condição. A duração restante é mantida.',
            redirecionar:'Correção parcial do ataque. Confira as reservas e os efeitos abaixo.'};
        if(identificacao[p.modo]) resumo.append(no('p',identificacao[p.modo]));
        if(h.depois?.regra?.objeto) resumo.append(no('small','Objeto · '+(mesa.cena?.estado?.objetos?.find(o=>o.id===h.depois.regra.objeto)?.nome??'indisponível')));
        for (const m of p.mudancas) resumo.append(no('strong',m.nome+' · '+m.campo+' '+m.antes+' → '+m.depois));
        if (p.dano!=null) resumo.append(no('p','Dano original de '+p.dano+'. Restituição limitada ao máximo da reserva. A rolagem, a defesa e os custos ficam registrados como ocorreram.'));
        if (p.efeito) {
            const x=p.efeito;
            resumo.append(no('p',x.titulo+' · '+x.nome+' → '+(x.destino??'encerrar')+
                (x.passos!=null?' · '+x.passos+' passo(s) restantes':'')+(x.minuto!=null?' · até '+horarioNarrativo(x.minuto):'')),
                expansivel('Modificadores e restrições',bruto(x.ajustes),bruto(x.restricoes)));
        }
        resumo.append(no('small',p.modo==='anotar'?'Somente o motivo será registrado. Nenhum valor será alterado.':
            'Somente as mudanças acima serão aplicadas. Gatilhos, custos, recompensas e eventos não serão repetidos.'));
        if (p.dependencias.length) resumo.append(vinculos(p.dependencias));
        else resumo.append(no('small','Nenhuma relação adicional identificada nesta cena.'));
        const motivo=entrada('textarea','',{minLength:3,maxLength:500,rows:2,placeholder:'Descreva o erro e a decisão da mesa.'});
        const confirmar=acao('Confirmar '+(p.modo==='desfazer'?'reversão':'correção'),async()=>{
            if (motivo.value.trim().length<3) throw Error('Informe o motivo da alteração.');
            if (!valido()) throw Error('Reabra o histórico.');
            const r=await mesa.operar('historico',{...ctx,acao:'confirmar',id:h.id,pedido:p.pedido,motivo:motivo.value.trim()});
            if (!valido()) return;
            geracao++;
            raiz.replaceChildren(no('h3','Registro #'+r.id+' vinculado a #'+h.id),resumo,ver(r.id),
                acao('Atualizar lista',async()=>{raiz.replaceChildren(filtros,lista);await listar();}));
            mesa.dialogo.scrollTop=0;
        },'rpg9-primario');
        raiz.replaceChildren(acao('Voltar à operação',()=>detalhe(h.id)),resumo,campo('Motivo obrigatório',motivo),confirmar);
        mesa.dialogo.scrollTop=0;
    }
    raiz.append(filtros,lista);
    mesa.abrirDialogo('Histórico de operações',raiz);
    if(contexto) mesa.executar(carregar,()=>listar());
    else carregar.click();
}
