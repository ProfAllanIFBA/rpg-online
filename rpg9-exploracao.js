import { editorVisual, posicionarZona } from './rpg9-visuais.js?v=1';
import { botao, campo, entrada, grupo, marcar, no, numero, seletor, textoVazio } from './rpg9-ui.js?v=8';
import { mostrarAvatar } from './rpg9-midia.js?v=4';
import { perspectiva } from './rpg9-perspectiva.js?v=1';
import { editorSegredo } from './rpg9-segredos.js?v=1';

const acoes = (...itens) => grupo('rpg9-acoes', ...itens);
const opcoes = lista => lista.map(a => [a.id, a.nome]);
const nomeDe = item => entrada('text', item.nome, { required: true, maxLength: 90 });
const posicao = valor => entrada('number', valor ?? 50, { required: true, min: 5, max: 95 });
const fundos = [['nenhum', 'Sem fundo'], ['arco', 'Arco de pedra'], ['galeria', 'Galeria com baú'], ['cripta', 'Cripta']];

export class ExploracaoRpg9 {
    constructor(ambientacao) {
        this.ambientacao = ambientacao;
        this.cena = ambientacao.cena;
        this.mesa = ambientacao.mesa;
        this.painel = grupo('rpg9-pilha rpg9-exploracao');
        this.painel.hidden = true;
        this.modo = botao('Primeira pessoa', b => this.mesa.executar(b, () => {
            if (!this.painel.hidden) return ambientacao.alterar(this.mesa.cenaId, { acao: 'modo', modo: 'ilustracao' });
            return this.enviar(this.contexto(), { acao: 'ativar' });
        }));
        this.editar = botao('Configurar exploração', () => this.configurar());
    }

    controles(editavel) {
        const e = this.cena.estado?.exploracao;
        this.editar.hidden = !editavel || !e;
        this.modo.hidden = this.editar.hidden || !e?.entrada;
        this.modo.textContent = this.painel.hidden ? 'Primeira pessoa' : 'Ilustração da cena';
    }

    contexto() {
        return { ...this.cena.estado.exploracao, cena: this.mesa.cenaId };
    }

    async enviar(e, dados) {
        if (this.mesa.trocaPendente || !e.cena || e.cena !== this.mesa.cenaId) throw new Error('A cena mudou.');
        if (this.pendente) throw new Error('Aguarde a atualização do grupo.');
        this.pendente = true;
        try {
            await this.mesa.rpc('rpg9_explorar', { ...dados, origem: e.atual, revisao: e.revisao });
        } finally {
            await this.cena.carregar(true);
            this.pendente = false;
        }
    }

    limpar() {
        this.painel.replaceChildren();
        this.assinatura = null;
    }

    mostrar() {
        const e = this.contexto();
        const { pinos, objetos } = this.cena.estado;
        const imagem = this.ambientacao.elementos.get('vista-' + e.atual);
        const atual = e.ambientes.find(a => a.id === e.atual);
        const assinatura = JSON.stringify([e.cena, e.revisao, imagem?.id, atual?.imagem?.visivel,
            pinos.map(p => [p.id,p.avatar,p.nome]), objetos?.map(o => [o.id,o.revisao,o.somente_consulta]), e.saidas, e.pontos]);
        if (assinatura === this.assinatura) return;
        this.assinatura = assinatura;
        const mover = (texto, acao, id) => botao(texto, b => this.mesa.executar(b, () =>
            this.enviar(e, { acao, id })), 'rpg9-caminho');
        const titulo = no('h2', atual?.nome ?? 'Exploração em primeira pessoa');
        titulo.setAttribute('aria-live', 'polite');
        this.painel.replaceChildren(titulo);
        if (!atual) {
            this.painel.append(textoVazio('O grupo está na entrada.'), acoes(mover('Entrar com o grupo', 'entrar')));
            return;
        }
        const vista = grupo('rpg9-perspectiva');
        if (imagem) vista.append(imagem.elemento);
        else if (atual.fundo !== 'nenhum') vista.append(perspectiva(atual.fundo));
        const pontos = e.pontos.filter(p => p.ambiente === atual.id);
        const inspecao = grupo('rpg9-bloco rpg9-pilha');
        inspecao.hidden = true;
        inspecao.setAttribute('aria-live', 'polite');
        const listar = acoes(), convencionais = acoes();
        const alternativas = no('details');
        alternativas.append(no('summary','Explorar por lista'),listar);
        const comVista = vista.childElementCount > 0;
        const zona = (item,abrir) => {
            const b = botao('',abrir,'u05-zona');
            b.setAttribute('aria-label',item.nome);
            posicionarZona(b,item.zona);
            if (this.mesa.estado.mestre) b.append(no('span',item.nome,'u05-etiqueta'));
            vista.append(b);
            listar.append(botao(item.nome,abrir));
        };
        vista.addEventListener('click', ev=>{
            if (!ev.detail || !ev.target.closest('button')) return;
            const opcoes = [...new Set(document.elementsFromPoint(ev.clientX,ev.clientY)
                .map(el=>el.closest('button')).filter(b=>b && vista.contains(b)))];
            if (opcoes.length<2) return;
            ev.stopImmediatePropagation();
            this.mesa.abrirDialogo('Escolher neste ponto',grupo('rpg9-pilha u05-consulta',...opcoes.map(b=>
                botao(b.getAttribute('aria-label'),()=>{this.mesa.dialogo.close(); if (b.isConnected) b.click();}))));
        },true);
        let numeroPonto=0;
        pontos.forEach(p => {
            const abrir = () => {
                const objeto = objetos?.find(o => o.id === p.objeto_id);
                inspecao.replaceChildren(no('strong', p.nome), no('p', p.descricao, 'rpg9-texto'));
                if (objeto) inspecao.append(acoes(botao((objeto.resolvido || objeto.somente_consulta ? 'Consultar' : 'Interagir') + ' · ' + objeto.nome,
                    () => this.cena.objetos.abrir(objeto))));
                inspecao.hidden = false;
            };
            if (p.zona && comVista) {
                const objeto = objetos?.find(o=>o.id===p.objeto_id);
                zona(p,()=>objeto ? this.cena.objetos.abrir(objeto,p.descricao) : this.mesa.abrirDialogo(p.nome,no('p',p.descricao,'rpg9-texto u05-consulta')));
                return;
            }
            const i=numeroPonto++;
            if (comVista) {
                const marca = botao('', abrir, 'rpg9-marca-inspecao');
                marca.append(no('span', String(i + 1)));
                marca.setAttribute('aria-label', 'Ponto ' + (i + 1) + ' · ' + p.nome);
                marca.style.left = 'clamp(22px, ' + p.x + '%, 100% - 22px)';
                marca.style.top = 'clamp(22px, ' + p.y + '% - 27px, 100% - 22px)';
                vista.append(marca);
            }
            convencionais.append(botao('Inspecionar ' + (i + 1) + ' · ' + p.nome, abrir));
        });
        if (vista.childElementCount) this.painel.append(vista);
        if (atual.imagem && !atual.imagem.visivel) this.painel.append(no('small', 'Imagem visível só para o mestre.'));
        if (atual.descricao) this.painel.append(no('p', atual.descricao, 'rpg9-ambiente-descricao'));
        const saidas = e.saidas.filter(s => {
            if (!this.mesa.estado.mestre) return true;
            const regra = this.cena.segredos.regra(s.id);
            return s.origem === e.atual && (regra ? regra.grupo : s.visivel);
        });
        const caminhos = acoes();
        for (const s of saidas) {
            const acao = s.particular
                ? botao(s.nome + ' · Descoberta individual', () => this.mesa.abrirDialogo(s.nome,
                    no('p', 'O grupo poderá seguir por aqui depois que o mestre compartilhar esta saída.')))
                : mover(s.nome, 'seguir', s.id);
            if (!s.zona || !comVista) caminhos.append(acao);
            else zona(s,()=>this.mesa.abrirDialogo(s.nome,s.particular
                ? no('p','Aguarde o compartilhamento com o grupo.','u05-consulta')
                : botao('Seguir com o grupo', b=>this.mesa.executar(b,async()=>{
                    await this.enviar(e,{acao:'seguir',id:s.id});
                    this.mesa.dialogo.close();
                }),'rpg9-primario u05-consulta')));
        }
        if (caminhos.childElementCount) this.painel.append(caminhos);
        if (listar.childElementCount) {
            if (this.mesa.estado.mestre) {
                const destacar=botao('Regiões',b=>{
                    const ativa=vista.classList.toggle('u05-mostrar');
                    b.setAttribute('aria-pressed',String(ativa));
                    for (const z of vista.querySelectorAll('.u05-zona')) z.classList.toggle('u05-admin',ativa);
                });
                this.painel.append(acoes(destacar));
            }
            this.painel.append(alternativas);
        }
        if (convencionais.childElementCount) this.painel.append(convencionais,inspecao);
        if (pinos.length) {
            const grupoVisivel = acoes(...pinos.map(p => {
                const retrato = botao('', () => this.mesa.sistema.abrirFichaDeJogo(this.mesa, p.id), 'rpg9-secundario rpg9-retrato-grupo');
                retrato.append(mostrarAvatar(this.mesa.midias, p.nome, p.avatar), no('span', p.nome));
                return retrato;
            }));
            grupoVisivel.setAttribute('role', 'group');
            grupoVisivel.setAttribute('aria-label', 'Personagens visíveis');
            this.painel.append(grupoVisivel);
        }
    }

    configurar(selecionado) {
        const e = this.contexto();
        const atual = e.ambientes.find(a => a.id === (selecionado ?? e.atual ?? e.entrada));
        const atualizar = () => this.configurar(atual?.id);
        const comando = (texto, dados, fechar = false) => botao(texto, b => this.mesa.executar(b, async () => {
            if (dados.acao.startsWith('remover_') && !confirm(texto + '?')) return;
            await this.enviar(e, dados);
            if (fechar) this.mesa.dialogo.close();
            else atualizar();
        }));
        const painel = grupo('rpg9-pilha', acoes(botao('Novo ambiente', () => this.ambiente(e))));
        this.mesa.abrirDialogo('Configurar exploração', painel);
        if (!atual) {
            painel.append(textoVazio('O primeiro ambiente será a entrada. Depois, crie as saídas e ative Primeira pessoa.'));
            return;
        }
        const porId = id => e.ambientes.find(a => a.id === id)?.nome;
        const escolha = seletor(opcoes(e.ambientes), atual.id);
        escolha.onchange = () => this.configurar(escolha.value);
        const editar = acoes(botao('Editar ambiente', () => this.ambiente(e, atual)));
        if (e.entrada !== atual.id) editar.append(comando('Definir entrada', { acao: 'entrada', id: atual.id }));
        if (this.painel.hidden) editar.append(comando('Ativar primeira pessoa', { acao: 'ativar' }, true));
        else if (e.atual !== atual.id) editar.append(comando('Redirecionar grupo', { acao: 'redirecionar', id: atual.id }, true));
        painel.append(no('p', 'Entrada · ' + porId(e.entrada) + '   |   Grupo · ' + (porId(e.atual) ?? 'Antes da entrada')),
            campo('Ambiente em edição', escolha), editar,
            this.ambientacao.linhaMidia(e.cena, 'vista-' + atual.id, atual.imagem, atualizar), no('h3', 'Saídas'));
        for (const s of e.saidas.filter(s => s.origem === atual.id)) {
            const regra = this.cena.segredos.regra(s.id);
            const visibilidade = regra ? (regra.grupo ? 'Descoberta pelo grupo' : 'Sigilo configurado') : (s.visivel ? 'Revelada' : 'Oculta');
            const editar = acoes(botao('Editar saída', () => this.saida(e, atual, s)),
                comando('Remover saída', { acao: 'remover_saida', id: s.id }));
            if (!regra) editar.prepend(comando(s.visivel ? 'Ocultar saída' : 'Revelar saída', { acao: 'revelar', id: s.id, visivel: !s.visivel }));
            painel.append(grupo('rpg9-bloco rpg9-pilha', no('strong', s.nome + ' → ' + porId(s.destino)),
                no('small', visibilidade), editar));
        }
        painel.append(e.ambientes.length > 1 ? acoes(botao('Nova saída', () => this.saida(e, atual)))
            : textoVazio('Crie outro ambiente para ligar os dois.'), no('h3', 'Pontos de inspeção'));
        for (const p of e.pontos.filter(p => p.ambiente === atual.id)) {
            painel.append(acoes(botao('Editar · ' + p.nome, () => this.ponto(e, atual, p)),
                comando('Remover ponto', { acao: 'remover_ponto', id: p.id })));
        }
        painel.append(acoes(botao('Novo ponto', () => this.ponto(e, atual))));
    }

    ambiente(e, a = {}) {
        const nome = nomeDe(a);
        const descricao = entrada('textarea', a.descricao, { rows: 4, maxLength: 3000 });
        const fundo = seletor(fundos, a.fundo);
        const id = a.id ?? crypto.randomUUID();
        this.mesa.abrirFormulario('Ambiente', [campo('Nome do ambiente', nome), campo('Descrição', descricao),
            campo('Vista padrão', fundo, 'Exibida quando não há imagem personalizada liberada.')], 'Salvar ambiente',
        () => this.enviar(e, { acao: 'ambiente', id, nome: nome.value, descricao: descricao.value, fundo: fundo.value }));
    }

    saida(e, a, s = {}) {
        const nome = nomeDe(s);
        const destino = seletor(opcoes(e.ambientes.filter(i => i.id !== a.id)), s.destino);
        const revelar = marcar('Revelar saída', 'sim', Boolean(s.visivel));
        const segredo = editorSegredo(this.mesa, this.cena.segredos.regra(s.id));
        const metodo = segredo.painel.querySelector('select');
        const atualizar = () => { revelar.hidden = Boolean(metodo.value); };
        metodo.addEventListener('change', atualizar);
        atualizar();
        const id = s.id ?? crypto.randomUUID();
        const visual = editorVisual(this.cena,s,nome,{...a,desenhar:()=>perspectiva(a.fundo)});
        this.mesa.abrirFormulario('Saída de ' + a.nome, [campo('Nome da saída', nome),visual.painel,
            campo('Destino', destino, 'Para voltar, crie outra saída no destino.'), segredo.painel, revelar], 'Salvar saída',
        () => this.enviar(e, { acao: 'saida', id, zona:visual.ler(), de: a.id, para: destino.value,
            nome: nome.value, visivel: !revelar.hidden && revelar.querySelector('input').checked, segredo: segredo.ler() }));
    }

    ponto(e, a, p = {}) {
        const nome = nomeDe(p);
        const descricao = entrada('textarea', p.descricao, { required: true, rows: 3, maxLength: 1500 });
        const x = posicao(p.x), y = posicao(p.y);
        const objetos = this.cena.estado.objetos.filter(o => !e.pontos.some(i => i.objeto_id === o.id && i.id !== p.id));
        const objeto = seletor([['', 'Somente descrição'], ...opcoes(objetos)], p.objeto_id);
        const id = p.id ?? crypto.randomUUID();
        const visual = editorVisual(this.cena,p,nome,{...a,desenhar:()=>perspectiva(a.fundo)});
        const segredo = editorSegredo(this.mesa, this.cena.segredos.regra(p.id));
        this.mesa.abrirFormulario('Inspeção em ' + a.nome, [campo('Nome do ponto', nome),visual.painel, campo('Descrição da inspeção', descricao),
            grupo('rpg9-grade', campo('Pino horizontal (%)', x), campo('Pino vertical (%)', y)),
            campo('Objeto de cenário', objeto, 'Um objeto vinculado fica disponível só neste ambiente. Ao desvincular, volta à cena inteira.'), segredo.painel],
        'Salvar ponto', () => this.enviar(e, { acao: 'ponto', id, zona:visual.ler(), ambiente: a.id, nome: nome.value,
            descricao: descricao.value, objeto_id: objeto.value || null, x: numero(x), y: numero(y), segredo: segredo.ler() }));
    }
}
