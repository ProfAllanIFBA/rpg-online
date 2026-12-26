import { botao, campo, entrada, grupo, marcar, no, seletor, textoVazio } from './rpg9-ui.js?v=8';

const categorias = [['missao','Missão'],['descoberta','Descoberta'],['solucao','Resolução de problema'],
    ['interpretacao','Interpretação'],['treinamento','Treinamento'],['combate','Combate'],['correcao','Correção manual']];
const fmt = n => Number(n).toLocaleString('pt-BR');

export function resumoXP(p) {
    if (!p) return '';
    return fmt(p.xp) + ' XP' + (!p.ativo ? ' · avanço automático desligado'
        : p.proximo == null ? ' · sem próximo limiar cadastrado'
        : ' · ' + fmt(Math.max(0,p.proximo-p.xp)) + ' XP até o próximo nível');
}

async function alterar(mesa,acao,dados) {
    const r=await mesa.rpc('rpg9_alterar_xp',{p_acao:acao,p_dados:dados});
    await mesa.atualizar();
    return r;
}

function destinos(fichas,selecionados=[]) {
    const c=grupo('rpg9-pilha');
    const controles=fichas.map(f=>marcar(f.nome+' · Nv. '+f.nivel,f.id,selecionados.includes(f.id)));
    const todos=botao('Selecionar todos',()=>controles.forEach(x=>x.querySelector('input').checked=true));
    const nenhum=botao('Limpar seleção',()=>controles.forEach(x=>x.querySelector('input').checked=false));
    c.append(no('strong','Destinatários formados'),grupo('rpg9-acoes',todos,nenhum),...controles);
    return {painel:c,ler:()=>controles.map(x=>x.querySelector('input')).filter(x=>x.checked).map(x=>x.value)};
}

function configurar(mesa,config) {
    const ativo=marcar('Avançar nível automaticamente ao conceder XP','sim',config.ativo);
    const limiares=entrada('textarea',config.limiares.join('\n'),{rows:7,placeholder:'Exemplo experimental: 100\n250\n450'});
    mesa.abrirFormulario('Tabela de experiência',[ativo,
        campo('XP acumulada por nível (uma linha por nível, começando no nível 2)',limiares,
            'Inteiros positivos crescentes. Não recalcula fichas nem concede PE ao salvar.'),
        no('small','XP pode ser registrada com avanço automático desligado. O nível vigente não será reduzido.')],
        'Salvar tabela',()=>{
            const linhas=limiares.value.trim()?limiares.value.trim().split(/\s+/):[];
            if(linhas.some(x=>!/^\d+$/.test(x))) throw new Error('Informe somente limiares inteiros.');
            return alterar(mesa,'configurar',{ativo:ativo.querySelector('input').checked,limiares:linhas.map(Number),revisao:config.revisao});
        });
}

function conceder(mesa,dados,fichaId) {
    const categoria=seletor(categorias,'missao');
    const quantidade=entrada('number',null,{required:true,min:1,max:1000000000,step:1});
    const motivo=entrada('textarea','',{required:true,maxLength:500,rows:3});
    const alvo=destinos(dados.fichas,fichaId?[fichaId]:[]);
    const id=crypto.randomUUID();
    categoria.addEventListener('change',()=>{quantidade.min=categoria.value==='correcao'?-1000000000:1;});
    mesa.abrirFormulario('Conceder ou corrigir XP',[
      campo('Categoria',categoria),campo('XP por destinatário',quantidade,'Na correção, use valor negativo para retirar XP.'),
      campo('Motivo (visível aos destinatários)',motivo),alvo.painel,
      no('small','Cada ficha selecionada recebe o valor integral. Correções de XP não alteram nível ou PE; use a edição de ficha para corrigir nível, se necessário.')
    ],'Confirmar concessão',()=>{
      if(!alvo.ler().length || !quantidade.valueAsNumber) throw new Error('Escolha destinatários e XP diferente de zero.');
      return alterar(mesa,'conceder',{id,categoria:categoria.value,xp:quantidade.valueAsNumber,motivo:motivo.value,destinos:alvo.ler()});
    });
}

function vincular(mesa,dados,obj) {
    const qtd=entrada('number',obj.regra?.xp??0,{required:true,min:0,max:1000000000,step:1});
    const alvo=destinos(dados.fichas,obj.regra?.destinos??[]);
    mesa.abrirFormulario('XP de conclusão · '+obj.titulo,[
      campo('XP por destinatário',qtd,'Zero remove a vinculação ainda não entregue.'),alvo.painel,
      no('small','A recompensa é creditada uma única vez quando o objetivo do diário é concluído e revelado. Objetivos já concluídos exigem a entrega explícita.')
    ],'Salvar vínculo',()=>alterar(mesa,'vincular',{diario_id:obj.id,revisao:obj.regra?.revisao??0,xp:qtd.valueAsNumber,destinos:alvo.ler()}));
}

export async function abrirExperiencia(mesa,fichaId=null,objetivoId=null) {
    const painel=grupo('rpg9-pilha',no('p','Carregando experiência…'));
    mesa.abrirDialogo('Experiência e progressão',painel);
    try {
        const dados=await mesa.rpc('rpg9_xp',{p_ficha:fichaId});
        if(!painel.isConnected||!mesa.dialogo.open) return;
        const mestre=mesa.estado.mestre;
        const atual=dados.fichas.find(f=>f.id===fichaId);
        const escolha=seletor([['','Todas as fichas autorizadas'],...dados.fichas.map(f=>[f.id,f.nome])],fichaId??'');
        escolha.addEventListener('change',()=>abrirExperiencia(mesa,escolha.value||null));
        painel.replaceChildren(grupo('rpg9-acoes',...(mestre?[campo('Ficha',escolha),
            botao('Configurar tabela de XP',()=>configurar(mesa,dados.config)),
            botao('Conceder ou corrigir XP',()=>conceder(mesa,dados,fichaId),'rpg9-primario')]:[]),
            botao('Atualizar',()=>abrirExperiencia(mesa,fichaId))));
        for(const f of atual?[atual]:dados.fichas) {
            painel.append(grupo('rpg9-bloco rpg9-pilha',no('strong',f.nome),
                no('p','Nível '+f.nivel+' · '+fmt(f.pe)+' PE · '+resumoXP(f.progressao))));
        }
        if(!dados.fichas.length) painel.append(textoVazio('Nenhuma ficha formada.'));
        if(mestre) {
            const obj=objetivoId && dados.objetivos.find(o=>o.id===objetivoId);
            if(obj&&!obj.entregue) {vincular(mesa,dados,obj);return;}
            painel.append(no('h3','Recompensas de objetivos do diário'));
            for(const o of dados.objetivos) {
                const item=grupo('rpg9-bloco rpg9-pilha',no('strong',o.titulo),
                    no('small',o.entregue?'XP creditada':o.regra?fmt(o.regra.xp)+' XP por destinatário':'Sem vínculo'));
                if(o.regra?.erro) item.append(no('p','Entrega pendente: '+o.regra.erro));
                if(!o.entregue) {
                    item.append(botao('Configurar XP de conclusão',()=>vincular(mesa,dados,o)));
                    if(o.regra&&o.concluido&&o.visivel) item.append(botao('Entregar XP pendente',b=>mesa.executar(b,async()=>{
                        const r=await alterar(mesa,'entregar',{diario_id:o.id});
                        if(!r.entregue) throw new Error('Crédito pendente. Atualize e confira a configuração.');
                        await abrirExperiencia(mesa,fichaId);
                    })));
                }
                painel.append(item);
            }
            if(!dados.objetivos.length) painel.append(textoVazio('Prepare um objetivo no Diário.'));
        }
        painel.append(no('h3','Histórico de XP · últimos 100 lançamentos'));
        for(const h of dados.historico) {
            const categoria=categorias.find(c=>c[0]===h.categoria)?.[1]??h.categoria;
            painel.append(grupo('rpg9-bloco rpg9-pilha',
                no('strong',(h.delta>0?'+':'')+fmt(h.delta)+' XP · '+h.nome+' · '+categoria),
                no('p',h.motivo),no('small',fmt(h.xp_anterior)+' → '+fmt(h.xp_atual)+' XP · Nv. '+h.nivel_anterior+' → '+h.nivel_atual+' · +'+fmt(h.pe_creditado)+' PE'),
                no('small',new Date(h.criado_em).toLocaleString('pt-BR'))));
        }
        if(!dados.historico.length) painel.append(textoVazio('Ainda não há lançamentos de XP.'));
    } catch(erro) {
        if(painel.isConnected) painel.replaceChildren(no('p',erro.message||'Experiência indisponível.'),botao('Tentar novamente',()=>abrirExperiencia(mesa,fichaId,objetivoId)));
    }
}
