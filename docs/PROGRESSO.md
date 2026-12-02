# RPG 9 — Controle de progresso

Atualização inicial: 02/12/2026. Fonte do escopo: [Plano diretor](PLANO_DIRETOR_RPG9.md).

Estados permitidos: **Planejada**, **Em desenvolvimento**, **Implementada** (código incorporado), **Em validação** (testes práticos pendentes), **Aprovada** (aprovação explícita do proprietário). Registrar bloqueios e trabalho parcial nas notas, sem declarar aprovação por inferência.

Etapa 00: documentação preparada para incorporação à main; nenhuma modificação funcional. Após merge, a documentação é considerada incorporada. Aprovação do proprietário ainda não registrada.

Revisão 00-A (fora das 50 etapas): dX com X=20, por decisão explícita do proprietário. Motor e interface em validação; migração aplicada 20261202101007; faixas verificadas por enumeração e 2.000 rolagens verificadas na migração. Teste prático na mesa pendente. Não inclui revisão de evolução de atributos, PA ou requisitos de nível.

Revisão 00-B (fora das 50 etapas): PE progressivos e nível mínimo das cartas não básicas, NPCs isentos. Em validação; migração 20261202101716 aplicada. Testes SQL de custo, crédito, saldo insuficiente, não duplicação após perda/recuperação de nível, bloqueio de jogador e isenção de NPC executados com reversão das alterações de teste. As 20 cartas existentes continuam nível 1. Teste prático pelo navegador pendente; não encerra etapas 09, 32 ou 33.

Revisão 00-C (fora das 50 etapas): ganho variável de PE, padrão máximo entre 2 e piso(nível/2), configurável pelo mestre (fixo ou proporcional). Migração 20261202113034 aplicada; saldos históricos preservados. Verificados cálculo acumulado, saltos de nível, não duplicação ao recuperar níveis, ganho fixo e rejeição de divisor zero em testes SQL revertidos. Interface e exportação de fichas ajustadas; teste prático pelo navegador pendente. Não encerra a etapa 33.

Revisão 00-D (documental; plano v1.1, 02/12/2026): antecipadas cartas estruturais (raça e arquétipo), Guerreiro piloto e teste de habilidade com PA para a primeira entrega, 01-A. O escopo original de maldições permanece em 01-B. Autossuficiência das cartas, visibilidade autorizada, liberdade de ação sem carta e manual conciso incorporados aos critérios. Mantidas as 50 etapas, 14 fases e registros anteriores. Nenhuma implementação de 01-A ou 01-B foi executada nesta revisão; próximo passo: 01-A, criação e validação em sala de teste. As revisões 00-A/00-B/00-C continuam em validação.

### 01-A · Em validação — 02/12/2026

Na sala **Laboratório 01-A · Guerreiro piloto**, a conta administradora é mestre. Há duas fichas independentes, **Guerreiro piloto** e **Guerreiro reserva**, e um **Alvo de treino** visível aos jogadores. O arquétipo experimental concede Firmeza (+1 D efetivo) e Golpe treinado. A raça Humano exemplifica um vínculo sem modificadores. A criação de novas campanhas continua sem esses dados experimentais.

**Como jogar.** Em **Fichas**, abra **Guerreiro piloto → Ver ficha → Cartas estruturais**. Escolha **Alvo de treino** e clique em **Usar Golpe treinado**. O mestre rola a defesa do NPC e, se o golpe acertar, confirma a perda de FV em **Resultados das cartas**. A primeira ação da categoria custa 1 PA, a segunda custa 2 PA. Avançar o turno repõe o saldo. Em **Fichas → Cartas estruturais**, o mestre cadastra modelos, passivos e habilidades. Em **Alterar vínculos estruturais**, escolhe os modelos para cada ficha. Para testar com outra conta, o jogador entra por convite e cria e confirma sua ficha; o mestre lhe atribui Humano e Guerreiro. Para testar a independência de duas fichas, use **Criar NPC a partir desta ficha**.

**Evidências.** As RPCs da plataforma foram exercitadas com identidades de mestre e jogador. A suíte reversível cobre a privacidade das fichas, vínculo exclusivo do mestre, tentativa fora de vez, repetição, nível 1, Firmeza sem duplicação, remoção, ausência das zonas de inventário, integridade da Mão, PA e custo em FM, modo narrativo, uso de carta comum e isolamento de GURPS e genérico. Em uma jogada mantida no histórico, duas submissões concorrentes da mesma revisão produziram um débito de 1 PA e um único ataque. Acerto 21 contra defesa 20, dano de 3 FV confirmado. O alvo recuperou os 3 FV e o turno avançou.

**Interface.** Chromium a 390 e 1280 px, com o estado da sala real, exercitou a navegação da ficha, as regras, a seleção de alvo, o botão de uso, o bloqueio de repetição e a edição da habilidade. O pedido gerado pelo botão foi enviado ao Supabase. A criação da segunda sessão pelo navegador de teste falhou ao iniciar o cadastro. O proprietário testou na plataforma o Golpe treinado como mestre, o débito de PA e os resultados de defesa e acerto. Considerou a 01-A satisfatória após o teste de resolução. A partida simultânea com dois navegadores autenticados segue sem verificação. [Teste SQL reproduzível](../supabase/tests/rpg9_01a.sql).

| Etapa | Funcionalidade | Estado | Notas |
|---|---|---|---|
| 01 | Cartas estruturais, template piloto e vínculos obrigatórios | Em desenvolvimento | 01-A em validação. 01-B planejada. |
| 02 | Dano e consequências independentes | Planejada | — |
| 03 | Gatilhos automáticos | Planejada | — |
| 04 | Condições restritivas | Planejada | — |
| 05 | Recuperação e encerramento de condições | Planejada | — |
| 06 | Tipos de dano, imunidades e vulnerabilidades | Planejada | — |
| 07 | Relógio narrativo | Planejada | — |
| 08 | Fabricação, reparação e consumíveis | Planejada | — |
| 09 | Inventário, equipamentos e recompensas | Planejada | Requisito de nível antecipado na revisão 00-B; demais itens pendentes. |
| 10 | Comportamento semiautomático de NPCs | Planejada | — |
| 11 | Interações automatizadas com o cenário | Planejada | — |
| 12 | Interface integrada de jogo | Planejada | — |
| 13 | Ficha visual de personagens, NPCs e criaturas | Planejada | Refinar ficha mínima de 01-A; regras completas e ações estruturais. |
| 14 | Miniaturas e visualização das cartas | Planejada | — |
| 15 | Visibilidade dinâmica das informações | Planejada | — |
| 16 | Mapa com indicadores de jogo | Planejada | — |
| 17 | Interface de combate e barra de habilidades | Planejada | — |
| 18 | Eventos e feedback visual | Planejada | — |
| 19 | Cenários e ambientação | Planejada | — |
| 20 | Diálogos e decisões interativas | Planejada | — |
| 21 | Diário da aventura e missões | Planejada | — |
| 22 | Personalização e refinamento geral | Planejada | — |
| 23 | Mapa-múndi e viagens | Planejada | — |
| 24 | Exploração em primeira pessoa | Planejada | — |
| 25 | Exploração, segredos e descobertas | Planejada | — |
| 26 | Encontros aleatórios e eventos preparados | Planejada | — |
| 27 | Posicionamento, alcance e áreas de efeito | Planejada | — |
| 28 | Interações elementais e ambientais | Planejada | — |
| 29 | Técnicas combinadas entre personagens | Planejada | — |
| 30 | Invocações, familiares e companheiros | Planejada | — |
| 31 | Chefes com fases de combate | Planejada | — |
| 32 | Árvores de habilidades | Planejada | — |
| 33 | Experiência e progressão automática | Planejada | PE progressivos antecipados nas revisões 00-B/00-C; XP e demais itens pendentes. |
| 34 | Comércio e mercadores | Planejada | — |
| 35 | Identificação e raridade de itens | Planejada | — |
| 36 | Acampamento e atividades entre aventuras | Planejada | — |
| 37 | Reputação, facções e relacionamentos | Planejada | — |
| 38 | Decisões que modificam o mundo | Planejada | — |
| 39 | Editor visual de eventos | Planejada | — |
| 40 | Biblioteca de aventuras reutilizáveis | Planejada | — |
| 41 | Painel de direção do mestre | Planejada | — |
| 42 | Automação configurável da mesa | Planejada | — |
| 43 | Modo de intervenção rápida do mestre | Planejada | — |
| 44 | Histórico de operações, correção e desfazer | Planejada | — |
| 45 | Ações improvisadas transformadas em regras | Planejada | — |
| 46 | Bestiário e biblioteca de personagens | Planejada | Expandir o núcleo de modelos entregue em 01-A. |
| 47 | Conjuntos de cartas e expansões | Planejada | — |
| 48 | Simulador de regras e balanceamento | Planejada | — |
| 49 | Integração entre RPG físico e digital | Planejada | — |
| 50 | Consolidação e lançamento da Primeira Edição | Planejada | — |

## Linha de base anterior à Etapa 00

Referência: commit c0761bcfabd87cd68b8adac05760f702d5398570 (PR #1). Chat, dados, salas, fichas, cartas, mapas e mecanismos RPG 9 já existentes não são declarados integralmente verificados nesta etapa documental. Resistência opcional da carta integrada aos testes direcionados; migração aplicada, validação de configurações positivas/inválidas e sintaxe JS verificadas na conversa anterior; teste prático em sessão pendente. Consequências de resistência aceitam ajustes fixos, não dano variável de outra rolagem. Nenhuma das 50 etapas está marcada como concluída apenas por haver componentes existentes.

## Registro por implementação

Para cada mudança acrescentar data, etapa/subetapa, branch/commit/PR, arquivos/migrações, critérios atendidos, testes executados e resultados, testes não executados, impacto no consumo/permissões, limitações e próximo passo. Registrar aprovação somente quando o proprietário confirmar. Se houver execução simultânea, atualizar apenas a etapa pertinente e reconciliar conflitos antes de publicar.
