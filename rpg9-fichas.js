import {
    atributos, botao, campo, entrada, grupo, marcar, no, numero, reservas, seletor, seletorAtributo, textoVazio
} from './rpg9-ui.js?v=2';

import { codigoValido, exportarFichaExcel, lerFichaExcel, maxCartas, modeloRpg9, normalizarCodigo } from './rpg9-excel.js?v=1';
import { formatosImagem, mostrarAvatar } from './rpg9-midia.js?v=1';

const tiposCarta = ['Arma', 'Proteção', 'Magia', 'Armadilha', 'Item', 'Técnica', 'Outro'];

const categorias = ['Armas', 'Proteções', 'Magias', 'Armadilhas', 'Itens', 'Técnicas', 'Outras'];
const categoriasAbertas = new WeakMap();

function agruparCartas(cartas) {
    return tiposCarta.flatMap((tipo, i) => {
        const itens = cartas.filter(carta => carta.tipo === tipo);
        return itens.length ? [[categorias[i], itens]] : [];
    });
}

function listarPorCategoria(mesa, contexto, cartas, montarLinha) {
    if (!categoriasAbertas.has(mesa)) categoriasAbertas.set(mesa, new Set());
    const abertas = categoriasAbertas.get(mesa);
    return grupo('rpg9-pilha', ...agruparCartas(cartas).map(([categoria, itens]) => {
        const chave = contexto + '/' + categoria;
        const painel = no('details', null, 'rpg9-categoria');
        painel.open = abertas.has(chave);
        const resumo = no('summary', categoria);
        resumo.append(no('small', ' (' + itens.length + ')'));
        const lista = no('ul', null, 'rpg9-itens-cartas');
        lista.append(...itens.map(montarLinha));
        painel.append(resumo, lista);
        painel.addEventListener('toggle', () => {
            if (painel.open) abertas.add(chave);
            else abertas.delete(chave);
        });
        return painel;
    }));
}

function resumoForcas(ficha) {
    return [...reservas.map(([sigla]) => {
        const { atual, maximo } = ficha.forcas[sigla];
        return sigla + ' ' + (atual ?? '—') + '/' + (maximo ?? '—');
    }), 'PA ' + ficha.pa + '/' + ficha.pa_turno].join(' · ');
}

function tabela(rotulos, linhas) {
    const elemento = no('table', null, 'rpg9-tabela');
    const cabecalho = elemento.createTHead().insertRow();
    for (const rotulo of rotulos) {
        const coluna = no('th', rotulo);
        coluna.scope = 'col';
        cabecalho.append(coluna);
    }
    const corpo = elemento.createTBody();
    for (const [rotulo, ...valores] of linhas) {
        const linha = corpo.insertRow();
        const titulo = no('th', rotulo);
        titulo.scope = 'row';
        linha.append(titulo);
        for (const valor of valores) linha.insertCell().append(valor ?? '—');
    }
    return elemento;
}

function cardFicha(mesa, ficha) {
    const titulo = no('h4', ficha.nome);
    const detalhe = no('small', 'Nível ' + ficha.nivel + ' · ' + resumoForcas(ficha));
    const abrir = botao('Ver ficha', () => abrirFicha(mesa, ficha.id));
    return grupo('rpg9-bloco', grupo('rpg9-linha', titulo, abrir), detalhe);
}

export function mostrarFichas(mesa) {
    const { mestre, fichas, eu } = mesa.estado;
    const minha = fichas.find(f => f.dono_id === eu);
    const modelo = fichas.find(f => f.tipo === 'modelo');
    const painel = no('section', null, 'rpg9-pilha');
    const pessoais = grupo('rpg9-linha', no('h3', 'Minha ficha'));

    if (!minha) pessoais.append(botao('Criar minha ficha', () => editarFicha(mesa), 'rpg9-primario'));
    const modeloExcel = no('a', 'Baixar modelo Excel', 'rpg9-link');
    modeloExcel.href = modeloRpg9;
    modeloExcel.download = 'Modelo RPG 9.xlsx';
    painel.append(grupo('rpg9-acoes', modeloExcel));
    if (!minha) painel.append(botao('Importar ficha Excel', () => importarFicha(mesa)));
    painel.append(pessoais);
    if (minha) painel.append(cardFicha(mesa, minha));
    else painel.append(textoVazio('Comece com uma ficha em branco ou use a de Sophia como modelo.'));

    if (modelo) {
        painel.append(no('h3', 'Ficha de exemplo'), cardFicha(mesa, modelo));
        if (!minha) painel.append(grupo('rpg9-acoes', botao('Usar ficha de exemplo', () => editarFicha(mesa, { modelo }))));
    }

    if (mestre) {
        const jogadores = fichas.filter(f => f.tipo === 'jogador' && f.dono_id !== eu);
        const npcs = fichas.filter(f => f.tipo === 'npc');
        painel.append(no('h3', 'Fichas dos jogadores'));
        if (!jogadores.length) painel.append(textoVazio('As fichas aparecem aqui quando os jogadores as cadastrarem.'));
        for (const ficha of jogadores) {
            const cartao = cardFicha(mesa, ficha);
            cartao.append(no('small', 'Jogador · ' + mesa.nomeJogador(ficha.dono_id)));
            painel.append(cartao);
        }
        painel.append(grupo('rpg9-linha', no('h3', 'NPCs'), botao('Cadastrar NPC', () => editarFicha(mesa, { tipo: 'npc' }))));
        painel.append(botao('Importar NPC do Excel', () => importarFicha(mesa,{tipo:'npc'})));
        for (const ficha of npcs) painel.append(cardFicha(mesa, ficha));
    }
    return painel;
}

function abrirFicha(mesa, id) {
    const { mestre, eu, fichas, cartas } = mesa.estado;
    const ficha = fichas.find(f => f.id === id);
    if (!ficha) return;
    const podeEditar = mestre || ficha.dono_id === eu;
    const pagina = no('div', null, 'rpg9-pilha');
    if (ficha.tipo !== 'modelo') pagina.append(fotoDaFicha(mesa, ficha, podeEditar));
    pagina.append(
        no('p', 'Nível ' + ficha.nivel + ' · ' + resumoForcas(ficha), 'rpg9-resultado'),
        tabela(['Atributo', 'Base', 'Atual'], atributos.map(([sigla, nome]) => [
            sigla + ' · ' + nome, ficha.atributos[sigla], ficha.atuais[sigla] ?? ficha.atributos[sigla]
        ]))
    );
    if (ficha.notas) pagina.append(no('h3', 'Anotações'), no('p', ficha.notas, 'rpg9-texto'));
    pagina.append(grupo('rpg9-acoes',
        ...(podeEditar ? [
            botao('Editar ficha', () => editarFicha(mesa, { ficha })),
            botao('Importar para esta ficha', () => importarFicha(mesa,{ficha}))
        ] : []),
        botao('Exportar Excel', b => mesa.executar(b, () => exportarFichaExcel(ficha, codigosDaFicha(mesa,ficha))))
    ));
    pagina.append(no('h3', 'Cartas anexadas'));

    const anexadas = cartas.filter(carta => ficha.cartas.includes(carta.id));
    if (!anexadas.length) pagina.append(textoVazio('Nenhuma carta anexada.'));
    else pagina.append(listarPorCategoria(mesa, id, anexadas, carta => {
        const linha = no('li');
        linha.append(botao(carta.nome + ' · ' + carta.codigo, b => abrirCarta(mesa, carta.id, b, () => abrirFicha(mesa, id)), 'rpg9-link'));
        if (podeEditar) {
            const remover = botao('Desanexar', b => mesa.executar(b, async () => {
                await mesa.operar('vinculo', { ficha_id: id, carta_id: carta.id, anexar: false });
                abrirFicha(mesa, id);
            }));
            remover.setAttribute('aria-label', 'Desanexar ' + carta.nome);
            linha.append(remover);
        }
        return linha;
    }));

    const disponiveis = cartas.filter(carta => !ficha.cartas.includes(carta.id));
    if (podeEditar && disponiveis.length) {
        const escolher = seletor([['', 'Escolha uma carta']], '');
        for (const [categoria, itens] of agruparCartas(disponiveis)) {
            const opcoes = no('optgroup');
            opcoes.label = categoria;
            opcoes.append(...itens.map(c => new Option(c.nome + ' · ' + c.codigo, c.id)));
            escolher.append(opcoes);
        }
        escolher.required = true;
        const formulario = no('form', null, 'rpg9-grade');
        const anexar = no('button', 'Anexar carta');
        anexar.type = 'submit';
        formulario.append(campo('Carta disponível', escolher), anexar);
        formulario.addEventListener('submit', evento => {
            evento.preventDefault();
            mesa.executar(anexar, async () => {
                await mesa.operar('vinculo', { ficha_id: id, carta_id: escolher.value, anexar: true });
                abrirFicha(mesa, id);
            });
        });
        pagina.append(formulario);
    }
    mesa.abrirDialogo(ficha.nome, pagina);
}

function fotoDaFicha(mesa, ficha, podeEditar) {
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

function codigosDaFicha(mesa, ficha) {
    return mesa.estado.cartas.filter(c => ficha?.cartas?.includes(c.id)).map(c => c.codigo);
}

function importarFicha(mesa, {ficha, tipo} = {}) {
    const arquivo = entrada('file','',{accept:'.xlsx', required:true});
    const form = no('form', null, 'rpg9-pilha');
    const ler = no('button','Ler Excel');
    ler.type = 'submit';
    form.append(campo('Arquivo Excel do RPG 9',arquivo),ler);
    form.addEventListener('submit', evento => {
        evento.preventDefault();
        mesa.executar(ler,async () => editarFicha(mesa,{ficha,tipo,importada:await lerFichaExcel(arquivo.files[0])}));
    });
    mesa.abrirDialogo(ficha ? 'Importar para ' + ficha.nome : 'Importar ficha Excel',form);
}

function editorDeCartas(mesa, iniciais) {
    const linhas = no('div',null,'rpg9-pilha');
    const adiciona = botao('Adicionar ID', () => inserir('').focus());
    const painel = grupo('rpg9-pilha', linhas, adiciona);
    const cards = new Map(mesa.estado.cartas.map(c => [c.codigo,c.nome]));
    const campos = () => [...linhas.querySelectorAll('input')];
    function verificar() {
        const usados = new Set();
        let erro = false;
        for (const input of campos()) {
            const id = normalizarCodigo(input.value);
            const msg = input.closest('.rpg9-bloco').querySelector('output');
            const falha = id && (usados.has(id) ? 'ID repetido' : !cards.has(id) ? 'Carta inexistente ou indisponível' : '');
            if (id) usados.add(id);
            input.setAttribute('aria-invalid', String(Boolean(falha)));
            msg.textContent = falha ? '⚠ ' + falha : cards.get(id) ?? '';
            erro ||= Boolean(falha);
        }
        return !erro;
    }
    function inserir(valor) {
        if (campos().length >= maxCartas) return campos().at(-1);
        const input = entrada('text',valor,{maxLength:40});
        const status = no('output');
        status.setAttribute('aria-live','polite');
        const item = grupo('rpg9-bloco');
        item.append(grupo('rpg9-linha',campo('ID da carta',input),botao('Remover ID',() => {
            item.remove();
            adiciona.disabled=false;
            verificar();
        })),status);
        linhas.append(item);
        input.addEventListener('input',verificar);
        adiciona.disabled=campos().length >= maxCartas;
        verificar();
        return input;
    }
    iniciais.forEach(inserir);
    return {painel, ler:() => {
        if (!verificar()) throw new Error('Corrija os IDs de cartas marcados com ⚠ antes de salvar.');
        return campos().map(c => normalizarCodigo(c.value)).filter(Boolean);
    }};
}

function editarFicha(mesa, { ficha, modelo, tipo = 'jogador', importada } = {}) {
    const base = importada ?? ficha ?? modelo;
    const cartas = editorDeCartas(mesa, importada?.codigos ?? codigosDaFicha(mesa,ficha ?? modelo));
    const nome = entrada('text', base?.nome, { required: true, maxLength: 80 });
    const nivel = entrada('number', base?.nivel ?? 1, { min: 1, max: 999, required: true });
    const pa = entrada('number', base?.pa ?? 2, { required: true });
    const paTurno = entrada('number', base?.pa_turno ?? 2, { min: 0, required: true });
    const notas = entrada('textarea', base?.notas, { maxLength: 4000, rows: 4 });

    const camposAtributos = atributos.map(([sigla, rotulo]) => {
        const original = entrada('number', base ? base.atributos[sigla] : 0, { min: -9999, max: 9999 });
        const atual = entrada('number', base?.atuais[sigla], { min: -9999, max: 9999 });
        original.setAttribute('aria-label', rotulo + ' base');
        atual.setAttribute('aria-label', rotulo + ' atual');
        return { sigla, rotulo, original, atual };
    });
    const camposForcas = reservas.map(([sigla, , conjunto]) => {
        const forca = base?.forcas[sigla];
        const atual = entrada('number', forca?.atual);
        const limite = entrada('number', forca?.limite, { min: 1 });
        const maximo = no('output');
        atual.setAttribute('aria-label', sigla + ' atual');
        limite.setAttribute('aria-label', sigla + ' máximo manual');
        return { sigla, conjunto, atual, limite, maximo };
    });

    function atualizarForcas() {
        for (const forca of camposForcas) {
            const valores = forca.conjunto.map(sigla => numero(camposAtributos.find(a => a.sigla === sigla).original));
            const calculado = valores.includes(null) || numero(nivel) == null
                ? null
                : Math.max(1, 2 * (valores.reduce((soma, valor) => soma + valor, 0) + numero(nivel)));
            const maximo = numero(forca.limite) ?? calculado;
            forca.maximo.textContent = maximo ?? '—';
            forca.atual.placeholder = maximo ?? '—';
        }
        for (const atributo of camposAtributos) atributo.atual.placeholder = atributo.original.value || '—';
    }

    const painelAtributos = tabela(['Atributo', 'Base', 'Atual'], camposAtributos.map(a => [
        a.sigla + ' · ' + a.rotulo, a.original, a.atual
    ]));
    const painelForcas = tabela(['Força', 'Atual', 'Máximo manual', 'Máximo'], camposForcas.map(f => [
        f.sigla, f.atual, f.limite, f.maximo
    ]));
    painelAtributos.addEventListener('input', atualizarForcas);
    painelForcas.addEventListener('input', atualizarForcas);
    nivel.addEventListener('input', atualizarForcas);
    atualizarForcas();

    mesa.abrirFormulario(ficha ? 'Editar ' + ficha.nome : (tipo === 'npc' ? 'Cadastrar NPC' : 'Criar personagem'), [
        campo('Nome do personagem', nome),
        grupo('rpg9-grade', campo('Nível', nivel), campo('PA atual', pa), campo('PA por turno', paTurno)),
        no('h3', 'Atributos'),
        no('small', 'Atual em branco acompanha a base. Base em branco indica atributo ausente.'),
        painelAtributos,
        no('h3', 'Forças'),
        no('small', 'O máximo usa os atributos-base. Preencha o máximo manual para ajustar uma reserva.'),
        painelForcas,
        campo('Anotações', notas),
        no('h3','Cartas por ID'),
        no('small','Confira os IDs na aba Cartas. As cartas precisam estar disponíveis nesta sala.'),
        cartas.painel
    ], 'Salvar ficha', () => mesa.operar('ficha', {
        id: ficha?.id, revisao: ficha?.revisao, modelo_id: modelo?.id, tipo, nome: nome.value,
        nivel: numero(nivel), pa: numero(pa), pa_turno: numero(paTurno), notas: notas.value, codigos_cartas:cartas.ler(),
        atributos: Object.fromEntries(camposAtributos.map(a => [a.sigla, numero(a.original)])),
        atuais: Object.fromEntries(camposAtributos.map(a => [a.sigla, numero(a.atual)])),
        forcas: Object.fromEntries(camposForcas.map(f => [f.sigla, { limite: numero(f.limite), atual: numero(f.atual) }]))
    }));
}

export function mostrarCartas(mesa) {
    const { mestre, cartas, administrador } = mesa.estado;
    const painel = no('section', null, 'rpg9-pilha');
    const cabecalho = grupo('rpg9-linha', no('h3', mestre ? 'Acervo de cartas' : 'Cartas disponíveis'));
    if (mestre) cabecalho.append(botao('Cadastrar carta', () => editarCarta(mesa), 'rpg9-primario'));
    painel.append(cabecalho);
    if (mestre && administrador) {
        const modelo = no('a','Baixar molde TXT','rpg9-link');
        modelo.href = './modelo-cartas-rpg9.txt';
        modelo.download = 'modelo-cartas-rpg9.txt';
        painel.append(grupo('rpg9-acoes',modelo,botao('Importar cartas por TXT', () => importarCartas(mesa))));
    } else if (mestre) {
        painel.append(botao('Ativar administração da plataforma', () => ativarAdministracao(mesa)));
    }
    if (!cartas.length) painel.append(textoVazio('Nenhuma carta disponível por enquanto.'));
    else painel.append(listarPorCategoria(mesa, 'acervo', cartas, carta => {
        const linha = no('li');
        linha.append(
            botao(carta.nome, b => abrirCarta(mesa, carta.id, b), 'rpg9-link'),
            no('small', carta.codigo + (mestre ? (carta.publica ? ' · Para todos' : ' · Restrita') : ''))
        );
        return linha;
    }));
    return painel;
}

function ativarAdministracao(mesa) {
    const codigo = entrada('password','',{required:true, minLength:48,maxLength:48,autocomplete:'off'});
    mesa.abrirFormulario('Ativar administração da plataforma', [campo('Chave de ativação',codigo)],
        'Ativar', async () => {
            const {error} = await mesa.banco.rpc('rpg9_ativar_administracao',{p_codigo:codigo.value.trim()});
            if (error) throw error;
            await mesa.atualizar();
            mesa.informar('Administração da plataforma ativada.');
        });
}

function importarCartas(mesa) {
    const arquivo = entrada('file','',{accept:'.txt',required:true});
    mesa.abrirFormulario('Importar cartas por TXT', [
        campo('Arquivo TXT das cartas',arquivo),
        no('small','Use o molde. A importação cadastra cartas novas nesta sala.')
    ],'Cadastrar cartas', async () => {
        const ficheiro = arquivo.files[0];
        if (!/\.txt$/i.test(ficheiro.name) || ficheiro.size > 131072) throw new Error('Escolha um TXT de até 128 KB.');
        const conteudo = new TextDecoder('utf-8',{fatal:true}).decode(await ficheiro.arrayBuffer());
        const cartas = conteudo.split(/\r?\n/).flatMap((linha,i) => {
            if (!linha.trim() || linha.trimStart().startsWith('#')) return [];
            try { return [JSON.parse(linha)]; }
            catch { throw new Error('Linha ' + (i+1) + ' fora do formato do molde.'); }
        });
        const quantidade = await mesa.rpc('rpg9_importar_cartas',{p_cartas:cartas});
        await mesa.atualizar();
        mesa.informar(quantidade + ' carta(s) cadastrada(s).');
    });
}

function abrirCarta(mesa, id, controle, voltar) {
    return mesa.executar(controle, async () => {
        const carta = await mesa.rpc('rpg9_carta', { p_carta: id });
        const pagina = no('article', null, 'rpg9-carta');
        if (carta.imagem) {
            const foto = no('img', null, 'rpg9-carta-arte');
            foto.alt = 'Imagem de ' + carta.nome;
            foto.src = carta.imagem;
            pagina.append(foto);
        }
        pagina.append(grupo('rpg9-linha', no('strong', carta.codigo + ' · ' + carta.tipo), no('small', carta.pa == null ? '' : carta.pa + ' PA')));
        const info = no('div', null, 'rpg9-carta-texto');
        if (carta.faixas) {
            const expressao = carta.faixas.join('/') + (carta.atributo ? ' + ' + carta.atributo : '');
            info.append(no('p', 'Faixas · ' + expressao, 'rpg9-resultado'));
        }
        info.append(no('p', carta.texto, 'rpg9-texto'));
        pagina.append(info);
        const conteudo = grupo('rpg9-pilha', pagina);
        if (mesa.estado.mestre) conteudo.append(grupo('rpg9-acoes', botao('Editar carta e acesso', () => editarCarta(mesa, carta))));
        mesa.abrirDialogo(carta.nome, conteudo, { carta: true, voltar });
    });
}

function editarCarta(mesa, carta) {
    const codigo = entrada('text', carta?.codigo, { required:true,maxLength:40,readOnly:Boolean(carta) });
    const nome = entrada('text', carta?.nome, { required: true, maxLength: 80 });
    const tipo = seletor(tiposCarta.map(t => [t, t]), carta?.tipo ?? 'Item');
    const pa = entrada('number', carta?.pa, { min: 0 });
    const texto = entrada('textarea', carta?.texto, { required: true, maxLength: 4000, rows: 5 });
    const faixas = [0, 1, 2].map(i => entrada('number', carta?.faixas?.[i], { min: 0 }));
    const atributo = seletorAtributo(carta?.atributo ?? '', true);
    const foto = entrada('file', '', { accept: 'image/jpeg,image/png,image/webp' });
    const tirarFoto = marcar('Remover foto atual', 'sim', false);
    const publica = marcar('Disponível para todos', 'sim', Boolean(carta?.publica));
    const acesso = no('fieldset');
    acesso.append(no('legend', 'Disponibilizar para jogadores'));
    for (const pessoa of mesa.estado.jogadores.filter(p => !p.mestre)) {
        acesso.append(marcar(pessoa.nome, pessoa.id, Boolean(carta?.disponivel_para?.includes(pessoa.id))));
    }
    if (!acesso.querySelector('input')) acesso.append(no('small', 'Os jogadores aparecem aqui depois de entrar na sala.'));

    mesa.abrirFormulario(carta ? 'Editar carta' : 'Cadastrar carta', [
        campo('ID da carta', codigo, 'Use letras sem acento, números, hífens ou sublinhados.'),
        campo('Nome da carta', nome),
        grupo('rpg9-grade', campo('Tipo', tipo), campo('Custo em PA', pa)),
        campo('Informações da carta', texto),
        no('h3', 'Faixas no d10'),
        no('small', 'Preencha as três faixas se quiser usar a carta na rolagem de dano ou potência.'),
        grupo('rpg9-grade', ...faixas.map((f, i) => campo(['1–3', '4–7', '8–10'][i], f))),
        campo('Atributo depois da faixa', atributo),
        campo('Foto da carta', foto, 'JPG, PNG ou WebP. A foto ocupa o quadro superior da carta.'),
        ...(carta?.imagem ? [tirarFoto] : []),
        publica, acesso
    ], 'Salvar carta', async () => {
        const valores = faixas.map(numero);
        const temFaixas = valores.some(valor => valor != null);
        if ((temFaixas && valores.includes(null)) || (!temFaixas && atributo.value)) {
            throw new Error('Preencha as três faixas para incluir uma rolagem.');
        }
        const idPublico = normalizarCodigo(codigo.value);
        if (!codigoValido(idPublico)) throw new Error('Informe um ID de carta válido.');
        const dados = {
            codigo:idPublico, id: carta?.id, revisao: carta?.revisao, nome: nome.value, tipo: tipo.value, texto: texto.value,
            pa: numero(pa), faixas: temFaixas ? valores : null, atributo: atributo.value || null,
            publica: publica.querySelector('input').checked,
            disponivel_para: [...acesso.querySelectorAll('input:checked')].map(c => c.value)
        };
        if (foto.files.length) dados.imagem = await prepararFoto(foto.files[0]);
        else if (tirarFoto.querySelector('input').checked) dados.imagem = null;
        await mesa.operar('carta', dados);
    });
}

async function prepararFoto(arquivo) {
    if (!['image/jpeg', 'image/png', 'image/webp'].includes(arquivo.type) || arquivo.size > 20 * 1024 * 1024) {
        throw new Error('Escolha uma imagem JPG, PNG ou WebP de até 20 MB.');
    }
    const url = URL.createObjectURL(arquivo);
    try {
        const imagem = new Image();
        imagem.src = url;
        await imagem.decode();
        const canvas = document.createElement('canvas');
        canvas.width = 700;
        canvas.height = 500;
        const ctx = canvas.getContext('2d');
        const escala = Math.max(canvas.width / imagem.naturalWidth, canvas.height / imagem.naturalHeight);
        const largura = imagem.naturalWidth * escala;
        const altura = imagem.naturalHeight * escala;
        ctx.fillStyle = '#28231c';
        ctx.fillRect(0, 0, canvas.width, canvas.height);
        ctx.drawImage(imagem, (canvas.width - largura) / 2, (canvas.height - altura) / 2, largura, altura);
        for (const qualidade of [0.87, 0.73, 0.58, 0.42]) {
            const dados = canvas.toDataURL('image/jpeg', qualidade);
            if (dados.length <= 240000) return dados;
        }
        throw new Error('A foto ficou grande demais. Escolha uma imagem menor.');
    } finally {
        URL.revokeObjectURL(url);
    }
}
