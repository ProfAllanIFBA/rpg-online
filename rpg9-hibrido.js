import { botao, campo, entrada, grupo, no } from './rpg9-ui.js?v=8';

const acoes = new Set([
    'usar_cartas','intervencao_rapida','responder_ataque','rolar_avulsa','rolar_teste_direcionado',
    'rolar_teste','rolar_npc','iniciar_trabalho','escapar_condicao','ajudar_condicao','improvisacao',
    'interagir_objeto','improvisar_objeto','confirmar_npc','defesa_npc','automacao_npc','automacao_decidir',
    'avancar','avancar_relogio','resolver_acao','validar_avulsa','reacao'
]);
const rotas = new Set(['rpg9_dupla','rpg9_tatica','rpg9_investigar','rpg9_encontros','rpg9_fluxos','rpg9_alterar_identificacao',
    'rpg9_alterar_acampamento','rpg9_confirmar_viagem']);

export function consultarDado(mesa, rpc, args) {
    if (!mesa.hibrido49 || !mesa.estado.mestre || mesa.estado.modo !== 'rpg9' || mesa.estado.pode_agir_cena === false) return false;
    if (rpc === 'rpg9_operar') return acoes.has(args.p_acao) && args.p_dados?.acao !== 'listar';
    if (rpc === 'rpg9_dupla') return ['ver','aceitar','recusar','retirar','executar'].includes(args.op);
    if (rpc === 'rpg9_investigar') return ['rolar','buscar'].includes(args.acao);
    return rotas.has(rpc) && !['listar','consultar','painel','estado','catalogo','validar','previa'].includes(args.p_acao ?? args.op);
}

// Diálogo próprio para manter intacta a ficha/ação que originou a jogada.
function perguntar(mesa, info, anteriores) {
    return new Promise(resolve => {
        const janela = no('dialog', null, 'rpg9-dialogo');
        janela.style.maxWidth = '26rem';
        janela.setAttribute('aria-label', 'Origem da rolagem');
        const form = no('form', null, 'rpg9-pilha');
        const valor = entrada('number', '', { min:1, max:info.faces, step:1, required:true, inputMode:'numeric' });
        const aceitar = no('button', 'Confirmar natural', 'rpg9-primario');
        const acoes = grupo('rpg9-acoes', aceitar);
        if (!anteriores.length) acoes.append(botao('Usar digital nesta ação', () => janela.close('digital')));
        acoes.append(botao('Cancelar ação', () => janela.close()));
        form.append(no('h2', 'Dado '+info.numero+' · d'+info.faces), no('strong', info.uso),
            no('small', anteriores.length ? 'Já informados: '+anteriores.map(v=>v.natural).join(' · ') :
                'O mestre confirma a rolagem da mesa. O motor calcula custos e modificadores.'),
            campo('Resultado natural (1–'+info.faces+')',valor), acoes);
        form.onsubmit = e => { e.preventDefault(); if (valor.validity.valid) janela.close('fisico'); };
        janela.onclose = () => {
            janela.remove();
            resolve(janela.returnValue === 'fisico' ? valor.valueAsNumber : janela.returnValue);
        };
        janela.append(form);
        (mesa.dialogo?.parentElement ?? document.body).append(janela);
        janela.showModal();
        valor.focus();
    });
}

export async function resolverHibrido(mesa,rpc,args,ler=perguntar) {
    const {sala,cenaId,estado} = mesa;
    const contexto = {cena_id:cenaId??null, sessao_id:estado.sessao_ativa_id??null, rpc, args:structuredClone(args)};
    const chave = JSON.stringify([sala,estado.eu,contexto]);
    const pendentes = mesa.envios49 ??= new Map();
    if (pendentes.get(chave)?.ativo) throw Error('Já existe uma confirmação em andamento.');
    const pedido = pendentes.get(chave)?.pedido ?? {...contexto,pedido:crypto.randomUUID(),naturais:[],digital:false};
    pendentes.set(chave,{pedido,ativo:true});
    let incerto = false;
    try {
        for (;;) {
            if (mesa.sala!==sala || (mesa.cenaId??null)!==contexto.cena_id || mesa.trocaPendente ||
                (mesa.estado.sessao_ativa_id??null)!==contexto.sessao_id || mesa.estado.eu!==estado.eu ||
                !consultarDado(mesa,rpc,args)) throw Error('A mesa mudou. Reabra a ação.');
            incerto = true;
            const { data,error } = await mesa.banco.rpc('rpg9_na_cena', {
                p_sala:sala,p_cena:contexto.cena_id,p_pedido:'rpg9_operar',
                p_dados:{p_acao:'fisico_motor',p_dados:pedido}
            });
            if (error) {
                incerto = !error.code;
                throw error;
            }
            incerto = false;
            if (!data?.proximo49) return data ?? {};
            const info = data.proximo49;
            if (pedido.digital || info.numero!==pedido.naturais.length+1 || info.numero>256)
                throw Error('Sequência inesperada. Reabra a ação.');
            const natural = await ler(mesa, info, pedido.naturais);
            if (natural==='digital' && !pedido.naturais.length) pedido.digital=true;
            else if (Number.isInteger(natural) && natural>=1 && natural<=info.faces)
                pedido.naturais.push({...info,natural});
            else throw Error('Ação cancelada antes da resolução.');
        }
    } finally {
        // Se a resposta se perdeu, o mesmo pedido consulta o recibo sem nova cobrança.
        if (incerto) pendentes.set(chave,{pedido,ativo:false});
        else pendentes.delete(chave);
    }
}
