import { botao, campo, entrada, grupo, no, seletor } from '../rpg9-ui.js?v=2';
import {
    atributos, calcular, campos, dificuldades, indicadores, maxLinhas, niveisCarga,
    tiposItem, tiposPericia, tiposTraco
} from './regras.js?v=1';

const formatarNumero = new Intl.NumberFormat('pt-BR', {maximumFractionDigits:3});
const formatosResumo = {
    carga: (v) => niveisCarga[v],
    carga_basica: (v, f) => formatarNumero.format(v) + ' ' + f.unidade,
    peso_carregado: (v, f) => formatarNumero.format(v) + ' ' + f.unidade
};
const escolhas = (itens, v) => seletor(itens.map(x => [x,x]), v);
const campoTexto = (nome, v, maxLength = 160, required = false) =>
    campo(nome, entrada('text', v, {maxLength, required}));
const campoNumero = (nome, v, extras = {}) =>
    campo(nome, entrada('number', v, extras));
const textoLongo = (nome, v, maxLength = 2000, rows = 3) =>
    campo(nome, entrada('textarea', v, {maxLength, rows}));

function checkbox(rotulo, checked) {
    const el = entrada('checkbox', '', {checked:Boolean(checked)});
    return campo(rotulo, el);
}

export function resumo(dados, ficha, compacto = false) {
    const lista = no('dl', null, 'gurps-indicadores');
    const basicos = [
        ['PV', dados.pv_atual + '/' + dados.pv], ['PF', dados.pf_atual + '/' + dados.pf],
        ['Esquiva', dados.esquiva], ['Aparar', dados.aparar], ['Bloqueio', dados.bloqueio],
        ['Pontos disponíveis', dados.pontos_restantes]
    ];
    const valores = compacto ? basicos : indicadores.map(([chave, rotulo]) => [
        rotulo, formatosResumo[chave]?.(dados[chave], ficha) ?? dados[chave]
    ]);
    for (const [rotulo, valor] of valores) {
        const o = typeof valor === 'number' ? formatarNumero.format(valor) : valor;
        lista.append(grupo('gurps-indicador', no('dt', rotulo), no('dd', o ?? '—')));
    }
    return lista;
}

function secao(titulo, aberto, conteudo) {
    const elemento = no('details', null, 'gurps-secao');
    elemento.open = aberto;
    elemento.append(no('summary',titulo), conteudo);
    return elemento;
}

const especificacoes = {
    pericias: {
        singular:'perícia', plural:'Perícias e magias',
        criar: () => ({tipo:'Perícia', atributo:'DX', dificuldade:'F', pontos:1, mod:0, padrao:null}),
        campos: p => ({
            nome:campoTexto('Nome da perícia ou magia', p.nome, 160, true),
            tipo:campo('Tipo da perícia', escolhas(tiposPericia, p.tipo)),
            atributo:campo('Atributo da perícia', escolhas(atributos, p.atributo)),
            dificuldade:campo('Dificuldade', escolhas(Object.keys(dificuldades), p.dificuldade)),
            pontos:campoNumero('Pontos na perícia', p.pontos, {min:0, max:1000000}),
            mod:campoNumero('Modificador de NH', p.mod, {min:-10000, max:10000}),
            padrao:campoNumero('Padrão relativo (com 0 pontos)', p.padrao, {min:-10000, max:10000}),
            aparar:checkbox('Usar para Aparar', p.aparar),
            bloqueio:checkbox('Usar para Bloqueio', p.bloqueio)
        })
    },
    tracos: {
        singular:'traço', plural:'Vantagens, desvantagens e outros traços',
        criar: () => ({tipo:'Vantagem', pontos:0}),
        campos: t => ({
            nome:campoTexto('Nome do traço', t.nome, 160, true),
            tipo:campo('Tipo do traço', escolhas(tiposTraco, t.tipo)),
            pontos:campoNumero('Custo em pontos do traço', t.pontos, {min:-1000000,max:1000000}),
            notas:textoLongo('Anotações do traço', t.notas)
        })
    },
    itens: {
        singular:'item', plural:'Equipamento',
        criar: () => ({tipo:'Outro', quantidade:1, peso:0, custo:0, rd:0, carregado:true}),
        campos: i => ({
            nome:campoTexto('Nome do item', i.nome, 160, true),
            tipo:campo('Tipo do item', escolhas(tiposItem, i.tipo)),
            quantidade:campoNumero('Quantidade', i.quantidade, {min:1,max:1000000}),
            peso:campoNumero('Peso unitário', i.peso, {min:0,max:1000000,step:.001}),
            custo:campoNumero('Custo unitário', i.custo, {min:0,max:1000000000,step:.01}),
            carregado:checkbox('Carregado',i.carregado),
            rd:campoNumero('RD do item', i.rd, {min:0,max:100000}),
            usar_rd:checkbox('Contar na RD geral',i.usar_rd),
            dano:campoTexto('Dano', i.dano),
            alcance:campoTexto('Alcance',i.alcance),
            notas:textoLongo('Anotações do item',i.notas)
        })
    }
};

function ler(controle, padrao = '') {
    if (controle.type === 'checkbox') return controle.checked;
    if (controle.type === 'number') return Number.isFinite(controle.valueAsNumber) ? controle.valueAsNumber : padrao;
    return controle.value.trim();
}

function listaEditavel(chave, dados, atualizar) {
    const {singular, plural, criar, campos: construirCampos} = especificacoes[chave];
    const linhas = [];
    const envoltorio = no('div', null, 'rpg9-pilha');
    const sufixo = chave === 'pericias' ? 'Adicionar perícia ou magia' : 'Adicionar ' + singular;
    const adicionar = botao(sufixo, () => {
        const linha = inserir(criar());
        linha.controles.nome.focus();
        atualizar();
    }, 'rpg9-secundario');
    const lista = no('div', null, 'rpg9-pilha');
    const tituloVazio = no('p','Nenhum registro.', 'rpg9-suave');
    envoltorio.append(lista, tituloVazio, grupo('rpg9-acoes', adicionar));

    function disponibilidade() {
        adicionar.disabled = linhas.length >= maxLinhas[chave];
        tituloVazio.hidden = linhas.length > 0;
    }

    function inserir(dado) {
        const camposLinha = construirCampos(dado);
        const controls = Object.fromEntries(Object.entries(camposLinha).map(([key, label]) =>
            [key,label.querySelector('input,select,textarea')]));
        const calculados = no('output', null, 'gurps-nh');
        const apelido = no('strong', dado.nome || 'Novo registro');
        controls.nome.addEventListener('input', () => { apelido.textContent = controls.nome.value.trim() || 'Novo registro'; });
        const linha = { controles:controls, calculados };
        const remover = botao('Remover linha', () => {
            linhas.splice(linhas.indexOf(linha),1);
            bloco.remove();
            disponibilidade();
            atualizar();
            adicionar.focus();
        });
        remover.setAttribute('aria-label', 'Remover linha de ' + singular);
        const topo = grupo('rpg9-linha', apelido, remover);
        const bloco = grupo('rpg9-bloco', topo, grupo('gurps-campos', ...Object.values(camposLinha)));
        for (const defesa of ['aparar','bloqueio']) {
            const campoDefesa = controls[defesa];
            if (!campoDefesa) continue;
            campoDefesa.addEventListener('input', () => {
                if (campoDefesa.checked) {
                    for (const outra of linhas) {
                        if (outra !== linha) outra.controles[defesa].checked = false;
                    }
                }
            });
        }
        if (chave === 'pericias') bloco.append(calculados);
        lista.append(bloco);
        linhas.push(linha);
        disponibilidade();
        return linha;
    }

    for (const dado of dados) inserir(dado);
    disponibilidade();
    const sec = secao(plural, false, envoltorio);
    if (chave === 'pericias') {
        envoltorio.prepend(no('small','F = Fácil · M = Média · D = Difícil · MD = Muito Difícil. Escolha uma referência para cada defesa.'));
    }
    if (chave === 'tracos') envoltorio.prepend(no('small','Use custo negativo nas desvantagens e peculiaridades.'));
    return {
        elemento:sec, linhas,
        ler:() => linhas.map(({controles}) => Object.fromEntries(Object.entries(controles).map(([key,c]) => [
            key, ler(c, key === 'padrao' ? null : key === 'quantidade' ? 1 : c.type === 'number' ? 0 : '')
        ])))
    };
}

export function montarEditor(ficha, dono, estado, nova) {
    const form = no('form', null, 'rpg9-pilha gurps-editor');
    const controles = {};
    const jogador = nova && estado.mestre ? seletor([
        ...estado.jogadores.map(p => [p.id,p.nome]),
        ['', 'NPC do mestre']
    ], dono ?? '') : null;
    const blocos = Object.fromEntries(Object.entries(campos).map(([chave, defs]) => [
        chave, defs.map(([key,rotulo,,padrao,passo]) => {
            let el;
            if (key === 'unidade') {
                el = campo(rotulo, seletor([['kg','Quilogramas (kg)'],['lb','Libras (lb)']], ficha[key]));
            } else if (passo != null) {
                const atributo = ['st','dx','iq','ht'].includes(key);
                const positivo = atributo || ['pontos','pv_perdidos','pf_perdidos','bd','rd'].includes(key);
                el = campoNumero(rotulo, ficha[key], {step:passo, required:true, ...(positivo ? {min:0} : {}),
                    ...(atributo ? {max:1000} : {})});
            } else {
                el = campoTexto(rotulo,ficha[key] ?? padrao,key === 'nome' ? 80 : 160,key === 'nome');
            }
            controles[key] = el.querySelector('input,select');
            return el;
        })
    ]));
    const anotacoes = textoLongo('Anotações da ficha', ficha.notas,12000,6);
    const saida = no('div');
    const listas = Object.fromEntries(Object.keys(especificacoes).map(chave =>
        [chave,listaEditavel(chave,ficha[chave],atualizar)]));
    const resumoExpandido = secao('Outros valores calculados', false, no('div'));
    const salvar = no('button','Salvar ficha');
    salvar.type = 'submit';

    function dadosAtuais() {
        const dados = Object.fromEntries(Object.values(campos).flat().map(([key,,,padrao]) =>
            [key, ler(controles[key],padrao)]));
        dados.notas = anotacoes.querySelector('textarea').value.trim();
        for (const [key,lista] of Object.entries(listas)) dados[key] = lista.ler();
        return dados;
    }

    function atualizar() {
        const dados = dadosAtuais();
        const valores = calcular(dados);
        saida.replaceChildren(resumo(valores,dados,true));
        resumoExpandido.lastElementChild.replaceChildren(resumo(valores,dados));
        valores.pericias.forEach((p,i) => {
            const saida = listas.pericias.linhas[i].calculados;
            saida.textContent = p.nh == null ? 'NH —' : 'NH ' + p.nh + ' · ' + Math.round(p.chance * 1000) / 10 + '% em 3d6';
        });
    }

    const identidade = grupo('gurps-campos', ...blocos.identidade);
    if (jogador) identidade.prepend(campo('Dono da ficha', jogador));
    const atributosDefesas = grupo('rpg9-pilha',
        grupo('gurps-campos', ...blocos.atributos),
        no('small','Informe em Custo dos ajustes os pontos dos ajustes que ainda não foram lançados nos traços.'),
        no('h3','Defesas e carga'),
        grupo('gurps-campos', ...blocos.defesas)
    );
    const perdas = [controles.pv_perdidos, controles.pf_perdidos].map(el => el.closest('label'));
    const sessao = nova ? [] : [secao('Durante a sessão', true, grupo('gurps-campos', ...perdas, anotacoes))];
    form.append(saida, ...sessao,
        secao('Identificação',true,identidade),
        secao('Atributos, reservas e defesas',true,atributosDefesas),
        ...Object.values(listas).map(lista => lista.elemento),
        ...(nova ? [secao('Anotações',false,anotacoes)] : []),
        resumoExpandido, grupo('rpg9-acoes', salvar));
    form.addEventListener('input',atualizar);
    form.addEventListener('invalid',evento => {
        const pai = evento.target.closest('details');
        if (pai) pai.open = true;
    },true);
    atualizar();
    return {
        form, salvar, dadosAtuais, donoAtual:() => jogador ? jogador.value || null : dono
    };
}
