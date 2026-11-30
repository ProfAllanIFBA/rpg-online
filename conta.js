const dominio = '@conta.rpg-online.invalid';
const regraUsuario = /^[a-z0-9][a-z0-9_-]{2,31}$/;
const usuarioValido = valor => valor.trim().toLowerCase();

export const mensagemEspera = segundos => 'Limite de tentativas atingido. Tente de novo em ' +
    Math.max(1, Math.ceil(segundos / 60)) + ' min.';

export class ContaRpg {
    constructor({ banco, temporario, el, informar, mostrarSalas }) {
        this.banco = banco;
        this.temporario = temporario;
        this.el = el;
        this.informar = informar;
        this.mostrarSalas = mostrarSalas;
        this.perfil = {};
        this.sessao = null;

        el('formConta').addEventListener('submit', e => {
            e.preventDefault();
            const acao = e.submitter?.value || 'entrar';
            this.executar(el('formConta'), () => this.autenticar(acao));
        });
        el('sairConta').addEventListener('click', () => this.executar(el('contaAtiva'), () => this.sair()));
        el('formTrocarSenha').addEventListener('submit', e => {
            e.preventDefault();
            this.executar(el('formTrocarSenha'), () => this.trocarSenha());
        });
        el('consolidarContas').addEventListener('click', () => this.executar(el('consolidarContas'), () => this.gerarTransferencia()));
        el('formTransferencia').addEventListener('submit', e => {
            e.preventDefault();
            this.executar(el('formTransferencia'), () => this.receberTransferencia());
        });
        el('ativarAdmin').addEventListener('submit', e => {
            e.preventDefault();
            this.executar(el('ativarAdmin'), () => this.ativarAdministracao());
        });
        el('abaSalas').addEventListener('click', () => this.abrirAba(false));
        el('abaAdmin').addEventListener('click', () => this.executar(el('adminSalas'), () => this.abrirAba(true), 'adminStatus'));
        el('formCodigo').addEventListener('submit', e => {
            e.preventDefault();
            this.executar(el('formCodigo'), () => this.cadastrarCodigo(), 'adminStatus');
        });
        el('sugerirCodigo').addEventListener('click', () => {
            const bytes = crypto.getRandomValues(new Uint8Array(12));
            el('novoCodigo').value = Array.from(bytes, b => b.toString(16).padStart(2,'0')).join('');
            el('novoCodigo').focus();
        });
        el('backupBanco').addEventListener('click', () => this.executar(el('backupBanco'), async () => {
            const { baixarBanco } = await import('./backup.js?v=1');
            const quantidade = await baixarBanco(banco);
            this.informar('contaStatus', quantidade + ' carta(s) salvas no backup.');
        }));
    }

    async iniciar() {
        const { data, error } = await this.banco.auth.getSession();
        if (error) throw error;
        await this.atualizar(data.session);
        this.informar('contaStatus','');
        this.banco.auth.onAuthStateChange((evento, sessao) => {
            if (this.ocupada || evento === 'INITIAL_SESSION' || evento === 'TOKEN_REFRESHED') return;
            if (sessao?.user.id !== this.sessao?.user.id) {
                setTimeout(() => this.atualizar(sessao).catch(e => this.informar('contaStatus',e.message,false)), 0);
            }
        });
    }

    async rpc(nome, params = {}, banco = this.banco) {
        const { data, error } = await banco.rpc(nome, params);
        if (error) throw error;
        return data;
    }

    async executar(elemento, agir, area = 'contaStatus') {
        if (this.ocupada) return;
        this.ocupada = true;
        elemento.inert = true;
        this.el('menuAdmin').inert = true;
        this.informar(area,'');
        try { await agir(); }
        catch (erro) { this.informar(area,erro.message || 'Não foi possível concluir.',false); }
        finally {
            elemento.inert = false;
            this.el('menuAdmin').inert = false;
            this.ocupada = false;
        }
    }

    async atualizar(sessao) {
        const mudou = this.sessao?.user.id !== sessao?.user.id;
        const perfil = sessao ? await this.rpc('mesa_perfil') : {};
        this.sessao = sessao;
        this.perfil = perfil;
        const { el } = this;
        if (mudou) {
            sessionStorage.removeItem('rpg-sala-atual');
            el('resultado').hidden = true;
            for (const id of ['codigoGerado','novoCodigo','rotuloCodigo','chaveAdmin','codigoCriacao','receberCodigo','codigoTransferencia']) {
                el(id).value = '';
            }
            el('codigoTransferencia').hidden = true;
            el('listaCodigos').replaceChildren();
        }
        el('contaAtiva').hidden = !perfil.conta;
        el('identificacaoConta').textContent = sessao?.user.email?.replace(dominio,'') ?? '';
        el('formConta').hidden = Boolean(perfil.conta);
        el('acessoSalas').hidden = false;
        el('trocarSenha').hidden = !perfil.administrador;
        el('ajudaCriacao').hidden = Boolean(perfil.administrador);
        if (el('trocarSenha').hidden) el('formTrocarSenha').reset();
        el('listaMinhasSalas').hidden = !sessao;
        el('notaLegado').hidden = !(perfil.legado && perfil.tem_dados);
        el('acoesLegado').hidden = !(perfil.legado && perfil.tem_dados);
        if (el('acoesLegado').hidden) el('codigoTransferencia').value = '';
        el('secaoTransferencia').hidden = !perfil.conta;
        el('ativarAdmin').hidden = !perfil.ativacao_pendente;
        el('backupBanco').hidden = !sessao;
        el('menuAdmin').hidden = !perfil.administrador;
        el('campoCodigoCriacao').hidden = Boolean(perfil.administrador);
        el('codigoCriacao').required = Boolean(perfil.conta && !perfil.administrador);
        if (!perfil.administrador) await this.abrirAba(false);
        await this.mostrarSalas();
    }

    async autenticar(acao) {
        const { el } = this;
        const usuario = usuarioValido(el('usuarioConta').value);
        const senha = el('senhaConta').value;
        if (!regraUsuario.test(usuario)) throw new Error('Use 3 a 32 letras sem acentos, números, hífen ou sublinhado no usuário.');
        if (!senha) throw new Error('Preencha a senha.');
        if (acao === 'criar') {
            if (senha.length < 10 || new TextEncoder().encode(senha).length > 72) {
                throw new Error('Use uma senha de pelo menos 10 caracteres e até 72 bytes.');
            }
            await this.cadastrar(usuario, senha);
        }
        const migrar = acao === 'entrar' && this.perfil.legado && this.perfil.tem_dados;
        const cliente = migrar ? this.temporario() : this.banco;
        const login = await cliente.auth.signInWithPassword({ email: usuario + dominio, password: senha });
        if (login.error) {
            if (login.error.status === 429) throw new Error('Muitas tentativas de acesso. Aguarde antes de tentar novamente.');
            throw new Error('Usuário ou senha inválidos.');
        }
        const sessao = login.data.session;
        if (migrar) {
            const { codigo } = await this.rpc('mesa_preparar_transferencia');
            const dados = await this.rpc('mesa_receber_transferencia',{ p_codigo: codigo },cliente);
            if (!this.resultadoTransferencia(dados)) return;
            if (dados.pendentes.length) {
                await this.mostrarSalas();
                return;
            }
            const r = await this.banco.auth.setSession({ access_token:sessao.access_token, refresh_token:sessao.refresh_token });
            if (r.error) throw r.error;
        } else this.informar('contaStatus',acao === 'criar' ? 'Conta criada. Use este usuário e senha nos outros navegadores.' : 'Acesso realizado.');
        el('senhaConta').value = '';
        await this.atualizar(sessao);
    }

    async cadastrar(usuario, senha) {
        const { data, error } = await this.banco.auth.getSession();
        if (error) throw error;
        if (!data.session) {
            const visitante = await this.banco.auth.signInAnonymously();
            if (visitante.error) throw new Error('Não foi possível iniciar o cadastro. Aguarde um instante e tente novamente.');
        }
        const r = await this.banco.functions.invoke('rpg-contas', { body:{ usuario, senha } });
        if (r.error) {
            const corpo = await r.error.context?.json?.().catch(() => null);
            throw new Error(corpo?.erro || 'O cadastro não foi confirmado. Se já concluiu esta etapa, tente entrar.');
        }
    }

    async sair() {
        const { error } = await this.banco.auth.signOut({ scope:'local' });
        if (error) throw error;
        this.el('senhaConta').value = '';
        await this.atualizar(null);
    }

    async iniciarVisitante() {
        if (this.sessao) return;
        this.ocupada = true;
        try {
            const { data, error } = await this.banco.auth.signInAnonymously();
            if (error) throw error;
            await this.atualizar(data.session);
        } finally {
            this.ocupada = false;
        }
    }

    async trocarSenha() {
        const form = this.el('formTrocarSenha');
        const password = this.el('novaSenha').value;
        const atual = this.el('senhaAtual').value;
        if (!this.perfil.administrador) throw new Error('Entre com a conta mestre.');
        if (password.length < 10 || new TextEncoder().encode(password).length > 72) {
            throw new Error('Use uma senha de pelo menos 10 caracteres e até 72 bytes.');
        }
        const verificado = await this.banco.auth.signInWithPassword({
            email: this.sessao.user.email, password: atual
        });
        if (verificado.error) throw new Error('Não foi possível confirmar a senha atual. ' + verificado.error.message);
        const { error } = await this.banco.auth.updateUser({ password });
        if (error) throw error;
        form.reset();
        this.el('trocarSenha').open = false;
        this.informar('contaStatus','Senha mestre atualizada.');
    }

    async gerarTransferencia() {
        const { codigo } = await this.rpc('mesa_preparar_transferencia');
        this.el('codigoTransferencia').value = codigo;
        this.el('codigoTransferencia').hidden = false;
        this.el('codigoTransferencia').select();
        this.informar('contaStatus','Copie o código e use “Trazer salas antigas” na conta de destino. O código vale por 30 minutos.');
    }

    resultadoTransferencia(dados) {
        if (dados.erro) {
            this.informar('contaStatus',dados.erro === 'limite' ? mensagemEspera(dados.espera) : 'O código de transferência é inválido, expirou ou já foi usado.',false);
            return false;
        }
        const pendencias = dados.pendentes.length
            ? ' Ficaram no navegador antigo por conflito de fichas ou jogadas: ' + dados.pendentes.join(', ') + '.'
            : '';
        this.informar('contaStatus',dados.salas + ' sala(s) transferida(s).' + pendencias,!pendencias);
        return true;
    }

    async receberTransferencia() {
        const campo = this.el('receberCodigo');
        const dados = await this.rpc('mesa_receber_transferencia',{ p_codigo:campo.value.trim() });
        if (this.resultadoTransferencia(dados)) {
            campo.value = '';
            await this.atualizar(this.sessao);
        }
    }

    async ativarAdministracao() {
        const chave = this.el('chaveAdmin');
        await this.rpc('rpg9_ativar_administracao',{ p_codigo:chave.value.trim() });
        chave.value = '';
        await this.atualizar(this.sessao);
        await this.abrirAba(true);
        this.informar('contaStatus','Administração ativada para sua conta.');
    }

    async abrirAba(admin) {
        const { el } = this;
        el('painelSalas').hidden = admin;
        el('adminSalas').hidden = !admin;
        el('abaSalas').setAttribute('aria-pressed',String(!admin));
        el('abaAdmin').setAttribute('aria-pressed',String(admin));
        if (admin) this.listarCodigos(await this.rpc('mesa_codigos',{ p_acao:'listar' }));
    }

    async cadastrarCodigo() {
        const { el } = this;
        const codigo = el('novoCodigo').value.trim();
        const rotulo = el('rotuloCodigo').value.trim();
        const lista = await this.rpc('mesa_codigos',{ p_acao:'cadastrar', p_codigo:codigo, p_rotulo:rotulo });
        this.listarCodigos(lista);
        this.informar('adminStatus','Código cadastrado. Copie o valor do campo para enviar ao mestre.');
        el('novoCodigo').select();
    }

    listarCodigos(codigos) {
        const lista = this.el('listaCodigos');
        const itens = codigos.map(codigo => {
            const item = document.createElement('li');
            const rotulo = document.createElement('span');
            rotulo.textContent = codigo.rotulo + ' · ' + (codigo.usado_em ? 'Usado' : codigo.revogado_em ? 'Revogado' : 'Disponível');
            item.append(rotulo);
            if (!codigo.usado_em && !codigo.revogado_em) {
                const revogar = document.createElement('button');
                revogar.type = 'button';
                revogar.className = 'botao-secundario';
                revogar.textContent = 'Revogar';
                revogar.addEventListener('click', () => this.executar(revogar, async () => {
                    this.listarCodigos(await this.rpc('mesa_codigos',{ p_acao:'revogar', p_id:codigo.id }));
                    this.informar('adminStatus','Código revogado.');
                },'adminStatus'));
                item.append(revogar);
            }
            return item;
        });
        lista.replaceChildren(...itens);
        if (!itens.length) lista.textContent = 'Nenhum código cadastrado.';
    }
}
