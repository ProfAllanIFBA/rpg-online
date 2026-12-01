import { createClient } from 'npm:@supabase/supabase-js@2.100.1';

const url = Deno.env.get('SUPABASE_URL')!;
const auth = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
    auth: { persistSession: false, autoRefreshToken: false }
});
const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false, autoRefreshToken: false }
});
const arquivos = admin.storage.from('rpg9-imagens');
const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const maximoFundo = 2 * 1024 * 1024;
const maximoAvatar = 64 * 1024;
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

Deno.serve(async (req: Request) => {
    if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
    if (req.method !== 'POST') return resposta({ erro: 'Método não permitido.' }, 405);
    const token = req.headers.get('Authorization')?.match(/^Bearer (\S+)$/i)?.[1];
    if (!token) return resposta({ erro: 'Entre na mesa para continuar.' }, 401);

    const { data: { user }, error } = await auth.auth.getUser(token);
    if (error || !user) return resposta({ erro: 'Entre novamente para continuar.' }, 401);
    if (Number(req.headers.get('Content-Length')) > maximoFundo + 8192) {
        return resposta({ erro: 'A imagem passou do limite de tamanho.' }, 413);
    }

    let campos: FormData;
    try {
        campos = await req.formData();
    } catch {
        return resposta({ erro: 'Envio de imagem inválido.' }, 400);
    }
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
        if (dados[0] !== 0xff || dados[1] !== 0xd8 || dados[2] !== 0xff ||
            dados.at(-2) !== 0xff || dados.at(-1) !== 0xd9) {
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
