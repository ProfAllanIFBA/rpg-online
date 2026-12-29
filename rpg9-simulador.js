import {no,grupo,botao,campo,entrada,seletor,limitesDeUso,paPorTurno} from './rpg9-ui.js?v=8';
import {atributos,reservas,limitesFaixas,teste,disputa,distribuicao,afinidades,redutor,custoPE,ganhoPE,somarModificadores,plano,inteiro} from './rpg9-simulador-motor.js?v=1';
import {categoria} from './rpg9-disponibilidade.js?v=18';
import {consumoPorUso} from './rpg9-simbolos.js?v=7';
const fmt=n=>Number(n).toLocaleString('pt-BR',{maximumFractionDigits:3});
const pct=(n,d)=>fmt(100*n/d)+'%';
const grade=(...e)=>grupo('rpg9-grade',...e);
const pilha=(...e)=>grupo('rpg9-pilha',...e);
const linha=(...e)=>grupo('rpg9-acoes',...e);
const num=(v,min=-9999,max=9999)=>entrada('number',v,{min,max,step:1,required:true});
const ler=e=>inteiro(e.valueAsNumber,Number(e.min),Number(e.max));
const check=(v=false)=>entrada('checkbox','',{checked:v});
const detalhe=(titulo,...e)=>{const d=no('details');d.append(no('summary',titulo),...e);return d;};
const opcoesAtributos=[['','Sem atributo'],...atributos.map(k=>[k,k])];
const reservaOpts=reservas.map(k=>[k,k]);
const preparo=(c)=>({id:c.id,nome:c.nome,tipo:c.tipo,pa:c.pa??0,categoria_id:categoria(c),limite_uso:c.limite_uso??(c.pa===0?'livre':'repetir'),max_usos_turno:c.max_usos_turno,max_usos_cena:c.max_usos_cena,
    uso:{custo:{...c.uso?.custo},consumo:consumoPorUso(c),aparar:c.uso?.aparar?{...c.uso.aparar}:undefined}});
function tabela(cab,linhas){
    const t=no('table',null,'rpg9-tabela'),h=no('thead'),tr=no('tr');
    cab.forEach(v=>{const th=no('th',v);th.scope='col';tr.append(th);});h.append(tr);t.append(h);
    const b=no('tbody');for(const row of linhas){const r=no('tr');row.forEach(v=>r.append(no('td',String(v))));b.append(r);}t.append(b);return t;
}
function barras(linhas,total){
    return pilha(...linhas.map(([rotulo,n])=>{
        const p=no('progress');p.max=total;p.value=n;p.setAttribute('aria-label',rotulo+' '+pct(n,total));p.style.width='100%';
        return grupo('rpg9-bloco',grupo('rpg9-linha',no('strong',rotulo),no('span',fmt(n)+' / '+fmt(total)+' · '+pct(n,total))),p);
    }));
}
function seletorDados(lista,descricao){
    return seletor([['',descricao],...lista.map(c=>[c.id,c.nome+' · '+(c.estrutural??c.modelo_tipo??c.tipo??'')])],'');
}
function copiarFicha(f,estruturas,cartas){
    const modelos=estruturas.filter(m=>[f.raca_id,f.arquetipo_id,...(f.modelos_adquiridos??[])].includes(m.id));
    const equipamentos=cartas.filter(c=>f.estoque?.[c.id]?.empunhada&&f.estoque[c.id].quantidade>0&&!f.estoque[c.id].preparo&&f.mao?.includes(c.id)&&!f.descarte?.includes(c.id)&&
        (f.tipo!=='jogador'||f.nivel>=(c.uso?.nivel_minimo??1)));
    return {modelos,equipamentos};
}
export function abrirSimulador(mesa){
    if(!mesa.estado.mestre||mesa.estado.modo!=='rpg9')return;
    const sala=mesa.sala;
    const e=mesa.estado;
    // Copiar exclusivamente a projeção já autorizada; não conservar referência à mesa dentro dos cálculos.
    const estruturas=structuredClone(e.estruturas??[]);
    const cartas=[...new Map(structuredClone([...(e.cartas??[]),...estruturas.flatMap(m=>m.habilidades??[])]).map(c=>[c.id,c])).values()];
    const fichas=[...new Map(structuredClone([...(e.fichas??[]),...(e.modelos_personagem??[])]).map(f=>[f.id,f])).values()];
    const fontes=[...cartas,...estruturas].filter(c=>Object.keys(c.efeito_equipado??{}).length||Object.keys(c.uso?.afinidades??{}).length);
    const tecnicas=structuredClone(e.duplas?.tecnicas??[]);
    const faces=num(e.faces_dado??20,3,9999);
    const resultado=pilha();resultado.setAttribute('aria-live','polite');
    const aviso=no('p','');aviso.setAttribute('role','alert');
    let worker=null;
    const valido=()=>mesa.sala===sala&&mesa.estado.mestre&&mesa.estado.modo==='rpg9';
    function cancelar(){if(worker){worker.terminate();worker=null;}}
    function executar(fn){
        if(!valido()){cancelar();aviso.textContent='A mesa ou a autorização mudou. Feche e reabra o simulador.';return;}
        cancelar();aviso.textContent='';resultado.replaceChildren();
        try{fn();}catch(err){aviso.textContent=err.message;}
    }
    function perfil(nome){
        const rotulo=entrada('text',nome,{maxLength:80});
        const ficha=seletorDados(fichas,'Ficha ou modelo (opcional)'), carta=seletorDados(cartas,'Carta ou habilidade (opcional)');
        const defesaRef=seletorDados(cartas.filter(c=>c.uso?.aparar),'Defesa com carta (opcional)');
        const nivel=num(1,1,999),pa=num(2,0,9999),estrutura=num(0,0,9999);
        const rec=Object.fromEntries(reservas.map(k=>[k,num(10,-9999,9999)]));
        const base=Object.fromEntries(atributos.map(k=>[k,num(0)]));
        const atual=Object.fromEntries(atributos.map(k=>[k,num(0)]));
        const mod=Object.fromEntries(atributos.map(k=>[k,num(0)]));
        const atrAcerto=seletor(opcoesAtributos,'F'),atrEfeito=seletor(opcoesAtributos,''),atrDef=seletor(opcoesAtributos,'A'),atrDefCarta=seletor(opcoesAtributos,'A');
        const bonusAcerto=num(0),bonusEfeito=num(0),bonusDef=num(0),bonusDefCarta=num(0),nd=num(10,-100000,100000);
        const nivelAcerto=check(),nivelEfeito=check(),rolarAcerto=check(true);
        const valores=[1,2,3].map(v=>num(v,0,9999));
        const destino=seletor(reservaOpts,'FV'),etiquetas=entrada('text','',{placeholder:'ex.: fogo, gelo'});
        const afImune=check(),afCond=check(),afRed=num(0,0,9999),afAmp=num(0,0,9999),afRes=num(0);
        const custo=num(1,0,9999),cat=entrada('text','arma',{maxLength:80}),limite=seletor(limitesDeUso,'repetir');
        const teto=num(0,0,9999),tetoCena=num(0,0,9999),cargas=num(0,0,9999),consumo=num(0,0,9999);
        const custos=Object.fromEntries(reservas.map(k=>[k,num(0,0,9999)]));
        const nAcoes=num(2,0,10),def=seletor([['livre','Rolagem direta (livre)'],['carta','Defesa com carta'],['nenhuma','Não reagir']],'livre');
        const fallback=seletor([['livre','Rolagem direta livre'],['nenhuma','Não reagir']],'livre');
        const paDef=num(0,0,9999),progDef=check(true),confirmarParcial=check(false);
        const fonte=seletorDados(fontes,'Escolher fonte de bônus/afinidade');
        const selecionadas=new Map(),listaFontes=pilha(),notas=no('p','Configuração experimental, sem vínculo com uma ficha real.');
        const infoCarta=no('p'),infoDef=no('p'),infoFontes=no('p');
        let fonteFicha={},afinidadesCopiadas=[],idsCopiados=new Set(),cartaOriginal=null,defOriginal=null,limitesDef={};
        function renderFontes(){
            listaFontes.replaceChildren(...[...selecionadas.values()].map(c=>grupo('rpg9-bloco',no('strong',c.nome),
                no('small',Object.entries(c.efeito_equipado??{}).map(([k,v])=>k+' '+v).join(' · ')||'Afinidades'),
                botao('Remover',()=>{selecionadas.delete(c.id);renderFontes();}))));
            infoFontes.textContent='Bônus experimentais: '+(Object.entries(somarModificadores([...selecionadas.values()].map(c=>c.efeito_equipado))).map(([k,v])=>k+' '+(v>=0?'+':'')+v).join(' · ')||'nenhum');
        }
        function copiar(){
            const f=fichas.find(f=>f.id===ficha.value);if(!f)return;
            const vinc= copiarFicha(f,estruturas,cartas);
            rotulo.value=f.nome;nivel.value=f.nivel??1;pa.value=Math.max(0,(Number.isFinite(f.pa_turno)?paPorTurno(f):2+Math.floor(((f.nivel??1)-1)/3))-(f.pa_reservado??0));
            for(const k of atributos){base[k].value=f.atributos?.[k]??0;atual[k].value=f.atuais?.[k]??f.atributos?.[k]??0;mod[k].value=f.ajustes_ativos?.[k]?.delta??0;}
            for(const k of reservas)rec[k].value=f.forcas?.[k]?.atual??0;
            fonteFicha=f.afinidades??{};
            afinidadesCopiadas=[...vinc.modelos,...vinc.equipamentos].map(c=>c.uso?.afinidades??{});
            idsCopiados=new Set([...vinc.modelos,...vinc.equipamentos,...(f.mao??[])].map(c=>typeof c==='string'?c:c.id));
            selecionadas.clear();renderFontes();
            const prot=vinc.equipamentos.find(c=>c.uso?.estrutura);
            estrutura.value=prot?f.estoque[prot.id].estrutura??prot.uso.estrutura:0;
            notas.textContent='Cópia de '+f.nome+'; Base, Atual, ajustes efetivos já calculados, reservas registradas e PA por turno líquido. Afinidades de ficha e vínculos carregados; proteção '+(prot?.nome??'não selecionada')+'. Novas fontes abaixo são adicionais: não escolha novamente as já ativas. Confira requisitos, bloqueios e proteção antes de simular.';
            if(carta.value)copiarCarta();
        }
        function copiarCarta(){
            const c=cartas.find(c=>c.id===carta.value);if(!c)return;
            cartaOriginal=c;const f=fichas.find(f=>f.id===ficha.value);
            const stock=f?.estoque?.[c.id];
            atrAcerto.value=c.atributo_acerto??'';atrEfeito.value=c.atributo??'';
            bonusAcerto.value=c.bonus_acerto??0;bonusEfeito.value=c.bonus_efeito??0;
            nivelAcerto.checked=Boolean(c.nivel_acerto);nivelEfeito.checked=Boolean(c.nivel_efeito);rolarAcerto.checked=Boolean(c.rolar_acerto);
            valores.forEach((v,i)=>v.value=Math.max(0,(c.faixas?.[i]??0)-(c.uso?.desgaste==='faixas'?(stock?.desgaste??0):0)));
            destino.value=c.uso?.consequencia?.reserva_dano??'FV';
            etiquetas.value=(c.uso?.consequencia?.etiquetas_dano??[]).join(', ');
            custo.value=c.pa??0;cat.value=categoria(c);limite.value=c.limite_uso??(c.pa===0?'livre':'repetir');
            teto.value=c.max_usos_turno??0;tetoCena.value=c.max_usos_cena??0;
            consumo.value=consumoPorUso(c);cargas.value=stock?.quantidade??c.uso?.cargas??0;
            for(const k of reservas)custos[k].value=c.uso?.custo?.[k]??0;
            confirmarParcial.checked=false;
            infoCarta.textContent=c.nome+' · '+(c.faixas?'1d* copiado':'sem faixas de dano')+' · '+(c.uso?.consequencia?.reserva_dano?'reserva '+destino.value:'sem consequência direta de dano')+'. '+(c.texto??'');
        }
        function copiarDefesa(){
            const c=cartas.find(c=>c.id===defesaRef.value);if(!c)return;
            defOriginal=c;const a=c.uso.aparar,stock=fichas.find(f=>f.id===ficha.value)?.estoque?.[c.id];
            atrDefCarta.value=a.atributo??'';bonusDefCarta.value=c.uso?.desgaste==='defesa'?Math.max(0,(a.bonus??0)-(stock?.desgaste??0)):a.bonus??0;
            paDef.value=a.pa??0;progDef.checked=Boolean(a.progressivo);def.value='carta';
            limitesDef={limite_uso:c.limite_uso,max_usos_turno:c.max_usos_turno,max_usos_cena:c.max_usos_cena};
            infoDef.textContent=c.nome+' · Defesa de referência; confira disponibilidade, desgaste e requisitos.';
        }
        const fontesAtuais=detalhe('Fontes experimentais adicionais',campo('Carta, raça, arquétipo ou nó de árvore',fonte),botao('Adicionar fonte',()=>{const f=fontes.find(c=>c.id===fonte.value);if(f){if(idsCopiados.has(f.id)){infoFontes.textContent='Fonte já presente na cópia; não será duplicada. Para experimentar sem essa fonte, use um perfil novo.';return;}selecionadas.set(f.id,f);renderFontes();}}),infoFontes,listaFontes);
        const painel=pilha(no('h3',nome),campo('Nome da configuração',rotulo),campo('Ficha / bestiário',ficha),botao('Copiar ficha / modelo',copiar),notas,
            detalhe('Atributos, reservas e PA',grade(campo('Nível',nivel),campo('PA disponível por turno',pa),...reservas.map(k=>campo(k,rec[k])),campo('Estrutura de proteção FV',estrutura)),no('small','Base para PE; Atual + ajuste + fontes experimentais para as rolagens. PA e reservas são valores de partida; ajuste manualmente efeitos contínuos de reservas.'),tabelaAtributos(),fontesAtuais),
            campo('Carta / habilidade',carta),botao('Copiar carta',copiarCarta),infoCarta,
            detalhe('Acerto / teste e dano',grade(campo('Rolar acerto (1d)',rolarAcerto),campo('Atributo de acerto',atrAcerto),campo('Bônus de acerto',bonusAcerto),campo('Somar nível ao acerto',nivelAcerto),campo('ND do teste',nd)),
                grade(...valores.map((v,i)=>campo('Faixa '+['I','II','III'][i],v)),campo('Atributo de efeito',atrEfeito),campo('Bônus de efeito',bonusEfeito),campo('Somar nível ao efeito',nivelEfeito),campo('Reserva atingida',destino),campo('Etiquetas de dano',etiquetas))),
            detalhe('Custos e repetição',grade(campo('PA base',custo),campo('Categoria de ação',cat),campo('Modo de repetição',limite),campo('Teto por turno (0 = sem teto)',teto),campo('Teto por cena (0 = sem teto)',tetoCena),...reservas.map(k=>campo('Custo '+k,custos[k])),campo('Cargas iniciais',cargas),campo('Consumo por uso',consumo),campo('Ações por turno',nAcoes))),
            detalhe('Defesa e afinidades',campo('Estratégia de defesa',def),grade(campo('Atributo defesa livre',atrDef),campo('Bônus defesa livre',bonusDef)),
                campo('Carta de defesa',defesaRef),botao('Copiar defesa',copiarDefesa),infoDef,
                grade(campo('Atributo defesa com carta',atrDefCarta),campo('Bônus defesa com carta',bonusDefCarta),campo('PA base da defesa',paDef),campo('Defesa progressiva',progDef),campo('Se defesa com carta indisponível',fallback)),
                no('small','Afinidades manuais aplicadas a todo dano recebido neste ensaio, além das fontes por etiqueta copiadas.'),grade(campo('Imunidade',afImune),campo('Redução',afRed),campo('Amplificação',afAmp),campo('Ajuste de resistência',afRes),campo('Protege condição',afCond))),
            campo('Aceitar apenas a parcela básica de carta complexa no combate',confirmarParcial,'Não executa efeitos independentes, condições, gatilhos, recargas narrativas, áreas ou arbitragem.'));
        function tabelaAtributos(){
            const linhas=atributos.map(k=>grupo('rpg9-bloco',no('strong',k),grade(campo('Base '+k,base[k]),campo('Atual '+k,atual[k]),campo('Ajuste '+k,mod[k]))));
            return grade(...linhas);
        }
        function lerPerfil(){
            const fontesExtras=[...selecionadas.values()];
            const extras=somarModificadores(fontesExtras.map(c=>c.efeito_equipado));
            const efetivos=Object.fromEntries(atributos.map(k=>[k,ler(atual[k])+ler(mod[k])+(extras[k]??0)]));
            const a=k=>efetivos[k]??0,lv=ler(nivel);
            const et=[...new Set(etiquetas.value.split(',').map(s=>s.trim().toLowerCase()).filter(Boolean))];
            if(et.length>12||et.some(s=>!(/^[a-z0-9][a-z0-9-]{0,59}$/).test(s)))throw Error('Use até 12 etiquetas válidas separadas por vírgula.');
            const carte={id:cartaOriginal?.id??nome+'-acao',nome:cartaOriginal?.nome??'Ação experimental',pa:ler(custo),categoria_id:cat.value||'outro',limite_uso:limite.value,max_usos_turno:ler(teto)||null,max_usos_cena:ler(tetoCena)||null,
                uso:{custo:Object.fromEntries(reservas.map(k=>[k,ler(custos[k])])),consumo:ler(consumo)},cargasIniciais:ler(cargas)};
            const cdef={id:defOriginal?.id??nome+'-defesa',nome:defOriginal?.nome??'Defesa experimental',...limitesDef,uso:{aparar:{pa:ler(paDef),progressivo:progDef.checked}}};
            const u=cartaOriginal?.uso??{},con=u.consequencia??{};
            const complexa=cartaOriginal&&(!cartaOriginal.faixas||!con.reserva_dano||cartaOriginal.pa==null||u.recarga||u.gatilhos?.length||u.desgaste||u.destino||cartaOriginal.invocacao||con.independentes?.length||con.resistencia||con.ajustes||con.restricoes||u.independentes?.length||cartaOriginal.tatica||con.duracao||con.latencia);
            const dcomplexa=defOriginal&&(defOriginal.uso?.desgaste||defOriginal.uso?.recarga||defOriginal.uso?.gatilhos?.length);
            const fontesAfinidade=[fonteFicha,...afinidadesCopiadas,...fontesExtras.map(c=>c.uso?.afinidades??{})];
            // Etiqueta sintética só local para os controles universais manuais.
            fontesAfinidade.push({'@simulador-manual':{imune:afImune.checked,protege_condicao:afCond.checked,reducao:ler(afRed),amplificacao:ler(afAmp),resistencia:ler(afRes)}});
            return {nome:rotulo.value||nome,pa:Math.max(0,ler(pa)+(extras.PA??0)),...Object.fromEntries(reservas.map(k=>[k,ler(rec[k])+(extras[k]??0)])),estrutura:ler(estrutura),nivel:lv,efetivos,
                base:Object.fromEntries(atributos.map(k=>[k,ler(base[k])])),nd:ler(nd),acerto:a(atrAcerto.value)+ler(bonusAcerto)+(nivelAcerto.checked?lv:0),efeito:a(atrEfeito.value)+ler(bonusEfeito)+(nivelEfeito.checked?lv:0),
                rolarAcerto:rolarAcerto.checked,faixas:valores.map(ler),destino:destino.value,etiquetas:[...et,'@simulador-manual'],fontesAfinidade,carta:carte,cartaDefesa:cdef,
                defesa:def.value,fallback:fallback.value,defesaLivre:a(atrDef.value)+ler(bonusDef),defesaCarta:a(atrDefCarta.value)+ler(bonusDefCarta),acoes:ler(nAcoes),
                parcial:Boolean(complexa||dcomplexa)&&!confirmarParcial.checked,
                avisoParcial:Boolean(complexa||dcomplexa),fonteCarta:cartaOriginal?.id,fonteFicha:ficha.value};
        }
        return {painel,ler:lerPerfil};
    }
    const a=perfil('Configuração A'),b=perfil('Configuração B');
    const perfis=()=>[a.ler(),b.ler()];
    function exatos(){
        const x=ler(faces),p=perfis(),l=limitesFaixas(x);
        resultado.append(no('h3','Resultados exatos · d'+x),tabela(['Faixa','Faces naturais','Contagem','Probabilidade'],['I','II','III'].map((s,i)=>[s,(l[i]+1)+'–'+l[i+1],l[i+1]-l[i],pct(l[i+1]-l[i],x)])));
        const r=p.map(z=>redutor(z)),d=disputa(x,p[0].acerto+r[0],p[1].acerto+r[1]);
        resultado.append(no('h4','Disputa entre as configurações (empate separado)'),barras([[p[0].nome+' vence',d.vitoria],['Empate',d.empate],[p[1].nome+' vence',d.derrota]],d.total));
        for(let i=0;i<2;i++){
            const z=p[i],out=p[1-i],af=afinidades(out.fontesAfinidade,z.etiquetas),t=teste(x,z.acerto+r[i],z.nd);
            const def=out.defesa==='carta'?out.defesaCarta:out.defesaLivre;
            const ac=z.rolarAcerto&&out.defesa!=='nenhuma'?disputa(x,z.acerto+r[i],def+r[1-i]):{vitoria:1,total:1};
            const dis=distribuicao(x,z.faixas,z.efeito,r[i],af,z.destino==='FV'?out.estrutura:0);
            const res=teste(x,out.defesaLivre+r[1-i]+af.resistencia,z.nd);
            resultado.append(grupo('rpg9-bloco',no('h4',z.nome+' → '+out.nome),
                no('p','Teste: 1d '+(z.acerto+r[i]>=0?'+':'')+(z.acerto+r[i])+' contra ND '+z.nd+' · '+t.sucessos+'/'+x+' = '+pct(t.sucessos,x)),
                barras([['Sucesso',t.sucessos],['Falha',t.falhas]],x),
                no('p','Acerto contra a defesa escolhida (empate defende): '+pct(ac.vitoria,ac.total)+' · sem verificar saldo nesta análise.'),
                no('p','Resistência ilustrativa: defesa livre do alvo + ajuste por etiqueta contra a ND do teste: '+pct(res.sucessos,x)+(af.protege_condicao?' · protege condição por etiqueta':'')),
                no('p','Dano se acertar: mínimo '+dis.min+' · máximo '+dis.max+' · médio '+fmt(dis.media)+' '+z.destino+' · bruto médio '+fmt(dis.mediaBruta)+' · por tentativa '+fmt(dis.media*ac.vitoria/ac.total)),
                no('small','Imune '+(af.imune?'sim':'não')+' · redução '+af.reducao+' · amplificação '+af.amplificacao+' · proteção FV '+(z.destino==='FV'?out.estrutura:0)),
                tabela(['Faixa ajustada','Ocorrências','Probabilidade'],dis.faixas.map((n,j)=>[['I','II','III'][j],n,pct(n,x)])),
                no('strong','Distribuição do dano líquido se acertar'),barras(dis.resultados.map(([v,n])=>[v+' '+z.destino,n]),x),
                no('strong','Distribuição por tentativa (inclui falha de acerto)'),barras([...new Map([...dis.resultados.map(([v,n])=>[v,n*ac.vitoria]),[0,(dis.resultados.find(([v])=>v===0)?.[1]??0)*ac.vitoria+x*(ac.total-ac.vitoria)]])].sort((a,b)=>a[0]-b[0]).filter(([,n])=>n>0).map(([v,n])=>[v+' '+z.destino,n]),x*ac.total),
                tabela(['Atributo','Base','Efetivo'],atributos.map(k=>[k,z.base[k],z.efetivos[k]]))));
        }
        if(p.some(z=>reservas.some(k=>z[k]<=-5)))resultado.append(no('p','Atenção: uma configuração está fora de jogo (reserva ≤ −5). Resultados de probabilidade são hipotéticos, não uma ação permitida.'));
    }
    function custos(){
        const p=perfis(),conta=turnosCustos.checked;resultado.append(no('h3','Custos exatos · '+(conta?'um turno':'sem contagem de PA')+', recursos iniciais'));
        for(const z of p){
            const r=plano(z,Array.from({length:z.acoes},()=>({carta:z.carta})),conta);
            const def=plano(z,Array.from({length:z.acoes},()=>({carta:z.cartaDefesa,defesa:true})),conta);
            for(const [titulo,res] of [['Ação repetida',r],['Defesa com carta (isolada)',def]]){
                resultado.append(no('h4',z.nome+' · '+titulo),tabela(['Uso','PA','FV/FM/FE','PA restante','Resultado'],res.linhas.map(l=>[l.i,fmt(l.pa),reservas.map(k=>l.custos[k]).join('/'),fmt(l.restante),l.ok?'Aceito':l.motivo])),
                    no('p','Total efetivamente gasto: '+Object.entries(res.gasto).map(([k,v])=>v+' '+k).join(' · ')));
            }
        }
        const seq=sequencia.value.trim().toUpperCase().split(/[\s,;]+/).filter(Boolean);
        if(seq.length>30||seq.some(k=>!['A','B','D','L'].includes(k)))throw Error('Sequência: use até 30 letras A, B, D ou L separadas por espaço.');
        if(seq.length){
            const movimentos=seq.filter(k=>k!=='L').map(k=>k==='D'?{carta:p[0].cartaDefesa,defesa:true}:{carta:p[k==='A'?0:1].carta});
            const r=plano(p[0],movimentos,conta);
            resultado.append(no('h4','Combinação no mesmo turno · recursos de A'),no('small','A e B = cartas das duas configurações; D = defesa com carta de A; L = defesa direta livre não contabilizada. Categorias iguais compartilham progressão.'),
                tabela(['Carta','PA','PA restante','Resultado'],r.linhas.map(l=>[l.nome,fmt(l.pa),fmt(l.restante),l.ok?'Aceito':l.motivo])),no('p','Total gasto: '+Object.entries(r.gasto).map(([k,v])=>v+' '+k).join(' · ')));
        }
    }
    const turnosCustos=check(e.turnos_ativos!==false),sequencia=entrada('text','A B A D D L',{maxLength:120});
    const peAtual=num(1,1,999),peFinal=num(5,1,999),peSaldo=num(0,0,99999),peMin=num(e.pe_minimo??2,0,9999),peDiv=num(e.pe_divisor??2,1,9999);
    const peModo=seletor([['proporcional','Proporcional'],['fixo','Fixo']],e.pe_modo??'proporcional'),peAlvos=atributos.map(k=>[k,num(0)]);
    const pePerfil=seletor([['0','Configuração A'],['1','Configuração B']],'0');
    const pePainel=detalhe('Progressão e PE',grade(campo('Configuração',pePerfil),campo('Nível já alcançado',peAtual),campo('Nível pretendido',peFinal),campo('PE disponíveis hoje',peSaldo),campo('Modo',peModo),campo('Mínimo / fixo',peMin),campo('Divisor',peDiv)),no('small','Informe o maior nível já creditado. Não há crédito repetido por recuperar nível.'),grade(...peAlvos.map(([k,v])=>campo('Base pretendida '+k,v))),botao('Copiar Base e nível',()=>executar(()=>{const z=perfis()[Number(pePerfil.value)];peAtual.value=z.nivel;peFinal.value=z.nivel;peAlvos.forEach(([k,v])=>v.value=z.base[k]);})));
    function progressao(){
        const z=perfis()[Number(pePerfil.value)],ganho=ganhoPE(ler(peAtual),ler(peFinal),ler(peMin),ler(peDiv),peModo.value);
        const linhas=peAlvos.map(([k,v])=>[k,z.base[k],ler(v),custoPE(z.base[k],ler(v))]);
        if(linhas.some(r=>r[2]<r[1]))throw Error('Não reduza Base neste ensaio de evolução; não há restituição de PE por redução.');
        const total=linhas.reduce((s,r)=>s+r[3],0);
        resultado.append(no('h3','Progressão exata · '+z.nome),tabela(['Atributo','Base','Pretendido','PE'],linhas),
            no('p','PE novos '+ganho+' · saldo inicial '+ler(peSaldo)+' · investimento '+total+' · saldo final '+(ler(peSaldo)+ganho-total)),
            no('p',ler(peSaldo)+ganho>=total?'Investimento coberto pelo saldo informado.':'PE insuficientes. Não há compra real.'),
            no('p','PA padrão no nível pretendido: '+(2+Math.floor((ler(peFinal)-1)/3))+' (sem substituição manual).'));
    }
    const tecnica=seletorDados(tecnicas,'Técnica combinada (opcional)');
    function dupla(){
        const t=tecnicas.find(t=>t.id===tecnica.value);if(!t)throw Error('Selecione uma técnica carregada.');
        const p=perfis();resultado.append(no('h3','Técnica combinada · '+t.nome),no('p','Condução fornece rolagem, potência e defesa; apoio contribui e paga os custos. Desfecho adicional não simulado.'));
        for(let i=0;i<2;i++){
            const c=cartas.find(c=>c.id===t.cartas[i]);if(!c)throw Error('Contribuição não está no acervo carregado.');
            const copia=preparo(c);copia.cargasIniciais=0;
            const f=fichas.find(f=>f.id===p[i].fonteFicha);copia.cargasIniciais=f?.estoque?.[c.id]?.quantidade??0;
            const r=plano(p[i],[{carta:copia,adicionais:t.adicionais?.[i]??{}}],turnosCustos.checked);
            const l=r.linhas[0];resultado.append(no('p',(i?'Apoio':'Condução')+' · '+c.nome+' · '+l.pa+' PA + '+reservas.map(k=>l.custos[k]+' '+k).join(' · ')+' · '+(l.ok?'saldo suficiente':l.motivo)));
        }
        resultado.append(no('small','Custos/limites de um primeiro uso. Para cargas, recargas, requisitos e consequências utilize também os controles individuais e a prévia real da técnica.'));
    }
    const turnos=num(10,1,50),amostras=num(1000,1,5000),semente=num(48,0,4294967295),ordem=seletor([['alternada','Alternar prioridade'],['A','A inicia'],['B','B inicia']],'alternada');
    function combate(){
        const p=perfis();if(p.some(z=>z.parcial))throw Error('Carta complexa: revise os campos e marque aceitar parcela básica, ou use configuração experimental.');
        const config={turnos:ler(turnos),amostras:ler(amostras),semente:ler(semente),ordem:ordem.value};
        if(config.amostras*config.turnos*Math.max(1,p[0].acoes+p[1].acoes)>1500000)throw Error('Reduza amostras, turnos ou ações (limite local de 1,5 milhão de tentativas).');
        resultado.append(no('p','Calculando estimativa local…'),botao('Cancelar',()=>{cancelar();resultado.replaceChildren(no('p','Ensaio cancelado.'));}));
        worker=new Worker(new URL('./rpg9-simulador-worker.js?v=1',import.meta.url),{type:'module'});
        worker.onmessage=({data})=>{
            cancelar();if(!valido()||!resultado.isConnected)return;resultado.replaceChildren();
            if(data.erro){aviso.textContent=data.erro;return;}
            const r=data;resultado.append(no('h3','Estimativa aleatória · '+fmt(r.amostras)+' combates'),no('p','Semente '+r.semente+' · '+fmt(r.turnosMedios)+' turnos médios. Fora de jogo: alguma reserva ≤ −5. Sem vencedor ao limite = inconclusivo.'),
                barras([[p[0].nome+' vence',r.perfis[0].vitorias],[p[1].nome+' vence',r.perfis[1].vitorias],['Ambos fora',r.ambos],['Inconclusivo',r.indefinidos]],r.amostras),
                tabela(['Média por ensaio',p[0].nome,p[1].nome],[...['ataques','acertos','recebido','FV','FM','FE','PA','estrutura'].map(k=>[k,...r.perfis.map(z=>fmt(z[k]/r.amostras))]),...['PA',...reservas].map(k=>['Gasto '+k,...r.perfis.map(z=>fmt(z.gasto[k]/r.amostras))])]),
                detalhe('Distribuição de duração',barras(r.duracoes.map(([t,n])=>[t+' turno(s)',n]),r.amostras)));
        };
        worker.onerror=()=>{cancelar();aviso.textContent='Falha no processador local de combate.';resultado.replaceChildren();};
        worker.postMessage({x:ler(faces),perfis:p,config});
    }
    const raiz=pilha(no('p','Laboratório local e descartável. Nenhuma rolagem, gasto ou histórico é enviado à campanha. Os valores iniciais são ilustrativos; o dado começa com a configuração da mesa.'),campo('Faces do dado fundamental experimental',faces),
        no('small','Altere os parâmetros de A e B e escolha uma análise. Valores copiados são instantâneos editáveis, não atualizam a origem.'),
        grupo('rpg9-simulador-perfis',a.painel,b.painel),
        linha(botao('Probabilidades e dano',()=>executar(exatos),'rpg9-primario')),
        detalhe('Custos de ações e combinações',campo('Contabilizar PA por turno',turnosCustos),campo('Sequência experimental com recursos de A',sequencia,'A/B = cartas, D = defesa com carta A, L = defesa direta livre.'),botao('Custos de PA e reservas',()=>executar(custos))),
        pePainel,botao('Calcular progressão',()=>executar(progressao)),
        detalhe('Técnicas combinadas',campo('Técnica cadastrada',tecnica),botao('Comparar custos das contribuições',()=>executar(dupla))),
        detalhe('Simular combate',grade(campo('Turnos máximos',turnos),campo('Número de ensaios',amostras),campo('Semente reproduzível',semente),campo('Prioridade',ordem)),
            no('small','Ações alternadas por bloco de turno, PA reiniciado por turno, reservas e Estrutura consumidas. Sem recuperação, efeitos contínuos, recargas, movimento, desgaste ou múltiplos alvos. Defesa com carta pode recorrer à defesa livre ou não reagir conforme configuração. Dano e acerto usam rolagens independentes.'),
            botao('Simular combate',()=>executar(combate),'rpg9-primario')),aviso,resultado);
    raiz.classList.add('rpg9-simulador');
    const css=no('style');css.textContent='.rpg9-dialogo:has(.rpg9-simulador){width:min(1140px,calc(100% - 16px))}.rpg9-simulador-perfis{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(320px,100%),1fr));gap:14px}.rpg9-simulador-perfis>div{border:1px solid var(--rpg9-borda,#888);border-radius:8px;padding:10px;min-width:0}.rpg9-simulador details{border:1px solid var(--rpg9-borda,#888);padding:8px;margin:4px 0;border-radius:6px;min-width:0}.rpg9-simulador summary{font-weight:600;cursor:pointer}.rpg9-simulador :is(input,select,button,p,td){min-width:0;max-width:100%;overflow-wrap:anywhere}.rpg9-simulador table{font-size:.86rem}.rpg9-simulador progress{height:12px;accent-color:#9a813b}';raiz.prepend(css);
    mesa.abrirDialogo('Simulador de regras e balanceamento',raiz);
    mesa.dialogo?.addEventListener('close',cancelar,{once:true});
}
