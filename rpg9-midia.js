import { botao, campo, entrada, grupo, marcar, no } from './rpg9-ui.js?v=2';

export const formatosImagem = 'image/jpeg,image/png,image/webp';
const mb = 1024 * 1024;
const kb = 1024;

export class MidiasRpg9 {
    constructor(banco) {
        this.banco = banco;
        this.cache = new Map();
    }

    async anexo(sala, id, tipo) {
        const { data, error } = await this.banco.rpc('rpg9_ler_anexo', { p_sala: sala, p_id: id });
        if (error || !data) throw error ?? new Error('Mídia indisponível.');
        const bytes = Uint8Array.from(atob(data), c => c.charCodeAt(0));
        return URL.createObjectURL(new Blob([bytes], { type: tipo }));
    }

    carregar(caminho) {
        if (!this.cache.has(caminho)) {
            const [sala, arquivo] = caminho.split('/');
            const busca = (arquivo?.[14] === '8'
                ? this.anexo(sala, arquivo.slice(0, 36), 'image/jpeg')
                : this.banco.storage.from('rpg9-imagens').download(caminho).then(({ data, error }) => {
                if (error) throw error;
                return URL.createObjectURL(data);
            })).catch(erro => {
                if (this.cache.get(caminho) === busca) this.cache.delete(caminho);
                throw erro;
            });
            this.cache.set(caminho, busca);
        }
        return this.cache.get(caminho);
    }

    liberar(caminho) {
        if (!this.cache.has(caminho)) return;
        this.cache.get(caminho).then(url => URL.revokeObjectURL(url), () => {});
        this.cache.delete(caminho);
    }

    async arquivoDaCena(sala, cena, id, slot) {
        if (id[14] === '8') return this.anexo(sala, id, slot === 'audio' ? 'audio/mpeg' : 'image/jpeg');
        const dados = await this.enviarAmbientacao({ sala, cena, id, acao: 'ler' });
        return URL.createObjectURL(dados.slice(0, dados.size, slot === 'audio' ? 'audio/mpeg' : 'image/jpeg'));
    }

    async salvarArquivoDaCena(sala, cena, slot, atual, arquivo, titulo) {
        const dados = { sala, cena, slot, id: atual?.id, titulo, acao: arquivo ? 'enviar' : 'remover' };
        if (slot === 'audio' && arquivo) {
            if (!arquivo.size || arquivo.size > 8 * mb || !/\.mp3$/i.test(arquivo.name)) {
                throw new Error('Escolha um arquivo MP3 de até 8 MB.');
            }
            dados.arquivo = arquivo.slice(0, arquivo.size, 'audio/mpeg');
        } else if (arquivo) {
            dados.arquivo = await compactarImagem(arquivo, false);
        }
        return this.enviarAmbientacao(dados);
    }

    async enviarAmbientacao(dados) {
        const corpo = new FormData();
        corpo.append('colecao', 'ambientacao');
        for (const [chave, valor] of Object.entries(dados)) {
            if (valor != null) corpo.append(chave, valor);
        }
        const { data, error } = await this.banco.functions.invoke('rpg9-imagens', { body: corpo });
        if (error) {
            const resposta = await error.context?.json?.().catch(() => null);
            throw new Error(resposta?.erro ?? 'Não foi possível acessar a mídia da cena.');
        }
        return data;
    }

    async salvar(sala, ficha, arquivo, cena = null) {
        const corpo = new FormData();
        corpo.append('sala', sala);
        if (cena) corpo.append('cena', cena);
        if (ficha) corpo.append('ficha', ficha);
        corpo.append('acao', arquivo ? 'enviar' : 'remover');
        if (arquivo) corpo.append('imagem', await compactarImagem(arquivo, Boolean(ficha)), 'imagem.jpg');
        const { data, error } = await this.banco.functions.invoke('rpg9-imagens', { body: corpo });
        if (error) {
            const resposta = await error.context?.json?.().catch(() => null);
            throw new Error(resposta?.erro ?? 'Não foi possível atualizar a imagem. Tente novamente.');
        }
        return data.caminho;
    }
}

export function mostrarAvatar(midias, nome, caminho) {
    const elemento = no('span', null, 'rpg9-avatar');
    elemento.setAttribute('aria-hidden', 'true');
    const iniciais = nome.trim().split(/\s+/).slice(0, 2).map(parte => Array.from(parte)[0]).join('').toUpperCase();
    elemento.append(no('span', iniciais));
    if (caminho) {
        const imagem = no('img');
        imagem.alt = '';
        imagem.draggable = false;
        imagem.hidden = true;
        imagem.addEventListener('load', () => { imagem.hidden = false; }, { once: true });
        elemento.append(imagem);
        midias.carregar(caminho).then(url => { imagem.src = url; }, () => {});
    }
    return elemento;
}

async function compactarImagem(arquivo, avatar) {
    if (!formatosImagem.split(',').includes(arquivo.type) || !arquivo.size || arquivo.size > 20 * mb) {
        throw new Error('Escolha uma imagem JPG, PNG ou WebP de até 20 MB.');
    }
    const url = URL.createObjectURL(arquivo);
    try {
        const imagem = new Image();
        imagem.src = url;
        try {
            await imagem.decode();
        } catch {
            throw new Error('Não foi possível abrir a imagem escolhida.');
        }
        const { naturalWidth: largura, naturalHeight: altura } = imagem;
        if (largura * altura > 50000000) throw new Error('A imagem tem dimensões muito grandes.');
        const canvas = document.createElement('canvas');
        const escala = Math.min(1, 1920 / Math.max(largura, altura));
        canvas.width = avatar ? 192 : Math.max(1, Math.round(largura * escala));
        canvas.height = avatar ? 192 : Math.max(1, Math.round(altura * escala));
        const contexto = canvas.getContext('2d', { alpha: false });
        contexto.fillStyle = '#22201e';
        contexto.fillRect(0, 0, canvas.width, canvas.height);
        if (avatar) {
            const lado = Math.min(largura, altura);
            contexto.drawImage(imagem, (largura - lado) / 2, (altura - lado) / 2, lado, lado, 0, 0, 192, 192);
        } else {
            contexto.drawImage(imagem, 0, 0, canvas.width, canvas.height);
        }
        const maximo = avatar ? 64 * kb : 2 * mb;
        for (const qualidade of [0.84, 0.7, 0.54, 0.42]) {
            const dados = await new Promise(resolve => canvas.toBlob(resolve, 'image/jpeg', qualidade));
            if (dados?.size && dados.size <= maximo) return dados;
        }
        throw new Error('A imagem continua muito grande. Escolha uma imagem menor.');
    } finally {
        URL.revokeObjectURL(url);
    }
}

export function fotoDaFicha(mesa, ficha, podeEditar) {
    const foto = grupo('rpg9-ficha-avatar', mostrarAvatar(mesa.midias, ficha.nome));
    let caminho = null;
    if (podeEditar) {
        foto.append(botao('Foto do avatar', () => {
            const arquivo = entrada('file', '', { accept: formatosImagem, required: !caminho });
            const remover = marcar('Remover foto atual', 'sim', false);
            mesa.abrirFormulario('Foto do avatar · ' + ficha.nome, [
                campo('Imagem do avatar', arquivo, 'JPG, PNG ou WebP. A imagem será recortada ao centro.'),
                ...(caminho ? [remover] : [])
            ], 'Salvar foto', async () => {
                const imagem = arquivo.files[0];
                if (!imagem && !remover.querySelector('input').checked) {
                    throw new Error('Escolha uma imagem ou marque a remoção da foto atual.');
                }
                await mesa.midias.salvar(mesa.sala, ficha.id, imagem);
                if (caminho) mesa.midias.liberar(caminho);
                mesa.informar(imagem ? 'Foto do avatar salva.' : 'Foto do avatar removida.');
            });
        }));
    }
    mesa.rpc('rpg9_avatar', { p_ficha: ficha.id }).then(atual => {
        caminho = atual;
        if (caminho && foto.isConnected) foto.firstElementChild.replaceWith(mostrarAvatar(mesa.midias, ficha.nome, caminho));
    }, erro => {
        if (foto.isConnected) foto.append(no('small', 'Não foi possível carregar a foto. ' + erro.message));
    });
    return foto;
}
