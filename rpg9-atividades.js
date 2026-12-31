import { botao, campo, entrada, grupo, no, seletor } from './rpg9-ui.js?v=8';
import { disponibilidade, estadoDoExemplar } from './rpg9-disponibilidade.js?v=18';
import { ocupacaoDoEquipamento, requisitosDoItem } from './rpg9-inventario.js?v=2';
import { negociar, resumoComercio } from './rpg9-comercio.js?v=4';
import { mostrarOficina } from './rpg9-oficina.js?v=3';
import { abrirExperiencia, resumoXP } from './rpg9-xp.js?v=1';
import { abrirArvore } from './rpg9-arvores.js?v=3';
import { abrirIdentificacao, rotuloIdentificacao } from './rpg9-identificacao.js?v=1';
import { podeImprovisar, proporImproviso } from './rpg9-improvisacao.js?v=3';
import { mostrarAvatar } from './rpg9-midia.js?v=5';

const nomes = {
    mochila:'Mochila', equipamentos:'Equipamentos', aventura:'Aventura', diario:'Diário e missões',
    comercio:'Comércio', oficina:'Oficina', acampamento:'Acampamento', viagens:'Mapa-múndi',
    mundo:'Acontecimentos', recompensas:'Recompensas', xp:'Progressão', arvore:'Árvore de habilidades',
    identificar:'Identificar', conversar:'Conversar', ficha:'Ficha completa', condicoes:'Condições',
    improvisar:'Improvisar', acoes:'Habilidades'
};
const linha = (...nos) => grupo('rpg9-acoes',...nos);
const pilha = (...nos) => grupo('rpg9-pilha',...nos);
const texto = s => no('small',s);
const normal = s => s.normalize('NFD').replace(/\p{M}/gu,'').toLowerCase();
const pessoal = (m,f) => f && (m.estado.mestre || f.dono_id===m.estado.eu);
const jogador = (m,f) => pessoal(m,f) && f.tipo==='jogador' && f.formacao_confirmada;

// Uma única janela. A pilha guarda destinos e posição, nunca fichas nem cartas antigas.
export class Atividades {
    constructor(m) {
        this.m=m;
        this.filtros=new Map();
        this.pilha=[];
        this.rastro=botao('',()=>this.abrir('diario'),'rpg9-secundario u06-rastro');
        this.rastro.hidden=true;
        m.cena.palco.append(this.rastro);
        m.dialogo.addEventListener('close',()=>{
            if(m.dialogo.open || !this.rota) return;
            this.limpar();
            m.dialogo.replaceChildren();
        });
        m.dialogo.addEventListener('cancel',e=>{
            if(this.rota && (this.sub || this.pilha.length) && !e.defaultPrevented) {
                e.preventDefault();
                this.voltar();
            }
        });
    }
    get ficha() {
        const m=this.m, e=m.estado;
        if(m.trocaPendente || e.pode_agir_cena===false || m.sessaoConsultada!==undefined) return;
        return e.fichas.find(f=>f.na_cena && f.id===m.barraCombate?.dataset.ficha && (pessoal(m,f)||f.delegada));
    }
    limpar() {
        this.rota=null;
        this.pilha=[];
        this.sub=false;
        this.m.dialogo.classList.remove('u06');
    }
    vinculo(id) {
        return this.m.cena.estado?.atividades?.find(a=>a.npc===id);
    }
    opcoes(id) {
        const vinculo=this.vinculo(id), m=this.m, f=this.ficha;
        const abrir=(k,d)=>{m.cena.fecharOpcoesAvatar();this.abrir(k,d);};
        const botoes=[];
        if(vinculo?.dialogos?.length) botoes.push(botao('Conversar',()=>abrir('conversar',{npc:id})));
        if(jogador(m,f)) for(const loja of vinculo?.mercadores??[]) {
            botoes.push(botao('Negociar · '+loja.nome,()=>abrir('comercio',{npc:id,loja:loja.id})));
        }
        if(f && f.id===id) botoes.push(...['mochila','aventura','diario'].map(k=>botao(nomes[k],()=>abrir(k))));
        return botoes;
    }
    interagir(id) {
        const m=this.m;
        if(m.estado.mestre || m.estado.fichas.some(f=>f.id===id && (pessoal(m,f)||f.delegada))) return false;
        const itens=this.opcoes(id);
        if(!itens.length) return false;
        if(itens.length===1) itens[0].click();
        else m.cena.abrirOpcoesAvatar(id);
        return true;
    }
    atalho(k,agir) { return botao(nomes[k],agir??(()=>this.abrir(k))); }
    cabecalho(barra,conteudo) {
        if(!this.rota) return;
        this.sub=!this.montando;
        this.conteudo=conteudo;
        if(this.pilha.length || this.sub) barra.prepend(botao('Voltar',()=>this.voltar()));
        const titulo=barra.querySelector('h2');
        titulo.tabIndex=-1;
        if (!this.atualizando) titulo.focus({preventScroll:true});
    }
    voltar() {
        if(this.m.dialogo.querySelector('[aria-busy]')) return;
        if(!this.sub) this.rota=this.pilha.pop();
        if(!this.rota) return this.m.dialogo.close();
        this.exibir();
    }
    abrir(k,d={}) {
        const m=this.m;
        if(!m.dialogo.open) this.limpar();
        if(this.rota) {
            this.rota.y=m.dialogo.scrollTop;
            this.pilha.push(this.rota);
        }
        this.rota={k,...d,cena:m.cenaId,ficha:this.ficha?.id,mestre:m.estado.mestre};
        this.exibir();
    }
    valida(r) {
        const m=this.m;
        if(!r || m.trocaPendente || r.cena!==m.cenaId || r.mestre!==m.estado.mestre || r.ficha!==this.ficha?.id) return false;
        if(r.objeto && !m.cena.estado?.objetos?.some(o=>o.id===r.objeto && !o.somente_consulta && o.visual?.atividade===r.k)) return false;
        if(r.npc && (!m.cena.estado?.pinos.some(p=>p.id===r.npc) || !(r.loja ?
            this.vinculo(r.npc)?.mercadores?.some(l=>l.id===r.loja) : this.vinculo(r.npc)?.dialogos?.length))) return false;
        return true;
    }
    acompanhar(e) {
        this.seguindo=e && !e.concluido_em ? {id:e.id,cena:this.m.cenaId,eu:this.m.estado.eu,mestre:this.m.estado.mestre}:null;
        this.rastro.hidden=!this.seguindo;
        this.rastro.textContent=this.seguindo?e.titulo+' · '+e.progresso+'/'+e.meta:'';
    }
    notificar(tipo) {
        const m=this.m, r=this.rota;
        const aberto=r && m.dialogo.open && !this.sub;
        if(tipo==='diario' && !m.estado.mestre) {
            if(aberto && ['diario','recompensas'].includes(r.k)) {
                this.atualizarConsulta();
            } else if(this.seguindo) {
                const atual=this.seguindo;
                this.rastro.hidden=true;
                m.rpc('rpg9_diario',{p_id:atual.id}).then(d=>{
                    if(this.seguindo===atual) this.acompanhar(d.entradas.find(e=>e.id===atual.id));
                }).catch(()=>{if(this.seguindo===atual) this.acompanhar(null);});
            }
        }
        if(tipo==='comercio' && aberto && r.k==='comercio') {
            this.atualizarConsulta();
        }
    }
    sincronizar(cena=false) {
        const m=this.m, r=this.rota;
        const a=this.seguindo;
        if(a && (a.cena!==m.cenaId || a.eu!==m.estado.eu || a.mestre!==m.estado.mestre || !this.ficha)) this.acompanhar(null);
        if(!r || !m.dialogo.open) return;
        if(!this.valida(r)) return m.dialogo.close();
        if(this.sub || this.montando || this.ocupado) return;
        if(cena && r.k==='conversar') {
            const assinatura=JSON.stringify(this.falas(r));
            if(assinatura!==r.assinatura) this.atualizarConsulta();
        } else if(!cena && ['mochila','equipamentos','item','oficina','aventura'].includes(r.k)) {
            if (r.assinatura && r.assinatura===this.assinaturaInventario()) return;
            this.atualizarConsulta();
        }
    }
    assinaturaInventario() {
        const {estado:e,interfaceCena} = this.m;
        return JSON.stringify([this.ficha,e.turno,e.turnos_ativos,e.cartas,e.efeitos,e.modo_monte,
            e.trocas_por_turno,e.dados_bloqueados,e.testes_pendentes,interfaceCena?.acoesMapa?.preparo?.id]);
    }
    atualizarConsulta() {
        const d = this.m.dialogo, foco = document.activeElement;
        const campos = 'input,select,textarea,button,summary';
        const indice = [...d.querySelectorAll(campos)].indexOf(foco);
        const inicio = foco.selectionStart, fim = foco.selectionEnd;
        this.rota.y = d.scrollTop;
        this.atualizando = true;
        try { this.exibir(); } finally { this.atualizando = false; }
        if (indice < 0) return;
        const novo = d.querySelectorAll(campos)[indice];
        if (novo?.tagName !== foco.tagName || novo.textContent !== foco.textContent) return;
        novo.focus({preventScroll:true});
        if (inicio != null) novo.setSelectionRange(inicio,fim);
    }
    exibir() {
        const m=this.m, r=this.rota, f=this.ficha, k=r.k;
        if(!this.valida(r)) return m.dialogo.close();
        m.dialogo.classList.add('u06');
        if (['mochila','equipamentos','item'].includes(k)) r.assinatura=this.assinaturaInventario();
        this.montando=true;
        const mostrar=(p,t=nomes[k])=>m.abrirDialogo(t,p);
        try {
            if(k==='conversar') return this.conversar(r);
            if(k==='diario' || k==='recompensas') return this.diario(r);
            if(k==='viagens') return mostrar(m.mapaMundi.abrir());
            if(k==='mundo') return m.sistema.abrirMundo(m);
            if(k==='acampamento') return m.cenaId?m.sistema.abrirAcampamento(m):mostrar(texto('Selecione uma cena para acampar.'));
            if(k==='oficina') return mostrar(mostrarOficina(m,f?.id));
            if(!f) return mostrar(no('p','Selecione um personagem disponível.'));
            if(k==='aventura') {
                const opcoes=['mochila','equipamentos','diario','recompensas','oficina','acampamento','viagens','mundo'];
                if(jogador(m,f)) opcoes.push('comercio','xp','arvore','identificar');
                if(podeImprovisar(m,f)) opcoes.push('improvisar');
                const botoes=grupo('u06-grade',...opcoes.map(a=>this.atalho(a)));
                for(const secao of ['condicoes','acoes','ficha']) botoes.append(this.atalho(secao,()=>{
                    m.dialogo.close();
                    if(secao==='ficha' && pessoal(m,f)) { this.limpar(); m.sistema.abrirMao(m,f.id); }
                    else m.sistema.abrirFichaDeJogo(m,f.id,secao==='ficha'?'personagem':secao);
                }));
                return mostrar(pilha(texto('Nível '+f.nivel+' · '+(f.pontos_evolucao??0)+' PE'+(f.xp_progressao?' · '+resumoXP(f.xp_progressao):'')),botoes),f.nome+' · Aventura');
            }
            if(k==='improvisar') return proporImproviso(m,f.id);
            if(k==='mochila'||k==='equipamentos') return this.mochila(f,r);
            if(k==='item') return this.item(f,r);
            if(k==='produto') return this.produto(f,r);
            if(!jogador(m,f)) return mostrar(no('p','Atividade reservada à ficha formada do titular.'));
            if(k==='xp') return abrirExperiencia(m,f.id);
            if(k==='arvore') return abrirArvore(m,f.id);
            if(k==='identificar') return abrirIdentificacao(m,f.id,r.id,c=>m.sistema.regrasDaCarta(c,m.estado));
            if(k==='comercio') return this.comercio(f,r);
        } finally {
            this.montando=false;
            m.dialogo.scrollTop=r.y??0;
        }
    }
    falas(r) {
        const ids=this.vinculo(r.npc)?.dialogos??[];
        return (this.m.cena.estado.dialogos??[]).filter(d=>ids.includes(d.id));
    }
    conversar(r) {
        const m=this.m, c=m.cena, f=this.ficha, p=c.estado.pinos.find(p=>p.id===r.npc);
        const falas=this.falas(r);
        r.assinatura=JSON.stringify(falas);
        const painel=pilha(linha(mostrarAvatar(m.midias,p.nome,p.avatar),no('strong',p.nome),this.atalho('diario')));
        const abertas=m.estado.cenas.some(a=>a.id===r.cena && a.estado==='aberta') && m.estado.pode_agir_cena!==false;
        const atores=abertas && pessoal(m,f) && !f.condicao?.fora && (jogador(m,f)||f.tipo==='npc')?[f]:[];
        for(const d of falas) {
            const el=c.dialogos.apresentar(d,c.dialogos.contexto(),atores,m.estado.mestre,abertas,false);
            el.open=falas.length===1 || d.estado==='aberto' || d.estado==='teste';
            painel.append(el);
        }
        painel.classList.add('u06-falas');
        m.abrirDialogo('Conversar',painel);
    }
    async diario(r) {
        const m=this.m, premio=r.k==='recompensas';
        const painel=pilha(linha(this.atalho(premio?'diario':'recompensas'),this.atalho('mochila'),this.atalho('mundo')));
        if(m.estado.mestre && !premio) {
            painel.append(m.diario.abrir());
            return m.abrirDialogo(nomes[r.k],painel);
        }
        const lista=pilha(texto('Consultando o diário…'));
        painel.append(lista);
        m.abrirDialogo(nomes[r.k],painel);
        try {
            const {entradas}=await m.rpc('rpg9_diario');
            if(!lista.isConnected || !m.dialogo.open || !this.valida(r)) return;
            lista.replaceChildren();
            if(this.seguindo) this.acompanhar(entradas.find(e=>e.id===this.seguindo.id));
            const recentes=entradas.filter(e=>!premio || e.entregue_em).reverse();
            if(!premio) recentes.sort((a,b)=>Number(!!b.meta&&!b.concluido_em)-Number(!!a.meta&&!a.concluido_em));
            for(const e of recentes) {
                const el=m.diario.apresentarEntrada(e,premio || !!e.meta&&!e.concluido_em,
                    null);
                if(e.meta && !e.concluido_em) {
                    const medidor=no('progress');
                    medidor.max=e.meta; medidor.value=e.progresso;
                    medidor.setAttribute('aria-label',e.titulo);
                    el.append(medidor);
                    if(!m.estado.mestre) el.append(botao(this.seguindo?.id===e.id?'Parar de acompanhar':'Acompanhar no mapa',()=>{
                        this.acompanhar(this.seguindo?.id===e.id?null:e);
                        m.dialogo.close();
                    }));
                }
                if(e.entregue_em) for(const item of e.recompensas) {
                    if(!this.ficha || item.destino_id!==this.ficha.id) continue;
                    const carta=this.itens(this.ficha).find(i=>i.c.id===item.carta_id);
                    if(carta) el.append(linha(this.mini(carta.c,()=>this.abrir('item',{id:carta.c.id})),
                        no('strong',this.ficha.nome+' · '+carta.z),botao('Consultar item',()=>this.abrir('item',{id:carta.c.id}))));
                }
                lista.append(el);
            }
            if(!lista.childElementCount) lista.append(texto(premio?'Nenhuma entrega registrada no diário. Confira os itens recebidos diretamente na mochila.':'Sem entradas disponíveis.'));
            m.dialogo.scrollTop=r.y??0;
        } catch { lista.replaceChildren(texto('Diário indisponível.'),botao('Atualizar',()=>this.exibir())); }
    }
    itens(f) {
        const zonas=new Map();
        for(const [nome,ids] of [['Monte',f.monte],['Mão',f.mao??f.cartas],['Descarte',f.descarte]])
            for(const id of ids??[]) zonas.set(id,nome);
        return this.m.estado.cartas.filter(c=>!c.basica && !c.estrutural && zonas.has(c.id))
            .map(c=>({c,z:zonas.get(c.id),s:f.estoque?.[c.id]??{}}));
    }
    mini(c,abrir) {
        return this.m.sistema.miniaturaCarta(this.m,c,{abrir});
    }
    mochila(f,r) {
        const m=this.m, soEquip=r.k==='equipamentos', itens=this.itens(f);
        const filtro=this.filtros.get(f.id)??{q:'',zona:''};
        this.filtros.set(f.id,filtro);
        const painel=pilha(linha(this.atalho(soEquip?'mochila':'equipamentos'),this.atalho('recompensas'),this.atalho('aventura')));
        if(f.comercio_saldos?.length) painel.append(no('strong',resumoComercio(f.comercio_saldos),'u06-ouro'));
        if(soEquip) {
            const slots=grupo('u06-slots');
            for(const parte of ocupacaoDoEquipamento(f,itens.map(i=>i.c)).split(' · ')) slots.append(texto(parte));
            painel.append(slots);
        }
        const busca=entrada('search',filtro.q,{placeholder:'Nome ou tipo'});
        const zona=seletor(['','Mão','Monte','Descarte','Equipado'].map(z=>[z,z||'Todas as zonas']),filtro.zona);
        const grade=grupo('u06-grade');
        const vazio=texto('Nenhum item neste filtro.');
        const visiveis=[];
        function filtrar() {
            filtro.q=busca.value;
            if(!soEquip) filtro.zona=zona.value;
            for(const {el,c,z,s} of visiveis) el.hidden=(!soEquip && zona.value && !(zona.value==='Equipado'?s.empunhada:z===zona.value)) ||
                !normal(c.nome+' '+c.tipo).includes(normal(filtro.q.trim()));
            vazio.hidden=visiveis.some(x=>!x.el.hidden);
        }
        busca.oninput=zona.onchange=filtrar;
        painel.append(linha(campo('Buscar',busca),...(!soEquip?[campo('Posição',zona)]:[])),grade,vazio);
        for(const {c,z,s} of itens.sort((a,b)=>Number(!!b.s.empunhada)-Number(!!a.s.empunhada)||a.c.nome.localeCompare(b.c.nome,'pt-BR'))) {
            if(soEquip && !s.empunhada && !c.uso?.empunhar) continue;
            const abrir=()=>this.abrir('item',{id:c.id});
            const el=grupo('u06-peca',this.mini(c,abrir),pilha(botao(c.nome,abrir,'rpg9-link'),
                texto([z,s.empunhada&&'Equipado','× '+(s.quantidade??1)].filter(Boolean).join(' · ')),
                texto([estadoDoExemplar(c,s),s.vinculo_obrigatorio&&'Vínculo obrigatório',c.identificacao&&rotuloIdentificacao(c),
                    ...requisitosDoItem(c.uso)].filter(Boolean).join(' · '))));
            grade.append(el);
            visiveis.push({el,c,z,s});
        }
        filtrar();
        if(f.monte_quantidade && !f.monte?.length) painel.append(texto('Monte oculto · '+f.monte_quantidade));
        m.abrirDialogo(nomes[r.k]+' · '+f.nome,painel);
    }
    item(f,r) {
        const m=this.m, e=m.estado, item=this.itens(f).find(i=>i.c.id===r.id);
        if(!item) return m.abrirDialogo('Mochila',texto('Item indisponível. Confira o inventário atual.'));
        const {c,z,s}=item, uso=disponibilidade(e,f,c);
        const acoes=pilha(no('strong',f.nome+' · '+z+' · × '+(s.quantidade??1)),texto(uso.texto));
        if(c.uso?.desgaste) acoes.append(texto('Desgaste '+(s.desgaste??0)));
        if(s.vinculo_obrigatorio) acoes.append(texto('Vínculo obrigatório. Só o mestre pode liberar.'));
        if(c.identificacao && jogador(m,f)) acoes.append(this.atalho('identificar',()=>this.abrir('identificar',{id:c.id})));
        const mover=(nome,movimento,trocar)=>botao(nome,async b=>{
            if(this.ocupado || !b.isConnected || !this.valida(r) || this.ficha?.revisao!==f.revisao) return;
            this.ocupado=true;
            try {
                const ok=await m.executar(b,()=>m.operar('vinculo',{ficha_id:f.id,carta_id:c.id,
                    movimento,turno:e.turno,revisao:f.revisao,...(trocar?.value?{trocar_carta_id:trocar.value}:{})}));
                if(ok && this.rota===r && m.dialogo.open) this.exibir();
            } finally {this.ocupado=false;}
        },'rpg9-primario');
        const pronta=z==='Mão' && f.cartas?.includes(c.id);
        if(pronta && !uso.motivo && m.interfaceCena?.acoesMapa) {
            const mapa=m.interfaceCena.acoesMapa;
            if(mapa.preparo && mapa.preparo.id!==c.id) acoes.append(texto('Já há uma ação preparada. Conclua ou cancele antes de trocar.'));
            else acoes.append(botao('Usar · preparar',()=>{m.dialogo.close();mapa.preparar(c.id);},'rpg9-primario'));
        }
        if(pessoal(m,f)) {
            if(pronta && c.uso?.empunhar && s.quantidade!==0) {
                acoes.append(texto(ocupacaoDoEquipamento(f,e.cartas)));
                if(s.empunhada) {
                    if(!s.vinculo_obrigatorio) acoes.append(mover('Desequipar','desequipar'));
                } else {
                    const outras=this.itens(f).filter(i=>i.s.empunhada&&!i.s.vinculo_obrigatorio);
                    const troca=seletor([['','Manter os demais'],...outras.map(i=>[i.c.id,'Retirar '+i.c.nome])]);
                    if(outras.length) acoes.append(campo('Ao equipar '+c.nome,troca));
                    if(c.uso.vinculo_obrigatorio) acoes.append(texto('Atenção ao vínculo obrigatório desta carta.'));
                    acoes.append(mover('Equipar','empunhar',troca));
                }
            }
            const trocou=e.trocas_por_turno && f.ultima_troca_cartas===e.turno;
            if(trocou) acoes.append(texto('Troca de cartas já usada neste turno.'));
            else if(!s.vinculo_obrigatorio && s.quantidade!==0) {
                if(z==='Mão' && !s.empunhada) acoes.append(mover('Guardar no Monte','guardar'));
                if(z==='Descarte') acoes.append(mover('Recuperar','recuperar'));
                if(z==='Monte' && ((e.modo_monte??'escolha')==='escolha'||e.mestre && e.modo_monte==='escolha_mestre'))
                    acoes.append(mover('Preparar na Mão','preparar'));
            }
            if(e.mestre && !s.vinculo_obrigatorio && s.quantidade>0) {
                const pessoas=e.fichas.filter(x=>x.id!==f.id && x.tipo!=='modelo' && (x.tipo!=='jogador'||x.formacao_confirmada)
                    && (!x.estoque?.[c.id] || (x.estoque[c.id].quantidade===0 && x.descarte?.includes(c.id))));
                if(pessoas.length) acoes.append(botao('Transferir',()=>{
                    const destino=seletor(pessoas.map(x=>[x.id,x.nome]));
                    m.abrirFormulario('Transferir '+c.nome,[campo('Receber no Monte',destino)],'Confirmar transferência',
                        ()=>m.operar('vinculo',{ficha_id:f.id,carta_id:c.id,movimento:'transferir',destino:destino.value}));
                }));
            }
            if(z==='Mão'&&!pronta) acoes.append(texto('Aguarde o preparo da carta.'));
        }
        const visual=pilha(texto('Consultando carta…'));
        m.abrirDialogo(c.nome,grupo('u06-detalhe',acoes,visual));
        m.sistema.dadosDaCarta(m,c.id,c).then(d=>{
            if(visual.isConnected && this.valida(r) && d.revisao===c.revisao) {
                visual.replaceChildren(m.sistema.visualDaCarta(d,e));
                // A carta assíncrona devolve a altura da consulta após a atualização.
                if (r.y && m.dialogo.open && this.rota===r) m.dialogo.scrollTop=r.y;
            } else visual.replaceChildren(texto('A carta mudou. Consulte novamente.'));
        }).catch(()=>visual.replaceChildren(texto('Carta indisponível.')));
    }
    produto(f,r) {
        const p=r.produto;
        const info=pilha(no('h3',p.nome),texto(p.tipo+' · Nível '+p.nivel),no('p',p.texto,'rpg9-texto'));
        if(p.identificacao) info.append(texto(rotuloIdentificacao(p)));
        if(p.miniatura) {
            const foto=no('img');
            foto.src=p.miniatura;
            foto.alt='';
            info.prepend(foto);
        }
        info.classList.add('u06-produto');
        this.m.abrirDialogo('Mercadoria',info);
    }
    async comercio(f,r) {
        const m=this.m, painel=pilha(texto('Consultando ofertas…'));
        m.abrirDialogo('Comércio · '+f.nome,painel);
        try {
            const d=await m.rpc('rpg9_comercio',{p_ficha:f.id});
            if(!painel.isConnected || !m.dialogo.open || !this.valida(r)) return;
            const cliente=d.fichas.find(x=>x.id===f.id);
            const lojas=d.mercadores.filter(l=>l.visivel && (!r.loja||l.id===r.loja));
            const topo=linha(this.atalho('mochila'),botao('Atualizar',()=>this.exibir()),botao('Histórico',()=>m.sistema.abrirComercio(m,f.id)));
            painel.replaceChildren(topo,no('strong',resumoComercio(cliente.saldos)||'Sem saldo.','u06-ouro'));
            if(!lojas.length) painel.append(texto('Nenhum mercador disponível.'));
            for(const loja of lojas) {
                const pino=m.cena.estado?.pinos.find(p=>p.id===r.npc);
                const titulo=linha(no('h3',loja.nome));
                if(pino) titulo.prepend(mostrarAvatar(m.midias,pino.nome,pino.avatar));
                painel.append(titulo);
                if(loja.condicoes) painel.append(texto(loja.condicoes));
                const grade=grupo('u06-grade');
                painel.append(grade);
                for(const p of loja.produtos.filter(p=>p.ativo && p.moeda_ativa)) {
                    const qtd=f.estoque?.[p.carta_id]?.quantidade??0;
                    const bloco=grupo('rpg9-bloco rpg9-pilha',no('strong',p.nome),texto(p.tipo+' · Nv. '+p.nivel+' · Estoque '+p.quantidade+' · Você '+qtd));
                    const ver=botao('Ver mercadoria',()=>this.abrir('produto',{produto:p,loja:r.loja,npc:r.npc}));
                    if(p.miniatura) {
                        const foto=no('img'); foto.src=p.miniatura; foto.alt='';
                        ver.prepend(foto);
                    }
                    bloco.append(ver);
                    if(qtd) bloco.append(botao('Ver na mochila',()=>this.abrir('item',{id:p.carta_id})));
                    const agir=tipo=>{
                        if(!this.valida(r)||!bloco.isConnected) return;
                        r.y=m.dialogo.scrollTop;
                        negociar(m,loja,p,cliente,tipo,res=>{
                            if(this.rota!==r || !this.valida(r)) return;
                            r.recibo={nome:p.nome,id:p.carta_id,tipo,estado:res.estado};
                            this.exibir();
                        });
                    };
                    if(p.compra!=null) {
                        const preco=p.compra_efetiva??p.compra;
                        const saldo=cliente.saldos.find(s=>s.id===p.moeda_id)?.saldo??0;
                        if(!p.quantidade) bloco.append(texto('Esgotado'));
                        else {
                            if(saldo<preco) bloco.append(texto('Saldo insuficiente ao preço anunciado.'));
                            bloco.append(botao('Comprar · '+preco+' '+p.moeda,()=>agir('compra'),'rpg9-primario'));
                        }
                    }
                    if(p.venda!=null && cliente.vendaveis.includes(p.carta_id) && p.quantidade<9999)
                        bloco.append(botao('Vender · '+(p.venda_efetiva??p.venda)+' '+p.moeda,()=>agir('venda')));
                    grade.append(bloco);
                }
            }
            if(r.recibo) {
                const a=r.recibo;
                const recibo=linha(no('strong',a.estado==='pendente'?'Aguardando o mestre':a.nome+' · transação concluída'));
                if(a.tipo==='compra'&&a.estado==='concluida') recibo.append(botao('Consultar no Monte',()=>this.abrir('item',{id:a.id})));
                painel.prepend(recibo);
            }
            m.dialogo.scrollTop=r.y??0;
        } catch { painel.replaceChildren(texto('Sem cotação atual. Confira sua conexão.'),botao('Atualizar',()=>this.exibir())); }
    }
}
