# U09 · Refinamento visual e adaptação às telas

31/12/2026 · Plano Diretor 1.3 · **Em validação**

[Abrir o RPG 9](https://profallanifba.github.io/rpg-online/) · [Ensaio automático isolado](https://profallanifba.github.io/rpg-online/tests/rpg9_u09.html) · [Implementação](https://github.com/ProfAllanIFBA/rpg-online/commit/45fcf69f2676c9d1ce4d80bbfe37b73967a5d219) · [Diagnóstico U01](../DIAGNOSTICO_U01.md)

O problema mais grave reproduzido na U08 foi uma defesa visível atrás da consulta do item. O navegador bloqueava o clique porque a consulta era modal. Agora o aviso aparece dentro da janela. A mesma fila da Cena passa para a frente, com a confirmação de defesa em separado. A consulta continua montada enquanto for válida.

![Cena no notebook com a mão, o chat e o mapa da estalagem](cena1366.jpg)

## Medidas da Cena

Mesmo enquadramento de 100%, mesmo fundo 16∶9 da U06, tema escuro e fontes padrão. Capturas do Chromium com elenco, mensagens e cartas de demonstração. A comparação usa a [main anterior](https://github.com/ProfAllanIFBA/rpg-online/tree/50fbfd0c48c7c31c48fcb56af287c8f2acaa6a0e). As colunas com links medem a imagem efetivamente desenhada em pixels CSS arredondados. A coluna seguinte mede a área reservada a ela, incluindo as margens que preservam a proporção.

| Tela | U08 | U09 | Área disponível antes → depois | Variação da área ilustrada |
|---|---|---|---|---|
| 1366 × 768 | [808 × 455](antes1366.jpg) | [853 × 480](cena1366.jpg) | 991 × 455 → 995 × 480 | +11,4% |
| 1920 × 1080 | [1363 × 767](antes1920.jpg) | [1407 × 792](cena1920.jpg) | 1460 × 767 → 1464 × 792 | +6,6% |
| 390 × 844 | [380 × 214](antes390.jpg) | [380 × 214](cena390.jpg) | 380 × 390 → 380 × 392 | igual, limitada pela largura |
| 844 × 390 | [254 × 143](antes844.jpg) | [483 × 272](cena844.jpg) | 834 × 143 → 834 × 272 | 3,62 vezes a área anterior |

A mão permanece aberta na comparação de computador e no celular em pé. Em paisagem baixa, a U08 cortava a mão. A U09 começa com a mão recolhida e a abre sobre o mapa. O ganho nessa orientação inclui essa mudança. A página ficou no topo nas oito capturas. Há rolagem interna para cartas, filas, listas e textos extensos.

A [U01](../DIAGNOSTICO_U01.md) encontrou apenas 8 px iniciais do tabuleiro do Pátio à vista no notebook. Boa parte da recuperação do mapa já veio da U02. O cenário e o percurso da tabela são diferentes dos 177 ensaios da U01. Não extrapolar os ganhos acima para toda a campanha.

Na Direção, a U01 mediu contraste de 1,08∶1 no texto secundário do elenco. Com os ajustes acumulados até a U09, a amostra em tema escuro deu 14,63∶1 (#f3ece1 sobre #1d1b19). Na mão do notebook, PA deu 8,19∶1 e reservas 12,50∶1 sobre #2b2824. Cálculos pela luminância relativa das cores computadas, em repouso. O foco de teclado tem contorno com fundo para permanecer visível sobre o desenho. A medição cobre essas amostras, sem certificação global de acessibilidade.

## O que testar pessoalmente

1. No **Laboratório de Testes**, entre na Cena de um personagem que você controla. No Pátio de treino, clique no avatar. Alterne **Mão** e **Chat**. Em **Tela cheia**, volte a abrir a mão e observe os avisos no topo.
2. Use **−** duas vezes a partir de 100%. Volte com **Enquadrar**. Use **+** até 200% e arraste o fundo. Alterne **Visão geral** e os indicadores. Consulte outro avatar e verifique **Ativo**, **Consulta** e, ao preparar uma ação, **Alvo**. Cancele antes de confirmar se quiser apenas explorar.
3. Abra **Mochila**, filtre por um item disponível e abra a carta. Deixe a consulta rolada. Combine com o mestre um ataque de treino contra o personagem. Toque em **Defesa**, confira atacante e defensor, escolha **Esquivar** se disponível e use **Confirmar defesa**. Confira item, linha, filtro ao voltar, mão, mapa e rascunho. Uma confirmação na partida real aplica as consequências normais.
4. Em **Mesa → Preferências**, escolha **Só siglas**, desligue as barras e reduza os efeitos. Recarregue e confira. Experimente **Tab**, **Shift + Tab**, **Enter** e **Esc**. Gire o celular e abra a mão pelo avatar.
5. Como mestre, consulte a [estrada da U07](../u07/README.md) por **Direção → Navegação**. Use **Elenco** para alternar NPCs e **Pendências** para a [barricada da U08](../u08/README.md). Os pilotos em preparação podem ser examinados sem transferir convidados. Para jogar neles, siga os passos de liberação do respectivo piloto.

Para uma demonstração automática sem afetar a mesa, abra o ensaio isolado no início desta página. Ele termina com “OK · 14 verificações U09 · transporte simulado”.

## Interrupção durante a leitura

| O aviso aparece dentro do item | A fila ocupa o primeiro plano |
|---|---|
| ![Espada na mochila e Defesa na própria janela](item390.jpg) | ![A defesa pode ser escolhida sem perder a Espada](fila390.jpg) |

No caminho direto, **Mochila → Espada → Defesa → Esquivar → Confirmar defesa** exigiu cinco ativações. Três delas tratam a interrupção, sem alternar abas ou rolar a página inteira. Abrir o item de novo exigiu zero cliques. A contagem exclui digitação, rolagem interna e o ensaio separado de cancelamento. Uma defesa pode exigir outras escolhas, como informar um dado físico. Se houver várias pendências, confira a seleção. Uma nova entrada não troca uma escolha em andamento.

O retorno automático foi verificado para a defesa e para a resistência durante a leitura da carta. **Voltar à consulta** permite sair sem responder. A perda de acesso invalida a consulta. A fila usa as opções autorizadas pelo servidor. Abrir outra atividade deliberadamente, trocar de cena ou perder a ficha pode mudar o destino de retorno.

## Percursos e alcance das evidências

Chromium automatizado em 1366 × 768, 1920 × 1080 e 390 × 844. Também ensaiados 844 × 390, toque emulado e a API de tela cheia no navegador automatizado. Cada linha reúne verificações complementares. Os caminhos com banco e navegador foram executados em partes.

| Percurso | Resultado observado |
|---|---|
| A · Exploração | [Depósito](../../tests/rpg9_u05.html) com região discreta do baú. Clique e toque abriram a pista “Ferragens de bronze”. Confirmação dupla gerou um pedido. Conferidos executor, retirada remota e geometria. Consultas de objetos nas projeções dos pilotos, ficha e volta à Cena. |
| B · Densidade | [24 personagens e 16 objetos](../../tests/rpg9_u02_zoom.html) em distribuição sintética de vilarejo. Conferidos posição, escala, seleção sobreposta, indicadores ligados e desligados, redimensionamento e reenquadramento. Em ensaio adicional com fundo, os 40 marcadores permaneceram presentes nas quatro telas. Arrastar o fundo ampliado no computador deslocou a vista sem pedido de movimento. |
| C · Combate | [Mão](../../tests/rpg9_u03.html) com 33 entradas e três vínculos, consulta longa, equipamento, doses, recarga, repetição e insuficiência. [Mira e respostas](../../tests/rpg9_u04.html) com troca de alvo, confirmação, defesa e resistência. O [ensaio SQL U04](../../supabase/tests/rpg9_u04.sql) conferiu desfechos, dano, condição, escapar, ajudar e proteção contra repetição. |
| D · Mochila | [U09](../../tests/rpg9_u09.html) com 32 cartas, aviso durante a leitura, cancelamento, confirmação dupla com um pedido, mesma posição vertical, mapa a 200%, mão, seleção, filtro e rascunho. Resistência sobre carta ampliada, rodapé e perda de acesso. Reproduzidos também os estados obtidos do Pátio antes, durante e após o ataque, com retorno ao Arco de caça e busca “Arco”. |
| E · Mestre | Dois NPCs pelo comando de controle da Direção, alternância com o mapa, [condução](../../tests/rpg9_u07.html), [proposta, teste e Rever no chat](../../tests/rpg9_u08.html). [SQL U08](../../supabase/tests/rpg9_u08.sql) com arbitragem e correção da condição da barricada, inclusive rejeição de prévia desatualizada. |
| F · Acesso | Tabulação nos dois sentidos, Enter, Esc, retorno do foco, toque emulado, mudança e recarga de preferências com isolamento entre usuários simulados. Última linha e rodapé alcançáveis. Fila acessível em tela cheia nas quatro janelas. |

**Automação e simulação.** Regressões locais de 43, 44, 45, 49, 49-B e U02–U08 nas três resoluções principais. O teste U09 passou nas quatro janelas localmente e pelo Pages, com 14 verificações por janela em cada execução. Os testes HTML usam transporte simulado, inclusive quando hospedados no Pages. O ensaio da U05 também verificou o reaproveitamento de 200 regiões. Esse resultado não mede quadros por segundo nem latência real.

**Supabase conectado.** Projeto saudável. Antes e depois, última migração 20261230225551, dado de 20 faces no Laboratório, Pátio de treino aberto, depósito com sete objetos, estalagem com cinco e estrada com dois, todos os três em preparação. Projeções autorizadas e ensaios SQL com reversão. A reprodução de estados do Pátio no navegador substituiu o transporte após a leitura do banco. Nenhuma migração, liberação de cenário, mudança permanente de campanha ou nova mecânica na U09.

**Publicação.** Os 19 arquivos da implementação U08 foram conferidos antes do trabalho. Depois da publicação, os 13 arquivos da implementação U09 foram comparados byte a byte com o Pages, incluindo mesa.html, rpg9.js?v=74, rpg9-modo.js?v=85, rpg9-interface-cena.css?v=8, rpg9-cena.js?v=57 e o ensaio.

## Notas para a Etapa 50

- **Enquadrar** retorna a 100%. A 75% e 50%, o fundo inteiro continua ajustado à área e os símbolos diminuem. Com indicadores, o diâmetro observado de avatares e objetos marcados foi 18, 27, 36, 41 e 41 px a 50%, 75%, 100%, 150% e 200%. Acima de 100% aumenta o espaço entre os centros. Imagens e regiões da U05 acompanham a área que representam no fundo. Tabuleiros sem imagem ou escala tática podem preencher toda a área. Distâncias, alcance e coordenadas independem do zoom.
- **Nomes no mapa** começa em **Automático**. A partir de 20 personagens e objetos somados, a visão afastada até 100% prioriza retratos ou iniciais. A 150% e 200% aparecem rótulos curtos. Foco e seleção destacam o consultado. Também há **Apelidos curtos**, **Só siglas** e **Nomes completos**. Use o seletor de sobreposição, a lista de personagens ou **Explorar** para alvos difíceis de acertar, conforme a visibilidade permitida.
- **Mostrar indicadores no mapa** e **Barras de reservas nos indicadores** começam ligados. Ocultar barras não concede nem revoga acesso. A ficha e os indicadores continuam sujeitos à visibilidade da mesa. O marcador do executor é independente da consulta e da mira.
- **Mão** e **Chat** alternam os painéis. Na tela estreita, o chat abre sob demanda. Em paisagem com até 530 px de altura, a mão começa recolhida e pode ser mostrada pelo avatar. Para consultar, toque na carta. Use **Preparar** para iniciar a ação. A faixa admite rolagem horizontal. Vínculos estruturais continuam separados das cartas da mão. O estado indisponível conserva a indicação do motivo.
- **Preferências** são locais por usuário e navegador. Tema escuro, fontes e cartas padrão, chat de 16 px, modo compacto desligado, mão e chat lateral expandidos por padrão no computador. Tamanho das cartas, fontes, tema, volume, histórico, participantes e painéis podem ser ajustados. **Restaurar padrões** repõe a configuração. O dispositivo pode pedir movimento reduzido.
- **Entrada.** Clique ou toque seleciona. Há opções pelo botão do avatar e pelo menu contextual, além da ficha e dos controles por teclado. O arraste do pino ganha tolerância de 6 px com mouse e 12 px por toque. No mapa ampliado, arraste o fundo ou use a rolagem. O foco tem contorno destacado. Esc respeita a camada aberta e a edição em formulários.
- **Feedback visual** oferece Completo, Reduzido e Desligado. A apresentação de PA reutiliza os avisos breves da Etapa 18. Conferido gasto de 1 PA, reinicialização sem repetir o delta e modo desligado. Reservas, condições e turno continuam comparando estados autorizados. Resultados, recompensas, interações e correções mantêm os canais existentes de chat, consulta e histórico. Sem nova consulta periódica. Os indicadores estáveis são reaproveitados e a mochila evita reconstrução quando os dados pertinentes não mudam.

## Limites

Não houve partida simultânea de dois navegadores autenticados, reconexão real durante uma defesa, uso de aparelho físico ou de dados físicos. Não foram combinados todos os tipos de resposta com cada formulário, tema, navegador e permissão. A densidade foi simulada, sem cadastrar um vilarejo permanente. As capturas usam a arte pública da estalagem com dados sintéticos. Nenhuma aprovação do proprietário foi registrada. A U10 permanece planejada.
