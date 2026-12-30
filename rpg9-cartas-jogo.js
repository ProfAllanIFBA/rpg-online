import { visualDaCarta } from './rpg9-fichas.js?v=56';
import { imprimirCartas } from './rpg9-impressao.js?v=8';
import { legendaDaCarta, paDaCarta } from './rpg9-simbolos.js?v=6';
import { botao, grupo, no } from './rpg9-ui.js?v=8';

const sessoes = new WeakMap();
const contexto = mesa => JSON.stringify([mesa.sala, mesa.cenaId, mesa.estado.sessao_ativa_id, mesa.estado.eu, mesa.estado.mestre]);

function sessao(mesa) {
    const chave = contexto(mesa);
    if (sessoes.get(mesa)?.chave !== chave) {
        sessoes.set(mesa, { chave, imagens: new Map(), cartas: new Map(), fila: new Map() });
    }
    return sessoes.get(mesa);
}

function cartaDisponivel(mesa, id, { reveladaPor, ficha, modelo, personagem } = {}) {
    const e = mesa.estado;
    if (reveladaPor) return e.cartas_em_jogo?.find(c => c.carta_id === id && c.ficha_id === reveladaPor);
    if (personagem || modelo || ficha) {
        const atual = e.fichas.find(f => f.id === (personagem || ficha) && (e.mestre || f.delegada || f.dono_id === e.eu));
        if (personagem) return atual;
        const vinculos = atual ?? (!e.mestre && e.consultas?.[ficha]);
        if (!vinculos) return null;
        const estruturas = e.estruturas?.filter(m => [vinculos.raca_id, vinculos.arquetipo_id, ...(vinculos.modelos_adquiridos ?? [])].includes(m.id));
        if (modelo) return estruturas?.find(m => m.id === id);
        return estruturas?.flatMap(m => m.habilidades).find(h => h.id === id);
    }
    return e.cartas.find(c => c.id === id);
}

function chaveCarta(id, carta) { return id + ':' + carta.revisao + ':' + (carta.identificacao?.nivel ?? '') + ':' + (carta.identificacao?.revisao ?? ''); }

function podeLerImagem(mesa, id, revisao) {
    const e = mesa.estado;
    return e.cartas.some(c => c.id === id && c.revisao === revisao)
        || e.cartas_em_jogo?.some(c => c.carta_id === id && c.revisao === revisao)
        || e.estruturas?.some(m => m.habilidades.some(h => h.id === id && h.revisao === revisao));
}

function solicitarMiniatura(mesa, id, carta, imagem, aindaVisivel) {
    const cache = sessao(mesa);
    const chave = chaveCarta(id, carta);
    if (!cache.imagens.has(chave)) {
        cache.imagens.set(chave, { id, revisao: carta.revisao });
        cache.fila.set(chave, id);
        if (cache.fila.size === 1) queueMicrotask(() => carregarMiniaturas(mesa, cache));
    }
    cache.imagens.get(chave).promessa?.then(mostrar);
    if (cache.imagens.get(chave).resultado) mostrar(cache.imagens.get(chave).resultado);
    if (cache.fila.has(chave)) queueMicrotask(() => cache.imagens.get(chave)?.promessa?.then(mostrar));

    function mostrar(url) {
        if (!url || !imagem.isConnected || !aindaVisivel()) return;
        imagem.src = url;
        imagem.hidden = false;
    }
}

function carregarMiniaturas(mesa, cache) {
    const itens = [...cache.fila];
    cache.fila.clear();
    if (cache !== sessao(mesa)) return;
    for (let i = 0; i < itens.length; i += 25) {
        const lote = itens.slice(i, i + 25);
        const consulta = mesa.rpc('rpg9_miniaturas_cena', { p_cartas: [...new Set(lote.map(([, id]) => id))] });
        for (const [chave, id] of lote) {
            const item = cache.imagens.get(chave);
            if (!item) continue;
            item.promessa = consulta.then(fotos => {
                if (cache !== sessao(mesa) || !podeLerImagem(mesa, id, item.revisao)) return null;
                return item.resultado = fotos[id] ?? null;
            }).catch(() => {
                cache.imagens.delete(chave);
                return null;
            });
        }
    }
}

export function miniaturaCarta(mesa, carta, origem = {}) {
    const id = carta.carta_id ?? carta.id;
    const chave = contexto(mesa);
    const abrir = botao(null, origem.abrir ?? (() => abrirNaMesa(mesa, id, abrir, origem)), 'rpg9-miniatura-carta');
    abrir.setAttribute('aria-label', 'Ampliar carta de ' + carta.nome);
    abrir.dataset.tipo = origem.tipo ?? carta.tipo ?? '';
    const foto = no('img');
    foto.alt = '';
    foto.hidden = true;
    const arte = no('span', null, 'rpg9-miniatura-arte');
    arte.append(foto);
    const atual = cartaDisponivel(mesa, id, origem);
    const pa = origem.personagem || origem.modelo ? '' : paDaCarta(atual ?? carta);
    abrir.append(no('strong', carta.nome), arte,
        no('span', pa || abrir.dataset.tipo || 'Ver carta', 'rpg9-miniatura-tarja'));
    if (atual?.tem_foto && !origem.modelo && !origem.personagem) {
        solicitarMiniatura(mesa, id, atual, foto,
            () => { const c=cartaDisponivel(mesa,id,origem); return contexto(mesa)===chave && c?.tem_foto && chaveCarta(id,c)===chaveCarta(id,atual); });
    }
    return abrir;
}

export function fecharCartaDeJogo(mesa, devolverFoco = false) {
    const consulta = mesa.consultaCartaJogo;
    if (!consulta) return;
    mesa.consultaCartaJogo = null;
    consulta.painel.remove();
    if (devolverFoco && consulta.controle.isConnected) consulta.controle.focus({ preventScroll: true });
}

export function atualizarCartaDeJogo(mesa) {
    const cache = sessao(mesa);
    for (const itens of [cache.cartas, cache.imagens]) {
        for (const [chave, { id, revisao }] of itens) if (!podeLerImagem(mesa, id, revisao)) itens.delete(chave);
    }
    if (mesa.consultaCartaJogo && !mesa.consultaCartaJogo.autorizada()) fecharCartaDeJogo(mesa);
}

export async function dadosDaCarta(mesa, id, carta) {
    const cache = sessao(mesa);
    const chave = chaveCarta(id, carta);
    if (!cache.cartas.has(chave)) {
        const promessa = mesa.rpc('rpg9_carta', { p_carta: id }).then(dados => {
            if (!dados || chaveCarta(id,dados) !== chave) {
                cache.cartas.delete(chave);
                throw new Error('A carta mudou. Atualize a mesa e abra novamente.');
            }
            return dados;
        }).catch(erro => { cache.cartas.delete(chave); throw erro; });
        cache.cartas.set(chave, { id, revisao: carta.revisao, promessa });
    }
    return cache.cartas.get(chave).promessa;
}

async function abrirNaMesa(mesa, id, controle, origem) {
    const carta = cartaDisponivel(mesa, id, origem);
    if (!carta || mesa.trocaPendente) return;
    const chave = contexto(mesa);
    const autorizada = () => {
        const atual = cartaDisponivel(mesa, id, origem);
        return contexto(mesa) === chave && (!origem.preparar || controle.isConnected) && atual && chaveCarta(id,atual) === chaveCarta(id,carta)
            && (!origem.modelo || JSON.stringify(atual) === JSON.stringify(carta));
    };
    fecharCartaDeJogo(mesa);
    const painel = no('aside', null, 'rpg9-consulta-carta rpg9-pilha');
    painel.setAttribute('aria-label', 'Consulta de carta');
    const titulo = no('h2', origem.nome ?? carta.nome);
    titulo.tabIndex = -1;
    const fechar = botao('Fechar carta', () => fecharCartaDeJogo(mesa, true));
    const chat = no('a', 'Ir ao chat');
    chat.href = '#tituloChat';
    const mapa = no('a', 'Ir ao mapa');
    mapa.href = '#rpg9-mapa-cena';
    painel.append(grupo('rpg9-linha', titulo, fechar), grupo('rpg9-acoes', ...(mesa.cena.ativo ? [mapa] : []), chat));
    painel.addEventListener('keydown', evento => {
        if (evento.key === 'Escape') {
            evento.preventDefault();
            fecharCartaDeJogo(mesa, true);
        }
    });
    const resumo = no('small', controle.getAttribute('aria-description'));
    let preparar;
    if (origem.preparar) {
        preparar = botao('Preparar', () => {
            if (!autorizada() || origem.preparar.disabled) return;
            fecharCartaDeJogo(mesa);
            origem.preparar.click();
        });
        preparar.disabled = origem.preparar.disabled;
        painel.append(grupo('rpg9-linha', resumo, preparar));
    }
    painel.tabIndex = 0;
    const status = no('p', 'Carregando carta…');
    status.setAttribute('role', 'status');
    painel.append(status);
    mesa.raiz.append(painel);
    const consulta = mesa.consultaCartaJogo = { painel, controle, autorizada, resumo, preparar };
    titulo.focus({ preventScroll: true });
    try {
        const dados = origem.montar ? carta : await dadosDaCarta(mesa, id, carta);
        if (mesa.consultaCartaJogo !== consulta || !autorizada()) return;
        const montar = origem.montar ?? (c => visualDaCarta(c, mesa.estado));
        status.remove();
        painel.append(montar(dados), legendaDaCarta());
        if (!origem.montar) painel.append(botao('Imprimir / PDF', b => mesa.executar(b, () => {
            if (autorizada()) return imprimirCartas([dados], montar);
        })));
    } catch (erro) {
        if (mesa.consultaCartaJogo === consulta && autorizada()) status.textContent = erro.message || 'Não foi possível abrir a carta.';
    }
}

