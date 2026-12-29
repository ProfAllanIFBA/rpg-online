# Instruções de trabalho — RPG 9

Este arquivo orienta colaboradores humanos, ChatGPT Work, Codex e outros agentes que atuem neste repositório. A branch [`main` do repositório oficial](https://github.com/ProfAllanIFBA/rpg-online/tree/main) é a fonte oficial de regras, planejamento, procedimentos e progresso. Consulte este arquivo e os documentos abaixo na versão vigente antes de responder a uma solicitação do projeto. Conversas e cópias locais fornecem contexto complementar.

- [Plano diretor canônico — 51 etapas e ciclo U01–U10](docs/PLANO_DIRETOR_RPG9.md)
- [Princípios permanentes](docs/PRINCIPIOS_RPG9.md)
- [Controle de progresso](docs/PROGRESSO.md)
- [Histórico de mudanças](docs/CHANGELOG.md)

O RPG 9 é um RPG de videogame híbrido: o mestre integra o motor de jogo. Automatize mecânicas repetitivas, mas preserve dX avulso (X=20 por padrão), controle manual e liberdade narrativa. Não force uma automação para permitir que a sessão prossiga. Mantenha compatibilidade com a versão física e preserve os modos genérico/GURPS.

## Ciclo complementar de usabilidade U01–U10

Por decisão do proprietário em 29/12/2026, executar o [ciclo U01–U10](docs/PLANO_DIRETOR_RPG9.md#ciclo-complementar-u01u10--usabilidade-e-jogabilidade-da-cena) após 49-B e antes da Etapa 50. Priorizar o computador: o jogador deve conseguir jogar pela Cena, e o mestre conduzir aventuras preparadas pela Cena com acesso contextual à arbitragem e correção. Reaproveitar o motor e os componentes existentes, sem introduzir novas mecânicas nem renumerar as etapas. Em cada trabalho, verificar a interface vigente, preservar permissões e compatibilidade, registrar o que foi efetivamente observado e distinguir teste automatizado de validação prática pelo proprietário. O celular mantém acesso às ações essenciais com adaptação à tela. U01 é diagnóstica; U02–U09 tratam dos ajustes; U10 valida os fluxos integrados e alimenta a Etapa 50.

## Dado fundamental

RPG 9 utiliza um único dado fundamental para todas as rolagens. A [Revisão 00-E](docs/PLANO_DIRETOR_RPG9.md#revisão-00-e--dado-único-configurável-e-notação) permite ao mestre configurar de 3 a 9.999 faces por mesa, com d20 como padrão. Use o valor autoritativo da mesa, centralizado em `rpg9.dado_faces(uuid)` e disponível na linha da mesa quando ela já foi carregada. `1d` usa o resultado natural. `1d*` usa o valor da faixa I, II ou III da carta, com limites acumulados de 30% e 70% arredondados ao inteiro mais próximo, inclusive meios para cima. Ações e testes iniciados preservam o dado original. Preserve as NDs cadastradas.

## Cartas estruturais e autossuficiência

Cartas estruturais ficam permanentemente expostas ao lado do personagem e fora da Mão, do Monte, do Descarte e do sorteio. Habilidades ativas vinculadas cobram PA e demais custos conforme a regra. Passivos permanecem ativos sem PA. Reutilizar o motor existente, com autorização do servidor. A ficha deve mostrar o conteúdo completo das habilidades conhecidas, não apenas nomes. Mestre e jogadores autorizados consultam as regras, preservando sigilo deliberado e dados privados. Nenhuma carta é condição obrigatória para tentativa narrativamente possível. O manual explica as regras universais; detalhes específicos ficam nas cartas. As dimensões das cartas estruturais são definidas separadamente na etapa 49. Não fixar balanceamento experimental como definitivo.

## Fluxo por etapa

1. Identifique a etapa solicitada, seus critérios e o estado registrado em PROGRESSO.md. Antes de implementar, examine o código, o histórico e, quando pertinente, o estado real do Supabase para reconhecer o que já existe.
2. Execute somente a etapa solicitada. Em pedidos de estudo, discussão ou planejamento, preserve o código, os dados e a plataforma. As etapas mantêm a numeração canônica e podem ser subdivididas. Alterações de escopo, princípios ou numeração exigem autorização explícita.
3. Trabalhe em incrementos pequenos e preserve a compatibilidade. Use validação no servidor, isolamento de sala e cena, RLS e transações quando aplicáveis. Agrupe operações e evite consultas repetidas. Proteja credenciais e dados privados. Serviços pagos e dependências externas relevantes exigem autorização.
4. Teste casos positivos, negativos, permissões, concorrência e regressões conforme o risco. Registre no GitHub o que mudou, o que foi realmente testado, as limitações e as pendências em PROGRESSO.md e CHANGELOG.md. Indique onde usar a funcionalidade e como reproduzir a validação. Registre nomes de controles e campos, configurações relevantes, padrões e compatibilidade legada, exemplos e limitações confirmadas para apoiar a referência enciclopédica da Etapa 50; não exponha dados privados nem credenciais. Preserve os manuais concisos e a autossuficiência das cartas. Verifique a publicação antes de declará-la e registre aprovação apenas após confirmação explícita do proprietário.

[Plataforma RPG Online](https://profallanifba.github.io/rpg-online/).

## Sala padrão para testes manuais

Use a sala existente **Laboratório de Testes** para os pilotos das próximas etapas do RPG 9. Reaproveite a conta de jogador convidada e sua ficha. Organize os cenários por etapa dentro da sala quando for necessário separar elenco e histórico. Crie outra sala apenas quando o teste exigir isolamento entre salas, como para validar convites, permissões de entrada ou a criação de campanha do zero no ciclo U01–U10. Preserve o Laboratório de Testes existente.

## Organização das conversas

Use uma conversa central para planejamento e, de preferência, uma conversa ou Work independente por etapa ou subetapa. Nomeie a conversa como **RPG 9 — Etapa XX — Nome da etapa** ou **RPG 9 — Etapa XX-A — Nome da subetapa**. Para o ciclo complementar, use **RPG 9 — Etapa UXX — Nome da etapa**. Concentre correções na conversa da etapa correspondente. Evite mudanças simultâneas nos mesmos arquivos ou funções do banco e reconcilie alterações concorrentes antes de publicar.

Prompt de partida

> Implemente a Etapa XX do plano diretor do RPG 9. Consulte os documentos canônicos na branch main, execute os testes pertinentes e atualize o progresso e o histórico no GitHub. Limite o trabalho à etapa solicitada.

## Modelos recomendados

Para conversas convencionais, prefira **GPT-6.2 Alto**. No Work, use a distribuição abaixo como orientação e ajuste à complexidade da tarefa, à disponibilidade e à franquia. Se os nomes mudarem, use a configuração equivalente disponível.

| Modelo e esforço no Work | Etapas |
|---|---|
| GPT-6.2 Sol Medium | 14, 18, 19 |
| GPT-6.2 Sol High | 01-B, 04, 05, 06, 07, 08, 09, 13, 16, 20, 21, 22, 23, 25, 26, 31, 32, 33, 34, 35, 36, 37, 41, 43, 45, 46, 47, 48, 49 |
| GPT-6.3 Astra High | 01-A, 02, 10, 11, 12, 15, 17, 24, 27, 29, 30, 38, 40 |
| GPT-6.3 Astra Extra High | 03, 28, 39, 42, 44, 50, 51 |

Use **GPT-6.3 Astra Extra High**, em velocidade **Padrão**, também na [Auditoria Geral 1](docs/PLANO_DIRETOR_RPG9.md#auditoria-geral-1), após a Etapa 18, e na [Auditoria Geral 2](docs/PLANO_DIRETOR_RPG9.md#auditoria-geral-2), após a Etapa 31. Cada revisão cumulativa tem seu próprio relatório e registro no progresso.

Para o ciclo U01–U10, sugere-se **GPT-6.3 Astra High**, em velocidade **Padrão**, com **Extra High** nos trabalhos de maior integração (U02, U04, U07 e U10), conforme a complexidade efetiva. Use o equivalente disponível; diagnóstico e teste prático dependem de observação, independente do modelo.

Quando os critérios da [revisão focal após a Etapa 45](docs/PLANO_DIRETOR_RPG9.md#revisão-focal-após-a-etapa-45) forem atendidos, use **GPT-6.3 Astra High**, em velocidade **Padrão**.

Para aproveitar a franquia incluída, prefira a velocidade Padrão. No Plus, a OpenAI informa cerca de três vezes mais uso incluído no GPT-6.3 Astra que no GPT-6.2 Astra em velocidade Padrão. Nos créditos comprados, ambos têm o mesmo preço por token nessa velocidade. O consumo varia conforme a tarefa e o esforço de raciocínio. Se o Astra 6.3 ainda não estiver disponível no seletor, use o Astra 6.2 com o esforço indicado. [Uso no Work e Codex](https://help.openai.com/en/articles/20001275-chatgpt-work-and-codex).
