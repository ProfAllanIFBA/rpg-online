export const atributos = ['ST', 'DX', 'IQ', 'HT', 'Vont', 'Per'];
export const dificuldades = { F: 0, M: -1, D: -2, MD: -3 };
export const tiposPericia = ['Perícia', 'Magia'];
export const tiposTraco = ['Vantagem', 'Qualidade', 'Desvantagem', 'Peculiaridade', 'Outro'];
export const tiposItem = ['Corpo a corpo', 'À distância', 'Escudo', 'Armadura', 'Outro'];
export const maxLinhas = { pericias: 250, tracos: 100, itens: 150 };
export const formato = 'RPG Online | Ficha GURPS 4e | 1';

// Formato de intercâmbio e rótulos usados no editor.
export const campos = {
    identidade: [
        ['nome', 'Nome do personagem', 5, ''], ['jogador', 'Jogador na ficha', 6, ''],
        ['raca', 'Raça', 7, ''], ['profissao', 'Profissão', 8, ''],
        ['idade', 'Idade', 9, ''], ['altura', 'Altura', 10, ''],
        ['peso', 'Peso do personagem', 11, ''], ['genero', 'Sexo ou gênero', 12, ''],
        ['dinheiro', 'Dinheiro', 13, 0, .01], ['pontos', 'Orçamento de pontos', 14, 100, 1]
    ],
    atributos: [
        ['st', 'ST', 17, 10, 1], ['dx', 'DX', 18, 10, 1], ['iq', 'IQ', 19, 10, 1],
        ['ht', 'HT', 20, 10, 1], ['pv_extra', 'Ajuste de PV', 21, 0, 1],
        ['pf_extra', 'Ajuste de PF', 22, 0, 1], ['vont_extra', 'Ajuste de Vontade', 23, 0, 1],
        ['per_extra', 'Ajuste de Percepção', 24, 0, 1],
        ['vel_extra', 'Ajuste de Velocidade Básica', 25, 0, .25],
        ['mov_extra', 'Ajuste de Deslocamento Básico', 26, 0, 1],
        ['pv_perdidos', 'PV perdidos', 27, 0, 1], ['pf_perdidos', 'PF perdidos', 28, 0, 1],
        ['st_carga', 'Ajuste de ST de Carga', 29, 0, 1], ['st_golpe', 'Ajuste de ST de Golpe', 30, 0, 1],
        ['custo_extra', 'Custo dos ajustes', 31, 0, 1]
    ],
    defesas: [
        ['mod_esquiva', 'Modificador de Esquiva', 32, 0, 1],
        ['mod_aparar', 'Modificador de Aparar', 33, 0, 1],
        ['mod_bloqueio', 'Modificador de Bloqueio', 34, 0, 1],
        ['bd', 'Bônus de Defesa (BD)', 35, 0, 1], ['rd', 'RD adicional', 36, 0, 1],
        ['unidade', 'Unidade de carga', 37, 'kg']
    ]
};

export const colunas = {
    pericias: [
        ['nome', 'Nome', 32], ['tipo', 'Tipo', 13], ['atributo', 'Atributo', 13],
        ['dificuldade', 'Dificuldade', 14], ['pontos', 'Pontos', 10], ['mod', 'Modificador', 14],
        ['padrao', 'Padrão relativo', 17], ['aparar', 'Usar para Aparar', 19],
        ['bloqueio', 'Usar para Bloqueio', 20]
    ],
    tracos: [['nome', 'Nome', 35], ['tipo', 'Tipo', 17], ['pontos', 'Pontos', 12], ['notas', 'Anotações', 54]],
    itens: [
        ['nome', 'Item', 31], ['tipo', 'Tipo', 19], ['quantidade', 'Quantidade', 13],
        ['peso', 'Peso unitário', 15], ['custo', 'Custo unitário', 15], ['carregado', 'Carregado', 13],
        ['rd', 'RD', 9], ['usar_rd', 'Contar na RD', 15], ['dano', 'Dano', 18],
        ['alcance', 'Alcance', 17], ['notas', 'Anotações', 48]
    ]
};

export const abasDados = { pericias: 'Perícias', tracos: 'Traços', itens: 'Equipamento' };
export const primeiraLinha = 5;
export const linhaNotas = 40;
export const indicadores = [
    ['pv', 'PV máximo', 5], ['pv_atual', 'PV atual', 6], ['pf', 'PF máximo', 7], ['pf_atual', 'PF atual', 8],
    ['vontade', 'Vontade', 9], ['percepcao', 'Percepção', 10], ['velocidade', 'Velocidade Básica', 11],
    ['movimento', 'Deslocamento Básico', 12], ['st_carga', 'ST de Carga', 13], ['st_golpe', 'ST de Golpe', 14],
    ['carga_basica', 'Carga Básica', 16], ['peso_carregado', 'Peso carregado', 17],
    ['carga', 'Nível de carga', 18], ['movimento_carga', 'Deslocamento com carga', 19],
    ['esquiva', 'Esquiva', 21], ['aparar', 'Aparar', 22], ['bloqueio', 'Bloqueio', 23], ['rd', 'RD geral', 24],
    ['gdp', 'Golpe de Ponta', 26], ['geb', 'Golpe em Balanço', 27],
    ['pontos_gastos', 'Pontos gastos', 29], ['pontos_restantes', 'Pontos disponíveis', 30],
    ['custo_equipamento', 'Custo do equipamento', 31]
];

// Valores da tabela GdP/GeB da planilha de referência, em ordem de ST.
export const danos = [
    [1,"1d-6","1d-5"],
    [2,"1d-6","1d-5"],
    [3,"1d-5","1d-4"],
    [4,"1d-5","1d-4"],
    [5,"1d-4","1d-3"],
    [6,"1d-4","1d-3"],
    [7,"1d-3","1d-2"],
    [8,"1d-3","1d-2"],
    [9,"1d-2","1d-1"],
    [10,"1d-2","1d"],
    [11,"1d-1","1d+1"],
    [12,"1d-1","1d+2"],
    [13,"1d","2d-1"],
    [14,"1d","2d"],
    [15,"1d+1","2d+1"],
    [16,"1d+1","2d+2"],
    [17,"1d+2","3d-1"],
    [18,"1d+2","3d"],
    [19,"2d-1","3d+1"],
    [20,"2d-1","3d+2"],
    [21,"2d","4d-1"],
    [22,"2d","4d"],
    [23,"2d+1","4d+1"],
    [24,"2d+1","4d+2"],
    [25,"2d+2","5d-1"],
    [26,"2d+2","5d"],
    [27,"3d-1","5d+1"],
    [28,"3d-1","5d+1"],
    [29,"3d","5d+2"],
    [30,"3d","5d+2"],
    [31,"3d+1","6d-1"],
    [32,"3d+1","6d-1"],
    [33,"3d+2","6d"],
    [34,"3d+2","6d"],
    [35,"4d-1","6d+1"],
    [36,"4d-1","6d+1"],
    [37,"4d","6d+2"],
    [38,"4d","6d+2"],
    [39,"4d+1","7d-1"],
    [40,"4d+1","7d-1"],
    [45,"5d","7d+1"],
    [50,"5d+2","8d-1"],
    [55,"6d","8d+1"],
    [60,"7d-1","9d"],
    [65,"7d+1","9d+2"],
    [70,"8d","10d"],
    [75,"8d+2","10d+2"],
    [80,"9d","11d"],
    [85,"9d+2","11d+2"],
    [90,"10d","12d"],
    [95,"10d+2","12d+2"],
    [100,"11d","13d"]
];

export const niveisCarga = ['Sem carga', 'Leve', 'Média', 'Pesada', 'Muito pesada', 'Sobrecarregado'];
export const chances = [0, 0, 0, 1, 4, 10, 20, 35, 56, 81, 108, 135, 160, 181, 196, 206, 212];

export function fichaVazia() {
    return {
        ...Object.fromEntries(Object.values(campos).flat().map(([chave, , , padrao]) => [chave, padrao])),
        notas: '', pericias: [], tracos: [], itens: []
    };
}

export function nivelRelativo(pericia) {
    const pontos = pericia.pontos;
    if (!pontos) return pericia.padrao ?? null;
    const aumento = pontos < 4 ? Number(pontos >= 2) : Math.floor(pontos / 4) + 1;
    return dificuldades[pericia.dificuldade] + aumento;
}

export function calcular(ficha) {
    const { st, dx, iq, ht, unidade } = ficha;
    const pv = st + ficha.pv_extra;
    const pf = ht + ficha.pf_extra;
    const vontade = iq + ficha.vont_extra;
    const percepcao = iq + ficha.per_extra;
    const valores = { ST: st, DX: dx, IQ: iq, HT: ht, Vont: vontade, Per: percepcao };
    const pericias = ficha.pericias.map(p => {
        const relativo = nivelRelativo(p);
        const nh = relativo == null ? null : valores[p.atributo] + relativo + p.mod;
        const chance = nh == null ? null : chances[Math.max(0, Math.min(16, nh))] / 216;
        return { ...p, relativo, nh, chance };
    });

    const velocidade = (dx + ht) / 4 + ficha.vel_extra;
    const movimento = Math.max(0, Math.floor(velocidade) + ficha.mov_extra);
    const stCarga = st + ficha.st_carga;
    const stGolpe = st + ficha.st_golpe;
    const cargaBasica = Math.max(0, stCarga) ** 2 / (unidade === 'lb' ? 5 : 10);
    const pesoCarregado = ficha.itens.reduce((soma, item) => soma + (item.carregado ? item.peso * item.quantidade : 0), 0);
    const custoEquipamento = ficha.itens.reduce((soma, item) => soma + item.custo * item.quantidade, 0);
    const nivel = [1, 2, 3, 6, 10].findIndex(multiplo => pesoCarregado <= cargaBasica * multiplo + 1e-9);
    const carga = nivel < 0 ? 5 : nivel;
    const rd = ficha.rd + ficha.itens.reduce((soma, item) => soma + (item.usar_rd ? item.rd : 0), 0);
    const pontosAtributos = (st + ht - 20) * 10 + (dx + iq - 20) * 20 + ficha.custo_extra;
    const gastos = [...ficha.pericias, ...ficha.tracos].reduce((soma, linha) => soma + linha.pontos, pontosAtributos);

    function defesa(chave, modificador) {
        const nh = pericias.find(p => p[chave])?.nh;
        return nh == null ? null : Math.floor(nh / 2) + 3 + modificador + ficha.bd;
    }
    const dano = stGolpe >= 1 && stGolpe <= 100 ? danos.findLast(l => l[0] <= stGolpe) : null;
    return {
        pv, pf, pv_atual: pv - ficha.pv_perdidos, pf_atual: pf - ficha.pf_perdidos,
        vontade, percepcao, velocidade, movimento, st_carga: stCarga, st_golpe: stGolpe,
        carga_basica: cargaBasica, peso_carregado: pesoCarregado, carga,
        movimento_carga: carga === 5 ? 0 : Math.max(1, Math.floor(movimento * (5 - carga) / 5)) * Number(movimento > 0),
        esquiva: carga === 5 ? null : Math.floor(velocidade) + 3 - carga + ficha.mod_esquiva + ficha.bd,
        aparar: defesa('aparar', ficha.mod_aparar), bloqueio: defesa('bloqueio', ficha.mod_bloqueio),
        rd, gdp: dano?.[1] ?? null, geb: dano?.[2] ?? null,
        pontos_gastos: gastos, pontos_restantes: ficha.pontos - gastos, custo_equipamento: custoEquipamento, pericias
    };
}
