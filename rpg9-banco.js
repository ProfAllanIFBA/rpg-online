import { botao, campo, entrada, grupo, marcar, no, textoVazio } from './rpg9-ui.js?v=2';

export function guardarNoBanco(mesa, carta) {
    const compartilhar = marcar('Permitir que outros mestres usem este modelo', 'sim', carta.compartilhada);
    mesa.abrirFormulario('Guardar modelo · ' + carta.nome, [
        no('p','Você poderá usar esta carta nas suas outras mesas de RPG 9 com o mesmo ID. Cada mesa escolhe quem a recebe.'),
        compartilhar
    ], 'Guardar modelo', async () => {
        await mesa.rpc('rpg9_banco', { p_acao:'guardar', p_dados:{ id:carta.id, compartilhar:compartilhar.querySelector('input').checked } });
        mesa.informar('Modelo guardado no banco de cartas.');
    });
}

export async function abrirBanco(mesa, busca = '', pagina = 0) {
    const cartas = await mesa.rpc('rpg9_banco', { p_acao:'listar', p_dados:{ busca, pagina } });
    const filtro = entrada('search', busca, { maxLength:80 });
    const form = no('form', null, 'rpg9-acoes');
    const buscar = no('button', 'Buscar');
    buscar.type = 'submit';
    form.append(campo('Nome ou ID da carta', filtro), buscar);
    form.addEventListener('submit', e => { e.preventDefault(); mesa.executar(buscar, () => abrirBanco(mesa, filtro.value.trim())); });
    const painel = grupo('rpg9-pilha', no('p','Aqui ficam seus modelos e os que outros mestres decidiram compartilhar.'), form);
    if (!cartas.length) painel.append(textoVazio('Nenhum modelo encontrado. Abra uma carta da sua mesa e escolha “Guardar no banco”.'));
    for (const c of cartas.slice(0, 30)) {
        const item = grupo('rpg9-bloco', no('h4', c.nome), no('small', c.codigo + ' · ' + c.tipo + ' · ' + (c.minha ? 'Seu modelo' : 'Modelo compartilhado')));
        if (c.na_sala) item.append(no('small', 'Já está nesta mesa'));
        else item.append(botao('Usar nesta mesa', b => mesa.executar(b, async () => {
            await mesa.rpc('rpg9_banco', { p_acao:'usar', p_dados:{ codigo:c.codigo } });
            await mesa.atualizar();
            await abrirBanco(mesa, busca, pagina);
            mesa.informar(c.nome + ' entrou no acervo da mesa. Abra a carta para distribuí-la.');
        })));
        if (c.minha) item.append(botao('Retirar do banco', b => {
            if (!confirm('Retirar este modelo do banco? As cartas já usadas nas mesas continuam disponíveis nelas.')) return;
            mesa.executar(b, async () => {
                await mesa.rpc('rpg9_banco', { p_acao:'retirar', p_dados:{codigo:c.codigo} });
                await abrirBanco(mesa, busca, 0);
            });
        }));
        painel.append(item);
    }
    const nav = grupo('rpg9-acoes');
    if (pagina) nav.append(botao('Anteriores', b => mesa.executar(b, () => abrirBanco(mesa, busca, pagina - 1))));
    if (cartas.length > 30) nav.append(botao('Próximas', b => mesa.executar(b, () => abrirBanco(mesa, busca, pagina + 1))));
    painel.append(nav);
    mesa.abrirDialogo('Banco de cartas', painel);
}
