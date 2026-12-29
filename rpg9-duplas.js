import { botao, campo, entrada, grupo, marcar, no, seletor } from './rpg9-ui.js?v=8';

const papeis = ['Condução', 'Apoio'];
const recursos = ['PA', 'FV', 'FM', 'FE'];

async function pedido(mesa, dados, atualizar = true) {
    const cena = mesa.cenaId;
    if (!cena || mesa.trocaPendente) throw Error('Abra a cena da técnica.');
    const resultado = await mesa.rpc('rpg9_dupla', dados);
    if (atualizar) await mesa.atualizar();
    if (mesa.cenaId !== cena || mesa.trocaPendente) throw Error('A cena mudou.');
    return resultado;
}

function comando(mesa, texto, agir, classe) {
    return botao(texto, b => mesa.executar(b, agir), classe);
}

function editarTecnica(mesa, t) {
    const e = mesa.estado;
    const cartas = [...e.cartas, ...e.estruturas.flatMap(m => m.habilidades ?? [])];
    const opcoes = [...new Map(cartas.map(k => [k.id, k.nome])).entries()].sort((a,b) => a[1].localeCompare(b[1]));
    if (!opcoes.length) throw Error('Cadastre uma carta ou habilidade na campanha.');
    const nome = entrada('text', t?.nome, { maxLength: 80 });
    const resumo = entrada('textarea', t?.resumo, { maxLength: 500 });
    const ativa = marcar('Disponível aos jogadores', '', t?.ativa ?? true);
    const fontes = cartas.filter(k => Object.keys(k.uso?.consequencia ?? {}).length);
    const regras = seletor([['', 'Da contribuição de condução'], ...fontes.map(k => [k.id, k.nome])], t?.desfecho_id ?? '');
    const painel = grupo('rpg9-pilha', campo('Nome da técnica', nome), campo('Desfecho previsto para os participantes', resumo),
        campo('Consequências e área', regras, 'Uma carta de referência fornece as consequências e pode limitar a área. A condução fornece a rolagem, a potência e a defesa.'), ativa);
    const slots = papeis.map((papel, i) => {
        const carta = seletor(opcoes, t?.cartas[i]);
        const adicionais = recursos.map(k => entrada('number', t?.adicionais[i][k] ?? 0, { min: 0, max: 999, step: 1 }));
        painel.append(no('h3', papel), campo('Carta ou habilidade de ' + papel.toLowerCase(), carta,
            i ? 'Aciona o gatilho de uso e paga os custos da contribuição.' : 'Fornece a rolagem, defesa e consequências da ação conjunta.'),
            grupo('rpg9-grade', ...adicionais.map((el, j) => campo(recursos[j] + ' adicional', el))));
        return { carta, adicionais };
    });
    painel.append(no('small', 'Somam-se os adicionais ao custo normal de cada ficha. As duas contribuições contam para os limites de uso.'),
        comando(mesa, 'Salvar técnica', async () => {
            await pedido(mesa, { op: 'salvar', id: t?.id ?? crypto.randomUUID(), revisao: t?.revisao ?? 0,
                nome: nome.value, resumo: resumo.value, desfecho_id: regras.value || null, ativa: ativa.querySelector('input').checked,
                cartas: slots.map(s => s.carta.value), adicionais: slots.map(s => Object.fromEntries(
                    recursos.map((k, j) => [k, s.adicionais[j].valueAsNumber]).filter(([, v]) => v !== 0))) });
            mesa.dialogo.close();
        }, 'rpg9-primario'));
    mesa.abrirDialogo(t ? 'Editar técnica' : 'Cadastrar técnica', painel);
}

function propor(mesa, p, detalhes) {
    const e = mesa.estado, tecnicas = e.duplas.tecnicas.filter(t => t.ativa !== false);
    const nomes = e.alvos_ataque ?? [];
    const visiveis = new Set((mesa.cena.estado?.pinos ?? []).map(q => q.id));
    const opcoes = nomes.filter(f => visiveis.has(f.id)).map(f => [f.id, f.nome]);
    if (!tecnicas.length || opcoes.length < 3) throw Error('A cena precisa de uma técnica ativa e três pinos visíveis e elegíveis.');
    const propria = e.fichas.find(f => visiveis.has(f.id) && f.na_cena && (f.dono_id === e.eu || (e.mestre && f.tipo === 'npc')));
    const tecnica = seletor(tecnicas.map(t => [t.id,t.nome]), detalhes?.tecnica);
    const primeira = seletor(opcoes, detalhes?.fichas[0] ?? propria?.id);
    const segunda = seletor(opcoes, detalhes?.fichas[1] ?? opcoes.find(([id]) => id !== primeira.value)[0]);
    const mira = seletor(opcoes, detalhes?.mira ?? opcoes.find(([id]) => id !== primeira.value && id !== segunda.value)[0]);
    const resumo = no('p');
    tecnica.onchange = () => { resumo.textContent = tecnicas.find(t => t.id === tecnica.value).resumo; };
    tecnica.onchange();
    const id = p?.id ?? crypto.randomUUID();
    const painel = grupo('rpg9-pilha', campo('Técnica', tecnica), resumo, campo('Quem conduz', primeira),
        campo('Quem apoia', segunda), campo('Alvo ou centro da área', mira),
        no('small', 'A área usa as regras das cartas na cena. Os participantes revisam os alvos antes de aceitar.'));
    let escolhas;
    if (p && detalhes && e.mestre) {
        const selecionados = new Set(detalhes.alvos.map(a => a.id));
        escolhas = grupo('rpg9-pilha', ...(detalhes.opcoes ?? detalhes.alvos).map(a => marcar(a.nome, a.id, selecionados.has(a.id))));
        painel.append(no('strong', 'Alvos da área atual'), escolhas);
        for (const controle of [tecnica, primeira, segunda, mira]) controle.addEventListener('change', () => { escolhas.hidden = true; });
    }
    painel.append(comando(mesa, p ? 'Solicitar novos aceites' : 'Enviar proposta', async () => {
        const dados = { op: p ? 'editar' : 'propor', id, revisao: p?.revisao, tecnica: tecnica.value,
            fichas: [primeira.value, segunda.value], mira: mira.value };
        if (escolhas && !escolhas.hidden) dados.alvos = [...escolhas.querySelectorAll('input:checked')].map(el => el.value);
        await pedido(mesa, dados);
        mesa.dialogo.close();
    }, 'rpg9-primario'));
    mesa.abrirDialogo(p ? 'Alterar proposta' : 'Propor técnica combinada', painel);
}

async function revisar(mesa, p, papel, reagir) {
    const d = { id: p.id, revisao: p.revisao, papel, reagir };
    const v = await pedido(mesa, { ...d, op: 'ver' }, false);
    if (!v.token) throw Error('A proposta já foi encerrada.');
    const custos = [v.pa + ' PA', ...Object.entries(v.reservas).map(([k,n]) => n + ' ' + k)];
    const painel = grupo('rpg9-pilha', no('strong', v.ficha + ' · ' + v.carta), no('p', custos.join(' · ')),
        no('p', 'Alvos: ' + v.alvos.map(a => a.nome).join(', ')), no('p', v.resumo),
        no('small', 'd' + v.faces + (reagir ? ' · Reação' : ' · Ação')),
        comando(mesa, mesa.hibrido49 && mesa.estado.mestre ? 'Registrar aceite presencial de '+v.ficha : 'Confirmar minha contribuição', async () => {
            const r = await pedido(mesa, { ...d, op: 'aceitar', versao: v.versao, token: v.token });
            mesa.dialogo.close();
            if (r.rever) mesa.informar('A proposta mudou. Os dois participantes precisam revisar novamente.');
        }, 'rpg9-primario'));
    mesa.abrirDialogo(p.nome + ' · ' + papeis[papel - 1], painel);
}

async function arbitrar(mesa, p) {
    const d = { id: p.id, revisao: p.revisao };
    const v = await pedido(mesa, { ...d, op: 'inspecionar' }, false);
    if (!v.alvos) throw Error('A proposta já foi encerrada.');
    const painel = grupo('rpg9-pilha', no('strong', v.participantes.join(' + ')), no('p', v.resumo),
        no('p', 'Alvos: ' + v.alvos.map(a => a.nome).join(', ')), no('small', 'Dado da proposta · d' + v.faces));
    if (p.pode_editar) painel.append(comando(mesa, 'Alterar participantes ou alvos', () => propor(mesa, p, v)));
    if (mesa.estado.mestre && p.aceites.every(Boolean)) painel.append(comando(mesa, 'Executar técnica', async () => {
        const r = await pedido(mesa, { ...d, op: 'executar' });
        mesa.dialogo.close();
        mesa.informar(r.rever ? 'Custos ou alvos mudaram. Os dois participantes precisam confirmar novamente.'
            : r.situacao === 'executada' ? 'Técnica executada. Confira o chat e os resultados das cartas.' : 'Proposta encerrada.');
    }, 'rpg9-primario'));
    mesa.abrirDialogo(p.nome, painel);
}

export function montarDuplas(cena) {
    const mesa = cena.mesa;
    const painel = grupo('rpg9-pilha');
    cena.palco.before(painel);
    cena.pendenciasDuplas = painel;
    const abrir = () => {
        const e = mesa.estado;
        const menu = grupo('rpg9-pilha', comando(mesa, 'Propor técnica', () => propor(mesa)));
        if (e.mestre) {
            menu.append(comando(mesa, 'Cadastrar técnica', () => editarTecnica(mesa)));
            for (const t of e.duplas.tecnicas) menu.append(comando(mesa, 'Editar · ' + t.nome + (t.ativa ? '' : ' (inativa)'), () => editarTecnica(mesa,t)));
        }
        mesa.abrirDialogo('Técnicas combinadas', menu);
    };
    return () => {
        const e = mesa.estado;
        painel.hidden = !mesa.cenaId || !e.duplas || e.pode_agir_cena === false;
        painel.replaceChildren();
        if (painel.hidden) return;
        painel.append(botao('Técnicas combinadas', abrir));
        for (const p of e.duplas.propostas) {
            const linha = grupo('rpg9-pilha', no('strong', p.nome + ' · ' + p.aceites.filter(Boolean).length + '/2 aceites'));
            const acoes = grupo('rpg9-acoes', comando(mesa, e.mestre ? 'Arbitrar proposta' : 'Ver proposta', () => arbitrar(mesa, p)));
            for (const papel of (e.mestre && mesa.hibrido49 ? [1,2] : p.papeis)) {
                const i = papel - 1, d = { id: p.id, revisao: p.revisao, papel, versao: p.versoes[i] };
                if (p.aceites[i]) acoes.append(comando(mesa, 'Retirar aceite · ' + papeis[i], () => pedido(mesa, { ...d, op: 'retirar' })));
                else acoes.append(comando(mesa, 'Revisar · ' + papeis[i], () => revisar(mesa,p,papel,false)),
                    comando(mesa, 'Revisar como reação', () => revisar(mesa,p,papel,true)));
                acoes.append(comando(mesa, 'Recusar · ' + papeis[i], () => pedido(mesa, { ...d, op: 'recusar' })));
            }
            if (p.pode_editar) acoes.append(comando(mesa, 'Cancelar proposta', () => pedido(mesa, { op: 'cancelar', id: p.id, revisao: p.revisao })));
            linha.append(acoes);
            painel.append(linha);
        }
    };
}
