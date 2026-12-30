import { abrirHistorico } from './rpg9-historico.js?v=3';
import { AcoesMapa } from './rpg9-acoes-mapa.js?v=2';
import { abrirMesaFisica } from './rpg9-fisico.js?v=2';
import { abrirSimulador } from './rpg9-simulador.js?v=1';
import { limitesFaixas } from './rpg9-simulador-motor.js?v=1';
import { abrirConjuntos } from './rpg9-conjuntos.js?v=3';
import { abrirFluxos } from './rpg9-fluxos.js?v=2';
import { abrirMundo } from './rpg9-mundo.js?v=1';
import { abrirAcampamento } from './rpg9-acampamento.js?v=3';
import { Atividades } from './rpg9-atividades.js?v=2';
import { abrirComercio } from './rpg9-comercio.js?v=5';
import { abrirReputacao } from './rpg9-reputacao.js?v=1';
import { montarElementos, revisaoElemental } from './rpg9-elementos.js?v=2';
import { FeedbackRpg9 } from './rpg9-feedback.js?v=23';
import { PreferenciasRpg9 } from './rpg9-preferencias.js?v=1';
import { atualizarBarra } from './rpg9-combate.js?v=24';
import { dadosDaCarta, miniaturaCarta, atualizarCartaDeJogo, fecharCartaDeJogo } from './rpg9-cartas-jogo.js?v=28';
import { mensagemDeJogo } from './rpg9-resistencia.js?v=20';
import { objetosDaCena } from './rpg9-objetos.js?v=10';
import { painelNpcs } from './rpg9-npcs.js?v=4';
import { mostrarOficina } from './rpg9-oficina.js?v=3';
import { cartasPermanentes, abrirFichaDeJogo, atualizarFichaDeJogo, fecharFichaDeJogo, respostasDaBarra, opcoesDoAvatar } from './rpg9-ficha-jogo.js?v=39';
import { abrirBibliotecaPersonagens, regrasDaCarta, visualDaCarta, abrirCarta, abrirFicha, mostrarCartas, mostrarFichas, editarFicha, abrirRegrasFormacao } from './rpg9-fichas.js?v=57';
import { mostrarJogadas, criarTeste, resumirTeste, dadosAvulsos, personagensDaCena } from './rpg9-jogadas.js?v=55';
import { criarEfeito, mostrarTurnosRpg9 } from './rpg9-efeitos.js?v=15';
import { painelCartasEmJogo } from './rpg9-em-jogo.js?v=16';
import { proporImproviso } from './rpg9-improvisacao.js?v=3';
import { grupo, no, botao, campo, entrada, textoVazio, seletor } from './rpg9-ui.js?v=8';

import { editarCena, menuCenas, gerenciarCenas, painelResolucao, gestaoAcoes } from './rpg9-aventura.js?v=29';

import { catalogoTestesDirecionados, testesNoChat } from './rpg9-testes-direcionados.js?v=22';

import { mostrarDefesas } from './rpg9-defesas.js?v=23';

function pendenciasNoChat(mesa, destino, consulta) {
    if (destino === mesa.testesChat && mesa.interfaceCena && mesa.abas[mesa.aba][0] === 'Cena') {
        return mesa.interfaceCena.acoesMapa.fila.respostas(destino, consulta);
    }
    if (destino.classList.contains('fila-mapa')) {
        destino.replaceChildren();
        destino.classList.remove('fila-mapa');
    }
    if (!destino.firstElementChild) destino.append(no('section'), no('section'), no('section'));
    const [testes, defesas, investigacoes] = destino.children;
    testesNoChat(mesa,testes,consulta);
    mostrarDefesas(mesa,defesas,consulta);
    if (mesa.cena.segredos) mesa.cena.segredos.noChat(investigacoes, consulta);
    else investigacoes.hidden = true;
    destino.hidden = testes.hidden && defesas.hidden && investigacoes.hidden;
}


export const sistema = {
    AcoesMapa,
    criarPreferencias: usuario => new PreferenciasRpg9(usuario),
    criarFeedback: (mesa, chat) => new FeedbackRpg9(mesa, chat),
    Atividades, abrirMesaFisica, abrirBibliotecaPersonagens, abrirConjuntos, abrirSimulador, abrirFluxos, abrirMundo, abrirAcampamento, abrirComercio, abrirReputacao, montarElementos, revisaoElemental, atualizarBarra, painelNpcs, objetosDaCena, aplicarEfeito: criarEfeito, regrasDaCarta, visualDaCarta,
    dadosDaCarta, miniaturaCarta, atualizarCartaDeJogo, fecharCartaDeJogo,
    cartasPermanentes, abrirFichaDeJogo, atualizarFichaDeJogo, fecharFichaDeJogo, respostasDaBarra, opcoesDoAvatar, personagensDaCena,
    testesNoChat: pendenciasNoChat,
    editarCena,
    cadastrarNpcNaCena: mesa => editarFicha(mesa, { tipo: 'npc', incluirNaCena: mesa.cenaId }),
    menuCenas, gerenciarCenas, painelResolucao, gestaoAcoes,
    abas: [['Fichas', mostrarFichas], ['Cartas', mesa => {
        const painel=mostrarCartas(mesa);
        if(mesa.estado.mestre) painel.prepend(botao('Mesa física e digital',()=>abrirMesaFisica(mesa)),botao('Conjuntos e expansões', b=>mesa.executar(b,()=>abrirConjuntos(mesa))));
        return painel;
    }], ['Oficina', mostrarOficina]],
    jogadas: mostrarJogadas, dados: dadosAvulsos, tarefas: tarefasRpg9,
    turnos: mostrarTurnosRpg9, cartasEmJogo: painelCartasEmJogo,
    arbitragemChat(m,linha,item) {
        if(!m.estado.mestre||m.estado.modo!=='rpg9'||m.estado.pode_agir_cena===false) return;
        const dado=item.tipo==='dado';
        const b=botao(dado?'Rever':'Arbitrar',()=>{
            if(dado) return abrirHistorico(m,'',{evento:item.id});
            const pessoas=m.estado.fichas.filter(f=>f.na_cena&&f.tipo!=='modelo');
            const ficha=seletor(pessoas.map(f=>[f.id,f.nome]),m.barraCombate?.dataset.ficha);
            if(!ficha.value) ficha.selectedIndex=0;
            const acoes=grupo('rpg9-acoes',botao('Histórico',()=>abrirHistorico(m,ficha.value)));
            if(pessoas.length) acoes.prepend(
                botao('Intervir como mestre',()=>m.sistema.abrirFichaDeJogo(m,ficha.value,'intervencao')),
                botao('Improvisar',()=>proporImproviso(m,ficha.value,null,null,null,null,item.conteudo)));
            m.abrirDialogo('Arbitrar na Cena',grupo('rpg9-pilha',no('p',item.conteudo),campo('Personagem',ficha),acoes));
        },'u08-chat');
        b.title=dado?'Conferir histórico e corrigir consequências':'Intervir a partir desta mensagem';
        linha.append(b);
    },
    consultarCarta: abrirCarta, abrirMao: abrirFicha, textoNoChat: mensagemDeJogo,
    regrasFormacao: abrirRegrasFormacao, regrasDado: abrirRegrasDado,
    editar: (mesa, ficha) => abrirFicha(mesa, ficha.id)
};

function abrirRegrasDado(mesa) {
    if (!mesa.estado.mestre) return;
    const faces = entrada('number', mesa.estado.faces_dado ?? 20, { min: 3, max: 9999, step: 1, required: true });
    const previa = no('ul');
    previa.setAttribute('aria-live', 'polite');
    const porcentagem = new Intl.NumberFormat('pt-BR', { style: 'percent', maximumFractionDigits: 2 });
    function atualizarFaixas() {
        if (!faces.validity.valid) {
            previa.replaceChildren(no('li', 'Informe um inteiro entre 3 e 9.999.'));
            return;
        }
        const x = faces.valueAsNumber;
        const limites = limitesFaixas(x);
        previa.replaceChildren(...['I', 'II', 'III'].map((faixa, i) => {
            const inicio = limites[i]+1;
            const fim = limites[i+1];
            const quantidade = fim-limites[i];
            const intervalo = inicio === fim ? inicio : inicio + '–' + fim;
            return no('li', faixa + ' · ' + intervalo + ' · ' + quantidade + '/' + x + ' (' + porcentagem.format(quantidade/x) + ')');
        }));
    }
    faces.addEventListener('input', atualizarFaixas);
    atualizarFaixas();
    mesa.abrirFormulario('Dado fundamental do RPG 9', [
        campo('Número de faces', faces, 'O padrão é 20. A mudança vale para novas ações e testes em todas as cenas desta mesa.'),
        no('p', '1d usa o resultado natural. 1d* converte o resultado pela faixa da carta.'),
        no('strong', 'Faixas de 1d* sem modificadores'), previa
    ], 'Salvar dado', () => mesa.operar('regras_dado', { faces_dado: faces.valueAsNumber }));
}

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

