import { botao, grupo, no, seletor, formulaDeAcerto, formulaDeEfeito, rotuloDoEfeito } from './rpg9-ui.js?v=8';
import { acoesDaFicha, criarTeste, mostrarTeste } from './rpg9-jogadas.js?v=55';
import { acervo, habilidades, disponibilidade } from './rpg9-disponibilidade.js?v=18';
import { habilidade } from './rpg9-estruturas.js?v=29';
import { botaoReacao, resumoUso } from './rpg9-aventura.js?v=29';
import { ajudaNaCondicao, destinosAjuda, nomeDoEfeito, criarEfeito } from './rpg9-efeitos.js?v=15';
import { painelEscapes, resumoAjuda } from './rpg9-condicoes.js?v=7';
import { podeImprovisar, proporImproviso } from './rpg9-improvisacao.js?v=3';
import { abrirTesteDirecionado, precisaAbrirCenaDoTeste, testeDirecionadoPendente } from './rpg9-testes-direcionados.js?v=22';
import { regraTatica } from './rpg9-tatica.js?v=3';
import { seletorDePinos } from './rpg9-pinos.js?v=2';
import { FilaCena } from './rpg9-fila-cena.js?v=2';

function contexto(m) {
    const e = m.estado;
    return JSON.stringify([m.sala, m.cenaId, e.eu, e.mestre, e.sessao_ativa_id, e.cena_acoes, m.sessaoConsultada]);
}

function ajudas(m, id) {
    return (m.estado.efeitos ?? []).flatMap(efeito => destinosAjuda(m, efeito)
        .filter(a => a.id !== id && m.estado.alvos_ataque?.some(f => f.id === a.id))
        .map(alvo => ({ alvo, efeito })));
}

function valores(a) {
    return { id: a.carta.id, rolar: a.rolar?.checked, bonus: a.bonus?.value,
        alvo_id: a.alvo?.value, pessoa_recarga: a.pessoa?.value,
        ...(a.atributoDefesa && { atributo_defesa: a.atributoDefesa.value }) };
}

export class AcoesMapa {
    constructor(mesa, ui) {
        this.mesa = mesa;
        this.ui = ui;
        this.fila = new FilaCena(mesa, ui);
        this.passo = seletorDePinos('Escolha a carta para este alvo');
        mesa.cena.palco.append(this.passo.painel);
        this.elegiveis = new Set();
        this.controles = [];
        this.painel = no('section', null, 'cena-preparo');
        this.painel.setAttribute('aria-label', 'Preparar ação');
        this.painel.hidden = true;
        mesa.cena.ambientacao.painel.after(this.painel);
        this.livres = grupo('rpg9-acoes');
        ui.acoes.firstElementChild.after(this.livres);
    }

    get ativo() {
        return this.mesa.estado.fichas.find(f => f.id === this.mesa.barraCombate?.dataset.ficha);
    }

    get mirando() {
        return this.controles.some(c => !c.disabled && c.isConnected);
    }

    atalhos(f) {
        const a = grupo('rpg9-acoes acoes-recuperacao');
        if (f.escapes_ativos?.length) a.append(botao('Tentar escapar', () => this.escapar()));
        if (ajudas(this.mesa, f.id).length) a.append(botao('Ajudar', () => this.preparar(null)));
        a.hidden = !a.childElementCount;
        return a;
    }

    escapar() {
        const m = this.mesa, id = this.ativo.id, origem = contexto(m);
        const painel = grupo('rpg9-pilha');
        painel.dataset.rpg9Ficha = '';
        const atualizar = () => {
            if (painel.querySelector('[aria-busy]')) return;
            const ficha = this.ativo;
            if (origem !== contexto(m) || ficha?.id !== id || !ficha.escapes_ativos?.length) {
                painel.replaceChildren(no('p', 'A condição não está mais disponível.'));
            } else painel.replaceChildren(painelEscapes(m, ficha, () => m.dialogo.close()),
                no('small', 'Em caso de sucesso, encerra a condição indicada.'));
        };
        painel.addEventListener('mesa:estado', atualizar);
        atualizar();
        m.abrirDialogo('Tentar escapar · ' + this.ativo.nome, painel);
    }

    alternativas() {
        const m = this.mesa, e = m.estado, f = this.ativo;
        this.livres.replaceChildren();
        if (e.pode_agir_cena === false || m.sessaoConsultada !== undefined) return;
        if (podeImprovisar(m, f)) this.livres.append(botao('Improvisar ação', () => proporImproviso(m, f.id)));
        if (this.fila.itens.length) this.livres.append(botao('Respostas e resistência avulsa', () => this.ui.alternar('fila')));
        const reacao = !testeDirecionadoPendente(e) && botaoReacao(m);
        if (reacao) this.livres.append(reacao);
        if (e.mestre) {
            if (!precisaAbrirCenaDoTeste(m)) this.livres.append(botao('Enviar teste', () => abrirTesteDirecionado(m)));
            this.livres.append(botao('Teste manual', () => criarTeste(m)), botao('Anotar efeito', () => criarEfeito(m)));
        }
        for (const t of e.testes ?? []) if (t.situacao === 'aberto') {
            this.livres.append(botao('Teste · ' + t.titulo, () => m.abrirDialogo(t.titulo, mostrarTeste(m, t))));
        }
    }

    preparar(id) {
        const m = this.mesa, f = this.ativo;
        if (!f || m.trocaPendente || this.painel.querySelector('[aria-busy]')) return;
        if (this.ui.horizontal?.matches) this.ui.mostrarMao(false);
        if (this.preparo?.id === id) {
            this.ui.fechar();
            this.ui.minimizarFicha();
            return;
        }
        this.cancelar();
        this.ui.fechar();
        m.sistema.fecharFichaDeJogo(m);
        m.sistema.fecharCartaDeJogo(m);
        m.cena.soltarSemMover();
        this.preparo = { id, executor: f.id, contexto: contexto(m), turno: m.estado.turno,
            turnos: m.estado.turnos_ativos };
        m.mao.escolher.disabled = true;
        this.atualizar();
        this.painel.querySelector('select,button')?.focus({ preventScroll: true });
    }

    cancelar(foco = false, aviso) {
        this.passo.fechar();
        if (!this.preparo) return;
        const m = this.mesa;
        this.preparo = null;
        this.painel.hidden = true;
        this.painel.replaceChildren();
        this.erro = this.info = null;
        this.controles = [];
        this.elegiveis.clear();
        m.cena.seletorPinos.fechar();
        if (m.mao) m.mao.escolher.disabled = false;
        if (foco) this.origem?.preparar.focus({ preventScroll: true });
        this.origem?.elemento.classList.remove('mao-preparada');
        this.origem = null;
        m.cena.atualizarAlvosPreparados();
        if (aviso) m.informar(aviso, 'acao');
    }

    atualizar() {
        const m = this.mesa, e = m.estado, p = this.preparo, f = this.ativo;
        if (this.estado !== e || this.executor !== f?.id || this.trocando !== m.trocaPendente) {
            this.estado = e;
            this.executor = f?.id;
            this.trocando = m.trocaPendente;
            this.alternativas();
        }
        this.fila.destacar();
        if (!p) return;
        if (p.contexto !== contexto(m) || e.pode_agir_cena === false || f?.id !== p.executor) {
            return this.cancelar(false, 'Preparo encerrado. A cena ou o controle do personagem mudou.');
        }
        if (this.painel.querySelector('[aria-busy]')) return;
        if (p.turno !== e.turno || p.turnos !== e.turnos_ativos) {
            return this.cancelar(false, 'O turno mudou. Confira os custos e prepare novamente.');
        }
        if (!p.id) return this.montarAjuda(f);
        const c = acervo(e, f).find(c => c.id === p.id);
        if (!c || (p.config && p.revisao !== c.revisao)) {
            return this.cancelar(false, 'A carta mudou ou saiu da mão. Confira a disponibilidade antes de preparar novamente.');
        }
        const motivo = disponibilidade(e, f, c).motivo;
        if (motivo) return this.cancelar(false, c.nome + ' · ' + motivo);
        const assinatura = JSON.stringify([c, f, e.alvos_ataque, e.tatica, e.vez, e.dado_livre, e.faces_dado, testeDirecionadoPendente(e)]);
        if (p.assinatura === assinatura) return;
        p.assinatura = assinatura;
        p.revisao = c.revisao;
        p.config = p.escolha ? valores(p.escolha) : { id: c.id };
        const avancado = this.painel.querySelector('details')?.open;
        const h = habilidades(e, f).find(x => x.id === c.id);
        const compacto = {
            montar: (...args) => this.montar(...args),
            bloqueio: a => {
                if (this.preparo !== p || m.trocaPendente) return 'Preparo indisponível.';
                if (a?.alvo && !a.alvo.disabled && !a.alvo.value && !p.adiado && !(e.tatica && c.tatica)) {
                    return p.config.alvo_id ? 'Alvo indisponível. Escolha outro.' : 'Escolha no mapa ou na lista.';
                }
            },
            mostrar: erro => this.resumir(erro),
            concluir: () => { if (this.preparo === p) this.cancelar(); }
        };
        const formulario = h ? habilidade(m, f, h, null, true, p.config, compacto)
            : acoesDaFicha(m, f, compacto.concluir, [p.config], compacto);
        if (!p.escolha || !formulario.contains(p.enviar)) return this.cancelar(false, 'Esta carta não está pronta para uso.');
        const extra = formulario.querySelector('details');
        if (avancado && extra) extra.open = true;
        this.painel.replaceChildren(formulario);
        this.painel.hidden = false;
        this.mesa.cena.atualizarAlvosPreparados();
    }

    montar(formulario, escolha, enviar, validar) {
        const m = this.mesa, p = this.preparo;
        const { carta, alvo, pessoa, rolar, bonus, atributoDefesa } = escolha;
        p.escolha = escolha;
        p.enviar = enviar;
        formulario.className = 'preparo-linha';
        const origem = this.origem = [...m.mao.itens.values()].find(i => i.id === carta.id);
        origem?.elemento.classList.add('mao-preparada');
        const consultar = botao(carta.nome, () => origem?.carta.click(), 'preparo-consulta');
        consultar.title = 'Consultar carta · ' + carta.nome;
        consultar.setAttribute('aria-label', consultar.title);
        this.info = no('small');
        this.erro = no('small', null, 'preparo-erro');
        this.erro.setAttribute('role', 'status');
        const resumo = grupo('preparo-resumo', no('strong', this.ativo.nome + ' → '), consultar, this.info, this.erro);
        const opcoes = no('details');
        opcoes.append(no('summary', 'Opções'));
        const campos = grupo('rpg9-acoes');
        this.controles = [alvo ?? pessoa].filter(Boolean);
        const destino = this.controles[0];
        if (destino) {
            destino.options[0].text = 'Escolher alvo…';
            destino.setAttribute('aria-label', 'Escolher ou trocar alvo · ' + carta.nome);
            destino.addEventListener('change', () => {
                p.adiado = false;
                if (alvo && pessoa) pessoa.value = alvo.value;
            });
        }
        if (rolar) campos.append(rolar.closest('label'), bonus.closest('label'));
        if (atributoDefesa) campos.append(atributoDefesa.closest('label'));
        if (alvo && pessoa) campos.append(pessoa.closest('label'));
        if (alvo && !carta.defesa_estrutural && !(m.estado.tatica && carta.tatica)) {
            campos.append(botao('Definir alvo depois', () => {
                alvo.value = '';
                p.adiado = true;
                escolha.atualizarRolagem?.();
                opcoes.open = false;
                this.mesa.cena.atualizarAlvosPreparados();
                validar();
            }));
        }
        campos.append(botao('Preparo completo', () => {
            const config = valores(escolha);
            this.cancelar();
            m.sistema.abrirFichaDeJogo(m, p.executor, 'preparo', [config]);
        }));
        opcoes.append(campos);
        enviar.classList.add('rpg9-primario');
        formulario.append(resumo, ...(destino ? [destino] : []), enviar,
            botao('Cancelar', () => this.cancelar(true)), opcoes);
        formulario.addEventListener('change', () => {
            this.mesa.cena.atualizarAlvosPreparados();
            if (!escolha.atualizarRolagem) validar();
        });
        formulario.addEventListener('input', () => this.resumir(this.erro.textContent));
        formulario.addEventListener('keydown', ev => {
            if (ev.key === 'Enter' && ev.target.matches('input')) ev.preventDefault();
        });
    }

    resumir(erro) {
        const p = this.preparo;
        if (!p?.escolha) return;
        const { carta: c, rolar, bonus, pessoa, alvo, atributoDefesa } = p.escolha;
        const e = this.mesa.estado;
        const dado = rolar ? rolar.checked : Boolean(c.rolar_acerto || c.faixas);
        this.info.textContent = [disponibilidade(e, this.ativo, c, 'usar', pessoa?.value).texto,
            dado && c.rolar_acerto && formulaDeAcerto(c), dado && c.faixas && rotuloDoEfeito(c) + ' ' + formulaDeEfeito(c),
            dado && Number(bonus?.value) && 'Ajuste ' + bonus.value,
            dado && alvo?.value && ('Defesa ' + ((atributoDefesa?.value ?? c.defesa_estrutural ?? 'A') || 'sem atributo')),
            rolar && !dado && 'Sem rolagem', p.adiado && 'Alvo posterior',
            e.tatica && c.tatica && regraTatica(c.tatica),
            ...resumoUso(c, e)].filter(Boolean).join(' · ');
        this.erro.textContent = erro ?? '';
    }

    sincronizarMira(controles) {
        // Enviar a ficha completa ao fundo também permite apontar no tabuleiro.
        if (!this.preparo) {
            this.controles = this.ui.ficha.hidden ? [] : [...controles].filter(c =>
                this.mesa.fichaJogo.contains(c) && !c.disabled && !c.closest('[hidden]'));
            if (!this.controles.length) this.passo.fechar();
        }
        this.elegiveis.clear();
        for (const c of this.controles) if (!c.disabled) {
            for (const o of c.options) if (o.value && !o.disabled) this.elegiveis.add(o.value);
        }
    }

    apontar(id) {
        const m = this.mesa;
        const opcoes = this.controles.filter(c => !c.disabled && c.isConnected &&
            [...c.options].some(o => o.value === id && !o.disabled));
        if (!opcoes.length) {
            const aviso = 'Alvo indisponível para esta ação.';
            if (this.preparo) {
                const campo = this.controles[0];
                campo.value = '';
                campo.dispatchEvent(new Event('change', { bubbles: true }));
                this.erro.textContent = aviso;
            } else m.informar(aviso);
            return;
        }
        const escolher = indice => {
            const c = opcoes[indice];
            if (!this.controles.includes(c) || c.disabled || !c.isConnected) return;
            c.value = id;
            c.dispatchEvent(new Event('change', { bubbles: true }));
            m.cena.fecharOpcoesAvatar();
        };
        if (opcoes.length === 1) escolher(0);
        else this.passo.abrir(opcoes.map((c, i) => ({ id: i, nome: c.dataset.rpg9Alvo })),
            m.cena.botoes.get(id), escolher);
    }

    montarAjuda(f) {
        const m = this.mesa, p = this.preparo;
        const opcoes = ajudas(m, f.id);
        if (!opcoes.length) return this.cancelar(false, 'Não há mais condições disponíveis para ajuda.');
        if (p.estado === m.estado) return;
        p.estado = m.estado;
        const nomes = new Map(opcoes.map(({ alvo }) => [alvo.id, alvo.nome]));
        const destino = seletor([['', 'Escolher aliado…'], ...nomes], p.alvo ?? '');
        destino.setAttribute('aria-label', 'Escolher aliado para ajudar');
        this.controles = [destino];
        this.erro = no('small', 'Escolha um aliado no mapa ou na lista.');
        this.erro.setAttribute('role', 'status');
        const lista = grupo('ajudas-mapa');
        const montar = () => {
            p.alvo = destino.value;
            this.erro.textContent = p.alvo ? '' : 'Escolha um aliado no mapa ou na lista.';
            lista.replaceChildren();
            for (const { alvo, efeito } of opcoes.filter(o => o.alvo.id === p.alvo)) {
                const acao = ajudaNaCondicao(m, efeito, f, alvo.id);
                const regra = efeito.restricoes;
                if (acao) lista.append(grupo('rpg9-acoes', no('small', nomeDoEfeito(efeito) + ' · ' +
                    (m.estado.turnos_ativos === false ? 0 : regra.ajuda_pa) + ' PA · ' + resumoAjuda(regra)), acao));
            }
            this.mesa.cena.atualizarAlvosPreparados();
        };
        destino.onchange = montar;
        const painel = grupo('preparo-linha', grupo('preparo-resumo', no('strong', f.nome + ' · Ajudar'), this.erro),
            destino, botao('Cancelar', () => this.cancelar(true)), lista);
        this.painel.replaceChildren(painel);
        this.painel.hidden = false;
        montar();
    }
}
