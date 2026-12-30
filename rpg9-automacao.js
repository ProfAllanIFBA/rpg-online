// Etapa 42. Projeção privada do estado da mesa. Decisões sempre revalidadas pelo motor.
import { botao, campo, grupo, no, seletor } from './rpg9-ui.js?v=8';

const niveis = { original: 'Procedimento original', manual: 'Manual', hibrido: 'Híbrido', maximo: 'Máximo' };
const mecanismos = {
    todos: 'Todos os mecanismos', dano: 'Dano', defesa: 'Defesa', resistencia: 'Resistência',
    condicao: 'Condições', gatilho: 'Gatilhos', tempo: 'Duração, recarga e tempo', npc: 'NPCs e criaturas',
    chefe: 'Fases de chefes', elementos: 'Interações elementais', encontro: 'Encontros preparados',
    fluxo: 'Fluxogramas', missao: 'Missões', recompensa: 'Recompensas', xp: 'Experiência', mundo: 'Mundo persistente'
};
const daCarta = new Set(['todos','dano','defesa','resistencia','condicao','gatilho','tempo','npc','elementos','recompensa']);
const ajuda = {
    herdar: 'Retira somente esta escolha. Na mesa, volta ao procedimento original.',
    manual: 'Você conduz a resolução. Confirme ou dispense cada pendência.',
    hibrido: 'O motor prepara uma proposta. Você confere e decide antes de aplicar.',
    maximo: 'Executa o que estiver autorizado e completo. Escolhas, proteções e dúvidas aguardam arbitragem.'
};
export function nivelVisivel(r, cena, mecanismo = 'todos', carta) {
    return r['carta:' + carta + '/' + mecanismo] ?? r['carta:' + carta]
        ?? r['cena:' + cena + '/' + mecanismo] ?? r['cena:' + cena]
        ?? r['mesa/' + mecanismo] ?? r.mesa ?? 'original';
}
export function resumoAutomacao(e, cena) {
    const a = e.automacao;
    if (!a) return null;
    const excecoes = Object.keys(a.regras).filter(k => k !== 'mesa' && k !== 'cena:' + cena).length;
    return 'Automação · ' + niveis[nivelVisivel(a.regras,cena)] + (excecoes ? ' · ' + excecoes + ' exceção(ões)' : '');
}
export function painelAutomacao(painel) {
    const { mesa, corpo } = painel, e = mesa.estado, a = e.automacao;
    if (!a) { corpo.append(no('p', 'Atualize a mesa para consultar a automação.')); return; }
    const ctx = { cena_id: mesa.cenaId ?? null, sessao_id: e.sessao_ativa_id ?? null };
    const ativo = e.pode_agir_cena !== false;
    const acao = (texto, comando, dados, estilo) => {
        const b = botao(texto, btn => mesa.executar(btn, () => mesa.operar(comando, { ...ctx, ...dados })), estilo);
        b.disabled = !ativo;
        return b;
    };
    if (!ativo) corpo.append(no('p', 'Abra a cena da sessão ativa para editar ou confirmar.'));
    corpo.append(no('strong', resumoAutomacao(e, mesa.cenaId) + ' · revisão ' + a.revisao));
    for (const q of a.fila) {
        const manual = q.nivel === 'manual';
        const botoes = grupo('rpg9-acoes',
            acao(manual ? 'Confirmar resolução' : 'Confirmar', 'automacao_decidir', { id:q.id, decisao:'confirmar' },'rpg9-primario'),
            acao('Dispensar','automacao_decidir',{ id:q.id, decisao:'dispensar' }));
        const bloco = grupo('rpg9-bloco', no('strong', mecanismos[q.mecanismo] + ' · ' + q.titulo),
            no('small', (niveis[q.nivel] ?? 'Arbitragem') + ' · revisão ' + q.revisao));
        bloco.dataset.decisao=q.id;
        if (manual) {
            const detalhes = no('details');
            detalhes.append(no('summary','Conferir resolução'),no('p',q.sugestao),botoes);
            bloco.append(detalhes);
        } else bloco.append(no('p',q.sugestao),botoes);
        corpo.append(bloco);
    }
    for (const item of a.acoes) {
        const lista = Object.entries(item.niveis).map(([k,n]) => mecanismos[k] + ' · ' + niveis[n]);
        const custo = Object.entries(item.custo).map(([k,v]) => v + ' ' + k).join(', ');
        const orientar = !item.aguarda && !Object.values(item.niveis).includes('manual');
        const consequencia = [item.alvo, item.efeito, item.reserva && item.potencia != null ? item.potencia + ' de dano base à ' + item.reserva : null].filter(Boolean).join(' · ');
        corpo.append(grupo('rpg9-bloco', no('strong',item.personagem + ' · ' + item.nome),
            no('small',item.aguarda ? 'Aguarda defesa' : orientar && consequencia ? 'Conferir · ' + consequencia : 'Arbitragem do mestre'),
            no('small', 'Revisão ' + item.revisao + ' · ' + custo + (item.potencia != null ? ' · Potência ' + item.potencia : '')),
            no('small', lista.join(' / ')), botao(item.aguarda ? 'Ver defesa pendente' : 'Revisar consequência', () => painel.selecionar('pendencias'))));
    }
    if (a.pausas) corpo.append(botao('Fluxos em pausa (' + a.pausas + ')', b => mesa.executar(b, () => mesa.sistema.abrirFluxos(mesa))));
    if (a.encontros) corpo.append(mesa.encontros.atalho('Encontros pendentes (' + a.encontros + ')'));

    const cartas = new Map((e.cartas ?? []).map(k => [k.id,k.nome]));
    for (const modelo of e.estruturas ?? []) {
        for (const k of modelo.habilidades ?? []) cartas.set(k.id,k.nome + ' · ' + modelo.nome);
    }
    const opcoes = [['mesa','Mesa inteira']];
    if (mesa.cenaId) opcoes.push(['cena','Cena atual']);
    if (cartas.size) opcoes.push(['carta','Carta ou habilidade']);
    const escopo = seletor(opcoes), carta = seletor([...cartas].sort((a,b) => a[1].localeCompare(b[1])));
    const campoCarta = campo('Carta ou habilidade',carta);
    const mecanismo = seletor([]), nivel = seletor([['herdar','Herdar'],...Object.entries(niveis).slice(1)]);
    const atual = no('small'), descricao = no('p'), destino = grupo('rpg9-acoes');
    const desenhar = () => {
        const k = escopo.value === 'carta' ? carta.value : null;
        const chave = escopo.value + (escopo.value === 'mesa' ? '' : ':' + (k ?? mesa.cenaId))
            + (mecanismo.value === 'todos' ? '' : '/' + mecanismo.value);
        const escolha = a.regras[chave] ?? 'herdar';
        const mostrar = () => {
            const regras = { ...a.regras };
            if (nivel.value === 'herdar') delete regras[chave]; else regras[chave] = nivel.value;
            const previa = r => niveis[nivelVisivel(r,mesa.cenaId,mecanismo.value,k)];
            atual.textContent = 'Nesta cena · ' + previa(a.regras) + ' → ' + previa(regras);
            descricao.textContent = ajuda[nivel.value];
            const salvar = acao('Salvar automação','automacao_configurar',{ escopo:escopo.value, carta:k,
                mecanismo:mecanismo.value, nivel:nivel.value, revisao:a.revisao },'rpg9-primario');
            salvar.disabled ||= escolha === nivel.value;
            destino.replaceChildren(salvar);
        };
        nivel.value = escolha;
        nivel.onchange = mostrar;
        mostrar();
    };
    const listar = () => {
        const especifica = escopo.value === 'carta';
        campoCarta.hidden = !especifica;
        mecanismo.replaceChildren(...Object.entries(mecanismos).filter(([k]) => !especifica || daCarta.has(k))
            .map(([k,nome]) => new Option(nome,k)));
        desenhar();
    };
    escopo.onchange = listar;
    carta.onchange = mecanismo.onchange = desenhar;
    listar();
    corpo.append(grupo('rpg9-bloco',no('strong','Novas ações'),grupo('rpg9-grade',campo('Aplicar a',escopo),campoCarta,
        campo('Mecanismo',mecanismo),campo('Nível',nivel)), atual,descricao,destino,
        no('small','Carta tem prioridade sobre cena e cena sobre mesa. Em cada uma, o mecanismo vem primeiro. Pendências conservam a revisão de origem.')));
    const resumo = no('details');
    resumo.open = Object.keys(a.regras).length > 0;
    resumo.append(no('summary','Configurações e exceções'));
    if (!Object.keys(a.regras).length) resumo.append(no('small','Sem alterações nos procedimentos originais.'));
    for (const [chave,n] of Object.entries(a.regras)) {
        const [alvo,m] = chave.split('/'), [tipo,id] = alvo.split(':');
        const nome = tipo === 'carta' ? cartas.get(id) ?? 'Carta indisponível' : tipo === 'cena' ? 'Cena atual' : 'Mesa';
        resumo.append(no('p',[nome,mecanismos[m],niveis[n]].filter(Boolean).join(' · ')));
    }
    corpo.append(resumo);
    // Um formulário em edição sobrevive às atualizações do chat, não a trocas de cena ou revisão.
    const assinatura = JSON.stringify([ctx,a.revisao,e.eu]);
    if (painel.edicao?.assinatura === assinatura) {
        const anterior = painel.edicao;
        if ([...escopo.options].some(o => o.value === anterior.escopo)) escopo.value = anterior.escopo;
        if (cartas.has(anterior.carta)) carta.value = anterior.carta;
        listar();
        if ([...mecanismo.options].some(o => o.value === anterior.mecanismo)) mecanismo.value = anterior.mecanismo;
        desenhar();
        nivel.value = anterior.nivel;
        nivel.onchange();
    }
    for (const input of [escopo,carta,mecanismo,nivel]) input.addEventListener('change', () => {
        painel.edicao = { assinatura, escopo:escopo.value, carta:carta.value, mecanismo:mecanismo.value, nivel:nivel.value };
    });
}
