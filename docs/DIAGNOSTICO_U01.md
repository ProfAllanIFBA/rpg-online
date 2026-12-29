# RPG 9 · U01 — Diagnóstico da experiência atual

**29/12/2026 · Em validação** · [Plano Diretor 1.3](PLANO_DIRETOR_RPG9.md#etapa-u01--diagnóstico-da-experiência-atual) · [Percursos medidos](u01/PERCURSOS.md) · [Dados para a U10](u01/medidas.csv) · [Roteiro do proprietário](u01/ROTEIRO.md)

**O jogador consegue agir pela Cena, mas frequentemente perde o mapa de vista.** No Pátio de treino, em 1366 × 768, só os primeiros 8 px do tabuleiro aparecem com a página no topo. O mestre precisa descer quase duas alturas de tela só para alcançar o começo do mapa, mesmo depois de recolher a direção. A primeira defesa, por outro lado, já pode ser lida e escolhida no computador. Essa visibilidade é importante.

O custo de uma ação não se resume aos cliques. **Encerrar turno** abriu o formulário em um clique, com a página deslocada 2.075 px no notebook. A esquiva exigiu dois cliques até o pedido e nenhum deslocamento nesse mesmo tamanho. A recomendação é manter as respostas urgentes visíveis e aproximar mapa, personagem e ação, preservando a confirmação.

| Percursos com deslocamento da página a partir do topo | 1366 × 768 | 1920 × 1080 | 390 × 844 |
|---|---:|---:|---:|
| Jogador | 21 de 29 | 16 de 29 | 29 de 29 |
| Mestre | 28 de 30 | 18 de 30 | 29 de 30 |
| Total | **49 de 59** | **34 de 59** | **58 de 59** |

Contagem técnica das sequências propostas, algumas com trechos em comum. Inclui deslocamento automático do navegador e da própria interface. Não estima a frequência dessas tarefas numa partida. A seleção nativa em M29 foi feita pelo controlador, sem simular a abertura da lista.

[![Primeira tela do jogador em 1366 × 768, com a defesa à direita e somente uma faixa do mapa na base](u01/entrada.png)](u01/entrada.png)

## O que foi verificado

- **Versão publicada.** [Main de referência](https://github.com/ProfAllanIFBA/rpg-online/commit/b10359f090ce8e5335296c70c211d16f39edd1fa), posterior à integração da 49-B. [GitHub Pages](https://profallanifba.github.io/rpg-online/) encaminhou para `salas.html`. Comparação byte a byte dessa página e de 98 URLs locais encontradas a partir de `mesa.html` (83 arquivos distintos, inclusive variantes de versão). Todas coincidiram com a referência. Entradas principais `rpg9.js?v=65`, `rpg9-modo.js?v=78`, `rpg9-cena.js?v=48`, `rpg9.css?v=37`. SHA-256 de `mesa.html` — `a4bd2e4ea40905d3a90e00fc5952161026d52c1ef0bf1b7aa3b48815c06f2b1b`. Não se deduziu o commit interno do Pages apenas a partir do número de versão.
- **Supabase real.** Projeto ativo e saudável na consulta. Última migração registrada `20261229112108 rpg9_consolidacao_fisica_49b`. Laboratório de Testes, RPG 9, d20, quatro participantes. Consultas pelas funções da aplicação em contexto transacional do mestre e de duas contas convidadas existentes com ficha confirmada, sob o papel `authenticated`. Foram usadas projeções separadas por papel e cena. Consultas de histórico, prévia e sugestões que exigem bloqueio foram feitas em transações com reversão. Nenhuma alteração persistente de campanha, cadastro, sessão, permissões ou regras.
- **Automação.** Chromium 133.0.6943.0 sem janela, Playwright, pixels CSS, escala 1, zoom inicial do mapa 100%, preferências padrão, contexto novo a cada percurso. Mouse em desktop, toque emulado a 390 × 844. A página e os módulos da main foram renderizados localmente com transporte simulado. As leituras foram alimentadas pelas projeções do servidor. Histórico de mensagens vazio, presença simulada, sem arquivos privados de mídia. As pendências vieram do estado real. Pedidos de jogo foram interceptados antes da rede. Um pedido capturado prova o caminho até o comando, sem demonstrar execução, cobrança ou sincronização.
- **Observação visual.** Inspeção das renderizações, capturas e medidas do DOM. As faixas cinza nas imagens protegem nomes, mensagens e outros campos. Não representam lacunas da interface. Código consultado para explicar controles condicionais. Problemas do transporte de ensaio foram separados dos achados.
- **Pessoas.** Nenhum teste humano, aprovação, login interativo em duas sessões, celular físico ou partida ao vivo nesta etapa. Tempo de descoberta, hesitações, ajuda e sensação de imersão seguem sem medida humana. Não se extrapola esta amostra para outras campanhas, GURPS ou modo genérico.

### Como repetir

1. Confira a versão, o tamanho interno da janela e o papel. Use o **Laboratório de Testes**. Registre diferenças de conteúdo antes de comparar. Não restaure nem apague a sala para reproduzir esta fotografia.
2. **P** é **Etapa 12 · Pátio de treino**, turno 3, nove pinos, sem imagem de fundo. Use o convidado com três defesas, 1/2 PA e Centelha de treino, ou o mestre com Elenco aberto. **F** é **Etapa 24 · Sob a fortaleza**, turno 4, primeira pessoa, Átrio das tochas, ficha convidada Explorador · Etapa 11, diálogo aberto com o Guardião de Bronze. O convidado vê dois objetos, o mestre três. A tentativa de consultar o Pátio ao anoitecer com o Explorador foi recusada pelo servidor. A amostra usa a cena disponível para essa ficha.
3. Para repetir a medição técnica, carregue as respostas do próprio papel a `estado_da_mesa` e `rpg9_cena` via `rpg9_na_cena`, participantes, diário e consultas específicas da tarefa. Fixe a cena no seletor, abra a aba **Cena**, aguarde a montagem, volte ao topo e então comece a contagem. Use o primeiro controle correspondente na ordem visual quando houver duplicatas. Recomece cada linha em contexto limpo. **Em sessão conectada, pare antes de qualquer comando que altere a mesa.**
4. Meça o retângulo de `.rpg9-cena-quadro` ou `.rpg9-perspectiva`, o topo de `.rpg9-combate`, `#testesChat`, `#chat` e a altura do documento. Divida a área do ambiente dentro da janela pela área da janela. O indicador considera a geometria, inclusive as partes sob pinos. Conte interseções de pares de retângulos de `.rpg9-cena-pino` com área positiva. Marque nomes visíveis com largura de conteúdo maior que a largura interna.
5. Siga a [matriz por tarefa](u01/PERCURSOS.md). Cronometre as entradas com relógio monotônico, aguarde 80–100 ms entre elas e registre `scrollY` após cada uma, além dos eventos de rolagem interna. O arquivo [medidas.csv](u01/medidas.csv) contém 177 execuções com projeções e seis com estados simulados. Os tempos locais ajudam a reproduzir o ensaio, sem equivaler ao tempo de uma pessoa. O roteiro humano tem campos próprios.

## Área útil e organização visual

Valores arredondados em pixels CSS. **Topo** é a distância desde o início do documento. **Visível** é a parcela da janela ocupada pelo ambiente com a página no topo. **Chat** mede a área de mensagens, separada dos comandos de dado e reações. A última coluna conta botões, seletores e resumos de seções com área de layout e início acima da borda inferior, inclusive os parcialmente visíveis ou recortados por painéis internos.

| Cena e papel | Largura | Ambiente | Topo | Visível | Topo da barra | Topo do chat | Página | Controles |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| P · jogador | 1366 | 698 × 393 | 760 | 0,5% | 1.236 | 1.830 | 2.301 | 30 |
| P · jogador | 1920 | 819 × 461 | 717 | 14,3% | 1.305 | 1.830 | 2.353 | 41 |
| P · jogador | 390 | 341 × 192 | 1.676 | 0% | 2.182 | 4.559 | 5.055 | 3 |
| P · mestre | 1366 | 698 × 393 | 1.953 | 0% | 2.429 | 2.457 | 2.928 | 38 |
| P · mestre | 1920 | 819 × 461 | 2.047 | 0% | 2.635 | 2.333 | 3.073 | 76 |
| P · mestre | 390 | 341 × 192 | 3.702 | 0% | 4.208 | 6.697 | 7.194 | 11 |
| F · jogador | 1366 | 654 × 294 | 1.518 | 0% | 2.170 | 581 | 2.628 | 31 |
| F · jogador | 1920 | 775 × 349 | 1.430 | 0% | 2.136 | 639 | 2.594 | 39 |
| F · jogador | 390 | 317 × 143 | 2.389 | 0% | 3.133 | 3.966 | 4.462 | 3 |
| F · mestre | 1366 | 654 × 294 | 2.582 | 0% | 3.234 | 831 | 3.669 | 42 |
| F · mestre | 1920 | 775 × 349 | 2.677 | 0% | 3.383 | 831 | 3.772 | 79 |
| F · mestre | 390 | 317 × 143 | 4.379 | 0% | 5.123 | 5.992 | 6.489 | 11 |

**O que ocupa a tela.** Participantes, estado ou controle da mesa, preferências, seletor de cena e nove abas precedem os painéis. No notebook as abas quebram em duas linhas. Em F, diálogos e controles de exploração aparecem antes da ilustração. Em P, três defesas empurram o histórico para baixo. A primeira aparece ao lado do jogo em desktop, mas em 390 px o bloco de pendências do jogador começa em 3.195 px. A primeira tela do celular não avisa que há uma defesa aguardando.

**Controles que valem preservar.** No Pátio, recolher a direção reduziu o topo do mapa do mestre para 1.593 / 1.543 / 3.172 px, respectivamente. Em tela cheia o mapa do jogador passou a ocupar 85,7% / 89,7% / 25,7% da janela. O ganho tem o custo de afastar o chat e a mão. Os comandos +, −, Enquadrar mapa, indicadores e preferências já existem. A legenda **Mostrar indicadores** permanece igual nos dois estados, embora o estado acessível mude.

### Pinos, texto e feedback

| Pátio · jogador | 1366 | 1920 | 390 |
|---|---:|---:|---:|
| Pares de pinos com retângulos sobrepostos, 100% | 4 | 2 | 15 |
| Após ocultar indicadores | 2 | 1 | 10 |
| Indicadores ocultos e escala 75% | 2 | 0 | 8 |
| Nomes com reticências a 100% | 6 de 9 | 6 de 9 | 6 de 9 |

A interseção de caixas não significa que todos esses cliques falharam. No celular, tocar o centro do pino do Personagem Etapa 17 abriu **Escolher personagem** com dois candidatos, evitando uma escolha silenciosa. O reteste deve preservar essa proteção. A 75% os rótulos curtos couberam. A 100% vários têm o mesmo começo e as mesmas iniciais. Há um pino na borda superior parcialmente recortado no notebook.

Os nomes dos pinos usam 12 px com contraste calculado de 15,62 para 1 entre texto e fundo. Já os dados secundários do primeiro cartão do elenco usam 12,53 px, texto `#c4b9a8` em fundo `#e6bc61`, **1,08 para 1** no tema escuro. A dificuldade de ler PA e reservas é visível na [direção](u01/direcao.png). Cálculo com luminância relativa sRGB das cores computadas, sem avaliação integral de acessibilidade. Seleção, barras autorizadas, condições e motivos de indisponibilidade informam sem exigir consulta ao manual. Pulsos, números flutuantes e atualização remota durante digitação precisam de teste ao vivo.

[Mapa após rolar](u01/mapa.png) · [Monitor de 1920 × 1080](u01/monitor.png) · [Pinos em 390 × 844](u01/celular.png) · [Exploração em primeira pessoa](u01/exploracao.png)

## Experiência do jogador

| Atividade | Onde foi encontrada | Interrupção e evidência |
|---|---|---|
| Personagem e condições | Pino → Opções → Ver condição atual. Clique direito também abre o menu pelo código. | J01–J02. Selecionar não traz a mão. Para identificar o executor atual, confira o seletor da barra. |
| Cartas, habilidades e uso | Barra → miniatura para consultar ou Preparar para usar. Ficha visual → Cartas e habilidades. | J03–J04, J21. Ações distintas são úteis, mas o preparo desloca o foco para a ficha. O Arco mostra PA insuficientes. |
| Ataque e alvo | Golpe desarmado → Selecionar alvo pelo mapa → Guardião → Confirmar e enviar ao chat. | J16, J23, J27. Quatro cliques até o pedido, um além da meta inicial. A consulta de carta preservou o alvo. |
| Defesa e resistência | Primeira defesa do chat ou Responder na barra. Esquivar → Confirmar defesa. Resposta aberta aceita atributo e carta opcional. | J05–J06, J24, J28. O chat contextual poupa busca em desktop. Resistência dirigida observada no mestre para criatura em M19. A resposta livre do jogador não substitui esse teste. |
| Escapar e ajudar | Condições em que posso atuar, depois da barra. Ajudar mostra origem, destino e custo. | J07, J26. As fichas convidadas não tinham escape próprio ativo. S02 exercitou o controle em cópia simulada. M21 usou uma condição real de criatura. |
| Inventário, equipamento e itens | Durante defesa, Abrir ficha para equipar. Caminho geral testado em Fichas → Ver ficha → Mão. O uso de carta pronta passa pela barra. | J08–J09. A ficha visual de jogo, a ficha com Mão e o editor são destinos diferentes. O arco não exige equipar. O escudo estava no Monte. S01 isolou a ação com item pronto. Consumo e alteração de estoque ficaram sem teste de ponta a ponta. |
| Missões e recompensas | Diário → Negociar a passagem com Lia. | J20. A entrada indicava entrega, sem itens detalhados na projeção do convidado. Não inferir perda de prêmio. Voltando pela aba Cena, J13 perdeu o destaque anterior. |
| Conversa e decisão | Diálogo aberto no corpo da Cena → escolha ou Propor ação livre. | J19, J29. As respostas já funcionam como pontos de entrada. A ligação com o NPC depende de reconhecer o nome no painel. |
| Objetos e exploração | Ponto 1 ou Inspecionar → Interagir com o cofre → Girar o trinco. Também há Objetos da cena, Procurar e Investigar. | J17–J18, J22. O número guia a atenção para o objeto. O percurso até o formulário levou dois cliques. Não se girou o trinco. |
| Improviso e dado | Improvisações → Propor ação ou reação. Rolar d20 avulso → Rolar d20 no chat. | J10–J11, J25. Sem exigir carta ou aba Jogadas. No celular, o acesso ao chat fica distante. |

### Carta ampliada e possibilidade de mão de baralho

[![Miniaturas, motivo de bloqueio, ajuda e parte inferior da carta cortada no notebook](u01/carta.png)](u01/carta.png)

**Defeito reproduzível em J03.** Com a Centelha de treino aberta, compare `.rpg9-consulta-carta .rpg9-carta-visual` com o texto e o rodapé. A caixa interna tem `overflow: hidden`. O painel externo não apresentou excedente rolável. No notebook, a regra termina em y=644, abaixo do limite da carta em 635. Em 390 px, o texto termina em 862 e a carta em 713. No monitor o texto curto cabe, mas o rodapé ultrapassa a caixa. Não basta verificar se o texto existe no DOM.

| Altura interna em pixels | Notebook | Monitor | Celular |
|---|---:|---:|---:|
| Espaço visível / conteúdo | 378 / 495 | 459 / 495 | 214 / 477 |
| Excedente interno | 117 | 36 | 263 |

**Viabilidade para U03.** As cinco entradas da barra de P ocupavam 1.235 px de trilho para 678 / 798 / 320 px disponíveis. Cada miniatura tinha 101 × 144 px. Cinco miniaturas sozinhas somam 505 px e cabem lado a lado nos dois computadores. Descrição, botões e espaçamentos atuais excedem a faixa. Vale testar uma mão junto à base visível da Cena, com detalhes por foco, toque e ampliação, rolagem interna e custo aparente. Identificar separadamente Mão, equipamentos e habilidades estruturais. Personagem, raça e arquétipo permanecem fora da Mão e do sorteio. Em seleção de alvo, preservar o executor.

## Experiência do mestre

O painel **Direção do mestre** reúne o essencial de uma aventura pronta. Em P, o mestre vê os nove integrantes do elenco contextual e também uma relação geral de 44 NPCs. Em F, o painel vem depois de controles administrativos e diálogos. É possível terminar boa parte das consultas sem mudar de aba. A rolagem da página, a lista interna da direção e as fichas abertas em seguida são interrupções distintas.

[![Dados de recursos com pouco contraste nos cartões do elenco e arbitragem de defesas à direita](u01/direcao.png)](u01/direcao.png)

| Frente | Preparação | Durante a partida e limites observados |
|---|---|---|
| Elenco | Criar modelos, editar elenco, comportamento e fichas. | M05–M07, M30. A direção abre ações, inventário e intervenção. Clicar no pino de outra criatura destacou o pino no computador, mantendo o executor anterior na barra. Há risco de agir com a ficha errada se o mestre interpretar destaque como controle. |
| Eventos e encontros | Manter modelos, fluxos, tabelas e regras de disparo. | M08–M10, M22, M25–M28. Eventos abre execuções e modelos. Encontros e eventos oferece sorteio ou escolha manual. Ambos os caminhos estão entre controles de criação. Foram capturados os pedidos de início, sorteio e escolha. Nenhum encontro foi confirmado. |
| Diálogos e decisões | Preparar textos, decisões, testes e consequências. | M10, M24, J19, J29. A direção reúne conversa e escolha livre. O painel apresenta opções resolvidas e abertas. Não houve decisão gravada nem validação de ramificação remota. |
| Tempo e turnos | Configurar automação, agenda e trocas. | M02–M04. Turnos e tempo reúne vez, relógio e efeitos. Encerrar turno também está na barra. Conservar a distinção entre passagem de tempo narrativo e troca de turno. |
| Objetos, ambientes e segredos | Posicionar, definir o que é perceptível e preparar passagens. | M11, M13. Há comandos de revelação por grupo ou pessoa. A consulta de ambiente pode levar a Configurar exploração. Verificação antes e depois de revelar a dois jogadores continua pendente. |
| Missões e prêmios | Definir objetivos, itens e XP de conclusão. | M12, M18, M23. Acompanhar objetivo na direção e entregar carta pela ficha são operações diferentes. A entrega de recompensa pendente de missão depende de estado elegível. Não havia entrega pendente na tarefa consultada. |
| Cenas | Cadastrar destinos e elenco. | M13–M14, M29. Mudar a exibição carregou o outro mapa. Mover o grupo exige Gerenciar cenas → Mover personagens entre cenas. O formulário não foi confirmado. |
| Arbitragem e improvisação | Configurar políticas de automação. | M01, M06, M16–M17, M19, M21. A fila de improvisação, o teste dirigido, a resistência e o ajuste manual são acessíveis. Manter visível para quem vale cada comando. Não foi arbitrada uma proposta nova. |
| Histórico e correção | Sem cadastro adicional para consultar. | M15, M20. Na intervenção 673, Compensar valor com diferença −1 em FV mostrou 9 → 8 antes de Confirmar correção. Prévia calculada com contexto do servidor, sem executar correção. Uma compensação é diferente de anular a operação inteira. |

## Prioridades para U02–U09

**P1** indica informação essencial ilegível, risco de ação errada ou dificuldade de perceber uma resposta urgente. **P2** indica interrupção recorrente. **P3** indica refinamento de apresentação. A prioridade é uma recomendação de diagnóstico. Não altera a ordem do Plano Diretor. Não houve evidência de exposição indevida nas projeções comparadas. Esta verificação limitada não certifica o sigilo de todos os fluxos.

| Prioridade | Evidência | Destino e critério de reteste |
|---|---|---|
| P1 | J03, J27. A caixa corta a carta e o rodapé. | **U03 e U09** · Tornar todo o conteúdo alcançável, inclusive com teclado e toque. Comparar a última linha e o rodapé da mesma carta nas três telas. |
| P1 | Direção com contraste de 1,08 para 1. M30 separa destaque e executor. | **U07 e U09** · Ler PA e reservas em repouso e com foco. Antes de agir, identificar executor e alvo sem procurar o seletor de outra região. |
| P1 | J06, J28. Pendência fora da primeira tela estreita. O chat se afasta na tela cheia. | **U02, U04 e U09** · Conservar aviso acionável de reação em todos os modos, com origem e opções legais, sem expor dados reservados. |
| P1 | J01, J15, M04. A primeira tela quase não mostra o ambiente. | **U02** · Ampliar a área útil inicial. Comparar topo e porcentagem visível. Manter conversas, relógio e retorno da visão geral acessíveis. |
| P2 | J01–J04, J13, J16, J23. Barra distante, segundo mapa e seleção perdida. | **U03 e U04** · Testar mão em um clique e ataque simples em até três com confirmação. Verificar troca, cancelamento e retorno com o alvo correto. |
| P2 | J07–J09, J20, J26, S01–S02. Acesso a equipamento depende do contexto e as condições ficam depois da barra. | **U04 e U06** · Abrir mochila, ajuda, escape, missão e prêmio pelo contexto do personagem, sem sair da Cena. Preservar os motivos de bloqueio. |
| P2 | J17–J19, J22, J29. Pontos numéricos, objetos e diálogos em regiões diferentes. | **U05 e U06** · Testar um baú discreto entre objetos comuns, com inspeção por teclado e toque. Conferir listas, contagens e nomes acessíveis antes e depois da descoberta. |
| P2 | M08–M14, M25–M29. Comandos de execução e de edição ocupam o mesmo espaço. | **U07** · Lançar encontro, conduzir decisão, revelar e mudar de ambiente sem abrir cadastro. Diferenciar observar destino e transferir grupo. |
| P2 | M06, M15–M17, M20–M23. Correção exige localizar a operação e conferir o alcance. | **U08** · Chegar do personagem ou evento à intervenção, arbitragem e prévia. Manter motivo, limites e confirmação. |
| P3 | J12, J14, M30. Nomes semelhantes, indicadores e zoom. | **U09** · Experimentar rótulos curtos em áreas densas, indicar o estado atual e preservar escolha entre pinos sobrepostos, foco e alternativa ao arraste. |

### Comparação recomendada na U10

Repetir primeiro P e F nas mesmas condições e indicar as diferenças de elenco, pendências ou permissões. Manter os IDs da [matriz](u01/PERCURSOS.md), inclusive quando o caminho mudar. Uma tarefa indisponível recebe “não aplicável” com motivo, nunca zero cliques. Comparar cliques, entradas adicionais, saídas, área visível, rolagem interna e da página e preservação de contexto. Para tempo e facilidade percebida, comparar somente sessões humanas equivalentes. Registrar o primeiro uso separado da repetição com orientação.

| Meta experimental do plano | Ponto de partida |
|---|---|
| Jogar sem sair da Cena | O Diário exigiu outra aba. O inventário geral foi alcançado por Fichas. Há atalho durante defesa. |
| Consultar a mão em um clique | O pino é selecionado. A faixa de ações continua abaixo do mapa. |
| Até três cliques no ataque simples | Quatro no golpe desarmado com alvo pelo mapa da ficha, incluindo confirmação local. |
| Localizar reação sem busca | Primeira defesa visível no computador. Em celular, a confirmação da esquiva veio após deslocamento de 2.955 px. |
| Conduzir sem cadastro obrigatório | A direção atende várias tarefas. A transferência de elenco usou gerenciamento. Falta observar um trecho inteiro. |
| Voltar sem perder o contexto | J27 manteve alvo. J13 perdeu destaque. Cobranças e concorrência ainda precisam de validação conectada. |
| Explorar sem pistas indevidas | Os pontos numerados orientam a busca. Duas projeções diferentes não demonstram por si só ausência ou presença de vazamento. |

A aventura experimental **A chave da estalagem** pode servir à comparação integrada da U10. Não foi criada nem jogada na U01. Registrar à parte verificações conectadas com duas sessões, evento até desfecho, atualização de pendências, dados físicos quando pertinentes, retorno após correção e percepção de um participante novo.

**Referências técnicas da versão medida** · [Composição da mesa](../mesa.html) · [mudança de aba](../rpg9.js) · [mapa e seleção](../rpg9-cena.js) · [barra](../rpg9-combate.js) · [consulta](../rpg9-cartas-jogo.js) · [estilos](../rpg9.css) · [ficha e inventário](../rpg9-fichas.js) · [condições](../rpg9-em-jogo.js) · [exploração](../rpg9-exploracao.js) · [direção](../rpg9-direcao.js) · [histórico](../rpg9-historico.js).
