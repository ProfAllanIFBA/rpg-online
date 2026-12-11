import { botao, campo, grupo, no, seletor, textoVazio } from './rpg9-ui.js?v=8';
import { mostrarAvatar } from './rpg9-midia.js?v=3';
import { painelEscapes } from './rpg9-condicoes.js?v=6';
import { abrirEfeito, ajudaNaCondicao, nomeDoEfeito } from './rpg9-efeitos.js?v=11';

const chaveDaFoto = carta => carta.carta_id + ':' + carta.revisao;

export function painelCartasEmJogo(mesa) {
    const conteudo = grupo('rpg9-pilha');
    const condicoesDoJogador = no('section', null, 'rpg9-pilha');
    const elemento = no('details', null, 'rpg9-categoria rpg9-em-jogo');
    const titulo = no('summary', 'Cartas e condições em jogo');
    const cache = new Map();
    const pendentes = new Set();
    let pinos = [];
    let assinatura, ultimoEstado;

    elemento.append(titulo, conteudo);
    elemento.addEventListener('toggle', () => {
        if (!elemento.open) return;
        renderizar();
        carregarFotos();
    });

    function atualizar(estadoCena) {
        pinos = estadoCena?.pinos ?? [];
        const estado = mesa.estado;
        elemento.hidden = !estado.mestre;
        if (ultimoEstado !== estado) { atualizarCondicoes(); ultimoEstado = estado; }
        if (!estado.mestre) {
            elemento.open = false;
            conteudo.replaceChildren();
            assinatura = null;
            return;
        }
        const cartas = estado.cartas_em_jogo ?? [];
        const efeitos = (estado.efeitos ?? []).filter(e => e.ativo && e.visivel_na_cena);
        titulo.textContent = 'Cartas e condições em jogo' + (cartas.length + efeitos.length ? ' (' + (cartas.length + efeitos.length) + ')' : '');
        const atual = JSON.stringify([estado.mestre, estado.cena_acoes, estado.sessao_ativa_id, cartas, efeitos,
            pinos.map(({ id, nome, avatar }) => [id, nome, avatar])]);
        if (assinatura === atual) return;
        assinatura = atual;
        if (elemento.open) {
            renderizar();
            carregarFotos();
        }
    }

    function atualizarCondicoes() {
        const e = mesa.estado;
        condicoesDoJogador.hidden = e.mestre;
        if (e.mestre) return;
        const fichas = e.fichas.filter(f => f.tipo === 'jogador' && f.na_cena && f.dono_id === e.eu);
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
        const abrir = botao(carta.nome, b => mesa.sistema.consultarCarta(mesa, carta.carta_id, b), 'rpg9-link rpg9-em-jogo-carta');
        if (carta.tem_foto) {
            const imagem = no('img', null, 'rpg9-em-jogo-miniatura');
            const chave = chaveDaFoto(carta);
            imagem.alt = '';
            imagem.dataset.miniatura = chave;
            imagem.hidden = !cache.get(chave);
            if (!imagem.hidden) imagem.src = cache.get(chave);
            abrir.prepend(imagem);
        }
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
        const condicoes = efeitos.filter(e => e.ativo && e.visivel_na_cena);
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

    async function carregarFotos() {
        const porId = new Map((mesa.estado.cartas_em_jogo ?? []).filter(carta => carta.tem_foto
            && !cache.has(chaveDaFoto(carta)) && !pendentes.has(chaveDaFoto(carta))).map(carta => [carta.carta_id, carta]));
        const cartas = [...porId.values()];
        for (const carta of cartas) pendentes.add(chaveDaFoto(carta));
        for (let i = 0; i < cartas.length; i += 25) {
            const lote = cartas.slice(i, i + 25);
            try {
                const fotos = await mesa.rpc('rpg9_miniaturas_cena', { p_cartas: lote.map(c => c.carta_id) });
                for (const carta of lote) {
                    const chave = chaveDaFoto(carta);
                    const foto = fotos[carta.carta_id];
                    if (!foto) continue;
                    cache.set(chave, foto);
                    for (const imagem of conteudo.querySelectorAll('img[data-miniatura]')) {
                        if (imagem.dataset.miniatura !== chave) continue;
                        imagem.src = foto;
                        imagem.hidden = false;
                    }
                }
            } catch {
                // O cartão continua consultável enquanto a miniatura estiver indisponível.
            } finally {
                for (const carta of lote) pendentes.delete(chaveDaFoto(carta));
            }
        }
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
