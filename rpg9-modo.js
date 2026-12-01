import { abrirCarta, mostrarCartas, mostrarFichas, editarFicha, abrirRegrasFormacao } from './rpg9-fichas.js?v=17';
import { mostrarJogadas, criarTeste, resumirTeste, dadosAvulsos } from './rpg9-jogadas.js?v=18';
import { mostrarTurnosRpg9, textoComEfeitos } from './rpg9-efeitos.js?v=2';
import { painelCartasEmJogo } from './rpg9-em-jogo.js?v=2';
import { grupo, no, botao, textoVazio } from './rpg9-ui.js?v=2';

import { menuCenas, gerenciarCenas, painelResolucao, gestaoAcoes } from './rpg9-aventura.js?v=3';

export const sistema = {
    menuCenas, gerenciarCenas, painelResolucao, gestaoAcoes,
    abas: [['Fichas', mostrarFichas], ['Cartas', mostrarCartas]],
    jogadas: mostrarJogadas, dados: dadosAvulsos, tarefas: tarefasRpg9,
    turnos: mostrarTurnosRpg9, cartasEmJogo: painelCartasEmJogo,
    consultarCarta: abrirCarta, textoNoChat: textoComEfeitos,
    regrasFormacao: abrirRegrasFormacao,
    editar: (mesa, ficha) => editarFicha(mesa, { ficha })
};

function tarefasRpg9(mesa, painel) {
    const { tarefas = [] } = mesa.estado;
    painel.append(grupo('rpg9-linha', no('h3', 'Tarefas da campanha'),
        grupo('rpg9-acoes', botao('Preparar tarefa', () => criarTeste(mesa, { preparar: true })),
            botao('Criar teste na hora', () => criarTeste(mesa)))));
    if (!tarefas.length) painel.append(textoVazio('As tarefas que você preparar podem ser abertas em qualquer sessão.'));
    for (const tarefa of tarefas) {
        painel.append(grupo('rpg9-bloco',
            grupo('rpg9-linha', no('h4', tarefa.titulo),
                botao('Usar tarefa', () => criarTeste(mesa, { base: tarefa }))),
            no('small', resumirTeste(tarefa))));
    }
}
