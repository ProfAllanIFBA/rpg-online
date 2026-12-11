import { iniciarResistencia, controlesDaTentativa } from './rpg9-resistencia.js';
import { botao, campo, grupo, no, seletor, saldoPa } from './rpg9-ui.js?v=8';
import { custoDeAparo } from './rpg9-aventura.js?v=22';

import { motivoRestricao } from './rpg9-condicoes.js?v=6';

function abrirDefesa(mesa, pendencia) {
    const ficha = mesa.estado.fichas.find(f => f.id === pendencia.alvo_id);
    if (!ficha) return;
    const equipadas = new Set([...ficha.cartas, ...(ficha.acoes_basicas ?? [])]);
    const defesas = mesa.estado.cartas.filter(c => c.uso?.aparar && equipadas.has(c.id) &&
        (!c.uso.empunhar || ficha.estoque?.[c.id]?.empunhada) && (ficha.estoque?.[c.id]?.quantidade ?? 1)>0 &&
        (ficha.estoque?.[c.id]?.estrutura ?? c.uso.estrutura ?? 1)>0);
    const atributo = pendencia.atributo_defesa;
    const base = atributo ? ficha.atuais?.[atributo] ?? ficha.atributos?.[atributo] : 0;
    const faces = pendencia.faces_dado ?? 10;
    const rolagem = 'Rolar 1d' + (atributo ? ' + ' + atributo : '') + ' (d' + faces + ')';
    const opcoes = [...(!ficha.condicao?.fora && (!mesa.estado.dados_bloqueados || mesa.estado.mestre) ? [
        ...(base == null ? [] : [['rolar', rolagem, motivoRestricao(ficha, 'defender')]]),
        ...defesas.map(c => [c.id, c.nome + ' · ' + custoDeAparo(c.uso.aparar, ficha, mesa.estado.turnos_ativos) + ' PA', motivoRestricao(ficha, 'defender', c, true)])
    ] : []), ['receber','Receber sem defesa']];
    const defesa = seletor(opcoes.map(([id, nome, motivo]) => [id, nome + (motivo ? ' · ' + motivo : '')]));
    opcoes.forEach(([, , motivo], i) => { defesa.options[i].disabled = Boolean(motivo); });
    defesa.value = opcoes.find(([, , motivo]) => !motivo)[0];
    const local = { cena_id: mesa.cenaId, sessao_id: mesa.estado.sessao_ativa_id ?? null };
    mesa.abrirFormulario('Defesa · ' + pendencia.alvo, [
        no('p', pendencia.atacante + ' · ' + pendencia.carta + ' · Acerto ' + pendencia.acerto),
        campo('Resposta', defesa, 'Defesas deste ataque usam d' + faces + '.'),
        ...(mesa.estado.turnos_ativos === false ? [] : [no('small', 'PA disponíveis · ' + saldoPa(ficha))])
    ], 'Confirmar defesa', () => mesa.operar('responder_ataque', {
        ...local, id: pendencia.id, resposta: ['rolar','receber'].includes(defesa.value) ? defesa.value : 'aparar',
        carta_id: ['rolar','receber'].includes(defesa.value) ? null : defesa.value
    }));
}

export function mostrarDefesas(mesa, destino, consulta) {
    const pendentes = mesa.estado.defesas_pendentes ?? [];
    destino.hidden = consulta || !pendentes.length;
    if (destino.hidden) {
        destino.replaceChildren();
        return;
    }
    const aviso = no('p', '', 'rpg9-aviso');
    aviso.setAttribute('role','status');
    const local = { cena_id: mesa.cenaId, sessao_id: mesa.estado.sessao_ativa_id ?? null };
    destino.replaceChildren(no('h3','Defesas pendentes'), aviso, ...pendentes.map(p => {
        const linha = grupo('rpg9-bloco', no('strong',p.atacante + ' → ' + p.alvo),
            no('small',p.carta + ' · Acerto ' + p.acerto));
        const acoes = grupo('rpg9-acoes');
        const ficha = mesa.estado.fichas.find(f => f.id === p.alvo_id);
        if (p.avulsa) {
            linha.append(no('p', 'Resistência Avulsa · Total ' + p.avulsa.total), controlesDaTentativa(mesa, p, 'defesa'));
            return linha;
        }
        if (mesa.estado.mestre && p.na_cena && ficha?.comportamento?.ativo && ficha.comportamento.defesa
            && !ficha.condicao?.fora && !motivoRestricao(ficha, 'defender')
            && (!p.atributo_defesa || (ficha.atuais?.[p.atributo_defesa] ?? ficha.atributos?.[p.atributo_defesa]) != null)) {
            const dados = { ...local, id: p.id, ficha_id: ficha.id, revisao: ficha.revisao, turno: mesa.estado.turno };
            acoes.append(botao('Confirmar defesa sugerida' + (p.atributo_defesa ? ' · 1d + ' + p.atributo_defesa : ' · 1d'),
                b => mesa.executar(b, () => mesa.operar('defesa_npc',dados))));
        }
        if (p.minha && p.na_cena) {
            acoes.append(
                iniciarResistencia(mesa, p, 'defesa'),
                botao('Defender', () => abrirDefesa(mesa,p), 'rpg9-primario'),
                botao('Abrir ficha para equipar', () => mesa.sistema.abrirMao(mesa,p.alvo_id))
            );
        }
        if (mesa.estado.mestre) {
            if (p.na_cena) acoes.append(botao('Confirmar acerto sem defesa', async b => {
                b.disabled = true;
                try {
                    await mesa.operar('responder_ataque',{...local,id:p.id,resposta:'assumir'});
                } catch (erro) {
                    aviso.textContent = erro.message;
                } finally { b.disabled = false; }
            }));
            const cancelar = botao('Encerrar ataque', async b => {
                b.disabled = true;
                try {
                    await mesa.operar('resolver_acao',{id:p.id,decisao:'dispensar'});
                } catch (erro) {
                    aviso.textContent = erro.message;
                } finally { b.disabled = false; }
            });
            acoes.append(cancelar);
        }
        linha.append(acoes);
        return linha;
    }));
}
