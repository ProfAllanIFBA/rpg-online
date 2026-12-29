import { selarEstado } from './rpg9-fisico-motor.js?v=1';
function arquivoJson(nome, partes) {
    const url = URL.createObjectURL(new Blob(partes, { type: 'application/json;charset=utf-8' }));
    const link = document.createElement('a');
    link.href = url;
    link.download = nome;
    document.body.append(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1500);
}

function dataUrl(blob) {
    return new Promise((resolver, rejeitar) => {
        const leitor = new FileReader();
        leitor.onload = () => resolver(leitor.result);
        leitor.onerror = () => rejeitar(leitor.error);
        leitor.readAsDataURL(blob);
    });
}

async function incluirImagens(banco, backup) {
    const arquivos = banco.storage.from('rpg9-imagens');
    for (const imagem of backup.midias) {
        const { data, error } = await arquivos.download(imagem.caminho);
        if (error) throw new Error('Uma imagem foi alterada ou não pôde ser baixada. Tente gerar o backup mais uma vez.');
        imagem.arquivo = await dataUrl(data);
    }
}

async function incluirChat(banco, backup, partes, informar) {
    const limite = 500;
    let anterior = null;
    let quantidade = 0;
    for (;;) {
        let consulta = banco.from('eventos')
            .select('id,jogador,tipo,conteudo,created_at,usuario_id,sessao_rpg9_id')
            .eq('sala', backup.sala.id)
            .lte('created_at', backup.exportado_em)
            .order('created_at').order('id').limit(limite);
        if (anterior) {
            const { created_at: data, id } = anterior;
            consulta = consulta.or('created_at.gt.' + data + ',and(created_at.eq.' + data + ',id.gt.' + id + ')');
        }
        const { data, error } = await consulta;
        if (error) throw error;
        for (const item of data) {
            partes.push((quantidade++ ? ',\n' : '\n') + JSON.stringify(item));
        }
        informar(quantidade + ' registros do chat no backup…');
        if (data.length < limite) break;
        anterior = data.at(-1);
    }
}

export async function baixarCampanha(banco, sala, informar, {selado=false}={}) {
    informar('Preparando as fichas, cartas e imagens…');
    const { data: backup, error } = await banco.rpc('mesa_exportar_campanha', { p_sala: sala });
    if (error) throw error;
    await incluirImagens(banco, backup);
    const abertura = JSON.stringify(backup, null, 2).slice(0, -2);
    const partes = [abertura, ',\n  "chat": ['];
    await incluirChat(banco, backup, partes, informar);
    partes.push('\n  ]\n}\n');
    const nome = backup.sala.nome.replace(/[^\p{L}\p{N} _-]/gu, '').trim() || 'Campanha';
    if(selado) {
        const conteudo=JSON.parse(partes.join(''));
        arquivoJson(nome+' - estado RPG 9.json',[JSON.stringify(await selarEstado(conteudo))]);
    } else arquivoJson(nome + ' - backup RPG Online.json', partes);
    informar('Backup da mesa baixado.');
}

export async function baixarBanco(banco) {
    const { data, error } = await banco.rpc('mesa_exportar_cartas');
    if (error) throw error;
    const quantidade = data.cartas.length;
    if (!quantidade) throw new Error('Seu banco ainda está vazio. Você pode baixar as cartas pelo backup de cada mesa.');
    arquivoJson('Banco de cartas - RPG Online.json', [JSON.stringify(data, null, 2) + '\n']);
    return quantidade;
}
