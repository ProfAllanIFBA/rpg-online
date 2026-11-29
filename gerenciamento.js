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
