import {
    atributos, botao, campo, entrada, grupo, marcar, no, numero, reservas, seletor, seletorAtributo, textoVazio
} from './rpg9-ui.js?v=2';

const tiposCarta = ['Arma', 'Proteção', 'Magia', 'Armadilha', 'Item', 'Técnica', 'Outro'];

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
    pagina.append(
        no('p', 'Nível ' + ficha.nivel + ' · ' + resumoForcas(ficha), 'rpg9-resultado'),
        tabela(['Atributo', 'Base', 'Atual'], atributos.map(([sigla, nome]) => [
            sigla + ' · ' + nome, ficha.atributos[sigla], ficha.atuais[sigla] ?? ficha.atributos[sigla]
        ]))
    );
    if (ficha.notas) pagina.append(no('h3', 'Anotações'), no('p', ficha.notas, 'rpg9-texto'));
    if (podeEditar) pagina.append(grupo('rpg9-acoes', botao('Editar valores e notas', () => editarFicha(mesa, { ficha }))));
    pagina.append(no('h3', 'Cartas anexadas'));

    const anexadas = cartas.filter(carta => ficha.cartas.includes(carta.id));
    if (!anexadas.length) pagina.append(textoVazio('Nenhuma carta anexada.'));
    const lista = no('ul', null, 'rpg9-itens-cartas');
    for (const carta of anexadas) {
        const linha = no('li');
        linha.append(botao(carta.nome, b => abrirCarta(mesa, carta.id, b, () => abrirFicha(mesa, id)), 'rpg9-link'));
        if (podeEditar) {
            const remover = botao('Desanexar', b => mesa.executar(b, async () => {
                await mesa.operar('vinculo', { ficha_id: id, carta_id: carta.id, anexar: false });
                abrirFicha(mesa, id);
            }));
            remover.setAttribute('aria-label', 'Desanexar ' + carta.nome);
            linha.append(remover);
        }
        lista.append(linha);
    }
    pagina.append(lista);

    const disponiveis = cartas.filter(carta => !ficha.cartas.includes(carta.id));
    if (podeEditar && disponiveis.length) {
        const escolher = seletor([['', 'Escolha uma carta'], ...disponiveis.map(c => [c.id, c.nome])], '');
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

function editarFicha(mesa, { ficha, modelo, tipo = 'jogador' } = {}) {
    const base = ficha ?? modelo;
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
        campo('Anotações', notas)
    ], 'Salvar ficha', () => mesa.operar('ficha', {
        id: ficha?.id, revisao: ficha?.revisao, modelo_id: modelo?.id, tipo, nome: nome.value,
        nivel: numero(nivel), pa: numero(pa), pa_turno: numero(paTurno), notas: notas.value,
        atributos: Object.fromEntries(camposAtributos.map(a => [a.sigla, numero(a.original)])),
        atuais: Object.fromEntries(camposAtributos.map(a => [a.sigla, numero(a.atual)])),
        forcas: Object.fromEntries(camposForcas.map(f => [f.sigla, { limite: numero(f.limite), atual: numero(f.atual) }]))
    }));
}

export function mostrarCartas(mesa) {
    const { mestre, cartas } = mesa.estado;
    const painel = no('section', null, 'rpg9-pilha');
    const cabecalho = grupo('rpg9-linha', no('h3', mestre ? 'Acervo de cartas' : 'Cartas disponíveis'));
    if (mestre) cabecalho.append(botao('Cadastrar carta', () => editarCarta(mesa), 'rpg9-primario'));
    painel.append(cabecalho);
    if (!cartas.length) painel.append(textoVazio('Nenhuma carta disponível por enquanto.'));
    const lista = no('ul', null, 'rpg9-itens-cartas');
    for (const carta of cartas) {
        const linha = no('li');
        linha.append(
            botao(carta.nome, b => abrirCarta(mesa, carta.id, b), 'rpg9-link'),
            no('small', carta.tipo + (mestre ? (carta.publica ? ' · Para todos' : ' · Restrita') : ''))
        );
        lista.append(linha);
    }
    painel.append(lista);
    return painel;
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
        pagina.append(grupo('rpg9-linha', no('strong', carta.tipo), no('small', carta.pa == null ? '' : carta.pa + ' PA')));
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
        const dados = {
            id: carta?.id, revisao: carta?.revisao, nome: nome.value, tipo: tipo.value, texto: texto.value,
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
