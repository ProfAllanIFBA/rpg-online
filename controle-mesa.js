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
    const dado = permissaoAcao('dado');
    el('mensagem').disabled = !chat;
    el('botaoEnviar').disabled = !chat || enviando;
    for (const campo of document.querySelectorAll('#painelDadosGenericos button, #quantidadeDados, #facesEspecial')) {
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
    const atual = participantes.find(p => p.turno);
    const titulo = document.createElement('h2');
    titulo.textContent = mestre ? 'Controle da mesa' : 'Estado da mesa';
    titulo.style.fontSize = '18px';
    painel.append(titulo);
    const turno = document.createElement('p');
    turno.textContent = atual ? 'Turno: ' + atual.nome : 'Turno livre';
    turno.style.color = '#d4af37';
    turno.setAttribute('aria-live','polite');
    if (!modoRpg9) painel.append(turno);
    const acoes = [['chat', 'Chat'], ['dado', modoRpg9 ? 'D10 avulso e dano' : 'Dados']];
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
    if (mestre && !modoRpg9) {
        const seletor = document.createElement('select');
        seletor.setAttribute('aria-label','Definir turno');
        const livre = document.createElement('option');
        livre.value = '';
        livre.textContent = 'Sem turno definido';
        seletor.append(livre);
        for (const pessoa of participantes) {
            const opcao = document.createElement('option');
            opcao.value = pessoa.nome;
            opcao.textContent = pessoa.nome;
            seletor.append(opcao);
        }
        seletor.value = atual ? atual.nome : '';
        seletor.addEventListener('change',() => alterarControle('definir_turno',{p_nome:seletor.value || null}));
        const linha = document.createElement('div');
        linha.className = 'linha-controle';
        linha.append(document.createTextNode('Definir turno:'),seletor);
        painel.append(linha);
        const nota = document.createElement('small');
        nota.textContent = 'O turno é indicativo; não altera as permissões de chat ou dados.';
        painel.append(nota);
    }
    atualizarDisponibilidade();
}
document.addEventListener('DOMContentLoaded', atualizarDisponibilidade);
