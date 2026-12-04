import { campo, entrada, grupo, numero, seletor } from './rpg9-ui.js?v=7';

const unidades = [['turnos', 'Turnos'], ['minutos', 'Minutos'], ['horas', 'Horas'], ['dias', 'Dias']];

export const frequenciasNarrativas = {
    hora: 'Uma vez a cada hora de jogo',
    dia: 'Uma vez por dia de jogo',
    pessoa_dia: 'Uma vez por pessoa atendida por dia de jogo'
};

export function intervalo(quantidade, unidade) {
    return quantidade + ' ' + (quantidade === 1 ? unidade.slice(0, -1) : unidade);
}

export function horarioNarrativo(minuto) {
    const dia = Math.floor(minuto / 1440) + 1;
    const hora = String(Math.floor(minuto / 60) % 24).padStart(2, '0');
    const min = String(minuto % 60).padStart(2, '0');
    return 'Dia ' + dia + ' · ' + hora + ':' + min;
}

export function editorTempo(efeito = {}) {
    const atraso = entrada('number', efeito.latencia?.quantidade, { min: 0, max: 9999, placeholder: 'Imediata' });
    const unidadeAtraso = seletor(unidades, efeito.latencia?.unidade ?? 'turnos');
    const duracao = entrada('number', efeito.duracao, { min: 1, max: 9999, placeholder: 'Até encerrar' });
    const unidadeDuracao = seletor(unidades, efeito.duracao_unidade ?? 'turnos');
    function atualizar() {
        unidadeAtraso.disabled = !(numero(atraso) > 0);
        unidadeDuracao.disabled = !duracao.value;
    }
    function preencher(dados) {
        atraso.value = dados.latencia?.quantidade ?? '';
        unidadeAtraso.value = dados.latencia?.unidade ?? 'turnos';
        duracao.value = dados.duracao ?? '';
        unidadeDuracao.value = dados.duracao_unidade ?? 'turnos';
        atualizar();
    }
    atraso.addEventListener('input', atualizar);
    duracao.addEventListener('input', atualizar);
    atualizar();
    const ativacao = grupo('rpg9-grade', campo('Ativar após', atraso), campo('Unidade da ativação', unidadeAtraso));
    const vigencia = grupo('rpg9-grade', campo('Duração a partir da ativação', duracao), campo('Unidade da duração', unidadeDuracao));
    return {
        ativacao, vigencia, preencher,
        ler: () => ({
            ...(numero(atraso) > 0 && { latencia: { quantidade: numero(atraso), unidade: unidadeAtraso.value } }),
            ...(duracao.value && { duracao: numero(duracao),
                ...(unidadeDuracao.value !== 'turnos' && { duracao_unidade: unidadeDuracao.value }) })
        })
    };
}

export function resumoTempo(efeito) {
    const linhas = [];
    if (efeito.latencia?.quantidade) linhas.push('Ativa após ' + intervalo(efeito.latencia.quantidade, efeito.latencia.unidade));
    if (efeito.duracao) linhas.push('Duração · ' + intervalo(efeito.duracao, efeito.duracao_unidade ?? 'turnos'));
    return linhas;
}

export function seletorPessoaAtendida(estado) {
    return seletor([['', 'Escolha a pessoa'], ...(estado.alvos_ataque ?? []).map(f => [f.id, f.nome])], '');
}
