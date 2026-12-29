# U01 · Percursos e medições

[Diagnóstico](../DIAGNOSTICO_U01.md) · [CSV com as 183 medições](medidas.csv) · [Roteiro pessoal](ROTEIRO.md)

Cada linha começa de novo na aba Cena, com o personagem padrão, painéis abertos e página no topo. **P** indica Pátio de treino, **F** indica Sob a fortaleza. Nomes de regiões, como Elenco ou Diálogo aberto, situam o controle. Quando uma linha cita um ID, os números incluem todos os passos dele. Os resultados de larguras diferentes são execuções independentes.

- **C** conta cliques ou toques. **+s** indica uma seleção automatizada em campo nativo e **+v** o preenchimento de um valor. Não foram convertidos em cliques fictícios. **A** conta mudanças de aba da campanha. Abrir janela, ficha ou seção não troca aba.
- Cada célula de tela mostra **milissegundos de automação / maior posição vertical da página em pixels** após as entradas. Exemplo de leitura de `158 / 945*` — o controlador gastou 158 ms, a página chegou a 945 px e também houve rolagem interna. Zero no segundo número significa que todas as amostras ficaram no topo. O asterisco inclui deslocamentos automáticos de foco, trilho, mapa, painel ou janela.
- **†** marca a ação cujo pedido foi capturado localmente. O clique ocorreu, sem envio à mesa. Os demais percursos terminam em consulta, formulário, prévia ou mudança de apresentação. A saída de M30 em tela estreita foi parcial. As notas registram a interrupção ou o ponto positivo observado. Não se atribuem tempo humano, erro de usuário ou dificuldade subjetiva a essas medições.
- O CSV registra os valores de cada sequência, as regiões que dispararam eventos de rolagem e os limites do ensaio. O tempo é a soma das chamadas de entrada da automação. Não inclui carregamento inicial, leitura, procura, pausas entre comandos nem resposta de rede. Uma tomada por combinação, sem valor de benchmark de desempenho.


## Jogador

| ID | Cena | Caminho | C | A | 1366 × 768 | 1920 × 1080 | 390 × 844 | Resultado e atenção |
|---|---|---|---:|---:|---:|---:|---:|---|
| J01 | P | Avatar próprio, clique simples | 1 | 0 | 40 / 86 | 58 / 0 | 84 / 1288 | Pino selecionado. A barra continua abaixo do mapa e não vem para a área visível. |
| J02 | P | Avatar → Opções → Ver condição atual | 3 | 0 | 158 / 945 | 158 / 771 | 231 / 1821 | Ficha visual em Condição atual. O menu inclui ações e pendências, mas o botão fica abaixo do mapa. |
| J03 | P | Miniatura Centelha de treino → Fechar carta | 2 | 0 | 125 / 1039 | 135 / 952 | 135 / 2058\* | A consulta é independente do uso. Há corte vertical na carta ampliada. |
| J04 | P | Preparar Centelha de treino | 1 | 0 | 50 / 670 | 163 / 1019 | 110 / 1479\* | Abre a ficha de preparo. A miniatura ao lado tem função diferente. |
| J05 | P | Primeira defesa no chat → Resposta aberta | 1 | 0 | 50 / 429 | 45 / 0 | 59 / 3119 | Formulário com atributo, carta opcional e dado. Preservar a alternativa livre. |
| J06 | P | Responder · 3 pendências → primeira defesa | 2 | 0 | 77 / 927 | 98 / 841 | 120 / 1943 | Mostra as opções de uma origem específica. A lista está abaixo do tabuleiro. |
| J07 | P | Ajudar Guardião do pátio | 1 | 0 | 46 / 1395 | 54 / 1273 | 76 / 2438 | O formulário mostra quem ajuda, quem recebe e custo. A ação fica depois da barra. |
| J08 | P | Abrir ficha para equipar → Arma da Mão | 2 | 0 | 68 / 491\* | 73 / 0\* | 231 / 3181\* | Atalho da defesa. Exige rolar dentro da ficha. Arco de caça oferece Guardar e Descartar, sem Equipar. |
| J09 | P | Fichas → Ver ficha → Arma da Mão | 3 | 1 | 102 / 0\* | 273 / 0\* | 206 / 711\* | Mesmo inventário sem depender da defesa. Há outra categoria Arma no Monte. Sai da Cena. |
| J10 | P | Improvisações → Propor ação ou reação | 2 | 0 | 329 / 0 | 74 / 0 | 106 / 866 | Abre descrição e executor sem exigir carta. Proposta e decisão permanecem distintas. |
| J11 | P | Rolar d20 avulso | 1 | 0 | 48 / 0 | 46 / 0 | 57 / 2741 | Abre formulário com opção de personagem. No celular o chat vem depois da área de jogo. |
| J12 | P | Aumentar zoom → Enquadrar mapa | 2 | 0 | 105 / 811\* | 97 / 725\* | 121 / 1664\* | Volta a 100%. Há deslocamento dentro do mapa, além do deslocamento da página. |
| J13 | P | Avatar próprio → Diário → Cena | 3 | 2 | 95 / 86 | 93 / 0 | 228 / 1288 | Perde o destaque do pino nos três tamanhos, mesmo sem alterar a ficha. |
| J14 | P | Mostrar indicadores, inicialmente ativo | 1 | 0 | 39 / 811 | 50 / 725 | 64 / 1612 | Oculta barras e condições. O texto permanece igual, o estado pressionado muda. |
| J15 | P | Tela cheia do mapa | 1 | 0 | 64 / 319 | 84 / 76 | 74 / 1073 | Aumenta muito a área. Chat, barra e direção ficam fora do palco ampliado. |
| J16 | F | Preparar Golpe desarmado → Selecionar alvo pelo mapa → Guardião de Bronze | 3 | 0 | 318 / 932\* | 126 / 1560\* | 319 / 1794\* | Alvo selecionado na ficha, ainda sem confirmar. É um segundo mapa. |
| J17 | F | Ponto 1 · Nicho coberto → Interagir · Cofre do alojamento | 2 | 0 | 105 / 1327 | 421 / 1086 | 136 / 2499 | Abre Girar o trinco. A inspeção revela o vínculo. A lista textual oferece alternativa ao ponto. |
| J18 | F | Investigar na Cena | 1 | 0 | 51 / 461 | 52 / 0 | 74 / 1220 | Abre Confirmar tentativa. Fica separado do ponto e da interação com o cofre. |
| J19 | F | Diálogo aberto → Propor ação livre | 1 | 0 | 55 / 895 | 50 / 651 | 66 / 1699 | Abre proposta sem carta. É preciso encontrar o diálogo entre blocos resolvidos. |
| J20 | F | Diário → Negociar a passagem com Lia | 2 | 1 | 70 / 0 | 74 / 0 | 126 / 759 | Consulta do objetivo concluído e do registro de recompensa entregue. Sai da Cena. |
| J21 | F | Preparar Golpe de precisão → Cancelar preparo | 2 | 0 | 89 / 535 | 93 / 1560 | 143 / 1327 | Retorna da preparação sem pedido de uso. Preservar cancelamento. |
| J22 | F | Objetos da cena | 1 | 0 | 43 / 0 | 35 / 0 | 117 / 1013 | Abre lista dos dois objetos disponíveis. A lista pode antecipar a identificação de algo visível. |
| J23† | F | J16 → Confirmar e enviar ao chat | 4 | 0 | 185 / 1410\* | 224 / 1604\* | 319 / 2339\* | Pedido local de ataque. O resumo e a confirmação são úteis. A expansão do mapa custa um clique. |
| J24 | P | Esquivar na primeira defesa | 1 | 0 | 72 / 0 | 67 / 0 | 69 / 2955 | Abre confirmação com atacante, alvo, acerto e dado. Bom ponto de conferência. |
| J25† | P | J11 → Rolar d20 | 2 | 0 | 113 / 0 | 110 / 0 | 211 / 2741 | Pedido local do dado avulso. Não exige abrir Jogadas. |
| J26† | P | J07 → Ajudar | 2 | 0 | 139 / 1395 | 139 / 1273 | 185 / 2438 | Pedido local de ajuda. Não confundir tentativa com encerramento efetivo. |
| J27 | F | J16 → ampliar miniatura do golpe na ficha → Fechar carta | 5 | 0 | 258 / 932\* | 231 / 1560\* | 491 / 1794\* | O Guardião continua no seletor de alvo nos três tamanhos. Preservar. |
| J28† | P | J24 → Confirmar defesa | 2 | 0 | 102 / 0 | 122 / 0 | 163 / 2955 | Pedido local de esquiva. No computador coube no primeiro quadro, no celular houve deslocamento. |
| J29† | F | Diálogo aberto → Escolher Pedir a credencial de aliado | 1 | 0 | 43 / 876 | 47 / 588 | 64 / 1670 | Pedido local de escolha. O botão está no diálogo, distante do retrato do NPC. |

## Mestre

| ID | Cena | Caminho | C | A | 1366 × 768 | 1920 × 1080 | 390 × 844 | Resultado e atenção |
|---|---|---|---:|---:|---:|---:|---:|---|
| M01 | P | Pendências e testes | 1 | 0 | 46 / 1043 | 40 / 792 | 65 / 2622 | Reúne resistência, ajustes e resoluções. A seção indicava nove pendências. O detalhe pode exigir rolagem. |
| M02 | P | Turnos e tempo → Avançar tempo | 2 | 0 | 97 / 1043 | 104 / 792 | 155 / 2671 | Formulário com unidade inicial Horas. Distinguir avanço do relógio de fim de turno. |
| M03 | P | Encerrar turno na barra | 1 | 0 | 63 / 2075 | 59 / 1993 | 76 / 3923 | Abre escolha de quem age e Avançar turno. Um clique, mas muito abaixo do topo. |
| M04 | P | Recolher direção | 1 | 0 | 43 / 955 | 51 / 708 | 67 / 2359 | Mantém atalhos e libera espaço, ainda sem trazer o mapa ao primeiro quadro. |
| M05 | P | Elenco → Cartas e habilidades da Criatura Etapa 13 | 1 | 0 | 51 / 685\* | 78 / 1453 | 98 / 1509\* | Abre ações da criatura sem editar cadastro. Exige localizar a ficha na lista. |
| M06 | P | Intervenção rápida do Guardião → Reservas e PA | 2 | 0 | 215 / 1284\* | 89 / 1459 | 179 / 2785\* | Abre Registrar ajuste. Conferir alvo antes de salvar. |
| M07 | P | Inventário e equipamentos do Guardião | 1 | 0 | 53 / 1349\* | 53 / 1275 | 119 / 2932\* | Abre ficha com gestão e espólios. Mistura consulta, preparação e correção. |
| M08 | F | Eventos, primeiro atalho | 1 | 0 | 70 / 595 | 67 / 0 | 124 / 1831 | Mostra Acompanhar, modelos, Iniciar e Passo a passo junto com edição e desativação. |
| M09 | F | Encontros e eventos | 1 | 0 | 61 / 549 | 73 / 0 | 89 / 1779 | Abre tabelas e eventos. Sortear e preparar ficam desativados até selecionar. |
| M10 | F | Eventos e diálogos | 1 | 0 | 104 / 1969 | 89 / 1764 | 117 / 3687 | Reúne diálogos e atalhos para dois sistemas de eventos. Preparar diálogo aparece junto à condução. |
| M11 | F | Segredos e revelações | 1 | 0 | 55 / 2012 | 38 / 1807 | 72 / 3785 | Mostra opções por grupo ou personagem e solicitação de teste. Nenhuma revelação feita. |
| M12 | F | Missões e recompensas → Negociar a passagem com Lia | 2 | 0 | 119 / 2012 | 100 / 1764 | 168 / 3763 | Objetivo e registro na direção, sem abrir aba. Mistura detalhes de condução e edição. |
| M13 | F | Navegação | 1 | 0 | 53 / 2012 | 63 / 1807 | 143 / 3785 | Separa cena em exibição e ambiente. Consultar / redirecionar abre a configuração da exploração. |
| M14 | F | Gerenciar cenas → Mover personagens entre cenas | 2 | 0 | 237 / 0 | 145 / 0 | 172 / 910 | Abre origem, destino e elenco. Trocar a vista é outra ação. Não houve transferência. |
| M15 | F | Histórico → intervenção nº 673 | 2 | 0 | 206 / 503 | 113 / 0 | 206 / 1623 | Abre detalhe com operações relacionadas, valores e compensação. O número identifica o registro do piloto. |
| M16 | F | Improvisações | 1 | 0 | 89 / 595 | 64 / 0 | 82 / 1831 | Fila e acesso a proposta. Sem nova arbitragem ou confirmação executada. |
| M17 | F | Intervenção rápida do Explorador → Solicitar teste / resistência | 2 | 0 | 213 / 685 | 139 / 1893 | 195 / 1820 | Abre atributo e consequência opcional antes do envio. Preservar separação da ação normal. |
| M18 | F | Missões e recompensas → Missão da Vigília → XP de conclusão | 3 | 0 | 197 / 2415 | 443 / 1764 | 239 / 4244\* | Abre configuração de vínculo. Não concede XP por si só. Classificar como preparação. |
| M19† | P | Pendências e testes → Resistir · 1d + V · 0 PA | 2 | 0 | 71 / 1499 | 80 / 792 | 117 / 3211\* | Pedido local para criatura controlada pelo mestre. Sem resistência pendente própria nas duas fichas convidadas. |
| M20 | F | M15 → preencher diferença −1 em FV → Ver prévia | 3+v | 0 | 217 / 503 | 197 / 0 | 309 / 1623 | Prévia da compensação, sem confirmar. Exige localizar registro e informar diferença. Não equivale a desfazer tudo. |
| M21† | P | Inventário e equipamentos da Criatura Etapa 13 → Tentar escapar por conta própria | 2 | 0 | 266 / 1348\* | 325 / 1273\* | 323 / 2932\* | Pedido local de escape da Fumaça. Pouco previsível procurar uma condição no inventário. |
| M22 | F | Eventos → Acompanhar | 2 | 0 | 158 / 595\* | 361 / 0\* | 228 / 1831\* | Abre execução existente no fluxograma. A navegação interna compete com a visão da cena. |
| M23 | P | M07 → Entregar carta de recompensa | 2 | 0 | 139 / 1349\* | 112 / 1275\* | 257 / 2932\* | Abre seleção da carta e Entregar. Este é o caminho manual pela ficha, distinto da missão. |
| M24 | F | Eventos e diálogos → Propor ação livre | 2 | 0 | 99 / 1969\* | 115 / 1764 | 156 / 3687\* | Mostra formulário dentro do contexto do diálogo. Não envia proposta. |
| M25 | F | Encontros e eventos → Eventos preparados | 2 | 0 | 117 / 549 | 108 / 0 | 296 / 1779 | Abre a relação com edição de modelos. O disparo fica nos seletores anteriores. |
| M26† | F | Eventos → selecionar Explorador → Iniciar | 2+s | 0 | 173 / 595 | 144 / 0 | 160 / 1831 | Pedido local de início do modelo ativo. O início divide a tela com controles de edição. |
| M27† | F | Encontros e eventos → selecionar Átrio tranquilo → Sortear encontro | 2+s | 0 | 131 / 549 | 104 / 0 | 135 / 1779 | Pedido local de sorteio. Não houve resultado ou confirmação do encontro. |
| M28† | F | Encontros e eventos → selecionar Patrulha do átrio → Preparar escolha manual | 2+s | 0 | 100 / 549 | 108 / 0 | 167 / 1779 | Pedido local de preparação. Preservar escolha manual distinta de sorteio. |
| M29 | F | Cena em exibição → selecionar Pátio de treino | 0+s | 0 | 50 / 0 | 41 / 0 | 39 / 0 | A vista carregou nove pinos. Nenhuma mudança de elenco. Seleção automatizada, sem clique físico. |
| M30 | P | Último pino do Pátio, Personagem Etapa 17 | 1 | 0 | 34 / 1761 | 41 / 1726 | 62 / 3433 | No computador o destaque mudou, o executor da barra permaneceu o anterior. Em 390 o toque abriu Escolher personagem com dois candidatos. |

## Cenários simulados à parte

Somente na memória do navegador, uma cópia da ficha convidada recebeu o escudo do próprio Monte como pronto na Mão e uma regra de escape da Criatura Etapa 13. Essas duas hipóteses servem para localizar controles. Excluí-las da comparação com dados reais.

| ID | Cena | Caminho | C | A | 1366 × 768 | 1920 × 1080 | 390 × 844 | Resultado e atenção |
|---|---|---|---:|---:|---:|---:|---:|---|
| S01† | P | Abrir ficha para equipar → Proteção da Mão → Equipar escudo | 3 | 0 | 136 / 491\* | 88 / 0\* | 197 / 3386\* | Hipótese local com item pronto. Pedido de equipamento interceptado. Não comprova elegibilidade no servidor. |
| S02† | P | Tentar escapar por conta própria na Cena | 1 | 0 | 49 / 1533 | 51 / 1273 | 77 / 2687 | Hipótese local de condição própria. Pedido direto, abaixo da barra. Não houve rolagem nem alteração de estado. |
