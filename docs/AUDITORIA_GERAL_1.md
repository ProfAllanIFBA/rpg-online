# Auditoria Geral 1 — RPG 9

**12/12/2026 · Revisões 00-A a 00-E e Etapas 01–18 · Em validação**

A partida chegou à resolução, com custos e consequências aplicados uma vez nos casos exercitados. **Duas falhas de gravidade média podem mudar a decisão de quem joga.** O mapa pode selecionar o vizinho do alvo pretendido e o formulário de rolagem pode oferecer um dado diferente do vigente. Há também duas limitações de gravidade baixa. Nenhum achado crítico ou alto foi reproduzido. Recomenda-se corrigir e repetir primeiro os casos AG1-01 e AG1-02. A aprovação das etapas permanece com o proprietário.

## Versão e alcance da evidência

| Referência | Evidência em 12/12/2026 |
|---|---|
| Regras e progresso | [AGENTS](../AGENTS.md), [Plano Diretor](PLANO_DIRETOR_RPG9.md#auditoria-geral-1), [Princípios](PRINCIPIOS_RPG9.md), [Progresso](PROGRESSO.md) e [Histórico](CHANGELOG.md) na [main auditada](https://github.com/ProfAllanIFBA/rpg-online/tree/435d4d1c654d46bde67f2269a4d8ad6a25caa242). |
| GitHub e [Pages](https://profallanifba.github.io/rpg-online/) | `435d4d1c654d46bde67f2269a4d8ad6a25caa242`, [publicação 141](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/48987863886) concluída. O último código veio de [09d4c61](https://github.com/ProfAllanIFBA/rpg-online/commit/09d4c61560cd9a0dd54080419b6d3402d2f7cb5f) e o commit seguinte só atualizou documentos. |
| Arquivos servidos | Iguais byte a byte em 53/53 arquivos HTML, CSS e JS rastreados e em 55/55 URLs locais da cadeia de `mesa.html`, incluindo parâmetros de versão. As amostras se sobrepõem. SHA-256 de `mesa.html` igual a `af465c48f3e689f7ad0b6faab1fef7b9181bddf2d6ba992e8d32711f1e3603ee`. |
| Supabase | Projeto `rpg-online` saudável, PostgreSQL 17.12.0.002. 229 funções no esquema RPG 9, RLS habilitada em 36/36 tabelas. Última das 70 migrações registradas em `20261212133738_rpg9_barra_combate`. A Etapa 18 só mudou a interface. |
| Reconciliação | As 68 versões de [migrações do Git](../supabase/migrations) constam no serviço. Há duas anteriores no remoto, `20261129012047_saida_voluntaria_participante` e `20261129020728_controle_global_individual_e_turno`. A correspondência de versões não comprova identidade integral do SQL nem restauração a partir de banco vazio. |

**Site publicado.** Em navegador desktop, a conta convidada existente abriu a Mesa principal do Laboratório de Testes em modo **Observando**, com chat e dados em leitura. Foram conferidos controles, presença, preferências e recarga. A ficha da conta não participava do Pátio. Sua permissão foi mantida.

**Supabase real.** Os testes de jogo usaram as funções públicas com as identidades existentes de mestre, jogador do Pátio e convidado, por contexto de autenticação SQL. As verificações adicionais de acesso usaram o papel de banco `authenticated`. As escritas ficaram em transações revertidas. As primeiras suítes usaram também os laboratórios históricos 01-A e 01-B previstos nos seus roteiros.

**Navegador isolado.** Chrome 151, arquivos servidos pelo Pages, dois perfis e um recorte do Laboratório em PostgreSQL 16.2 com as funções RPG 9 extraídas do serviço. Os formulários acionaram as funções locais. O transporte, as notificações de atualização, a presença e a reconexão foram simulados. Identificadores técnicos e perfis foram adaptados. As capturas abaixo são desse ambiente. As permissões reais foram verificadas à parte no Supabase.

## Achados por gravidade

### Média · AG1-01 · O centro de um alvo pode selecionar outro

**Esperado.** Cada alvo elegível deve ser identificável e selecionável pelo mapa, mesmo com o elenco próximo.

**Reprodução.** No **Pátio de treino** com nove pinos e escala inicial, escolher **Personagem Etapa 17** na barra, preparar **Golpe de treino · 17**, abrir **Selecionar alvo pelo mapa** e clicar ou tocar no centro do botão **Personagem Etapa 12**. Ler o campo de alvo e cancelar.

**Observado e evidência.** O campo recebeu **Personagem Etapa 15 · NPC** nas duas larguras. Três dos oito alvos tinham o centro coberto no seletor de 266 × 150 ou 264 × 149 px. Os botões 12 e 13 atingiam o 15 e o da Criatura 13 atingia o Guardião. No mapa principal a 390 px, a sobreposição atingiu 5 de 9 centros para o mestre e 3 de 9 para o jogador. Ver [posicionamento dos botões](https://github.com/ProfAllanIFBA/rpg-online/blob/435d4d1c654d46bde67f2269a4d8ad6a25caa242/rpg9-alvos.js#L22-L43) e [estilos](https://github.com/ProfAllanIFBA/rpg-online/blob/435d4d1c654d46bde67f2269a4d8ad6a25caa242/rpg9.css#L527-L601).

![Seletor a 390 px com nomes e áreas de toque sobrepostos](auditoria-geral-1/alvos-390.png)

**Impacto.** É possível confirmar a ação sobre outro personagem por engano. A troca ocorre na seleção. O teste cancelou antes do envio, com 7 PA antes e depois. A lista nominal continua disponível.

**Correção recomendada.** Oferecer uma lista dos alvos sobrepostos no ponto escolhido e manter o nome selecionado junto da confirmação. Repetir com mouse, toque e teclado, verificando os oito alvos e o cancelamento.

### Média · AG1-02 · O botão de rolagem pode anunciar o dado anterior

**Esperado.** O dado exibido na confirmação de uma nova rolagem deve coincidir com o da mesa. Ações iniciadas continuam com o dado original.

**Reprodução.** Como jogador, abrir **Rolar d20 avulso**. Sem enviar, como mestre, entrar em **Dado fundamental**, salvar 7 e aguardar a atualização da mesa do jogador. Comparar o botão interno com o externo, confirmar e conferir o chat. Repetir no sentido inverso.

**Observado e evidência.** Em 1440 e 390 px, a [janela aberta](auditoria-geral-1/formulario-d20.png) manteve **Rolar d20** enquanto a [mesa já exibia d7](auditoria-geral-1/mesa-d7.png). O [chat registrou 1d7](auditoria-geral-1/chat-d7.png). Em desktop também ocorreu d7 → d20 com resultado 20. O [formulário](https://github.com/ProfAllanIFBA/rpg-online/blob/435d4d1c654d46bde67f2269a4d8ad6a25caa242/rpg9-jogadas.js#L172-L187) atualiza atributos, mas fixa os rótulos ao abrir. O [servidor](https://github.com/ProfAllanIFBA/rpg-online/blob/435d4d1c654d46bde67f2269a4d8ad6a25caa242/supabase/migrations/20261210222500_rpg9_dado_configuravel.sql#L203-L214) aplicou corretamente o dado vigente.

**Impacto.** O jogador pode decidir com probabilidades incorretas durante uma troca de dado. Como medida temporária, reabrir o formulário após a atualização.

**Correção recomendada.** Atualizar título e botão ao mudar o dado e pedir nova confirmação. Detectar também mudança entre a última atualização e o envio. Preservar a autoridade do servidor e o dado das ações pendentes.

### Baixa · AG1-03 · Algumas rolagens visíveis de combate ficam sem sinal

**Esperado.** Em **Completo** ou **Reduzido**, uma nova rolagem identificável no histórico autorizado deve ter um sinal, sem revelar testes privados. O progresso da Etapa 18 já restringe o sinal às rolagens reconhecidas.

**Reprodução.** Com o chat do mestre aberto e feedback **Completo**, atacar e responder por **Esquivar**. Comparar a mensagem de defesa com um dado avulso e um teste direcionado.

**Observado e evidência.** A defesa exibiu `1d7 → 5 + 2 (A atual) = 7` contra 3 no desktop e 5 contra 6 por toque. Nenhuma trouxe **Rolagem no chat**. O dado avulso e o teste direcionado trouxeram o sinal. O [filtro do chat](https://github.com/ProfAllanIFBA/rpg-online/blob/435d4d1c654d46bde67f2269a4d8ad6a25caa242/rpg9-feedback.js#L120-L125) exige tipo `dado` e prefixo 🎲. A Resposta aberta também ficou sem destaque.

**Impacto.** A informação continua legível, mas o aviso varia conforme a apresentação do teste.

**Correção recomendada.** Identificar rolagens por um campo da projeção autorizada. Sinalizar uma vez por evento permitido e verificar que resumos privados continuam silenciosos.

### Baixa · AG1-04 · A regressão depende das cenas e pilotos já instalados

**Esperado.** Conseguir repetir as verificações das etapas anteriores no Laboratório, preservando as atividades existentes.

**Reprodução.** Com o Pátio aberto, executar separadamente os [roteiros SQL](../supabase/tests) indicados abaixo com asserções habilitadas e reversão integral. Para 00-E, envolver o instalador em transação antes de executar.

**Observado e evidência.** Dos 21 roteiros, 11 passaram sem mudar os dados de preparação (01-A, 01-B, PA de combate, 04 e 12–18). Os demais exigiram as adaptações seguintes, apenas na cópia executada.

| Roteiros | Primeira execução | Preparação para repetir |
|---|---|---|
| 02, 03 e 06–08 | “Você está observando esta cena” | Marcar somente o Pátio como encerrado dentro da transação de cada suíte, como no [preparo da 12](https://github.com/ProfAllanIFBA/rpg-online/blob/435d4d1c654d46bde67f2269a4d8ad6a25caa242/supabase/tests/rpg9_12.sql#L27-L33). |
| 05 | “Selecione fichas de personagens ou NPCs desta sala.” | Mesmo isolamento temporário. |
| 09–11 | “Uma ficha está em outra cena aberta” | Mesmo isolamento temporário. |
| 00-E | O instalador recusou a demonstração existente, conforme sua proteção. | Mesmo isolamento e nomes temporários `AG1 · Dado único` e prefixo `rpg9-ag1`. |

Os 21 concluíram após a preparação, sem enfraquecer as asserções. Cada execução terminou em reversão ou foi abortada pelo erro.

**Impacto.** Uma rodada direta pode parar antes das verificações do motor. A proteção contra reinstalação é desejável.

**Correção recomendada.** Separar instalação e regressão, preparar as participações em transações independentes e documentar as pré-condições. Evitar encerrar uma cena compartilhada em definitivo.

## Partida de ponta a ponta

**Laboratório de Testes → Etapa 12 · Pátio de treino → turno 3.** A sequência abaixo registra a partida por funções do Supabase. A carta e o efeito eram temporários. ND e ajuste foram escolhidos para forçar o percurso de falha, sem definir balanceamento.

| Passo | Regra verificada e resultado |
|---|---|
| 1. Preparar | Mestre mudou d20 para d7 e usou **Postura de treino**, do arquétipo **Iniciado de treino**, pelo **Personagem Etapa 17**. De 7 para 6 PA, mantendo 14 FE. |
| 2. Atacar | Técnica comum **Ensaio AG1**, 1 PA e 1 FE, `1d + F` contra A, dano `1d*` de 1/2/3 FV. Contra **Allan1**, acerto 8, saldo 5 PA e 13 FE. O reenvio com a mesma revisão foi recusado com “A ficha mudou”. |
| 3. Responder | Jogador escolheu **Resposta aberta**, “Uso o terreno”, sem carta, proposta +1. Natural 6, A 2, total 9. O defensor manteve 2 PA. A tentativa de arbitrar a própria resposta recebeu “Somente o mestre pode validar ou refazer.” |
| 4. Arbitrar | Mestre aplicou ajuste −12. O chat registrou 9 → −3 contra 8 e aguardou confirmação. Confirmar duas vezes reduziu FV de 10 para 9 uma só vez. |
| 5. Resistir | O dano liberou uma resistência independente de V contra ND 12. Natural 1, total 1, falha. Uma ocorrência de **Tremor AG1**, −1 A por dois turnos, mesmo repetindo a resolução. Ficha e mapa com 9 FV. Chat com confirmação, teste e resultado. |
| 6. Improvisar | Dado avulso do jogador, sem carta, `1d7 → 3`. O mestre aplicou manualmente **Improviso AG1** de −1 FM. Conferido no mapa. |

**Repetição pela interface isolada.** Nos dois tamanhos, a barra preparou a habilidade e a técnica, o mapa selecionou Allan1 e **Cancelar preparo** manteve 6 PA. Nova preparação e envio deixaram 5 PA e 13 FE. A defesa sobreviveu à recarga junto das três anteriores. Após arbitragem e confirmação, a nova rolagem de dano produziu 10 → 8 FV, um teste e uma condição. Ficha, avatar e chat refletiram o resultado autorizado. O mestre viu −1 FE do atacante, o defensor viu seu próprio −2 FV. Em outro ensaio, **Repetir ação** gastou 2 → 1 → 0 PA e a barra indicou **PA insuficientes**.

**Defesa convencional.** Pelo menu do avatar no desktop e por **Opções** no toque, **Esquivar** manteve 2 PA tanto no sucesso (7 contra 3) quanto na falha (5 contra 6). As suítes 12 e 17 exercitaram também arbitragem, nova rolagem e cobrança única com carta.

### Duas tentativas sobre a mesma jogada

Duas conexões PostgreSQL independentes, com início sincronizado e a primeira transação mantida aberta brevemente, disputaram os mesmos identificadores na base isolada. Cada linha é um par de solicitações.

| Operação | Sobreposição medida | Resultado persistido no ensaio |
|---|---:|---|
| Usar a mesma carta e revisão | 387 ms | Uma aceitação e uma recusa por revisão. Uma ação, 7 → 6 PA e 14 → 13 FE. |
| Arbitrar a mesma versão | 379 ms | Uma validação e uma recusa por defesa já encerrada. |
| Confirmar a consequência | 384 ms | Duas respostas normais, um evento de confirmação, 10 → 8 FV e um teste. |
| Resolver a resistência | 382 ms | Duas respostas normais e um único vínculo do efeito com o alvo. |

A contagem dos efeitos e dos saldos confirmou a aplicação única. No Supabase, os reenvios sequenciais deram o mesmo resultado de integridade. As tentativas remotas de sobreposição foram serializadas pelo canal disponível.

## Fluxos que passaram nos casos exercitados

| Base ou etapas | Regra confrontada com a execução |
|---|---|
| 00-A e 00-E | Enumeração de todas as faces de d3, d5, d7, d10, d20, d25 e d9999. Em d7, faixas 1–2, 3–5 e 6–7. Mesma carta com natural máximo em d7, d10 e d20. Dado inicial preservado para ações abertas, nova configuração isolada por mesa. Jogador impedido de alterar X. Servidor recusou 2, 10000, 7,5, texto e nulo. Ressalva de interface em AG1-02. |
| 00-B e 00-C | Níveis 1 → 10 → 5 → 10 → 11 produziram acréscimos acumulados de 27, 27, 27 e 32 PE. Ganho fixo de 2 produziu 18 até o nível 10. Custos 0 → 3 e −2 → 2 deram 6 e 5. Jogador não mudou o próprio nível. Uma técnica de requisito 99 foi barrada na Mão do jogador e aceita para NPC abaixo do requisito. |
| 00-D, 01-A, 01-B e PA | Guerreiro e habilidades estruturais fora do baralho, cobrança e recusa por reserva insuficiente, vínculos obrigatórios e liberação individual. Repetição por categoria, defesa sem custo e recusa de 8 PA com saldo 7. |
| 02–04 | Dano separado da resistência secundária, sucesso e falha, gatilhos de equipamento, defesa, dano, turno e resultado natural. O escudo respondeu à defesa válida, sem disparar na esquiva. Restrições bloquearam ações e modificaram custos. |
| 05–06 | Tentativa de recuperação, limites, auxílio de terceiro e encerramento. Imunidade, redução, amplificação, modificadores de resistência e cálculo independente por alvo. |
| 07–09 | Ativação após dois turnos e duração de três, avanço de uma hora, vencimento, recarga e Primeiros Socorros por pessoa/dia. Fabricação, reparação, doses, cargas, ocupação das mãos, troca, vínculos e entrega única de recompensa. |
| 10–11 | Sugestão condicional de NPC, troca, confirmação do mestre e revalidação. Baú, chave, armadilha, teste, falha e recompensa. Improviso do mestre na porta com F, ND 3 e três minutos. |
| 12–17 | Barra, habilidades, pendências no chat e avatar, ficha, miniaturas, ampliação, seleção e movimento. Recusadas arbitragem em outra cena, movimentação fora da cena e leitura em outra sala. O convidado fora do Pátio recebeu “Esta cena ainda não está disponível.” |
| Legado | Entre 95 cartas, 22 com `uso={}`. **Centelha de treino** assumiu nível 1 e reduziu o saldo de 2 para 1 PA em ficha existente. Das 50 ações, dez sem `dados.faces_dado` foram lidas como d20. Distribuição efetiva de 42 d20, sete d7 e um d10. |
| Genérico e GURPS | Recusa de operações exclusivas do RPG 9 e abertura dos dois modos com seus controles e seis pinos, sem barra, feedback ou alça exclusivos do RPG 9. |

### Etapas 15–18 · Sigilo, persistência e área útil

- **Sigilo.** Com mapa e chat abertos, a redução de 1 FV oculta só apareceu para o mestre. Liberar reservas e atributos revelou os valores e Base/Atual. A cura de 6/12 para 7/12 gerou +1 FV para ambos. Ocultar retirou os números. A condição privada não surgiu no conteúdo do jogador nem gerou aviso. Ao publicá-la, o estado passou a **Imobilizado**. Ocultá-la fechou os detalhes e restaurou **Ferido**. Revogar uma carta aberta removeu miniatura e ampliação. Registros reservados permaneceram sem sinal.
- **Completo** animou dano, cura e rolagens reconhecidas. **Reduzido** e a preferência de movimento reduzido do sistema produziram sinais estáticos. **Desligado** preservou os valores no mapa e os resultados no histórico. Houve aviso de novo turno. Reentregar o mesmo estado e simular reconexão não repetiu os sinais.
- **Preferências.** No site, **Reduzido** com a lateral recolhida e **Desligado** com a lateral aberta sobreviveram à recarga. Foram restaurados **Completo**, painel aberto e a visualização inicial. No ensaio isolado, trocar de conta no mesmo navegador preservou escolhas distintas. A alça funcionou por teclado e clique. Contagem, presença, NPCs e controles autorizados continuaram disponíveis ao expandir.

| Ambiente | Medidas em pixels CSS e cobertura |
|---|---|
| Pages, desktop de 1363 px | Área RPG 9 de 733,84 para 861,22 e chat de 326,14 para 382,78. Ganho conjunto de cerca de **184 px**. Conta observadora. |
| Desktop isolado, 1440 × 1000 | Painel 220 → 36. Mapa 750 → 877, chat 354 → 411 e barra 752 → 879. Os 184 px liberados se dividiram em **127 para o mapa e 57 para o chat**. |
| Celular emulado com toque, 390 × 844 | Mestre e jogador, partida, defesa, mapa, chat, barra, modos visuais e sigilo. Painel aberto de 366 px, mapa 338, chat 366 e barra 340. Sem rolagem horizontal da página. Persistiu a sobreposição de alvos. |
| Celular físico | **Nenhuma verificação.** Não havia aparelho disponível. Faltam toque real, teclado virtual, desempenho e retomada após suspensão no dispositivo. |

## Preservação e cobertura pendente

No início e no encerramento, o Laboratório tinha 36 fichas, 95 cartas, 50 ações, 57 efeitos, 14 testes direcionados e sete cenas. O Pátio manteve 68 eventos e o turno 3. A mesa continuou com d20. O resumo criptográfico das cartas permaneceu igual. Entre leituras, mudaram as revisões de **Allan1** e **Personagem Etapa 10** em uma sala com atividade simultânea. A autoria não foi determinada. Nenhuma dessas edições foi sobrescrita. A consulta final não encontrou carta, efeito ou evento de ensaio AG1 no recorte verificado.

| Verificação pendente | Motivo e próximo ensaio |
|---|---|
| Partida publicada com dois logins ativos | A sessão disponível era observadora. Repetir ataque, ocultação, reabertura e perda real de rede com mestre e jogador participantes. Validar autenticação, Realtime e entrega entre aparelhos. |
| Concorrência no serviço e disputa pelo baú | Não houve sobreposição remota comprovada. O [roteiro do baú](../supabase/tests/rpg9_11_concorrencia.sql) consome a oportunidade preparada. Usar duas conexões independentes em cópia descartável com a mesma versão do serviço. |
| Legado, modos e reconstrução | A amostra cobriu registros existentes e abertura dos modos. Faltam restauração de backup histórico, impressão e partidas completas genérica e GURPS. Validar as duas migrações antigas ao reconstruir uma base vazia fora da campanha. |
| Cobertura ampliada | A auditoria usou perfis e cenários específicos. Não houve prova exaustiva de todas as políticas, ensaio de carga prolongada ou medição em aparelho físico. |

**Encaminhamento.** Registrar correções separadas para os quatro achados, repetir seus passos e manter a Etapa 18 em validação. Esta entrega altera apenas documentação e evidências. Não houve mudança nas regras, no código de jogo nem nas migrações.
