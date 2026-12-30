# RPG 9 · U03 — Avatar e mão de cartas interativa

**Em validação · 29/12/2026** · [Jogar](https://profallanifba.github.io/rpg-online/) · [Implementação](https://github.com/ProfAllanIFBA/rpg-online/commit/a3734ed1120bfb09d981060ae417983f81865cea) · [Teste isolado](https://profallanifba.github.io/rpg-online/tests/rpg9_u03.html)

Um clique no avatar controlado mostra a mão do executor na base da Cena. As cartas de personagem, raça e arquétipo ficam à esquerda quando vinculadas. A faixa ao lado usa a mesma lista de cartas e a mesma disponibilidade da barra de combate. A Centelha de treino agora mostra o fim do texto e o rodapé.

| U02 com o zoom corrigido | U03 no mesmo Pátio |
|---|---|
| [![Barra anterior](antes-1366.jpg)](antes-1366.jpg) | [![Área estrutural e cinco opções](mao-1366.jpg)](mao-1366.jpg) |

## Como usar

- **Controlar** — clique ou toque no avatar. Com teclado, use Espaço no pino. O contorno azul indica o ativo, a moldura clara indica a seleção e o contorno tracejado marca o alvo preparado. Com pinos sobrepostos, escolha o nome. Em tela cheia, um clique no avatar controlado exibe a faixa e **Ocultar mão** devolve o espaço ao mapa.
- **Consultar** — use **Opções**, botão direito, **Abrir ficha**, duplo clique ou Enter no pino. Um adversário sem controle só permite a consulta autorizada. O mestre pode consultar pelo menu de contexto sem assumir o controle. Para trocar de executor por clique durante um preparo, primeiro cancele ou conclua o preparo.
- **Ler** — passe o mouse ou dê foco à miniatura para realçá-la. Clique, toque ou pressione Enter na carta para ler as regras, inclusive o motivo completo de eventual impedimento. Use a rolagem do painel para textos compridos. **Fechar carta** ou Esc no painel retorna à miniatura. As setas e a rolagem horizontal percorrem a faixa. Um ícone identifica cartas sem arte disponível.
- **Interpretar** — o tipo e a origem aparecem na parte superior. A tarja mostra o PA atual e, quando aplicável, doses, cargas e usos por turno (T) ou cena (C). Os valores impressos na carta continuam sendo os da regra de base. Abaixo fica **Preparar** ou o motivo do bloqueio. Para acessar dados extensos no celular, deslize também a linha do executor.
- **Preparar** — use o botão sob a carta ou na consulta. Confira custos e alvo na ficha. **Ir ao mapa** recolhe o formulário e **Retomar ficha** o recupera. **Cancelar preparo** encerra a revisão. Para uma ação comum, só **Confirmar e enviar ao chat** pede o uso ao servidor. Habilidades e ações táticas mantêm a confirmação própria. **Combinar cartas**, **Repetir ação** quando disponível, **Árvore**, pendências e controles do mestre mantêm a função anterior.

## Comparação do jogador

Pátio de treino, turno 3, nove pinos, cinco opções, mapa livre a 100%, página no topo. A área é a caixa do tabuleiro em pixels CSS. A primeira U02 ainda enquadrava o mapa livre em 16∶9. Para isolar o efeito da mão, medimos novamente a [U02 com o ajuste de zoom](https://github.com/ProfAllanIFBA/rpg-online/commit/355c12589df8dedae0493eb2034c0b1e879a3b0f) no mesmo ensaio da U03.

| Janela | U01 visível | Primeira U02 | U02 corrigida | U03 | Capturas |
|---|---:|---:|---:|---:|---|
| 1366 × 768 | 0,5% | 807 × 454 | 991 × 454 | 991 × 455 (43%) | [Antes](antes-1366.jpg) · [Mão](mao-1366.jpg) · [Centelha](centelha-1366.jpg) |
| 1920 × 1080 | 14,3% | 1362 × 766 | 1460 × 766 | 1460 × 767 (54%) | [Antes](antes-1920.jpg) · [Mão](mao-1920.jpg) · [Centelha](centelha-1920.jpg) |
| 390 × 844 | 0% | 380 × 214 | 380 × 352 | 380 × 355 (41%) | [Antes](antes-390.jpg) · [Mão](mao-390.jpg) · [Centelha](centelha-390.jpg) |

| Percurso | U01 → U02 → U03 | Resultado |
|---|---|---|
| J01 · Avatar próprio | 1 → 1 → 1 | Na U01, a barra ficava abaixo da janela. Agora a seleção controla a mão visível. |
| J03 · Abrir e fechar a Centelha | 2 → 2 → 2 | A página chegava a 1039, 952 ou 2058 px na U01. Permaneceu no topo nas duas etapas seguintes. Na U03, validamos também a posição do rodapé. |
| J04 · Preparar pela faixa | 1 → 1 → 1 | O botão continua separado da leitura e abre a revisão. |
| M30 · Último pino, mestre | 1 → 1 → 1 em computador | Antes o destaque conservava o executor anterior. Agora a [mão do NPC](mestre-1366.jpg) aparece com a recarga de 30 minutos. |

Rolagem horizontal e atalhos de teclado são registrados à parte dos cliques. As cinco opções cabem nos dois computadores. Em 390 px, a extensão da faixa foi de 1235 px na U01 para 974 px na U02 corrigida e 652 px na U03. Com a coluna de vínculos fixa, há 278 px úteis para deslizar. Nomes longos podem ficar abreviados. A sobreposição de alvos no minimapa ainda pode exigir escolha nominal. As medições cobrem os percursos indicados, sem repetir a auditoria inteira.

Fontes anteriores · [U01](../DIAGNOSTICO_U01.md) · [Percursos](../u01/PERCURSOS.md) · [U02](../u02/README.md) · [Medições](../u02/medidas.csv)

## Evidências e limites

- **Supabase** — projeto ativo, última migração observada 20261229112108. Consultas de leitura às funções da aplicação sob o papel authenticated em transações revertidas, com os contextos do mestre e de duas contas convidadas existentes no Laboratório. A Centelha integrava apenas uma das duas projeções de jogador. Nenhuma modificação de banco, sala, conta ou regra.
- **Chromium 133 e Playwright** — renderização local com projeções do Pátio, dados pessoais substituídos, histórico vazio e transporte interceptado. A conta convidada com a Centelha tinha uma ficha controlada na Cena. O mestre alternou as duas fichas de jogador e vários NPCs. A delegação de uma segunda ficha ao jogador foi exercitada com dados sintéticos.
- **Fluxos nas três janelas** — mouse, teclado e toque emulado, adversário, cartas permanentes, habilidade vinculada, preparação e cancelamento. A atualização simulada preservou a consulta, faixa, alvo do ataque, seleção, executor e texto selecionado no chat. Em ensaio complementar, foram mantidos dois usos da mesma ação e o deslocamento (120, 210) a 200% após recarga pelo método de atualização da mesa. Alterações locais de PA e usos permitiram observar 1, 2, 4 e 8 PA. Consulta e preparo sem pedido de uso. Uma confirmação da Centelha por janela gerou um pedido interceptado em cada execução, sem envio ao servidor.
- **Regressões** — [16 verificações da U03](../../tests/rpg9_u03.html) em cada janela, incluindo 33 opções, equipamento, consumível, recarga, limite, texto longo, cache e perda de acesso. [Zoom U02](../../tests/rpg9_u02_zoom.html) com 24 personagens e 16 objetos, inclusive 50%, 75% e 100%. Passaram os ensaios HTML de 39–49-B, Node de 48, 49 e 49-B, sintaxe e navegação sintética de Fichas à Cena e volta com zoom em genérico e GURPS.
- **Ainda pendente** — partida com dois logins simultâneos, sincronização real sob latência, conferência de débito efetivo em partida, aparelho físico e avaliação humana de legibilidade e conforto. Nenhuma aprovação registrada. Ações e reações diretamente no mapa seguem para U04 e objetos de exploração para U05.

## Roteiro sem gastos para o proprietário

1. No Laboratório de Testes, abra **Etapa 12 · Pátio de treino**. Como mestre, clique em dois personagens e em um NPC. Confira o nome ativo e as cartas.
2. Com a ficha convidada da Centelha, consulte o arquétipo e a magia. Leia até o rodapé, feche e confira PA e posição da mão.
3. Prepare uma carta disponível. Se houver alvo, selecione-o. Use **Ir ao mapa**, consulte outra carta e volte por **Retomar ficha**. Confira o preparo e cancele sem confirmar.
4. Use **Enquadrar**, **−**, **−** e volte a 100%. Verifique o tamanho dos pinos e o espaço da Cena. Se possível, repita em celular e registre onde precisou rolar ou procurar controles.
