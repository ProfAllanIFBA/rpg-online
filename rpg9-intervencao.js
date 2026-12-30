import { abrirHistorico } from './rpg9-historico.js?v=3';
import { atributos, reservas, botao, campo, entrada, grupo, marcar, no, numero, seletor, seletorAtributo, textoVazio } from './rpg9-ui.js?v=8';
import { editorDeAjustes, nomeDoEfeito, resumoDosAjustes } from './rpg9-efeitos.js?v=14';
import { condicoesNaFicha, editorRestricoes, resumoRestricoes } from './rpg9-condicoes.js?v=8';
import { editorDesfecho } from './rpg9-consequencias.js?v=12';
import { seletoresEstruturais } from './rpg9-estruturas.js?v=28';
import { abrirTesteDirecionado } from './rpg9-testes-direcionados.js?v=19';
import { abrirArvore } from './rpg9-arvores.js?v=4';

export function podeIntervir(mesa, ficha) {
    const e = mesa.estado;
    return e.modo === 'rpg9' && e.mestre && ficha?.na_cena && ficha.tipo !== 'modelo'
        && e.pode_agir_cena !== false && !mesa.trocaPendente && mesa.sessaoConsultada === undefined;
}

export function pedidoIntervencao(mesa, ficha, operacao, pedido = crypto.randomUUID()) {
    const ctx = { pedido, operacao, ficha_id: ficha.id, revisao: ficha.revisao,
        cena_id: mesa.cenaId ?? null, sessao_id: mesa.estado.sessao_ativa_id ?? null, cena_acoes:mesa.estado.cena_acoes, turno: mesa.estado.turno };
    return async dados => {
        if (!podeIntervir(mesa, mesa.estado.fichas.find(f => f.id === ficha.id)) ||
            (mesa.cenaId ?? null) !== ctx.cena_id || (mesa.estado.sessao_ativa_id ?? null) !== ctx.sessao_id)
            throw new Error('A cena, a sessão ou sua autorização mudou.');
        const res = await mesa.operar('intervencao_rapida', { ...ctx, dados });
        if (operacao === 'aplicar' && !res.aplicado) mesa.informar('O efeito não foi aplicado; confira as proteções do alvo.');
        else if (operacao!=='historico'&&!res.evento) mesa.informar('Intervenção registrada.');
        return res;
    };
}

function valores(mesa, ficha, tipo) {
    const reserva = tipo === 'reservas';
    const base = tipo === 'atributos';
    const campos = reserva ? [...reservas.map(([id, nome]) => [id, nome, ficha.forcas[id]?.atual]), ['PA','PA bruto',ficha.pa]]
        : atributos.map(([id,nome]) => [id,nome,base ? ficha.atributos[id] : ficha.atuais[id] ?? ficha.atributos[id]]);
    const controles = campos.map(([id,nome,valor])=>{
        const input=entrada('number',valor,{step:1,...(!reserva && {min:-9999,max:9999}),placeholder:'Sem valor'});
        input.setAttribute('aria-label',nome+' · '+id);
        const linha=grupo('u08-passo');
        const passo=delta=>{
            const b=botao(delta>0?'+1':'−1',()=>{
                input.value=(input.valueAsNumber||0)+delta;
                input.dispatchEvent(new Event('input',{bubbles:true}));
            });
            b.setAttribute('aria-label',(delta>0?'Aumentar ':'Diminuir ')+id);
            return b;
        };
        linha.append(passo(-1),input,passo(1));
        return [id,grupo('rpg9-campo',no('span',nome+' · '+id),linha),valor];
    });
    const enviar = pedidoIntervencao(mesa,ficha,'valores');
    mesa.abrirFormulario((reserva?'Reservas e PA':base?'Atributos Base':'Atributos atuais')+' · '+ficha.nome,[
        no('small',reserva?'PA bruto antes de descontar reservas de proteção. Ajuste manual, sem reiniciar os contadores de uso.'
            :base?'Modificar a Base recalcula os máximos conforme as regras da ficha. Não é compra de evolução.'
                :'Ajustes temporários de efeito continuam incidindo sobre o valor Atual.'),
        grupo('rpg9-grade',...controles.map(([,c])=>c))
    ],'Registrar ajuste',()=>{
        const alterados=Object.fromEntries(controles.flatMap(([id,c,antes])=>{
            const valor=numero(c.querySelector('input'));
            if (valor===antes) return [];
            if (reserva && valor==null) throw new Error('Informe um número inteiro para a reserva.');
            return [[id,valor]];
        }));
        if (!Object.keys(alterados).length) throw new Error('Nenhum valor alterado.');
        if (reserva) { const {PA,...forcas}=alterados; return enviar({...(PA!=null&&{pa:PA}),...(Object.keys(forcas).length&&{forcas})}); }
        return enviar({[base?'atributos':'atuais']:alterados});
    });
}

function modelosDeEfeito(e) {
    const modelos=[{nome:'Efeito livre',efeito:{}},{nome:'Cegueira · arbitrada',efeito:{titulo:'Cegueira'}}];
    for (const c of [...e.cartas,...(e.estruturas??[]).flatMap(m=>m.habilidades??[])]) {
        const cons=c.uso?.consequencia;
        if (!cons) {
            if (/condi[cç][aã]o/i.test(c.tipo??'')) modelos.push({nome:c.nome+' · arbitrar regra',carta:c,efeito:{titulo:c.nome,texto:c.texto}});
            continue;
        }
        const {titulo,texto,duracao,duracao_unidade,latencia,ajustes,restricoes,etiquetas,publico,remover_condicao}=cons;
        if (titulo || ajustes || restricoes || remover_condicao)
            modelos.push({nome:c.nome+' · consequência',carta:c,efeito:{titulo:titulo||c.nome,texto,duracao,duracao_unidade,latencia,ajustes,restricoes,etiquetas,publico,remover_condicao}});
        for (const [i,r] of (cons.independentes??[]).entries())
            for (const [ch,rot] of [['efeito','direta'],['sucesso','sucesso'],['falha','falha']])
                if(r[ch]) modelos.push({nome:c.nome+' · '+(i+1)+' · '+rot,carta:c,efeito:r[ch]});
    }
    return modelos;
}

function aplicar(mesa,ficha) {
    const modelos=modelosDeEfeito(mesa.estado);
    const modelo=seletor(modelos.map((m,i)=>[i,m.nome]),'0');
    const painel=grupo('rpg9-pilha');
    const ignorar=marcar('Arbitrar mesmo com proteção contra a condição','sim',false);
    const enviar=pedidoIntervencao(mesa,ficha,'aplicar');
    let editor;
    const atualizar=()=>{
        editor=editorDesfecho('Consequência a aplicar',modelos[Number(modelo.value)].efeito,mesa.estado);
        painel.replaceChildren(editor.painel);
        ignorar.querySelector('input').checked=false;
    };
    modelo.addEventListener('change',atualizar); atualizar();
    mesa.abrirFormulario('Aplicar efeito ou condição · '+ficha.nome,[
        no('strong','Intervenção direta · não usa carta, PA, doses, recargas ou usos do alvo.'),
        no('small','Escolha a regra de referência ou arbitre. Não executa ataques, testes de resistência ou efeitos de uso da carta.'),
        campo('Referência',modelo),painel,ignorar
    ],'Aplicar diretamente',()=>{
        const efeito=editor.ler(false);
        if (!efeito) throw new Error('Preencha o efeito.');
        const c=modelos[Number(modelo.value)].carta;
        return enviar({...efeito,...(c&&{carta_modelo:c.id,revisao_carta:c.revisao}),
            ...(ignorar.querySelector('input').checked&&{ignorar_protecao_condicao:true})});
    });
}

function editar(mesa,ficha,efeito) {
    const ajustes=editorDeAjustes();
    const {imediato,...continuos}=efeito.ajustes??{};
    ajustes.preencher(continuos);
    const restricoes=editorRestricoes(mesa.estado,efeito.restricoes);
    const renovar=marcar('Reiniciar a duração a partir de agora','sim',false);
    const duracao=entrada('number',efeito.duracao,{min:1,max:9999,placeholder:'Até encerrar'});
    const enviar=pedidoIntervencao(mesa,ficha,'editar');
    mesa.abrirFormulario('Ajustar · '+nomeDoEfeito(efeito),[
        no('small','Ajustes imediatos já registrados não serão repetidos. Alteração de duração usa a unidade original.'),
        renovar,campo('Duração · '+(efeito.duracao_unidade??'turnos'),duracao),ajustes.painel,restricoes.painel
    ],'Salvar condição',()=>enviar({id:efeito.id,revisao:efeito.revisao_condicao,
        renovar:renovar.querySelector('input').checked,duracao:numero(duracao),ajustes:ajustes.ler(),restricoes:restricoes.ler()}));
}

function condicoes(mesa,ficha) {
    const painel=grupo('rpg9-pilha',botao('Aplicar efeito ou condição',()=>aplicar(mesa,ficha),'rpg9-primario'));
    const efeitos=mesa.estado.efeitos.filter(x=>!x.carta_id&&(x.ativo||x.pendente)&&x.alvos.some(a=>a.id===ficha.id&&!a.encerrado&&(a.ativo||x.pendente)));
    for(const x of efeitos) {
        const alvo=x.alvos.find(a=>a.id===ficha.id);
        const status=x.pendente?'Pendente':x.restam_minutos!=null?x.restam_minutos+' min restantes':alvo.restam!=null?alvo.restam+' turnos restantes':'Até encerrar';
        const linha=grupo('rpg9-bloco',no('strong',nomeDoEfeito(x)),no('small',status+(x.publico?' · Pública':' · Reservada')));
        for(const [momento,ajustes] of Object.entries(x.ajustes??{})) linha.append(no('small',momento+' · '+resumoDosAjustes(ajustes)));
        linha.append(...resumoRestricoes(x.restricoes,mesa.estado).map(t=>no('small',t)));
        const botoes=grupo('rpg9-acoes');
        botoes.append(botao('Origem e correção',()=>abrirHistorico(mesa,ficha.id,{recurso:x.id,tipo:'efeitos_alvos'})));
        botoes.append(botao('Consultar',b=>mesa.sistema.abrirFichaDeJogo(mesa,ficha.id,'condicoes')));
        if(x.ativo&&x.alvos.filter(a=>!a.encerrado).length===1) botoes.append(botao('Ajustar',()=>editar(mesa,ficha,x)));
        else if(x.ativo) linha.append(no('small','Compartilhada; a remoção é somente deste alvo.'));
        botoes.append(botao('Remover deste alvo',()=>{
            const enviar=pedidoIntervencao(mesa,ficha,'remover');
            mesa.abrirFormulario('Remover · '+nomeDoEfeito(x),[no('p','Encerrar somente para '+ficha.nome+'? Ajustes imediatos já aplicados permanecem.')],
                'Remover condição',()=>enviar({id:x.id,revisao:x.revisao_condicao}));
        }));
        linha.append(botoes); painel.append(linha);
    }
    if(!efeitos.length) painel.append(textoVazio('Nenhum efeito manual ativo ou pendente.'));
    const restricoes=condicoesNaFicha(mesa,ficha,()=>mesa.sistema.abrirFichaDeJogo(mesa,ficha.id,'intervencao'),
        pedidoIntervencao(mesa,ficha,'excecao'));
    if(restricoes) painel.append(restricoes);
    return painel;
}

function inventario(mesa,ficha) {
    const possuidas=new Set([...ficha.mao??[],...ficha.monte??[],...ficha.descarte??[]]);
    const cartas=mesa.estado.cartas.filter(c=>!c.basica&&!c.estrutural);
    const lista=grupo('rpg9-pilha');
    const escolher=seletor(cartas.filter(c=>!possuidas.has(c.id)||ficha.estoque?.[c.id]?.quantidade===0).map(c=>[c.id,c.nome]));
    const conceder=botao('Conceder exemplar',()=>{
        const c=cartas.find(x=>x.id===escolher.value);
        const enviar=pedidoIntervencao(mesa,ficha,'conceder');
        mesa.abrirFormulario('Conceder · '+c.nome,[no('p','Receber um exemplar segundo as regras de inventário.')],
            'Conceder',()=>enviar({carta_id:c.id}));
    });
    conceder.disabled=!escolher.options.length;
    lista.append(grupo('rpg9-acoes',campo('Carta comum',escolher),conceder));
    for(const c of cartas.filter(x=>possuidas.has(x.id))) {
        const q=ficha.estoque?.[c.id]?.quantidade??1;
        const linha=grupo('rpg9-linha',no('span',c.nome+' · '+q+' · '+(ficha.mao?.includes(c.id)?'Mão':ficha.descarte?.includes(c.id)?'Descarte':'Monte')));
        linha.append(botao('Consultar',b=>mesa.sistema.consultarCarta(mesa,c.id,b)));
        if(q>0) linha.append(botao('Retirar carta',()=>{
            const enviar=pedidoIntervencao(mesa,ficha,'retirar');
            mesa.abrirFormulario('Retirar · '+c.nome,[no('p','Retirar todos os exemplares desta carta da ficha? Vínculos obrigatórios, reparações e aquisições da árvore são protegidos.')],
                'Retirar',()=>enviar({carta_id:c.id}));
        }));
        const estoque=ficha.estoque?.[c.id]??{};
        if(q>0) {
            const item=(rotulo,movimento,autorizar)=>botao(rotulo,()=>{
                const enviar=pedidoIntervencao(mesa,ficha,'vinculo_item');
                mesa.abrirFormulario(rotulo+' · '+c.nome,[no('small','A alteração aplica-se apenas ao exemplar desta ficha. Os requisitos e custos não abrangidos permanecem.')],
                    'Confirmar',()=>enviar({carta_id:c.id,movimento,...(autorizar!=null&&{autorizar})}));
            });
            if(estoque.vinculo_obrigatorio) linha.append(item('Liberar vínculo obrigatório','liberar_vinculo'));
            else if(c.uso?.vinculo_obrigatorio&&!ficha.descarte?.includes(c.id)) linha.append(item('Autorizar vínculo obrigatório','vincular_obrigatorio'));
            if((c.uso?.local_equipamento||c.uso?.atributos_minimos)&&!ficha.descarte?.includes(c.id))
                linha.append(item(estoque.excecao_equipamento?'Retirar exceção de equipamento':'Autorizar exceção de equipamento','excecao_equipamento',!estoque.excecao_equipamento));
        }
        lista.append(linha);
    }
    return lista;
}

function estruturais(mesa,ficha) {
    const selecao=seletoresEstruturais(mesa.estado,ficha);
    const enviar=pedidoIntervencao(mesa,ficha,'vinculos');
    mesa.abrirFormulario('Vínculos estruturais · '+ficha.nome,[selecao.painel,
        no('small','Habilidades vinculadas acompanham o modelo. Aquisições individuais continuam na árvore.')],
        'Autorizar vínculos',()=>enviar(selecao.ler()));
}

function rolar(mesa,ficha) {
    const atributo=seletorAtributo('',true);
    const bonus=entrada('number',0,{min:-9999,max:9999,step:1,required:true});
    const faces=mesa.estado.faces_dado??20;
    const enviar=pedidoIntervencao(mesa,ficha,'rolar');
    mesa.abrirFormulario('Rolagem avulsa · '+ficha.nome,[campo('Atributo (opcional)',atributo),campo('Ajuste',bonus)],
        'Rolar d'+faces,()=>enviar({atributo:atributo.value,bonus:numero(bonus),faces_esperadas:faces}));
}

async function historico(mesa,ficha) {
    const ctx={pedido:crypto.randomUUID(),operacao:'historico',ficha_id:ficha.id,revisao:ficha.revisao,
        cena_id:mesa.cenaId??null,sessao_id:mesa.estado.sessao_ativa_id??null,cena_acoes:mesa.estado.cena_acoes,dados:{}};
    const resultado=await mesa.rpc('rpg9_operar',{p_acao:'intervencao_rapida',p_dados:ctx});
    if(!podeIntervir(mesa,mesa.estado.fichas.find(f=>f.id===ficha.id))||(mesa.cenaId??null)!==ctx.cena_id||
        (mesa.estado.sessao_ativa_id??null)!==ctx.sessao_id) return;
    const nomes={valores:'Ajuste manual',aplicar:'Aplicação direta',editar:'Edição de condição',remover:'Remoção',vinculos:'Vínculos estruturais',
        conceder:'Concessão de carta',retirar:'Retirada de carta',teste:'Teste solicitado',rolar:'Rolagem avulsa',excecao:'Exceção',vinculo_item:'Vínculo ou exceção de item',arvore:'Aquisição',usar:'Uso normal'};
    const lista=grupo('rpg9-pilha',no('small','Últimas 20 intervenções nesta cena. Somente o mestre pode consultar.'));
    for (const h of resultado.historico??[]) {
        const item=no('details',null,'rpg9-categoria');
        const mudou=Object.keys(h.posterior).filter(k=>JSON.stringify(h.anterior[k])!==JSON.stringify(h.posterior[k]));
        item.append(no('summary',(nomes[h.operacao]??h.operacao)+' · '+new Date(h.criada_em).toLocaleString('pt-BR')),
            no('small','Mestre responsável · '+(mesa.nomeJogador(h.mestre_id)??h.mestre_id)));
        for(const k of mudou) {
            const a=no('pre',JSON.stringify(h.anterior[k],null,2),'rpg9-intervencao-dados'), b=no('pre',JSON.stringify(h.posterior[k],null,2),'rpg9-intervencao-dados');
            item.append(no('strong',k),no('small','Antes'),a,no('small','Depois'),b);
        }
        if(!mudou.length) item.append(no('small','Sem mudanças nos valores da ficha.'));
        lista.append(item);
    }
    mesa.abrirDialogo('Histórico · '+ficha.nome,lista);
}

function painelRecolhivel(rotulo,corpo,aberto=false) {
    const d=no('details',null,'rpg9-categoria');
    d.open=aberto; d.append(no('summary',rotulo),corpo); return d;
}

export function painelIntervencao(mesa,ficha) {
    if(!podeIntervir(mesa,ficha)) return null;
    const pino=mesa.cena?.estado?.pinos?.find(p=>p.id===ficha.id&&p.movel);
    const painel=grupo('rpg9-pilha rpg9-intervencao',no('strong','Intervir como mestre · '+ficha.nome,'u08-mestre'),no('small','Ajustes diretos do mestre independem da automação. Usar carta ou habilidade mantém os custos e requisitos normais.'),
        grupo('rpg9-acoes',
            botao('Reservas e PA',()=>valores(mesa,ficha,'reservas')),
            botao('Atributos atuais',()=>valores(mesa,ficha,'atuais')),
            botao('Atributos Base',()=>valores(mesa,ficha,'atributos')),
            botao('Solicitar teste / resistência',()=>abrirTesteDirecionado(mesa,ficha.id,pedidoIntervencao(mesa,ficha,'teste'))),
            ...(pino?[botao('Reposicionar no mapa',()=>{
                const eixo=k=>entrada('number',pino[k]/100,{min:0,max:100,step:0.01,required:true});
                const x=eixo('x'),y=eixo('y'),cena=mesa.cenaId,sessao=mesa.estado.sessao_ativa_id;
                mesa.abrirFormulario('Reposicionar · '+ficha.nome,[
                    no('small','Percentual do mapa a partir do canto superior esquerdo. Também é possível arrastar o avatar.'),
                    grupo('rpg9-grade',campo('Horizontal (%)',x),campo('Vertical (%)',y))
                ],'Mover',async()=>{
                    const atual=mesa.cena.estado?.pinos?.find(p=>p.id===ficha.id&&p.movel);
                    if(!podeIntervir(mesa,mesa.estado.fichas.find(f=>f.id===ficha.id))||cena!==mesa.cenaId||
                        sessao!==mesa.estado.sessao_ativa_id||atual?.x!==pino.x||atual?.y!==pino.y)
                        throw Error('A posição ou a cena mudou. Reabra a intervenção.');
                    const destino={x:Math.round(x.valueAsNumber*100),y:Math.round(y.valueAsNumber*100)};
                    await mesa.cena.salvarPosicao(ficha.id,destino);
                    const fim=mesa.cena.estado.pinos.find(p=>p.id===ficha.id);
                    if(fim?.x!==destino.x||fim?.y!==destino.y) throw Error('Posição não confirmada. Confira o mapa.');
                });
            })]:[]),
            botao('Rolagem avulsa',()=>rolar(mesa,ficha)),
            botao('Vínculos estruturais',()=>estruturais(mesa,ficha)),
            botao('Desbloqueios e árvore',()=>abrirArvore(mesa,ficha.id,f=>pedidoIntervencao(mesa,f,'arvore'))),
            botao('Histórico recente',b=>mesa.executar(b,()=>historico(mesa,ficha))),
            botao('Corrigir operação',()=>abrirHistorico(mesa,ficha.id)),
            botao('Usar carta / habilidade · Normal',()=>mesa.sistema.abrirFichaDeJogo(mesa,ficha.id,'acoes'))),
        painelRecolhivel('Efeitos e condições · Aplicação direta',condicoes(mesa,ficha),true),
        painelRecolhivel('Cartas comuns · Inventário',inventario(mesa,ficha)));
    return painel;
}

