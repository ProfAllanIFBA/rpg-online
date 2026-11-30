import { botao, campo, entrada, grupo, no, seletor } from '../rpg9-ui.js?v=2';
import { calcular, fichaVazia } from './regras.js?v=1';
import { montarEditor, resumo } from './editor.js?v=2';
import { abrirExcel, baixarExcel, enderecoModelo } from './excel.js?v=4';

import { fotoDaFicha } from '../rpg9-midia.js?v=2';

export function mostrarFichas(mesa) { return new FichasGurps(mesa).renderizar(); }
export function editarFicha(mesa, ficha) { new FichasGurps(mesa).editar(ficha.dados, ficha, ficha.dono_id); }

class FichasGurps {
    constructor(mesa) { this.mesa = mesa; }

    novaFicha(dono) {
        const dados = fichaVazia();
        if (dono) dados.jogador = this.mesa.nomeJogador(dono);
        this.editar(dados,null,dono);
    }

    cartao(ficha) {
        const rotulo = ficha.dono_id ? this.mesa.nomeJogador(ficha.dono_id) : 'NPC';
        const titulo = grupo('rpg9-pilha', no('h4',ficha.dados.nome), no('small',rotulo));
        const botoes = grupo('rpg9-acoes',
            botao('Editar ficha', () => this.editar(ficha.dados,ficha,ficha.dono_id)),
            botao('Avatar', () => this.mesa.abrirDialogo(ficha.dados.nome, fotoDaFicha(this.mesa, { id:ficha.id, nome:ficha.dados.nome }, true))),
            botao('Exportar Excel', b => this.mesa.executar(b,() => baixarExcel(ficha.dados))),
            botao('Importar para esta ficha', () => this.importar(ficha))
        );
        const cartao = grupo('rpg9-bloco',titulo,resumo(calcular(ficha.dados),ficha.dados,true),botoes);
        cartao.addEventListener('dblclick', e => { if (!e.target.closest('button')) this.mesa.abrirFicha(ficha.id); });
        return cartao;
    }

    renderizar() {
        const {mestre, eu, fichas} = this.mesa.estado;
        const modelo = no('a','Baixar modelo Excel','rpg9-link');
        modelo.href = enderecoModelo;
        modelo.download = 'Modelo GURPS.xlsx';
        const atalhos = grupo('rpg9-acoes gurps-acoes',
            botao('Criar personagem', () => this.novaFicha(eu), 'rpg9-primario'),
            botao('Importar Excel', () => this.importar()),
            modelo,
            botao('Atualizar fichas', b => this.mesa.executar(b, async () => {
                await this.mesa.atualizar();
                if (this.mesa.aviso.dataset.erro !== 'sincronizacao') this.mesa.informar('Fichas atualizadas.');
            }))
        );
        const jogadores = fichas.filter(f => f.dono_id != null);
        const personagens = grupo('rpg9-pilha',no('h3',mestre ? 'Personagens dos jogadores' : 'Meus personagens'));
        if (!jogadores.length) personagens.append(no('p','Nenhum personagem cadastrado.', 'rpg9-suave'));
        personagens.append(...jogadores.map(f => this.cartao(f)));
        const conteudo = grupo('rpg9-pilha', atalhos, personagens);
        if (mestre) {
            const npcs = fichas.filter(f => f.dono_id == null);
            const painel = grupo('rpg9-pilha',
                grupo('rpg9-linha',no('h3','NPCs'),botao('Criar NPC', () => this.novaFicha(null)))
            );
            if (!npcs.length) painel.append(no('p','Nenhum NPC cadastrado.', 'rpg9-suave'));
            painel.append(...npcs.map(f => this.cartao(f)));
            conteudo.append(painel);
        }
        return conteudo;
    }

    editar(dados, ficha, dono, legada = false) {
        const id = ficha?.id ?? crypto.randomUUID();
        const {form, salvar, dadosAtuais, donoAtual} = montarEditor(dados,dono,this.mesa.estado,!ficha);
        if (legada) form.prepend(no('p','A unidade veio em libras para conservar a escala de carga da planilha original. Confira a unidade, as perícias e os ajustes antes de salvar.', 'rpg9-suave'));
        if (ficha && dados !== ficha.dados) {
            form.prepend(no('p','Ao salvar, os dados importados substituirão os campos desta ficha.', 'rpg9-suave'));
            salvar.textContent = 'Salvar na ficha';
        }
        form.addEventListener('submit', evento => {
            evento.preventDefault();
            this.mesa.executar(salvar, async () => {
                const atual = dadosAtuais();
                if (!atual.nome) throw new Error('Informe o nome do personagem.');
                form.inert = true;
                try {
                    await this.mesa.rpc('gurps_salvar_ficha',{
                        p_id:id, p_dono:donoAtual(), p_revisao:ficha?.revisao ?? null, p_dados:atual
                    });
                    this.mesa.dialogo.close();
                    this.mesa.informar('Ficha de ' + atual.nome + ' salva.');
                    await this.mesa.atualizar();
                } finally {
                    form.inert = false;
                }
            });
        });
        this.mesa.abrirDialogo(ficha ? 'Editar ' + ficha.dados.nome : dono == null ? 'Ficha de NPC' : 'Ficha de personagem', form);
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
            this.mesa.executar(ler, async () => {
                const fichas = await abrirExcel(arquivo.files[0]);
                if (fichas.length === 1) this.revisarImportacao(fichas[0],ficha);
                else this.selecionarAba(fichas,ficha);
            });
        });
        this.mesa.abrirDialogo(ficha ? 'Importar para ' + ficha.dados.nome : 'Importar ficha',form);
    }

    selecionarAba(fichas, ficha) {
        const seletorAba = seletor(fichas.map((f,i) => [String(i),f.nome]));
        const btn = botao('Revisar ficha', b => this.mesa.executar(b, () => this.revisarImportacao(fichas[Number(seletorAba.value)],ficha)), 'rpg9-primario');
        this.mesa.abrirDialogo('Escolher a ficha do Excel',
            grupo('rpg9-pilha',campo('Aba do personagem',seletorAba),grupo('rpg9-acoes',btn)));
    }

    revisarImportacao(origem, ficha) {
        this.editar(origem.ler(),ficha,ficha ? ficha.dono_id : this.mesa.estado.eu,origem.legada);
    }
}
