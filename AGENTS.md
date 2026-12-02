# Instruções de trabalho — RPG 9

Este arquivo orienta colaboradores humanos, ChatGPT Work, Codex e outros agentes que atuem neste repositório. Antes de executar uma tarefa, leia:

- [Plano diretor canônico — 50 etapas](docs/PLANO_DIRETOR_RPG9.md)
- [Princípios permanentes](docs/PRINCIPIOS_RPG9.md)
- [Controle de progresso](docs/PROGRESSO.md)
- [Histórico de mudanças](docs/CHANGELOG.md)

O RPG 9 é um RPG de videogame híbrido: o mestre integra o motor de jogo. Automatize mecânicas repetitivas, mas preserve dX avulso (X=20 por padrão), controle manual e liberdade narrativa. Não force uma automação para permitir que a sessão prossiga. Mantenha compatibilidade com a versão física e preserve os modos genérico/GURPS.

## Dado fundamental

RPG 9 utiliza dX com X=20, centralizado em `rpg9.dado_faces()`; use o valor do servidor, não números fixos. Faixas de potência/dano I, II e III: 30%, 40%, 30%. Testes antigos preservam o dado original. Não alterar as NDs cadastradas automaticamente.

## Cartas estruturais e autossuficiência

A partir do plano v1.1, começar por 01-A (raça, arquétipo e Guerreiro piloto com teste de uso e PA), depois 01-B (maldições). Cartas estruturais ficam permanentemente expostas ao lado do personagem; fora da Mão/Monte/Descarte e do sorteio. Não confundí-las com itens amaldiçoados. Habilidades ativas vinculadas cobram PA e demais custos conforme a regra; passivos não exigem PA para permanecer ativos. Reutilizar o motor existente, com autorização do servidor. A ficha deve mostrar o conteúdo completo das habilidades conhecidas, não apenas nomes. Mestre e jogadores autorizados consultam as regras, preservando sigilo deliberado e dados privados. Nenhuma carta é condição obrigatória para tentativa narrativamente possível. O manual explica as regras universais; detalhes específicos ficam nas cartas. As dimensões das cartas estruturais são definidas separadamente na etapa 49. Não fixar balanceamento experimental como definitivo.

## Fluxo por etapa

1. Leia a etapa solicitada e seus critérios; consulte estado atual do código, histórico, dependências e migrações reais. Identifique o que já existe. Não execute etapas não solicitadas.
2. Trabalhe em incrementos pequenos; reutilize mecanismos existentes e minimize requisições Supabase. Use validação de servidor, isolamento de sala/cena, RLS e transações quando aplicáveis. Não exponha credenciais ou dados privados. Preserve dados e cartas anteriores.
3. Teste casos positivos, negativos, permissões, repetição/concorrência e regressões proporcionais ao risco. Quando não puder executar teste, informe. Não declare publicação sem verificar. Não declare aprovação sem manifestação do proprietário.
4. Registre alterações e evidências nos documentos de progresso e histórico; informe o que falta e o caminho na interface. Use os estados oficiais. As subdivisões internas são permitidas sem renumerar o roteiro. Alterações de escopo, princípios ou numeração exigem autorização explícita.

Exemplo de pedido: “Implemente a Etapa 01 do plano diretor canônico do RPG 9, consultando este arquivo, os documentos e o estado atual do repositório. Atualize progresso e histórico e informe testes/pendências.”
