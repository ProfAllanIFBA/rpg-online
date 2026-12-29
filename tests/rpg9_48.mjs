import assert from 'node:assert/strict';
import * as m from '../rpg9-simulador-motor.js';
const iguais=(a,b)=>assert.deepEqual(a,b);
let n=0;
for(const x of [3,4,5,7,10,20,37,99,9999]){
    const l=m.limitesFaixas(x);
    iguais(m.distribuicao(x,[1,2,3]).faixas,[l[1],l[2]-l[1],x-l[2]]);
    for(const a of [-10000,-2,0,3,10000])for(const nd of [-100000,-1,1,10,x,x+1,100000]){
        iguais(m.teste(x,a,nd).sucessos,Array.from({length:x},(_,i)=>i+1+a).filter(v=>v>=nd).length);n++;
    }
    for(const a of [-x,-2,0,2,x])for(const b of [-x,0,2,x]){
        const d=m.disputa(x,a,b);
        // Independent brute-force for smaller dice; closed form for the extreme and symmetric cases.
        if(x<100){
            let v=0,e=0,l=0;for(let i=1;i<=x;i++)for(let j=1;j<=x;j++)if(i+a>j+b)v++;else if(i+a===j+b)e++;else l++;
            iguais(d,{vitoria:v,empate:e,derrota:l,total:x*x});
        }else{
            iguais(d.vitoria+d.empate+d.derrota,x*x);
            iguais(d.vitoria,m.disputa(x,b,a).derrota);
            iguais(d.empate,Math.max(0,x-Math.abs(a-b)));
        }n++;
    }
}
for(const [x,esperado] of [[3,[1,1,1]],[7,[2,3,2]],[10,[3,4,3]],[20,[6,8,6]],[37,[11,15,11]],[99,[30,39,30]],[9999,[3000,3999,3000]]])iguais(m.distribuicao(x,[1,2,3]).faixas,esperado);
iguais(m.disputa(20,0,0),{vitoria:190,empate:20,derrota:190,total:400});
iguais(m.distribuicao(20,[1,2,3]).media,2);
iguais(m.distribuicao(7,[1,2,3],0,-1).faixas,[2,3,2]); // -7/10 truncates to zero
iguais(m.distribuicao(20,[1,2,3],0,-1).faixas,[8,8,4]);
iguais(m.distribuicao(20,[1,2,3],-100).resultados,[[0,20]]);
iguais(m.dano(2,{reducao:5,amplificacao:3},1),{bruto:2,tipificado:3,absorvido:1,liquido:2});
iguais(m.dano(0,{amplificacao:100},0).liquido,0);
iguais(m.dano(20,{imune:true,amplificacao:100},0).liquido,0);
iguais(m.afinidades([{fogo:{imune:true,reducao:2}},{fogo:{amplificacao:3,resistencia:-2},gelo:{protege_condicao:true,resistencia:5}}],['fogo','gelo','fogo']),{imune:true,reducao:2,amplificacao:3,resistencia:3,protege_condicao:true});
iguais(m.somarModificadores([{F:1,PA:2},{F:-2,A:3}]),{F:-1,PA:2,A:3});
for(const [de,para,esperado] of [[-3,2,6],[0,3,6],[2,5,12],[5,3,0],[-5,-2,3],[1,1,0]])iguais(m.custoPE(de,para),esperado);
iguais(m.ganhoPE(1,6,2,2,'proporcional'),11);iguais(m.ganhoPE(4,6,3,2,'fixo'),6);
for(const valor of [2,10000,7.5,NaN])assert.throws(()=>m.limitesFaixas(valor));
const c={id:'c',nome:'Arma',pa:1,categoria_id:'arma',limite_uso:'repetir',uso:{custo:{FM:1}}};
const d={id:'d',nome:'Escudo',uso:{aparar:{pa:0,progressivo:true}}};
const p={pa:20,FV:10,FM:10,FE:10,estrutura:0};
iguais([0,1,2,3].map(k=>m.custoAcao(c,true,k,k,k).custo),[1,2,4,8]);
iguais([0,1,2,3].map(k=>m.custoAcao(d,true,k,k,k,true).custo),[0,1,2,4]);
iguais(m.custoAcao(c,false,4,4,4).custo,0);
iguais(m.custoAcao({...c,limite_uso:'livre'},true,4,4,4).custo,1);
const combinado=m.plano(p,[c,{...c,id:'outra'},c,d,d].map(carta=>({carta,defesa:carta===d})));
iguais(combinado.linhas.map(l=>l.pa),[1,2,4,0,1]);iguais(combinado.gasto,{PA:8,FV:0,FM:3,FE:0});
iguais(m.plano({...p,pa:2},[{carta:c},{carta:c}]).linhas.map(l=>l.ok),[true,false]);
iguais(m.plano(p,[{carta:{...c,limite_uso:'turno'}},{carta:{...c,limite_uso:'turno'}}]).linhas.map(l=>l.ok),[true,false]);
iguais(m.plano(p,[{carta:{...c,limite_uso:'cena'}},{carta:{...c,limite_uso:'cena'}}],false).linhas.map(l=>l.ok),[true,false]);
iguais(m.plano(p,[{carta:{...c,uso:{consumo:1},cargasIniciais:1}},{carta:{...c,uso:{consumo:1},cargasIniciais:1}}]).linhas.map(l=>l.ok),[true,false]);
iguais(m.plano(p,[{carta:c,adicionais:{PA:2,FV:4}}]).gasto,{PA:3,FV:4,FM:1,FE:0});
const a={...p,acoes:2,faixas:[1,2,3],efeito:0,acerto:2,rolarAcerto:true,destino:'FV',defesa:'livre',defesaLivre:1,defesaCarta:1,carta:c,cartaDefesa:d,etiquetas:[],fontesAfinidade:[]};
const b={...a,acerto:0,estrutura:3};
const antes=JSON.stringify([a,b]);
const cfg={turnos:20,amostras:500,semente:48};
const r=m.duelo(20,[a,b],cfg);iguais(r,m.duelo(20,[a,b],cfg));iguais(JSON.stringify([a,b]),antes);
iguais(r.perfis[0].vitorias+r.perfis[1].vitorias+r.ambos+r.indefinidos,500);
const imune={...a,fontesAfinidade:[{fogo:{imune:true}}],acoes:0};
iguais(m.duelo(20,[{...a,etiquetas:['fogo']},imune],{...cfg,amostras:10}).perfis[1].recebido,0);
const fora=m.duelo(20,[{...a,FV:-5},b],{...cfg,amostras:10});iguais(fora.perfis[1].vitorias,10);
const semPa=m.duelo(20,[{...a,pa:0},{...b,pa:0}],{turnos:3,amostras:10,semente:1});iguais(semPa.indefinidos,10);iguais(semPa.perfis[0].ataques,0);
const inicio=performance.now();const grande=m.duelo(9999,[a,b],{turnos:50,amostras:5000,semente:48});
console.log('PASSOU · '+n+' combinações de probabilidade + faixas, PE, custos, afinidades, defesa, isolamento e combate. Ensaio 5.000 × 50: '+Math.round(performance.now()-inicio)+' ms; '+grande.amostras+' amostras.');
