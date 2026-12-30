// =============================================
// RPG ONLINE - PRESENCA EM TEMPO REAL
// =============================================

let canalPresenca = null;
let presencaDisponivel = false;
let participantesOnline = new Set();

// =============================================
// ATUALIZACAO DOS INDICADORES
// =============================================

function atualizarIndicadoresPresenca() {

    const linhas = document.querySelectorAll(
        '#listaParticipantes .participante'
    );

    let quantidadeOnline = 0;

    for (const linha of linhas) {

        const nome = linha.dataset.nome;

        const online = participantesOnline.has(nome);

        let indicador = linha.querySelector(
            '.indicador-presenca'
        );

        if (!indicador) {

            indicador = document.createElement('div');

            indicador.className = 'indicador-presenca';

            linha.querySelector(
                '.dados-participante'
            ).appendChild(indicador);
        }

        indicador.style.fontSize = '12px';
        indicador.style.marginTop = '5px';

        if (!presencaDisponivel) {

            indicador.textContent = '● Indisponível';
            indicador.style.color = '#888888';

        } else if (online) {

            indicador.textContent = '● Online';
            indicador.style.color = '#4ade80';

            quantidadeOnline++;

        } else {

            indicador.textContent = '● Offline';
            indicador.style.color = '#888888';
        }
    }

    const contador = document.getElementById(
        'contadorOnline'
    );

    if (contador) {

        contador.textContent = presencaDisponivel
            ? quantidadeOnline + ' online de ' +
              linhas.length + ' cadastrados'
            : 'Presença indisponível';

        contador.style.color = presencaDisponivel
            ? '#4ade80'
            : '#888888';
    }
}

// =============================================
// SINCRONIZACAO
// =============================================

function sincronizarPresenca() {

    const estado = canalPresenca.presenceState();

    const anteriores = participantesOnline;

    participantesOnline = new Set();

    for (const conexoes of Object.values(estado)) {

        for (const pessoa of conexoes) {

            if (typeof pessoa.nome === 'string') {

                participantesOnline.add(pessoa.nome);
            }
        }
    }

    presencaDisponivel = true;

    atualizarIndicadoresPresenca();

    // Identifica os participantes ja cadastrados
    // na barra lateral.

    const cadastrados = new Set(
        Array.from(
            document.querySelectorAll(
                '#listaParticipantes .participante'
            ),
            linha => linha.dataset.nome
        )
    );

    // Verifica se entrou um participante novo.

    const novoParticipante =
        [...participantesOnline].some(
            nome =>
                !cadastrados.has(nome) &&
                !anteriores.has(nome)
        );

    // Atualiza a lista somente quando necessario.

    if (novoParticipante) {

        setTimeout(() => {

            carregarParticipantes();

        }, 500);
    }
}


// =============================================
// INICIALIZACAO
// =============================================

async function iniciarPresenca(nomeJogador) {

    if (canalPresenca) return;

    canalPresenca = banco.channel(
        'mesa-' + sala,
        {
            config: {
                private: true,
                presence: {
                    enabled: true
                }
            }
        }
    );

    let jaAssinou = false;
    canalPresenca
        .on(
            'presence',
            { event: 'sync' },
            sincronizarPresenca
        )
        .on(
            'broadcast',
            { event: 'participantes_alterados' },
            sincronizarParticipantes
        )
        .on(
            'broadcast',
            { event: 'rpg9_alterado' },
            () => {
                campanhaAtual?.atualizar();
                campanhaAtual?.atividades?.notificar('comercio');
            }
        )
        .on(
            'broadcast',
            { event: 'chat_alterado' },
            ({ payload }) => receberMudancaChat(payload)
        )
        .on(
            'broadcast',
            { event: 'rpg9_cena_alterada' },
            ({ payload }) => campanhaAtual?.cena.receber(payload)
        )
        .on(
            'broadcast',
            { event: 'rpg9_diario_alterado' },
            () => {
                campanhaAtual?.diario?.atualizar();
                campanhaAtual?.atividades?.notificar('diario');
            }
        )
        .on(
            'broadcast',
            { event: 'rpg9_mapa_mundi_alterado' },
            () => campanhaAtual?.mapaMundi?.atualizar()
        )
        .subscribe(async estado => {

            if (estado === 'SUBSCRIBED') {

                if (jaAssinou && conectado && !saindoDaMesa) reiniciarHistorico();
                jaAssinou = true;
                await sincronizarParticipantes();
                campanhaAtual?.cena.carregar(true);
                campanhaAtual?.diario?.atualizar();
                campanhaAtual?.mapaMundi?.atualizar();
                campanhaAtual?.atividades?.notificar('diario');
                campanhaAtual?.atividades?.notificar('comercio');
            
                if (saindoDaMesa) return;
            
                try {

                    const resultado =
                        await canalPresenca.track({
                            nome: nomeJogador
                        });

                    if (resultado !== 'ok') {

                        throw new Error(resultado);
                    }

                } catch (erro) {

                    presencaDisponivel = false;

                    atualizarIndicadoresPresenca();

                    console.error(
                        'Erro na presença:',
                        erro
                    );
                }

            } else {

                presencaDisponivel = false;

                participantesOnline.clear();

                atualizarIndicadoresPresenca();
            }
        });
}
