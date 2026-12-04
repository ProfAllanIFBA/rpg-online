import { mostrarOficina } from './rpg9-oficina.js?v=1';
import { abrirCarta, abrirFicha, mostrarCartas, mostrarFichas, editarFicha, abrirRegrasFormacao } from './rpg9-fichas.js?v=36';
import { mostrarJogadas, criarTeste, resumirTeste, dadosAvulsos, usarCartaDoNpc } from './rpg9-jogadas.js?v=35';
import { mostrarTurnosRpg9, textoComEfeitos } from './rpg9-efeitos.js?v=9';
import { painelCartasEmJogo } from './rpg9-em-jogo.js?v=9';
import { grupo, no, botao, textoVazio } from './rpg9-ui.js?v=7';

import { editarCena, menuCenas, gerenciarCenas, painelResolucao, gestaoAcoes } from './rpg9-aventura.js?v=20';

import { catalogoTestesDirecionados, testesNoChat } from './rpg9-testes-direcionados.js?v=11';

import { mostrarDefesas } from './rpg9-defesas.js?v=13';

function pendenciasNoChat(mesa, destino, consulta) {
    if (!destino.firstElementChild) destino.append(no('section'), no('section'));
    const [testes, defesas] = destino.children;
    testesNoChat(mesa,testes,consulta);
    mostrarDefesas(mesa,defesas,consulta);
    destino.hidden = testes.hidden && defesas.hidden;
}

export const sistema = {
    testesNoChat: pendenciasNoChat, usarCartaDoNpc,
    editarCena,
    cadastrarNpcNaCena: mesa => editarFicha(mesa, { tipo: 'npc', incluirNaCena: mesa.cenaId }),
    menuCenas, gerenciarCenas, painelResolucao, gestaoAcoes,
    abas: [['Fichas', mostrarFichas], ['Cartas', mostrarCartas], ['Oficina', mostrarOficina]],
    jogadas: mostrarJogadas, dados: dadosAvulsos, tarefas: tarefasRpg9,
    turnos: mostrarTurnosRpg9, cartasEmJogo: painelCartasEmJogo,
    consultarCarta: abrirCarta, abrirMao: abrirFicha, textoNoChat: textoComEfeitos,
    regrasFormacao: abrirRegrasFormacao,
    editar: (mesa, ficha) => abrirFicha(mesa, ficha.id)
};

function tarefasRpg9(mesa, painel) {
    const tarefas = (mesa.estado.tarefas ?? []).filter(t => !t.teste_direcionado);
    painel.append(catalogoTestesDirecionados(mesa));
    painel.append(grupo('rpg9-linha', no('h3', 'Tarefas da campanha'),
        grupo('rpg9-acoes', botao('Preparar tarefa', () => criarTeste(mesa, { preparar: true })),
            botao('Criar teste manual', () => criarTeste(mesa)))));
    if (!tarefas.length) painel.append(textoVazio('As tarefas que você preparar podem ser abertas em qualquer sessão.'));
    for (const tarefa of tarefas) {
        painel.append(grupo('rpg9-bloco',
            grupo('rpg9-linha', no('h4', tarefa.titulo),
                botao('Usar tarefa', () => criarTeste(mesa, { base: tarefa }))),
            no('small', resumirTeste(tarefa))));
    }
}
