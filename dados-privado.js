
const painelDados = document.createElement('section');
painelDados.id = 'painelDadosGenericos';
painelDados.hidden = true;

painelDados.innerHTML = `
    <h2 style="color:#d4af37">Rolagem de dados</h2>

    <label for="quantidadeDados">Quantidade:</label>
    <input id="quantidadeDados" type="number"
           min="1" max="20" value="1"
           style="width:80px">

    <div id="botoesDados" style="
        display:flex;
        flex-wrap:wrap;
        gap:8px;
        margin:10px 0;
    "></div>

    <label for="facesEspecial">Faces do dado especial:</label>
    <input id="facesEspecial" type="number"
           min="2" max="1000000" value="30"
           style="width:110px">
`;

document.getElementById('chat').before(painelDados);

const formas = {
    4: 'M50 7 L94 81 L50 95 L6 81 Z',
    6: 'M10 25 L64 10 L90 33 L90 78 L36 94 L10 69 Z',
    8: 'M50 5 L95 50 L50 95 L5 50 Z',
    10: 'M50 4 L86 30 L94 60 L50 96 L6 60 L14 30 Z',
    12: 'M50 4 L81 16 L96 47 L85 80 L50 96 L15 80 L4 47 L19 16 Z',
    20: 'M50 4 L89 26 L96 65 L50 96 L4 65 L11 26 Z',
    100: 'M50 4 L86 30 L94 60 L50 96 L6 60 L14 30 Z',
    0: 'M50 4 L94 35 L77 90 L23 90 L6 35 Z'
};

const detalhes = {
    4: 'M50 7 L50 95',
    6: 'M10 25 L36 48 L90 33 M36 48 L36 94',
    8: 'M50 5 L50 95 M5 50 L50 65 L95 50',
    10: 'M50 4 L27 58 L50 96 L73 58 Z',
    12: 'M50 23 L77 42 L67 74 L33 74 L23 42 Z',
    20: 'M50 4 L23 66 L77 66 Z M23 66 L50 96 L77 66',
    100: 'M50 4 L27 58 L50 96 L73 58 Z',
    0: ''
};

for (const faces of [4,6,8,10,12,20,100,0]) {

    const botao = document.createElement('button');

    botao.style.cssText = `
        background:#252525;
        color:#d4af37;
        width:80px;
        padding:5px;
        text-align:center;
    `;

    botao.innerHTML = `
        <svg viewBox="0 0 100 100"
             width="60" height="60">

            <path d="${formas[faces]}"
                  fill="#51452f"
                  stroke="#d4af37"
                  stroke-width="2"/>

            <path d="${detalhes[faces]}"
                  fill="none"
                  stroke="#bda05b"
                  stroke-width="2"/>

            <text x="50" y="57"
                  text-anchor="middle"
                  fill="#fff1c9"
                  font-size="20"
                  font-weight="bold">
                ${faces || '?'}
            </text>

        </svg>
        <div>${faces ? 'D' + faces : 'Especial'}</div>
    `;

    botao.dataset.faces = faces;
    botao.onclick = () => rolarDados(faces);

    document.getElementById('botoesDados')
        .appendChild(botao);
}

function configurarDadosGurps() {
    painelDados.classList.add('dados-gurps');
    const quantidade = document.getElementById('quantidadeDados');
    quantidade.value = '3';

    const outros = document.createElement('details');
    const resumo = document.createElement('summary');
    resumo.textContent = 'Outros dados';
    const grade = document.createElement('div');
    grade.className = 'dados-gurps-grade';
    const atalhos = document.getElementById('botoesDados');
    grade.append(...atalhos.querySelectorAll('button:not([data-faces="6"])'));
    atalhos.replaceChildren(...[1, 2, 3, 4, 5].map(total => botaoD6(total + 'd6', total)));

    const personalizada = document.createElement('div');
    personalizada.className = 'dados-gurps-personalizados';
    const rotulo = quantidade.labels[0];
    rotulo.textContent = 'Quantidade de dados';
    personalizada.append(rotulo, quantidade, botaoD6('Rolar d6'));
    const bonus = document.createElement('input');
    bonus.id = 'bonusDados';
    bonus.type = 'number';
    bonus.min = '-9999';
    bonus.max = '9999';
    bonus.step = '1';
    bonus.placeholder = '0';
    const labelBonus = document.createElement('label');
    labelBonus.htmlFor = bonus.id;
    labelBonus.textContent = 'Bônus ou redutor';
    atalhos.before(labelBonus, bonus);
    atalhos.after(personalizada);
    const faces = document.getElementById('facesEspecial');
    outros.append(resumo, grade, faces.labels[0], faces);
    painelDados.append(outros);
}

function botaoD6(texto, quantidade) {
    const botao = document.createElement('button');
    botao.type = 'button';
    botao.textContent = texto;
    botao.dataset.faces = '6';
    if (quantidade) botao.dataset.quantidade = quantidade;
    botao.addEventListener('click', () => rolarDados(6, quantidade));
    return botao;
}

async function rolarDados(faces, quantidade = Number(document.getElementById('quantidadeDados').value)) {

    if (faces === 0) {
        faces = Number(document
            .getElementById('facesEspecial').value);
    }

    
    if (!Number.isInteger(quantidade) ||
        quantidade < 1 || quantidade > 20) {
        alert('Escolha entre 1 e 20 dados.');
        return;
    }

    if (!Number.isInteger(faces) ||
        faces < 2 || faces > 1000000) {
        alert('Número de faces inválido.');
        return;
    }

    const bonus = Number(document.getElementById('bonusDados')?.value || 0);
    if (!Number.isInteger(bonus) || Math.abs(bonus) > 9999) {
        alert('Informe um modificador inteiro entre −9999 e +9999.');
        return;
    }
    const resultados = [];

    for (let i = 0; i < quantidade; i++) {
        resultados.push(
            Math.floor(Math.random() * faces) + 1
        );
    }

    const total = resultados.reduce(
        (a, b) => a + b, 0
    );

    const modificador = bonus > 0 ? '+' + bonus : bonus < 0 ? String(bonus) : '';
    const parcela = bonus ? (bonus > 0 ? ' + ' : ' − ') + Math.abs(bonus) : '';
    const conteudo = `🎲 ${quantidade}d${faces}${modificador} → [${resultados.join(' + ')}]${parcela} = ${total + bonus}`;

    try {
        await registrarEvento('dado', conteudo);
    } catch (erro) {
        alert('Erro na rolagem: ' + erro.message);
    }
}
