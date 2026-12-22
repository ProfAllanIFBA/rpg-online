# Auditoria Geral 2 do RPG 9

**21/12/2026 · Etapas 01–31 · Em validação pelo proprietário**

## Diagnóstico inicial de 21/12/2026

A aventura chegou à última fase do Guardião de Bronze. O relógio, o inventário e os custos puderam ser acompanhados entre os trechos da partida. Nos casos exercitados, repetir a confirmação não duplicou os prêmios, o dano, o custo da técnica, a entidade nem a entrada de fase. **A pendência de maior impacto na decisão do jogador era o dado desatualizado no formulário aberto.** O servidor usou o dado correto. A leitura do estado completo também merecia investigação antes de ampliar a campanha.

Não reproduzi problema crítico ou alto nesta amostra. Há dois achados médios e dois baixos, um deles restrito aos testes. A seleção de alvos sobrepostos passou na repetição isolada. Faltam a disputa pela primeira confirmação com gravação definitiva, a sessão simultânea de mestre e jogador no site e o celular físico. Nenhuma aprovação registrada. A entrega inicial alterou apenas o relatório, o progresso e o histórico.

## Correções de 22/12/2026

O [PR 56](https://github.com/ProfAllanIFBA/rpg-online/pull/56) trata os quatro achados. A [migração 20261222135637](../supabase/migrations/20261222135637_rpg9_auditoria_geral_2.sql) foi aplicada no Supabase. As seções seguintes descrevem o diagnóstico de 21/12, anterior às correções.

### Repetição da Etapa 25 e conferência visual · 22/12/2026

**Resultado acumulado após a correção.** Os 34 roteiros anteriores tiveram resultado positivo, além de [rpg9_ag2.sql](../supabase/tests/rpg9_ag2.sql). A contagem inclui os preparos alternativos de 16, 19 e 30 descritos abaixo. O [roteiro 25](../supabase/tests/rpg9_25.sql) agora preserva o histórico das três regras ao vincular suas descobertas e avaliações a três registros temporários na Galeria do vigia dentro da transação. Executar o arquivo inteiro, incluindo o ROLLBACK. As asserções originais passaram duas vezes no Supabase com a migração 20261222135637. Cobrem sigilo individual e de grupo, acesso direto, mídia, reenvio, teste iniciado com d20 antes da mudança para d7 e entrada na cripta. Depois da reversão, a fortaleza conservava três descobertas, três avaliações e duas investigações. A sala continuava com três cenas abertas, 251 eventos, d20 e minuto 153.

**Interface.** Conferi 64 URLs do Pages com a base do [PR 56](https://github.com/ProfAllanIFBA/rpg-online/pull/56). No Chromium 158, abri uma cópia local de mesa.html com os módulos da aplicação e respostas simuladas de sessão, RPC e chat. Em 1440 × 1000 com mouse e 390 × 844 com toque emulado, usei Cena → Rolar d20 avulso com Agilidade e bônus −3. A troca para d7 exigiu confirmação. Uma recusa P9001 durante o envio trouxe d9 e exigiu outra confirmação, preservando os campos. Houve um único aceite. Dez avisos juntos provocaram uma leitura de estado e nenhuma da cena idêntica. Uma nova revisão pediu a cena.

**Ajuste AG2-03.** O selo de rolagem sobrepunha parte de Recolher histórico do chat. O CSS v31 reserva espaço ao lado do título somente com feedback completo ou reduzido no RPG 9. Conferi Esquivar, Aparar, Bloquear, Resposta aberta e Receber sem defesa nos três modos, nos dois tamanhos. As quatro rolagens mostraram um selo cada com feedback ativo. A resposta sem dado, o reenvio, o resumo sem rolagem e o modo desligado não geraram selo. Em nove larguras de 320 a 1920 px, com duas fontes, dois títulos e uma ou cem rolagens, as 72 combinações mantiveram o botão no lugar, sem sobreposição nem rolagem horizontal da página.

**Site publicado.** [PR 57](https://github.com/ProfAllanIFBA/rpg-online/pull/57) incorporado em `0a83a20`. [Publicação concluída](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/51166032417). Os corpos HTTP de 12 arquivos coincidiram com os testados, incluindo mesa.html, rpg9.css v31, rpg9.js v45, modo v59, jogadas v49 e feedback v23. Com a conta convidada existente no Laboratório de Testes, abri Cena → Rolar d20 avulso, selecionei Agilidade (Atual 2), digitei −3 e fechei sem enviar. Recolhi e reabri o histórico. Após recarregar e abrir Cena, a mesa recuperou Sob a fortaleza, turno 4, vez livre e 2/2 PA. O total de eventos continuou em 251. A troca de dado durante o envio e os destaques de combate foram exercitados no ambiente isolado, sem alterar o dado da sala publicada.

A verificação no navegador isolado não comprova a entrega de eventos entre dois perfis autenticados. Permanecem pendentes essa partida simultânea, queda e reconexão reais, aparelho físico, primeira confirmação concorrente com gravação definitiva e restauração de legado. A auditoria segue em validação.

### Como conferir na mesa

- **AG2-01.** Em Cena, abrir **Rolar d20 avulso**, preencher o bônus e manter a janela aberta enquanto o mestre muda para d7. Conferir o título, o botão e a caixa de confirmação. Uma segunda troca desmarca a caixa. A RPC recusa o valor antigo com `P9001` antes do sorteio. O cliente recarrega a mesa sem reenviar. Clientes antigos podem omitir `faces_esperadas`. O dado usado continua sendo o do servidor. Ações iniciadas conservam o dado de origem.
- **AG2-02.** Avisos no mesmo ciclo compartilham uma consulta. Se houver aviso durante a leitura, a fila consulta de novo. A cena ativa é relida se o estado mudou, se falta a revisão ou se o mapa está desatualizado. Os avisos do mapa e a recarga na reconexão permanecem independentes. Oito funções internas passaram a reutilizar planos de consulta em PL/pgSQL. Cada chamada reavalia o usuário e a cena.
- **AG2-03.** Usar Esquivar, Aparar ou Bloquear e Resposta aberta. A RPC identifica a rolagem e o relato completo recebe 🎲. Conferir o destaque no chat com feedback completo e reduzido e sua ausência no modo desligado. Receber sem defender, validar sem novo dado e ler o resumo reservado a terceiros não geram o destaque. O cliente guarda até 256 identificadores recentes para suprimir repetições.
- **AG2-04.** Executar os roteiros 02–11, 21, 27 e 28 separadamente com o ROLLBACK final. Os preparos são locais à transação. O 04 envia os campos aceitos na edição da ficha. Os roteiros de área verificam os alvos pelos IDs e a exclusão do oculto, mesmo com NPCs adicionais. O 17 verifica rolagens e respostas sem dado. O [novo roteiro](../supabase/tests/rpg9_ag2.sql) cobre mudança entre abertura e envio, ausência de evento quando a rolagem é recusada, cliente legado e revisão da cena.

### Medições e limites da primeira execução das correções

Repetição em Sob a fortaleza com o papel authenticated de cada perfil. Para cada consulta, uma execução de aquecimento e média das cinco seguintes em ms no servidor, antes e com a migração em transação reversível. As respostas agregadas tiveram a mesma assinatura após excluir a nova chave `cena_revisao`. O estado cresceu 21 bytes em cada perfil. A amostra não mede rede nem renderização.

| Perfil | Estado antes | Estado depois | Cena antes | Cena depois |
|---|---:|---:|---:|---:|
| Convidado | 367,55 | 96,84 | 94,01 | 29,08 |
| Mestre | 246,48 | 140,71 | 26,66 | 14,33 |

No banco atualizado, **33 dos 34 roteiros anteriores tiveram êxito confirmado**. A execução de 25 foi interrompida sem resultado. Três cópias tiveram preparo alternativo durante a execução. Em 16, opções vazias com revisão inicial 1 e revisões seguintes correspondentes. Em 19, confirmação de que a ambientação e os arquivos já estavam ausentes. Em 30, reversão do vínculo experimental em subtransação. O teste específico AG2 também passou. Ao fim foram verificadas três cenas abertas e d20 no Laboratório.

Em JavaScript com elementos de interface e RPCs simulados, foram verificadas duas trocas de dado (d20 → d7 → d9), bônus −3 preservado, uma única rolagem aceita, dez avisos simultâneos com uma leitura de estado e nenhuma da cena idêntica, aviso durante a leitura, revisão pendente, mudança de permissão, servidor legado, deduplicação e os três modos de feedback. A validação visual posterior está descrita acima. Permanecem pendentes dois perfis simultâneos no site, reconexão real, dispositivo físico, primeira confirmação concorrente com gravação definitiva e restauração de legado. Sem aprovação registrada.

## Base verificada antes dos ensaios

| Fonte | Conferência |
|---|---|
| [main examinada](https://github.com/ProfAllanIFBA/rpg-online/tree/30cc0c8f1eaca2b056ea824f881c4b83785704f1) | [AGENTS](../AGENTS.md), [Plano Diretor](PLANO_DIRETOR_RPG9.md#auditoria-geral-2), [Princípios](PRINCIPIOS_RPG9.md), [Progresso](PROGRESSO.md), [Histórico](CHANGELOG.md) e [Auditoria Geral 1](AUDITORIA_GERAL_1.md). Etapa 31 incorporada pelo [PR 55](https://github.com/ProfAllanIFBA/rpg-online/pull/55), seguida do registro de publicação em `30cc0c8`. |
| [GitHub Pages](https://profallanifba.github.io/rpg-online/) | Comparei os corpos HTTP com o Git. Coincidiram 69/69 arquivos HTML, JS e CSS rastreados e 76/76 URLs com versão verificadas, incluindo as relativas de GURPS. As amostras se sobrepõem. `mesa.html` SHA-256 `04f12d13d2fce1c97f7e8b6bf12309dea7782939ec6d15f21d3cc1f0a9bc9477`. Entrada com rpg9.js v44, modo v58, cena v31, chefes v1 e CSS v30. Sintaxe de 61 JS conferida com Node. |
| Supabase real | Projeto saudável, PostgreSQL 17.12.0.002, 317 funções e RLS habilitada em 66/66 tabelas comuns de `rpg9`. Das 90 versões registradas, 88 correspondem às [migrações do Git](../supabase/migrations), inclusive [20261222003936](../supabase/migrations/20261222003936_rpg9_chefes_fases.sql). Permanecem apenas no serviço as duas versões antigas `20261129012047` e `20261129020728`. A comparação de versões não prova restauração de banco vazio nem equivalência integral do SQL. |
| Laboratório de Testes | Mesa d20, minuto 153. Pátio de treino, Pátio ao anoitecer e Sob a fortaleza abertos. **Explorador · Etapa 11** participa da fortaleza no turno 4. O chefe já estava em Último ímpeto, com 8 FV, 4 FM, 3 FE e 2 PA. O ensaio retomou a demonstração existente. |

## O que foi testado em cada ambiente

| Ambiente | Evidência direta | Limite |
|---|---|---|
| Desktop, site publicado | Entrei em **Minhas salas → Laboratório de Testes → Acessar mesa de jogo** com a conta convidada existente. Na Cena, o painel Chefes mostrou Último ímpeto e a descrição pública, sem edição. Em **Preparar Bola de Fogo → Selecionar alvo pelo mapa**, escolhi Personagem Etapa 23. A prévia apontou distância 4 u, alcance 6 u e raio 2 u. O resumo indicou 1 PA e 1 FE. Cancelei com 2/2 PA. | Não enviei a proposta ao mestre pelo site. Os desfechos abaixo foram executados no Supabase. |
| Desktop, recarga real | Consultei os objetivos concluídos de Lia e da caixa, a Fortaleza do Vale e as rotas de 30 e 45 minutos. Após recarregar, voltaram conexão, cena, turno, ficha e histórico com o Brado e a fase pública. | Os registros antigos no chat são evidência de leitura. A recarga não prova entrega de um evento novo entre aparelhos nem preservação de um formulário pendente. |
| Chromium 158 isolado, 1440 × 1000 com mouse e 390 × 844 com toque emulado | Componentes da main com dados controlados. Clique e toque em pinos coincidentes, formulário de dado, filtro do feedback, persistência de tema Medieval e modo compacto após recarga. Outra identidade local manteve Escuro. Carreguei **Jogadas → Liberar ação na hora** de genérico e GURPS. Padrões 1d6 e 3d6, ambos com ajuste 0. | Testes de componentes, com transporte simulado. Não houve campanha completa nesses dois modos, impressão física, áudio real ou avaliação de todos os tamanhos de tela. |
| Celular físico | **Nenhum teste.** | Faltam toque real, teclado, suspensão, retorno, rede móvel e desempenho no aparelho. |
| Supabase | Funções públicas com as identidades existentes por contexto SQL. Os blocos de permissões usaram o papel `authenticated`. Há também verificações e preparos privilegiados. Testes de escrita em transações revertidas, com asserções habilitadas. | O contexto SQL não exercita login, renovação de token ou transporte HTTP. Os metadados de mídia de teste não correspondem a uploads reais. |

## Aventura integrada no Laboratório

Em uma única transação, encadeei trechos dos [roteiros do projeto](../supabase/tests) e registrei os saldos a cada passagem. O mestre e os jogadores foram alternados por identidade. Preparei temporariamente o elenco para o Explorador negociar no Pátio ao anoitecer e voltar a Sob a fortaleza. A mudança do elenco foi feita no preparo SQL. As viagens alteraram a posição do grupo no mapa-múndi. Não se deduz delas uma transferência automática de ficha entre cenas.

| Ponto de leitura | Minuto | Dado da mesa | PA | FE | Chaves de bronze | Eventos na sala |
|---|---:|---:|---:|---:|---:|---:|
| Entrada | 153 | d20 | 2 | 1 | 1 | 251 |
| Diálogo e diário | 153 | d20 | 2 | 1 | 3 | 261 |
| Encontros e duas viagens | 233 | d7 | 2 | 1 | 3 | 270 |
| Descoberta e entrada na cripta | 233 | d7 | 2 | 1 | 3 | 270 |
| Bola de Fogo, após preparo do combate | 233 | d20 | 7 | 5 | 3 | 278 |
| Chama em dupla | 233 | d20 | 4 | 4 | 3 | 281 |
| Invocação e expiração | 235 | d20 | 3 | 4 | 3 | 288 |
| Chefe, correção e salto | 235 | d20 | 3 | 4 | 3 | 295 |

**Como interpretar.** PA, FE e chaves são do Explorador. Os eventos incluem atos do mestre e preparos que geraram histórico. As trocas de dado foram deliberadas. Preparei 8 PA e 6 FE no início do combate para exercitar a sequência sem recompor o saldo entre área, dupla e invocação. Esse ajuste de teste não é ganho de viagem nem regra de balanceamento.

1. **Pátio ao anoitecer.** O mestre alternou para ilustração. O convidado consultou a ambientação e escolheu negociar o salvo-conduto com Lia. O teste de C contra ND 1, com C temporariamente elevado, foi reenviado. A primeira missão teve um registro de conclusão e uma chave. O objetivo seguinte combinou progresso manual e interação com o balcão. A segunda chave veio de outro objetivo, oculto e já concluído, quando o mestre o revelou. Uma tentativa de repetir a primeira entrega foi recusada. [Diálogo e recompensas](../supabase/tests/rpg9_21.sql#L111-L173).
2. **Estrada e retorno.** Sorteio em d7, confirmação repetida, opção Sem encontro, substituição e arbitragem. O NPC visível entrou uma vez e o reservado não apareceu ao convidado. Avancei 2 e 3 minutos, repeti o avanço obsoleto e confirmei duas vezes a mesma viagem pela Estrada da Guarda. Houve uma proposta fixa. O retorno pelo Caminho do Riacho gerou a verificação de viagem. A conta fechou em 153 + 5 + 30 + 45 = 233. O [teste independente de viagem](../supabase/tests/rpg9_23.sql) também conferiu consumo, liberação única de recarga, expiração e sentido da rota.
3. **Átrio e Cripta azul.** Repeti a busca e a rolagem dirigida. O teste aberto com d20 conservou as faces após mudar para d7. A saída particular não moveu o grupo. Outro participante não recebeu a pista individual nem conseguiu rolar a investigação alheia. O mestre arbitrou, revelou ao grupo e a passagem ficou transitável. A exploração manteve horário e localidade. [Descobertas](../supabase/tests/rpg9_25.sql#L112-L176).
4. **Área e ambiente.** Mantive o elenco ampliado, afastei os demais pinos e confirmei explicitamente dois NPCs. Uma confirmação repetida consumiu 1 PA e 1 FE no total. Deslocar o alvo invalidou a prévia elemental. A cadeia registrou seis reações, uma condição Em chamas no alvo previsto e um teste de resistência em d7, seguido de Abalo. O reenvio não criou eventos adicionais. O chat do convidado incluiu Ignição e omitiu as propriedades privadas. [Interações](../supabase/tests/rpg9_28.sql#L75-L124).
5. **Técnica combinada.** Dois controladores aceitaram separadamente. O segundo uso de Bola de Fogo no turno custou 2 PA, acrescidos de 1 PA experimental da técnica e 1 FE da carta. O parceiro passou de 6 para 5 PA e gastou 1 FM. O resultado manteve d7 após a volta ao d20. Execução repetida, cancelamento tardio e resolução repetida preservaram uma aplicação. A suíte separada incluiu NPC, habilidade estrutural, troca de alvo, recusa por falta de PA ou FM e outra cena. [Duplas](../supabase/tests/rpg9_29.sql).
6. **Entidades.** Chamar o lume custou 1 PA. A confirmação repetida criou uma instância. O controlador moveu o pino, o mestre reassumiu e transferiu o controle. A instância usou uma carga do Clarão, mantendo duas no modelo. O Espírito permaneceu no primeiro minuto e saiu no segundo, dispensando a pendência. Em variações separadas, um **Familiar** expirou após dois avanços feitos no Pátio de treino e o mestre encerrou um **Companheiro** com reenvio. A [suíte de resistência](../supabase/tests/rpg9_30_resistencia.sql) cobriu criação condicionada e prazo por turno.
7. **Chefe.** Parti da revisão 3, corrigi para Vigília, reativei a automação, recuperei FV e FE e preparei os contadores de uso. O efeito repetido de −4 FV levou de 12 a 8 e liberou o Brado. Curar não retrocedeu a fase. O Brado confirmado duas vezes levou a Último ímpeto com uma origem de ação, custo de 1 PA e 1 FE e bônus final +3 F. A cópia de controle e o modelo mantiveram seus dados. Ocultar o pino retirou o chefe da projeção do convidado. A correção desligou a automação sem estorno. Após reativá-la, a queda de 10 FV saltou da primeira à última fase. O histórico inclui também os comandos de automação. [Roteiro inicial](../supabase/tests/rpg9_31.sql) adaptado às revisões existentes e [checagens posteriores](../supabase/tests/rpg9_31_checagens.sql) sem adaptação.

No fim, consultei o estado como mestre nas três cenas abertas. Todas devolveram **235 minutos**. Após a reversão, a mesa voltou a 153, d20, 251 eventos, chefe na revisão 3 e Explorador com 2 PA. A conferência encontrou novamente 11 cenas, 46 fichas, 101 cartas, 59 ações e 67 efeitos. São contagens de controle, sem pretensão de comparar cada campo da base.

## Concorrência e sincronização

Duas chamadas independentes ao Supabase, com identificadores de conexão distintos e horários do próprio banco, comprovaram sobreposição. Em cada par a primeira sessão reteve a transação aberta após a RPC. Ambas terminaram em reversão. Horários UTC de 22/12, ainda 21/12 em Brasília.

| Operação | Primeira sessão, início até saída | Segunda sessão, início até resposta | Resultado |
|---|---|---|---|
| Corrigir o mesmo chefe da fase 3 para 1, revisão 3 | 02:20:50,995 a 02:20:55,024 | 02:20:51,368 a 02:20:55,047 | A segunda demorou 3,68 s. Cada sessão viu a revisão 4 na própria transação. Após a reversão da primeira, a revisão 3 voltou a valer. |
| Reenviar a confirmação do mesmo Brado já aplicado | 02:37:26,849 a 02:37:29,863 | 02:37:27,151 a 02:37:29,875 | A segunda demorou 2,72 s. Ambas verificaram 251 eventos, três registros no histórico do chefe, revisão 3, 2 PA e 3 FE. |

**Alcance da evidência.** Esses tempos incluem espera deliberada e não são medidas de desempenho normal. Ficou demonstrada a sobreposição e a ausência de duplicação no reenvio de uma ação já aplicada. A disputa pelo primeiro uso com uma transação vencedora confirmada permanece pendente. A Câmara do tesouro está encerrada e o [roteiro de concorrência do baú](../supabase/tests/rpg9_11_concorrencia.sql) grava o desfecho. Não o executei sobre a oportunidade existente. Para fechar a pendência, usar uma cópia descartável com dois controladores, mesma revisão e gravação do primeiro pedido. Conferir um prêmio e a recusa do segundo.

### Desempenho e volume

Medi no banco seis chamadas por operação e perfil em Sob a fortaleza, descartando a primeira. A tabela mostra a média de cinco execuções e o tamanho máximo em bytes de JSON convertido em texto. Os tempos incluem a chamada no servidor, sem transporte, compressão, desenho ou espera deliberada.

| Consulta | Convidado, ms | Bytes | Mestre, ms | Bytes |
|---|---:|---:|---:|---:|
| Estado da mesa | 378,65 | 18.562 | 256,12 | 209.305 |
| Cena | 100,51 | 3.422 | 28,52 | 7.758 |
| Histórico do chat | 4,41 | 8.688 | 3,39 | 9.948 |
| Diário | 0,72 | 1.797 | 0,77 | 3.547 |
| Mapa-múndi | 1,81 | 903 | 0,69 | 1.966 |

No intervalo de **23h11 a 23h21 de Brasília**, que inclui a navegação e a recarga, os registros de borda do projeto mostraram 46 entradas, das quais 41 em rotas de RPC. Foram 9 chamadas a `rpg9_na_cena`, 7 ao histórico, 7 à lista de participantes, 6 ao estado da mesa, 4 a `eh_participante` e 2 a cada uma das rotas de salas, perfil, mapa-múndi e diário. São totais do projeto nessa janela. Não é possível atribuir todas as entradas à aba auditada ou inferir quantas ocorreram por ação.

O [canal de presença](../presenca.js#L164-L208) separa atualizações da mesa, cena, chat, diário e mapa-múndi. A [assinatura de eventos](../mesa.html#L990-L1028) volta a consultar o histórico na conexão. A suíte 16 verificou mensagens de atualização no banco. A entrega entre dois navegadores autenticados, a queda real de rede e a retomada sob carga continuam abertas.

## Achados e procedimentos de reprodução

Escala aplicada nesta revisão. Crítico implica perda ou exposição grave. Alto compromete a integridade do jogo ou impede sua continuidade. Médio afeta uma decisão ou amplia de forma relevante o custo de uma operação frequente. Baixo preserva a resolução, mas prejudica percepção ou manutenção.

### Média · AG2-01 · Formulário conserva o dado anterior, AG1-02

**Reprodução e evidência.** Abrir Rolar d20 avulso, mudar a mesa para d7 e atualizar a interface mantendo o formulário aberto. Nos dois tamanhos isolados, disparei `mesa:estado` e renderizei novamente o controle externo. Este passou a d7, enquanto o título e a confirmação conservaram d20. Separadamente, o mestre alterou o dado no Supabase e a RPC avulsa do Explorador retornou 1d7.

**Causa e impacto.** [O formulário](../rpg9-jogadas.js#L140-L188) fixa os rótulos ao abrir e atualiza só os atributos. A pessoa pode decidir com a probabilidade errada. **Recomendação** — Atualizar os dois rótulos, detectar troca até o envio e pedir nova confirmação. Preservar o dado de ações já iniciadas. Até a correção, fechar e reabrir a janela depois da troca.

### Média · AG2-02 · Custo de atualização da mesa e da cena

**Reprodução e evidência.** Manter Cena ativa e repetir `estado_da_mesa` e `rpg9_cena` com o mesmo perfil, conforme a tabela. Somadas, as médias do convidado chegaram a 479,16 ms de trabalho no servidor. No mestre, fichas e cartas responderam por 175.801 dos 209.305 bytes do estado. Em cada largura isolada, dez chamadas simultâneas a `MesaCampanha.atualizar()` com resposta idêntica produziram duas leituras de estado e dois pedidos de atualização da cena no simulador.

**Causa e impacto.** [A fila](../rpg9.js#L235-L280) agrupa avisos, mas pede a cena ativa mesmo quando o estado retornado é idêntico. [A cena](../rpg9-cena.js#L228-L251) tem sua própria fila. Isso pode repetir trabalho e aumentar a espera em rajadas. A causa interna do maior tempo do convidado não foi isolada. O ensaio não demonstrou congelamento nem estabelece um limite contratual.

**Recomendação** — Medir planos e tempos por perfil. Comparar revisões de estado e cena antes de buscar novamente os mesmos dados, sem descartar uma mudança exclusiva do mapa, revogação de acesso ou reconexão. Repetir a medição com os dois perfis simultâneos e comparar as chamadas efetivamente transmitidas.

### Baixa · AG2-03 · Defesa sem destaque de rolagem, AG1-03

**Reprodução e evidência.** No [filtro de feedback](../rpg9-feedback.js#L103-L108), enviar dois eventos de dado separadamente. Uma defesa com a expressão 1d7 e sem prefixo gerou zero chamadas de destaque. O controle com prefixo 🎲 gerou uma em ambos os tamanhos. O teste atual isolou o filtro. A defesa completa na interface foi observada na [primeira auditoria](AUDITORIA_GERAL_1.md).

**Causa e impacto.** O reconhecimento depende do tipo e do início do texto. A defesa pode passar despercebida no chat. **Recomendação** — Usar um marcador de rolagem no conteúdo já autorizado e deduplicar pelo evento. Repetir Esquivar, Resposta aberta e teste reservado nos três níveis de feedback.

### Baixa · AG2-04 · Roteiros dependem do estado anterior, AG1-04

**Reprodução e evidência.** Executar separadamente os [roteiros SQL](../supabase/tests) na configuração inicial acima. Dos **34 arquivos de regressão**, 21 passaram diretamente e 13 precisaram da preparação abaixo. Todos os 34 concluíram após o preparo. Alterei apenas as cópias executadas dentro das transações, sem editar os testes no repositório.

| Roteiro | Impedimento observado | Preparo que permitiu chegar às asserções |
|---|---|---|
| 02, 03, 05–11 | Observador sem ação, seleção de ficha recusada ou presença em outra cena aberta | Marcar as cenas abertas do Laboratório como encerradas temporariamente no começo de cada transação. |
| [04](../supabase/tests/rpg9_04.sql#L135-L136) | A linha inteira da ficha passou a incluir `nome_mapa`. A proteção do nome de NPC interrompeu o teste de recuperação do jogador. | No mesmo isolamento, retirar apenas essa chave da entrada do jogador. A interface já [condiciona o envio](../rpg9-fichas.js#L728). |
| 21 | O Explorador estava na fortaleza, fora do elenco ativo do Pátio ao anoitecer. | Transferir temporariamente sua participação e a visibilidade para o Pátio da Etapa 19. |
| [27](../supabase/tests/rpg9_27.sql#L46) e [28](../supabase/tests/rpg9_28.sql#L74) | O elenco ampliado invalidou a expectativa fixa de duas opções. | Suspender participação e visibilidade do chefe e da cópia só nos dois roteiros. Na aventura integrada mantive ambos e confirmei os dois alvos pretendidos. |

**Impacto e recomendação.** Uma execução direta pode atribuir ao motor um erro de preparação ou deixar de testar o comportamento pretendido. Isolar elenco e recursos por cenário de teste, montar entradas com os campos aceitos pela interface e verificar os IDs esperados quando a regra permitir mais opções. Manter as negativas de acesso.

## Cobertura cumulativa e encerramento

- **Base e 01–11.** A amostra adicional de 00-E usou nome e códigos temporários, com reversão. Conferi limites e faixas para 3, 5, 7, 10, 20, 25 e 9.999 faces, dado original em ações pendentes e isolamento de outra mesa. As suítes 01-A e 01-B usaram seus laboratórios históricos. As demais cobriram cartas estruturais, maldições, PA, dano, gatilhos, bloqueios, recuperação, afinidades, tempo, oficina, inventário, NPCs e objetos.
- **12–18.** Reexecutei as suítes de cena, ficha, miniaturas, visibilidade, indicadores, barra e projeções do feedback. Incluem defesa, resistência, ajuda, custo, ocultação e turno. **AG1-01 passou no caso isolado.** Posicionei dois pinos no mesmo centro e cliquei ou toquei no superior. O [seletor](../rpg9-alvos.js#L48-L65) ofereceu os dois nomes e devolveu Personagem Etapa 12 quando escolhido. O teste no site usou o elenco da fortaleza, sem recriar os nove pinos originais.
- **19–31.** Além da aventura, foram testados sigilo de mídias, recusa de comandos de gestão, diário e mapa de outra sala, cancelamento, linha, cone, bordas, fora de alcance, mudança após prévia, reenvios e controle manual. A suíte posterior de chefes cobriu FM e FE, revisão obsoleta e fase privada sem relato. A Etapa 22 foi avaliada nos componentes de preferências.
- **Contagem reproduzível.** Os 34 arquivos são 01a, 01b, 02–21, 23–30, 30_resistencia, 31_checagens, nome_mapa e pa_cartas_combate, todos com prefixo `rpg9_`. Não entram na contagem 00-E, o roteiro inicial 31 adaptado, as variações de entidade, as disputas de conexão nem a aventura composta. Os instaladores persistentes não foram reaplicados.

**Encaminhamento.** Priorizar o dado avulso e medir a atualização de estado antes de decidir a otimização. Repetir a primeira confirmação concorrente em dados descartáveis, a partida em dois dispositivos e a restauração de legado. As correções dependem de autorização específica. A Etapa 32 continua planejada.
