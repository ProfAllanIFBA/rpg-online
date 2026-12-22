import { botao, campo, grupo, no, seletor, textoVazio } from './rpg9-ui.js?v=8';
import { mostrarAvatar } from './rpg9-midia.js?v=3';
import { painelEscapes } from './rpg9-condicoes.js?v=7';
import { abrirEfeito, ajudaNaCondicao, nomeDoEfeito } from './rpg9-efeitos.js?v=14';

export function painelCartasEmJogo(mesa) {
    const conteudo = grupo('rpg9-pilha');
    const condicoesDoJogador = no('section', null, 'rpg9-pilha');
    const elemento = no('details', null, 'rpg9-categoria rpg9-em-jogo');
    const titulo = no('summary', 'Cartas e condições em jogo');
    let pinos = [];
    let assinatura, ultimoEstado;

    elemento.append(titulo, conteudo);
    elemento.addEventListener('toggle', () => {
        if (!elemento.open) return;
        renderizar();
    });

    function atualizar(estadoCena) {
        pinos = estadoCena?.pinos ?? [];
        const estado = mesa.estado;
        elemento.hidden = !estado.mestre && !estado.cartas_em_jogo?.length;
        if (ultimoEstado !== estado) { atualizarCondicoes(); ultimoEstado = estado; }
        if (elemento.hidden) {
            elemento.open = false;
            conteudo.replaceChildren();
            assinatura = null;
            return;
        }
        const cartas = estado.cartas_em_jogo ?? [];
        const efeitos = estado.mestre ? (estado.efeitos ?? []).filter(e => e.ativo && e.visivel_na_cena) : [];
        titulo.textContent = (estado.mestre ? 'Cartas e condições em jogo' : 'Cartas reveladas na cena') + (cartas.length + efeitos.length ? ' (' + (cartas.length + efeitos.length) + ')' : '');
        const atual = JSON.stringify([estado.mestre, estado.cena_acoes, estado.sessao_ativa_id, cartas, efeitos,
            pinos.map(({ id, nome, avatar }) => [id, nome, avatar])]);
        if (assinatura === atual) return;
        assinatura = atual;
        if (elemento.open) renderizar();
        else conteudo.replaceChildren();
    }

    function atualizarCondicoes() {
        const e = mesa.estado;
        condicoesDoJogador.hidden = e.mestre;
        if (e.mestre) return;
        const fichas = e.fichas.filter(f => f.na_cena && (f.delegada || (f.tipo === 'jogador' && f.dono_id === e.eu)));
        const linhas = [];
        for (const efeito of e.efeitos.filter(x => x.ativo)) {
            const propria = fichas.some(f => f.efeitos_ativos?.includes(efeito.numero));
            const ajuda = efeito.visivel_na_cena ? ajudaNaCondicao(mesa, efeito) : null;
            if (!propria && !ajuda) continue;
            linhas.push(grupo('rpg9-bloco', botao(nomeDoEfeito(efeito), b => abrirEfeito(mesa, efeito.numero, b)),
                ...(ajuda ? [ajuda] : [])));
        }
        for (const f of fichas) if (f.escapes_ativos?.length) linhas.push(painelEscapes(mesa, f, () => {}));
        condicoesDoJogador.replaceChildren(no('h3', 'Condições em que posso atuar'),
            ...(linhas.length ? linhas : [textoVazio('Nenhuma condição disponível nesta cena.')]));
    }

    function avatar(ficha, nome) {
        const pino = pinos.find(p => p.id === ficha);
        return grupo('rpg9-em-jogo-personagem', mostrarAvatar(mesa.midias, nome, pino?.avatar), no('span', nome));
    }

    function montarCarta(carta, dadosCena) {
        const abrir = mesa.sistema.miniaturaCarta(mesa, carta, { reveladaPor: carta.ficha_id });
        const item = no('li', null, 'rpg9-em-jogo-linha');
        item.append(avatar(carta.ficha_id, carta.personagem), abrir);
        if (mesa.estado.mestre) {
            const ocultar = botao('Ocultar', b => mesa.executar(b, () => mesa.operar('ocultar_carta', {
                ficha_id: carta.ficha_id, carta_id: carta.carta_id, ...dadosCena
            })));
            ocultar.setAttribute('aria-label', 'Ocultar ' + carta.nome + ' de ' + carta.personagem);
            item.append(ocultar);
        }
        return item;
    }

    function renderizar() {
        const { mestre, cartas_em_jogo: cartas = [], efeitos = [], cena_acoes, sessao_ativa_id } = mesa.estado;
        const dadosCena = { cena_acoes, sessao_id: sessao_ativa_id ?? null };
        const condicoes = mestre ? efeitos.filter(e => e.ativo && e.visivel_na_cena) : [];
        const partes = [];
        if (mestre) partes.push(botao('Revelar carta', () => revelar(dadosCena)));
        if (cartas.length) {
            const lista = no('ul', null, 'rpg9-em-jogo-lista');
            lista.append(...cartas.map(carta => montarCarta(carta, dadosCena)));
            partes.push(lista);
        }
        if (condicoes.length) {
            const lista = no('ul', null, 'rpg9-em-jogo-lista');
            for (const efeito of condicoes) {
                const item = no('li', null, 'rpg9-em-jogo-linha');
                const alvos = efeito.alvos.filter(alvo => pinos.some(pino => pino.id === alvo.id));
                if (alvos.length) item.append(grupo('rpg9-acoes', ...alvos.map(alvo => avatar(alvo.id, alvo.nome))));
                item.append(botao('E' + efeito.numero + ' · ' + nomeDoEfeito(efeito),
                    b => abrirEfeito(mesa, efeito.numero, b), 'rpg9-link'));
                lista.append(item);
            }
            partes.push(no('h3', 'Condições reveladas'), lista);
        }
        if (!cartas.length && !condicoes.length) partes.push(textoVazio('Nenhuma carta ou condição revelada nesta cena.'));
        conteudo.replaceChildren(...partes);
    }

    function revelar(dadosCena) {
        const { fichas, cartas, cartas_em_jogo: reveladas = [] } = mesa.estado;
        const personagens = fichas.filter(f => pinos.some(p => p.id === f.id));
        if (!personagens.length) {
            mesa.abrirDialogo('Revelar carta', textoVazio('Adicione os personagens ao mapa da cena primeiro.'));
            return;
        }
        const ficha = seletor(personagens.map(f => [f.id, f.nome]));
        const carta = seletor([]);
        const carregarCartas = () => {
            const alvo = personagens.find(f => f.id === ficha.value);
            const prontas = new Set([...alvo.cartas, ...(alvo.acoes_basicas ?? [])]);
            const abertas = new Set(reveladas.filter(r => r.ficha_id === ficha.value).map(r => r.carta_id));
            const opcoes = cartas.filter(c => prontas.has(c.id) && !abertas.has(c.id));
            carta.replaceChildren(...opcoes.map(c => new Option(c.nome, c.id)));
            if (!opcoes.length) carta.add(new Option('Nenhuma carta pronta para revelar', ''));
            carta.required = true;
        };
        ficha.addEventListener('change', carregarCartas);
        carregarCartas();
        mesa.abrirFormulario('Revelar carta', [campo('Personagem da cena', ficha), campo('Carta ou ação básica', carta)],
            'Revelar para todos', () => mesa.operar('revelar_carta', {
                ficha_id: ficha.value, carta_id: carta.value, ...dadosCena
            }));
    }

    return { elemento, condicoesDoJogador, atualizar };
}
