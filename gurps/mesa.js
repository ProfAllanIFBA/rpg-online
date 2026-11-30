import { botao, campo, entrada, grupo, no, seletor } from '../rpg9-ui.js?v=2';
import { calcular, fichaVazia } from './regras.js?v=1';
import { montarEditor, resumo } from './editor.js?v=1';
import { abrirExcel, baixarExcel, enderecoModelo } from './excel.js?v=3';

export class MesaGurps {
    constructor({banco,sala,elemento,estado}) {
        this.banco = banco;
        this.sala = sala;
        this.estado = estado;
        this.pendente = false;
        this.atualizacao = null;
        this.aviso = no('p', null, 'rpg9-aviso');
        this.aviso.setAttribute('role','status');
        this.conteudo = no('div', null, 'rpg9-pilha');
        this.dialogo = no('dialog', null, 'rpg9-dialogo gurps-dialogo');
        this.dialogo.setAttribute('aria-labelledby','gurps-dialogo-titulo');
        this.dialogo.addEventListener('cancel', evento => {
            if (this.dialogo.querySelector('[aria-busy="true"]')) evento.preventDefault();
        });
        const linkChat = no('a','Ir ao chat','rpg9-ir-chat');
        linkChat.href = '#tituloChat';
        const titulo = grupo('rpg9-linha rpg9-cabecalho',no('h2','Fichas de GURPS'),linkChat);
        elemento.replaceChildren(titulo,this.aviso,this.conteudo,this.dialogo);
        elemento.hidden = false;
        this.renderizar();
    }

    async rpc(nome, dados = {}) {
        const {data,error} = await this.banco.rpc(nome,{ p_sala:this.sala, ...dados });
        if (error) throw error;
        return data;
    }

    atualizar() {
        this.pendente = true;
        if (!this.atualizacao) {
            this.atualizacao = this.carregar().finally(() => { this.atualizacao = null; });
        }
        return this.atualizacao;
    }

    async carregar() {
        while (this.pendente) {
            this.pendente = false;
            try {
                const estado = await this.rpc('estado_da_mesa');
                if (JSON.stringify(estado) !== JSON.stringify(this.estado)) {
                    this.estado = estado;
                    this.renderizar();
                }
                if (this.aviso.dataset.erro === 'sincronizacao') this.mensagem(this.aviso,'');
            } catch (erro) {
                this.mensagem(this.aviso,'Não foi possível atualizar as fichas. ' + erro.message,'sincronizacao');
            }
        }
    }

    mensagem(area, texto, erro = '') {
        area.textContent = texto;
        area.dataset.erro = erro;
    }

    async executar(controle, agir) {
        if (controle.disabled) return;
        const mensagem = this.dialogo.contains(controle) ? this.dialogo.querySelector('.rpg9-aviso') : this.aviso;
        this.mensagem(mensagem,'');
        controle.disabled = true;
        controle.setAttribute('aria-busy','true');
        try {
            await agir();
        } catch (erro) {
            this.mensagem(mensagem,erro.message || 'A operação falhou.','acao');
        } finally {
            controle.disabled = false;
            controle.removeAttribute('aria-busy');
        }
    }

    abrirDialogo(titulo, conteudo) {
        const texto = no('h2',titulo);
        texto.id = 'gurps-dialogo-titulo';
        const fechar = botao('Fechar', () => {
            if (!this.dialogo.querySelector('[aria-busy="true"]')) this.dialogo.close();
        });
        const aviso = no('p',null,'rpg9-aviso');
        aviso.setAttribute('role','status');
        this.dialogo.replaceChildren(grupo('rpg9-linha rpg9-dialogo-cabecalho',texto,fechar),aviso,conteudo);
        this.dialogo.scrollTop = 0;
        if (!this.dialogo.open) this.dialogo.showModal();
    }

    nomeJogador(id) {
        return this.estado.jogadores.find(p => p.id === id)?.nome ?? 'Jogador fora da sala';
    }

    novaFicha(dono) {
        const dados = fichaVazia();
        if (dono) dados.jogador = this.nomeJogador(dono);
        this.editar(dados,null,dono);
    }

    cartao(ficha) {
        const rotulo = ficha.dono_id ? this.nomeJogador(ficha.dono_id) : 'NPC';
        const titulo = grupo('rpg9-pilha', no('h4',ficha.dados.nome), no('small',rotulo));
        const botoes = grupo('rpg9-acoes',
            botao('Editar ficha', () => this.editar(ficha.dados,ficha,ficha.dono_id)),
            botao('Exportar Excel', b => this.executar(b,() => baixarExcel(ficha.dados))),
            botao('Importar para esta ficha', () => this.importar(ficha))
        );
        return grupo('rpg9-bloco',titulo,resumo(calcular(ficha.dados),ficha.dados,true),botoes);
    }

    renderizar() {
        const {mestre, eu, fichas} = this.estado;
        const modelo = no('a','Baixar modelo Excel','rpg9-link');
        modelo.href = enderecoModelo;
        modelo.download = 'Modelo GURPS.xlsx';
        const atalhos = grupo('rpg9-acoes gurps-acoes',
            botao('Criar personagem', () => this.novaFicha(eu), 'rpg9-primario'),
            botao('Importar Excel', () => this.importar()),
            modelo,
            botao('Atualizar fichas', b => this.executar(b, async () => {
                await this.atualizar();
                if (this.aviso.dataset.erro !== 'sincronizacao') this.mensagem(this.aviso,'Fichas atualizadas.');
            }))
        );
        const jogadores = fichas.filter(f => f.dono_id != null);
        const personagens = grupo('rpg9-pilha',no('h3',mestre ? 'Personagens dos jogadores' : 'Meus personagens'));
        if (!jogadores.length) personagens.append(no('p','Nenhum personagem cadastrado.', 'rpg9-suave'));
        personagens.append(...jogadores.map(f => this.cartao(f)));
        this.conteudo.replaceChildren(atalhos,personagens);
        if (mestre) {
            const npcs = fichas.filter(f => f.dono_id == null);
            const painel = grupo('rpg9-pilha',
                grupo('rpg9-linha',no('h3','NPCs'),botao('Criar NPC', () => this.novaFicha(null)))
            );
            if (!npcs.length) painel.append(no('p','Nenhum NPC cadastrado.', 'rpg9-suave'));
            painel.append(...npcs.map(f => this.cartao(f)));
            this.conteudo.append(painel);
        }
    }

    editar(dados, ficha, dono, legada = false) {
        const id = ficha?.id ?? crypto.randomUUID();
        const {form, salvar, dadosAtuais, donoAtual} = montarEditor(dados,dono,this.estado,!ficha);
        if (legada) form.prepend(no('p','A unidade veio em libras para conservar a escala de carga da planilha original. Confira a unidade, as perícias e os ajustes antes de salvar.', 'rpg9-suave'));
        if (ficha && dados !== ficha.dados) {
            form.prepend(no('p','Ao salvar, os dados importados substituirão os campos desta ficha.', 'rpg9-suave'));
            salvar.textContent = 'Salvar na ficha';
        }
        form.addEventListener('submit', evento => {
            evento.preventDefault();
            this.executar(salvar, async () => {
                const atual = dadosAtuais();
                if (!atual.nome) throw new Error('Informe o nome do personagem.');
                form.inert = true;
                try {
                    await this.rpc('gurps_salvar_ficha',{
                        p_id:id, p_dono:donoAtual(), p_revisao:ficha?.revisao ?? null, p_dados:atual
                    });
                    this.dialogo.close();
                    this.mensagem(this.aviso,'Ficha de ' + atual.nome + ' salva.');
                    await this.atualizar();
                } finally {
                    form.inert = false;
                }
            });
        });
        this.abrirDialogo(ficha ? 'Editar ' + ficha.dados.nome : dono == null ? 'Ficha de NPC' : 'Ficha de personagem', form);
    }

    importar(ficha) {
        const form = no('form', null, 'rpg9-pilha');
        const arquivo = entrada('file','',{ accept:'.xlsx', required:true });
        const ler = no('button','Ler arquivo');
        ler.type = 'submit';
        form.append(
            campo('Arquivo Excel',arquivo),
            no('small','Use o modelo da mesa ou baixe a planilha GURPS 4ed - Fantasia como .xlsx.'),
            grupo('rpg9-acoes',ler)
        );
        form.addEventListener('submit', evento => {
            evento.preventDefault();
            this.executar(ler, async () => {
                const fichas = await abrirExcel(arquivo.files[0]);
                if (fichas.length === 1) this.revisarImportacao(fichas[0],ficha);
                else this.selecionarAba(fichas,ficha);
            });
        });
        this.abrirDialogo(ficha ? 'Importar para ' + ficha.dados.nome : 'Importar ficha',form);
    }

    selecionarAba(fichas, ficha) {
        const seletorAba = seletor(fichas.map((f,i) => [String(i),f.nome]));
        const btn = botao('Revisar ficha', b => this.executar(b, () => this.revisarImportacao(fichas[Number(seletorAba.value)],ficha)), 'rpg9-primario');
        this.abrirDialogo('Escolher a ficha do Excel',
            grupo('rpg9-pilha',campo('Aba do personagem',seletorAba),grupo('rpg9-acoes',btn)));
    }

    revisarImportacao(origem, ficha) {
        this.editar(origem.ler(),ficha,ficha ? ficha.dono_id : this.estado.eu,origem.legada);
    }
}
