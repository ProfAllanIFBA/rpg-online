import { abrirExperiencia, resumoXP } from './rpg9-xp.js?v=1';
import { atributos, botao, campo, entrada, grupo, marcar, no, seletor } from './rpg9-ui.js?v=8';
import { ajustesComSinal } from './rpg9-simbolos.js?v=6';
import { resumoAfinidades } from './rpg9-afinidades.js?v=1';
import { resumoGatilhos } from './rpg9-gatilhos.js?v=7';

const consultar = async (mesa, ficha) => {
    const { data, error } = await mesa.banco.rpc('rpg9_arvore', { p_sala: mesa.sala, p_ficha: ficha || null });
    if (error) throw error;
    return data;
};
const permitido = (e,f) => f && f.tipo !== 'modelo' && (e.mestre || f.dono_id === e.eu);
const estrutura = c => Boolean(c.estrutural);
const rotulo = c => estrutura(c) ? 'Estrutural · permanente' : 'Carta comum · Monte';

function regras(mesa,c) {
    const painel = grupo('rpg9-pilha');
    if (estrutura(c)) {
        const mod = ajustesComSinal(c.efeito_equipado ?? {});
        painel.append(no('p',c.texto,'rpg9-texto'));
        if (mod) painel.append(no('strong',mod+' · Passivo · 0 PA'));
        painel.append(...resumoAfinidades(c.uso?.afinidades).map(t=>no('small',t)),
            ...resumoGatilhos(c.uso,mesa.estado).map(t=>no('small',t)));
        for (const h of c.habilidades ?? []) painel.append(mesa.sistema.visualDaCarta(h,mesa.estado));
    } else painel.append(mesa.sistema.visualDaCarta(c,mesa.estado));
    return painel;
}

function escolhas(rotulo, opcoes, valores=[]) {
    const box=grupo('rpg9-arvore-escolhas');
    const ids=[];
    for (const [id,nome] of opcoes) {
        const linha=marcar(nome,id,valores.includes(id));
        ids.push(linha.querySelector('input'));
        box.append(linha);
    }
    return {campo:grupo('rpg9-pilha',no('strong',rotulo),box),ler:()=>ids.filter(x=>x.checked).map(x=>x.value)};
}

function editar(mesa,nos,n, ficha) {
    const e=mesa.estado;
    const usados=new Set(nos.map(x=>x.carta_id));
    const modelos=e.estruturas ?? [];
    const origens=new Set(modelos.filter(m=>usados.has(m.id)).flatMap(m=>m.habilidades.map(h=>h.id)));
    const catalogo=[...modelos.filter(m=>!e.fichas.some(f=>[f.raca_id,f.arquetipo_id].includes(m.id))),
        ...e.cartas.filter(c=>!c.basica)];
    const carta=seletor([['','Escolha a carta'],...catalogo.filter(c=>!usados.has(c.id)||c.id===n?.carta_id).map(c=>[c.id,c.nome+' · '+rotulo(c)])],n?.carta_id ?? '');
    carta.required=true; carta.disabled=Boolean(n);
    const arvore=entrada('text',n?.arvore ?? 'Evolução',{required:true,maxLength:80});
    const ramo=entrada('text',n?.ramo ?? '',{required:true,maxLength:80});
    const ordem=entrada('number',n?.ordem ?? 1,{required:true,min:0,max:999,step:1});
    const nivel=entrada('number',n?.nivel ?? 1,{required:true,min:1,max:999,step:1});
    const attr=atributos.map(([id,nome])=>[id, campo(nome+' Base',entrada('number',n?.atributos?.[id],{min:-999,max:999,step:1,placeholder:'Sem requisito'}))]);
    const deps=escolhas('Nós anteriores (todos obrigatórios)',nos.filter(x=>x.id!==n?.id).map(x=>[x.id,x.arvore+' / '+x.ramo+' · '+x.carta.nome]),n?.dependencias);
    const externas=escolhas('Outras cartas ou habilidades já possuídas (opcional)',[...e.cartas.filter(c=>!c.basica),...modelos,...modelos.flatMap(m=>m.habilidades)]
        .filter(c=>!usados.has(c.id)&&!origens.has(c.id)&&c.id!==n?.carta_id).map(c=>[c.id,c.nome]),n?.cartas);
    const visivel=marcar('Revelar aos jogadores','sim',n?.visivel ?? false);
    const ativa=marcar('Permitir novas aquisições','sim',n?.ativa ?? true);
    mesa.abrirFormulario(n?'Editar '+n.carta.nome:'Cadastrar nó da árvore',[
      campo('Carta ou modelo estrutural exclusivo',carta,'Crie passivos e ações filhas em Cartas estruturais; use um modelo independente por nó.'),
      grupo('rpg9-grade',campo('Árvore',arvore),campo('Ramo',ramo),campo('Ordem visual',ordem),campo('Nível de aquisição',nivel)),
      no('small','Os valores Base são permanentes; valores atuais e modificadores temporários não contam.'),
      grupo('rpg9-grade',...attr.map(([,x])=>x)),deps.campo,externas.campo,visivel,ativa,
      no('small','Editar requisitos não remove aquisições realizadas. A carta do nó não pode ser substituída; desative o nó e crie outro.'),
      botao('Voltar à árvore',()=>abrirArvore(mesa,ficha))
    ],'Salvar nó',()=>mesa.operar('salvar_no_arvore',{id:n?.id,revisao:n?.revisao,carta_id:carta.value,arvore:arvore.value,ramo:ramo.value,
      ordem:ordem.valueAsNumber,nivel:nivel.valueAsNumber,atributos:Object.fromEntries(attr.map(([id,c])=>[id,c.querySelector('input')]).filter(([,x])=>x.value!=='').map(([id,x])=>[id,x.valueAsNumber])),
      dependencias:deps.ler(),cartas:externas.ler(),visivel:visivel.querySelector('input').checked,ativa:ativa.querySelector('input').checked}));
}

function confirmar(mesa, ficha, n, excepcional, enviarIntervencao) {
    const enviar = enviarIntervencao?.(ficha);
    const motivo=entrada('textarea','',{rows:3,maxLength:1000,required:true});
    const aceite=marcar('Confirmo a concessão apesar dos requisitos pendentes','sim',false);
    const check=aceite.querySelector('input');check.required=true;
    mesa.abrirFormulario((excepcional?'Conceder excepcionalmente':'Adquirir')+' · '+n.carta.nome,[
      no('p',ficha.nome+' · '+rotulo(n.carta)),
      no('p',estrutura(n.carta)?'Ficará disponível na ficha sem equipar ou sortear. As ações ativas mantêm seus custos de uso.':'O exemplar será recebido no Monte, sujeito às regras normais de preparação e uso.'),
      no('small','Aquisição explícita, sem gastar PE, PA ou outras reservas.'),
      ...(excepcional?[campo('Motivo da intervenção',motivo),aceite]:[]),
      botao('Voltar à árvore',()=>abrirArvore(mesa,ficha.id,enviarIntervencao))
    ],excepcional?'Confirmar exceção':'Confirmar aquisição',()=>{
      const dados={ficha_id:ficha.id,no_id:n.id,revisao:n.revisao,excecao:excepcional,...(excepcional&&{motivo:motivo.value,confirmar:check.checked})};
      return enviar ? enviar(dados) : mesa.operar('adquirir_no_arvore',dados);
    });
}

export async function abrirArvore(mesa,fichaId,enviarIntervencao) {
    const e=mesa.estado;
    const fichas=e.fichas.filter(f=>permitido(e,f));
    const ficha=fichas.find(f=>f.id===fichaId) ?? (!e.mestre?fichas[0]:null);
    if (!ficha&&!e.mestre) return;
    const painel=grupo('rpg9-pilha',no('p','Carregando árvore…'));
    mesa.abrirDialogo('Árvores de habilidades'+(ficha?' · '+ficha.nome:''),painel);
    try {
        const nos=await consultar(mesa,ficha?.id);
        if (!painel.isConnected || !mesa.dialogo.open) return;
        const escolher=seletor([['','Catálogo da campanha'],...fichas.map(f=>[f.id,f.nome])],ficha?.id ?? '');
        escolher.addEventListener('change',()=>abrirArvore(mesa,escolher.value,enviarIntervencao));
        const filtro=seletor([['','Todas as árvores'],...[...new Set(nos.map(n=>n.arvore))].map(a=>[a,a])]);
        const grade=grupo('rpg9-pilha');
        painel.replaceChildren(grupo('rpg9-acoes',...(e.mestre&&!enviarIntervencao?[campo('Ficha',escolher),botao('Cadastrar nó',()=>editar(mesa,nos,null,ficha?.id),'rpg9-primario')]:[]),
            campo('Árvore',filtro),botao('Atualizar',()=>abrirArvore(mesa,ficha?.id,enviarIntervencao))),
            ...(ficha?.xp_progressao?[grupo('rpg9-acoes',no('small','Nível '+ficha.nivel+' · '+resumoXP(ficha.xp_progressao)),botao('Experiência',()=>abrirExperiencia(mesa,ficha.id)))]:[]),
            ...(ficha?[no('small',nos.filter(n=>n.ativa&&n.visivel&&!n.adquirida&&n.requisitos.every(r=>r.ok)).length+' habilidade(s) disponíveis para aquisição explícita.')]:[]),
            no('small','Aquisição: todos os requisitos devem ser cumpridos. O custo e os requisitos de uso estão na carta. Atributos Base, sem modificadores temporários.'),grade);
        function renderizar() {
            grade.replaceChildren();
            const lista=nos.filter(n=>!filtro.value||n.arvore===filtro.value);
            for (const arvore of new Set(lista.map(n=>n.arvore))) {
                const grupoArvore=lista.filter(n=>n.arvore===arvore);
                const secao=grupo('rpg9-pilha',no('h3',arvore));
                for (const ordem of [...new Set(grupoArvore.map(n=>n.ordem))].sort((a,b)=>a-b)) {
                    const linha=grupo('rpg9-arvore-grade');
                    for (const n of grupoArvore.filter(n=>n.ordem===ordem)) {
                        const atende=Boolean(ficha)&&n.requisitos.every(r=>r.ok);
                        const livre=n.ativa&&n.visivel&&atende&&!n.adquirida;
                        const status=n.adquirida?'Adquirida':!n.ativa?'Desativada':!ficha?'Configuração':livre?'Disponível':'Bloqueada';
                        const card=grupo('rpg9-bloco rpg9-arvore-no',no('small',n.ramo+' · Ordem '+n.ordem),no('strong',n.carta.nome),
                            no('span',status,'rpg9-arvore-status'),no('small',rotulo(n.carta)+(n.visivel?'':' · Reservada')));
                        card.dataset.estado=n.adquirida?'adquirida':livre?'livre':'bloqueada';
                        card.id='arvore-no-'+n.id;card.tabIndex=-1;
                        if (ficha) for (const r of n.requisitos) {
                            const destino=nos.find(x=>x.id===r.no_id);
                            const texto=(r.ok?'✓ ':'○ ')+r.texto;
                            card.append(destino?botao(texto,()=>{if(filtro.value&&filtro.value!==destino.arvore){filtro.value='';renderizar();}
                                const alvo=grade.querySelector('#arvore-no-'+destino.id);alvo?.scrollIntoView({block:'nearest'});alvo?.focus();}):no('small',texto));
                        }
                        else if(e.mestre) card.append(no('small','Nível '+n.nivel+' · '+Object.entries(n.atributos).map(([a,v])=>a+' Base ≥ '+v).join(' · ')),
                            ...n.dependencias.map(id=>no('small','↳ '+(nos.find(x=>x.id===id)?.carta.nome??'Nó indisponível'))),
                            ...n.cartas.map(id=>no('small','Carta: '+([...e.cartas,...(e.estruturas??[]),...(e.estruturas??[]).flatMap(m=>m.habilidades)].find(c=>c.id===id)?.nome??'Indisponível'))));
                        const detalhes=no('details'); detalhes.append(no('summary','Consultar regras e custos'),regras(mesa,n.carta));card.append(detalhes);
                        if (livre) card.append(botao('Adquirir',()=>confirmar(mesa,ficha,n,false,enviarIntervencao),'rpg9-primario'));
                        if(e.mestre) {
                            if(!enviarIntervencao) card.append(botao('Editar nó',()=>editar(mesa,nos,n,ficha?.id)));
                            if(ficha&&n.ativa&&!n.adquirida&&!livre) card.append(botao('Conceder excepcionalmente',()=>confirmar(mesa,ficha,n,true,enviarIntervencao)));
                            if(n.registro?.excepcional) card.append(no('small','Concessão excepcional: '+n.registro.motivo));
                        }
                        linha.append(card);
                    }
                    secao.append(linha);

                }
                grade.append(secao);
            }
            if(!lista.length)grade.append(no('p','Nenhuma habilidade disponível nesta árvore.'));
        }
        filtro.addEventListener('change',renderizar);renderizar();
    } catch (erro) {
        if (painel.isConnected) painel.replaceChildren(no('p',erro.message||'Árvore indisponível.'),botao('Tentar novamente',()=>abrirArvore(mesa,fichaId,enviarIntervencao)));
    }
}
