import { no } from './rpg9-ui.js?v=2';

export const formatosImagem = 'image/jpeg,image/png,image/webp';
const mb = 1024 * 1024;
const kb = 1024;

export class MidiasRpg9 {
    constructor(banco) {
        this.banco = banco;
        this.cache = new Map();
    }

    carregar(caminho) {
        if (!this.cache.has(caminho)) {
            const busca = this.banco.storage.from('rpg9-imagens').download(caminho).then(({ data, error }) => {
                if (error) throw error;
                return URL.createObjectURL(data);
            }).catch(erro => {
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

    async salvar(sala, ficha, arquivo) {
        const corpo = new FormData();
        corpo.append('sala', sala);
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
