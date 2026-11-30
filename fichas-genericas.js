import { botao, campo, entrada, grupo, no, seletor, textoVazio } from './rpg9-ui.js?v=2';
import { fotoDaFicha } from './rpg9-midia.js?v=2';
import { abrirPastaExcel, biblioteca } from './gurps/excel.js?v=4';

const modelo = new URL('./modelo-generico.xlsx?v=1', import.meta.url).href;
const formato = 'RPG Online | Ficha genérica | 1';
const mime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

async function exportar(ficha) {
    const [Excel, resposta] = await Promise.all([biblioteca(), fetch(modelo)]);
    if (!resposta.ok) throw new Error('O modelo da ficha genérica não carregou.');
    const pasta = new Excel.Workbook();
    await pasta.xlsx.load(await resposta.arrayBuffer());
    const folha = pasta.getWorksheet('Ficha');
    folha.getCell('A5').value = ficha.nome;
    folha.getCell('A8').value = ficha.notas;
    const link = no('a');
    link.href = URL.createObjectURL(new Blob([await pasta.xlsx.writeBuffer()], { type: mime }));
    link.download = (ficha.nome.replace(/[^\p{L}\p{N} _-]/gu, '').trim() || 'Personagem') + ' - ficha genérica.xlsx';
    document.body.append(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(link.href), 1500);
}

function importar(mesa, ficha, dono) {
    const arquivo = entrada('file', '', { accept: '.xlsx', required: true });
    const form = no('form', null, 'rpg9-pilha');
    const ler = no('button','Revisar ficha');
    ler.type = 'submit';
    form.append(campo('Arquivo Excel da ficha genérica', arquivo), ler);
    form.addEventListener('submit', e => {
        e.preventDefault();
        mesa.executar(ler, async () => {
            const wb = await abrirPastaExcel(arquivo.files[0], true);
            const aba = wb.getWorksheet('Ficha');
            if (aba?.getCell('A1').value !== formato) throw new Error('Use o modelo Excel da mesa genérica.');
            const texto = (celula, limite) => {
                const valor = aba.getCell(celula).value;
                if (valor == null) return '';
                if (typeof valor !== 'string' || valor.length > limite) throw new Error('Confira o texto em ' + celula + ' do modelo.');
                return valor;
            };
            editarFicha(mesa, ficha, dono, { nome: texto('A5', 80), notas: texto('A8', 16000) });
        });
    });
    mesa.abrirDialogo('Importar ficha genérica', form);
}

export function editarFicha(mesa, ficha, dono = mesa.estado.eu, importada) {
    const origem = importada ?? ficha;
    const nome = entrada('text', origem?.nome, { required: true, maxLength:80 });
    const notas = entrada('textarea', origem?.notas, { rows:10, maxLength:16000 });
    const id = ficha?.id ?? crypto.randomUUID();
    const campos = [campo('Nome do personagem', nome), campo('Ficha e anotações', notas)];
    let controle;
    if (mesa.estado.mestre && !ficha) {
        controle = seletor([['','NPC do mestre'], ...mesa.estado.jogadores.map(j => [j.id,j.nome])], dono ?? '');
        campos.unshift(campo('Quem controla', controle));
    }
    mesa.abrirFormulario(ficha ? 'Editar ' + ficha.nome : 'Nova ficha', campos, 'Salvar ficha', () =>
        mesa.operar('ficha', { id, revisao:ficha?.revisao, dono_id:ficha ? ficha.dono_id : controle ? controle.value || null : dono,
            nome:nome.value.trim(), notas:notas.value }));
}

export function mostrarFichas(mesa) {
    const { mestre, fichas, eu } = mesa.estado;
    const link = no('a','Baixar modelo Excel','rpg9-link');
    link.href = modelo;
    link.download = 'Modelo de ficha genérica.xlsx';
    const painel = grupo('rpg9-pilha', grupo('rpg9-acoes',
        botao('Criar personagem', () => editarFicha(mesa)), botao('Importar Excel', () => importar(mesa, null, eu)), link));
    const grupos = mestre ? [[false,'Personagens dos jogadores'],[true,'NPCs']] : [[false,'Meus personagens']];
    for (const [npc, rotulo] of grupos) {
        const titulo = grupo('rpg9-linha', no('h3', rotulo));
        if (npc) titulo.append(botao('Criar NPC', () => editarFicha(mesa, null, null)));
        painel.append(titulo);
        const grupoFichas = fichas.filter(f => (f.dono_id === null) === npc);
        if (!grupoFichas.length) painel.append(textoVazio(npc ? 'Nenhum NPC cadastrado.' : 'Nenhum personagem cadastrado.'));
        for (const f of grupoFichas) {
            const card = grupo('rpg9-bloco', grupo('rpg9-linha', no('h4',f.nome), no('small',npc ? 'NPC' : mesa.nomeJogador(f.dono_id))),
                grupo('rpg9-acoes', botao('Editar ficha', () => editarFicha(mesa,f)),
                    botao('Avatar', () => mesa.abrirDialogo(f.nome, fotoDaFicha(mesa,f,true))),
                    botao('Exportar Excel', b => mesa.executar(b, () => exportar(f))),
                    botao('Importar para esta ficha', () => importar(mesa,f,f.dono_id))));
            card.addEventListener('dblclick', e => { if (!e.target.closest('button')) mesa.abrirFicha(f.id); });
            painel.append(card);
        }
    }
    return painel;
}

export function criarPino(mesa) {
    const id = crypto.randomUUID();
    const nome = entrada('text', '', { required:true, maxLength:80 });
    const dono = seletor([['','NPC do mestre'], ...mesa.estado.jogadores.map(j => [j.id,j.nome])], '');
    mesa.abrirFormulario('Novo pino', [campo('Nome do pino',nome), campo('Quem controla',dono)], 'Colocar na cena', async () => {
        await mesa.rpc('mesa_criar_pino', { p_id:id, p_nome:nome.value.trim(), p_dono:dono.value || null });
        await Promise.all([mesa.atualizar(), mesa.cena.carregar()]);
        mesa.informar('Pino criado. A ficha e o avatar estão na aba Fichas.');
    });
}
