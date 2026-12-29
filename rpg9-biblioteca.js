import { no, botao, grupo, campo, entrada, marcar } from './rpg9-ui.js?v=8';

const tipos = {
    cenas: 'Cenas', cartas: 'Cartas', fichas: 'NPCs e modelos', localidades: 'Localidades',
    rotas_mundi: 'Rotas', diario: 'Diário', eventos_preparados: 'Encontros', tabelas_encontros: 'Tabelas',
    reputacao_entidades: 'Facções e relações', mundo_decisoes: 'Decisões', fluxos: 'Eventos visuais',
    ambientacao_arquivos: 'Arquivos de cena', midia: 'Imagens', basicas: 'Ações básicas da mesa'
};
const rotulo = tipo => tipos[tipo] ?? tipo.replaceAll('_', ' ');
const resumo = dados => Object.entries(dados).map(([tipo, n]) => n + ' ' + rotulo(tipo).toLowerCase()).join(' · ');
const referencia = ({ id, revisao }) => ({ id, revisao });
const linha = (...itens) => grupo('rpg9-acoes', ...itens);
const pilha = (...itens) => grupo('rpg9-pilha', ...itens);

export async function anexo(mesa, { tipo, dados }) {
    const { id, cena_id, slot } = dados;
    const midia = tipo === 'midia';
    const caminho = mesa.sala + '/' + id + '.jpg';
    const url = midia ? await mesa.midias.carregar(caminho) : await mesa.midias.arquivoDaCena(mesa.sala, cena_id, id, slot);
    try {
        const blob = await (await fetch(url)).blob();
        return await new Promise((resolve, reject) => {
            const leitor = new FileReader();
            leitor.onerror = () => reject(new Error('Falha ao ler mídia.'));
            leitor.onload = () => resolve(leitor.result.split(',')[1]);
            leitor.readAsDataURL(blob);
        });
    } finally {
        if (!midia) URL.revokeObjectURL(url);
    }
}

async function baixar(arquivo) {
    const a = no('a');
    a.download = arquivo.conteudo.nome.replace(/[^\p{L}\d_-]+/gu, '-') + '.rpg9.json';
    a.href = URL.createObjectURL(new Blob([JSON.stringify(arquivo)], { type: 'application/json' }));
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 30000);
}

export async function abrirBiblioteca(mesa) {
    const rpc = (p_acao, p_dados = {}) => mesa.rpc('rpg9_biblioteca', { p_acao, p_dados });
    const acao = (nome, fn, destaque) => botao(nome, b => mesa.executar(b, fn), destaque ? 'rpg9-primario' : undefined);
    const voltar = () => acao('Biblioteca', () => listar());
    const tela = (titulo, ...itens) => mesa.abrirDialogo(titulo, grupo('rpg9-pilha rpg9-biblioteca', ...itens));

    async function listar(aviso = '') {
        const modulos = await rpc('listar');
        const busca = entrada('search', '', { placeholder: 'Nome ou pasta' });
        const lista = pilha();
        function filtrar() {
            const filtro = busca.value.trim().toLocaleLowerCase();
            const itens = modulos.filter(m => (m.nome + ' ' + m.pasta).toLocaleLowerCase().includes(filtro));
            lista.replaceChildren();
            let pasta;
            for (const m of itens) {
                if (pasta !== m.pasta) {
                    pasta = m.pasta;
                    lista.append(no('h3', pasta || 'Sem pasta'));
                }
                lista.append(grupo('rpg9-bloco', no('strong', m.nome + ' · rev. ' + m.revisao), no('p', resumo(m.resumo)),
                    linha(acao('Usar nesta campanha', () => previa(referencia(m)), true),
                        acao('Editar', () => editar(m)), acao('Duplicar', () => editar(m, true)),
                        acao('Exportar', async () => baixar(await rpc('exportar', referencia(m)))))));
            }
            if (!itens.length) lista.append(no('p', 'Nenhum módulo encontrado.'));
        }
        busca.addEventListener('input', filtrar);
        filtrar();
        tela('Biblioteca de aventuras', no('p', aviso || 'Modelos privados disponíveis nas suas mesas RPG 9. O arquivo exportado inclui segredos.'),
            linha(acao('Novo módulo', () => editar(), true), acao('Importar arquivo', importar)),
            campo('Buscar na biblioteca', busca), lista);
    }

    async function editar(m, duplicar = false) {
        const nome = entrada('text', (duplicar ? 'Cópia de ' : '') + (m?.nome ?? ''), { maxLength: 100 });
        const pasta = entrada('text', m?.pasta, { maxLength: 60 });
        const campos = () => ({ nome: nome.value.trim(), pasta: pasta.value.trim(), ...(m && referencia(m)) });
        const painel = pilha(campo('Nome do módulo', nome), campo('Pasta', pasta));
        async function selecionar() {
            const catalogo = await rpc('catalogo');
            const lista = pilha();
            const originais = m ? await rpc('selecao', referencia(m)) : [];
            const selecao = new Set(catalogo.filter(i => originais.includes(i.id)).map(i => i.id));
            const busca = entrada('search', '', { placeholder: 'Nome do componente' });
            const total = no('small', selecao.size + ' selecionados');
            const faltam = originais.length - selecao.size;
            if (faltam) painel.append(no('strong', faltam + ' componentes de origem ausentes nesta mesa. Refaça a seleção antes de substituir.'));
            function filtrar() {
                lista.replaceChildren();
                for (const tipo of Object.keys(tipos)) {
                    const itens = catalogo.filter(i => i.tipo === tipo && i.nome.toLocaleLowerCase().includes(busca.value.trim().toLocaleLowerCase()));
                    if (!itens.length) continue;
                    const secao = no('details');
                    secao.className = 'rpg9-biblioteca-secao';
                    secao.open = Boolean(busca.value);
                    secao.append(no('summary', rotulo(tipo) + ' (' + itens.length + ')'));
                    for (const i of itens) {
                        const opcao = marcar(i.nome, i.id, selecao.has(i.id));
                        opcao.addEventListener('change', e => {
                            if (e.target.checked) selecao.add(i.id);
                            else selecao.delete(i.id);
                            total.textContent = selecao.size + ' selecionados';
                        });
                        secao.append(opcao);
                    }
                    lista.append(secao);
                }
            }
            busca.addEventListener('input', filtrar);
            filtrar();
            const revisao = pilha();
            painel.append(no('p', 'Use os editores da campanha para preparar o conteúdo. Cenas incluem elenco não jogador, objetos, diálogos, segredos, eventos e mídias. Vínculos são incluídos automaticamente.'),
                campo('Filtrar componentes', busca), total, lista, acao('Revisar seleção', async () => {
                    const pedido = { ...campos(), selecao: [...selecao] };
                    if (!pedido.nome || !pedido.selecao.length) throw new Error('Informe o nome e selecione o conteúdo.');
                    const r = await rpc('arquivos', pedido);
                    revisao.replaceChildren(no('strong', pedido.nome), no('p', resumo(r.resumo)),
                        no('p', 'Confirme apenas se os estoques e as configurações atuais representam o início da aventura.'),
                        acao(m ? 'Substituir conteúdo do modelo' : 'Salvar módulo', async () => {
                            const arquivos = {};
                            for (const item of r.lista) arquivos[item.dados.id] = await anexo(mesa, item);
                            await rpc('capturar', { ...pedido, base: r.base, arquivos });
                            await listar('Modelo salvo. As partidas existentes foram preservadas.');
                        }, true));
                }), revisao);
            painel.addEventListener('input', () => revisao.replaceChildren());
        }
        if (!m) await selecionar();
        else {
            painel.append(no('p', resumo(m.resumo)), acao(duplicar ? 'Salvar cópia' : 'Salvar nome e pasta', async () => {
                await rpc(duplicar ? 'duplicar' : 'editar', campos());
                await listar('Modelo salvo.');
            }, true));
            if (!duplicar) {
                const trocar = acao('Refazer seleção nesta campanha', async () => { await selecionar(); trocar.remove(); });
                painel.append(trocar);
            }
        }
        tela(duplicar ? 'Duplicar módulo' : m ? 'Editar módulo' : 'Novo módulo', painel, voltar());
    }

    function importar() {
        const arquivo = entrada('file', '', { accept: '.json,application/json' });
        tela('Importar aventura', campo('Arquivo .rpg9.json', arquivo), acao('Conferir arquivo', async () => {
            const f = arquivo.files[0];
            if (!f || f.size > 32 * 1024 * 1024) throw new Error('Selecione um arquivo de até 32 MiB.');
            let pacote;
            try { pacote = JSON.parse(await f.text()); } catch { throw new Error('Arquivo JSON inválido.'); }
            await previa({ arquivo: pacote });
        }, true), voltar());
    }

    async function previa(origem, valor = '') {
        const r = await rpc('previa', { ...origem, prefixo: valor });
        const prefixo = entrada('text', valor, { maxLength: 20, placeholder: 'Ex. Costa Norte' });
        const detalhes = no('details');
        detalhes.append(no('summary', 'Ver componentes'), ...(r.itens ?? []).map(i => no('p', rotulo(i.tipo) + ' · ' + i.nome)));
        const painel = pilha(no('strong', r.nome), no('p', resumo(r.resumo)), detalhes);
        if (origem.arquivo) {
            const nome = entrada('text', r.nome, { maxLength: 100 });
            const pasta = entrada('text', '', { maxLength: 60 });
            painel.append(campo('Nome na biblioteca', nome), campo('Pasta', pasta), acao('Guardar na biblioteca', async () => {
                await rpc('importar', { ...origem, nome: nome.value, pasta: pasta.value });
                await listar('Módulo guardado sem alterar a campanha.');
            }));
        }
        painel.append(no('h3', 'Nova instância na campanha atual'),
            no('p', 'As cenas entram em preparação na sessão ativa. Mapas, missões e recompensas ficam reservados. O prefixo distingue as cópias sem substituir conteúdo.'),
            campo('Prefixo dos nomes', prefixo), acao('Atualizar prévia', () => previa(origem, prefixo.value.trim())));
        if (r.conflitos.length) painel.append(no('strong', 'Escolha outro prefixo para resolver os conflitos.'), no('p', r.conflitos.join(' • ')));
        else {
            const pedido = crypto.randomUUID();
            const confirmar = acao('Criar instância', async () => {
                await rpc('instanciar', { ...origem, prefixo: valor, previa: r.previa, pedido });
                await mesa.atualizar();
                await listar('Instância criada. Em Gerenciar cenas, confira o elenco e libere a cena de entrada.');
            }, true);
            prefixo.addEventListener('input', () => { confirmar.disabled = prefixo.value.trim() !== valor; });
            painel.append(confirmar);
        }
        tela('Prévia da aventura', painel, voltar());
    }
    await listar();
}
