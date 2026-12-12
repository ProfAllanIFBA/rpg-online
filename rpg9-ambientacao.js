import { ExploracaoRpg9 } from './rpg9-exploracao.js?v=1';
import { botao, campo, entrada, grupo, marcar, no, textoVazio } from './rpg9-ui.js?v=8';
import { formatosImagem } from './rpg9-midia.js?v=4';

const retratos = Array.from({ length: 6 }, (_, i) => 'retrato-' + (i + 1));
const rotulos = { ilustracao: 'Ilustração', audio: 'Áudio ambiente' };

export class AmbientacaoRpg9 {
    constructor(cena) {
        this.cena = cena;
        this.mesa = cena.mesa;
        this.elementos = new Map();
        this.preferencias = this.mesa.preferencias;
        this.preferencias.addEventListener('change', () => this.aplicarSom(this.elementos.get('audio')));
        this.modo = botao('Ilustração da cena', b => this.mesa.executar(b, () =>
            this.alterar(this.mesa.cenaId, { acao: 'modo', modo: this.ativa ? 'mapa' : 'ilustracao' })));
        this.editar = botao('Configurar ambientação', () => this.configurar());
        this.descricao = no('p', null, 'rpg9-ambiente-descricao');
        this.ilustracao = grupo('rpg9-ambiente-ilustracao');
        this.galeria = grupo('rpg9-ambiente-retratos');
        this.audio = grupo('rpg9-ambiente-audio');
        this.vazio = textoVazio('Aguardando a ambientação da cena.');
        this.fichas = botao('Fichas da cena', () => this.mesa.sistema.personagensDaCena(this.mesa));
        this.painel = no('section', null, 'rpg9-ambiente rpg9-pilha');
        this.painel.setAttribute('aria-label', 'Ilustração da cena');
        this.exploracao = new ExploracaoRpg9(this);
        this.painel.append(this.exploracao.painel, this.ilustracao, this.descricao, this.galeria, this.audio, this.vazio,
            grupo('rpg9-acoes', this.fichas));
        this.painel.hidden = true;
    }

    async alterar(id, dados) {
        if (this.mesa.cenaId !== id || this.mesa.trocaPendente) throw new Error('A cena mudou.');
        const estado = await this.mesa.rpc('rpg9_ambientar', dados);
        await this.cena.carregar(true);
        return estado;
    }

    mostrar(estado) {
        const explorando = estado?.modo === 'exploracao';
        const ativa = explorando || estado?.modo === 'ilustracao';
        this.exploracao.painel.hidden = !explorando;
        this.painel.setAttribute('aria-label', explorando ? 'Exploração em primeira pessoa' : 'Ilustração da cena');
        if (!explorando) this.exploracao.limpar();
        if (ativa && !this.ativa) {
            this.cena.seletorPinos?.fechar();
            this.cena.fecharOpcoesAvatar();
            this.cena.soltarSemMover();
            if (document.fullscreenElement === this.cena.palco) document.exitFullscreen().catch(() => {});
            this.cena.atualizarTelaCheia(false);
        }
        this.ativa = ativa;
        this.painel.hidden = !ativa;
        this.cena.palco.hidden = ativa;
        if (!ativa) return this.limparMidias();
        this.descricao.hidden = explorando || !estado.descricao;
        this.descricao.textContent = estado.descricao ?? '';
        const midias = { ...estado.midias };
        if (explorando) delete midias.ilustracao;
        for (const [slot, item] of this.elementos) {
            if (item.id !== midias[slot]?.id) this.liberar(slot, item);
        }
        for (const [slot, item] of Object.entries(midias)) {
            if (this.elementos.has(slot)) continue;
            this.elementos.set(slot, slot === 'audio' ? this.prepararAudio(item) : this.prepararImagem(slot, item));
        }
        const ordenar = (grupo, itens) => {
            if (itens.length !== grupo.childElementCount || itens.some((item, i) => grupo.children[i] !== item)) {
                grupo.replaceChildren(...itens);
            }
            grupo.hidden = !itens.length;
        };
        ordenar(this.ilustracao, [this.elementos.get('ilustracao')?.elemento].filter(Boolean));
        ordenar(this.galeria, retratos.map(slot => this.elementos.get(slot)?.elemento).filter(Boolean));
        ordenar(this.audio, [this.elementos.get('audio')?.elemento].filter(Boolean));
        if (explorando) this.exploracao.mostrar();
        this.vazio.hidden = explorando || Boolean(estado.descricao || this.elementos.size);
    }

    controles() {
        const editavel = Boolean(this.cena.estado?.ambientacao && this.mesa.estado.mestre);
        this.exploracao.controles(editavel);
        this.modo.hidden = this.editar.hidden = !editavel;
        this.modo.textContent = this.ativa ? 'Mapa tático' : 'Ilustração da cena';
        this.cena.enviarImagem.hidden = this.ativa;
        this.cena.apagarImagem.hidden ||= this.ativa;
        if (this.cena.objetos) this.cena.objetos.novo.hidden = this.ativa && this.exploracao.painel.hidden;
    }

    limparMidias() {
        for (const [slot, item] of this.elementos) this.liberar(slot, item);
        this.descricao.textContent = '';
    }

    liberar(slot, item) {
        if (item.audio) {
            item.audio.pause();
            item.audio.removeAttribute('src');
            item.audio.load();
        }
        if (item.url) URL.revokeObjectURL(item.url);
        item.elemento.remove();
        this.elementos.delete(slot);
    }

    async carregar(slot, item, cena) {
        const url = await this.mesa.midias.arquivoDaCena(this.mesa.sala, cena, item.id, slot);
        if (this.elementos.get(slot) !== item) {
            URL.revokeObjectURL(url);
            return null;
        }
        item.url = url;
        return url;
    }

    prepararImagem(slot, { id, titulo }) {
        const imagem = no('img');
        imagem.alt = slot.startsWith('vista-') ? 'Vista em primeira pessoa' : titulo ? 'Retrato de ' + titulo : 'Ilustração da cena';
        imagem.draggable = false;
        imagem.hidden = true;
        const legenda = titulo ? no('figcaption', titulo) : null;
        const estado = no('small', 'Carregando imagem…');
        const elemento = no('figure');
        elemento.append(imagem, estado, ...(legenda ? [legenda] : []));
        const item = { id, elemento };
        const falhou = () => { estado.textContent = 'Imagem indisponível.'; };
        imagem.addEventListener('load', () => { imagem.hidden = false; estado.hidden = true; });
        imagem.addEventListener('error', falhou);
        this.carregar(slot, item, this.mesa.cenaId).then(url => {
            if (url) imagem.src = url;
        }, falhou);
        return item;
    }

    aplicarSom(item) {
        if (!item) return;
        const { som, volume } = this.preferencias.valores;
        item.audio.muted = !som;
        item.audio.volume = volume / 100;
        item.volume.value = String(volume);
        item.volume.setAttribute('aria-valuetext', volume + '%');
        item.volume.disabled = !som;
        item.tocar.setAttribute('aria-disabled', String(!som));
        if (!som) item.audio.pause();
        item.silenciado.hidden = som;
    }

    prepararAudio({ id }) {
        const cena = this.mesa.cenaId;
        const audio = no('audio');
        audio.loop = true;
        audio.preload = 'none';
        const aviso = no('small');
        aviso.setAttribute('role', 'status');
        const silenciado = no('small', 'Sons do ambiente desligados nas Preferências.');
        const tocar = botao('Reproduzir áudio ambiente', b => {
            if (!this.preferencias.valores.som) return;
            return this.mesa.executar(b, async () => {
                if (!audio.paused) { audio.pause(); return; }
                aviso.textContent = '';
                try {
                    if (!item.url) {
                        const url = await this.carregar('audio', item, cena);
                        if (!url) return;
                        audio.src = url;
                    }
                    if (this.preferencias.valores.som) await audio.play();
                } catch {
                    if (this.preferencias.valores.som && this.elementos.get('audio') === item) {
                        aviso.textContent = 'Não foi possível reproduzir o áudio.';
                    }
                }
            });
        });
        audio.addEventListener('play', () => { tocar.textContent = 'Pausar áudio ambiente'; });
        audio.addEventListener('pause', () => { tocar.textContent = 'Reproduzir áudio ambiente'; });
        const volume = entrada('range', '', { min: '0', max: '100', step: '5' });
        volume.addEventListener('input', () => this.preferencias.definir('volume', volume.valueAsNumber));
        const elemento = grupo('rpg9-acoes', tocar, campo('Volume do ambiente', volume), silenciado, aviso, audio);
        const item = { id, elemento, audio, tocar, volume, silenciado };
        this.aplicarSom(item);
        return item;
    }

    configurar() {
        const id = this.mesa.cenaId;
        const inicial = this.cena.estado.ambientacao;
        const descricao = entrada('textarea', inicial.descricao, { rows: 4, maxLength: 3000 });
        const revelar = marcar('Revelar descrição', 'sim', inicial.descricao_visivel);
        const marca = revelar.querySelector('input');
        let revisao = inicial.revisao;
        const salvar = botao('Salvar descrição', b => this.mesa.executar(b, async () => {
            const estado = await this.alterar(id, { acao: 'descricao', descricao: descricao.value,
                mostrar: marca.checked, revisao });
            revisao = estado.revisao;
            this.mesa.informar('Descrição da cena salva.');
        }));
        const lista = grupo('rpg9-pilha');
        const preencher = () => {
            if (this.mesa.cenaId !== id || !this.cena.estado?.ambientacao) return;
            const { midias } = this.cena.estado.ambientacao;
            const adicionar = retratos.find(slot => !midias[slot]);
            lista.replaceChildren(
                this.linhaMidia(id, 'ilustracao', midias.ilustracao, preencher),
                this.linhaMidia(id, 'audio', midias.audio, preencher),
                ...retratos.filter(slot => midias[slot]).map(slot => this.linhaMidia(id, slot, midias[slot], preencher)),
                ...(adicionar ? [botao('Adicionar retrato', () => this.editarArquivo(id, adicionar))] : []));
        };
        preencher();
        this.mesa.abrirDialogo('Configurar ambientação', grupo('rpg9-pilha',
            campo('Descrição da cena', descricao), revelar, grupo('rpg9-acoes', salvar), lista));
    }

    linhaMidia(cena, slot, atual, preencher) {
        const vista = slot.startsWith('vista-');
        const rotulo = vista ? 'Imagem em perspectiva' : rotulos[slot] ?? atual.titulo;
        const enviar = botao((atual ? 'Trocar ' : 'Enviar ') + (vista ? 'imagem em perspectiva' : rotulos[slot]?.toLowerCase() ?? 'retrato'),
            () => this.editarArquivo(cena, slot, atual));
        const linha = grupo('rpg9-acoes', enviar);
        if (atual) {
            const visibilidade = atual.visivel ? 'Ocultar' : 'Revelar';
            linha.append(
                botao(visibilidade, b => this.mesa.executar(b, async () => {
                    await this.alterar(cena, { acao: 'midia', id: atual.id, mostrar: !atual.visivel });
                    preencher();
                })),
                botao('Remover', b => {
                    if (confirm('Remover ' + rotulo + ' da ambientação?')) this.mesa.executar(b, async () => {
                        await this.mesa.midias.salvarArquivoDaCena(this.mesa.sala, cena, slot, atual);
                        await this.cena.carregar(true);
                        preencher();
                    });
                }));
        }
        const titulo = no('legend', rotulo);
        const bloco = no('fieldset', null, 'rpg9-pilha');
        bloco.append(titulo, ...(atual ? [no('small', atual.visivel ? 'Revelado' : 'Oculto')] : []), linha);
        return bloco;
    }

    editarArquivo(cena, slot, atual) {
        const audio = slot === 'audio';
        const vista = slot.startsWith('vista-');
        const retrato = !vista && !rotulos[slot];
        const nome = entrada('text', atual?.titulo, { required: retrato, maxLength: 70 });
        const arquivo = entrada('file', '', { accept: audio ? '.mp3,audio/mpeg' : formatosImagem, required: true });
        this.mesa.abrirFormulario(vista ? 'Imagem em perspectiva' : rotulos[slot] ?? 'Retrato da cena', [
            ...(retrato ? [campo('Nome do retrato', nome)] : []),
            campo('Arquivo', arquivo, audio ? 'Escolha um MP3 de até 8 MB.' : 'Escolha uma imagem JPG, PNG ou WebP.')
        ], 'Salvar arquivo oculto', async () => {
            if (this.mesa.cenaId !== cena || this.mesa.trocaPendente) throw new Error('A cena mudou.');
            await this.mesa.midias.salvarArquivoDaCena(this.mesa.sala, cena, slot, atual, arquivo.files[0], nome.value);
            await this.cena.carregar(true);
            this.mesa.informar(vista ? 'Imagem salva. Use Configurar exploração para revelá-la.' : 'Arquivo salvo. Use Configurar ambientação para revelá-lo.');
        });
    }
}
