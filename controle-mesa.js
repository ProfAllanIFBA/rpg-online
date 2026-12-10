// RPG Online - controles de chat, dados e turno.
let estadoControle = [];
let alterandoControle = false;

const rotulosModo = {livre:'Livre', bloqueado:'Bloqueado', individual:'Individual'};

function permissaoAcao(tipo) {
    const eu = estadoControle.find(p => p.sou_eu);
    if (!conectado || saindoDaMesa || !eu) return false;
    if (eu.papel === 'mestre') return true;
    const modo = eu[tipo + '_modo'];
    return modo === 'livre' || (modo === 'individual' && eu[tipo + '_autorizado']);
}

function atualizarDisponibilidade() {
    const chat = permissaoAcao('chat') && !chatEmConsulta;
    const dado = permissaoAcao('dado') && !chatEmConsulta;
    el('mensagem').disabled = !chat;
    el('botaoEnviar').disabled = !chat || enviando;
    atualizarControleChat();
    for (const campo of document.querySelectorAll('#painelDadosGenericos button, #quantidadeDados, #facesEspecial, #bonusDados')) {
        campo.disabled = !dado;
    }
    for (const campo of el('painelControle').querySelectorAll('select, input, button')) {
        campo.disabled = !conectado || saindoDaMesa || alterandoControle;
    }
}

async function alterarControle(funcao, parametros) {
    if (!conectado || saindoDaMesa || alterandoControle) return;
    alterandoControle = true;
    atualizarDisponibilidade();
    try {
        const {data, error} = await banco.rpc(funcao, {p_sala: sala, ...parametros});
        if (error) throw error;
        if (data !== true) throw new Error('Alteração não confirmada.');
        await sincronizarParticipantes();
    } catch (erro) {
        alert('Erro: ' + erro.message);
    } finally {
        alterandoControle = false;
        renderizarControle(estadoControle);
    }
}

async function abrirRodizio(botao) {
    await campanhaAtual.executar(botao, async () => {
        const opcoes = await campanhaAtual.rpc('mesa_rodizio_opcoes');
        if (!opcoes.length) {
            const texto = document.createElement('p');
            texto.textContent = 'O rodízio precisa de outro integrante com conta cadastrada.';
            campanhaAtual.abrirDialogo('Passar a vez de mestre', texto);
            return;
        }

        const campo = document.createElement('label');
        campo.className = 'rpg9-campo';
        campo.textContent = 'Quem vai mestrar';
        const seletor = document.createElement('select');
        seletor.setAttribute('aria-label', 'Quem vai mestrar');
        seletor.required = true;
        seletor.add(new Option('Escolha um integrante', ''));
        for (const pessoa of opcoes) seletor.add(new Option(pessoa.nome, pessoa.id));
        campo.append(seletor);

        const aviso = document.createElement('p');
        aviso.textContent = 'A pessoa escolhida assume todos os controles da sala. Você continua como jogador. O novo mestre pode passar a vez de volta.';
        campanhaAtual.abrirFormulario('Passar a vez de mestre', [campo,aviso], 'Confirmar rodízio', async () => {
            await campanhaAtual.rpc('mesa_passar_mestria', { p_destino:seletor.value });
            await sincronizarParticipantes();
        });
    });
}

function renderizarControle(participantes) {
    estadoControle = participantes;
    const painel = el('painelControle');
    painel.replaceChildren();
    const eu = participantes.find(p => p.sou_eu);
    if (!eu) {
        painel.textContent = 'Aguardando permissões da mesa...';
        atualizarDisponibilidade();
        return;
    }
    const mestre = eu.papel === 'mestre';
    const titulo = document.createElement('h2');
    titulo.textContent = mestre ? 'Controle da mesa' : 'Estado da mesa';
    titulo.style.fontSize = '18px';
    painel.append(titulo);
    if (mestre && modoRpg9) {
        const regras = document.createElement('button');
        regras.type = 'button';
        regras.textContent = 'Regras de formação';
        regras.addEventListener('click', () => campanhaAtual?.sistema.regrasFormacao?.(campanhaAtual));
        const dado = document.createElement('button');
        dado.type = 'button';
        dado.textContent = 'Dado fundamental';
        dado.addEventListener('click', () => campanhaAtual?.sistema.regrasDado?.(campanhaAtual));
        painel.append(regras, dado);
    }
    const acoes = [['chat', 'Chat'], ['dado', modoRpg9 ? 'Rolagens do RPG 9' : 'Dados']];
    for (const [tipo, rotulo] of acoes) {
        const modo = eu[tipo + '_modo'];
        const linha = document.createElement('div');
        linha.className = 'linha-controle';
        const texto = document.createElement('span');
        texto.textContent = rotulo + ': ' + (mestre ? rotulosModo[modo] : (permissaoAcao(tipo) ? 'Liberado' : 'Bloqueado'));
        texto.style.color = mestre || permissaoAcao(tipo) ? '#4ade80' : '#ff8888';
        linha.append(texto);
        if (mestre) {
            const seletor = document.createElement('select');
            seletor.setAttribute('aria-label','Modo de ' + rotulo);
            for (const [valor, nome] of Object.entries(rotulosModo)) {
                const opcao = document.createElement('option');
                opcao.value = valor;
                opcao.textContent = nome;
                seletor.append(opcao);
            }
            seletor.value = modo;
            seletor.addEventListener('change', () => alterarControle('configurar_mesa', {p_acao:tipo,p_modo:seletor.value}));
            linha.append(seletor);
        }
        painel.append(linha);
    }
    if (mestre) {
        const jogadores = participantes.filter(p => p.papel !== 'mestre');
        if (campanhaAtual && !mesaComoVisitante && jogadores.length) {
            const botao = document.createElement('button');
            botao.type = 'button';
            botao.textContent = 'Passar a vez de mestre';
            botao.addEventListener('click', () => abrirRodizio(botao));
            painel.append(botao);
        }
        if (eu.chat_modo === 'individual' || eu.dado_modo === 'individual') {
            const tituloIndividual = document.createElement('p');
            tituloIndividual.textContent = 'Autorizações individuais';
            tituloIndividual.style.fontWeight = 'bold';
            painel.append(tituloIndividual);
            for (const pessoa of jogadores) {
                const linha = document.createElement('div');
                linha.className = 'linha-controle';
                const nome = document.createElement('span');
                nome.textContent = pessoa.nome;
                linha.append(nome);
                for (const [tipo, rotulo] of acoes) {
                    if (eu[tipo + '_modo'] !== 'individual') continue;
                    const label = document.createElement('label');
                    const campo = document.createElement('input');
                    campo.type = 'checkbox';
                    campo.checked = pessoa[tipo + '_autorizado'];
                    campo.setAttribute('aria-label',rotulo + ': ' + pessoa.nome);
                    campo.addEventListener('change', () => alterarControle('autorizar_jogador',{p_nome:pessoa.nome,p_acao:tipo,p_liberado:campo.checked}));
                    label.append(campo,document.createTextNode(' ' + rotulo));
                    linha.append(label);
                }
                painel.append(linha);
            }
        }
    }
    atualizarDisponibilidade();
}
document.addEventListener('DOMContentLoaded', atualizarDisponibilidade);
