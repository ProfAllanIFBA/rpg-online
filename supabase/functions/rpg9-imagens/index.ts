import { createClient } from 'npm:@supabase/supabase-js@2.100.1';

const url = Deno.env.get('SUPABASE_URL')!;
const auth = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
    auth: { persistSession: false, autoRefreshToken: false }
});
const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false, autoRefreshToken: false }
});
const arquivos = admin.storage.from('rpg9-imagens');
const ambientacao = admin.storage.from('rpg9-ambientacao');
const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const maximoFundo = 2 * 1024 * 1024;
const maximoAvatar = 64 * 1024;
const maximoAudio = 8 * 1024 * 1024;
const cors = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-region',
    'Access-Control-Allow-Methods': 'POST, OPTIONS'
};

function resposta(dados: unknown, status = 200) {
    return Response.json(dados, { status, headers: cors });
}

async function limparImagens() {
    try {
        const pendentes = await admin.rpc('rpg9_lixeira_midia', { p_confirmados: [] });
        if (pendentes.error) throw pendentes.error;
        const itens = pendentes.data as { id: string; caminho: string }[];
        if (!itens.length) return;
        const removidos = await arquivos.remove(itens.map(item => item.caminho));
        if (removidos.error) throw removidos.error;
        const resultado = await admin.rpc('rpg9_lixeira_midia', { p_confirmados: itens.map(item => item.id) });
        if (resultado.error) throw resultado.error;
    } catch (erro) {
        // Os registros permanecem na fila para a próxima operação de imagem.
        console.warn('Limpeza de imagens pendente.', erro instanceof Error ? erro.message : '');
    }
}

function jpeg(dados: Uint8Array) {
    return dados[0] === 0xff && dados[1] === 0xd8 && dados[2] === 0xff &&
        dados.at(-2) === 0xff && dados.at(-1) === 0xd9;
}

async function limparAmbientacao() {
    try {
        const pendentes = await admin.rpc('rpg9_lixeira_ambientacao', { p_confirmados: [] });
        if (pendentes.error) throw pendentes.error;
        const ids = pendentes.data as string[];
        if (!ids.length) return;
        const removidos = await ambientacao.remove(ids);
        if (removidos.error) throw removidos.error;
        const resultado = await admin.rpc('rpg9_lixeira_ambientacao', { p_confirmados: ids });
        if (resultado.error) throw resultado.error;
    } catch (erro) {
        console.warn('Limpeza de ambientação pendente.', erro instanceof Error ? erro.message : '');
    }
}

async function atenderAmbientacao(campos: FormData, usuario: string) {
    const acao = campos.get('acao');
    const sala = campos.get('sala'), cena = campos.get('cena'), id = campos.get('id');
    const slot = campos.get('slot'), titulo = campos.get('titulo');
    if (typeof sala !== 'string' || !uuid.test(sala) || typeof cena !== 'string' || !uuid.test(cena) ||
        (id !== null && (typeof id !== 'string' || !uuid.test(id))) ||
        (titulo !== null && (typeof titulo !== 'string' || titulo.length > 140))) {
        return resposta({ erro: 'Cena ou mídia inválida.' }, 400);
    }
    const editar = async (p_acao: string, p_id = id) => {
        const resultado = await admin.rpc('rpg9_arquivo_ambientacao', {
            p_usuario: usuario, p_sala: sala, p_cena: cena, p_slot: slot, p_acao, p_id, p_titulo: titulo
        });
        if (resultado.error) throw new Error(resultado.error.message);
        return resultado.data as string | null;
    };
    if (acao === 'ler') {
        if (!id || slot !== null) return resposta({ erro: 'Mídia inválida.' }, 400);
        const permitido = await editar('ler').catch(() => null);
        if (!permitido) return resposta({ erro: 'Mídia indisponível para esta cena.' }, 404);
        const { data, error } = await ambientacao.download(permitido);
        if (error) return resposta({ erro: 'Mídia indisponível para esta cena.' }, 404);
        return new Response(data, { headers: {
            ...cors, 'Content-Type': 'application/octet-stream', 'Cache-Control': 'private, no-store',
            'X-Content-Type-Options': 'nosniff'
        } });
    }
    if ((acao !== 'enviar' && acao !== 'remover') || typeof slot !== 'string' ||
        !/^(ilustracao|audio|retrato-[1-6]|vista-[0-9a-f-]{36})$/.test(slot)) {
        return resposta({ erro: 'Tipo de mídia inválido.' }, 400);
    }
    let reserva: string | null = null;
    try {
        if (acao === 'remover') {
            await editar('remover');
            await limparAmbientacao();
            return resposta({ id: null });
        }
        const arquivo = campos.get('arquivo');
        const audio = slot === 'audio';
        const tipo = audio ? 'audio/mpeg' : 'image/jpeg';
        if (!(arquivo instanceof File) || arquivo.type !== tipo ||
            arquivo.size < 4 || arquivo.size > (audio ? maximoAudio : maximoFundo)) {
            return resposta({ erro: 'Formato ou tamanho de arquivo inválido.' }, 400);
        }
        const dados = new Uint8Array(await arquivo.arrayBuffer());
        const mp3 = dados[0] === 0xff && (dados[1] & 0xe0) === 0xe0 ||
            dados[0] === 0x49 && dados[1] === 0x44 && dados[2] === 0x33;
        if (!(audio ? mp3 : jpeg(dados))) return resposta({ erro: 'O arquivo não está no formato esperado.' }, 400);
        reserva = await editar('reservar');
        if (!reserva) throw new Error('Não foi possível iniciar o envio.');
        const upload = await ambientacao.upload(reserva, dados, { contentType: tipo, cacheControl: '0' });
        if (upload.error) throw new Error('Não foi possível guardar o arquivo. Tente novamente.');
        const ativo = await editar('confirmar', reserva);
        await limparAmbientacao();
        return resposta({ id: ativo });
    } catch (erro) {
        if (reserva) await editar('cancelar', reserva).catch(() => {});
        return resposta({ erro: erro instanceof Error ? erro.message : 'O arquivo não foi salvo.' }, 400);
    }
}

Deno.serve(async (req: Request) => {
    if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
    if (req.method !== 'POST') return resposta({ erro: 'Método não permitido.' }, 405);
    const token = req.headers.get('Authorization')?.match(/^Bearer (\S+)$/i)?.[1];
    if (!token) return resposta({ erro: 'Entre na mesa para continuar.' }, 401);

    const { data: { user }, error } = await auth.auth.getUser(token);
    if (error || !user) return resposta({ erro: 'Entre novamente para continuar.' }, 401);
    if (Number(req.headers.get('Content-Length')) > maximoAudio + 8192) {
        return resposta({ erro: 'O arquivo passou do limite de tamanho.' }, 413);
    }

    let campos: FormData;
    try {
        campos = await req.formData();
    } catch {
        return resposta({ erro: 'Envio de imagem inválido.' }, 400);
    }
    if (campos.get('colecao') === 'ambientacao') return atenderAmbientacao(campos, user.id);
    const acao = campos.get('acao');
    if (acao === 'limpar') {
        await limparImagens();
        return resposta({ ok: true });
    }
    const sala = campos.get('sala');
    const ficha = campos.get('ficha');
    const cena = campos.get('cena');
    if ((acao !== 'enviar' && acao !== 'remover') || typeof sala !== 'string' || !uuid.test(sala) ||
        (cena !== null && (typeof cena !== 'string' || !uuid.test(cena) || ficha !== null)) ||
        (ficha !== null && (typeof ficha !== 'string' || !uuid.test(ficha)))) {
        return resposta({ erro: 'Sala ou personagem inválido.' }, 400);
    }

    async function editar(p_acao: string, p_id: string | null = null) {
        const resultado = await admin.rpc('rpg9_editar_midia_cena', {
            p_usuario: user!.id, p_sala: sala, p_ficha: ficha, p_cena: cena, p_acao, p_id
        });
        if (resultado.error) throw new Error(resultado.error.message);
        return resultado.data as { id?: string; caminho: string | null } | null;
    }

    let reserva: string | null = null;
    try {
        if (acao === 'remover') {
            await editar('remover');
            await limparImagens();
            return resposta({ caminho: null });
        }

        const foto = campos.get('imagem');
        if (!(foto instanceof File) || foto.type !== 'image/jpeg' ||
            foto.size > (ficha ? maximoAvatar : maximoFundo) || foto.size < 4) {
            return resposta({ erro: 'Formato ou tamanho da imagem inválido.' }, 400);
        }
        const dados = new Uint8Array(await foto.arrayBuffer());
        if (!jpeg(dados)) {
            return resposta({ erro: 'A imagem não está em formato JPEG válido.' }, 400);
        }

        const envio = await editar('reservar');
        if (!envio?.id || !envio.caminho) throw new Error('Não foi possível iniciar o envio.');
        reserva = envio.id;
        const upload = await arquivos.upload(envio.caminho, dados, { contentType: 'image/jpeg', cacheControl: '3600' });
        if (upload.error) throw new Error('Não foi possível guardar a imagem. Tente novamente.');
        const resultado = await editar('confirmar', reserva);
        await limparImagens();
        return resposta(resultado);
    } catch (erro) {
        if (reserva) await editar('cancelar', reserva).catch(() => {});
        return resposta({ erro: erro instanceof Error ? erro.message : 'A imagem não foi salva.' }, 400);
    }
});
