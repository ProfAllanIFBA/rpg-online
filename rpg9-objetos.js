import { botao, campo, entrada, grupo, no, numero, seletor, seletorAtributo } from './rpg9-ui.js?v=8';
import { editorDeAjustes } from './rpg9-efeitos.js?v=14';
import { editorRecompensas } from './rpg9-inventario.js?v=2';
import { editorSegredo } from './rpg9-segredos.js?v=1';

const tipos = [['porta', 'Porta'], ['bau', 'Baú'], ['armadilha', 'Armadilha']];
const tiposPorId = Object.fromEntries(tipos);
const icones = { porta: '🚪', bau: '🧰', armadilha: '⚠️' };
const contexto = mesa => ({ cena_id: mesa.cenaId, sessao_id: mesa.estado.sessao_ativa_id ?? null });
const porcentagem = valor => entrada('number', valor / 100, { min: 0, max: 100, step: 0.01, required: true });

function estadoObjeto(o) {
    if (o.somente_consulta) return 'Consulta reservada';
    if (o.pendente) return 'Teste no chat';
    if (o.resolvido) return { porta: 'Aberta', bau: 'Aberto', armadilha: 'Desarmada' }[o.tipo];
    return { porta: 'Fechada', bau: 'Fechado', armadilha: 'Armada' }[o.tipo];
}

function editorDesfecho(titulo, dados = {}) {
    const painel = no('details');
    const narrativa = entrada('text', dados.narrativa, { maxLength: 400 });
    const duracao = entrada('number', dados.duracao, { min: 1, max: 9999, placeholder: 'Até encerrar' });
    const ajustes = editorDeAjustes();
    ajustes.preencher(dados.ajustes ?? {});
    painel.append(no('summary', titulo), campo('Texto no chat', narrativa), ajustes.painel, campo('Duração do ajuste em turnos', duracao));
    return { painel, ler: () => ({ narrativa: narrativa.value, duracao: numero(duracao), ajustes: ajustes.ler() }) };
}

function editar(cena, objeto = {}) {
    const mesa = cena.mesa;
    const local = contexto(mesa);
    const id = objeto.id ?? crypto.randomUUID();
    const nome = entrada('text', objeto.nome, { required: true, maxLength: 80 });
    const tipo = seletor(tipos, objeto.tipo);
    const x = porcentagem(objeto.x ?? 5000), y = porcentagem(objeto.y ?? 5000);
    const raio = porcentagem(objeto.raio ?? 1000);
    const modo = seletor([['direta', 'Direta'], ['perto', 'Por aproximação']], objeto.raio ? 'perto' : 'direta');
    function mostrarRaio() { raio.disabled = modo.value === 'direta'; }
    mostrarRaio();
    raio.min = 0.01;
    modo.onchange = mostrarRaio;
    const cartas = mesa.estado.cartas.filter(c => !c.basica && !c.estrutural);
    const solucoes = grupo('rpg9-pilha');
    const linhas = new Map();
    const adicionar = botao('Adicionar solução', () => linha());
    function linha(regra = {}) {
        const titulo = entrada('text', regra.nome, { required: true, maxLength: 80 });
        const carta = seletor([['', 'Nenhuma'], ...cartas.map(c => [c.id, c.nome])], regra.carta_id);
        const atributo = seletorAtributo(regra.atributo ?? '', true);
        const nd = entrada('number', regra.nd ?? 10, { required: true, min: 1, max: 9999 });
        atributo.onchange = () => { nd.disabled = !atributo.value; };
        atributo.onchange();
        const item = grupo('rpg9-bloco', campo('Nome da solução', titulo), campo('Carta ou item exigido', carta),
            grupo('rpg9-grade', campo('Atributo do teste', atributo), campo('ND', nd)),
            botao('Retirar solução', () => { linhas.delete(item); item.remove(); adicionar.disabled = false; }));
        linhas.set(item, () => ({ nome: titulo.value, carta_id: carta.value || null,
            atributo: atributo.value || null, nd: atributo.value ? numero(nd) : null }));
        solucoes.append(item);
        adicionar.disabled = linhas.size >= 12;
    }
    for (const regra of objeto.solucoes ?? [{}]) linha(regra);
    const sucesso = editorDesfecho('Consequência do sucesso', objeto.sucesso);
    const falha = editorDesfecho('Consequência da falha', objeto.falha);
    const recompensas = editorRecompensas(cartas, objeto.itens);
    const segredo = mesa.cenaId && editorSegredo(mesa, cena.segredos?.regra(objeto.id));
    mesa.abrirFormulario(objeto.id ? 'Configurar ' + objeto.nome : 'Novo objeto de cenário', [
        campo('Nome do objeto', nome), campo('Tipo de objeto', tipo),
        grupo('rpg9-grade', campo('Posição horizontal (%)', x), campo('Posição vertical (%)', y)),
        campo('Interação', modo), campo('Alcance (% do mapa)', raio), ...(segredo ? [segredo.painel] : []),
        no('h3', 'Soluções preparadas'), solucoes, adicionar, sucesso.painel, falha.painel,
        no('h3', 'Recompensas ao resolver'), ...recompensas.campos
    ], 'Salvar objeto', async () => {
        await mesa.operar('salvar_objeto', { ...local, id, revisao: objeto.revisao, tipo: tipo.value, nome: nome.value,
            x: Math.round(numero(x)*100), y: Math.round(numero(y)*100), raio: raio.disabled ? 0 : Math.round(numero(raio)*100),
            solucoes: [...linhas.values()].map(ler => ler()), sucesso: sucesso.ler(), falha: falha.ler(), itens: recompensas.ler(),
            segredo: segredo ? segredo.ler() : null });
        await cena.carregar();
    });
}

function atores(cena, objeto) {
    const { estado } = cena.mesa;
    if (estado.pode_agir_cena === false) return [];
    return estado.fichas.filter(f => (f.tipo === 'npc' || (f.tipo === 'jogador' && f.formacao_confirmada))
        && f.na_cena !== false && !f.condicao?.fora && (estado.mestre || f.dono_id === estado.eu)
        && (!objeto.raio || cena.estado?.pinos.some(p => p.id === f.id && Math.hypot(p.x-objeto.x,p.y-objeto.y) <= objeto.raio)));
}

function improvisar(cena, o, ficha, dados) {
    const mesa = cena.mesa;
    const nome = entrada('text', '', { required: true, maxLength: 80, placeholder: 'Ex.: Arrombar a porta' });
    const modo = seletor([['teste', 'Teste no chat'], ['sucesso', 'Confirmar sucesso'], ['falha', 'Confirmar falha']]);
    const atributo = seletorAtributo('F');
    const nd = entrada('number', 10, { required: true, min: 1, max: 9999 });
    const tempo = entrada('number', 0, { required: true, min: 0, max: 9999 });
    modo.onchange = () => { atributo.disabled = nd.disabled = modo.value !== 'teste'; };
    mesa.abrirFormulario('Arbitrar tentativa · ' + o.nome, [no('p', ficha.nome), campo('Ação improvisada', nome),
        campo('Resolução', modo), grupo('rpg9-grade', campo('Atributo', atributo), campo('ND', nd)),
        campo('Minutos no relógio narrativo', tempo, 'O tempo avança quando a tentativa é resolvida, inclusive na falha.')],
    'Confirmar tentativa', async () => {
        await mesa.operar('improvisar_objeto', { ...dados, ficha_id: ficha.id, minutos: numero(tempo),
            desfecho: modo.value, improviso: { nome: nome.value, ...(modo.value === 'teste' && { atributo: atributo.value, nd: numero(nd) }) } });
        await cena.carregar();
    });
}

function abrir(cena, o) {
    const mesa = cena.mesa;
    const dados = { ...contexto(mesa), id: o.id, revisao: o.revisao };
    const fichas = atores(cena, o);
    const painel = grupo('rpg9-pilha', no('p', tiposPorId[o.tipo] + ' · ' + estadoObjeto(o)));
    if (o.ultimo_resultado) painel.append(no('p', o.ultimo_resultado));
    if (o.pendente) painel.append(no('p', 'Use Realizar teste no chat. O mestre também pode cancelar a tentativa lá.'));
    if (!o.resolvido && !o.pendente) {
        if (mesa.estado.mestre && !cena.objetos.novo.disabled) {
            painel.append(botao('Configurar objeto', () => editar(cena, o)));
            painel.append(botao('Posicionar no mapa', () => {
                mesa.dialogo.close();
                cena.objetos.posicionar(o, dados);
            }));
        }
        if (o.somente_consulta) painel.append(no('p', 'A interação estará disponível após a revelação ao grupo.'));
        else if (!fichas.length) painel.append(no('p', o.raio ? 'Aproxime um pino participante para interagir.' : 'Esta cena exige um personagem participante.'));
        else {
            const ficha = seletor(fichas.map(f => [f.id, f.nome]));
            painel.append(campo('Personagem que interage', ficha));
            o.solucoes.forEach((regra, indice) => {
                const carta = mesa.estado.cartas.find(c => c.id === regra.carta_id);
                const rotulo = [regra.nome, regra.carta_id && ('Requer ' + (carta?.nome ?? 'item da solução')),
                    regra.atributo && ('1d + ' + regra.atributo + ' ≥ ' + regra.nd)].filter(Boolean).join(' · ');
                painel.append(botao(rotulo, b => mesa.executar(b, async () => {
                    await mesa.operar('interagir_objeto', { ...dados, ficha_id: ficha.value, solucao: indice });
                    mesa.dialogo.close();
                    await cena.carregar();
                })));
            });
            if (mesa.estado.mestre) painel.append(botao('Arbitrar tentativa', () => improvisar(cena, o, fichas.find(f => f.id === ficha.value), dados)));
        }
    }
    mesa.abrirDialogo(o.nome, painel);
}

export function objetosDaCena(cena) {
    const novo = botao('Novo objeto de cenário', () => editar(cena));
    const proximidade = grupo('rpg9-acoes');
    proximidade.setAttribute('aria-live', 'polite');
    const lista = no('details');
    const resumo = no('summary', 'Objetos da cena');
    const atalhos = grupo('rpg9-acoes');
    lista.append(resumo, atalhos);
    const painel = grupo('rpg9-pilha', lista, proximidade);
    let versaoLista = '';
    const botoes = new Map();
    let posicionamento;
    const cancelar = () => { posicionamento = null; atualizar(); };
    cena.quadro.addEventListener('click', e => {
        if (!posicionamento) return;
        e.stopImmediatePropagation();
        const { o, dados } = posicionamento;
        const rect = cena.quadro.getBoundingClientRect();
        const coord = (v, lado) => Math.max(0, Math.min(10000, Math.round(10000 * v / lado)));
        cancelar();
        cena.mesa.executar(novo, async () => {
            await cena.mesa.operar('salvar_objeto', { ...o, ...dados,
                x: coord(e.clientX - rect.left, rect.width), y: coord(e.clientY - rect.top, rect.height) });
            await cena.carregar();
        });
    }, true);
    function posicionar(o, dados) {
        posicionamento = { o, dados };
        atualizar();
    }
    function atualizar() {
        const objetos = cena.estado?.objetos ?? [];
        const proximo = [];
        for (const o of objetos) {
            let pino = botoes.get(o.id);
            if (!pino) {
                pino = botao('', () => abrir(cena, cena.estado.objetos.find(atual => atual.id === o.id)), 'rpg9-cena-pino rpg9-objeto-cena');
                const nomeCurto = no('span', '', 'rpg9-cena-nome rpg9-cena-nome-curto');
                nomeCurto.setAttribute('aria-hidden', 'true');
                pino.append(no('span', '', 'rpg9-avatar'), no('span', '', 'rpg9-cena-nome'), nomeCurto);
                pino.addEventListener('click', e => e.stopPropagation());
                botoes.set(o.id, pino);
                cena.quadro.append(pino);
            }
            const rotulo = o.nome + ' · ' + estadoObjeto(o);
            pino.firstChild.textContent = icones[o.tipo];
            pino.children[1].textContent = rotulo;
            pino.lastElementChild.textContent = cena.rotulosCurtos?.get(o.id) ?? o.nome;
            pino.setAttribute('aria-label', rotulo);
            pino.title = rotulo;
            cena.posicionar(pino, o);
            if (o.raio && !o.resolvido && !o.pendente && !o.somente_consulta && atores(cena, o).length)
                proximo.push(botao('Interagir por proximidade · ' + o.nome, () => abrir(cena, o)));
        }
        for (const [id, pino] of botoes) {
            if (!objetos.some(o => o.id === id)) { pino.remove(); botoes.delete(id); }
        }
        if (posicionamento && !objetos.some(o => o.id === posicionamento.o.id && o.revisao === posicionamento.o.revisao))
            posicionamento = null;
        if (posicionamento) proximo.unshift(no('span', 'Escolha no mapa a posição de ' + posicionamento.o.nome),
            botao('Cancelar posicionamento', cancelar));
        proximidade.replaceChildren(...proximo);
        proximidade.hidden = !proximo.length;
        const versao = objetos.map(o => [o.id, o.revisao, o.somente_consulta].join('/')).join(',');
        if (versao !== versaoLista) {
            versaoLista = versao;
            resumo.textContent = 'Objetos da cena (' + objetos.length + ')';
            atalhos.replaceChildren(...objetos.map(o => botao('Ver ' + o.nome + ' · ' + estadoObjeto(o), () => abrir(cena, cena.estado.objetos.find(atual => atual.id === o.id)))));
        }
        painel.hidden = !objetos.length;
        novo.disabled = !cena.estado || cena.mesa.estado.cenas?.some(c => c.id === cena.mesa.cenaId && c.estado === 'encerrada');
    }
    return { painel, novo, atualizar, posicionar, abrir: objeto => abrir(cena, objeto) };
}
