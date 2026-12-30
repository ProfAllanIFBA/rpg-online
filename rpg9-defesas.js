import { iniciarResistencia, controlesDaTentativa } from './rpg9-resistencia.js?v=20';
import { botao, grupo, no, saldoPa, sinal } from './rpg9-ui.js?v=8';
import { acervo, disponibilidade } from './rpg9-disponibilidade.js?v=18';

import { motivoRestricao } from './rpg9-condicoes.js?v=7';

function opcoesDefesa(mesa, p, ficha, local) {
    const e = mesa.estado;
    const opcoes = grupo('rpg9-pilha rpg9-respostas-combate');
    function oferecer(rotulo, resposta, motivo, carta) {
        const confirmar = botao(rotulo, () => {
            const dados = { ...local, id: p.id, resposta, carta_id: carta?.id ?? null };
            const { formulario, enviar } = mesa.abrirFormulario('Defesa · ' + p.alvo, [
                no('p', (p.atacante ?? 'Origem reservada') + ' → ' + p.alvo + ' · ' + (p.carta ?? 'Ação reservada') + ' · Acerto ' + p.acerto),
                no('strong', rotulo), no('small', 'Dado da jogada · d' + p.faces_dado)
            ], 'Confirmar defesa', () => mesa.operar('responder_ataque', dados));
            const aviso = no('small');
            aviso.setAttribute('role', 'status');
            formulario.prepend(aviso);
            formulario.addEventListener('mesa:estado', () => {
                if (enviar.hasAttribute('aria-busy')) return;
                const atual = mesa.estado.defesas_pendentes?.find(d => d.id === p.id && d.na_cena);
                const f = mesa.estado.fichas.find(f => f.id === p.alvo_id);
                if (!atual || atual.avulsa || f?.revisao !== ficha.revisao || mesa.estado.turno !== e.turno ||
                    mesa.estado.dados_bloqueados !== e.dados_bloqueados) {
                    enviar.disabled = true;
                    aviso.textContent = 'A defesa ou a ficha mudou. Feche e confira a fila atual.';
                }
            });
        });
        confirmar.disabled = Boolean(motivo);
        opcoes.append(confirmar);
        if (motivo && !rotulo.includes(motivo)) opcoes.append(no('small', motivo));
    }
    const atributo = p.atributo_defesa;
    const impedimento = ficha.condicao?.fora ? 'Fora de jogo' : !e.mestre && e.dados_bloqueados ? 'Dados bloqueados' : '';
    const ausente = k => k && (ficha.atuais?.[k] ?? ficha.atributos?.[k]) == null ? 'Falta preencher ' + k : '';
    oferecer((atributo === 'A' ? 'Esquivar' : 'Defender') + ' · 1d' + (atributo ? ' + ' + atributo : '') + ' · 0 PA',
        'rolar', impedimento || motivoRestricao(ficha, 'defender') || ausente(atributo));
    let quantidade = 0;
    for (const c of acervo(e, ficha)) {
        const regra = c.uso?.aparar;
        if (!regra || p.respostas === 'atributo') continue;
        const bloqueio = regra.bloqueio ?? c.tipo === 'Proteção';
        if (!bloqueio && p.respostas === 'bloqueio') continue;
        const info = disponibilidade(e, ficha, c, 'defesa');
        const bonus = c.uso.desgaste === 'defesa'
            ? Math.max(0, (regra.bonus ?? 0) - (ficha.estoque?.[c.id]?.desgaste ?? 0)) : regra.bonus;
        const motivo = info.motivo || ausente(regra.atributo);
        oferecer((bloqueio ? 'Bloquear' : 'Aparar') + ' · ' + c.nome + ' · 1d + ' + regra.atributo
            + (bonus ? ' ' + sinal(bonus) : '') + ' · ' + info.texto, 'aparar', motivo, c);
        if (!motivo) quantidade++;
    }
    if (!quantidade) opcoes.append(no('small', 'Sem carta de defesa compatível disponível.'));
    oferecer('Receber sem defesa', 'receber');
    return opcoes;
}

export function mostrarDefesas(mesa, destino, consulta, pendentes = mesa.estado.defesas_pendentes ?? []) {
    destino.hidden = consulta || !pendentes.length;
    if (destino.hidden) {
        destino.replaceChildren();
        return;
    }
    const aviso = no('p', '', 'rpg9-aviso');
    aviso.setAttribute('role','status');
    const local = { cena_id: mesa.cenaId, sessao_id: mesa.estado.sessao_ativa_id ?? null };
    destino.replaceChildren(no('h3','Defesas pendentes'), aviso, ...pendentes.map(p => {
        const linha = grupo('rpg9-bloco', no('strong',(p.atacante ?? 'Origem reservada') + ' → ' + p.alvo),
            no('small', 'Defesa contra acerto #' + p.id.slice(0, 6) + ' · ' + (p.carta ?? 'Ação reservada') + ' · Acerto ' + p.acerto + ' · d' + p.faces_dado));
        const acoes = grupo('rpg9-acoes');
        const ficha = mesa.estado.fichas.find(f => f.id === p.alvo_id);
        if (p.avulsa) {
            linha.append(no('p', 'Resistência Avulsa · Total ' + p.avulsa.total), controlesDaTentativa(mesa, p, 'defesa'));
            return linha;
        }
        if (mesa.estado.mestre && mesa.estado.automacao?.acoes.find(a => a.id === p.id)?.niveis.defesa !== 'manual'
            && p.na_cena && ficha?.comportamento?.ativo && ficha.comportamento.defesa
            && !ficha.condicao?.fora && !motivoRestricao(ficha, 'defender')
            && (!p.atributo_defesa || (ficha.atuais?.[p.atributo_defesa] ?? ficha.atributos?.[p.atributo_defesa]) != null)) {
            const dados = { ...local, id: p.id, ficha_id: ficha.id, revisao: ficha.revisao, turno: mesa.estado.turno };
            acoes.append(botao('Confirmar defesa sugerida' + (p.atributo_defesa ? ' · 1d + ' + p.atributo_defesa : ' · 1d'),
                b => mesa.executar(b, () => mesa.operar('defesa_npc',dados))));
        }
        if ((p.minha || (mesa.hibrido49 && mesa.estado.mestre)) && p.na_cena && ficha) {
            if (mesa.estado.turnos_ativos) linha.append(no('small', saldoPa(ficha) + ' PA disponíveis'));
            linha.append(opcoesDefesa(mesa, p, ficha, local));
            acoes.append(
                iniciarResistencia(mesa, p, 'defesa'),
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
