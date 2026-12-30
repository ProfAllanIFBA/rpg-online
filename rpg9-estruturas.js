import { imprimirConsulta } from './rpg9-impressao.js?v=8';
import { prepararTatica } from './rpg9-tatica.js?v=3';
import { mapaDeAlvos } from './rpg9-alvos.js?v=18';
import { seletorPessoaAtendida } from './rpg9-tempo.js?v=1';
import { editorAfinidades, resumoAfinidades } from './rpg9-afinidades.js?v=1';
import { editorGatilhos, resumoGatilhos } from './rpg9-gatilhos.js?v=7';
import { botao, campo, entrada, grupo, no, seletor } from './rpg9-ui.js?v=8';
import { editorDeAjustes } from './rpg9-efeitos.js?v=15';
import { ajustesComSinal, custoDaCarta, detalhesComSimbolos } from './rpg9-simbolos.js?v=6';
import { testeDirecionadoPendente } from './rpg9-testes-direcionados.js?v=22';
import { lembrarAcao } from './rpg9-combate.js?v=23';
import { disponibilidade } from './rpg9-disponibilidade.js?v=18';


import { abrirArvore } from './rpg9-arvores.js?v=3';

const tipos = [['raca', 'Raça'], ['arquetipo', 'Arquétipo']];

export function seletoresEstruturais(estado, ficha) {
    const escolhas = tipos.map(([tipo, rotulo]) => {
        const modelos = (estado.estruturas ?? []).filter(m => m.estrutural === tipo && !m.em_arvore && ((!m.bestiario_copia && !estado.conjuntos_inativos?.includes(m.id)) || m.id === ficha?.[tipo+'_id']));
        const chave = tipo + '_id';
        const controle = seletor([['', 'Sem ' + rotulo.toLowerCase()], ...modelos.map(m => [m.id, m.nome])], ficha?.[chave] ?? '');
        return { chave, controle, elemento: campo(rotulo, controle) };
    });
    return {
        painel: grupo('rpg9-grade', ...escolhas.map(e => e.elemento)),
        ler: () => Object.fromEntries(escolhas.map(e => [e.chave, e.controle.value || null]))
    };
}

function imprimirEstrutura(mesa,m) {
    const e=mesa.estado;const pag=grupo('rpg9-pilha',no('h1',m.nome),no('p',m.texto),
        ...mesa.sistema.regrasDaCarta(m,e),...m.habilidades.map(h=>mesa.sistema.visualDaCarta(h,e)));
    return imprimirConsulta(m.nome+' · RPG 9',pag);
}

function editarModelo(mesa, modelo) {
    const tipo = seletor(tipos, modelo?.estrutural);
    tipo.disabled = Boolean(modelo);
    const nome = entrada('text', modelo?.nome, { required: true, maxLength: 80 });
    const texto = entrada('textarea', modelo?.texto, { required: true, maxLength: 4000, rows: 5 });
    const ajustes = editorDeAjustes({ equipamento: true });
    const afinidades = editorAfinidades(modelo?.uso?.afinidades, 'Estas regras valem enquanto a raça ou o arquétipo estiver vinculado à ficha.');
    const gatilhos = editorGatilhos(modelo?.uso?.gatilhos, 'modelo', mesa.estado);
    ajustes.preencher({ modificador: modelo?.efeito_equipado ?? {} });
    mesa.abrirFormulario(modelo ? 'Editar ' + modelo.nome : 'Cadastrar carta estrutural', [
        campo('Tipo de vínculo', tipo), campo('Nome', nome),
        campo('Descrição e regras passivas', texto, 'Descreva alvo, condição, duração e efeito de cada característica.'),
        no('strong', 'Modificadores enquanto vinculada'), ajustes.painel, afinidades.painel, gatilhos.painel
    ], 'Salvar modelo', () => {
        const regras = gatilhos.ler();
        const porTipo = afinidades.ler();
        return mesa.operar('estrutura', {
            id: modelo?.id, revisao: modelo?.revisao, estrutural: tipo.value, nome: nome.value, texto: texto.value,
            uso: { ...(regras.length && { gatilhos: regras }), ...(Object.keys(porTipo).length && { afinidades: porTipo }) }, efeito_equipado: ajustes.ler().modificador ?? {}
        });
    });
}

export function catalogoEstrutural(mesa, editarHabilidade) {
    const painel = grupo('rpg9-pilha', botao('Cadastrar raça ou arquétipo', () => editarModelo(mesa)));
    for (const m of (mesa.estado.estruturas ?? []).filter(m=>!m.bestiario_copia)) {
        const linha = grupo('rpg9-bloco', no('strong', m.nome + (m.em_arvore ? ' · Nó de árvore' : '') + (mesa.estado.conjuntos_inativos?.includes(m.id)?' · Expansão desabilitada':'')),
            grupo('rpg9-acoes', botao('Editar modelo', () => editarModelo(mesa, m)),
                botao('Adicionar habilidade ativa', () => editarHabilidade(m, null)),
                botao('Consultar regras',()=>mesa.abrirDialogo(m.nome,grupo('rpg9-pilha',no('p',m.texto),...mesa.sistema.regrasDaCarta(m,mesa.estado),...m.habilidades.map(h=>mesa.sistema.visualDaCarta(h,mesa.estado))))),
                botao('Imprimir / PDF',b=>mesa.executar(b,()=>imprimirEstrutura(mesa,m))),
                botao('Duplicar modelo',()=>{const nome=entrada('text',m.nome+' · cópia',{required:true,maxLength:80});const pedido=crypto.randomUUID();
                    mesa.abrirFormulario('Duplicar '+m.nome,[campo('Nome',nome)],'Duplicar',()=>mesa.operar('bestiario',{op:'duplicar_estrutura',pedido,estrutura_id:m.id,nome:nome.value}));})));
        for (const h of m.habilidades) linha.append(botao('Editar ' + h.nome, () => editarHabilidade(m, h)));
        painel.append(linha);
    }
    mesa.abrirDialogo('Cartas estruturais', painel);
}

export function habilidade(mesa, ficha, h, regrasDaCarta, emJogo, config, compacto) {
    const e = mesa.estado;
    const info = disponibilidade(e, ficha, h);
    const alvos = (e.alvos_ataque ?? []).filter(a => a.id !== ficha.id);
    const alvo = seletor([['', 'Escolha o alvo'], ...alvos.map(a => [a.id, a.nome])]);
    const tatica = e.tatica && h.tatica;
    const direcionavel = h.rolar_acerto && Object.keys(h.uso?.consequencia ?? {}).length > 0;
    const cena = mesa.cenaId ?? null;
    const pessoa = h.uso?.recarga === 'pessoa_dia' ? seletorPessoaAtendida(e) : null;
    if (config?.alvo_id) alvo.value = config.alvo_id;
    if (pessoa && config?.pessoa_recarga) pessoa.value = config.pessoa_recarga;
    if (config && direcionavel) alvo.dataset.rpg9AlvoPreparado = 'true';
    const usar = botao((tatica ? 'Prévia no mapa · ' : config ? 'Confirmar · ' : 'Usar ') + h.nome, b => mesa.executar(b, async () => {
        const dados = {
            ficha_id: ficha.id, revisao: ficha.revisao, turno: e.turno, sessao_id: e.sessao_ativa_id,
            cena_id: cena, cena_acoes: e.cena_acoes, turnos_ativos: e.turnos_ativos,
            acoes: [{ id: h.id, revisao: h.revisao, rolar: Boolean(h.rolar_acerto || h.faixas),
                ...(pessoa && { pessoa_recarga: pessoa.value }),
                ...(direcionavel && alvo.value && { alvo_id: alvo.value, atributo_defesa: h.defesa_estrutural ?? 'A' }) }]
        };
        if (tatica) return prepararTatica(mesa, dados, h, compacto?.concluir);
        await mesa.operar('usar_cartas', dados);
        lembrarAcao(mesa, ficha.id, dados.acoes);
        if (compacto) return compacto.concluir();
        if (config) return mesa.sistema.fecharFichaDeJogo(mesa);
        if (!emJogo) mesa.sistema.abrirMao(mesa, ficha.id);
        else if (mesa.consultaFichaJogo?.id === ficha.id) mesa.sistema.atualizarFichaDeJogo(mesa, true);
    }), 'rpg9-primario');
    const bloco = compacto ? grupo('') : grupo('rpg9-bloco', no('h4', h.nome), no('p', h.texto, 'rpg9-texto'),
        no('small', 'Custo base · ' + custoDaCarta(h) + ' · Nível mínimo ' + (h.uso?.nivel_minimo ?? 1)),
        ...detalhesComSimbolos(h), ...regrasDaCarta(h));
    bloco.dataset.rpg9Acao = h.id;
    if (emJogo && !compacto) bloco.prepend(mesa.sistema.miniaturaCarta(mesa, h, { ficha: ficha.id }));
    if (ficha.tipo !== 'modelo' && (e.mestre || ficha.dono_id === e.eu || ficha.delegada)) {
        if (direcionavel && !compacto) bloco.append(campo('Alvo de ' + h.nome, alvo), mapaDeAlvos(mesa, alvo, emJogo ? h.nome : null));
        if (pessoa) bloco.append(campo('Pessoa atendida', pessoa));
        const motivo = info.motivo || ((h.rolar_acerto || h.faixas) && testeDirecionadoPendente(e)
            ? 'Realize o teste pendente no chat.' : '');
        const status = no('small');
        const escolha = { carta: h, alvo: direcionavel ? alvo : null, pessoa };
        function atualizar() {
            const minutos = h.recargas?.[pessoa ? pessoa.value : ficha.id];
            const bloqueio = motivo || (minutos > 0 ? 'Recarga em ' + minutos + ' min de jogo.' : '') || (!tatica && (h.defesa_estrutural || (!compacto && config?.alvo_id)) && !alvo.value ? 'Escolha um alvo.' : '')
                || (pessoa && !pessoa.value ? 'Escolha a pessoa atendida.' : '')
                || (pessoa && alvo.value && alvo.value !== pessoa.value ? 'Escolha a mesma pessoa nos dois campos.' : '');
            const erro = bloqueio || compacto?.bloqueio(escolha);
            usar.disabled = Boolean(erro) || usar.hasAttribute('aria-busy');
            compacto?.mostrar(erro);
            const destino = direcionavel && alvo.value ? ' Alvo · ' + alvo.selectedOptions[0].textContent + '.' : '';
            status.textContent = (e.turnos_ativos ? 'Este uso custa ' + info.pa + ' PA.' : 'Modo narrativo · sem cobrança de PA.')
                + destino + ' ' + bloqueio;
        }
        alvo.addEventListener('change', atualizar);
        pessoa?.addEventListener('change', atualizar);
        if (compacto) {
            usar.textContent = tatica ? 'Prévia no mapa' : 'Confirmar';
            compacto.montar(bloco, escolha, usar, atualizar);
        } else bloco.append(status, usar);
        atualizar();
    }
    return bloco;
}

function regrasDoModelo(mesa, modelo) {
    const modificador = ajustesComSinal(modelo.efeito_equipado);
    return [no('p', modelo.texto, 'rpg9-texto'),
        ...(modificador ? [no('small', modificador + ' enquanto vinculada · 0 PA')] : []),
        ...resumoAfinidades(modelo.uso?.afinidades).map(linha => no('small', linha)),
        ...resumoGatilhos(modelo.uso, mesa.estado).map(linha => no('small', linha))];
}

export function miniaturaModelo(mesa, ficha, m, rotulo) {
    return mesa.sistema.miniaturaCarta(mesa, m, { ficha: ficha.id, modelo: true, tipo: rotulo,
        montar: modelo => mesa.sistema.visualDaCarta({ ...modelo, tipo: rotulo }, mesa.estado, {
            regras: [...regrasDoModelo(mesa, modelo), ...modelo.habilidades.map(h => mesa.sistema.visualDaCarta(h, mesa.estado))]
        })
    });
}

export function estruturasDaFicha(mesa, ficha, regrasDaCarta, emJogo = false) {
    const painel = grupo('rpg9-pilha', no('h3', 'Cartas estruturais'));
    const extras = (mesa.estado.estruturas ?? []).filter(m => ficha.modelos_adquiridos?.includes(m.id));
    if (ficha.tipo !== 'modelo' && (mesa.estado.mestre || ficha.dono_id === mesa.estado.eu)) painel.append(botao('Árvore de habilidades', () => abrirArvore(mesa, ficha.id)));
    const blocos = [...tipos.map(([tipo, rotulo]) => [rotulo, mesa.estado.estruturas?.find(m => m.id === ficha[tipo + '_id'])]),
        ...extras.map(m => ['Habilidade desbloqueada', m])];
    for (const [rotulo, m] of blocos) {
        if (!m) { painel.append(no('small', rotulo + ' · sem vínculo')); continue; }
        const bloco = grupo('rpg9-bloco', no('h4', rotulo + ' · ' + m.nome), ...regrasDoModelo(mesa, m));
        if (emJogo) bloco.prepend(miniaturaModelo(mesa, ficha, m, rotulo));
        for (const h of m.habilidades) bloco.append(ficha.tipo==='modelo'?mesa.sistema.visualDaCarta(h,mesa.estado):habilidade(mesa, ficha, h, regrasDaCarta, emJogo));
        bloco.append(botao('Imprimir regras / PDF',b=>mesa.executar(b,()=>imprimirEstrutura(mesa,m))));
        painel.append(bloco);
    }
    if (!emJogo && mesa.estado.mestre) painel.append(botao('Alterar vínculos estruturais', () => {
        const selecao = seletoresEstruturais(mesa.estado, ficha);
        mesa.abrirFormulario('Vínculos de ' + ficha.nome, [selecao.painel], 'Salvar vínculos', () =>
            mesa.operar('vinculo_estrutural', { ficha_id: ficha.id, revisao: ficha.revisao, ...selecao.ler() }));
    }));
    return painel;
}

