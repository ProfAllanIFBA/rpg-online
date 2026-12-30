import { botao, campo, entrada, grupo, marcar, no, numero, seletor } from './rpg9-ui.js?v=8';

const formas = { nenhuma: 'Sem regra tática', ponto: 'Alvo único', circulo: 'Círculo', linha: 'Linha', cone: 'Cone' };
const medidas = { circulo: 'Raio', linha: 'Largura total', cone: 'Abertura em graus' };
export function regraTatica(r) {
    return [formas[r.forma], 'Alcance ' + r.alcance + ' u',
        medidas[r.forma] && medidas[r.forma] + ' ' + r.medida + (r.forma === 'cone' ? '°' : ' u')].filter(Boolean).join(' · ');
}

async function operar(mesa, dados) {
    const cena = mesa.cenaId;
    if (!cena || mesa.trocaPendente) throw Error('Abra a cena da ação.');
    const resultado = await mesa.rpc('rpg9_tatica', dados);
    if (dados.op !== 'revisar') await mesa.atualizar();
    if (cena !== mesa.cenaId) throw Error('A cena mudou.');
    return resultado;
}

function configurar(mesa) {
    const e = mesa.estado, t = e.tatica;
    const ativa = marcar('Habilitar regras táticas nesta cena', '', !!t);
    const grade = marcar('Mostrar quadrícula', '', !!t?.grade);
    const dimensao = valor => entrada('number', valor, { min: 1, max: 200, required: true });
    const largura = dimensao(t?.largura ?? 16), altura = dimensao(t?.altura ?? 9);
    const salvar = botao('Salvar cena', b => mesa.executar(b, async () => {
        await operar(mesa, { op: 'escala', ativa: ativa.querySelector('input').checked,
            grade: grade.querySelector('input').checked, largura: numero(largura), altura: numero(altura) });
        mesa.dialogo.close();
    }), 'rpg9-primario');
    const painel = grupo('rpg9-pilha', ativa, grade,
        grupo('rpg9-grade', campo('Largura em unidades', largura), campo('Altura em unidades', altura)),
        no('small', 'Cada célula mede 1 unidade. Use a proporção da imagem para ver quadrados. Salvar a cena cancela propostas em aberto.'), salvar);
    const cartas = [...e.cartas, ...e.estruturas.flatMap(m => m.habilidades ?? [])]
        .sort((a, b) => a.nome.localeCompare(b.nome));
    if (cartas.length) {
        const carta = seletor(cartas.map(c => [c.id, (c.tatica ? '◆ ' : '') + c.nome + (c.estrutural ? ' · habilidade' : '')]));
        const forma = seletor(Object.entries(formas));
        const alcance = entrada('number', 6, { min: 0.01, max: 300, step: 0.01 });
        const medida = entrada('number', 2, { min: 0.01, step: 0.01 });
        const extra = grupo('rpg9-grade');
        const atual = () => cartas.find(c => c.id === carta.value);
        function ajustar() {
            extra.replaceChildren();
            if (forma.value !== 'nenhuma') extra.append(campo('Alcance em unidades', alcance));
            if (medidas[forma.value]) extra.append(campo(medidas[forma.value], medida));
        }
        function carregar() {
            const r = atual().tatica;
            forma.value = r?.forma ?? 'nenhuma';
            alcance.value = r?.alcance ?? 6;
            medida.value = r?.medida || 2;
            ajustar();
        }
        carta.onchange = carregar;
        forma.onchange = () => { medida.value = forma.value === 'cone' ? 60 : 2; ajustar(); };
        carregar();
        painel.append(no('h3', 'Ações da mesa'), no('small', 'A regra da ação vale nas cenas com tática habilitada.'),
            campo('Carta ou habilidade', carta), campo('Forma', forma), extra,
            botao('Salvar regra da ação', b => mesa.executar(b, async () => {
                const c = atual();
                await operar(mesa, { op: 'regra', carta: c.id, revisao: c.revisao, forma: forma.value,
                    alcance: numero(alcance), medida: numero(medida) });
                mesa.dialogo.close();
            })));
    }
    mesa.abrirDialogo('Regras táticas', painel);
}

function gradeDeMapa(elemento, escala) {
    elemento.hidden = !escala?.grade;
    if (escala?.grade) elemento.style.backgroundSize = 100 / escala.largura + '% ' + 100 / escala.altura + '%';
}

// Também desenha a revisão a partir das coordenadas devolvidas pelo servidor.
function mapa(mesa, escala, regra, origem, opcoes, mira, selecionar) {
    const caixa = grupo('rpg9-mapa-alvos rpg9-tatica-mapa');
    caixa.style.aspectRatio = String(mesa.cena.proporcao || 16 / 9);
    const imagem = mesa.cena.imagem;
    if (!imagem.hidden && imagem.currentSrc) {
        const fundo = no('img');
        fundo.alt = '';
        fundo.src = imagem.currentSrc;
        caixa.append(fundo);
    }
    const grade = grupo('rpg9-tatica-grade');
    gradeDeMapa(grade, escala);
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.setAttribute('viewBox', '0 0 ' + escala.largura + ' ' + escala.altura);
    svg.setAttribute('preserveAspectRatio', 'none');
    svg.setAttribute('aria-hidden', 'true');
    caixa.append(grade, svg);
    const x = ponto => ponto.x * escala.largura / 10000;
    const y = ponto => ponto.y * escala.altura / 10000;
    function desenhar(tipo, atributos, cor, fundo = 'none') {
        const el = document.createElementNS(svg.namespaceURI, tipo);
        for (const [k, v] of Object.entries(atributos)) el.setAttribute(k, v);
        el.setAttribute('stroke', cor);
        el.setAttribute('fill', fundo);
        el.setAttribute('vector-effect', 'non-scaling-stroke');
        el.setAttribute('stroke-width', '2');
        svg.append(el);
    }
    function pino(p, texto, cor) {
        const marca = no('span', texto, 'rpg9-tatica-marca');
        marca.style.left = p.x / 100 + '%';
        marca.style.top = p.y / 100 + '%';
        marca.style.background = cor;
        marca.title = p.nome || 'Origem';
        caixa.append(marca);
    }
    const ox = x(origem), oy = y(origem), dx = x(mira) - ox, dy = y(mira) - oy;
    const { alcance, forma, medida } = regra;
    const angulo = Math.atan2(dy, dx);
    const cor = '#ffd066', fundo = '#ffb52e55';
    desenhar('circle', { cx: ox, cy: oy, r: alcance, 'stroke-dasharray': '5 4' }, '#89eaff');
    desenhar('line', { x1: ox, y1: oy, x2: x(mira), y2: y(mira) }, cor);
    if (forma === 'circulo') desenhar('circle', { cx: x(mira), cy: y(mira), r: medida }, cor, fundo);
    const giro = 'translate(' + ox + ' ' + oy + ') rotate(' + angulo * 180 / Math.PI + ')';
    if (forma === 'linha') desenhar('rect', { x: 0, y: -medida / 2, width: alcance, height: medida, transform: giro }, cor, fundo);
    if (forma === 'cone') {
        const a = medida * Math.PI / 360, u = alcance * Math.cos(a), v = alcance * Math.sin(a);
        desenhar('path', { d: `M0 0 L${u} ${-v} A${alcance} ${alcance} 0 0 1 ${u} ${v} Z`, transform: giro }, cor, fundo);
    }
    pino(origem, '◎', '#086374');
    opcoes.forEach((p, i) => pino(p, i + 1, p.dentro ? '#a14c00' : '#35353f'));
    pino(mira, '+', 'transparent');
    if (selecionar) caixa.onclick = evento => {
        const r = caixa.getBoundingClientRect();
        const ponto = { x: Math.round(10000 * (evento.clientX - r.left) / r.width),
            y: Math.round(10000 * (evento.clientY - r.top) / r.height) };
        const perto = opcoes.find(p => Math.hypot((p.x - ponto.x) * r.width, (p.y - ponto.y) * r.height) <= 120000);
        if (perto || forma !== 'ponto') selecionar(perto ?? ponto);
    };
    return caixa;
}

export function prepararTatica(mesa, uso, carta, aoPropor) {
    const e = mesa.estado, regra = carta.tatica, escala = e.tatica;
    const pinos = mesa.cena.estado?.pinos ?? [];
    const origem = pinos.find(p => p.id === uso.ficha_id);
    if (!origem) return mesa.abrirDialogo(carta.nome, no('p', 'A origem precisa de um pino visível. Abra o mapa ou peça ao mestre para conferir a cena.'));
    const opcoes = pinos.filter(p => p !== origem && e.alvos_ataque.some(a => a.id === p.id));
    if (!opcoes.length) return mesa.abrirDialogo(carta.nome, no('p', 'Sem outros pinos visíveis para esta ação.'));
    const acao = uso.acoes[0], id = crypto.randomUUID();
    const livre = regra.forma === 'ponto' ? [] : [['', 'Ponto livre no mapa']];
    const escolher = seletor([...livre, ...opcoes.map((p, i) => [p.id, (i + 1) + ' · ' + p.nome])]);
    const previa = grupo('rpg9-pilha'), aviso = no('strong');
    const enviar = botao(e.mestre ? 'Revisar alvos' : 'Propor ao mestre', b => mesa.executar(b, async () => {
        const r = await operar(mesa, { op: 'propor', id, uso, x: mira.x, y: mira.y });
        aoPropor?.();
        if (e.mestre && r.situacao === 'pendente') await revisar(mesa, { id, nome: carta.nome, bonus: acao.bonus });
        else {
            mesa.dialogo.close();
            mesa.informar('Proposta enviada. O custo será cobrado na confirmação do mestre.');
        }
    }), 'rpg9-primario');
    let mira;
    function selecionar(p) {
        mira = p;
        escolher.value = p.id ?? '';
        const d = Math.hypot((p.x - origem.x) * escala.largura, (p.y - origem.y) * escala.altura) / 10000;
        const fora = d > regra.alcance + 1e-8;
        const semDirecao = !d && ['cone', 'linha'].includes(regra.forma);
        aviso.textContent = 'Distância ' + d.toLocaleString('pt-BR', { maximumFractionDigits: 2 }) + ' u'
            + (fora ? ' · Fora do alcance' : semDirecao ? ' · Indique a direção' : '');
        enviar.disabled = semDirecao || (fora && !e.mestre);
        previa.replaceChildren(mapa(mesa, escala, regra, origem, opcoes, mira, selecionar));
    }
    escolher.onchange = () => selecionar(opcoes.find(p => p.id === escolher.value) ?? mira);
    selecionar(opcoes.find(p => p.id === (acao.alvo_id ?? acao.pessoa_recarga)) ?? opcoes[0]);
    mesa.abrirDialogo('Prévia · ' + carta.nome, grupo('rpg9-pilha', no('strong', regraTatica(regra)),
        no('small', 'Toque no mapa ou selecione um pino. O tracejado indica o alcance. A borda conta pelo centro do pino.'),
        previa, campo('Mirar em', escolher), aviso, enviar));
}

async function cancelar(mesa, id) {
    await operar(mesa, { op: 'cancelar', id });
    mesa.dialogo.close();
}

async function revisar(mesa, proposta, dados) {
    const { id, nome, bonus } = proposta;
    const v = dados ?? await operar(mesa, { op: 'revisar', id });
    if (v.situacao) { mesa.dialogo.close(); return; }
    const painel = grupo('rpg9-pilha');
    if (v.rever) painel.append(no('strong', 'As posições mudaram. Revise os alvos novamente.'));
    const custos = [v.pa + ' PA', ...Object.entries(v.custos ?? {}).map(([k, n]) => n + ' ' + k)];
    painel.append(no('strong', regraTatica(v.regra)), no('small', 'Custo único · ' + custos.join(' · ')), no('small', 'd' + v.faces + ' · Ajuste ' + (bonus || 0)
        + (v.fora ? ' · Mira fora do alcance' : '')),
        mapa(mesa, v.escala, v.regra, { x: v.ox, y: v.oy }, v.opcoes, v),
        no('small', 'Alvos sugeridos pela posição atual. Ajuste a seleção antes de confirmar.'));
    const lista = grupo('rpg9-pilha');
    v.opcoes.forEach((p, i) => lista.append(marcar((i + 1) + ' · ' + p.nome + (p.dentro ? ' · na área' : ' · fora da área'), p.id, p.dentro)));
    const excecao = marcar('Autorizar exceção de alcance ou área', '', false);
    painel.append(lista, excecao, grupo('rpg9-acoes',
        botao('Cancelar proposta', b => mesa.executar(b, () => cancelar(mesa, id))),
        botao('Confirmar ação', b => mesa.executar(b, async () => {
            const alvos = [...lista.querySelectorAll('input:checked')].map(i => i.value);
            const r = await operar(mesa, { op: 'confirmar', id, revisao: v.revisao, alvos, excecao: excecao.querySelector('input').checked });
            if (r.rever) return revisar(mesa, proposta, r);
            mesa.dialogo.close();
            mesa.informar(r.situacao === 'confirmada' ? 'Ação confirmada. Confira o chat e os resultados das cartas.' : 'Proposta cancelada.');
        }), 'rpg9-primario')));
    mesa.abrirDialogo('Revisar · ' + nome, painel);
}

export function montarTatica(cena) {
    const mesa = cena.mesa;
    const regras = botao('Regras táticas', () => configurar(mesa));
    const grade = grupo('rpg9-tatica-grade'), fila = grupo('rpg9-pilha');
    cena.quadro.append(grade);
    cena.controlesMestre.append(regras);
    cena.palco.before(fila);
    cena.pendenciasTaticas = fila;
    return () => {
        const e = mesa.estado;
        regras.hidden = !mesa.cenaId || e.pode_agir_cena === false;
        gradeDeMapa(grade, e.tatica);
        fila.replaceChildren();
        for (const p of e.propostas_taticas ?? []) {
            const linha = grupo('rpg9-acoes', no('strong', p.personagem + ' · ' + p.nome));
            if (e.mestre) linha.append(botao('Revisar alvos', b => mesa.executar(b, () => revisar(mesa, p))));
            else linha.append(no('small', 'Aguardando o mestre'));
            linha.append(botao('Cancelar proposta', b => mesa.executar(b, () => cancelar(mesa, p.id))));
            fila.append(linha);
        }
        fila.hidden = !fila.childElementCount;
    };
}
