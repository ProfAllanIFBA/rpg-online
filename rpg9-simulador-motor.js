// Etapa 48: funções locais. Nenhuma dependência da instância da mesa ou de RPC.
import { calcularUso, categoria } from './rpg9-disponibilidade.js?v=18';
import { custoDeAparo } from './rpg9-aventura.js?v=28';
import { consumoPorUso } from './rpg9-simbolos.js?v=7';

export const reservas = ['FV','FM','FE'];
export const atributos = ['F','A','V','I','P','D','E','C','S'];
export function inteiro(n, min=-9999, max=9999) {
    if (!Number.isSafeInteger(n) || n<min || n>max) throw Error('Informe um inteiro entre '+min+' e '+max+'.');
    return n;
}
export function limitesFaixas(x) {
    inteiro(x,3,9999);
    return [0, Math.floor((3*x+5)/10), Math.floor((7*x+5)/10), x];
}
export function faixa(n,x,redutor=0) {
    const l=limitesFaixas(x);
    // SQL inteiro trunca em direção a zero. Redutor por Forças negativas.
    const v=Math.max(1,n+Math.trunc(redutor*x/10));
    return v<=l[1]?0:v<=l[2]?1:2;
}
export function teste(x,ajuste,nd) {
    limitesFaixas(x); inteiro(ajuste,-1000000,1000000); inteiro(nd,-1000000,1000000);
    let sucessos=0;
    for(let a=1;a<=x;a++) if(a+ajuste>=nd) sucessos++;
    return {sucessos,falhas:x-sucessos,total:x};
}
export function disputa(x,a,b) {
    limitesFaixas(x); inteiro(a,-1000000,1000000); inteiro(b,-1000000,1000000);
    let vitoria=0,empate=0;
    // Para cada face de A, contar as faces inteiras de B estritamente menores ou iguais.
    // É enumeração agrupada das x² combinações equiprováveis, O(x).
    for(let i=1;i<=x;i++){
        const igual=i+a-b;
        vitoria+=Math.max(0,Math.min(x,igual-1));
        empate+=Number(igual>=1&&igual<=x);
    }
    return {vitoria,empate,derrota:x*x-vitoria-empate,total:x*x};
}
export function afinidades(fontes,etiquetas) {
    const r={imune:false,reducao:0,amplificacao:0,resistencia:0,protege_condicao:false};
    for(const f of fontes) for(const et of new Set(etiquetas)){
        const a=f?.[et]; if(!a)continue;
        for(const k of ['imune','protege_condicao']) r[k] ||= Boolean(a[k]);
        for(const k of ['reducao','amplificacao','resistencia']) r[k]+=Number(a[k]??0);
    }
    return r;
}
export function dano(bruto,af={},estrutura=0) {
    const tipificado=bruto===0||af.imune?0:Math.min(2147483647,Math.max(0,bruto-(af.reducao??0))+(af.amplificacao??0));
    const absorvido=Math.min(estrutura,tipificado);
    return {bruto,tipificado,absorvido,liquido:tipificado-absorvido};
}
export function distribuicao(x,valores,ajuste=0,redutor=0,af={},estrutura=0) {
    limitesFaixas(x); const frequencias=new Map(), brutos=new Map(), faixas=[0,0,0]; let soma=0,somaBruta=0;
    for(let i=1;i<=x;i++){
        const f=faixa(i,x,redutor);faixas[f]++;
        const bruto=Math.max(0,valores[f]+ajuste),d=dano(bruto,af,estrutura).liquido;
        frequencias.set(d,(frequencias.get(d)??0)+1);brutos.set(bruto,(brutos.get(bruto)??0)+1);
        soma+=d;somaBruta+=bruto;
    }
    const ordenar=m=>[...m].sort((a,b)=>a[0]-b[0]);
    const resultados=ordenar(frequencias);
    return {faixas,resultados,brutos:ordenar(brutos),min:resultados[0][0],max:resultados.at(-1)[0],media:soma/x,mediaBruta:somaBruta/x,total:x};
}
export function custoPE(de,para) {
    inteiro(de,-9999,9999);inteiro(para,-9999,9999);
    if(para<=de)return 0;
    return Math.max(0,Math.min(para,0)-de)+(Math.max(0,para)*(Math.max(0,para)+1)-Math.max(0,de)*(Math.max(0,de)+1))/2;
}
export function ganhoPE(de,para,minimo,divisor,modo) {
    inteiro(de,1,999);inteiro(para,de,999);inteiro(minimo,0,9999);inteiro(divisor,1,9999);
    let pe=0;for(let n=de+1;n<=para;n++) pe+=modo==='fixo'?minimo:Math.max(minimo,Math.floor(n/divisor));
    return pe;
}
export function somarModificadores(fontes) {
    const total={};
    for(const f of fontes)for(const [k,v] of Object.entries(f??{})) if([...atributos,...reservas,'PA'].includes(k)&&Number.isSafeInteger(v)) total[k]=(total[k]??0)+v;
    return total;
}
export function custoAcao(carta,conta,usos,cena,cat,defesa=false) {
    const regra=defesa?{...carta,limite_uso:'livre'}:carta;
    const u=calcularUso(conta,regra,usos,cena,cat);
    return {...u,custo:Number(defesa?custoDeAparo(carta.uso?.aparar??{}, {usos_categorias_turno:{defesa:cat}},conta):u.custo)};
}
function estado(p) {
    return {pa:p.pa,rec:Object.fromEntries(reservas.map(k=>[k,p[k]])),estrutura:p.estrutura,usos:{},cena:{},cats:{},cargas:{},gasto:{PA:0,FV:0,FM:0,FE:0},ataques:0,acertos:0,recebido:0};
}
function tentativa(s,c,conta,defesa=false,adicionais={}) {
    const id=c.id??'experimental', cat=defesa?'defesa':categoria(c);
    const u=custoAcao(c,conta,s.usos[id]??0,s.cena[id]??0,s.cats[cat]??0,defesa);
    const pa=u.custo+(conta?(adicionais.PA??0):0);
    const custos=Object.fromEntries(reservas.map(k=>[k,(defesa?0:c.uso?.custo?.[k]??0)+(adicionais[k]??0)]));
    const consumo=defesa?0:consumoPorUso(c), disponivel=s.cargas[id]??c.cargasIniciais??0;
    const motivo=u.limite?'Limite '+u.limite:pa>s.pa?'PA insuficiente':reservas.find(k=>custos[k]>0&&custos[k]>s.rec[k]);
    if(motivo||consumo>disponivel)return {ok:false,pa,custos,motivo:motivo||'Cargas insuficientes'};
    s.pa-=pa;s.gasto.PA+=pa;
    for(const k of reservas){s.rec[k]-=custos[k];s.gasto[k]+=custos[k];}
    s.usos[id]=(s.usos[id]??0)+1;s.cena[id]=(s.cena[id]??0)+1;s.cats[cat]=(s.cats[cat]??0)+1;
    if(consumo)s.cargas[id]=disponivel-consumo;
    return {ok:true,pa,custos};
}
export function plano(p,acoes,conta=true) {
    const s=estado(p);
    const linhas=acoes.map(({carta,defesa,adicionais},i)=>{
        const r=tentativa(s,carta,conta,defesa,adicionais);
        return {i:i+1,nome:carta.nome,...r,restante:s.pa};
    });
    return {linhas,restante:{pa:s.pa,...s.rec},gasto:s.gasto};
}
export function gerador(semente) {
    let s=semente>>>0;
    return ()=>{s=(s+0x6D2B79F5)>>>0;let t=s;t=Math.imul(t^(t>>>15),t|1);t^=t+Math.imul(t^(t>>>7),t|61);return ((t^(t>>>14))>>>0)/4294967296;};
}
export const redutor=s=>-reservas.filter(k=>s[k]<0).length;
export const fora=s=>reservas.some(k=>s[k]<=-5);
export function duelo(x,perfis,{turnos=10,amostras=1000,semente=48,ordem='alternada'}={}) {
    limitesFaixas(x);inteiro(turnos,1,50);inteiro(amostras,1,5000);inteiro(semente,0,4294967295);
    const rand=gerador(semente),roll=()=>1+Math.floor(rand()*x);
    const af=perfis.map((p,i)=>afinidades(p.fontesAfinidade??[],perfis[1-i].etiquetas??[]));
    const acumulado=perfis.map(()=>({vitorias:0,ataques:0,acertos:0,recebido:0,FV:0,FM:0,FE:0,PA:0,estrutura:0,gasto:{PA:0,FV:0,FM:0,FE:0}}));
    let ambos=0,indefinidos=0,somaTurnos=0;const duracoes=new Map();
    for(let run=0;run<amostras;run++){
        const s=perfis.map(estado);let t=0;
        while(t<turnos&&!s.some(a=>fora(a.rec))){
            for(let i=0;i<2;i++){s[i].pa=perfis[i].pa;s[i].usos={};s[i].cats={};}
            const ordemTurno=ordem==='B' || (ordem==='alternada'&&(run+t)%2) ? [1,0]:[0,1];
            t++;
            for(const i of ordemTurno){
                const p=perfis[i], q=perfis[1-i], a=s[i], b=s[1-i];
                for(let j=0;j<p.acoes;j++){
                    if(fora(a.rec)||fora(b.rec))break;
                    const r=tentativa(a,p.carta,true);
                    if(!r.ok)break;
                    a.ataques++;
                    // Ação paga antes de resolver; a rolagem usa o redutor prévio ao gasto.
                    const antes=Object.fromEntries(reservas.map(k=>[k,a.rec[k]+r.custos[k]]));
                    const ra=redutor(antes),rb=redutor(b.rec);
                    let acertou=true;
                    if(p.rolarAcerto){
                        const ataque=roll()+p.acerto+ra;
                        let def=q.defesa;
                        if(def==='carta'){
                            const d=tentativa(b,q.cartaDefesa,true,true);
                            if(!d.ok)def=q.fallback;
                        }
                        if(def!=='nenhuma') acertou=ataque>roll()+(def==='carta'?q.defesaCarta:q.defesaLivre)+rb;
                    }
                    if(!acertou)continue;
                    a.acertos++;
                    const bruto=Math.max(0,p.faixas[faixa(roll(),x,ra)]+p.efeito);
                    const d=dano(bruto,af[1-i],p.destino==='FV'?b.estrutura:0);
                    b.estrutura-=d.absorvido;b.rec[p.destino]-=d.liquido;b.recebido+=d.liquido;
                }
            }
        }
        const [a,b]=s.map(z=>fora(z.rec));
        if(a&&b)ambos++;else if(a)acumulado[1].vitorias++;else if(b)acumulado[0].vitorias++;else indefinidos++;
        somaTurnos+=t;duracoes.set(t,(duracoes.get(t)??0)+1);
        for(let i=0;i<2;i++){
            const z=s[i],r=acumulado[i];
            for(const k of ['ataques','acertos','recebido','estrutura'])r[k]+=z[k];
            for(const k of reservas)r[k]+=z.rec[k];
            r.PA+=z.pa;for(const k of ['PA',...reservas])r.gasto[k]+=z.gasto[k];
        }
    }
    return {amostras,semente,ambos,indefinidos,turnosMedios:somaTurnos/amostras,duracoes:[...duracoes].sort((a,b)=>a[0]-b[0]),perfis:acumulado};
}
