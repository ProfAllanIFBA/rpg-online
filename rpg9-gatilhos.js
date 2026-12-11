import { botao, campo, entrada, grupo, no, seletor } from './rpg9-ui.js?v=8';
import { editorDesfecho, resumoDesfecho } from './rpg9-consequencias.js?v=10';

const eventos = {
    usar: 'Ao usar', acertar: 'Ao acertar', errar: 'Ao errar', defender: 'Ao defender com sucesso',
    receber_dano: 'Ao receber dano', avancar_turno: 'Ao avançar turno', natural: 'Ao obter resultado natural',
    equipar: 'Ao equipar', desequipar: 'Ao desequipar', vincular: 'Ao vincular o modelo', desvincular: 'Ao desvincular o modelo'
};
const transicoes = ['equipar', 'desequipar', 'vincular', 'desvincular'];
const escutas = { carta: 'A própria carta', portador: 'Qualquer ação do portador' };
const padrao = evento => ['natural','avancar_turno','receber_dano'].includes(evento) ? 'portador' : 'carta';
const escutaFixa = evento => transicoes.includes(evento) || ['avancar_turno','receber_dano'].includes(evento);

export function editorGatilhos(iniciais = [], tipo = 'comum', estado) {
    const estrutural = tipo === 'modelo' || tipo === 'habilidade';
    const escutaInicial = evento => tipo === 'modelo' && !transicoes.includes(evento) ||
        (tipo === 'habilidade' && evento === 'defender') ? 'portador' : padrao(evento);
    const painel = no('details', null, 'rpg9-categoria');
    const lista = grupo('rpg9-pilha');
    const regras = new Map();
    const opcoes = Object.entries(eventos).filter(([e]) => {
        if (['vincular','desvincular'].includes(e)) return estrutural;
        if (['equipar','desequipar'].includes(e)) return tipo === 'comum';
        return true;
    });
    function adicionar(item = {}) {
        const evento = seletor(opcoes,item.evento ?? 'usar');
        const escuta = seletor(Object.entries(escutas),item.escuta ?? (item.evento ? padrao(evento.value) : escutaInicial(evento.value)));
        const alvo = seletor([['portador','Portador'],['oponente','Oponente da ação']],item.alvo ?? 'portador');
        const natural = entrada('text',item.natural === 'maximo' ? 'máximo' : item.natural ?? 1);
        const detalhe = campo('Face natural (número ou “máximo”)',natural);
        const efeito = editorDesfecho('Efeito do gatilho',item.efeito,estado);
        const atualizar = () => {
            detalhe.hidden = natural.disabled = evento.value !== 'natural';
            alvo.disabled = transicoes.includes(evento.value) || evento.value === 'avancar_turno';
            if (alvo.disabled) alvo.value = 'portador';
            escuta.disabled = escutaFixa(evento.value);
        };
        evento.addEventListener('change',() => { escuta.value = escutaInicial(evento.value); atualizar(); });
        atualizar();
        const bloco = grupo('rpg9-bloco',campo('Evento',evento),campo('Ativar para',escuta),campo('Aplicar em',alvo),
            detalhe,efeito.painel,botao('Remover gatilho',() => { regras.delete(bloco); bloco.remove(); }));
        regras.set(bloco,previa => {
            const valor = natural.value.trim().toLowerCase();
            const face = ['máximo','maximo'].includes(valor) ? 'maximo' : Number(valor);
            if (!previa && evento.value === 'natural' && face !== 'maximo' && !(Number.isInteger(face) && face >= 1 && face <= 9999))
                throw new Error('Informe uma face inteira de 1 a 9.999 ou “máximo”.');
            const desfecho = efeito.ler(previa);
            if (!previa && !desfecho) throw new Error('Preencha o efeito do gatilho.');
            return { evento: evento.value, alvo: alvo.value, efeito: desfecho,
                ...(escuta.value !== padrao(evento.value) && { escuta: escuta.value }),
                ...(evento.value === 'natural' && { natural: face }) };
        });
        lista.append(bloco);
    }
    iniciais.forEach(adicionar);
    painel.append(no('summary','Gatilhos automáticos'),lista,botao('Adicionar gatilho',() => adicionar()));
    return { painel, ler: previa => Array.from(regras.values(),ler => ler(previa)) };
}

export function resumoGatilhos(uso = {}, estado) {
    return (uso.gatilhos ?? []).flatMap(g => {
        if (!g.efeito) return [];
        const face = g.evento === 'natural' ? ' ' + (g.natural === 'maximo' ? 'máximo' : g.natural) : '';
        const alcance = escutaFixa(g.evento) ? '' : ' · ' + escutas[g.escuta ?? padrao(g.evento)];
        const alvo = g.alvo === 'oponente' ? 'Oponente' : 'Portador';
        const linhas = resumoDesfecho(eventos[g.evento] + face + alcance + ' → ' + alvo, g.efeito, estado);
        if (g.evento === 'equipar' || g.evento === 'vincular') {
            linhas.push(g.evento === 'equipar' ? 'O efeito contínuo termina ao desequipar.' : 'O efeito contínuo termina ao desvincular.');
        }
        return linhas;
    });
}
