import { createClient } from 'npm:@supabase/supabase-js@2.100.1';

const url = Deno.env.get('SUPABASE_URL')!;
const opcoes = { auth: { persistSession: false, autoRefreshToken: false } };
const auth = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, opcoes);
const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, opcoes);
const cors = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-region',
    'Access-Control-Allow-Methods': 'POST, OPTIONS'
};

function resposta(dados: unknown, status = 200) {
    return Response.json(dados, { status, headers: { ...cors, 'Cache-Control': 'no-store' } });
}

Deno.serve(async (req: Request) => {
    if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
    if (req.method !== 'POST') return resposta({ erro: 'Método não permitido.' }, 405);
    const token = req.headers.get('Authorization')?.match(/^Bearer (\S+)$/i)?.[1];
    if (!token) return resposta({ erro: 'Reabra a página de salas e tente novamente.' }, 401);
    if (Number(req.headers.get('Content-Length')) > 2048) return resposta({ erro: 'Cadastro inválido.' }, 400);

    let dados: { usuario?: unknown; senha?: unknown };
    try {
        const leitor = req.body?.getReader();
        if (!leitor) return resposta({ erro: 'Cadastro inválido.' }, 400);
        let tamanho = 0;
        let texto = '';
        const decoder = new TextDecoder('utf-8', { fatal: true });
        for (;;) {
            const { value, done } = await leitor.read();
            if (done) break;
            tamanho += value.byteLength;
            if (tamanho > 2048) {
                await leitor.cancel();
                return resposta({ erro: 'Cadastro inválido.' }, 400);
            }
            texto += decoder.decode(value, { stream: true });
        }
        dados = JSON.parse(texto + decoder.decode()) ?? {};
    } catch {
        return resposta({ erro: 'Cadastro inválido.' }, 400);
    }

    const usuario = typeof dados.usuario === 'string' ? dados.usuario.toLowerCase().trim() : '';
    const senha = dados.senha;
    if (!/^[a-z0-9][a-z0-9_-]{2,31}$/.test(usuario) || typeof senha !== 'string' ||
        senha.length < 10 || new TextEncoder().encode(senha).length > 72 || !senha.trim()) {
        return resposta({ erro: 'Confira o nome de usuário e use uma senha de pelo menos 10 caracteres.' }, 400);
    }

    const { data: { user }, error } = await auth.auth.getUser(token);
    if (error || !user) return resposta({ erro: 'A sessão expirou. Reabra a página de salas.' }, 401);
    if (!user.is_anonymous) return resposta({ erro: 'Esta sessão já tem uma conta. Use seu nome de usuário para entrar.' }, 409);

    const reserva = crypto.randomUUID();
    const parametros = { p_usuario: user.id, p_reserva: reserva };
    const travar = await admin.rpc('mesa_reservar_cadastro', { ...parametros, p_liberar: false });
    if (travar.error) return resposta({ erro: 'O cadastro está indisponível. Tente novamente em instantes.' }, 503);
    if (!travar.data) return resposta({ erro: 'Já existe um cadastro em andamento. Tente entrar com seus dados ou aguarde dois minutos.' }, 409);

    const resultado = await admin.auth.admin.updateUserById(user.id, {
        email: usuario + '@conta.rpg-online.invalid',
        password: senha,
        email_confirm: true
    });
    if (!resultado.error || (resultado.error.status && resultado.error.status < 500)) {
        await admin.rpc('mesa_reservar_cadastro', { ...parametros, p_liberar: true });
    }
    if (resultado.error) {
        if (resultado.error.code === 'email_exists' || resultado.error.code === 'user_already_exists') {
            return resposta({ erro: 'Esse nome de usuário está em uso. Escolha outro ou entre com sua senha.' }, 409);
        }
        if (resultado.error.status && resultado.error.status < 500) {
            return resposta({ erro: 'Confira os dados e tente com outra senha.' }, 400);
        }
        return resposta({ erro: 'O servidor não confirmou o cadastro. Tente entrar com os dados informados.' }, 503);
    }
    return resposta({ ok: true });
});
