import { editorTempo, resumoTempo } from './rpg9-tempo.js?v=1';
import { editorEtiquetas, textoEtiquetas } from './rpg9-afinidades.js?v=1';
import { atributos, botao, campo, entrada, grupo, marcar, no, numero, seletor, sinal } from './rpg9-ui.js?v=8';
import { editorDeAjustes, resumoDosAjustes } from './rpg9-efeitos.js?v=14';

import { editorRestricoes, resumoRestricoes } from './rpg9-condicoes.js?v=7';

const alvos = { atingidos: 'Alvos atingidos', usuario: 'Quem usou a carta', escolher: 'Alvos escolhidos pelo mestre' };
const momentos = { imediato: 'Uma vez', por_turno: 'A cada turno', modificador: 'Enquanto ativo' };

export function editorDesfecho(rotulo, efeito = {}, estado = {}, elemental = false) {
    const titulo = entrada('text', efeito.titulo, { maxLength: 80 });
    const texto = entrada('textarea', efeito.texto, { maxLength: 2000, rows: 2 });
    const tempo = editorTempo(efeito);
    const tipos = editorEtiquetas('Etiquetas do efeito', efeito.etiquetas);
    const publico = marcar('Mostrar a condição na cena', 'sim', efeito.publico);
    const ajustes = editorDeAjustes();
    ajustes.preencher(efeito.ajustes ?? {});
    const restricoes = editorRestricoes(estado, efeito.restricoes);
    const remocao = marcar('Remover uma condição compatível', 'sim', Boolean(efeito.remover_condicao));
    const tipo = entrada('text', efeito.remover_condicao, { maxLength: 60, required: true, pattern: '[a-z0-9\\-]+' });
    const campoTipo = campo('Tipo de condição a remover', tipo, elemental ? 'Encerra a condição ativa mais antiga deste tipo na cena.' : 'Encerra a condição compatível mais antiga de cada alvo, inclusive se estiver pendente.');
    const aplicacao = no('fieldset');
    aplicacao.append(tempo.vigencia, ajustes.painel, restricoes.painel, tipos.painel, publico);
    const painel = no('fieldset');
    painel.append(no('legend',rotulo), campo('Nome do efeito',titulo), campo('Descrição',texto),
        remocao, campoTipo, tempo.ativacao, aplicacao);
    function atualizar() {
        aplicacao.hidden = aplicacao.disabled = remocao.querySelector('input').checked;
        campoTipo.hidden = tipo.disabled = !aplicacao.disabled;
        if (elemental) tempo.ativacao.hidden = aplicacao.disabled;
    }
    remocao.addEventListener('change', atualizar);
    atualizar();
    function ler(previa) {
        const tempos = tempo.ler();
        if (aplicacao.disabled) {
            if (!previa && (!titulo.value.trim() || !tipo.validity.valid)) throw new Error('Informe o nome e o tipo de condição a remover.');
            return { titulo: titulo.value.trim(), remover_condicao: tipo.value.trim(), ...(!elemental && tempos.latencia && { latencia: tempos.latencia }),
                ...(texto.value.trim() && { texto: texto.value.trim() }) };
        }
        const valores = ajustes.ler({ previa });
        const regra = restricoes.ler(previa);
        const etiquetas = tipos.ler(previa);
        if (!titulo.value.trim() && !texto.value.trim() && !Object.keys(tempos).length && !Object.keys(valores).length && !Object.keys(regra).length && !etiquetas.length) return null;
        if (!titulo.value.trim() && !previa) throw new Error('Dê um nome ao efeito de ' + rotulo.toLowerCase() + '.');
        return { titulo: titulo.value.trim(), ...(texto.value.trim() && { texto: texto.value.trim() }),
            ...tempos, ...(Object.keys(valores).length && { ajustes: valores }),
            ...(Object.keys(regra).length && { restricoes: regra }), ...(etiquetas.length && { etiquetas }),
            ...(publico.querySelector('input').checked && { publico: true }) };
    }
    return { painel, ler };
}

export function editorIndependentes(iniciais = [], estado, elemental = false) {
    const lista = grupo('rpg9-pilha');
    const regras = new Map();
    function adicionar(item = {}) {
        const alvo = seletor(Object.entries(alvos),item.alvo ?? 'atingidos');
        const modo = seletor([['direto','Aplicar diretamente'],['teste','Testar resistência']],item.resistencia ? 'teste' : 'direto');
        const atributo = seletor(atributos,item.resistencia?.atributo ?? 'V');
        const nd = entrada('number',item.resistencia?.nd ?? 11,{ min: 1, max: 9999, required: true });
        const bonus = entrada('number',item.resistencia?.bonus ?? 0,{ min: -9999, max: 9999 });
        const tiposTeste = editorEtiquetas('Etiquetas da resistência', item.resistencia?.etiquetas);
        const direto = editorDesfecho('Efeito direto',item.efeito,estado,elemental);
        const sucesso = editorDesfecho('Se resistir',item.sucesso,estado,elemental);
        const falha = editorDesfecho('Se falhar',item.falha,estado,elemental);
        const teste = no('fieldset');
        teste.append(no('legend','Resistência'),grupo('rpg9-grade',campo('Atributo',atributo),campo('ND',nd),campo('Bônus',bonus)),
            tiposTeste.painel, no('small','Deixe um desfecho vazio quando ele não causar efeito adicional.'),sucesso.painel,falha.painel);
        const atualizar = () => {
            direto.painel.hidden = direto.painel.disabled = modo.value === 'teste';
            teste.hidden = teste.disabled = modo.value !== 'teste';
        };
        modo.addEventListener('change',atualizar);
        atualizar();
        const bloco = grupo('rpg9-bloco',campo('Como resolver',modo),direto.painel,teste);
        if (!elemental) {
            bloco.prepend(campo('Alvo da consequência',alvo));
            bloco.append(botao('Remover consequência',() => { regras.delete(bloco); bloco.remove(); }));
        }
        regras.set(bloco,previa => {
            const regra = { alvo: alvo.value };
            if (modo.value === 'teste') {
                regra.resistencia = { atributo: atributo.value, nd: numero(nd), bonus: numero(bonus) ?? 0 };
                const etiquetas = tiposTeste.ler(previa);
                if (etiquetas.length) regra.resistencia.etiquetas = etiquetas;
                for (const [chave,editor] of [['sucesso',sucesso],['falha',falha]]) {
                    const efeito = editor.ler(previa);
                    if (efeito) regra[chave] = efeito;
                }
                if (!previa && !regra.sucesso && !regra.falha) throw new Error('Preencha um desfecho da resistência.');
            } else {
                regra.efeito = direto.ler(previa);
                if (!previa && !regra.efeito) throw new Error('Preencha o efeito direto.');
            }
            return regra;
        });
        lista.append(bloco);
    }
    iniciais.forEach(adicionar);
    return { painel: elemental ? lista : grupo('rpg9-pilha',lista,botao('Adicionar consequência independente',() => adicionar())),
        ler: previa => Array.from(regras.values(),ler => ler(previa)) };
}

export function resumoIndependentes(consequencia = {}, estado) {
    const linhas = [];
    for (const item of consequencia.independentes ?? []) {
        const r = item.resistencia;
        linhas.push([alvos[item.alvo], r ? 'Resistência · 1d + ' + r.atributo + (r.bonus ? ' ' + sinal(r.bonus) : '') + ' ≥ ' + r.nd : 'Aplicação direta'].join(' · '));
        if (r?.etiquetas?.length) linhas.push(textoEtiquetas('Tipos da resistência', r.etiquetas));
        for (const [rotulo,efeito] of r ? [['Se resistir',item.sucesso],['Se falhar',item.falha]] : [['Efeito',item.efeito]]) {
            if (!efeito) { linhas.push(rotulo + ' · Sem efeito adicional'); continue; }
            linhas.push(...resumoDesfecho(rotulo, efeito, estado));
        }
    }
    return linhas;
}

export function resumoDesfecho(rotulo, efeito, estado) {
    if (efeito.remover_condicao) return [[rotulo, efeito.titulo, efeito.texto,
        ...resumoTempo(efeito), 'Encerra a condição compatível mais antiga do tipo ' + efeito.remover_condicao + ' em cada alvo'].filter(Boolean).join(' · ')];
    const instantaneo = efeito.ajustes?.imediato && !efeito.ajustes.modificador && !efeito.ajustes.por_turno && !Object.keys(efeito.restricoes ?? {}).length;
    return [[rotulo, efeito.titulo, efeito.texto, ...resumoTempo(efeito),
        !efeito.duracao && (instantaneo ? 'Aplicação única' : 'Até encerrar'), textoEtiquetas('Tipos do efeito', efeito.etiquetas)].filter(Boolean).join(' · '),
        ...Object.entries(efeito.ajustes ?? {}).map(([k,v]) => momentos[k] + ' · ' + resumoDosAjustes(v)), ...resumoRestricoes(efeito.restricoes, estado)];
}
