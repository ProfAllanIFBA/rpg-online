# RPG 9 — Plano diretor canônico da Primeira Edição

**Versão:** 1.3 do planejamento · **Data:** 29/12/2026 · **Meta:** RPG 9 Primeira Edição (plataforma v1.0 e jogo físico).

Este documento consolida as 51 etapas e 14 fases do planejamento. A Etapa 00 é exclusivamente documental e não integra a contagem de 51. Em 11/12/2026, o proprietário autorizou separar a documentação enciclopédica e preparação para IAs na nova Etapa 50, transferindo a consolidação e o lançamento (antiga Etapa 50) integralmente para a Etapa 51. As etapas 01–49 e as 14 fases permanecem com a numeração anterior. Referências a 50 etapas em revisões anteriores registram o planejamento vigente na época. O plano é referência de desenvolvimento, não declaração de que todas as funcionalidades já existem. A numeração, os objetivos e os princípios só podem mudar com autorização explícita do proprietário. Dependências e critérios de conclusão abaixo são orientações técnicas adicionadas para execução verificável; podem ser refinados sem alterar o escopo acordado. Etapas complexas podem ser subdivididas (ex.: 02A, 02B), sem renumerar o roteiro. A aprovação de uma etapa é distinta da sua implementação.

Em 29/12/2026, o proprietário autorizou o [ciclo complementar U01–U10](#ciclo-complementar-u01u10--usabilidade-e-jogabilidade-da-cena) entre a Etapa 49-B e a Etapa 50, destinado à usabilidade, à jogabilidade e à validação prática, com prioridade para a Cena em computador. Mantêm-se as 51 etapas e as 14 fases. Ordem atual: 01–49-B → U01–U10 → 50 → 51.

A branch `main` do GitHub é a fonte oficial. Este plano define escopo, prioridades e ordem das etapas. [AGENTS.md](../AGENTS.md) reúne o procedimento de trabalho e os modelos sugeridos. Conversas, páginas de planejamento e cópias locais fornecem contexto complementar. Registre mudanças aprovadas nos documentos canônicos.

## Recomendações de modelos — 12/12/2026

O GPT-6.3 Astra passa a ser a primeira opção nas etapas atribuídas ao Astra, com os mesmos níveis High e Extra High. A distribuição das etapas Sol Medium e Sol High segue a tabela do [AGENTS.md](../AGENTS.md#modelos-recomendados). A escolha leva em conta a franquia do Work e do Codex em velocidade Padrão. A OpenAI informa cerca de três vezes mais uso incluído para o Astra 6.3 que para o Astra 6.2 no Plus. A tabela oficial de estimativas para mensagens locais ainda coloca o Sol 6.2 em uma faixa comparável à do Astra 6.3. [Franquia do Work e Codex](https://help.openai.com/en/articles/20001275-chatgpt-work-and-codex) · [Estimativas de uso](https://learn.chatgpt.com/docs/pricing?codex-pricing-plans=individual).

## Auditorias gerais do projeto

As auditorias são marcos de revisão cumulativa intercalados no roteiro de 51 etapas. Execute cada uma em um trabalho próprio, assim que a etapa que a antecede estiver implementada e testável. Use **GPT-6.3 Astra Extra High**, em velocidade **Padrão**, nas duas.

| Marco | Momento | Cobertura |
|---|---|---|
| [Auditoria Geral 1](#auditoria-geral-1) | Entre as Etapas 18 e 19 | Revisões da base e Etapas 01–18, com foco na partida de ponta a ponta. |
| [Auditoria Geral 2](#auditoria-geral-2) | Entre as Etapas 31 e 32 | Revisões da base e Etapas 01–31, com foco nas integrações das Etapas 19–31 e nas regressões da primeira auditoria. |

Em cada auditoria, identifique o commit da `main` e o estado correspondente do Supabase. Confronte as regras canônicas com o que está implementado e publicado. Reaproveite o Laboratório de Testes, as contas existentes e as suítes pertinentes. Combine verificações do servidor com sessões práticas de mestre e jogador em desktop e celular. Registre quais fluxos foram exercitados, a cobertura que ficou pendente e o motivo.

Entregue um relatório por gravidade com evidência, passos de reprodução, impacto e correções priorizadas. Registre no progresso a versão auditada, a conclusão e as pendências. Trate as correções em trabalho separado e use os resultados verificados como fonte para a Etapa 50 e para a consolidação da Etapa 51.

O roteiro também prevê uma [revisão focal condicional](#revisão-focal-após-a-etapa-45) antes da construção de conteúdo, se a integração das ferramentas do mestre apresentar falhas.

## Revisão da base — dX

Em 02/12/2026, o proprietário autorizou dX com X=20. O dado do RPG 9 é centralizado no motor; as três faixas de dano/efeito mantêm 30%/40%/30% (1–6, 7–14, 15–20). Esta revisão não renumera nem amplia as 50 etapas. O balanceamento das NDs existentes continua sujeito à revisão do mestre.

## Revisão 00-E — Dado único configurável e notação

Decisão do proprietário em 05/12/2026. Executar como ajuste transversal prioritário, antes de avançar para a Etapa 09, sem renumerar ou ampliar as 50 etapas. O valor definitivo do dado ainda será escolhido após experimentos de balanceamento. A configuração aceita inteiros de 3 a 9.999. X=20 é o padrão experimental.

- **Dado único:** X é o número de faces de um único dado fundamental para todas as rolagens da mesa. Oferecer ao mestre, nas configurações de regras da mesa, controle persistente e autorizado pelo servidor para alterar X durante os testes. Não permitir escolha de dado por carta, personagem ou rolagem avulsa. Outras mesas e modos genérico/GURPS não são afetados.
- **Gramática das cartas:** `1d` significa resultado natural do dado (ex.: acerto `1d + F`, esquiva `1d + A`). `1d*` significa rolar o mesmo dado e converter o resultado pela faixa I, II ou III segundo os valores da carta (ex.: dano de espada, I=1 FV, II=2 FV, III=3 FV; exemplo, não balanceamento definitivo). Manter as proporções 30%/40%/30%; para X que não permita divisão exata, arredondar os limites acumulados de 0,3X e 0,7X ao inteiro mais próximo, com empates para cima, e apresentar os intervalos e as probabilidades efetivas antes de salvar. O asterisco nunca indica outro tipo de dado.
- **Integração:** aplicar o X autoritativo da mesa a acertos, defesas, dano/efeito, resistência, testes manuais e direcionados, recuperação, fabricação, gatilhos naturais e rolagem avulsa; auditar demais chamadas do motor. Preservar a configuração das cartas e substituir a notação antiga nas apresentações, editores, impressão e documentação quando pertinente; interpretar os registros legados sem perda, sem substituição cega de texto livre. Exibir dado efetivo e resultado natural nas resoluções e no histórico; para `1d*`, mostrar também faixa e valor convertido.
- **Integridade:** revisar funções, defaults, restrições e validações hoje limitados a d10/d20; preservar X original dos testes e ações iniciados (inclusive defesas e resistências derivadas), histórico, NDs, valores de faixa, atributos, PA e demais custos. Não recalibrar nem reescrever resultados anteriores. Validar X no servidor, definir limites técnicos e política segura para alterações com ações pendentes; não fixar o dado definitivo sem aprovação do proprietário.
- **Aceitação:** usar o Laboratório de Testes existente e a mesma carta piloto em pelo menos d10, d20 e outro X válido, demonstrando `1d + F` e `1d*` com as respectivas faixas, incluindo limites de faixa e resultado natural máximo. Verificar rolagem avulsa com o mesmo dado, persistência após recarga, recusa de alteração pelo jogador, isolamento entre mesas, continuidade de ações antigas e regressões dos fluxos já implementados. Registrar testes reais, limitações e aprovação separadamente.

## Revisão 1.1 — Personagens estruturais e jogo sem consultas a manuais

Decisão do proprietário em 02/12/2026: raça e arquétipo (template, como Guerreiro ou Ladrão) são cartas estruturais, expostas ao lado da carta de personagem. Não integram Mão, Monte ou Descarte, não são sorteáveis, transferíveis ou descartáveis como cartas de jogo e podem ter formato físico próprio. Seus efeitos passivos e habilidades ativas ficam descritos integralmente na ficha; habilidades ativas têm custos de PA e demais recursos conforme sua regra, sem precisar ser sorteadas ou equipadas. A disponibilidade permanente não significa uso ilimitado: respeitar PA, condições, requisitos e limites aplicáveis. O mestre autoriza atribuição, alteração ou remoção estrutural. Arquétipos são opcionais, não classes rígidas.

**Autossuficiência das cartas:** cada habilidade, estrutural ou comum, apresenta texto suficiente para jogar: custo, atributo, teste/ND ou disputa, alvo, efeito, consequências, duração, limites, requisitos e exceções quando aplicáveis. A ficha visual reúne todas as habilidades utilizáveis, inclusive as temporariamente bloqueadas com o motivo. Miniaturas e ampliações são complementares: não deixar só o nome nem exigir consulta externa para resolver uma ação. Mestre e jogadores podem consultar o conteúdo das habilidades conhecidas e disponibilizadas à mesa; preservar segredos deliberados do mestre, cartas ocultas no Monte e dados privados. O manual curto ensina a gramática universal do sistema, não é catálogo de habilidades. A ausência de carta não proíbe ação narrativamente possível; mestre define teste, esforço, tempo e consequências ou resolve narrativamente.

**Ordem de execução:** antecipar o núcleo de modelos na Etapa 01-A (primeira entrega jogável), com um arquétipo Guerreiro experimental e teste real de habilidade que cobra PA. A Etapa 01-B preserva integralmente o escopo anterior de maldições. A Etapa 46 amplia a biblioteca; não adiar a primeira implementação de modelos até lá. Aplicar o princípio de autossuficiência a todas as 50 etapas; conservar numeração, 14 fases e funcionalidades previstas. Nenhuma etapa é considerada implementada por esta revisão.

**Base numérica vigente:** dado único com X=20 por padrão (configuração experimental por mesa e notação `1d`/`1d*` na Revisão 00-E); nove atributos; formação padrão 6 PE; ganho padrão por novo nível max(2, piso(nível/2)), configurável por mesa (revisões 00-A/00-B/00-C); custo de aumento Base igual ao valor pretendido, mínimo 1 por passo; acumulação; PA padrão 2 + piso((nível−1)/3); requisitos de nível das cartas não básicas para jogadores, NPCs isentos. Preservar saldos anteriores. Não fixar balanceamento das novas cartas sem aprovação.

## Visão do produto

RPG eletrônico híbrido: o mestre é parte humana do motor de jogo, interpreta situações imprevistas, define regras e controla narrativa; o motor digital calcula, aplica regras, sincroniza estados e apresenta o mundo. Referências conceituais: Baldur's Gate (liberdade e interação), Arcana/SNES (cartas e exploração), Final Fantasy (progressão e invocações), Chrono Trigger (cooperação). Não reproduzir conteúdo protegido desses jogos.

**Regra de ouro:** nenhuma limitação da plataforma limita a aventura. DX avulso, anotação e intervenção manual devem estar sempre disponíveis ao mestre. As partidas podem ocorrer antes da conclusão de todas as etapas. Automação é assistência, não condição para jogar.

Acompanhar os estados em [PROGRESSO.md](PROGRESSO.md), princípios em [PRINCIPIOS_RPG9.md](PRINCIPIOS_RPG9.md) e mudanças em [CHANGELOG.md](CHANGELOG.md). Instruções para agentes na raiz em [AGENTS.md](../AGENTS.md).

## Índice das fases

| Fase | Etapas | Tema |
|---|---|---|
| I | 01–03 | Cartas estruturais, vínculos e ampliação das cartas |
| II | 04–06 | Condições dos personagens |
| III | 07–09 | Recursos e tempo |
| IV | 10–12 | Automação do jogo |
| V | 13–18 | Interface visual e imersão |
| VI | 19–22 | Apresentação da aventura |
| VII | 23–26 | Exploração do mundo |
| VIII | 27–31 | Combate avançado e cooperação |
| IX | 32–35 | Progressão e economia |
| X | 36–38 | Mundo persistente |
| XI | 39–42 | Ferramentas de autoria |
| XII | 43–45 | Liberdade narrativa e controle |
| XIII | 46–47 | Construção de conteúdo |
| XIV | 48–49 → U01–U10 → 50–51 | Preparação da Primeira Edição, incluindo ciclo complementar de usabilidade |

## Fase I — Cartas estruturais, vínculos e ampliação das cartas

### Etapa 01 — Cartas estruturais, template piloto e vínculos obrigatórios

**Complexidade:** Média–alta (subdividir). **Dependências indicativas:** Base atual.

**Escopo:** Distinguir cartas estruturais de cartas de jogo. Reutilizar ações, efeitos e vínculos existentes quando compatíveis, sem duplicar o motor. Implementar primeiro 01-A (Guerreiro piloto), depois 01-B (maldições). A estrutura de vínculo deve diferenciar permanentemente uma carta estrutural de uma carta comum que ficou presa por maldição; uma maldição não transforma o item em carta estrutural nem elimina automaticamente seus custos/espaços.

#### 01-A — Raça, arquétipo e Guerreiro piloto

- Mestre cadastra cartas estruturais de raça e arquétipo (opcionais) com título, descrição, características passivas e habilidades ativas completas, reutilizáveis em fichas independentes. Associar ao personagem na formação ou por decisão do mestre, sem impor classe fixa. Não alterar personagens antigos sem ação explícita.
- Cartas e habilidades associadas ficam na área própria da ficha, sempre visíveis e disponíveis sem sorteio, Mão, Monte, Descarte ou equipamento. Não contam para limite de Mão/equipamento ou orçamento de PA de cartas iniciais; efeitos passivos não cobram PA por permanecer ativos. Ações ativas cobram PA normalmente em modo de turnos e seguem os demais custos, limites, alvos, testes, permissões e consequências da regra. Reaproveitar ações atuais inclusive no modo narrativo. Ações bloqueadas continuam legíveis com motivo; mestre mantém intervenção manual.
- Apresentar texto integral, custos, teste e efeito na própria ficha, com botão Usar para quem controla a ficha. Não depender da futura ficha visual sofisticada da Etapa 13. Conteúdo conhecido disponível ao mestre e participantes autorizados; não expor segredos nem fichas privadas. Autorizar atribuição/remoção estrutural somente ao mestre; validar servidor, não só interface.
- Alimentar a plataforma, em sala de teste isolada, com um arquétipo **Guerreiro (piloto)** de nível 1 e uma raça de exemplo (Humano, sem bônus obrigatório). A ficha pode ter F=2, V=2 e demais atributos zero (6 PE de formação, antes de modificadores); PA padrão 2. Proposta de carta estrutural para validar o motor, não balanceamento definitivo: característica passiva **Firmeza**, +1 D efetivo enquanto vinculada, sem custo; habilidade ativa **Golpe treinado**, 1 PA por uso base, acerto 1dX+F contra defesa 1dX+A do alvo, dano 1/2/3 FV nas faixas I/II/III se acertar, mestre confirma a consequência conforme fluxo vigente. Exibir essas regras integralmente, inclusive eventuais limites/multiplicador de repetição da categoria. Usar o fluxo atual de cartas e consequências; se necessário, ajustar o exemplo à capacidade existente sem inventar regra definitiva.
- Testar um jogador e mestre usando o piloto, incluindo um alvo NPC e cópia independente do modelo. Registrar evidências: habilidade ativa sem equipar/sortear; cobrança exata de PA, efeito e histórico; tentativa sem PA, fora de vez ou sem autorização rejeitada quando regras vigentes exigirem; passivo aplicado uma vez e removido apenas por intervenção autorizada; impedir guardar, sortear, descartar e transferir pela interface e RPC; não consumir espaço na Mão; persistir após reconexão; preservar cartas comuns, GURPS e genérico; verificar exibição legível em celular. Se não houver teste de navegador, não declarar playtest concluído: registrar pendência para o proprietário.

**Critério de conclusão 01-A:** criar ficha a partir do Guerreiro piloto, ver raça/arquétipo e regras integrais, executar Golpe treinado diretamente da ficha e confirmar débito e resolução; testar bloqueio por saldo insuficiente, vínculo protegido e passivo sem duplicação. Dados experimentais identificados e separados da campanha real.

#### 01-B — Maldições e vínculos obrigatórios

**Escopo:** Vínculo por personagem/carta, ativado ao receber, equipar, usar ou por ordem do mestre; bloqueio de desequipar, guardar, descartar e transferir; liberação individual pelo mestre; indicador visual. Preservar as cartas estruturais de 01-A.

**Critério de conclusão 01-B:** Equipar um anel com −1 C e comprovar que o jogador não o remove por nenhuma rota, inclusive RPC; mestre libera apenas o exemplar escolhido; bônus/redutor acompanha equipamento.

**Critério de conclusão da etapa 01:** 01-A e 01-B validadas conforme seus critérios; mestre e jogadores podem jogar com o template piloto e com as cartas comuns; sem regressão das permissões, PA ou vínculos existentes.

### Etapa 02 — Dano e consequências independentes

**Complexidade:** Média–alta. **Dependências indicativas:** Base atual.

**Escopo:** Múltiplas consequências por uso de habilidade estrutural ou carta comum, dano separado da resistência, efeitos no sucesso e na falha, alvos e durações distintos. Exibir consequências completas conhecidas na ficha/carta. Preservar configuração legada.

**Critério de conclusão:** Espada causa dano normal no acerto e abre resistência independente; sucesso evita apenas efeito secundário; falha aplica efeito uma única vez.

### Etapa 03 — Gatilhos automáticos

**Complexidade:** Média–alta. **Dependências indicativas:** 01–02.

**Escopo:** Gatilhos ao equipar/desequipar, vincular/desvincular estruturalmente, usar, acertar/errar, defender, receber dano, avançar turno e obter resultado natural no dX. Habilidades estruturais e comuns compartilham o motor; evitar ciclos de eventos e duplicação de passivos.

**Critério de conclusão:** Escudo aplica efeito ao atacante após defesa bem-sucedida; evento não dispara duas vezes nem gera recursão infinita.

## Fase II — Condições dos personagens

### Etapa 04 — Condições restritivas

**Complexidade:** Média–alta. **Dependências indicativas:** 02–03.

**Escopo:** Restringir cartas, categorias ou ações (inclusive habilidades estruturais, sem remover seu vínculo); modificar PA; bloquear movimento voluntário e recuperação de reservas; mostrar motivo de indisponibilidade; mestre pode liberar exceção.

**Critério de conclusão:** Silêncio impede categoria definida; paralisia bloqueia movimento e ações configuradas; servidor valida; mestre consegue intervir.

### Etapa 05 — Recuperação e encerramento de condições

**Complexidade:** Média. **Dependências indicativas:** 02–04.

**Escopo:** Teste para escapar, custo em PA, limite de tentativas, sucesso encerra condição; carta ou aliado pode remover efeito compatível.

**Ajuda externa.** Por condição, o mestre pode deixar a ajuda desativada, liberar a ajuda automática ou exigir um teste de quem ajuda. O teste tem atributo próprio e pode usar a ND do escape ou uma ND informada pelo mestre. O custo em PA recai sobre quem ajuda. Uma ajuda bem-sucedida pode liberar o alvo imediatamente ou programar a liberação após um número de turnos, respeitando o vencimento já previsto. O dX avulso e a arbitragem cobrem soluções improvisadas.

**Critério de conclusão:** Imobilização pode terminar após F contra ND e custo de 1 PA; falha respeita limite; mestre encerra manualmente.

### Etapa 06 — Tipos de dano, imunidades e vulnerabilidades

**Complexidade:** Média. **Dependências indicativas:** 02–04.

**Escopo:** Etiquetas configuráveis para dano e efeitos; imunidade, redução/amplificação de dano, bônus/redutor de resistência e proteção contra condições. Raças, arquétipos, criaturas e equipamentos podem expressar as mesmas propriedades; mostrar regra completa quando conhecida.

**Critério de conclusão:** Criatura imune a fogo recebe zero dano de fogo conforme regra; vulnerabilidade ao gelo é calculada; interação com proteção tem ordem definida.

## Fase III — Recursos e tempo

### Etapa 07 — Relógio narrativo

**Complexidade:** Média–alta. **Dependências indicativas:** 02–06.

**Escopo:** O mestre avança minutos, horas e dias de jogo. Processar vencimentos e recargas automáticas nesse avanço, de forma discreta e sem depender de relógio real. Cartas com frequência por hora ou dia indicam a condição no texto. Quando for por alvo, acompanhar separadamente cada pessoa atendida. Usar o relógio narrativo para automatizar a recarga e preservar a confirmação manual pelo mestre.

**Efeitos de ação retardada (latência de ativação).** No motor compartilhado de efeitos, consequências independentes, gatilhos e aplicação direta pelo mestre, permitir configurar um intervalo entre a resolução autorizada que origina o efeito e sua ativação. A latência é independente da duração e pode ser expressa em turnos ou em minutos, horas e dias do relógio narrativo; zero é o padrão retrocompatível. O efeito pendente registra origem, alvo, instante/turno de ativação, unidade temporal, duração e visibilidade. Enquanto pendente, não aplica dano, recuperação, modificadores, PA, restrições ou outros benefícios/prejuízos. Ao atingir o marco previsto, ativar uma única vez, respeitar as regras de proteção e condições aplicáveis e iniciar a duração configurada a partir da ativação. Distinguir efeitos instantâneos retardados de efeitos contínuos e periódicos retardados; definir e testar a ordem de ativação, ajustes por turno e vencimento para evitar contagem dupla ou antecipada. Usar o contador de turnos e o relógio narrativo autoritativos, sem presumir conversão entre eles, sem tempo real, polling ou tarefas periódicas externas. Se o mestre avançar vários intervalos de uma vez, processar os marcos pertinentes em ordem determinística. Persistir o estado pendente/ativo/encerrado, preservar isolamento de sala/cena, idempotência, autorização no servidor e sigilo configurado. Exibir latência, duração e estado nos controles pertinentes e nas cartas/fichas quando conhecidos; permitir ao mestre cancelar ou antecipar a ativação, com registro no histórico, e permitir remoção por carta/aliado quando a regra da Etapa 05 contemplar o efeito pendente. A ativação não cobra novamente os custos da ação original nem ignora a confirmação ou resistência exigida pela regra.

**Critério adicional de conclusão:** No Laboratório de Testes, configurar em carta comum e em habilidade estrutural um efeito com latência de dois turnos e duração de três: não aplicar antes do marco, ativar no segundo avanço e encerrar após a duração completa; verificar restrições, modificadores e ajustes periódicos apenas durante a vigência. Testar também efeito instantâneo retardado, latência em tempo narrativo, salto de relógio, cancelamento antes da ativação, antecipação pelo mestre, persistência após recarga, concorrência/repetição e sigilo. Confirmar que latência zero preserva o funcionamento atual e que não há nova cobrança de PA. Exemplos como veneno, maldição ou poção são pilotos, sem balanceamento definitivo.

**Critério de conclusão:** Avançar uma hora encerra efeito vencido e libera a recarga uma única vez. O relógio permanece após reconexão. Uma carta de Primeiros Socorros com um uso por pessoa por dia permite tratar outra pessoa no mesmo dia e volta a liberar a primeira conforme o calendário narrativo.

### Etapa 08 — Fabricação, reparação e consumíveis

**Complexidade:** Média. **Dependências indicativas:** 07.

**Escopo:** Receitas, ingredientes, duração, teste opcional, doses/cargas, reparação de arma/proteção e conclusão automática.

Cada uso consome a dose ou carga indicada na carta e cobra os demais custos aplicáveis. Uma poção com usos finitos pode recuperar até 5 FV por dose, conforme o texto da carta. Um conjunto de tochas pode ter três cargas compartilhadas. Quem acende uma delas paga o PA indicado e consome uma carga do conjunto. O efeito de iluminação pode beneficiar todo o grupo. Ao esgotar um consumível marcado para saída do inventário, aplicar o destino indicado na carta e as regras de vínculo obrigatório da Etapa 01-B.

**Critério de conclusão:** Fabricar Veneno do Vau por uma hora, consumir os ingredientes, disponibilizar a dose ao concluir e restaurar estrutura com reparação. Usar doses ou cargas até o limite do exemplar sem cobrar o mesmo uso duas vezes.

### Etapa 09 — Inventário, equipamentos e recompensas

**Complexidade:** Média–alta. **Dependências indicativas:** 01–02, 08.

**Escopo:** Espaços de equipamento, requisitos de nível e atributo, sorteio, espólios, cartas de recompensa e transferência autorizada. Cartas estruturais e suas habilidades vinculadas ficam fora do Monte, da Mão, do Descarte, do sorteio, do orçamento inicial de cartas e das transferências comuns. Cartas comuns amaldiçoadas seguem os espaços do equipamento e o vínculo obrigatório da Etapa 01-B. Preservar a aquisição e os requisitos vigentes das cartas comuns.

**Limites padrão do humano**

| Espaço | Capacidade equipada |
|---|---:|
| Mãos | 2, uma em cada mão |
| Anéis | Até 10 |
| Pescoço (colar) | 1 |
| Pés | 1 para o conjunto dos pés |
| Pulsos | 1 no total |
| Cabeça | 1 |
| Face | 1 |

**Local de uso da carta.** Cada item equipável informa no cadastro onde é usado e quantos espaços ocupa. Uma espada de uma mão e um escudo podem ocupar uma mão cada. Uma carta que exige duas mãos ocupa ambas. Os anéis usam a capacidade própria de anéis. Consumíveis e itens de uso avulso podem ficar sem espaço corporal de equipamento. Expor na carta os requisitos relevantes para a decisão, como **Duas mãos**. A ocupação vale para equipamentos em uso e seus benefícios. Validar ao equipar, trocar ou usar. O mestre pode arbitrar exceções e corrigir o estado da mesa, respeitando os vínculos ativos.

**Avançado → Anatomia.** No editor de modelos de personagem, NPC e criatura, permitir que o mestre configure quantas mãos, pés e cabeças o modelo tem, além das demais partes pertinentes ao equipamento, como pulsos, faces e pescoços. O humano usa os limites da tabela por padrão. A capacidade de equipamento é configurada por espaço. No padrão humano, os dois pés compartilham um espaço e os dois pulsos compartilham outro. O mestre pode ajustar a capacidade de um modelo especial e indicar partes ausentes. A ficha criada a partir do modelo recebe essa configuração como ponto de partida. Fichas e modelos sem anatomia específica usam o padrão humano.

**PA e ações de combate.** Use a regra indicada por cada carta. Nas cartas progressivas, alternar cartas da mesma categoria no turno mantém o contador. As defesas com Escudo de ferro e Espada de ronda já seguem 0, 1, 2, 4… PA no mesmo turno. A esquiva sem carta usa `1dX + A` e fica fora do contador de defesa com equipamento. As cartas que melhoram a esquiva seguem seus próprios custos e limites. Ações avulsas e resistências passivas conservam sua resolução manual ou seu custo fixo quando previsto. Consulte [os testes do ajuste de PA](PROGRESSO.md#ajuste-de-pa-nas-cartas-de-combate--03122026).

**Critério de conclusão:** Derrotar criatura libera espólios configurados sem duplicação e o mestre pode entregá-los manualmente. Com uma arma de uma mão e um escudo equipados, uma terceira carta que exige mão é recusada até liberar espaço. Verificar os limites da tabela, a ocupação das duas mãos, a proteção do equipamento amaldiçoado e a exclusão de cartas estruturais do sorteio e dos espólios. Um modelo com quatro mãos e capacidade para quatro itens de uma mão deve aceitar o quarto e recusar o quinto. Uma criatura sem pés deve recusar calçados.

## Fase IV — Automação do jogo

### Etapa 10 — Comportamento semiautomático de NPCs

**Complexidade:** Alta. **Dependências indicativas:** 02–06.

**Escopo:** Ações predefinidas, seleção de ataques, escolha aleatória ou condicional, reações defensivas opcionais, sugestões de alvo e condições FV/FM/FE. Usar também habilidades estruturais, com seus custos de PA e regras; preservar isenção de nível dos NPCs.

**Critério de conclusão:** NPC usa habilidade quando FV cai abaixo do limiar, respeitando PA e permissões; mestre confirma, substitui ou desativa comportamento.

### Etapa 11 — Interações automatizadas com o cenário

**Complexidade:** Alta. **Dependências indicativas:** 02–05, 09.

**Escopo:** Objetos interativos: portas, baús, armadilhas, testes, requisitos de cartas, recompensas, interação/aproximação. Requisitos de carta podem liberar soluções preparadas, nunca impedir alternativa narrativamente possível julgada pelo mestre (ex.: arrombar porta sem gazuas, com teste e tempo definidos pelo mestre).

**Critério de conclusão:** Abrir baú com chave ou teste de gazuas; sucesso entrega conteúdo, falha tem consequência; estado persiste; alternativa manual permanece.

### Etapa 12 — Interface integrada de jogo

**Complexidade:** Alta. **Dependências indicativas:** 01–11 (por incrementos).

**Escopo:** Integração funcional de ações rápidas, seleção de alvos no mapa, FV/FM/FE/PA, condições, indisponibilidade e recarga; reduzir cliques e abertura de fichas. Mostrar e executar habilidades estruturais e cartas de jogo com regras completas, custos e motivo de bloqueio, sem depender do manual.

**Controles durante a partida.** Apresentar cartas e ações de uso frequente em controles clicáveis com custo atual, doses restantes, recarga e motivo de bloqueio. Abrir a regra completa ao consultar a carta. Edição e configuração ficam em suas telas próprias. Manter o dX avulso, a soma manual e a intervenção do mestre disponíveis. A Etapa 17 refina a barra de combate.

**Personagens da cena (mestre).** Na interface de jogo do mestre, substituir o acesso principal **Usar carta** por **Personagens da cena**, abrindo uma lista dos personagens jogadores, NPCs e criaturas presentes na cena ativa, mesmo quando o jogador estiver desconectado. Mostrar nome, tipo e PA disponível/total de cada ficha, inclusive quando o saldo for zero. Selecionar primeiro a ficha e, depois, a carta, habilidade ou intervenção autorizada. Na interface do jogador, preservar **Usar carta** como acesso direto à própria ficha. Reutilizar o estado da cena e os fluxos existentes, sem consultas repetidas. Distinguir quem executa a ação de quem recebe a consequência; selecionar uma ficha de jogador pelo mestre não transfere seu controle. A Etapa 13 unifica a ficha aberta pela lista e pelo avatar; a Etapa 43 amplia as intervenções diretas.

**Condições em que posso atuar (jogador).** Abaixo do mapa, mostrar as condições ativas da própria ficha e as condições públicas de outros personagens da cena para as quais exista uma ação autorizada de ajuda. Reaproveitar os fluxos de escape e ajuda da Etapa 05. Uma ajuda permitida que esteja indisponível por falta de PA continua visível, com o custo, o saldo e o motivo. Manter para o mestre a visão geral de cartas e condições da cena, com **Revelar carta** e **Ocultar**. Quando a consulta pelo avatar da Etapa 13 estiver disponível, retirar a lista geral da visão do jogador.

**Resistência Avulsa.** Oferecer esta opção em cada defesa ou resistência pendente quando a resposta automática não servir à situação. Quem controla o alvo escolhe o atributo, pode indicar uma carta disponível e rola o dX. Aplicar automaticamente os bônus cuja condição foi configurada e atendida. Para uma combinação improvisada, deixar o bônus proposto sujeito ao mestre. A carta deve descrever o alcance do bônus, como **+2 contra sopros de fogo**, e os custos de uso quando houver. A Etapa 06 trata da compatibilidade automática por tipo de dano ou efeito.

**Revisão pelo mestre.** O chat mostra a ação de origem, o dado, o atributo, a carta, os ajustes e o total. A resistência fica pendente até o mestre validar. Os controles ficam na própria mensagem, acessível na tela de jogo.

- **Confirmar** usa o total apresentado e resolve o teste.
- **Validar com ajuste** permite ao mestre somar ou subtrair um valor do total, mantendo o mesmo dado e atributo. O chat registra o total original, o ajuste e o total validado. Ao validar, o sistema compara o total corrigido com a ND ou com a rolagem adversária e aplica as consequências correspondentes. Se um sopro não for de fogo, o mestre pode lançar `−2` para anular o bônus de `+2` antes de validar a esquiva.
- **Refazer** serve para atributo incorreto. O mestre indica o atributo correto e reabre o teste para nova rolagem. O histórico conserva a tentativa substituída e só a nova tentativa pode ser validada.

Aplicar uma única resolução e cobrar os custos cabíveis uma única vez. Correções depois de uma consequência já aplicada seguem a Etapa 44.

**Resumo das jogadas.** Na mesma revisão de interface, mostrar no chat um resumo com ação, alvo, resultado, consequência pendente ou aplicada e saldo de PA, quando pertinentes. Manter a descrição integral das regras disponível na ficha ou na carta e os detalhes das rolagens acessíveis sob demanda.

**Atalhos junto ao chat.** Em revisão posterior de interface, após concluir o sistema, exibir **Defender** para quem controla o alvo enquanto houver defesa pendente e **Resolver** para o mestre enquanto houver consequência a confirmar. Manter os botões nos locais atuais e reutilizar os fluxos e permissões existentes. Os atalhos devem desaparecer ao concluir a pendência e permitir agir sem trocar de aba.

**Critério de conclusão:** Executar ataque, defesa, resistência e consequência pela cena sem abrir a ficha administrativa. Validar uma resistência com ajuste no chat e conferir o efeito pelo total corrigido. Refazer com o atributo correto e aplicar efeitos somente a partir da tentativa validada. Manter o dX avulso e a intervenção manual acessíveis. Verificar que a lista do mestre mostra apenas os presentes na cena, inclusive personagens desconectados e sem PA, com saldo correto; selecionar um NPC e usar sua carta com o débito normal na ficha correta. O jogador conserva seu acesso direto. Conferir que o painel de condições só apresenta condições próprias ativas e alvos com ajuda autorizada, com aviso de PA quando cabível.

## Fase V — Interface visual e imersão

### Etapa 13 — Ficha visual de personagens, NPCs e criaturas

**Complexidade:** Média. **Dependências indicativas:** Base atual, 12 (integração).

**Escopo:** Ficha de consulta distinta da edição simples: retrato, barras FV/FM/FE, PA, PE, atributos efetivos, condições e miniaturas; acesso pelo avatar no mapa; respeitar visibilidade. Área própria sempre exposta de personagem, raça e arquétipo, com habilidades passivas e ativas integralmente descritas e botão Usar quando autorizado. Cartas equipadas e disponíveis exibem regras e custos, sem reduzir habilidades a nomes. Refinar o protótipo de 01-A.

**Ficha aberta pelo avatar.** Enquanto a cena e o chat permanecem acessíveis, o avatar do mapa dá acesso à ficha de jogo com as cartas, habilidades, reservas e controles autorizados. Quem controla o personagem pode escolher uma carta, ajustar a ação e o alvo quando necessário e fazer a jogada nessa mesma ficha. A consulta de aliados e criaturas mostra os dados permitidos. A Etapa 17 acrescenta o atalho para repetir uma ação preparada. A lista **Personagens da cena** da Etapa 12 e os avatares do mapa abrem a mesma ficha de jogo, sem duplicar interfaces ou regras. Para o mestre, a ficha de qualquer personagem presente oferece consulta e intervenções autorizadas, separadas das ações que consomem recursos; a Etapa 43 amplia esses controles.

**Opções do avatar.** No computador, o clique direito abre o menu do personagem. No celular, tocar no avatar seleciona o personagem e mostra o botão **Opções**, que abre o mesmo menu. **Ver cartas reveladas** mostra apenas as cartas daquele personagem, NPC ou criatura que estejam reveladas na cena ativa. Isso inclui cartas ainda reveladas de jogadas anteriores, inclusive para quem entrou depois. **Ver condição atual** mostra as condições ativas e os dados de estado autorizados. **Ver ficha completa** fica disponível ao mestre e a quem controla a própria ficha. Usar a mesma ficha de jogo para essas consultas, com as seções correspondentes e as permissões da Etapa 15.

**Acesso contextual às jogadas.** O menu de opções do avatar deve distinguir consulta, ação do personagem controlado, seleção de alvo para uma jogada preparada e resposta a uma jogada pendente. Se houver ataque, defesa ou resistência pendente relacionada ao avatar, mostrar um atalho autorizado para a respectiva resolução, com identificação de origem, alvo e ação; havendo mais de uma pendência, permitir selecionar a correta. Reutilizar o fluxo de defesa e Resistência Avulsa da Etapa 12, sem criar outro motor nem iniciar rolagem apenas ao abrir o menu. O jogador responde por sua ficha e o mestre pelos personagens que pode controlar; consultar ou selecionar o avatar de outro personagem não concede controle nem revela dados privados. A Etapa 17 amplia esse atalho para um menu dinâmico de respostas. Manter a cena e o chat acessíveis no computador e no celular.

**Critério de conclusão:** Abrir as opções de personagem próprio, aliado e criatura mostra apenas os dados e controles autorizados. Conferir que uma carta de jogada anterior ainda revelada pode ser consultada no avatar do personagem correto sem aparecer em uma lista geral na tela do jogador. Quem controla a ficha consegue preparar e executar uma ação a partir do avatar. Habilidades estruturais podem ser usadas diretamente, e ações indisponíveis mostram o motivo. Conferir o fluxo em celular e desktop, incluindo a abertura da mesma ficha pela lista do mestre e pelo avatar. Com ataque pendente, abrir o atalho no avatar autorizado e chegar à defesa/resistência da Etapa 12; verificar seleção entre pendências, ausência de resposta não autorizada e atualização após resolução.

### Etapa 14 — Miniaturas e visualização das cartas

**Complexidade:** Baixa–média. **Dependências indicativas:** 13; componente de impressão existente.

**Escopo:** Miniaturas clicáveis em ficha/cena/chat quando autorizadas; ampliar a carta HTML no mesmo molde físico/PDF (6,4 × 8,9 cm para cartas comuns como referência), sem gerar PDF a cada clique; cartas estruturais/personagem com moldes especiais de dimensões a aprovar, sempre expostas na ficha. Regras completas, símbolos com legenda e texto necessário, sem depender de ampliação para descobrir o funcionamento. Cartas usadas públicas por padrão, salvo sigilo escolhido pelo mestre.

**Notação compacta planejada.** O número antes dos parênteses indica o PA base. A carta descreve em palavras os limites especiais, o consumo e a condição de recarga.

| Exemplo | Leitura |
|---|---|
| `1 PA (2)` | Até dois usos por turno. Com progressão e partindo do primeiro uso da categoria, custam 1 PA e 2 PA. |
| `2 PA (∞)` | Sem teto próprio de usos. Aplicam-se o saldo disponível e a regra de custo da carta. |
| `1 PA (3*)` | Até três usos conforme a condição escrita. A carta pode exigir confirmação do mestre, tempo de jogo ou outra condição. |
| `0 PA (3!)` | Três cargas totais. Depois de gastar a última, aplicar a regra de saída do inventário da carta. |

O `*` pode explicitar `(1*) — uma vez por cena` ou `(1*) — uma vez por pessoa atendida por dia`. Usar a mesma leitura na carta digital e impressa. A recarga por tempo depende da Etapa 07. Doses e cargas usam a Etapa 08.

**Critério de conclusão:** Clicar em carta revelada abre representação completa e legível. As cartas ocultas mantêm suas permissões. A impressão permanece legível com a legenda e as regras específicas da carta.

### Etapa 15 — Visibilidade dinâmica das informações

**Complexidade:** Média. **Dependências indicativas:** 13–14.

**Escopo:** Mestre define dados revelados: reservas exatas ou estado geral, atributos, cartas utilizadas/reveladas, condições públicas, cartas no Monte e anotações privadas; sigilo excepcional. Raça, arquétipo e habilidades disponíveis/conhecidas ficam expostos com texto completo para participantes autorizados; segredos de NPC, cartas ocultas e notas privadas continuam protegidos. Permissão de consultar não concede permissão de usar.

**Consulta de outros personagens.** Para jogadores que consultem outro personagem, NPC ou criatura, mostrar por padrão as cartas reveladas na cena e as condições ativas públicas. Mostrar um estado geral quando disponível, como **Ferido** ou **Imobilizado**. Valores exatos de FV, FM e FE e valores de atributos Base e Atual dependem de liberação pelo mestre. Aplicar as permissões no servidor, inclusive ao abrir **Ver cartas reveladas** e **Ver condição atual** pelo avatar.

**Critério de conclusão:** Verificar com mestre, proprietário e outro jogador a diferença entre estado geral e valores exatos, tanto na interface quanto por chamada direta. O jogador recebe apenas os dados autorizados. Revelar e ocultar informações atualiza a consulta na cena ativa, inclusive para quem ingressar depois.

### Etapa 16 — Mapa com indicadores de jogo

**Complexidade:** Média. **Dependências indicativas:** 13, 15.

**Escopo:** Pinos com retratos, barras autorizadas, condições, personagem da vez, seleção e indicação de fora de combate; movimento livre ou controlado; persistir posição final.

**Critério de conclusão:** Mover pino próprio autorizado, selecionar alvo, ver estado permitido e turno; não sincronizar cada pixel do movimento.

### Etapa 17 — Interface de combate e barra de habilidades

**Complexidade:** Alta. **Dependências indicativas:** 12–16.

**Escopo:** Barra permanente de habilidades estruturais e cartas de jogo com regras legíveis, miniaturas, PA, doses, recarga e bloqueios; seleção de alvo, encerramento de turno; refinamento visual da integração funcional de 12. Habilidades da ficha não dependem do Monte.

**Disponibilidade por personagem.** Integrar a lista de personagens da cena e a barra de habilidades à ficha selecionada, mostrando PA atual/total e atualizando o saldo após ações e avanço de turno. Trocar de personagem deve atualizar cartas, custos e bloqueios sem misturar fichas. Saldo zero não impede consulta ou intervenção autorizada do mestre; ações de custo zero continuam sujeitas às regras próprias.

**Repetir ação.** Disponibilizar na ficha de jogo ou na barra de habilidades a opção de manter a configuração de uma ação frequente. Ao repetir, iniciar uma nova jogada com essa configuração e deixar o alvo visível e ajustável. Revalidar alvo, permissões, equipamentos, PA e limites no momento da nova jogada. Sortear um novo dado quando houver rolagem.

**Menu contextual de ações e reações.** Ao preparar ataque, magia, habilidade ou outra ação dirigida, selecionar o alvo pelo mapa ou pela ficha, sem perder a configuração da jogada. Ao selecionar o avatar relacionado a uma ação recebida, exibir para quem controla o alvo (e para o mestre autorizado) as respostas pertinentes à pendência, com origem, alvo e identificação inequívoca do teste ou consequência. Para um ataque físico, por exemplo, apresentar Aparar, Bloquear e Esquivar quando previstos; para uma magia, apresentar resistências com os atributos pertinentes (por exemplo, Vigor, `1d + V`, ou Agilidade, `1d + A`) e cartas/habilidades defensivas compatíveis. As opções derivam das regras da ação, do tipo de efeito, das condições, das cartas e habilidades conhecidas e da configuração da mesa; os exemplos não autorizam qualquer atributo contra qualquer ataque nem fixam balanceamento. Exibir custo atual de PA e demais recursos, limites, doses, cargas, recargas e motivo de indisponibilidade quando pertinente; preservar esquiva sem carta, resistências passivas e demais regras vigentes. Distinguir defesas contra acerto de resistências independentes a efeitos secundários; não transformar alternativas em múltiplas resoluções da mesma pendência.

**Resposta aberta.** Em toda defesa ou resistência pendente, oferecer alternativa explícita à lista de respostas predefinidas, inclusive quando nenhuma delas for adequada. Reutilizar Resistência Avulsa da Etapa 12: escolha de atributo, carta ou habilidade opcional, modificadores propostos e breve descrição da reação improvisada. O mestre arbitra combinações não previstas, custos e ajustes, podendo confirmar, validar com ajuste ou solicitar nova rolagem pelo chat conforme o fluxo existente. Permitir ainda resolução manual com dX avulso ou narrativa, sem obrigar carta, e opção de não reagir quando compatível com a regra e com a autoridade do mestre. A Etapa 45 amplia a resposta aberta para ações e reações improvisadas com consequências próprias estruturadas; não é necessário aguardar essa etapa para arbitrar uma reação livre. Não criar um motor paralelo nem depender de IA.

**Integridade e apresentação.** Usar o mesmo fluxo de resolução no avatar, na ficha/barra de combate e no chat, com seleção clara entre pendências simultâneas. Manter o dado fundamental da ação original e revalidar no servidor autoria, alvo, sala/cena, pendência, permissões, custos, limites, bloqueios e compatibilidade. Abrir, cancelar ou consultar opções não cobra recursos; efetivar apenas a resposta autorizada e cobrar/aplicar consequências uma única vez, inclusive diante de concorrência, recarga da página ou confirmação repetida. Não expor cartas não reveladas nem atributos/reservas de terceiros sem permissão. Preservar controles existentes e modos genérico/GURPS.

**Critério de conclusão:** Carta sem PA ou em recarga fica desabilitada com motivo. Executar e repetir uma ação preparada pela ficha ou barra, com o saldo e o alvo atuais, e conferir o resultado na cena. Alternar entre NPCs na lista do mestre e verificar que disponibilidade, custos e saldo pertencem sempre à ficha selecionada. Demonstrar no Laboratório um ataque físico com opções pertinentes, uma magia com resistência por atributo, uma consequência secundária independente e uma resposta aberta com ajuste ou nova rolagem pelo mestre. Conferir ausência de carta adequada, PA insuficiente, reação sem carta, não reagir quando permitido, múltiplas pendências, acesso indevido e resolução concorrente sem duplicação. Repetir o fluxo por avatar e chat em desktop e celular; manter o jogo manual disponível.

### Etapa 18 — Eventos e feedback visual

**Complexidade:** Baixa–média. **Dependências indicativas:** 12–17.

**Escopo:** Animações locais opcionais de dano, cura, teste, efeito, turno e mudança de estado; acessibilidade e desempenho.

**Painel lateral de participantes (desktop).** Refinamento de usabilidade autorizado pelo proprietário em 12/12/2026: reduzir a largura padrão do painel e compactar fontes, ícones, margens e espaçamentos sem comprometer a legibilidade. Oferecer uma alça lateral acessível para recolher o painel junto à borda e reabri-lo com um clique; quando recolhido, liberar efetivamente a área para a cena, o mapa e o chat. Memorizar a preferência individual localmente, sem sincronização adicional no servidor. Preservar contagem, presença, acesso aos NPCs, atualização de participantes e controles autorizados do mestre. Manter a interface responsiva e os controles acessíveis no celular; não reformular o restante da interface nem alterar regras de jogo.

**Critério de conclusão:** Evento recebido gera feedback uma vez, sem tráfego por quadro; desligar animações mantém a informação legível. Em desktop, verificar o ganho real de espaço com o painel compacto e recolhido, a reabertura, a persistência da preferência e o acesso aos controles existentes nos perfis de mestre e jogador. Conferir a regressão em celular e a coexistência com mapa, chat e barra de habilidades.

### Auditoria Geral 1

Após a Etapa 18 e antes da Etapa 19, audite a base e as Etapas 01–18. O fim da fase de interface permite acompanhar uma partida completa desde a preparação de uma ação até a resolução, o chat e o feedback visual.

Verifique os percursos que ligam as etapas. Exercite o dado configurado, cartas estruturais e comuns, custos de PA e reservas, equipamento, condições e gatilhos, relógio e recargas, ações de NPCs e objetos de cena. Confira seleção de alvo, defesa, resistência independente, resposta aberta, revelação e ocultação com mapa e chat abertos, retomada após recarga e resolução concorrente sem cobrança duplicada. Inclua compatibilidade legada, isolamento de sala e cena, modos genérico e GURPS e arbitragem manual com dado avulso.

### Refinamento da cena

Entre a Auditoria Geral 1 e a Etapa 19, adicionar acesso ao editor de ficha existente pela ficha de jogo e pelo menu do avatar. Preservar as permissões e a cena ao salvar ou fechar. Permitir alternar a apresentação dos indicadores por conta no navegador, com as informações autorizadas disponíveis na ficha e no chat.

Estender o zoom do RPG 9 a 75% e 50%, com retorno ao enquadramento de 100%. Manter fundo, objetos e pinos alinhados. Em caso de sobreposição, oferecer escolha nominal e confirmar o alvo pelo nome, conforme o achado AG1-01.

Nos níveis de 75% e 50%, reduzir o tamanho dos pinos e usar rótulos curtos, com reservas e condições do personagem selecionado quando os indicadores estiverem ligados. O mestre pode cadastrar um nome curto para NPCs e criaturas. Abreviar automaticamente quando o campo estiver vazio e conservar o nome completo autorizado nas consultas e confirmações. Manter opções de seleção em caso de sobreposição.

## Fase VI — Apresentação da aventura

### Etapa 19 — Cenários e ambientação

**Complexidade:** Média. **Dependências indicativas:** 13–16.

**Escopo:** Alternar mapa tático e ilustração de cena; imagens, descrição, retratos, áudio autorizado opcional e revelação pelo mestre.

**Critério de conclusão:** Mestre muda ambiente e participantes autorizados veem descrição/retratos; mídias não expõem cenas privadas.

### Etapa 20 — Diálogos e decisões interativas

**Complexidade:** Média–alta. **Dependências indicativas:** 11, 19.

**Escopo:** Opções narrativas, testes associados e consequências; preparar antes ou criar durante a sessão; explicar as opções e custos conhecidos no contexto. Ação livre sempre disponível, inclusive sem carta pertinente.

**Critério de conclusão:** NPC oferece negociação com C contra ND; jogador escolhe opção ou propõe alternativa ao mestre; resultado registrado.

### Etapa 21 — Diário da aventura e missões

**Complexidade:** Média. **Dependências indicativas:** 11, 20.

**Escopo:** Objetivos principais e secundários, descobertas, locais visitados, progresso, recompensas e objetivos ocultos; atualização manual ou por eventos.

**Critério de conclusão:** Concluir objetivo atualiza diário e libera próximo quando configurado; objetivos ocultos não vazam.

### Etapa 22 — Personalização e refinamento geral

**Complexidade:** Média. **Dependências indicativas:** 13–21.

**Escopo:** Temas claro/escuro/medieval, fontes e cartas ajustáveis, painéis recolhíveis/redimensionáveis, modo compacto e tela cheia, sons/animações opcionais; preferências individuais. Preservar acesso imediato ao texto integral das habilidades e às cartas estruturais, inclusive em modo compacto.

**Critério de conclusão:** Configurar interface em celular e desktop sem afetar outros jogadores; funcionalidades essenciais continuam acessíveis.

## Fase VII — Exploração do mundo

### Etapa 23 — Mapa-múndi e viagens

**Complexidade:** Média. **Dependências indicativas:** 07, 19.

**Escopo:** Localidades, conexões, descoberta, deslocamento com tempo narrativo, consumo opcional de recursos e encontros.

**Critério de conclusão:** Viajar de uma vila à fortaleza avança tempo e altera localização do grupo; locais não revelados permanecem ocultos.

### Etapa 24 — Exploração em primeira pessoa

**Complexidade:** Média–alta. **Dependências indicativas:** 11, 19, 23.

**Escopo:** Modo inspirado em Arcana/SNES: imagens estáticas de ambientes interligados, saídas, navegação, inspeção, retratos do grupo; 3D não necessário.

**Critério de conclusão:** Explorar uma masmorra por salas conectadas, retornar e interagir; mestre controla revelação e pode redirecionar livremente.

### Etapa 25 — Exploração, segredos e descobertas

**Complexidade:** Média. **Dependências indicativas:** 11, 15, 24.

**Escopo:** Elementos ocultos, testes de percepção/conhecimento, requisitos de cartas, descoberta individual ou coletiva.

**Critério de conclusão:** Sucesso em P contra ND revela porta secreta ao público definido; falha não revela; mestre pode revelar manualmente.

### Etapa 26 — Encontros aleatórios e eventos preparados

**Complexidade:** Média. **Dependências indicativas:** 07, 23–25.

**Escopo:** Tabelas configuráveis (dX), encontros por região/tempo, NPCs preparados, confirmação pelo mestre.

**Critério de conclusão:** Sortear encontro, apresentar resultado ao mestre e inserir elenco autorizado sem duplicação; mestre pode ignorar.

## Fase VIII — Combate avançado e cooperação

### Etapa 27 — Posicionamento, alcance e áreas de efeito

**Complexidade:** Alta. **Dependências indicativas:** 02, 16.

**Escopo:** Regras táticas opcionais: alcance, áreas circular/linha/cone, alvos por posição, quadrícula opcional; confirmação pelo mestre.

**Critério de conclusão:** Bola de Fogo sugere alvos na área; mestre ajusta lista; combate narrativo sem mapa continua funcionando.

### Etapa 28 — Interações elementais e ambientais

**Complexidade:** Alta. **Dependências indicativas:** 03, 06, 27.

**Escopo:** Combinações configuráveis de etiquetas de dano, condições e ambiente: molhado/eletricidade, óleo/fogo, água/chamas etc.; regras por campanha.

**Critério de conclusão:** Combinação cadastrada dispara consequência uma vez, com precedência explícita; mestre pode desativar.

### Etapa 29 — Técnicas combinadas entre personagens

**Complexidade:** Média–alta. **Dependências indicativas:** 02, 03, 12.

**Escopo:** Combos inspirados em Chrono Trigger: proposta, confirmação dos participantes, custos PA/reservas, alvos e efeitos conjuntos.

**Critério de conclusão:** Dois jogadores confirmam combo; servidor valida e cobra recursos atomicamente; cancelamento não cobra indevidamente.

### Etapa 30 — Invocações, familiares e companheiros

**Complexidade:** Média–alta. **Dependências indicativas:** 02, 09, 10.

**Escopo:** Cartas criam entidade com ficha, cartas, controlador e duração; familiares, mercenários, clones ou entidades temporárias.

**Critério de conclusão:** Invocar espírito, controlar ações com permissões e encerrar ao expirar; não alterar modelo original.

### Etapa 31 — Chefes com fases de combate

**Complexidade:** Média–alta. **Dependências indicativas:** 03, 10, 30.

**Escopo:** Fases configuráveis por limiar de FV/FM/FE ou evento; liberar cartas, bônus, comportamento e mudança visual.

**Critério de conclusão:** Chefe cruza limiar e entra na fase correta uma vez; mestre pode corrigir ou desativar transição.

### Auditoria Geral 2

Após a Etapa 31 e antes da Etapa 32, revise o acumulado até a Etapa 31. Priorize as mudanças desde a Auditoria Geral 1, reexecute os percursos críticos e confira as correções registradas. O fim do combate avançado permite verificar como exploração, relógio, encontros e combate compartilham o estado da campanha antes de expandir progressão e economia.

Percorra uma aventura que passe por ambientação, diálogo, descoberta, viagem, encontro e combate. Confira permissões de descoberta e revelação, isolamento entre salas, continuidade do relógio e dos recursos entre cenas, alcance e áreas, efeitos ambientais, confirmação e custos em ações combinadas, controle e duração de invocações e transições de fase de chefes. Verifique aplicação única de custos, recompensas e transições, recuperação após recarga, desempenho e volume de sincronização na sessão, e a possibilidade de o mestre prosseguir manualmente.

## Fase IX — Progressão e economia

### Etapa 32 — Árvores de habilidades

**Complexidade:** Média. **Dependências indicativas:** 09.

**Escopo:** Progressão por cartas e pré-requisitos de nível, atributo ou outra carta; classes fixas não obrigatórias; exceção autorizada. Expandir habilidades vinculadas à raça/arquétipo de 01-A, com aquisição ou desbloqueio explícito e custo de uso em PA. Diferenciar habilidades estruturais permanentemente disponíveis de cartas adquiridas para o baralho. Cartas, não apenas atributos, diferenciam personagens.

**Critério de conclusão:** Técnica fica disponível quando pré-requisitos são cumpridos; habilidade estrutural desbloqueada aparece na ficha com regra integral e custo; mestre pode conceder excepcionalmente; personagem pode evoluir fora do arquétipo.

### Etapa 33 — Experiência e progressão automática

**Complexidade:** Média. **Dependências indicativas:** 21, 32.

**Escopo:** XP por missões, descoberta, solução, interpretação, treinamento e combate; avanço de nível e pontos de progressão conforme regras aprovadas nas revisões 00-B/00-C; desbloqueios de cartas/ações de formação sem duplicação. Não recalcular saldos confirmados retroativamente.

**Critério de conclusão:** XP concedida libera nível/pontos e cartas elegíveis sem duplicar; não inventar tabela de XP definitiva.

### Etapa 34 — Comércio e mercadores

**Complexidade:** Média. **Dependências indicativas:** 09, 33.

**Escopo:** Moedas ou recursos configuráveis, preço, estoque, compra/venda autorizada, negociação e reputação quando integrada.

**Critério de conclusão:** Compra desconta saldo e entrega carta atomicamente; estoque e autorização impedem duplicação.

### Etapa 35 — Identificação e raridade de itens

**Complexidade:** Média. **Dependências indicativas:** 01, 09, 15.

**Escopo:** Cartas desconhecidas, raridade, identificação por teste, revelação parcial, risco de equipar item amaldiçoado. Exceções de segredo não eliminam a autossuficiência do texto das regras conhecidas; não ocultar custos e condições necessários à decisão, salvo regra narrativa explícita do mestre.

**Critério de conclusão:** Anel desconhecido não expõe propriedades secretas; identificação revela conforme regra; vínculo pode ativar antes da identificação.

## Fase X — Mundo persistente

### Etapa 36 — Acampamento e atividades entre aventuras

**Complexidade:** Média. **Dependências indicativas:** 07–08, 23.

**Escopo:** Cena de descanso, fabricação, estudo, treino, reparação, conversas e remoção de condições; tarefas simultâneas com tempo narrativo.

**Critério de conclusão:** Avançar relógio conclui atividades elegíveis de personagens distintos e atualiza recursos; mestre pode interromper.

### Etapa 37 — Reputação, facções e relacionamentos

**Complexidade:** Média. **Dependências indicativas:** 20–21, 34.

**Escopo:** Relações de personagens com NPCs, cidades e facções; desbloqueio de missão, preços e hostilidade por critérios.

**Critério de conclusão:** Mudança de reputação altera preço/diálogo configurado, sem impor escala universal não aprovada.

### Etapa 38 — Decisões que modificam o mundo

**Complexidade:** Média–alta. **Dependências indicativas:** 21, 23–26, 37.

**Escopo:** Estado persistente de acontecimentos, localidades, facções, passagens e missões; decisões manuais ou automatizadas.

**Critério de conclusão:** Apoiar rebeldes altera hostilidade, preço e missão conforme regras; reconexão preserva estado.

## Fase XI — Ferramentas de autoria

### Etapa 39 — Editor visual de eventos

**Complexidade:** Alta. **Dependências indicativas:** 03, 11, 20–21, 38.

**Escopo:** Editor sem código de gatilho, condição e consequência; ramificação sucesso/falha; ações de revelação, teste, recompensa, cena e missão; subdividir internamente se necessário.

**Critério de conclusão:** Baú com chave abre direto, sem chave oferece teste; fluxo persiste, é reutilizável e evita ciclos/duplicação.

### Etapa 40 — Biblioteca de aventuras reutilizáveis

**Complexidade:** Média–alta. **Dependências indicativas:** 23–26, 38–39.

**Escopo:** Módulos exportáveis/importáveis com mapas, cenas, criaturas, cartas estruturais, arquétipos, cartas de jogo, diálogos, recompensas, testes e eventos; separar modelos e estado das campanhas e preservar vínculos e textos completos.

**Critério de conclusão:** Importar aventura para dois grupos cria instâncias independentes; alterações de uma não afetam outra.

### Etapa 41 — Painel de direção do mestre

**Complexidade:** Média–alta. **Dependências indicativas:** 12, 21, 39–40.

**Escopo:** Painel com elenco, estados, testes pendentes, eventos preparados, revelação, recompensa, relógio e navegação rápida; consulta integral das habilidades estruturais e cartas disponíveis de cada personagem/NPC; intervenção autorizada.

**Critério de conclusão:** Mestre acompanha cena e dispara teste/evento com poucos cliques; jogador não acessa comandos administrativos.

### Etapa 42 — Automação configurável da mesa

**Complexidade:** Alta. **Dependências indicativas:** 03–41 (mecanismos aplicáveis).

**Escopo:** Resolução manual, híbrida ou máxima por mecanismo, carta ou cena; mestre sempre pode intervir; sem automação obrigatória.

**Critério de conclusão:** Alternar modo sem perder estado; dano, condição, NPC, evento e recompensa respeitam nível de automação escolhido; dX avulso permanece.

## Fase XII — Liberdade narrativa e controle

### Etapa 43 — Modo de intervenção rápida do mestre

**Complexidade:** Baixa–média. **Dependências indicativas:** 13, 41.

**Escopo:** Painel rápido para FV/FM/FE/PA, atributos, condições, cartas, testes e desbloqueios; intervenção autorizada em vínculos estruturais; sem ficha editável extensa.

**Aplicar consequência não é usar carta.** A ficha de jogo acessível pelo avatar ou pela lista **Personagens da cena** deve oferecer ao mestre controles distintos para usar cartas/habilidades em nome de um personagem autorizado e aplicar/remover diretamente cartas de condição ou efeitos (ex.: Cegueira), com duração e modificadores definidos pela regra ou arbitragem. A aplicação direta é uma intervenção do mestre, não uma ação do alvo: não debitar PA nem incrementar contador de usos do alvo, inclusive se estiver com zero PA. Ações normais executadas em nome de um personagem conservam custos, limites, permissões e validações. Reutilizar o motor de efeitos, com registro de origem, alvo e intervenção; evitar duplicação de consequências já aplicadas. Respeitar as regras de duração, visibilidade e autoridade do mestre; não criar valores de balanceamento definitivos para Cegueira neste planejamento. Manter dX avulso e ajustes manuais na mesma ficha.

**Critério de conclusão:** Clicar em NPC ou personagem jogador, alterar FV, aplicar/remover efeito e solicitar teste; sincronização autorizada e registro. Aplicar uma condição diretamente a um personagem com zero PA, conferir duração e modificadores sem débito ou incremento de contador, remover a condição e conferir o histórico. Usar uma carta de ação de um NPC e conferir a cobrança normal na ficha executora.

### Etapa 44 — Histórico de operações, correção e desfazer

**Complexidade:** Média–alta. **Dependências indicativas:** 02–03, 43.

**Escopo:** Auditoria de alterações; reversão segura de operações quando possível; correção compensatória diante de dependências; preservar histórico.

**Critério de conclusão:** Corrigir dano aplicado a alvo errado sem apagar histórico nem sobrescrever operações posteriores incompatíveis.

### Etapa 45 — Ações improvisadas transformadas em regras

**Complexidade:** Média. **Dependências indicativas:** 02, 12, 17, 39, 43–44.

**Escopo:** Ação temporária com atributo, ND, PA, alvos, tempo/esforço e consequências estruturadas de sucesso/falha; salvar para cena ou como carta/evento reutilizável com regra autossuficiente. A ausência de carta jamais proíbe tentativa narrativamente possível; o mestre pode resolver com dX avulso ou narrativa.

**Ampliação da Resposta aberta.** Reaproveitar o menu contextual e a resposta aberta das Etapas 13 e 17 para ações e reações não previstas, com descrição narrativa, ator, alvos, atributo, ND ou disputa, modificadores, carta/habilidade opcional, PA, demais custos e tempo/esforço quando pertinentes. O mestre pode definir ou ajustar consequências estruturadas de sucesso e falha, inclusive efeito, condição, dano, recuperação e interação com cenário, conforme os motores existentes; arbitrar resolução puramente narrativa ou manual continua possível. Distinguir uma reação que substitui a resposta à pendência original de uma ação independente que exige autorização e custos próprios; não resolver a mesma consequência duas vezes. Permitir salvar a regra aprovada para a cena ou convertê-la em carta/evento reutilizável, sem impor a existência de carta para improvisar. Usar o dado fundamental e preservar permissões, sigilo, confirmação do mestre, histórico e idempotência. Não automatizar interpretação irrestrita de texto livre nem exigir IA ou subsistema novo para toda improvisação.

**Critério de conclusão:** Derrubar lustre mediante teste; efeito automático de sucesso/falha; arrombar porta sem carta de gazuas com tempo/esforço definidos; converter ação em carta reutilizável sem perder opção narrativa. Demonstrar uma reação improvisada proposta pelo avatar durante uma jogada pendente, com arbitragem, custos e consequências definidos pelo mestre, resolução única e histórico; salvar a regra aprovada e reutilizá-la em nova jogada com nova validação. Demonstrar também uma resposta narrativa sem carta e sem criação obrigatória de regra.

### Revisão focal após a Etapa 45

Entre as Etapas 45 e 46, acione esta revisão se os testes revelarem falhas na integração entre automação, intervenções do mestre, histórico, desfazer e ações improvisadas (Etapas 39–45). Se os fluxos integrados passarem, prossiga para a Etapa 46. Quando acionada, use **GPT-6.3 Astra High**, em velocidade **Padrão**.

No Laboratório de Testes, reproduza os fluxos afetados. Conforme a falha, exercite uma ação improvisada arbitrada pelo mestre, a aplicação de custos e consequências, o registro no histórico, a correção ou reversão com operações posteriores e a reutilização da ação como regra, carta ou evento. Verifique as permissões e a preservação do histórico. Registre as evidências e as correções prioritárias antes de usar esses fluxos no bestiário e nos conjuntos de cartas.

## Fase XIII — Construção de conteúdo

### Etapa 46 — Bestiário e biblioteca de personagens

**Complexidade:** Média. **Dependências indicativas:** 13–15, 30–31.

**Escopo:** Expandir o núcleo antecipado em 01-A para biblioteca de cartas estruturais de raças e arquétipos, personagens completos, criaturas/NPCs, atributos, reservas, cartas, imunidades, comportamento, recompensas e impressão; criação livre, combinação opcional de raça/arquétipo, prévia de regras completas, habilidades ativas com PA, instanciar múltiplos exemplares independentes. O mestre configura os modelos sem classes obrigatórias. Reutilizar a configuração avançada de anatomia e os espaços de equipamento definidos na Etapa 09.

**Critério de conclusão:** Inserir cinco goblins de um modelo; dano em um não afeta outros nem modelo; criar guerreiro e ladrão com raça/arquétipo opcionais, usar habilidades da ficha e imprimir fichas/cartas estruturais; alterações em uma instância não afetam as demais.

### Etapa 47 — Conjuntos de cartas e expansões

**Complexidade:** Média. **Dependências indicativas:** 09, 40, 46.

**Escopo:** Conjuntos importáveis/exportáveis, conjunto básico e expansões temáticas (maldições, elementos, tecnologia etc.); incluir raças/arquétipos e suas habilidades completas, distinguir de baralhos sorteáveis; seleção por campanha e versionamento. Expansões ampliam cartas sem exigir capítulos adicionais do manual.

**Critério de conclusão:** Importar conjunto sem colisões/duplicação; escolher conteúdo permitido; preservar cartas existentes e direitos de arte.

## Fase XIV — Preparação da Primeira Edição

### Etapa 48 — Simulador de regras e balanceamento

**Complexidade:** Baixa–média. **Dependências indicativas:** 02, 06, 29, 32–33.

**Escopo:** Ambiente de teste isolado; probabilidade de dX, disputas, dano esperado, consumo PA, PE e simulação de combate; avaliar especialização e acúmulo de bônus de cartas estruturais/comuns sem transformar exemplos em regras definitivas; processamento local.

**Critério de conclusão:** Verificar probabilidade de 1dX+ATR+B≥ND por enumeração, respeitar exceções aprovadas e testar combinações sem alterar campanha real.

### Etapa 49 — Integração entre RPG físico e digital

**Complexidade:** Média. **Dependências indicativas:** 14, 40, 46–48.

**Escopo:** Imprimir conjuntos, fichas, criaturas, raças e arquétipos com formatos próprios (dimensões a aprovar), habilidades integrais e equivalência digital/física; cartas comuns com verso adequado ao sorteio; exportar estado; registrar dados físicos; código/QR opcional; modo presencial com somente mestre conectado. Cartas estruturais permanecem expostas e fora do baralho.

**Critério de conclusão:** Jogar cenário com dX físico e cartas impressas ou digitalmente com regras equivalentes; importar/exportar campanha com integridade.

### Ciclo complementar U01–U10 — Usabilidade e jogabilidade da Cena

**Revisão 1.3 do planejamento, 29/12/2026.** Por solicitação do proprietário, entre a Etapa 49-B e a Etapa 50, executar dez frentes de usabilidade e validação prática. São marcos complementares da Fase XIV, com identificadores U01–U10, que não renumeram as 51 etapas nem acrescentam uma nova fase. O foco é a experiência de partida com os mecanismos existentes. Nenhuma alteração de regra, custo, dado, automação ou permissão é autorizada por esta revisão. Correções de defeitos que impeçam os fluxos verificados fazem parte do trabalho; novas regras de jogo exigem decisão separada.

**Objetivo geral.** No computador, o jogador realiza todas as atividades de uma partida pela Cena, sem navegação obrigatória para abas administrativas. Para o mestre, separar a preparação (cadastros, cartas, modelos, mapas, encontros, eventos e configurações) da condução da aventura já preparada. Durante a sessão, oferecer direção contextual, arbitragem manual, improvisação e correção de consequências pela Cena, mantendo o acesso à edição avançada quando desejado. Aproveitar os componentes das Etapas 11–18, 22, 24–25 e 39–45, bem como as demais funcionalidades existentes. Verificar o código e a interface efetiva de cada fluxo antes de decidir se precisam de ajustes.

**Referência de organização da tela (a validar em U01–U02).**

| Região | Jogador | Mestre durante a partida |
|---|---|---|
| Superior compacta | Cena, vez e pendências relevantes | Cena, turno, relógio e pendências do grupo |
| Centro | Mapa ou imagem de exploração, avatares e objetos | Mesmo ambiente, com indicações privadas opcionais |
| Base da Cena | Personagem ativo, reservas, condições, cartas em miniatura e ações livres | Controles do personagem ou NPC selecionado, com autoria inequívoca |
| Lateral ajustável/recolhível | Chat, narrativa e resultados | Chat e direção do mestre, com acesso a eventos preparados |
| Detalhe temporário | Carta ampliada, ficha, mochila, diálogo, loja ou diário | Prévia de evento, arbitragem, intervenção ou histórico |

A prioridade é a área útil do ambiente. Oferecer controles contextuais e detalhes sob demanda; recolher painéis que não forem necessários sem esconder avisos urgentes. Consultar uma carta, ficha ou objeto não deve consumir recursos nem apagar uma ação em preparação ainda válida. Ao fechar o detalhe, preservar personagem, mapa e contexto. Atualizações remotas não devem fechar painéis, deslocar a mão ou roubar o foco de quem escreve. Priorizar computador (1366 × 768 e 1920 × 1080 como referências iniciais). Para celular, manter ações essenciais acessíveis por painéis alternáveis, sem exigir a mesma distribuição simultânea. Preservar acessibilidade por teclado e toque, modos genérico/GURPS, dados legados, sigilo e autoridade do servidor. Preferir processamento local e reutilização dos componentes existentes, sem consultas ou sincronização adicionais desnecessárias.

#### Etapa U01 — Diagnóstico da experiência atual

**Complexidade:** Média. **Dependências indicativas:** 01–49-B.

**Escopo:** Levantar os percursos do jogador e do mestre na versão efetivamente publicada. Usar a sala Laboratório de Testes, com uma cena separada quando necessário e a conta convidada existente. Registrar commit, versão, tamanho de tela, caminhos, cliques, tempo, saídas da Cena, rolagem, hesitações, erros e necessidade de ajuda. Observar equipar arma, investigar objeto, atacar, defender, ajudar aliado, disparar evento preparado, controlar NPC e corrigir consequência. Quando possível, observar o proprietário e um jogador que ainda não conhece a interface, inicialmente sem indicar onde clicar. Registrar o que já funciona bem e deve ser preservado. Priorizar bloqueios, exposições indevidas e ações propensas a erro.

**Critério de conclusão:** Produzir relatório com evidências, diagnóstico por papel, medidas iniciais reproduzíveis e lista de melhorias priorizada para U02–U09. Distinguir teste técnico, observação de pessoas e aprovação. Nesta etapa, não reformular a interface; registrar defeitos a corrigir nas etapas pertinentes.

#### Etapa U02 — Reorganização visual da Cena

**Complexidade:** Alta. **Dependências indicativas:** U01, 12–18, 22.

**Escopo:** Priorizar o mapa, manter o chat acessível e o personagem ativo identificável. Agrupar controles repetidos, recolher administração durante a sessão, reaproveitar preferências individuais, painéis, zoom, tela cheia e indicadores. Oferecer visão geral com nomes curtos e menos indicadores e visão aproximada com detalhes. Manter avisos de pendências perceptíveis. Ajustar regiões da tela de acordo com o espaço disponível, sem depender de rolagem da página inteira para ações frequentes.

**Critério de conclusão:** Em notebook e monitor, selecionar personagem, ler chat, aproximar e afastar o mapa, recolher e reabrir painéis e retornar à visão geral preservando a posição e informações pertinentes. Medir o espaço útil e comparar com U01. Conferir sobreposição de pinos, seleção e legibilidade sem alterar regras.

#### Etapa U03 — Avatar e mão de cartas interativa

**Complexidade:** Alta. **Dependências indicativas:** U02, 01, 13–17, 47.

**Escopo:** Ao clicar no avatar de um personagem controlado, exibir na base da Cena suas cartas em miniatura como uma mão de baralho, sem exigir a abertura da ficha completa. Reaproveitar a barra de combate, diferenciar Mão, equipamentos e habilidades estruturais e manter personagem, raça e arquétipo em área própria, sempre fora do sorteio. Experimentar miniaturas lado a lado com eventual sobreposição leve, faixa rolável independente, ampliação ao passar o mouse ou receber foco e consulta por toque. Manter regras integrais, custo atual em PA, doses, recargas, limites e motivos de indisponibilidade. Consulta de adversário ou seleção de alvo não deve trocar indevidamente o executor nem expor dados privados.

**Critério de conclusão:** Alternar dois personagens autorizados, consultar um adversário, ampliar carta e voltar sem cobrança, perder o lugar na faixa ou trocar o executor. Conferir mãos pequenas e grandes, habilidades estruturais, custo, bloqueios e permissões.

#### Etapa U04 — Ações e reações diretamente no mapa

**Complexidade:** Alta. **Dependências indicativas:** U03, 02–06, 12, 17, 27–29.

**Escopo:** Para ação simples, selecionar carta, apontar alvo e confirmar com resumo de executor, custo e consequência prevista quando disponível. Exibir opções adicionais somente quando pertinentes; preservar cancelamento, troca de alvo, múltiplos alvos e técnicas combinadas. Vincular cada resposta defensiva, resistência, teste ou pedido de ajuda à ação de origem, apresentando opções válidas e motivos de impedimento. Tornar Resposta aberta, Resistência Avulsa, Improvisar, Tentar escapar, Ajudar e dado avulso facilmente acessíveis conforme contexto e permissões. Preservar os registros no chat e o feedback visual.

**Critério de conclusão:** Atacar com espada que inflige dano e exige resistência independente à paralisia, resolver defesa e resistência e tentar ajuda externa pela Cena. Repetir com duas pendências, troca de alvo, cancelamento e resolução física quando pertinente. Conferir custos, resultado, histórico e ausência de dupla aplicação ou cobrança em consulta/cancelamento.

#### Etapa U05 — Objetos visuais e exploração imersiva

**Complexidade:** Alta. **Dependências indicativas:** U02, 11, 15–16, 19, 24–25.

**Escopo:** Permitir ao mestre configurar a apresentação dos objetos interativos existentes: marcador convencional, imagem personalizada do objeto (por exemplo, baú, alavanca ou estátua) e área clicável sobre a própria ilustração do cenário, sem nome ou marcador obrigatório. Ajustar posição e tamanho de imagem ou região em relação ao mapa e fornecer destaque opcional apenas ao mestre na preparação/condução. Distinguir apresentação discreta de segredo narrativo: objeto visível pode fazer parte da mobília; objeto secreto continua sujeito à descoberta/revelação e autorização do servidor. As listas, contagens, atalhos, avisos por proximidade, dicas e nomes acessíveis devem respeitar as informações que o jogador pode perceber. Preservar navegação por teclado e descrições equivalentes, permitindo ao mestre escolher a apresentação pertinente.

**Critério de conclusão:** Posicionar um baú entre caixas e barris, tanto como imagem própria quanto sobre um cenário ilustrado; jogador pode investigá-lo sem rótulo que o anuncie, mestre o localiza e configura com facilidade. Conferir uma passagem secreta antes e depois da revelação, inclusive com dois jogadores com visibilidade diferente. Validar alinhamento no zoom e redimensionamento, interação e persistência, sem alterar a mecânica do objeto nem revelar segredos.

#### Etapa U06 — Atividades do jogador pela Cena

**Complexidade:** Alta. **Dependências indicativas:** U03–U05, 08–11, 19–26, 32–38.

**Escopo:** Abrir mochila pelo próprio personagem, comércio pelo mercador, diálogo pelo NPC, decisões e missões pelo acontecimento. Organizar o acesso a inventário, equipamentos, diário, progressão, oficina, acampamento, viagens e recompensas em controles contextuais ou detalhes temporários dentro da Cena. Manter ficha completa e alternativas manuais. Os painéis devem preservar mapa, chat, personagem e ação em preparo ainda válida.

**Critério de conclusão:** Conversar com o mercador, aceitar missão, consultar objetivo, adquirir/equipar item, usar consumível, acessar as demais atividades pertinentes e conferir recompensa sem trocar para abas administrativas. Testar fluxos de oficina, progressão e viagem quando disponíveis na cena experimental, com retorno ao contexto anterior.

#### Etapa U07 — Condução de aventuras preparadas pelo mestre

**Complexidade:** Alta. **Dependências indicativas:** U02–U06, 39–43, 46–47.

**Escopo:** Reaproveitar a Direção do mestre e o elenco da Cena para priorizar pendências, eventos prontos, encontros, revelações, recompensas, relógio, turno, ações de NPCs e transições. Fornecer prévia contextual do que será publicado, para quem e com quais consequências previstas. Separar anotações privadas de narração pública. Preservar edição completa e escolha de automação, sem obrigar o mestre a recorrer a cadastros durante um trecho preparado.

**Critério de conclusão:** Iniciar diálogo, revelar uma pista para um jogador, disparar emboscada, controlar dois NPCs, avançar relógio, conceder recompensa e trocar de cena sem abertura obrigatória do editor de eventos ou da biblioteca de aventuras. Verificar visão e autoria de mestre e jogador.

#### Etapa U08 — Improvisação, intervenção e correção rápida

**Complexidade:** Média–alta. **Dependências indicativas:** U04, U07, 41–45.

**Escopo:** Tornar a proposta improvisada, avatar, objeto ou mensagem da ação pontos de partida para arbitrar testes, aplicar/remover condições, ajustar recursos e corrigir consequências. Distinguir agir em nome de personagem e intervir como mestre. Indicar alvo, custos cabíveis, efeito e registro. Antes de corrigir ou desfazer, indicar o alcance real e as opções de compensação disponíveis, sem prometer reversão integral de operações incompatíveis.

**Critério de conclusão:** Jogador propõe bloquear uma porta com uma mesa sem possuir carta específica. Mestre arbitra, conduz teste, aplica condição e corrige alvo escolhido por engano. Conferir autorização, autoria, custos, histórico vinculado e continuidade da Cena sem aplicação duplicada.

#### Etapa U09 — Refinamento visual e adaptação às telas

**Complexidade:** Média–alta. **Dependências indicativas:** U02–U08, 16, 18, 22.

**Escopo:** Refinar legibilidade, proporções, contraste, fontes, atalhos, seleção, zoom, nomes curtos, distinção entre clique e arraste, navegação por teclado, foco, feedback e preferências. Desktop é a experiência principal, com referências iniciais de 1366 × 768 e 1920 × 1080. No celular, testar a partir de 390 px de largura, com painéis alternáveis para cartas, chat e ficha, resposta pendente sempre perceptível e acesso por toque sem depender de hover. Fazer verificações rápidas em tela estreita nas etapas anteriores para evitar regressões acumuladas.

**Critério de conclusão:** Repetir exploração e combate nos tamanhos de referência, com cartas extensas, muitos participantes e chat ativo. Acessar defesa enquanto uma mochila está aberta e retomar consulta. Distinguir testes por emulação de testes em aparelho real. Conferir preferências individuais, acessibilidade, fluidez e compatibilidade.

#### Etapa U10 — Partida experimental e validação integrada

**Complexidade:** Alta. **Dependências indicativas:** U01–U09, 01–49-B.

**Escopo:** Realizar partida curta de referência, preferencialmente com o proprietário como mestre, jogador convidado em outra sessão autenticada e, quando possível, um jogador que ainda não conheça a interface. Comparar as tarefas de U01 em condições semelhantes. Usar o Laboratório de Testes ou, quando a criação do zero e o isolamento entre campanhas forem parte da validação, uma sala experimental separada, sem alterar ou apagar a sala existente. Corrigir barreiras prioritárias e repetir os trechos afetados. Registrar percursos realmente verificados como base dos tutoriais da Etapa 50. Manter separadas as validações técnicas, experiência de uso, pendências e aprovação explícita.

**Aventura de referência (exemplo experimental): A chave da estalagem.** Preparar estalagem, depósito, testemunha, mercador, baú discreto, saída secreta e encontro. Reaproveitar conteúdo existente quando possível.

| Momento | Objetivo narrativo do jogador | Observação |
|---|---|---|
| Chegada | Descobrir onde foi guardada a chave | Reconhecer personagem ativo, conversar e acompanhar pista |
| Depósito | Procurar algo útil entre os objetos | Explorar por iniciativa própria, sem etiquetas antecipando segredos |
| Imprevisto | Encontrar forma de impedir a entrada do guarda | Propor tentativa sem carta e receber arbitragem |
| Confronto | Proteger aliado e retirá-lo do perigo | Carta, alvo, defesa, resistência, ajuda e mapa acessíveis |
| Desfecho | Voltar à estalagem e conferir recompensa | Evento encerrado, recompensa e próximo objetivo identificáveis |

**Critério de conclusão:** Comparar desempenho e experiência com U01, publicar evidências, registrar correções e pendências, verificar os fluxos do jogador e do mestre em desktop e a continuidade em celular. Quando pertinente, exercitar dados físicos conforme 49-B; os testes de impressão em papel, partida presencial, restauração e demais pendências seguem identificados separadamente até ocorrerem. Uma suíte automatizada não substitui a observação de usuários reais. A aprovação depende do proprietário, não do mero êxito técnico.

**Metas iniciais de usabilidade do ciclo (revisáveis após U01).**

| Operação | Meta sugerida |
|---|---|
| Jogar com personagem pronto | Nenhuma saída obrigatória da Cena para ações do jogador |
| Consultar mão do personagem controlado | Um clique no avatar, fora da seleção de alvo |
| Ataque simples com personagem ativo | Até três cliques, incluindo confirmação, quando não houver escolhas adicionais |
| Localizar reação pendente | Visível sem procurar no histórico ou rolar a página |
| Conduzir trecho de aventura preparada | Nenhuma abertura obrigatória de editor/cadastro |
| Consultar, cancelar e voltar | Preservar o contexto ainda válido, sem cobrança indevida |
| Explorar e investigar segredos | Nenhuma pista involuntária ou exposição de informação privada |

Medir cliques, tempo, pedidos de ajuda, hesitações, erros, saídas da Cena e contexto preservado. Uma confirmação necessária para evitar ação indevida tem prioridade sobre reduzir cliques. Registrar versão e tamanho de tela, papel, tarefa, realização com/sem ajuda, medidas, dificuldade, ajuste e reteste. Perguntar ao jogador o que esperava ao clicar e ao mestre em quais momentos precisou desviar a atenção da narrativa. Usar os resultados da U10 para a documentação enciclopédica e os tutoriais da Etapa 50 e para a consolidação final da Etapa 51, sem suprimir seus critérios originais.


### Etapa 50 — Documentação enciclopédica e referência para IAs

**Complexidade:** Alta. **Dependências indicativas:** 01–49-B, U01–U10, documentação e evidências acumuladas ao longo das implementações e da validação prática. Iniciar após o ciclo complementar de usabilidade, aproveitando os percursos e roteiros verificados.

**Escopo:** Produzir uma referência pública abrangente, modular, pesquisável e versionada do RPG 9 físico e digital, voltada a mestres, autores de conteúdo e assistentes de IA externos. A enciclopédia é complementar aos manuais concisos da Etapa 51 e às cartas autossuficientes; não é leitura obrigatória para jogar nem substitui a arbitragem do mestre. Não impor integração de IA à plataforma, API paga, treinamento de modelo ou dependência de fornecedor.

**Fontes e precisão.** Levantar a versão efetiva do código, configuração pública, schema/migrações pertinentes, testes automatizados e práticos, regras aprovadas e limitações registradas em PROGRESSO.md e CHANGELOG.md. Distinguir regra universal, regra de carta, exemplo experimental, comportamento implementado, funcionalidade planejada, validação pendente e incompatibilidade. Não publicar procedimentos inferidos como fatos; reproduzir os fluxos críticos em ambiente de teste autorizado e documentar divergências. Não publicar credenciais, chaves, dados de contas, convites, backups privados, detalhes de campanhas particulares ou resultados identificáveis; usar exemplos fictícios/sanitizados e respeitar licenças e direitos autorais.

**Conteúdo.** Organizar capítulos por regras e por tarefas, com glossário, índice, referências cruzadas, nomes reais dos controles/campos, caminhos de navegação e diferenças relevantes entre desktop/celular. Cobrir formação e evolução, cartas comuns e estruturais, todos os tipos de propriedades configuráveis (valores válidos, padrões, ausência de configuração, compatibilidade legada, limites, dependências e interações), PA, custos, dados, ataques, defesas, resistências, condições, gatilhos, tempo, fabricação, inventário, NPCs, cenário, eventos, exploração, automação, improvisação, visibilidade e permissões, exportação/importação, correções e solução de problemas. Explicar alternativas manual, híbrida e automatizada, com exemplos passo a passo, pré-requisitos, entradas, resultados esperados e referências aos testes públicos pertinentes. Não exigir consulta a catálogo externo durante a partida.

**Publicação e acesso por IAs.** Manter uma fonte canônica em Markdown, em diretório dedicado (por exemplo, `docs/manual-completo/`), com índice navegável e páginas autocontidas, identificadores estáveis, versão/data e links para fontes e release correspondente. Disponibilizar no GitHub público e, quando tecnicamente viável, em site estático público sem autenticação, com URL estável de consulta, arquivo `llms.txt` na raiz do site/repositório apontando para os capítulos e orientação de consulta (convenção opcional, sem garantia de suporte por toda IA), versão consolidada em Markdown/texto e PDF pesquisável gerados a partir da mesma fonte. Preparar arquivos modulares para IAs sem acesso à navegação ou com janela de contexto limitada. Não duplicar manualmente fontes que possam divergir; não pressupor indexação, acesso externo ou ingestão por todos os modelos. Documentar como um usuário pode fornecer o link ou anexar os arquivos à sua IA preferida, sem conceder acesso à mesa ou revelar informações privadas. Orientar as respostas a indicar fontes, versão, limites e pedir esclarecimento quando a configuração depender de dados que não estejam disponíveis.

**Manutenção.** Nas etapas anteriores, registrar orientações reproduzíveis e evidências nas documentações canônicas para facilitar a consolidação. Na Etapa 50, estabelecer procedimento de atualização junto às mudanças de regras e interface, com controle de versão, checagem de links, consistência entre capítulos e formatos e identificação de material desatualizado. Pode subdividir em inventário/estrutura, redação/exemplos e auditoria/publicação, sem alterar a numeração principal.

**Critério de conclusão:** Inventariar as funcionalidades das etapas 01–49 e mapear cada uma a documentação e evidência, assinalando lacunas e limitações. Reproduzir exemplos de criação de espada com dano e resistência independente a paralisia, magia com respostas contextuais, condições com ajuda externa, fabricação, NPC semiautomático, porta com teste, uso avulso e improvisação sem carta. Conferir que um mestre consegue configurar esses casos seguindo apenas a referência e que consultas simuladas de IA conseguem recuperar os capítulos pertinentes, citar fontes e distinguir regras aprovadas de hipóteses. Testar com IA externa apenas quando disponível, sem prometer compatibilidade universal. Validar links, leitura sem login da documentação pública, consistência dos formatos, ausência de dados privados e instruções perigosas ou desatualizadas. Registrar testes realmente realizados e pendências, e entregar os materiais à revisão final da Etapa 51.

### Etapa 51 — Consolidação e lançamento da Primeira Edição

**Complexidade:** Alta. **Dependências indicativas:** 01–50, U01–U10; escopo aprovado pelo proprietário.

**Escopo:** Revisão integrada, compatibilidade, segurança, desempenho e consumo Supabase, backups/restauração, playtests; Manual do Jogador e Manual do Mestre concisos, centrados nas regras universais (sem catálogo redundante de habilidades); Bestiário Básico, Conjunto Básico com cartas autossuficientes, raças/arquétipos, fichas, aventura introdutória e plataforma v1.0; revisão final, atualização e publicação da documentação enciclopédica e referência para IAs da Etapa 50 em correspondência com a versão efetivamente lançada.

**Critério de conclusão:** Testar campanha completa física e digital, inclusive personagem com carta estrutural e PA, cartas comuns, improvisação sem carta, modo manual, celular/desktop, permissões, restauração; verificar que habilidades conhecidas podem ser usadas apenas com fichas/cartas e regras universais, sem consulta a catálogo externo; corrigir bloqueadores; conferir que a documentação enciclopédica, seus exemplos, links e versões acompanham a release pública, sem confundir instruções de uso com funcionalidades ainda planejadas; proprietário aprova regras, materiais e lançamento.


## Execução

Implementar uma etapa ou subetapa por vez, com testes proporcionais ao risco e revisão do proprietário. Não tomar exemplos, NDs, custos, valores de atributos, XP ou dano como regras definitivas sem aprovação. Reavaliar o código real antes de implementar, pois parte de uma etapa pode já existir. Consultar PROGRESSO.md para verificar o estado de cada subetapa. As etapas 13–14 e 43 podem ser antecipadas mediante solicitação do proprietário, respeitando dependências reais e sem alterar seus números. Encerrar a entrega na etapa solicitada. O procedimento e os modelos recomendados estão em [AGENTS.md](../AGENTS.md).
