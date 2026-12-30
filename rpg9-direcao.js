import { abrirHistorico } from './rpg9-historico.js?v=2';
import { painelAutomacao, resumoAutomacao } from './rpg9-automacao.js?v=1';
// Etapa 41: composição de controles existentes, sem novo estado de jogo ou RPC.
import { atributos, botao, campo, grupo, no, paPorTurno, reservas, saldoPa, seletor, textoVazio } from './rpg9-ui.js?v=8';
import { mostrarAvatar } from './rpg9-midia.js?v=5';
import { abrirTesteDirecionado, precisaAbrirCenaDoTeste, catalogoTestesDirecionados } from './rpg9-testes-direcionados.js?v=21';
import { criarTeste, mostrarTeste } from './rpg9-jogadas.js?v=54';
import { horarioNarrativo } from './rpg9-tempo.js?v=1';
import { nomeDoEfeito } from './rpg9-efeitos.js?v=14';
import { acervo } from './rpg9-disponibilidade.js?v=18';
import { abrirBiblioteca } from './rpg9-biblioteca.js?v=2';

const rotulos = {
    elenco: 'Elenco', pendencias: 'Pendências e testes', tempo: 'Turnos e tempo',
    eventos: 'Eventos e diálogos', missoes: 'Missões e recompensas',
    segredos: 'Segredos e revelações', navegacao: 'Navegação', automacao: 'Automação'
};
const ordemInicial = Object.keys(rotulos);
const presentes = e => (e.fichas ?? []).filter(f => f.tipo !== 'modelo' && f.na_cena === true);
const pendencias = e => (e.testes_pendentes ?? []).length + (e.defesas_pendentes ?? []).length
    + (e.acoes_recentes ?? []).filter(a => a.situacao === 'pendente').length
    + (e.testes ?? []).filter(t => t.situacao === 'aberto').length
    + (e.propostas_taticas ?? []).length + (e.duplas?.propostas ?? []).length
    + (e.investigacao?.investigacoes ?? []).filter(h => ['teste', 'proposta'].includes(h.estado)).length;
const emJogo = e => e.mestre === true && e.modo === 'rpg9';

export class PainelDirecao {
    constructor(cena) {
        this.cena = cena;
        this.mesa = cena.mesa;
        this.chave = 'rpg9-direcao:' + this.mesa.estado.eu;
        this.ordem = [...ordemInicial];
        this.secao = 'elenco';
        this.aberto = true;
        try {
            const p = JSON.parse(localStorage.getItem(this.chave));
            if (p?.ordem?.length === ordemInicial.length - 1 && !p.ordem.includes('automacao')) p.ordem.push('automacao');
            if (p && Array.isArray(p.ordem) && p.ordem.length === ordemInicial.length
                && ordemInicial.every(k => p.ordem.includes(k))) this.ordem = p.ordem;
            if (p && ordemInicial.includes(p.secao)) this.secao = p.secao;
            if (typeof p?.aberto === 'boolean') this.aberto = p.aberto;
        } catch {}
        this.painel = no('section', null, 'rpg9-direcao');
        this.painel.setAttribute('aria-label', 'Painel de direção do mestre');
        this.painel.hidden = true;
        this.resumo = no('small');
        this.recolher = botao('Recolher direção', () => {
            this.aberto = !this.aberto;
            this.salvar();
            this.atualizar(true);
        });
        this.recolher.setAttribute('aria-controls', 'rpg9-direcao-conteudo');
        const mapa = no('a', 'Mapa'); mapa.href = '#rpg9-mapa-cena';
        const chat = no('a', 'Chat'); chat.href = '#tituloChat';
        this.nav = no('nav', null, 'rpg9-direcao-nav');
        this.nav.setAttribute('aria-label', 'Seções da direção');
        this.corpo = grupo('rpg9-pilha rpg9-direcao-corpo');
        this.corpo.id = 'rpg9-direcao-corpo';
        this.corpo.setAttribute('role', 'region');
        this.organizacao = grupo('rpg9-acoes');
        this.conteudo = grupo('rpg9-pilha', this.nav, this.organizacao, this.corpo);
        this.conteudo.id = 'rpg9-direcao-conteudo';
        this.solicitar = botao('Solicitar teste', () => abrirTesteDirecionado(this.mesa), 'rpg9-primario');
        this.fluxos = botao('Eventos', b => this.mesa.executar(b, () => this.mesa.sistema.abrirFluxos(this.mesa)));
        this.painel.append(grupo('rpg9-direcao-topo', no('h3', 'Direção do mestre'), this.resumo,
            grupo('rpg9-acoes', mapa, chat, this.recolher)),
            grupo('rpg9-acoes rpg9-direcao-atalhos', this.solicitar, this.fluxos, botao('Histórico', () => abrirHistorico(this.mesa))), this.conteudo);
        this.movidos = new Map();
        cena.palco.before(this.painel);
    }

    salvar() {
        // Somente preferências de apresentação; jamais fichas, IDs de cena ou dados reservados.
        try { localStorage.setItem(this.chave, JSON.stringify({ ordem: this.ordem, secao: this.secao, aberto: this.aberto })); } catch {}
    }

    mover(elemento, destino = this.corpo) {
        if (!elemento || !elemento.parentNode) return;
        if (!this.movidos.has(elemento)) {
            const marca = document.createComment('posição anterior ao painel de direção');
            elemento.before(marca);
            this.movidos.set(elemento, marca);
        }
        destino.append(elemento);
    }

    liberar() {
        for (const [elemento, marca] of this.movidos) {
            if (this.corpo.contains(elemento)) marca.replaceWith(elemento);
            else marca.remove();
        }
        this.movidos.clear();
        // Diário e mapa-múndi têm instância única e retornam às abas tradicionais.
        this.corpo.replaceChildren();
        this.ultimaSecao = null;
    }

    sair() {
        this.edicao = null;
        this.liberar();
        this.painel.hidden = true;
        this.resumo.textContent = '';
        this.nav.replaceChildren();
        this.organizacao.replaceChildren();
        this.assinatura = null;
        this.contexto = null;
    }

    selecionar(k) {
        if (!emJogo(this.mesa.estado) || this.mesa.trocaPendente) return;
        if (k !== this.secao) this.corpo.scrollTop = 0;
        this.secao = k;
        this.salvar();
        this.atualizar(true);
        this.nav.querySelector('[aria-pressed="true"]')?.focus({ preventScroll: true });
    }

    atualizar(forcar = false) {
        const { mesa, cena } = this;
        const e = mesa.estado;
        if (!emJogo(e) || !cena.ativo) { this.sair(); return; }
        this.painel.hidden = false;
        this.solicitar.disabled = e.pode_agir_cena === false || Boolean(precisaAbrirCenaDoTeste(mesa));
        this.fluxos.disabled = !mesa.cenaId || e.pode_agir_cena === false;
        this.painel.inert = Boolean(mesa.trocaPendente);
        this.conteudo.hidden = !this.aberto;
        this.recolher.textContent = this.aberto ? 'Recolher direção' : 'Expandir direção';
        this.recolher.setAttribute('aria-expanded', String(this.aberto));
        const fila = e.automacao?.fila?.length ?? 0;
        const fichas = presentes(e), n = pendencias(e) + fila;
        const contexto = JSON.stringify([mesa.cenaId, e.sessao_ativa_id, e.eu]);
        const mapa = cena.estado?.revisao >= 0 ? cena.estado : null;
        const dialogos = mapa?.dialogos ?? [];
        const escolhas = dialogos.filter(d => ['proposta', 'teste'].includes(d.estado)).length;
        const segredos = mapa?.segredos?.elementos?.filter(s => !s.grupo).length ?? 0;
        this.resumo.textContent = [e.cenas?.find(c => c.id === mesa.cenaId)?.nome ?? 'Mesa principal',
            e.pode_agir_cena === false ? 'Em consulta ou preparação' : null,
            e.turnos_ativos === false ? 'Sem turnos' : 'Turno ' + e.turno + (e.vez ? ' · ' + mesa.nomeJogador(e.vez) : ' · Vez livre'),
            Number.isInteger(e.minuto_narrativo) ? horarioNarrativo(e.minuto_narrativo) : null,
            resumoAutomacao(e,mesa.cenaId), n ? n + ' pendência(s)' : 'Sem pendências',
            escolhas ? escolhas + ' escolha(s) em análise' : null].filter(Boolean).join(' · ');
        this.resumo.classList.toggle('rpg9-direcao-atencao', n + escolhas > 0);
        if (!this.aberto) { this.liberar(); this.assinatura = null; return; }
        const mudouContexto = contexto !== this.contexto;
        if (mudouContexto || this.ultimaSecao !== this.secao) {
            this.liberar();
            this.mapaAberto = false;
        }
        this.contexto = contexto;

        const contagens = { elenco: fichas.length, pendencias: n, eventos: escolhas, segredos, automacao: fila + (e.automacao?.pausas ?? 0) + (e.automacao?.encontros ?? 0) };
        const navSig = JSON.stringify([this.ordem, this.secao, contagens]);
        if (navSig !== this.navSig || !this.nav.childElementCount) {
            this.navSig = navSig;
            this.nav.replaceChildren(...this.ordem.map(k => {
                const b = botao(rotulos[k] + (contagens[k] ? ' (' + contagens[k] + ')' : ''), () => this.selecionar(k));
                b.setAttribute('aria-pressed', String(k === this.secao));
                b.setAttribute('aria-controls', this.corpo.id);
                return b;
            }));
            const i = this.ordem.indexOf(this.secao);
            const deslocar = delta => {
                [this.ordem[i], this.ordem[i + delta]] = [this.ordem[i + delta], this.ordem[i]];
                this.salvar(); this.atualizar(true);
            };
            const anterior = botao('←', () => deslocar(-1)), posterior = botao('→', () => deslocar(1));
            anterior.disabled = i === 0; posterior.disabled = i === this.ordem.length - 1;
            anterior.setAttribute('aria-label', 'Mover seção para a esquerda');
            posterior.setAttribute('aria-label', 'Mover seção para a direita');
            this.organizacao.replaceChildren(no('small', 'Ordenar seção selecionada'), anterior, posterior);
        }
        this.corpo.setAttribute('aria-label', rotulos[this.secao]);
        // Os painéis carregados sob demanda são os mesmos que já recebem avisos de Realtime.
        // Não consultar ao trocar pinos ou receber uma revisão sem mudança pertinente.
        if (this.ultimaSecao === this.secao && this.secao === 'missoes' && !mudouContexto
            && this.corpo.contains(mesa.diario.painel)) return;
        const assinatura = [e, mapa, this.secao, contexto];
        if (!forcar && this.assinatura?.every((a, i) => a === assinatura[i])) return;
        this.assinatura = assinatura;
        const scroll = this.corpo.scrollTop;
        const mapaMontado = this.corpo.contains(mesa.mapaMundi.painel) ? mesa.mapaMundi.painel : null;
        if (this.secao !== 'missoes') this.liberar();
        this.ultimaSecao = this.secao;
        if (this.secao === 'elenco') this.elenco(fichas, mapa);
        else if (this.secao === 'pendencias') this.testes();
        else if (this.secao === 'automacao') painelAutomacao(this);
        else if (this.secao === 'tempo') this.tempo(fichas);
        else if (this.secao === 'eventos') this.eventos();
        else if (this.secao === 'missoes') this.corpo.append(mesa.diario.abrir());
        else if (this.secao === 'segredos') this.segredos(mapa);
        else if (this.secao === 'navegacao') this.navegar(mapa, mapaMontado);
        this.corpo.scrollTop = scroll;
    }

    elenco(fichas, mapa) {
        const { mesa, cena } = this, e = mesa.estado;
        const lista = grupo('rpg9-direcao-elenco');
        const pinos = new Map((mapa?.pinos ?? []).map(p => [p.id, p]));
        for (const f of fichas) {
            const p = pinos.get(f.id);
            const invocacao = e.invocacoes?.ativas?.find(a => a.ficha_id === f.id);
            const chefe = e.chefes?.find(a => a.ficha_id === f.id);
            const tipo = invocacao ? (invocacao.especie ?? 'Invocação/companheiro') : chefe ? 'Chefe' : f.tipo === 'jogador' ? 'Jogador'
                : f.modelo_tipo === 'criatura' ? 'Criatura' : 'NPC';
            const carta = botao('', () => mesa.sistema.abrirFichaDeJogo(mesa, f.id), 'rpg9-direcao-personagem');
            const valores = reservas.map(([k]) => {
                const r = f.forcas?.[k];
                return r ? k + ' ' + (r.atual + (f.ajustes_ativos?.[k]?.delta ?? 0)) + '/' + r.maximo : '';
            }).filter(Boolean);
            if (e.turnos_ativos !== false) valores.unshift('PA ' + saldoPa(f) + '/' + paPorTurno(f));
            const efeitos = (e.efeitos ?? []).filter(x => x.ativo && x.alvos?.some(a => a.id === f.id && a.ativo));
            const estado = [...new Set([f.condicao?.fora && 'Fora de combate', p?.da_vez && 'Da vez',
                e.vez && f.dono_id === e.vez && 'Da vez', !p && 'Sem pino', ...(p?.condicoes ?? []),
                ...efeitos.map(nomeDoEfeito)].filter(Boolean))];
            const critico = f.condicao?.fora || reservas.some(([k]) => f.forcas?.[k] &&
                f.forcas[k].atual + (f.ajustes_ativos?.[k]?.delta ?? 0) <= 0);
            const info = grupo('rpg9-pilha', no('strong', f.nome), no('small', tipo + ' · ' + valores.join(' · ')),
                no('small', atributos.map(([k]) => {
                    const a = f.atuais?.[k] ?? f.atributos?.[k];
                    return k + ' ' + (a == null ? '—' : a + (f.ajustes_ativos?.[k]?.delta ?? 0));
                }).join(' · ')));
            if (estado.length) info.append(no('small', estado.join(' · '), critico ? 'rpg9-direcao-atencao' : ''));
            carta.append(mostrarAvatar(mesa.midias, f.nome, f.avatar_ficha ?? p?.avatar), info);
            carta.classList.toggle('rpg9-direcao-critico', Boolean(critico));
            carta.setAttribute('aria-label', 'Abrir ficha de ' + f.nome);
            lista.append(grupo('rpg9-pilha rpg9-direcao-ficha', carta,
                grupo('rpg9-acoes', ...(e.pode_agir_cena!==false?[botao('Intervenção rápida',()=>mesa.sistema.abrirFichaDeJogo(mesa,f.id,'intervencao'))]:[]), botao('Cartas e habilidades', () => mesa.sistema.abrirFichaDeJogo(mesa, f.id, 'acoes')),
                    botao('Inventário e equipamentos', () => mesa.sistema.abrirMao(mesa, f.id)))));
        }
        this.corpo.append(fichas.length ? lista : textoVazio('Nenhum integrante nesta cena.'));
        this.mover(cena.npcs?.elemento);
    }

    testes() {
        const { mesa, cena } = this, e = mesa.estado;
        if (e.pode_agir_cena === false) {
            this.corpo.append(textoVazio('Abra uma cena ativa para solicitar ou resolver testes.'));
            return;
        }
        const solicitar = botao('Solicitar teste individual ou coletivo', () => abrirTesteDirecionado(mesa), 'rpg9-primario');
        solicitar.disabled = Boolean(precisaAbrirCenaDoTeste(mesa));
        this.corpo.append(grupo('rpg9-acoes', solicitar, botao('Criar teste manual', () => criarTeste(mesa))));
        const destino = no('section');
        mesa.sistema.testesNoChat(mesa, destino, false);
        this.corpo.append(destino);
        for (const t of (e.testes ?? []).filter(t => t.situacao === 'aberto')) this.corpo.append(mostrarTeste(mesa, t));
        this.mover(cena.pendenciasTaticas);
        this.mover(cena.pendenciasDuplas);
        this.mover(cena.resultados);
        if (cena.resultados?.firstElementChild && (e.acoes_recentes ?? []).some(a => a.situacao === 'pendente'))
            cena.resultados.firstElementChild.open = true;
        const preparados = no('details');
        preparados.append(no('summary', 'Testes preparados'), catalogoTestesDirecionados(mesa));
        this.corpo.append(preparados);
    }

    tempo(fichas) {
        const { mesa } = this, e = mesa.estado;
        this.corpo.append(mesa.sistema.turnos(mesa));
        const atrasados = (e.efeitos ?? []).filter(x => x.pendente && x.carta_id);
        if (atrasados.length) this.corpo.append(no('h4', 'Cartas aguardando ativação'),
            ...atrasados.map(x => no('p', nomeDoEfeito(x) + ' · '
                + (x.ativar_em_turnos != null ? x.ativar_em_turnos + ' turno(s)' : x.ativar_em_minutos + ' min de jogo')
                + ' até ativação · consulte a condição na ficha')));
        const recargas = [];
        for (const f of fichas) for (const c of acervo(e, f)) {
            const tempo = c.recargas?.[f.id];
            if (tempo > 0) recargas.push(no('small', f.nome + ' · ' + c.nome + ' · ' + tempo + ' min de jogo'));
        }
        if (recargas.length) this.corpo.append(no('h4', 'Recargas por personagem'), ...recargas);
        this.corpo.append(botao('Encontros e acontecimentos programados', b => mesa.executar(b, () => mesa.encontros.abrir())));
    }

    eventos() {
        const { mesa, cena } = this;
        const fluxos = botao('Fluxogramas e execuções', b => mesa.executar(b, () => mesa.sistema.abrirFluxos(mesa)));
        fluxos.disabled = this.fluxos.disabled;
        this.corpo.append(grupo('rpg9-acoes', fluxos, mesa.encontros.atalho('Encontros e eventos preparados')));
        this.mover(cena.dialogos.painel);
    }

    segredos(mapa) {
        const { mesa, cena } = this;
        const configurar = botao('Segredos da cena', () => cena.segredos.configurar());
        configurar.disabled = !mapa?.segredos || cena.segredos.editar.hidden;
        const explorar = botao('Configurar exploração e passagens', () => cena.ambientacao.exploracao.configurar());
        explorar.disabled = !mapa?.exploracao || cena.ambientacao.exploracao.editar.hidden;
        this.corpo.append(grupo('rpg9-acoes', configurar, explorar));
        const ativa = mesa.estado.pode_agir_cena !== false && mesa.cenaId;
        const elementos = mapa?.segredos?.elementos ?? [];
        for (const s of elementos.filter(x => !x.grupo)) {
            const linha = grupo('rpg9-linha', no('strong', s.nome), no('small', s.fichas?.length ? 'Descoberta individual' : 'Oculto'));
            if (ativa) linha.append(botao('Revelar ao grupo', () => cena.segredos.revelar(s, true)),
                botao('Revelar a um personagem', () => cena.segredos.revelar(s, false)),
                botao('Solicitar teste', () => cena.segredos.dirigir([s])));
            this.corpo.append(grupo('rpg9-bloco', linha));
        }
        if (!elementos.some(x => !x.grupo)) this.corpo.append(textoVazio('Nenhum segredo por revelar nesta cena.'));
        this.mover(cena.objetos?.painel);
    }

    navegar(mapa, mapaMontado) {
        const { mesa, cena } = this, e = mesa.estado;
        this.corpo.append(mesa.sistema.menuCenas(mesa));
        const explorar = cena.ambientacao.exploracao;
        const ambientes = mapa?.exploracao?.ambientes ?? [];
        if (ambientes.length) {
            const a = seletor(ambientes.map(x => [x.id, x.nome]), mapa.exploracao.atual ?? mapa.exploracao.entrada);
            this.corpo.append(grupo('rpg9-acoes', campo('Ambiente', a), botao('Consultar / redirecionar', () => explorar.configurar(a.value))));
        }
        const abrirMapa = botao(this.mapaAberto ? 'Recolher localidades' : 'Localidades e viagens', () => {
            this.mapaAberto = !this.mapaAberto;
            abrirMapa.textContent = this.mapaAberto ? 'Recolher localidades' : 'Localidades e viagens';
            if (this.mapaAberto) this.corpo.append(mesa.mapaMundi.abrir());
            else mesa.mapaMundi.painel.remove();
        });
        this.corpo.append(grupo('rpg9-acoes', abrirMapa,
            botao('Aventuras e instâncias', b => mesa.executar(b, () => abrirBiblioteca(mesa)))));
        if (this.mapaAberto) this.corpo.append(mapaMontado ?? mesa.mapaMundi.abrir());
    }
}
