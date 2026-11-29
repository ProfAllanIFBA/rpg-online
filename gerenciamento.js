// =============================================
// RPG ONLINE - GERENCIAMENTO DA MESA
// =============================================

let removendoParticipante = false;

// =============================================
// REMOCAO DE PARTICIPANTES
// =============================================

async function removerParticipante(nome) {

    if (!conectado || removendoParticipante) {

        return;
    }

    const confirmar = confirm(
        'Remover "' + nome + '" da sala?\n\n' +
        'O historico de mensagens e dados sera preservado.'
    );

    if (!confirmar) return;

    removendoParticipante = true;

    try {

        const { data, error } = await banco.rpc(
            'remover_participante',
            {
                p_sala: sala,
                p_nome: nome
            }
        );

        if (error) throw error;

        if (data !== true) {

            throw new Error(
                'Nao foi possivel remover o jogador.'
            );
        }

        await carregarParticipantes();

    } catch (erro) {

        alert('Erro: ' + erro.message);

    } finally {

        removendoParticipante = false;
    }
}

// =============================================
// BOTAO DE REMOCAO
// =============================================

function criarBotaoRemover(nome) {

    const botao = document.createElement('button');

    botao.type = 'button';

    botao.textContent = '✕';

    botao.title = 'Remover ' + nome;

    botao.setAttribute(
        'aria-label',
        'Remover ' + nome
    );

    botao.style.background = '#482828';
    botao.style.color = '#ff8888';
    botao.style.border = '1px solid #754040';
    botao.style.padding = '5px 8px';
    botao.style.fontSize = '13px';
    botao.style.flexShrink = '0';

    botao.addEventListener('click', () => {

        removerParticipante(nome);
    });

    return botao;
}

// =============================================
// SINCRONIZACAO DOS PARTICIPANTES
// =============================================

let sincronizandoParticipantes = false;
let sincronizacaoPendente = false;
let saindoDaMesa = false;

async function sincronizarParticipantes() {

    if (saindoDaMesa) return;

    sincronizacaoPendente = true;

    if (sincronizandoParticipantes) return;

    sincronizandoParticipantes = true;

    try {

        while (sincronizacaoPendente && !saindoDaMesa) {

            sincronizacaoPendente = false;

            const { data, error } = await banco.rpc(
                'eh_participante',
                { p_sala: sala }
            );

            if (error) throw error;

            if (data === false) {

                saindoDaMesa = true;
                conectado = false;

                sessionStorage.removeItem(
                    'rpg-sala-atual'
                );

                banco.removeAllChannels();

                alert(
                    'Voce nao pertence mais a esta sala.'
                );

                window.location.replace('salas.html');

                return;
            }

            // Aguarda uma eventual atualizacao em andamento.

            while (carregandoParticipantes) {

                await new Promise(
                    resolver => setTimeout(resolver, 100)
                );
            }

            await carregarParticipantes();
        }

    } catch (erro) {

        console.error(
            'Erro na sincronizacao:',
            erro
        );

    } finally {

        sincronizandoParticipantes = false;
    }
}
