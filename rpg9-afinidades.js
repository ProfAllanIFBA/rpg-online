import { botao, campo, entrada, grupo, marcar, no, numero, sinal } from './rpg9-ui.js?v=7';

const ordemDano = 'Ordem do dano · imunidade → redução até zero → amplificação → absorção pela estrutura.';
const etiquetaValida = /^[a-z0-9][a-z0-9-]{0,59}$/;

function normalizar(texto) {
    return texto.trim().toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/\s+/g, '-');
}

export function editorEtiquetas(rotulo, iniciais = []) {
    const controle = entrada('text', iniciais.join(', '), { maxLength: 744, placeholder: 'Ex.: fogo, gelo' });
    return {
        controle,
        painel: campo(rotulo, controle, 'Separe por vírgulas. Use o mesmo nome nas afinidades do alvo.'),
        ler(previa = false) {
            const etiquetas = [...new Set(controle.value.split(',').map(normalizar).filter(Boolean))];
            if (!previa && (etiquetas.length > 12 || etiquetas.some(tipo => !etiquetaValida.test(tipo)))) {
                throw new Error('Use até 12 etiquetas com letras, números ou hífen.');
            }
            return etiquetas;
        }
    };
}

export function editorAfinidades(iniciais = {}, ajuda) {
    const painel = no('details', null, 'rpg9-categoria');
    const lista = grupo('rpg9-pilha');
    const regras = new Map();
    const adicionar = (tipo = '', regra = {}) => {
        const etiqueta = entrada('text', tipo, { maxLength: 60, placeholder: 'Ex.: gelo' });
        const imune = marcar('Imune ao dano', 'sim', regra.imune);
        const protege = marcar('Impede efeitos desta etiqueta', 'sim', regra.protege_condicao);
        const reducao = entrada('number', regra.reducao, { min: 0, max: 9999, placeholder: '0' });
        const amplificacao = entrada('number', regra.amplificacao, { min: 0, max: 9999, placeholder: '0' });
        const resistencia = entrada('number', regra.resistencia, { min: -9999, max: 9999, placeholder: '0' });
        const linha = grupo('rpg9-bloco', campo('Etiqueta', etiqueta),
            grupo('rpg9-grade', campo('Redução do dano', reducao), campo('Amplificação do dano', amplificacao),
                campo('Ajuste na resistência', resistencia)), imune, protege,
            botao('Remover afinidade', () => { regras.delete(linha); linha.remove(); }));
        regras.set(linha, () => [normalizar(etiqueta.value), {
            ...(imune.querySelector('input').checked && { imune: true }),
            ...(numero(reducao) && { reducao: numero(reducao) }),
            ...(numero(amplificacao) && { amplificacao: numero(amplificacao) }),
            ...(numero(resistencia) && { resistencia: numero(resistencia) }),
            ...(protege.querySelector('input').checked && { protege_condicao: true })
        }]);
        lista.append(linha);
    };
    for (const [tipo, regra] of Object.entries(iniciais)) adicionar(tipo, regra);
    painel.open = regras.size > 0;
    painel.append(no('summary', 'Afinidades por tipo'), no('small', ajuda), lista,
        botao('Adicionar afinidade', () => adicionar()));
    return {
        painel,
        ler(previa = false) {
            const valores = [...regras.values()].map(ler => ler());
            if (!previa && (valores.length > 24 || new Set(valores.map(([tipo]) => tipo)).size !== valores.length
                || valores.some(([tipo, regra]) => !etiquetaValida.test(tipo) || !Object.keys(regra).length))) {
                throw new Error('Configure até 24 etiquetas distintas, cada uma com ao menos uma propriedade.');
            }
            return Object.fromEntries(valores.filter(([tipo]) => etiquetaValida.test(tipo)));
        }
    };
}

export function textoEtiquetas(rotulo, etiquetas) {
    return etiquetas?.length ? rotulo + ' · ' + etiquetas.join(', ') : '';
}

export function resumoTipos(consequencia) {
    return [
        textoEtiquetas('Tipos de dano', consequencia.etiquetas_dano),
        consequencia.etiquetas_dano?.length ? ordemDano : '',
        textoEtiquetas('Tipos da resistência', consequencia.resistencia?.etiquetas),
        textoEtiquetas('Tipos do efeito', consequencia.etiquetas)
    ].filter(Boolean);
}

export function resumoAfinidades(regras = {}) {
    return Object.entries(regras).map(([tipo, regra]) => [
        tipo, regra.imune && 'imunidade ao dano', regra.reducao && 'reduz ' + regra.reducao + ' de dano',
        regra.amplificacao && 'amplifica o dano em ' + regra.amplificacao,
        regra.resistencia && sinal(regra.resistencia) + ' na resistência', regra.protege_condicao && 'impede efeitos do tipo'
    ].filter(Boolean).join(' · '));
}
