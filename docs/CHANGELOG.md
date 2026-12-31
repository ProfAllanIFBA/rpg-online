# Histórico de alterações do RPG 9

## 31/12/2026 — U09 · Refinamento visual e adaptação às telas

- Defesa e resistência acessíveis durante consultas, com retorno à leitura válida. Preservação do filtro e da rolagem na mochila, foco destacado e aviso breve das mudanças de PA.
- Mão e chat recolhíveis, mapa maior no computador e no celular deitado, deslocamento pelo fundo, tolerância ao arraste e nomes adaptados à densidade. Preferências individuais de rótulos, barras e painéis. Sem mudança de regras ou banco.
- [Implementação](https://github.com/ProfAllanIFBA/rpg-online/commit/45fcf69f2676c9d1ce4d80bbfe37b73967a5d219) conferida em 13 arquivos do Pages. [Comparação, testes e roteiro](u09/README.md). Ensaio simulado de 14 verificações em quatro telas e testes SQL revertidos no Laboratório. Pendentes partida simultânea, reconexão autenticada, aparelho físico e avaliação do proprietário.

## 30/12/2026 — U08 · Improvisação, intervenção e correção rápida

- A proposta recebe sugestões do mapa e do objeto. O mestre pode solicitar teste dirigido ao jogador, arbitrar sem repetir a rolagem e conferir os desfechos antes de autorizar. Atalhos de intervenção, ajustes de uma unidade e reposicionamento pelo painel da ficha.
- A migração `20261230225551` liga novas mensagens de resultado aos respectivos grupos auditados e permite corrigir o alvo de uma restrição simples. A prévia é revalidada na confirmação. O vínculo mantém o tempo restante. Continuam disponíveis compensação, encerramento, arbitragem e reversão de reserva elegível.
- [Implementação](https://github.com/ProfAllanIFBA/rpg-online/commit/c1f74044771820fe54d5828374f2f235ad01f94c) conferida em 19 arquivos do Pages. [Roteiro, comparação com a U01 e limites](u08/README.md). Passaram 27 verificações simuladas por tamanho de tela e o ensaio SQL da barricada com reversão. Validação humana e reconexão autenticada pendentes.

## 30/12/2026 — U07 · Condução de aventuras preparadas pelo mestre

- Direção recolhível com elenco da cena, controle de NPCs, pendências, diálogo pelo avatar, publicação de narração com autoria real e prévias de eventos, encontros, revelações, missão e tempo. Navegação distingue consultar, visualizar, liberar e transferir participantes. Preparação e administração continuam acessíveis.
- Migrações `20261230180906` e `20261230182011` aplicadas no Supabase. Referências reservadas à direção na leitura da mesa, posições registradas na consulta de encontros do mestre e recusa de proposta alterada antes da confirmação. Sem nova regra de distribuição, automação ou rolagem.
- [Implementação](https://github.com/ProfAllanIFBA/rpg-online/commit/5a99409d648c9fc59edb88ef4961d57a8c11a59d) conferida em 22 arquivos do Pages. [Piloto, instruções e limites](u07/README.md). Duas cenas em preparação no Laboratório. Os ensaios com convidados foram revertidos. Regressões e 23 verificações U07 por tamanho de tela passaram. Validação prática e concorrência efetiva pendentes.

## 30/12/2026 — U06 · Atividades do jogador pela Cena

- Mochila com busca, zonas e equipamentos, uso pela U04, diálogo e comércio pelo NPC, acompanhamento de missão e consulta de entregas. Aventura reúne oficina, acampamento, identificação, evolução, acontecimentos e viagens. Voltar e Esc preservam o percurso das consultas integradas.
- Associação opcional do mercador ao NPC e atalhos de atividade nos objetos U05. Seis migrações no Supabase, com projeções autorizadas. Fundo, retratos e cartas da estalagem usam o armazenamento existente. Preparado o piloto sem deslocar jogadores.
- [Código](https://github.com/ProfAllanIFBA/rpg-online/commit/be6496e90515adce00751e1be9b4032d57b6515c) · [Guia, capturas, medidas e pendências](u06/README.md). Conferidos 45 arquivos no Pages, regressões em três telas, projeções com pedidos interceptados e operações SQL revertidas. A disputa simultânea e a avaliação com pessoas seguem pendentes. Sem aprovação.

## 30/12/2026 — U05 · Objetos visuais e exploração imersiva

- A Cena aceita marcadores, imagens com transparência e regiões retangulares ou elípticas. O mestre pode pré-visualizar posição e dimensões, mostrar regiões e configurar nome público, descoberta, soluções e arte após resolução. Saídas e inspeções em primeira pessoa também aceitam regiões.
- **Explorar** dá acesso a busca e seleção por lista. A consulta mantém o executor ativo e a carta preparada. A autorização do servidor precede a apresentação e a leitura das imagens. Versionada a migração U05 encontrada no projeto. Sem regra nova de custo, serviço adicional ou mudança de bucket.
- [Código](https://github.com/ProfAllanIFBA/rpg-online/commit/ef21e47ad365156439d3ac1394f7575cc1fb72e3) · [Evidências, limites e roteiro](u05/README.md). Cena preparada com sete objetos no Laboratório. Conferidos 28 arquivos no Pages, projeções distintas e operações revertidas no Supabase. Concorrência simultânea e validação humana pendentes. Sem aprovação.

## 30/12/2026 — U04 · Ações e reações diretamente no mapa

- **Preparar** abre uma faixa sobre a mão com executor, alvo, custos, efeito previsto, opções e confirmação. O mapa aceita troca de alvo, inclusive entre personagens controlados. A seleção por lista, a revisão completa, as áreas táticas e as técnicas combinadas permanecem disponíveis.
- O aviso da Cena organiza defesas, testes e resistências por origem, com custos, bloqueios e respostas autorizadas. Incluídos atalhos para improvisação, escape e ajuda pelo avatar. A fila mantém a seleção válida durante a sincronização. Uma trava local protege pedidos da mesma origem em curso.
- [Implementação](https://github.com/ProfAllanIFBA/rpg-online/commit/686f809fc33ca65bb33b9ecf9a22df4009dee3b4) e [capturas, métricas e roteiro](u04/README.md). Conferidos os 34 arquivos no Pages. Testes automatizados em três resoluções e operações revertidas no Supabase real. Sem migração ou nova mecânica. Duas chamadas de defesa chegaram em sequência ao banco. Validação simultânea e humana pendente. Sem aprovação.

## 29/12/2026 — U03 · Avatar e mão de cartas interativa

- Um clique no avatar controlado troca a mão na Cena, preservando a consulta de adversários e o executor durante o preparo. Personagem, raça e arquétipo têm área própria. Equipamentos, habilidades, ações básicas e cartas comuns usam os custos e bloqueios da barra existente.
- A consulta ampliada permite ler a regra inteira e o rodapé da Centelha de treino. **Preparar** abre a revisão. A faixa mantém os controles ainda válidos e a posição horizontal. A ficha conserva a sequência de usos em atualizações compatíveis.
- [Código publicado](https://github.com/ProfAllanIFBA/rpg-online/commit/a3734ed1120bfb09d981060ae417983f81865cea) conferido no Pages. [Medições e capturas](u03/README.md) e [teste U03](../tests/rpg9_u03.html). Projeções do Laboratório e automação local com pedidos interceptados, sem migração ou gravação de partida. Validação conectada e humana pendente. Sem aprovação.

## 29/12/2026 — U02 · Correção do zoom da Cena

- **−** em 75% e 50% reduz personagens e objetos proporcionalmente, inclusive em **Visão geral**, mantendo o tabuleiro enquadrado. Em 50% os rótulos ficam reservados à seleção e ao foco pelo teclado.
- O tabuleiro livre ocupa a área disponível. Imagens e mapas táticos sem ilustração conservam as respectivas proporções. **Enquadrar** retorna a 100%.
- [Teste com 40 marcadores](../tests/rpg9_u02_zoom.html) em três resoluções com Chromium e dados sintéticos. Sem alteração de banco. Validação humana pendente.

## 29/12/2026 — Etapa U02 · Reorganização visual da Cena

- A Cena passou a abrir com o mapa em destaque, chat lateral no computador, barra de habilidades na base e comandos **Mesa**, **Grupo**, **Ações** e **Direção** conforme o papel. No celular e durante a ampliação, **Chat** e avisos alternam os painéis.
- Mantidos o dado avulso da mesa, confirmações, arbitragem e controles físico-digitais. A visão geral usa nomes curtos e menos indicadores. A seleção persiste ao consultar o Diário e voltar à mesma cena. O redimensionamento procura restaurar o centro relativo do mapa.
- [Comparativo com capturas e roteiro](u02/README.md) e [117 medições](u02/medidas.csv) em dois cenários, dois papéis e três tamanhos. A página ficou no topo nos percursos finais. A abertura de painéis acrescentou cliques. Persistem rolagens internas e algumas sobreposições. J02 exigiu um reteste com toques mais espaçados entre recargas.
- Conferidos o [código publicado](https://github.com/ProfAllanIFBA/rpg-online/commit/9ee7bd00deaf7e47172de824f8be278c4947b452) no GitHub Pages e o estado real do Supabase. Sem migrações ou gravação de partida. Automação local com projeções do Laboratório e pedidos interceptados, navegação sintética em genérico/GURPS e regressões de 39–49-B. Partida conectada e validação humana pendentes. U03 não iniciada.

## 29/12/2026 — Etapa U01 · Diagnóstico da experiência atual

- Registrados o [diagnóstico](DIAGNOSTICO_U01.md), sete capturas com dados protegidos, [percursos](u01/PERCURSOS.md), [medições para a U10](u01/medidas.csv) e [roteiro de observação pessoal](u01/ROTEIRO.md).
- Conferidos GitHub Pages e Supabase. Em Chromium com transporte simulado, foram medidos 29 percursos de jogador e 30 de mestre com projeções do Laboratório e dois cenários simulados à parte, em 1366 × 768, 1920 × 1080 e 390 × 844. Pedidos de jogo interceptados antes do envio.
- Documentados corte na carta ampliada, contraste do elenco, distância entre mapa e controles, retorno do Diário e acesso às pendências. Preservar confirmação de defesa, consulta sem uso da carta e manutenção do alvo. Sem alteração de plataforma, regras ou conteúdo da sala. Testes humanos, aprovação e U02 seguem pendentes.

## 29/12/2026 — Revisão documental 1.3 · Ciclo de usabilidade U01–U10

- Incorporado ao [Plano Diretor](PLANO_DIRETOR_RPG9.md#ciclo-complementar-u01u10--usabilidade-e-jogabilidade-da-cena), após 49-B e antes da Etapa 50, o ciclo complementar solicitado pelo proprietário. Preservadas as 51 etapas e 14 fases; U01–U10 são identificadores complementares de trabalho.
- Prioridade para praticidade em computador, jogador operando pela Cena e mestre conduzindo aventuras preparadas com direção contextual. Planejadas a mão de cartas pelo avatar, interação visual com objetos, ações e respostas pelo mapa, acesso contextual a atividades, improvisação, adaptação móvel e validação prática comparativa.
- [AGENTS.md](../AGENTS.md) e [PROGRESSO.md](PROGRESSO.md) alinhados à nova ordem, com todas as frentes U01–U10 planejadas. Próximo trabalho: U01. Metas de usabilidade e aventura de referência são experimentais. Nenhuma mudança de código, configuração do banco, regras, campanhas ou aprovação funcional nesta revisão. Etapas 50 e 51 continuam planejadas e com escopo original.

## 29/12/2026 — Etapa 49-B · Consolidação da integração física e digital

- **Cena / Cartas → Mesa física e digital** passou a oferecer naturais físicos por ação, com escolha digital na mesma sessão e registro pelo mestre para o grupo presencial. O motor preserva testes, custos, faixas, defesa, resposta aberta, Oficina, recuperação, técnicas e histórico.
- **Baixar estado verificado** gera versão 2. **Consultar ou restaurar estado** verifica o arquivo e permite criar uma sala nova com a mesma conta de mestre, convite novo, recibo privado, remapeamento e controle de reenvios. V1 permanece disponível para consulta. Kit revisado com anexos numerados, versos espelhados e estruturas configuráveis também nas fichas dos conjuntos.
- Migração `20261229112108` aplicada, [PR 92](https://github.com/ProfAllanIFBA/rpg-online/pull/92) incorporada, [Pages](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/52510024146) conferido. Passaram os três ensaios SQL 49-B com reversão, incluindo a continuidade de uma defesa em cópia isolada, oito regressões SQL, Node 48–49-B e os ensaios de interface. [Controles, reprodução, evidências e limites](PROGRESSO.md#29122026--etapa-49-b--consolidação-da-integração-física-e-digital). Em validação, sem teste físico ou aprovação. Etapa 50 preservada como planejada.

## 29/12/2026 — Etapa 49 · Integração entre RPG físico e digital

- **Cena / Cartas → Mesa física e digital**: kit imprimível, seleção, ordem, quantidades, prévia A4 e HTML offline; versos comuns uniformes e espelhados para impressão duplex. Estruturas com tamanho experimental configurável e regras integrais, fichas/modelos e conjuntos congelados, referência do dado real.
- Migração 20261229102521: **Registrar dado físico** pelo mestre, avulso e testes direcionados, faces e contexto autoritativos, idempotência e origem explícita. Dados digitais preservados.
- Exportação do backup privado com checksum e importação local de consulta; importação de conteúdo por Aventuras e Conjuntos. Restauração integral, substituição de todas as rolagens automatizadas e teste físico real ainda pendentes. SQL 49/41/47 e Node 48/49 passaram. [PR 90](https://github.com/ProfAllanIFBA/rpg-online/pull/90) incorporada; [Pages](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/52501688086) confirmado (15 arquivos), 12 verificações do ensaio HTML publicado passaram no Chrome. [Roteiro, limites e evidências](PROGRESSO.md#29122026--etapa-49--integração-entre-rpg-físico-e-digital). Em validação, sem aprovação.

## 29/12/2026 — Etapa 48 · Simulador de regras e balanceamento

- **Cena → Simulador de regras**: dois perfis descartáveis, cópia autorizada de cartas e fichas/modelos, fontes de bônus/afinidades, faixas e probabilidades exatas, dano, custos progressivos/defesa, recursos, PE, técnicas combinadas e estimativa reprodutível de combate em Web Worker.
- Sem migração, RPC adicional ou escrita na campanha. Reutiliza os custos e o dado configurável; comparação matemática não substitui validação de jogo. [Controles, exemplos, evidências e limites](PROGRESSO.md#29122026--etapa-48--simulador-de-regras-e-balanceamento). Suíte Node e consultas de paridade à base real passaram. [PR 87](https://github.com/ProfAllanIFBA/rpg-online/pull/87) incorporada; [Pages v76](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/52495813356) confirmado em nove arquivos e 19 verificações no ensaio Chrome publicado. [PR 88](https://github.com/ProfAllanIFBA/rpg-online/pull/88) e [segundo deploy](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/52496239872): 19 verificações em 1363 e 390 px; regressões 46 (12) e 47 (16) passaram. Em validação; sem aprovação do proprietário.

## 29/12/2026 — Etapa 47 · Conjuntos de cartas e expansões

- **Cena / Cartas → Conjuntos e expansões**: biblioteca privada com metadados de autoria/licença/direitos das imagens, consulta, organização, duplicação, versões, exportação/importação seladas e confirmação por prévia. Inclui cartas comuns e estruturais, habilidades, dependências e modelos completos do Bestiário.
- Reconhecimento integral do conteúdo local; versões novas instaladas separadamente, remapeadas, sem substituir personalizações ou instâncias; habilitação exclusiva por versão de cada conjunto/campanha, sem exclusão e sem misturar cartas estruturais ao baralho.
- Quatro migrações aplicadas. SQL 47 reversível e regressões 01-A, 09, 40_componentes e 46 passaram; Básico experimental v1/v2 e Expansão de maldições v1 persistentes no Laboratório. Reenvio concorrente idempotente. [Controles, exemplos, limites e evidências](PROGRESSO.md#29122026--etapa-47--conjuntos-de-cartas-e-expansões). [PR 85](https://github.com/ProfAllanIFBA/rpg-online/pull/85) incorporada, [deploy Pages](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/52456660313) confirmado (JS v62/modo v75), doze arquivos comparados e 16 verificações no ensaio publicado. Em validação; sessões autenticadas simultâneas, aparelho físico e aprovação pendentes.


## 28/12/2026 — Etapa 46 · Bestiário e biblioteca de personagens

- **Cena → Bestiário / Fichas**: biblioteca de raças, arquétipos, modelos de personagens, NPCs e criaturas; filtros, organização, captura, duplicação, retrato, comportamento, fases, efeitos iniciais, consulta e impressão de regras.
- Inserção de 1–20 exemplares com estado independente, cópias estruturais por lote, remapeamento de referências e reenvio idempotente. Definições de cartas comuns permanecem no acervo. Criação livre e vínculos opcionais preservados.
- Migrações `20261229004711`, `20261229004814`, `20261229005301` aplicadas. Suíte SQL 46 e regressões 01-A, 30 e 45 passaram; piloto 31 antigo já fora do estado inicial exigido. Cena experimental persistente: cinco goblins, guerreiro e ladrão, dano/condição isolados e cobrança de PA/FM constatada. [Roteiro, evidências e limites](PROGRESSO.md#28122026--etapa-46--bestiário-e-biblioteca-de-personagens). [PR 82](https://github.com/ProfAllanIFBA/rpg-online/pull/82) incorporada à main, [deploy Pages](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/52421475906) bem-sucedido, versão 74 verificada no navegador. Ensaio publicado: 12 verificações após [PR 83](https://github.com/ProfAllanIFBA/rpg-online/pull/83) e [deploy](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/52421925669), incluindo documento de impressão de ficha e carta; solicitação idêntica em chamadas simultâneas cobrou uma única revisão. Em validação; sem aprovação do proprietário.

## 28/12/2026 — Etapa 45 · Ações improvisadas transformadas em regras

- **Cena → Improvisações**, ficha e menu do avatar: propostas, arbitragem, teste/disputa/narrativa, custos, duração, consequências, objeto, reutilização e carta de referência. Reação vinculada à pendência original; sem nova cobrança nem resolução duplicada.
- Integração com automação (autorização do mestre, opção Máximo), efeitos, condições, relógio, objeto e histórico. Conversão em evento para testes simples representáveis no editor; casos mais complexos preservados no modelo de improvisação.
- Migração `20261229002312_rpg9_improvisacoes` aplicada. RLS, bloqueio transacional, validação de contexto e idempotência. Suítes 39–45 no Supabase com rollback passaram. [Controles, limites e roteiro](PROGRESSO.md#28122026--etapa-45--ações-improvisadas-transformadas-em-regras). [PR 80](https://github.com/ProfAllanIFBA/rpg-online/pull/80) incorporada à main, [Pages publicado](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/52417867715), nove arquivos conferidos; ensaio de interface publicado com transporte simulado passou no Chrome. Validação de campo pendente; em validação, sem aprovação. Não houve falhas integradas observadas nos testes executados.

## 28/12/2026 — Etapa 44 · Histórico de operações, correção e desfazer

- **Histórico** na Cena, na Direção do mestre e na ficha, com filtros, detalhes, relações, prévia e confirmação com motivo. A trilha privada registra reversões e compensações como novas operações vinculadas.
- Desfazer conservador de uma reserva isolada. Corrigir alvo de dano simples preserva rolagens e custos, compensa o saldo atual e pode transferir uma condição compatível sem repetir seus efeitos imediatos. Ajustes de valor, encerramento por alvo e registro de arbitragem para os demais casos. [Controles, limites, testes e roteiro](PROGRESSO.md#28122026--etapa-44--histórico-de-operações-correção-e-desfazer).
- Migração `20261228192931_rpg9_historico_operacoes` aplicada. RLS, autorização do mestre, revisão de prévia, bloqueios transacionais, reenvio idempotente e atualização pelo canal existente. [PR 78](https://github.com/ProfAllanIFBA/rpg-online/pull/78) incorporado. [Pages v59](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/52369690120) conferido em 11 arquivos e ensaio HTML publicado.
- Passaram as suítes SQL 41–44 e os ensaios de interface a 390 e 1363 px. Convidado autenticado recebeu a intervenção e a reversão por RPC do mestre, inclusive após reconexão. Disputa sobreposta comprovada em PostgreSQL local. No Supabase, os dois pedidos chegaram em sequência. Pendentes disputa remota simultânea, partida com os dois perfis autenticados em navegadores distintos, dispositivo físico e observação sob carga. **Em validação**, sem aprovação do proprietário. Etapa 45 não iniciada.

## 28/12/2026 — Etapa 43 · Modo de intervenção rápida do mestre

- Ficha visual, menu do avatar e Elenco da direção: **Intervenção rápida**, com FV/FM/FE/PA, atributos, efeitos e condições, inventário, vínculos estruturais e obrigatórios, exceções, árvore de habilidades, testes direcionados, dado avulso e histórico recente.
- Aplicar consequência direta por regra livre ou referência de carta, inclusive Cegueira a zero PA, sem usar carta nem consumir recursos do alvo; edição e encerramento por alvo. A ação normal permanece no motor existente, com custos, recargas e validações. Sem balanceamento definitivo ou mecanismo de desfazer.
- Migrações `20261228141739_rpg9_intervencao_rapida` e `20261228142327_rpg9_intervencao_excecoes_itens` aplicadas. Registro privado anterior/posterior, validação de contexto e revisão, RLS, reenvio idempotente e bloqueio transacional existente; sincronização por evento já utilizado pela mesa.
- Suítes SQL 43 e 42 no Laboratório passaram, com alterações de jogo revertidas. Ensaios concorrentes retornaram exclusividade nas duas chamadas, sem comprovar sobreposição. [PR 77](https://github.com/ProfAllanIFBA/rpg-online/pull/77) incorporado; [Pages v58](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/52315150991) conferido em 12 arquivos. Ensaio HTML passou no Chrome remoto. Convidado autenticado reconectou sem controles reservados; aplicação e retirada temporárias de Cegueira por RPC do mestre atualizaram sua ficha ao vivo e persistiram após recarga, com PA intacto. Pendentes partida simultânea com mestre e convidado autenticados em navegadores distintos, dispositivo físico, concorrência sobreposta e aprovação do proprietário.

## 28/12/2026 — Etapa 42 · Automação configurável da mesa

- Em **Cena → Direção do mestre → Automação**, o mestre pode escolher Manual (conferir e decidir), Híbrido (revisar propostas) ou Máximo (executar o que estiver autorizado e completo). As campanhas começam no procedimento original. Carta prevalece sobre cena e cena sobre mesa. Em cada escopo, o mecanismo prevalece sobre o padrão local. **Herdar** remove a escolha.
- A migração `20261228091934_rpg9_automacao_mesa` foi aplicada no Supabase. O motor usa revisões, fila privada com RLS e decisões vinculadas à origem, preservando o dado, o custo e o contexto de ações iniciadas. O mestre conserva a arbitragem, o improviso e os ajustes manuais. Comando explícito para cada atuação de NPC. Sem polling adicional.
- [PR 74](https://github.com/ProfAllanIFBA/rpg-online/pull/74) e [PR 75](https://github.com/ProfAllanIFBA/rpg-online/pull/75) incorporados. Pages v57 conferido em dez arquivos. Passaram a comparação nos três níveis no Laboratório, 14 regressões SQL, verificações de concorrência, isolamento, persistência entre conexões e os ensaios de interface em 390 e 1363 px. O convidado reconectou após um tempo limite inicial. A entrada e a troca de cena passaram a agrupar leituras.
- **Em validação**. Faltam a partida simultânea no navegador com mestre e convidado, a conferência em aparelho físico e a observação sob carga. [Controles, resultados, limites e roteiro](PROGRESSO.md#42--automação-configurável-da-mesa--em-validação--28122026). Sem aprovação do proprietário. Etapa 43 não iniciada.

## 27/12/2026 — Etapa 41 · Painel de direção do mestre

- **Cena → Direção do mestre** reúne elenco e ficha completa, pendências, testes, turnos, relógio, diálogos, eventos, missões, recompensas, segredos e navegação. Seções recolhíveis e ordenáveis; mapa/chat acessíveis. Funcionalidade exclusiva do mestre RPG 9, sem novas regras, RPCs, migrações ou polling.
- Suíte 41 reversível no Supabase com a instância Maré A e a ficha existente do convidado; testes de permissões, reenvio, troca de cenas e isolamento. [PR 72](https://github.com/ProfAllanIFBA/rpg-online/pull/72) incorporado, Pages v55 conferido (12 arquivos idênticos). Ensaio dos componentes publicado passou em Chrome desktop; convidado autenticado reconectou à cena sem painel administrativo. Medidas de cliques, regressões, roteiro e limites no [progresso](PROGRESSO.md#41--painel-de-direção-do-mestre--em-validação--27122026). Sessão autenticada do mestre em Maré A, celular, outros modos e aprovação pendentes.

## 27/12/2026 — Etapa 40 · Biblioteca de aventuras reutilizáveis

- **Cena → Aventuras** permite ao mestre montar, organizar, revisar, duplicar, exportar e importar modelos privados. Arquivo v1 com verificação de integridade, dependências, prévia transacional, resolução de conflitos por prefixo e cópias independentes na sessão ativa.
- [PR 70](https://github.com/ProfAllanIFBA/rpg-online/pull/70) incorporada à main. Pages v54 conferido. Migrações 20261228010919 e 20261228011655 aplicadas. A segunda inicializa bônus e sugestões de chefes na entrada em cena e remove anexos descartados. Piloto **A luz das marés · 40**, Maré A e Maré B em preparação no Laboratório. Isolamento entre campanhas, sigilo, reenvio concorrente, rollback, integração e interface em duas larguras verificados. [Controles, decisões, roteiro e limitações](PROGRESSO.md#40--biblioteca-de-aventuras-reutilizáveis--em-validação--27122026). Aguarda confirmação do proprietário.

## 27/12/2026 — Etapa 39 · Editor visual de eventos

- **Cena → Eventos** permite montar fluxogramas, conectar blocos, ensaiar caminhos e acompanhar execuções independentes. Início manual ou por interação, diálogo e missão. Teste com dado da mesa, escolhas, descobertas, recompensas, condições, reservas, cenas e estado do mundo. Pausa, arbitragem, retomada e cancelamento pelo mestre.
- [PR 68](https://github.com/ProfAllanIFBA/rpg-online/pull/68) na main, duas migrações aplicadas, validação de ciclos, referências, sigilo e entregas únicas. Três suítes SQL reversíveis, onze regressões, reenvio sobreposto e ensaio visual em duas larguras passaram. Pages v53 conferido pelo convidado. **Baú das marés · 39** retomado na escolha sem chave. [Controles, roteiro, decisões e pendências](PROGRESSO.md#39--editor-visual-de-eventos--em-validação--27122026). Aguarda aprovação.

## 27/12/2026 — Etapa 38 · Decisões que modificam o mundo

- **Cena → Mundo** reúne decisões manuais ou por diálogo, interação e missão, requisitos, efeitos persistentes, intervenções e histórico do mestre. O jogador vê os relatos liberados. Integração com reputação, comércio, diário, mapa, exploração e encontros.
- [PR 65](https://github.com/ProfAllanIFBA/rpg-online/pull/65), duas migrações aplicadas e [Pages v52](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/52106134645) conferido. Piloto no Laboratório, dois ramos testados, correção para o governo e reenvios concorrentes sem duplicação. Convidado autenticado conferiu o estado após recarga. Passaram as suítes de decisões, integração e retomada de sessão por RPC e nove regressões. [Controles, roteiro, limites e pendências](PROGRESSO.md#38--decisões-que-modificam-o-mundo--em-validação--27122026). Aguarda aprovação.

## 25/12/2026 — Etapa 37 · Reputação, facções e relacionamentos

- **Fichas → Reputação e facções / Meus relacionamentos**, **Cena → Reputação**: facções/NPCs/localidades, escalas e categorias opcionais, relações individuais/coletivas, ajustes, disposições e histórico autorizado. Critérios em diálogos, missões e comércio; alterações por desfechos confirmados. Maior prioridade de preço, cotação validada, exceções do mestre e RLS; sem escala definitiva.
- Duas migrações aplicadas; suíte 37 reversível, concorrência em duas chamadas com único ajuste e oito regressões mais 35 com preparo por ID. Exportação autorizada, piloto Vigília do Portão no Laboratório. [Controles, testes, roteiro e pendências](PROGRESSO.md#37--reputação-facções-e-relacionamentos--em-validação--25122026). [PR 63](https://github.com/ProfAllanIFBA/rpg-online/pull/63) e [Pages](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/51885754581) conferidos. Convidado autenticado: 0→5, diálogo/diário liberados e preço 4/2→2/3; perda a −5/Hostil e preço 6/1. Mestre corrigiu por RPC a 5, e convidado verificou três registros após recarga; saldo/reservas intactos. Administração autenticada, celular, GURPS e aprovação pendentes.

## 25/12/2026 — Etapa 36 · Acampamento e atividades entre aventuras

- **Cena → Acampamento**: atividades configuráveis, duração narrativa, requisitos, custos, testes, recuperação, XP, fabricação/reparação e remoção de condição. Mestre gerencia início, interrupção, cancelamento, prazo e conclusão; transações e RLS, uma atividade por ficha, sem timers. Não fixa regras definitivas.
- Cinco migrações aplicadas; suítes 36, 36_oficina e 36_condicoes reversíveis passaram. Regressões 05, 07, 08, 23 e 33 passaram; 35 passou com ajuste temporário na seleção do item de teste por ID. Dois pedidos concorrentes produziram uma única tarefa. Piloto no Laboratório com conversa 25 min e descanso 10 min. [PR 61](https://github.com/ProfAllanIFBA/rpg-online/pull/61), Pages JS v50/modo v64 (cinco arquivos idênticos); convidado autenticado conferiu a própria tarefa e seis atividades após recarga. [PR 62](https://github.com/ProfAllanIFBA/rpg-online/pull/62), Pages modo v65/módulo v2, cinco arquivos idênticos; convidado iniciou nova conversa após conclusão manual pelo mestre (RPC), recarregou e verificou histórico/ingredientes nomeados. Administração no navegador e celular pendentes. [Controles, roteiro, decisões e pendências](PROGRESSO.md#36--acampamento-e-atividades-entre-aventuras--em-validação--25122026). Aprovação pendente.

## 25/12/2026 — Etapa 35 · Identificação e raridade de itens

- **Fichas → Identificação e raridade**, ficha visual, inventário, consulta de carta e comércio. Raridades editáveis, aparência na carta comum, identidade verdadeira reservada, testes por atributo/ND com dado da mesa, revelação manual e conhecimento parcial/completo por ficha. Custo e regras conhecidas preservados, vínculo e passivo funcionam antes da identificação.
- Duas migrações aplicadas: `20261226015959` e `20261226020229`. Projeções de servidor, RLS, estágio/revisão e idempotência. Piloto experimental do anel no Laboratório; suíte 35 reversível e sete regressões passaram. Isolamento genérico conferido. [Controles, decisões, evidências e pendências](PROGRESSO.md#35--identificação-e-raridade-de-itens--em-validação--25122026). [PR 60](https://github.com/ProfAllanIFBA/rpg-online/pull/60), Pages JS v49/modo v63 (oito arquivos idênticos). Convidado autenticado: sucesso parcial d20=9, falha completa d20=1, comércio e recarga com sigilo; mestre revelou por RPC, e o convidado verificou o Monte e a carta completa. Piloto persiste identificado, não equipado, sem mudança de saldo ou PA. Administração no navegador do mestre e celular pendentes. Aprovação pendente.

## 25/12/2026 — Etapa 34 · Comércio e mercadores

- **Cena → Mercadores**, **Fichas → Comércio e mercadores** e ficha visual: recursos de troca, saldos, mercadores, preços/estoques, compra e venda unitárias, negociação com aprovação, ajustes e histórico autorizado. Sem economia definitiva; gancho de preço para futura Etapa 37.
- Duas migrações aplicadas; transações com bloqueio de campanha, revisão de estoque e idempotência. Piloto experimental com três cartas no Laboratório. Concorrência: um Broche entregue, saldo 12 → 9, estoque 1 → 0, segunda compra rejeitada. Suítes 34/34_negociacoes e sete regressões passaram, exportação e isolamento genérico conferidos. [PR 59](https://github.com/ProfAllanIFBA/rpg-online/pull/59), Pages JS v48/modo v62 (oito arquivos conferidos). Convidado autenticado fez compra, venda, recusa por saldo e proposta; mestre aprovou por RPC, e o convidado verificou saldo 5 e persistência. Administração na interface do mestre e celular pendentes. [Controles, decisões, evidências e pendências](PROGRESSO.md#34--comércio-e-mercadores--em-validação--25122026). Em validação, aprovação pendente.

## 25/12/2026 — Etapa 33 · Experiência e progressão automática

- **Fichas → Experiência e progressão**, ficha visual, árvores e **Diário → XP de conclusão**. XP manual individual/coletiva, tabela acumulada optativa, recompensas únicas por conclusão, histórico e exportação autorizada. Avanço reutiliza PE 00-B/C, preserva níveis históricos, custos, atributos, reservas atuais e aquisição explícita. Correção de XP não estorna nível/PE; mestre mantém controle manual.
- Duas migrações aplicadas. Suítes 33 e 33_eventos reversíveis, sete regressões e reenvio de 1 XP no Laboratório. Piloto experimental com XP 10/30/60/100; objetivo de 9 XP concluído pela RPC do mestre e reenvio sem duplicação. [PR 58](https://github.com/ProfAllanIFBA/rpg-online/pull/58), Pages JS v47 e modo v61 (12 arquivos idênticos). Convidado autenticado conferiu nível 2, 10 XP e 2 PE na ficha, histórico e árvore após recarga. Suítes 32/33/33_eventos reexecutadas; ajuste apenas no preparo reversível de 32. Interface autenticada do mestre, celular e aprovação pendentes. [Controles, decisões, testes e pendências](PROGRESSO.md#33--experiência-e-progressão-automática--em-validação--25122026). Etapa em validação, sem aprovação.

## 22/12/2026 — Etapa 32 · Árvores de habilidades

- **Fichas → Árvores de habilidades**, ficha visual e barra de combate. Nós por árvore, ramo e ordem, dependências cumulativas por nível, atributos Base, nós anteriores e cartas; cadastro/editoração do mestre, revelação, desativação e concessão excepcional registrada. Aquisição sem PE ou PA, separada do uso.
- Modelos estruturais exclusivos ficam permanentemente vinculados após desbloqueio; passivos reutilizam efeitos/afinidades e ativos a cobrança do motor. Carta comum entra no Monte. A aquisição permanece após alterações dos requisitos e não duplica exemplares. Sem imposição de classe ou mudança nas fichas anteriores.
- Quatro migrações aplicadas, piloto experimental no Laboratório e suíte 32 reversível; dez regressões passaram. Duas conexões sucessivas com gravação produziram uma única aquisição. [Commit de implementação](https://github.com/ProfAllanIFBA/rpg-online/commit/801f63bc60c190f87354b2549df944a856b1460b), Pages conferido (27 arquivos idênticos). Convidado autenticado em desktop adquiriu Postura e Técnica, verificou recarga, passivo efetivo e custo da técnica na barra sem gastar PA; essas duas aquisições permanecem no piloto. Suíte 32 reexecutada e revertida. Sobreposição real, interface do mestre, celular e aprovação pendentes. [Controles, decisões, roteiro e evidências](PROGRESSO.md#32--árvores-de-habilidades--em-validação--22122026). Correções e pendências AG2 preservadas; Etapa 33 não iniciada.

## 22/12/2026 — Correções da Auditoria Geral 2

- [PR 56](https://github.com/ProfAllanIFBA/rpg-online/pull/56) e migração `20261222135637`. Reconfirmação de dado avulso, revisão da cena, otimização das consultas, destaque de rolagens em defesas e isolamento dos roteiros.
- [Resultados e limites](AUDITORIA_GERAL_2.md#correções-de-22122026). Confirmados 34 roteiros anteriores e o novo AG2, incluindo três preparos alternativos. A Etapa 25 passou após isolar as descobertas e avaliações em transação reversível. Regras centrais preservadas.
- O CSS v31 separa o aviso de rolagem do botão do histórico. Interface conferida no Chromium com mouse e toque emulado, em sessão simulada. [PR 57](https://github.com/ProfAllanIFBA/rpg-online/pull/57) publicado. Conferidos 12 arquivos do Pages e, com o convidado autenticado, formulário, histórico e retorno à cena após recarga. Pendências de campo no relatório.

## 21/12/2026 — Auditoria Geral 2 · Etapas 01–31

- [Relatório da auditoria](AUDITORIA_GERAL_2.md) com a aventura integrada do Explorador, saldos por trecho, reenvios concorrentes no Supabase, regressões da primeira auditoria e medições de sincronização.
- Dois achados médios, relativos ao dado exibido e ao custo de atualização, e dois baixos, relativos ao destaque de rolagens e à preparação dos testes. A seleção nominal passou com mouse e toque emulado. Aparelho físico pendente.
- Somente documentação. Auditoria em validação, sem aprovação ou correções funcionais. Etapa 32 mantida no planejamento.

## 21/12/2026 — Etapa 31 · Chefes com fases de combate

- **Cena → Chefes** cadastra fases de uma instância de NPC, com limiares de FV/FM/FE, eventos confirmados, cartas liberadas, bônus de atributos, sugestões e selo visual autorizado. Correção manual desativa automação e não estorna custos.
- Migração `20261222003936` aplicada. No Laboratório, Guardião de Bronze entrou em Fúria (12 → 8 FV) e Último ímpeto após o Brado. Três entradas de fase, três relatos e um gasto de 1 PA/1 FE; modificador final +3 F, sem acumular os anteriores.
- Ensaios reversíveis e regressões documentados no [progresso](PROGRESSO.md#31--chefes-com-fases-de-combate--em-validação--21122026). Reenvio verificado; concorrência sobreposta, recarga em navegador autenticado, desktop/toque emulado e aparelho físico pendentes. [PR #55](https://github.com/ProfAllanIFBA/rpg-online/pull/55) incorporado; Pages conferido com `rpg9.js?v=44` e os sete arquivos da interface idênticos aos do commit publicado. Em validação, sem aprovação.

## 14/12/2026 — Etapa 30 · Invocações, familiares e companheiros

- Em uma cena aberta, o mestre pode usar **Configurar invocação** na carta ou **Cena → Invocações** para vincular um modelo de NPC ou criatura e definir espécie, controle e duração. Cada desfecho elegível cria uma ficha independente. Defesa, resistência principal, dado original e custos continuam no motor de cartas.
- A mesma tela permite assumir ou transferir o controle e encerrar a entidade. A expiração por turnos ou minutos retira o pino e cancela pendências vinculadas. O histórico projeta as entradas e saídas autorizadas para o grupo.
- **Laboratório de Testes → Etapa 24 · Sob a fortaleza** recebeu Chamar o lume e Clarão do lume. O convidado moveu e usou um dos dois espíritos. Um saiu manualmente e outro no turno 4. Concorrência, saldos, isolamento, reversão de falha e chat conferidos.
- [Código da interface e do motor](https://github.com/ProfAllanIFBA/rpg-online/commit/88b8b166e6a95e84cc3e39995afb96fbccfb2658) e [resumos do chat](../supabase/migrations/20261215022445_rpg9_invocacoes_chat.sql). Pages conferido com `rpg9.js?v=43`. [Regras, controles, roteiro, testes e pendências](PROGRESSO.md#30--invocações-familiares-e-companheiros--em-validação--14122026). Em validação, sem aprovação registrada.

## 13/12/2026 — Etapa 29 · Técnicas combinadas entre personagens

- **Cena → Técnicas combinadas** permite cadastrar por campanha as contribuições de condução e apoio, os custos adicionais individuais e as consequências da técnica. Propostas guardam o dado original, aceites por controlador e alvos. O mestre arbitra e executa.
- A cobrança dos dois usos ocorre junto com a criação da ação. Falta de saldo reverte toda a operação. O histórico projeta a ação e o estado da consequência conforme as permissões da cena.
- **Golpe em dupla** e **Chama em dupla** estão nos chats do Laboratório. Duas execuções concorrentes produziram uma única ação. O Pages serviu a interface do [PR 54](https://github.com/ProfAllanIFBA/rpg-online/pull/54). A etapa está em validação. [Controles, custos, roteiro, evidências e pendências](PROGRESSO.md#29--técnicas-combinadas-entre-personagens--em-validação--13122026).

## 12/12/2026 — Etapa 28 · Interações elementais e ambientais

- **Cena → Interações elementais** permite ativar a automação por campanha, editar regras e atribuir propriedades à cena, aos objetos e às regiões retangulares do mapa. A automação começa desligada.
- Em **Resultados das cartas → Resolver → Revisar interações**, o mestre confere a origem e os desfechos por alvo, pode retirar passos, recalcular ou resolver sem automação. A prioridade decide conflitos. O servidor limita a cadeia a oito passos por alvo e preserva o dado, as afinidades, a proteção e as consequências independentes.
- [PR 53](https://github.com/ProfAllanIFBA/rpg-online/pull/53) e migração `20261212210429`. O Pages entregou os nove arquivos da interface, com `rpg9.js?v=41`. No Laboratório, os cinco pilotos passaram em ensaios reversíveis. Na partida publicada, duas confirmações concorrentes da Bola de Fogo produziram uma Ignição, uma condição Em chamas e um relato. O convidado conferiu o resultado após recarregar. [Campos, ordem de processamento, roteiro, evidências e pendências](PROGRESSO.md#28--interações-elementais-e-ambientais--em-validação--12122026).

## 12/12/2026 — Etapa 27 · Posicionamento, alcance e áreas de efeito

- **Cena → Regras táticas** configura a escala e a quadrícula da cena e o alcance de cartas e habilidades. A barra abre a prévia de alvo único, círculo, linha ou cone. Sem configuração, a ação conserva o fluxo anterior.
- **Revisar alvos** permite ajustar a seleção e autorizar exceções. O servidor verifica posições, sigilo e elegibilidade antes de cobrar. Uma única rolagem alimenta as defesas individuais.
- Migração `20261212202832` e [PR 52](https://github.com/ProfAllanIFBA/rpg-online/pull/52). O Pages serviu os 12 arquivos da interface, incluindo `rpg9.js?v=40`. No Laboratório, o convidado propôs **Bola de Fogo**, recarregou e conferiu o saldo após o ajuste do mestre. Confirmações concorrentes de uma proposta pendente preservaram um ataque, uma cobrança e uma mensagem. O convidado defendeu o ataque do NPC no Pages. Passaram as suítes 15–17 e 25–27 e os ensaios com mouse e toque emulado. [Controles, geometria, roteiro e pendências](PROGRESSO.md#27--posicionamento-alcance-e-áreas-de-efeito--em-validação--12122026).

## 12/12/2026 — Etapa 26 · Encontros aleatórios e eventos preparados

- **Encontros e eventos** reúne tabelas por região, janelas de horário, intervalo narrativo, sorteios com o dado da mesa e eventos com elenco preparado. O mestre pode escolher, substituir, ignorar ou confirmar a proposta.
- As verificações opcionais integram o relógio e as viagens. Uma rota com encontro fixo disponível usa o elenco de sua cena preparada. A confirmação transacional aplica a visibilidade de cada integrante e publica o relato autorizado.
- Migração `20261212200428` e entrada `rpg9.js?v=39`. No Laboratório, duas confirmações em conexões sobrepostas retornaram a mesma proposta e produziram um único relato. Passaram a suíte 26, as regressões 23–25 e a interface em desktop e toque emulado. O Pages serviu os cinco arquivos da PR 51. Após recarregar, o convidado leu o relato e viu somente o NPC liberado. [Controles, roteiro, evidências e pendências](PROGRESSO.md#26--encontros-aleatórios-e-eventos-preparados--em-validação--12122026).

## 12/12/2026 — Etapa 25 · Exploração, segredos e descobertas

- **Procurar** e **Investigar** estão na Cena e no chat. O mestre configura portas, saídas, objetos, pontos e informações ocultas. As regras aceitam revelação manual, teste com atributo e ND, carta exigida ou combinação de teste e carta.
- **Segredos da cena** permite liberar testes direcionados, arbitrar propostas e revelar a uma ficha ou ao grupo. A saída conhecida individualmente só libera o deslocamento após o compartilhamento. O dado avulso e os demais modos permanecem disponíveis.
- Migração `20261212193014` e entrada `rpg9.js?v=38`. No Laboratório, a segunda identidade não recebeu segredos nem partes do histórico reservado. Três chamadas concorrentes resolveram um único teste e gravaram uma única descoberta. O Pages serviu os oito arquivos da PR 50 e o convidado autenticado confirmou as descobertas após recarregar. Também houve ensaio desktop e com toque emulado. [Controles, piloto, evidências e pendências](PROGRESSO.md#25--exploração-segredos-e-descobertas--em-validação--12122026).

## 12/12/2026 — Etapa 24 · Exploração em primeira pessoa

- **Cena → Configurar exploração** prepara ambientes, imagens privadas, saídas direcionais e pontos de inspeção ligados aos objetos da Etapa 11. O mestre revela caminhos e redireciona o grupo. Os participantes autorizados exploram juntos e abrem fichas pelos retratos.
- **Explorar localidade** usa a cena vinculada ao destino atual. A posição interna persiste sem alterar viagem ou relógio. O servidor filtra o ambiente, as mídias e os objetos e recusa movimentos repetidos ou desatualizados.
- Migrações `20261212185139` e `20261212190324`, `rpg9-imagens` v7 e `rpg9.js?v=37`. No Laboratório, três pedidos concorrentes produziram um deslocamento. Passaram os testes SQL com mestre e convidado e a interface local em desktop e celular emulado.
- O Pages serviu os dez arquivos de interface da [PR 48](https://github.com/ProfAllanIFBA/rpg-online/pull/48). O convidado autenticado avançou, recarregou a galeria, abriu o baú e voltou ao átrio. O ajuste do chat permitiu ao autor ler o resultado da própria interação após recarregar, limitando a leitura dos demais jogadores ao sucesso ou à falha. [Controles, roteiro, evidências e pendências](PROGRESSO.md#24--exploração-em-primeira-pessoa--em-validação--12122026).

## 12/12/2026 — Etapa 23 · Mapa-múndi e viagens

- **Mapa-múndi** reúne posição do grupo, localidades e rotas com duração narrativa. O mestre prepara, revela, oculta e ajusta a posição. As consultas do jogador filtram localidades e rotas no servidor, incluindo as duas pontas da rota.
- **Revisar viagem** mostra o horário de chegada, os recursos e o encontro preparado. Em uma única transação, **Confirmar viagem** revalida e consome o estoque, avança o relógio e registra a posição e o deslocamento no chat. A cena associada usa a ambientação e a liberação já disponíveis ao mestre.
- Migrações `20261212182424` e `20261212183329`, com entrada da mesa `rpg9.js?v=36`. No Laboratório, a viagem de 30 minutos à fortaleza debitou uma provisão e registrou uma mensagem mesmo com requisições repetidas. O Pages serviu os arquivos da main e o convidado autenticado viu o mapa e o resumo autorizado no chat após recarregar. O Chromium cobriu desktop e toque emulado. Ensaio de mestre no navegador autenticado e aparelho físico pendentes. [Controles, padrões, roteiro e evidências](PROGRESSO.md#23--mapa-múndi-e-viagens--em-validação--12122026).

## 12/12/2026 — Etapa 22 · Personalização e refinamento geral

- **Preferências** reúne temas Escuro, Claro e Medieval, fontes da interface e do chat, tamanho das cartas, modo compacto e tela cheia da mesa. As escolhas ficam por conta no navegador e podem ser restauradas aos padrões.
- A alça de participantes libera espaço para cena e chat. Largura da lateral e altura do histórico são ajustáveis. O chat mantém o envio de mensagens, as pendências e o dado avulso acessíveis na cena com o histórico recolhido.
- Áudio ambiente, volume, indicadores do mapa e feedback visual usam as preferências locais. A redução de movimento do sistema mantém os avisos estáticos.
- Entrada da mesa `rpg9.js?v=35`, sem migração. Os arquivos publicados pela [PR 45](https://github.com/ProfAllanIFBA/rpg-online/pull/45) foram comparados com a main. Passaram os ensaios em Chromium desktop e com toque emulado usando as projeções do Laboratório. No Pages, o convidado manteve as preferências após recarga e troca de cena, abriu a regra da carta e registrou a rolagem avulsa. A sessão autenticada do mestre e o teste físico seguem pendentes. [Controles, padrões, roteiro e evidências](PROGRESSO.md#22--personalização-e-refinamento-geral--em-validação--12122026).

## 12/12/2026 — Etapa 21 · Diário da aventura e missões

- **Diário** reúne objetivos principais e secundários, histórico de progresso, descobertas, locais visitados e recompensas autorizadas.
- O mestre prepara entradas ocultas, revela, oculta, atualiza progresso ou vincula a confirmação de um desfecho de objeto ou diálogo. A conclusão pode revelar o próximo objetivo e entregar cartas no inventário.
- Migração `20261212174342` e entrada `rpg9.js?v=34`. Passaram as suítes 11, 20 e 21 no Supabase. A [PR 44](https://github.com/ProfAllanIFBA/rpg-online/pull/44) foi publicada no GitHub Pages. O convidado concluiu os dois objetivos e recebeu uma unidade da recompensa. A troca de cena e a recarga foram verificadas no site em desktop e celular emulado. [Controles, piloto, evidências e pendências](PROGRESSO.md#21--diário-da-aventura-e-missões--em-validação--12122026).

## 12/12/2026 — Etapa 20 · Diálogos e decisões interativas

- **Cena → Diálogos** permite preparar e liberar um diálogo de NPC com opções diretas ou testes com atributo e ND. Cada opção pode ter custo fixo em PA, requisitos conhecidos e desfechos próprios.
- **Propor ação livre** encaminha a alternativa ao mestre, que resolve narrativamente ou pede um teste. Os resultados autorizados ficam no chat e a decisão reaparece ao retornar à cena. O dado avulso permanece acessível nos dois modos de apresentação.
- Migrações `20261212171214` e `20261212171516`, com entrada `rpg9.js?v=33`. A suíte 20, as regressões de cena e a concorrência passaram no Supabase. No Pages, o convidado concluiu a negociação e enviou a proposta livre. A arbitragem por RPC apareceu no chat. A troca de cena conserva o estado da decisão e aplica a seleção mais recente ao concluir o carregamento em andamento. [Controles, piloto e pendências](PROGRESSO.md#20--diálogos-e-decisões-interativas--em-validação--12122026).

## 12/12/2026 — Etapa 19 · Cenários e ambientação

- **Cena** alterna entre mapa tático e ilustração. O mestre prepara e revela descrição, ilustração, até seis retratos e um áudio MP3 opcional. Cada participante controla reprodução e volume. Chat, rolagem avulsa, ficha, barra de combate e feedback permanecem disponíveis.
- Arquivos narrativos têm leitura autenticada pela função de mídia. A projeção e o download respeitam sessão, elenco, apresentação e revelação. O tabuleiro e suas posições voltam ao alternar.
- Migração `20261212164747`, função `rpg9-imagens` v6 e entrada da mesa `rpg9.js?v=30`. Suíte 19 e regressões 13 e 15–18 passaram no Supabase. Chromium verificou desktop e toque emulado. O GitHub Pages publicou a [PR 40](https://github.com/ProfAllanIFBA/rpg-online/pull/40) e o convidado deixou uma jogada avulsa real no chat do piloto. [Controles, piloto, evidências e pendências](PROGRESSO.md#19--cenários-e-ambientação--em-validação--12122026).

## 12/12/2026 — Cena do RPG 9 · Visão compacta

- Zoom de 75% e 50% com pinos compactos, abreviações, siglas e indicadores no personagem selecionado. O mestre pode configurar **Nome curto no mapa** para NPCs e criaturas. O rótulo acompanha a visibilidade do pino e as consultas mantêm o nome completo autorizado. [Roteiro e validação](PROGRESSO.md#visão-compacta-e-nome-curto-no-mapa--12122026).

## 12/12/2026 — Refinamento da cena do RPG 9

- **Editar ficha** no avatar e na ficha de jogo abre o editor existente com a autorização vigente.
- **Mostrar indicadores** alterna a apresentação dos pinos por conta. O mapa oferece 75%, 50% e **Enquadrar mapa**.
- A escolha nominal de pinos sobrepostos e o nome do alvo na confirmação corrigem AG1-01. [Roteiro de teste e cobertura](PROGRESSO.md#refinamento-da-cena--em-validação--12122026).

## 12/12/2026 — Auditoria Geral 1 · Revisões da base e Etapas 01–18

- [Relatório da auditoria](AUDITORIA_GERAL_1.md) da versão `435d4d1`, conferida no Pages e no Supabase. Inclui partida de ponta a ponta, regressões, concorrência, sigilo, Etapa 18, medições em desktop e limites da emulação de celular.
- Registrados dois achados médios e dois baixos no [progresso](PROGRESSO.md). Correções reservadas a trabalhos próprios. Nenhuma alteração funcional, migração ou instalação de piloto.

## 12/12/2026 — Etapa 18 · Eventos e feedback visual

- Feedback local para variações autorizadas de reservas, condições e estado do avatar, mudança de turno ou vez e novas rolagens do chat. **Feedback visual** oferece **Completo**, **Reduzido** e **Desligado**, com preferência por conta e respeito à redução de movimento do sistema.
- No desktop, o painel compacto de participantes pode ser recolhido pela alça e libera 184 px para a área principal. O navegador guarda a escolha por conta. Contagem, presença, lista de NPCs e controles da mesa continuam disponíveis.
- Verificados os perfis de mestre e jogador no Supabase e no Chromium, com testes de desktop e celular emulado, sigilo, reconexão, deduplicação, preferências e regressão em genérico e GURPS. A orientação e a rolagem avulsa estão no chat do Pátio de treino do Laboratório. [Roteiro, evidências e limites](PROGRESSO.md#18--eventos-e-feedback-visual--em-validação--12122026).
- [Publicação verificada](https://github.com/ProfAllanIFBA/rpg-online/pull/36). A conta convidada, no site publicado em desktop, conferiu o recolhimento e a expansão da lateral e a persistência das duas preferências após recarga.

## 12/12/2026 — Planejamento · Painel lateral de participantes na Etapa 18

- Incluído no escopo da Etapa 18 o painel compacto e recolhível no desktop, com preferência local individual, liberação de espaço para a cena e preservação das funcionalidades e da responsividade. Acrescentados critérios de validação no [Plano Diretor](PLANO_DIRETOR_RPG9.md#etapa-18--eventos-e-feedback-visual). Ajuste exclusivamente documental; implementação pendente, sem mudança de numeração, complexidade ou modelo recomendado.

## 12/12/2026 — Etapa 17 · Interface de combate e barra de habilidades

- Barra na cena com seleção de ficha, miniaturas, custos atuais, recursos, bloqueios e encerramento de turno pelo mestre. Preparo e repetição reutilizam a ficha visual e os alvos do mapa.
- Avatar, barra e chat usam a mesma defesa ou resistência, com identificação da origem e do alvo, custo e Resposta aberta. O mestre pode ajustar ou pedir nova rolagem. Habilidades estruturais podem oferecer defesa.
- A migração `20261212133738` preserva as opções de defesa do acerto original, valida a compatibilidade no servidor e integra a descrição à Resistência Avulsa. Cartas antigas mantêm as opções anteriores.
- Demonstrações no Pátio de treino, testes SQL e concorrência no Supabase e interface em Chromium local. [Roteiro, evidências e limites](PROGRESSO.md#17--interface-de-combate-e-barra-de-habilidades--em-validação--12122026). Em validação.
- [Publicação verificada](https://github.com/ProfAllanIFBA/rpg-online/pull/35). A conta convidada no site confirmou duas defesas simultâneas, recarga, arbitragem recebida, seleção pelo mapa e cancelamento sem gasto. Participação temporária revertida.

## 12/12/2026 — Planejamento · Revisão focal após a Etapa 45

- Registrada uma revisão focal entre as Etapas 45 e 46, acionada se os testes revelarem falhas de integração entre automação, histórico, desfazer e ações improvisadas. A recomendação é GPT-6.3 Astra High em velocidade Padrão. [Critérios e escopo](PLANO_DIRETOR_RPG9.md#revisão-focal-após-a-etapa-45)

## 12/12/2026 — Planejamento · Auditorias Gerais 1 e 2

- Inserida a **Auditoria Geral 1** entre as Etapas 18 e 19, com revisão cumulativa da base e das Etapas 01–18.
- Inserida a **Auditoria Geral 2** entre as Etapas 31 e 32, com revisão cumulativa até a Etapa 31, incluindo regressões e verificação das correções da primeira auditoria.
- Ambas estão planejadas como marcos de revisão com GPT-6.3 Astra Extra High em velocidade Padrão. O registro conserva as 51 etapas, as 14 fases e a revisão final da Etapa 51. [Escopo e entregas](PLANO_DIRETOR_RPG9.md#auditorias-gerais-do-projeto).

## 12/12/2026 — Etapa 16 · Mapa com indicadores de jogo

- Os pinos mostram retrato, seleção, alvo preparado, personagem da vez, condições autorizadas e indicação de fora de combate. As barras de FV, FM e FE usam as permissões da ficha. Terceiros podem ver o estado geral permitido e as condições públicas.
- O Supabase valida o controle e a posição na sala e na cena. A vez liberada controla o movimento dos jogadores. O arraste envia a posição final. A sincronização do RPG 9 pede a cada cliente a visão autorizada do mapa.
- As suítes 05 e 12–16 passaram. O mapa e a ficha foram exercitados em Chromium local com mouse e toque emulado, usando as respostas do Supabase. A sessão convidada no site publicado confirmou a atualização em tempo real, o arraste, a recarga e o alvo preparado. A demonstração está no chat do Pátio de treino. [Roteiro, testes e limites](PROGRESSO.md#16--mapa-com-indicadores-de-jogo--em-validação--12122026).

## 12/12/2026 — Etapa 15 · Visibilidade dinâmica das informações

- O mestre controla **Estado geral**, reservas, atributos, estruturas e divulgação de usos na seção **Visibilidade** da ficha de jogo. As condições conservam os controles **Mostrar na Cena** e **Ocultar da Cena**.
- O Supabase separa as consultas de terceiros da ficha completa. A autorização vale para a cena, a ampliação, as miniaturas, as ações recentes e o chat. Mensagens automáticas sem resumo seguro ficam reservadas. O histórico integral continua com o mestre.
- No Pátio de treino, **Personagem Etapa 15** demonstra **Ferido → 7/12 FV → Ferido**. As suítes 05 e 12–15 passaram. O navegador local usou os dados da mesa com sessão e notificações simuladas. [Roteiro, padrões, testes e limitações](PROGRESSO.md#15--visibilidade-dinâmica-das-informações--em-validação--12122026).

## 12/12/2026 — Planejamento · GPT-6.3 Astra

- Nas etapas atribuídas ao Astra, o GPT-6.3 passa a ser a primeira opção com os esforços High e Extra High já definidos. As etapas Sol Medium e Sol High conservam suas recomendações.
- A revisão considera a franquia incluída no Work e no Codex em velocidade Padrão. A alteração é documental e mantém o escopo, a ordem e o estado das 51 etapas. [Plano Diretor](PLANO_DIRETOR_RPG9.md#recomendações-de-modelos--12122026).

## 11/12/2026 — Etapa 14 · Miniaturas e visualização das cartas

- Ficha, cena e chat abrem cartas autorizadas em um painel HTML que mantém o mapa e o chat disponíveis. Personagem, raça e arquétipo ganham ampliação própria. As regras completas e os controles de jogo permanecem na ficha.
- O cabeçalho usa PA base e limites compactos. Na ficha, a contagem de cargas disponíveis pertence ao exemplar. A prévia, a ampliação e a impressão compartilham o conteúdo da carta. O molde comum de 64 × 89 mm sinaliza quando a regra completa segue no anexo.
- As suítes 12–14 passaram no Supabase. A demonstração está no **Pátio de treino** do Laboratório. Foram conferidos os controles a 390 e 1280 px, a prévia do editor e o PDF. [Roteiro, testes e limitações](PROGRESSO.md#14--miniaturas-e-visualização-das-cartas--em-validação--11122026).

## 11/12/2026 — Etapa 13 · Ficha visual de personagens, NPCs e criaturas

- A ficha de jogo reúne retrato, FV/FM/FE/PA, PE, atributos efetivos, estruturas, condições, equipamentos, cartas e habilidades. O avatar e **Personagens da cena** abrem o mesmo painel. Cartas e habilidades usam o motor existente e apresentam regras, custos, doses, cargas, recargas e bloqueios.
- Clique direito e **Opções** no toque permitem consulta por personagem, seleção de alvos e escolha entre defesas e resistências pendentes. O jogador consulta cartas reveladas pelo avatar e conserva o painel de condições próprias e de ajuda. O mestre conserva a visão geral e os controles de arbitragem.
- As regressões de autorização, leitura sem custo e resolução passaram no Supabase. A demonstração ficou no **Pátio de treino** do Laboratório com a conta convidada existente. A aprovação do proprietário está pendente. [Roteiro, testes e limitações](PROGRESSO.md#13--ficha-visual-de-personagens-npcs-e-criaturas--em-validação--11122026).


## 11/12/2026 — Planejamento · Documentação enciclopédica e ampliação para 51 etapas

- Por autorização do proprietário, nova Etapa 50 dedicada à referência pública abrangente para mestres, autores e IAs externas, com configurações, exemplos reproduzíveis, testes, limites, Markdown modular, índice/llms.txt, consolidação e PDF pesquisável; sem dependência de IA integrada ou API paga.
- A antiga Etapa 50 passa integralmente à Etapa 51, incluindo revisão da enciclopédia conforme a release. Mantidas as etapas 01–49 e as 14 fases. Os manuais concisos e as cartas autossuficientes permanecem.
- Ambas as etapas recomendam GPT-6.2 Astra Extra High. As etapas anteriores devem registrar informações verificáveis para apoiar a documentação, sem exposição de dados privados.
- Atualizados Plano Diretor, AGENTS, PROGRESSO, README e CHANGELOG. Alteração exclusivamente documental, sem implementação da enciclopédia, mudança de código, banco ou testes funcionais.

## 11/12/2026 — Planejamento de ações e reações contextuais · Etapas 13, 17 e 45

- Por solicitação do proprietário, a Etapa 13 prevê acesso contextual pelo avatar às respostas pendentes da Etapa 12, preservando consulta, seleção de alvo e controle autorizado.
- A Etapa 17 amplia a interface de combate com opções pertinentes ao ataque, magia ou efeito, custos e disponibilidade, seleção da pendência e Resposta aberta com arbitragem no chat; mantém resolução manual e reutiliza o motor existente. Complexidade elevada para alta; recomendação de modelo alterada de Sol High para Astra High.
- A Etapa 45 amplia a Resposta aberta para ações e reações improvisadas, consequências estruturadas e reutilização opcional de regras; mantido Sol High, assim como na Etapa 13.
- Alteração exclusivamente documental, sem renumerar etapas, reabrir a implementação da Etapa 12 ou alterar código/Supabase. Nenhum teste funcional novo; a aprovação formal da Etapa 12 permanece conforme o registro de progresso.

## 11/12/2026 — Etapa 12 · Interface integrada de jogo

- A cena reúne elenco e PA para o mestre, uso direto de cartas e habilidades para o jogador, seleção de alvos pelos pinos e ajuda a condições. O resumo das cartas no chat permite expandir as parcelas da jogada.
- Defesas e resistências de cartas aceitam Resistência Avulsa. O mestre pode confirmar, ajustar ou pedir outra rolagem na mensagem. A tentativa substituída permanece no histórico e o motor cobra a carta uma vez.
- A demonstração está aberta no **Pátio de treino** do Laboratório. As verificações abrangeram duas conexões concorrentes, permissões e interface a 390 e 1280 px. A aprovação do proprietário está pendente. [Roteiro, resultados e limites dos testes](PROGRESSO.md#12--interface-integrada-de-jogo--em-validação--11122026).

## 11/12/2026 — Etapa 11 · Interações automatizadas com o cenário

- Portas, baús e armadilhas ganharam pinos na cena. O mestre configura soluções por posse, teste ou combinação, consequências, recompensa e alcance. O jogador interage pelo mapa ou pela lista de objetos e rola os testes no chat.
- A tentativa improvisada aceita decisão manual ou teste com atributo, ND e minutos definidos pelo mestre. A resolução revalida o objeto e a ficha e usa os motores de efeitos, relógio e inventário na mesma transação.
- Passaram as suítes 09, 10 e 11 e o teste com duas confirmações simultâneas da conta convidada. O chat do Laboratório guarda as aberturas, a falha e o arrombamento. A conta convidada conferiu o estado persistido no site publicado. Na Mesa principal há outro baú fechado para experimentar. A aprovação do proprietário segue pendente. [Roteiro e resultados](PROGRESSO.md#11--interações-automatizadas-com-o-cenário--em-validação--11122026).

## 10/12/2026 — Etapa 10 · Comportamento semiautomático de NPCs

- O mestre configura ações, limiares de FV/FM/FE e defesa opcional em **Cena → Comportamento de NPCs**. Pode trocar a sugestão ou o alvo, confirmar, desativar e continuar manualmente.
- A prévia verifica as regras de cartas e habilidades sem gastar recursos. A confirmação revalida a escolha e usa o motor de cartas ou de defesa. No teste concorrente, houve uma ação e um único débito.
- O piloto **Personagem Etapa 10** e a demonstração da FV 14 → 13 estão no Laboratório de Testes. Passaram a suíte 10, as regressões registradas e os testes locais dos controles em duas larguras. A validação autenticada na interface pelo proprietário está pendente. [Roteiro e evidências](PROGRESSO.md#10--comportamento-semiautomático-de-npcs--em-validação--10122026).

## 10/12/2026 — Etapa 09 · Inventário, equipamentos e recompensas

- Cartas equipáveis indicam local de uso, ocupação e requisitos de atributo Base. O servidor valida as mudanças de equipamento e o uso. O mestre pode autorizar exceções por exemplar e o vínculo obrigatório continua protegendo a carta.
- **Fichas → Avançado → Anatomia** configura partes presentes e capacidades nos modelos e nas fichas. Modelos repassam a anatomia às fichas criadas a partir deles. Equipamentos antigos sem local mantêm suas regras.
- O mestre configura e entrega espólios e concede cartas de recompensa pela ficha. A derrota libera o lote uma vez. A entrega, o estoque e as transferências mantêm as permissões e a exclusão de cartas estruturais.
- As migrações `20261211015321` e `20261211015459` foram aplicadas. A suíte 09, as regressões, o teste de entrega concorrente e a verificação da exportação passaram. Há um resumo no chat do Laboratório e evidências na cena da etapa. [Roteiro e validações](PROGRESSO.md#09--inventário-equipamentos-e-recompensas--em-validação--10122026).

## 10/12/2026 — Revisão 00-E · Dado único configurável e notação

- **Controle da mesa → Dado fundamental** oferece ao mestre uma configuração persistente de 3 a 9.999 faces, com d20 como padrão e prévia das três faixas.
- `1d` usa o valor natural e `1d*` usa o valor da faixa definido na carta. Cartas, fichas, editores e impressão apresentam essa notação. O servidor registra o dado usado e mantém o dado de ações e testes em andamento, inclusive nas defesas e nas resistências derivadas.
- Aplicada a migração `20261210222500`. A mesma carta demonstrou d7, d10 e d20 no Laboratório. Passaram os testes SQL de permissões, isolamento, persistência, continuidade e regressão. O Laboratório voltou ao d20. [Verificações e roteiro](PROGRESSO.md#revisão-00-e--dado-único-configurável-e-notação--em-validação--10122026).

## 05/12/2026 — Planejamento da Revisão 00-E · Dado único configurável e notação

- Registrada a decisão do proprietário de usar um único dado fundamental para todas as rolagens: `1d` para valor natural e `1d*` para conversão pelas faixas da carta, sem escolha de dado por jogada.
- Planejado ajuste experimental por mesa pelo mestre, com X=20 vigente, preservação de NDs, históricos e ações iniciadas, e testes de isolamento, permissões e compatibilidade. Prioridade: antes da Etapa 09, sem renumeração das 50 etapas.
- Alteração exclusivamente documental; nenhuma implementação ou validação funcional realizada.

## 04/12/2026 — Etapa 08 · Fabricação, reparação e consumíveis

- **Oficina** cadastra receitas de fabricação e reparação com ingredientes, duração, teste opcional e resultado. O relógio entrega a produção no marco previsto e aplica o reparo até o máximo de Estrutura. O estado persiste na ficha e na Oficina.
- **Usar carta** desconta as doses ou cargas configuradas junto com os demais custos. O exemplar vazio segue o destino configurado e o vínculo obrigatório. A confirmação da ação e os ajustes manuais continuam disponíveis.
- Migrações `20261204040519` e `20261204052650` aplicadas no Supabase. Passaram a suíte 08, nove suítes de regressão e as submissões concorrentes de fabricação, reparação, avanço e última tocha. O chat do Laboratório tem o resumo e a cena **Etapa 08 · Oficina** tem o histórico da reparação e das tochas. O Chromium verificou recarga e controles com estados do Supabase e envio simulado. A publicação no GitHub Pages foi confirmada. Login e envio dos formulários pela plataforma publicada e aprovação do proprietário permanecem pendentes. [Roteiro e evidências](PROGRESSO.md#08--fabricação-reparação-e-consumíveis--em-validação--04122026).

## 03/12/2026 — Etapa 07 · Relógio narrativo

- **Turnos e efeitos** mostra o calendário e permite ao mestre avançar minutos, horas e dias. O servidor processa vencimentos e recargas em ordem de tempo. Um avanço reenviado com a referência antiga é recusado.
- A mesma agenda recebe efeitos manuais, consequências de cartas comuns e habilidades estruturais, e gatilhos. A duração começa na ativação, inclusive quando o mestre antecipa o efeito. A confirmação, a resistência e os custos seguem o uso original.
- **Primeiros Socorros** limita o uso por pessoa atendida e volta a liberar o alvo no dia seguinte. O alvo é escolhido no uso e preservado na confirmação.
- A migração `20261204032126_rpg9_relogio_narrativo.sql` foi aplicada. A suíte 07, oito suítes de regressão e os controles em Chromium a 390 e 1280 px com dados simulados passaram. A cena **Etapa 07 · Relógio narrativo** guarda a demonstração detalhada e o chat principal do Laboratório tem o resumo. Validação de ponta a ponta com login e aprovação do proprietário pendentes. [Roteiro e evidências](PROGRESSO.md#07--relógio-narrativo--em-validação--03122026).

## 03/12/2026 — Etapa 06 · Tipos de dano, imunidades e vulnerabilidades

- Cartas comuns e estruturais aceitam etiquetas distintas para dano, resistência e desfechos. Raças, arquétipos, criaturas e equipamentos podem conceder imunidade, redução, amplificação, ajuste de resistência e proteção contra condições. As regras são exibidas conforme os acessos à carta, ficha e condição.
- O dano considera imunidade, redução, amplificação e Estrutura nessa ordem, por alvo. Os desfechos independentes conservam as próprias etiquetas e condições de aplicação. O mestre pode ignorar a proteção ao adicionar um efeito manual.
- Migração \`20261204021205_rpg9_afinidades_dano_efeitos.sql\` aplicada. **Personagem Etapa 06**, **Placa de prova**, **Chama de prova**, **Estilhaço de gelo** e **Névoa imobilizante de prova** estão no Laboratório de Testes, com a conta convidada e a ficha **Allan1** existentes.
- Passaram a suíte 06, sete suítes de regressão e o ensaio de interface a 390 e 1280 px com dados simulados. Validação prática e aprovação do proprietário pendentes. [Roteiro e evidências](PROGRESSO.md#06--tipos-de-dano-imunidades-e-vulnerabilidades--em-validação--03122026).

## 03/12/2026 — Conclusão da Etapa 05 e planejamento da consulta pela cena

- O proprietário confirmou a conclusão da Etapa 05. A Etapa 06 é a próxima na sequência.
- O plano diretor detalha o painel de condições em que o jogador pode atuar na Etapa 12, a consulta de cartas reveladas e condições pelo avatar na Etapa 13 e a visibilidade de reservas e atributos na Etapa 15. A visão geral de cartas e condições fica disponível ao mestre. Registro documental.

## 03/12/2026 — Etapa 05 · Aviso de PA insuficientes na ajuda

- A ajuda de aliado fica visível e desativada quando os possíveis ajudantes estão sem PA suficientes. O aviso mostra o custo e o saldo disponível. O Chromium a 390 e 1280 px verificou a ajuda com saldo baixo, PA reservados, ajuda gratuita e a seleção de ajudantes pelo mestre.

## 03/12/2026 — Etapa 05 · Texto de escape e de ajuda

- Ficha, diálogo e histórico identificam quem tenta escapar por conta própria ou quem ajuda outro personagem. A cena lista as condições ao lado das cartas e o editor marca o tipo para remoção por carta como opcional.
- Migração `20261204010510_rpg9_textos_escape_e_ajuda.sql` aplicada. Os textos foram verificados na suíte SQL 05 e em Chromium a 390 e 1280 px.

## 03/12/2026 — Etapa 05 · Ajuda com teste e recuperação por turnos

- A ajuda externa por condição passou a oferecer modo automático ou teste com atributo do ajudante e ND própria ou herdada. O chat registra o teste e seu desfecho. Condições antigas com custo de ajuda continuam em modo automático.
- A ajuda bem-sucedida pode liberar o alvo na hora ou programar a recuperação em turnos, respeitando vencimentos mais próximos. O alvo em recuperação agendada fica indisponível para outra ajuda. A duração natural da condição e a arbitragem do mestre continuam disponíveis.
- Migrações `20261204004928_rpg9_ajuda_com_teste_e_recuperacao.sql` e `20261204004954_rpg9_ajuda_validar_teste_pendente.sql` aplicadas. Suíte 05 no Supabase e ensaio Chromium a 390 e 1280 px aprovados. [Roteiro no Laboratório](PROGRESSO.md#complemento-da-etapa-05--ajuda-externa-e-recuperação-por-turnos).

## 03/12/2026 — Etapa 05 · Recuperação e encerramento de condições

- A ficha oferece teste de escape com atributo, ND, custo em PA e limite configuráveis. O Supabase valida a condição e o alvo, registra a tentativa e garante cobrança única em reenvios. O sucesso libera o alvo selecionado sem retirar o efeito dos outros alvos.
- Ajuda direta e remoção por carta ou habilidade usam o ciclo de vida dos efeitos. O mestre mantém o encerramento manual. O chat registra escape, ajuda, remoção e encerramento.
- Migração `20261203212511_rpg9_recuperacao_condicoes.sql` aplicada. **Personagem Etapa 05**, **Imobilização** e **Soltar amarras** disponíveis no Laboratório de Testes com a conta e a ficha **Allan1** já existentes. Passaram a suíte 05, o ensaio com duas requisições simultâneas e seis suítes de regressão. Validação manual e aprovação pendentes. [Roteiro e evidências](PROGRESSO.md#05--recuperação-e-encerramento-de-condições--em-validação--03122026).

## 03/12/2026 — Planejamento da Etapa 07 · Efeitos de ação retardada

- Por solicitação do proprietário, incluir na Etapa 07 a latência de ativação em turnos ou tempo narrativo, independente da duração, compartilhada entre cartas comuns, habilidades estruturais, gatilhos e aplicação pelo mestre.
- Efeitos pendentes não produzem consequências antes do marco; ativação única, cancelamento/antecipação autorizados, duração a partir da ativação, compatibilidade com latência zero e critérios de validação registrados no [plano diretor](PLANO_DIRETOR_RPG9.md#etapa-07--relógio-narrativo).
- Revisão exclusivamente documental. Etapa 07 permanece planejada; não reabrir a Etapa 04 nem modificar código, banco, numeração ou regras numéricas.

## 03/12/2026 — Etapa 04 · Condições restritivas

- A conta convidada já cadastrada no Laboratório de Testes pode usar a Centelha de treino e a Postura de treino na própria ficha. O cenário foi verificado pelo servidor com a identidade do jogador e as jogadas de teste foram revertidas.

- Efeitos podem bloquear uma carta, habilidade estrutural, categoria ou ação, ajustar PA e impedir movimento ou recuperação. A ficha e os controles mostram o motivo, e o servidor aplica a restrição conforme a duração do efeito.
- O mestre pode autorizar uma execução da ação bloqueada. A autorização vale naquele turno e cena e é consumida na mesma transação da ação. O efeito permanece ativo para as outras ações.
- Migração `20261203173152_rpg9_condicoes_restritivas.sql` aplicada. Personagem Etapa 04, Centelha de treino e Postura de treino cadastrados no Laboratório de Testes. Suíte 04 e cinco suítes de regressão aprovadas no Supabase. O proprietário aprovou a etapa em 03/12/2026 após conferir que o diálogo de defesa oferece **Receber sem defesa** quando **Defender** está bloqueado. [Roteiro e evidências](PROGRESSO.md#04--condições-restritivas--aprovada--03122026).

## 03/12/2026 — Etapa 03 · Gatilhos automáticos

- Cartas comuns e estruturais passam a configurar evento, portador ou oponente e efeito no mesmo motor. O mestre conserva a confirmação das consequências do ataque e pode encerrar condições na mesa.
- O **Escudo de revide** está equipado no **Personagem Etapa 03** do **Laboratório de Testes**. Ao aparar com sucesso, o escudo aplica **Desequilibrado** ao atacante e o chat mostra a referência do efeito.
- A migração `20261203151027_rpg9_gatilhos_automaticos.sql` foi aplicada. Duas respostas concorrentes produziram um único aparo e um único efeito. As cinco suítes SQL e as verificações de interface passaram. A Etapa 03 aguarda validação manual. [Roteiro e evidências](PROGRESSO.md#03--gatilhos-automáticos--em-validação--03122026).

## 03/12/2026 — Sala padrão para testes manuais

- A sala **Laboratório de Testes**, antes chamada **Laboratório 02 · Espada piloto**, passa a receber os próximos pilotos. Os roteiros usam o nome atual e a suíte da Etapa 02 localiza a sala pela carta piloto, inclusive após renomeação.

## 03/12/2026 — Seleção de personagens da cena e intervenção do mestre

- Etapa 12: acesso principal **Personagens da cena** para o mestre, listando personagens jogadores, NPCs e criaturas presentes com PA atual/total; jogador mantém **Usar carta**.
- Etapas 13 e 17: lista e avatar abrem a mesma ficha de jogo; cartas, custos, disponibilidade e PA acompanham o personagem selecionado.
- Etapa 43: distinguir uso de cartas, com custos normais, de aplicação ou remoção direta de consequências pelo mestre (ex.: Cegueira), sem débito de PA ou contador de usos do alvo, inclusive com saldo zero.
- Revisão exclusivamente documental, com critérios de aceitação acrescentados. As quatro etapas permanecem planejadas; numeração, código, banco e regras numéricas preservados.

## 03/12/2026 — Etapa 02 · Dano e consequências independentes

- Cartas comuns e habilidades estruturais aceitam múltiplas consequências por uso. O mestre pode configurar alvos, efeitos diretos e resistências com desfechos e durações próprios. A carta, a ficha e a confirmação mostram essas regras.
- Espada do torpor equipada no Laboratório 02. O acerto confirmado aplica dano e libera o teste de V contra ND 12. Somente a falha acrescenta Torpor por dois turnos.
- Migração `20261203142610_rpg9_consequencias_independentes.sql` aplicada. Suítes SQL e teste de recarga e confirmação simultânea executados. O proprietário testou a espada na plataforma e aprovou a Etapa 02 em 03/12/2026. O NPC **Personagem Etapa 02** está disponível no Laboratório 01-B para repetir o teste com a conta já cadastrada. [Roteiro e evidências](PROGRESSO.md#02--dano-e-consequências-independentes--aprovada--03122026).

## 03/12/2026 — Fluxo da ficha e validação de resistência

- Na Etapa 12, **Validar com ajuste** preserva dado e atributo, registra o ajuste e resolve pelo total corrigido. **Refazer** reabre o teste com o atributo correto e uma nova rolagem.
- As etapas 13 e 17 preveem abrir a ficha de jogo pelo avatar do mapa, jogar a partir das cartas e repetir uma ação preparada com os recursos atuais. Alteração documental do plano.

## 03/12/2026 — Planejamento da Resistência Avulsa

- A Etapa 12 prevê uma resposta avulsa com escolha de atributo e carta opcional. O mestre pode confirmar ou pedir que se refaça a resistência pelo chat.
- A Etapa 06 trata dos bônus aplicáveis por tipo de dano ou efeito. A Etapa 44 cobre correções após a consequência aplicada. Registro documental de funcionalidades planejadas.

## 03/12/2026 — Documentação canônica e planejamento de equipamento

- A branch main reúne as instruções do projeto. AGENTS.md incorpora o fluxo por etapa, os modelos recomendados e a organização das conversas do guia operacional.
- O plano v1.2 registra os espaços de equipamento na Etapa 09, a recarga na 07, o consumo na 08, os controles na 12 e a notação impressa e digital na 14. Limites de equipamento e de uso ficam ligados às cartas. A sessão mantém a alternativa manual e a correção pelo mestre.
- A Etapa 09 prevê local de uso por item equipável e a opção **Avançado → Anatomia** para modelos de personagem, NPC e criatura. A Etapa 46 reutiliza essa configuração no bestiário.
- Alteração documental. A implementação dos espaços e da nova notação permanece planejada. O ajuste de PA já publicado fica registrado na entrada abaixo.

## 03/12/2026 — Ajuste de PA nas cartas de combate existentes

- Cinco espadas do laboratório 01-B passam a usar o custo progressivo da categoria de ataque. O Escudo de ferro e a Espada de ronda já cadastrados passam a compartilhar a progressão da categoria Defesa ao usar o equipamento. Com base de 0 PA, a sequência no turno é 0, 1, 2, 4 e assim por diante.
- A defesa pela rolagem avulsa continua disponível sem débito ou incremento do contador. Com A como atributo da defesa, a esquiva é `1dX + A`. A ficha e a impressão mostram a regra das cartas ajustadas. A seleção de defesa e reação mostra o custo atual.
- Migração `20261203131049_rpg9_cartas_de_combate_progressivas.sql` aplicada. Passaram as suítes SQL de PA em combate, 01-A e 01-B. [Evidências e roteiro](PROGRESSO.md#ajuste-de-pa-nas-cartas-de-combate--03122026).

## 02/12/2026 — Etapa 01-B · Maldições e vínculos obrigatórios

- Cartas comuns podem vincular-se a uma ficha ao receber, equipar, usar ou por ordem do mestre. A ficha indica o estado ativo e oferece liberação individual ao mestre. Uma transferência posterior pode ativar o gatilho de recebimento no destino.
- A migração `20261203022855_rpg9_vinculos_obrigatorios.sql` protege desequipar, guardar, descartar e transferir, inclusive quando a movimentação seria indireta por importação ou bloqueio de acesso. Mantém os custos de uso, espaços e ajustes de equipamento no motor existente. A ficha recebe o sinal no estoque já carregado.
- Laboratório separado com quatro variantes de espada amaldiçoada, uma espada comum e um anel que aplica −1 C ao equipar. Suítes SQL 01-A e 01-B passaram no Supabase. Interface verificada em Chromium com estados de mestre e jogador. O teste com duas contas autenticadas e a aprovação do proprietário seguem pendentes. [Roteiro e evidências](PROGRESSO.md#01-b--em-validação--02122026).

## 02/12/2026 — Etapa 01-A · Raça, arquétipo e Guerreiro piloto

- Cadastro de raça e arquétipo por sala, características passivas e múltiplas habilidades por modelo. Vínculos opcionais na criação ou por alteração autorizada do mestre. Cópia de NPC com ficha e saldos próprios.
- Área permanente da ficha com regras, custos, condição de disponibilidade, seleção de alvo e uso direto. As habilidades usam o motor existente de PA, reservas, rolagem, defesa, consequência e histórico. O estado da sala entrega cada modelo autorizado uma vez; a consulta da ficha aproveita esse estado.
- Separação do inventário e validação no servidor, inclusive na importação de IDs, movimentação comum, criação de vínculo e uso de habilidades. As fichas antigas recebem vínculos vazios. As migrações aplicadas foram 20261202134937, 20261202140039 e 20261202140256.
- Conteúdo experimental cadastrado somente no laboratório 01-A. Evidências do ataque, validações de permissão, regressões e roteiro de uso em [Progresso](PROGRESSO.md). Etapa 01-A em validação pelo proprietário.

Este histórico registra mudanças a partir da Etapa 00; não pretende reconstruir todas as mudanças anteriores.

## 2026-12-02 — Revisão 00-D: plano diretor v1.1

- Antecipação do núcleo de cartas estruturais de raça/arquétipo e do Guerreiro piloto à Etapa 01-A. Habilidades vinculadas visíveis, fora do sorteio, com PA e demais custos de uso; teste prático na primeira entrega. Maldições preservadas em 01-B. 50 etapas, 14 fases e numeração mantidas.
- Autossuficiência das cartas e ficha com regras completas; manual conciso de regras universais; consulta autorizada de habilidades conhecidas e ação narrativa possível sem carta. Revisados escopos e critérios das etapas relacionadas, incluindo biblioteca, interface, automação, progressão, impressão e lançamento. Exemplo Guerreiro (Firmeza e Golpe treinado) exclusivamente experimental; dimensões e balanceamento definitivos não fixados.
- Alteração apenas de documentação, sem código, migração ou dados de campanha. Validação estrutural: 50 etapas consecutivas, 14 fases, correspondência com PROGRESSO.md. Próxima entrega: 01-A. Não declarar piloto implementado antes da execução e validação.

## 2026-12-02 — Revisão 00-C: ganho variável de PE

- Ganho por novo nível: máximo de 2 e piso(nível/2), por padrão. Configuração por mesa pelo mestre: quantidade fixa ou proporcional com mínimo e divisor. Formação inicial e saltos somam os ganhos de cada nível; saldos confirmados e maior nível alcançado preservados; sem recálculo retroativo.
- Interface de regras de formação com prévia de ganhos até nível 10; orçamento de formação e exportação Excel ajustados. Cartas, PA, reservas, dX e custo progressivo inalterados.
- Migração `20261202113034_rpg9_pe_variavel.sql` aplicada. SQL confirmou 27 PE entre níveis 1 e 10, 19 entre 5 e 10, ganho fixo, saltos, ausência de crédito duplicado e rejeição de divisor zero; testes com alterações revertidas. Sintaxe JS verificada; validação prática no navegador pendente.

## 2026-12-02 — Revisão 00-B: PE e nível das cartas

- +2 PE por novo nível; custo de cada aumento Base igual ao valor pretendido, mínimo 1, inclusive formação nova. Saldo acumulável; redução e recuperação de nível não concedem PE novamente. Fichas confirmadas preservadas; mestre mantém edição manual.
- `uso.nivel_minimo` (1–999; padrão 1) reaproveita o formato de cartas, banco e importação. Jogadores podem possuir cartas no Monte sem nível suficiente; Mão, equipamento, sorteio e uso sujeitos ao requisito; NPCs e ações básicas isentos. Nível na ficha/cartas e no topo da impressão. Todas as 20 cartas existentes mantidas em nível 1 para preservar a campanha.
- Migração `20261202101716_rpg9_evolucao_nivel.sql` aplicada. Testes SQL verificaram custo 4→5=5, 5→6=6 e 2→5=12, crédito de seis PE por três níveis, compra, saldo insuficiente, não duplicação, restrição na Mão e isenção de NPC; dados de teste revertidos. Sintaxe JS conferida; teste ponta a ponta pendente. Sem alteração de PA ou dX.

## 2026-12-02 — Revisão 00-A: dado fundamental dX (X=20)

- Novo dado fundamental definido pelo proprietário; `rpg9.dado_faces()` centraliza X=20 e o servidor controla rolagens. Faixas I/II/III preservam 30%/40%/30%; redutor de faixa proporcional. Cartas usam notação dX.
- Migração `20261202101007_rpg9_dado_dx.sql` aplicada; histórico e testes previamente criados mantêm d10. NDs cadastradas, atributos, PA e pontos de evolução não foram alterados. Novos formulários sugerem ND de referência recalibrada. GURPS e genérico preservados.
- Validação: SQL enumerou faixas dos dois dados, 2.000 rolagens dentro dos limites; X=20 e ausência de random()*10 no schema RPG 9 confirmados. Verificação sintática das nove unidades JS adaptando imports/import.meta ao parser; teste ponta a ponta no navegador pendente. Desgaste por 1 natural mantém gatilho literal (5% com d20).

## 2026-12-02 — Etapa 00: constituição do projeto

- Plano diretor canônico com 50 etapas em 14 fases, critérios de conclusão e dependências indicativas.
- Princípios permanentes, controle de progresso e instruções de trabalho na raiz do repositório.
- Alteração exclusivamente documental; nenhuma migração, mudança de código de produção ou dado de campanha nesta etapa.
- Validação: conferir presença de 50 etapas numeradas de 01 a 50, 14 fases, estados e referências no GitHub. Aprovação do proprietário deve ser registrada separadamente.

## 2026-12-02 — Linha de base: resistência do alvo nas cartas

- PR [#1](https://github.com/ProfAllanIFBA/rpg-online/pull/1), commit c0761bcfabd87cd68b8adac05760f702d5398570.
- Resistência opcional, confirmação da exposição pelo mestre, teste direcionado e ajustes automáticos na falha; representação visual/impressa.
- Validações SQL e sintaxe JS realizadas; teste ponta a ponta em sessão pendente. Dano variável com efeito resistível independente e fabricação por tempo narrativo ainda não integrados.

## Modelo para próximas entradas

Data · etapa/subetapa · resumo · PR/commit/migração · testes e evidências · impacto · pendências · aprovação do proprietário, quando houver.
