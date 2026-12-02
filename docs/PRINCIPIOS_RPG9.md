# Princípios permanentes do RPG 9

Aprovados como orientação de planejamento em 02/12/2026; regras numéricas específicas devem ser confirmadas antes de alteração.

1. **Simplicidade:** dX como dado fundamental, X=20 por decisão do proprietário em 02/12/2026. Testes RPG 9 usam a estrutura 1dX + atributo + ajustes contra ND ou disputa. Não impor classes, regras táticas ou subsistemas complexos como condição para jogar.
2. **Modularidade:** cartas descrevem regras específicas por propriedades combináveis, sem código exclusivo para cada carta; preservar texto livre. Diferenciar Base, Atual e modificadores efetivos. FV/FM/FE, PA, nove atributos e turnos conservam as regras vigentes até revisão explícita.
3. **Liberdade narrativa:** dX avulso, anotação manual, ações improvisadas e ajustes pelo mestre devem continuar acessíveis mesmo com automação máxima. Se uma regra não estiver implementada, a sessão deve prosseguir.
4. **Autoridade do mestre:** mestre interpreta, confirma, cancela e corrige efeitos; configura a automação, sigilo e exceções. Não eliminar decisões humanas nem permitir jogador contornar restrições.
5. **Imersão:** visual de videogame clássico, fichas de consulta distintas das fichas de edição, miniaturas e cartas clicáveis, barras e indicadores, mapas e ambientação; interface legível e responsiva. Reutilizar a representação de impressão das cartas. Carta usada é pública para participantes autorizados por padrão, salvo sigilo configurado; não expor cartas ou dados privados.
6. **Economia:** GitHub Pages e Supabase como arquitetura atual; evitar polling, timers remotos, sincronização contínua do movimento, animações no servidor e consultas repetidas. Processamento local para apresentação e simulações; transações discretas no servidor para estado autoritativo. Medir consumo real, sem prometer custo zero. Não adotar 3D, física complexa ou IA de NPC como dependência da v1.0.
7. **Portabilidade:** mesma lógica de cartas no físico e no digital. Um d20 (dX com X=20), fichas e cartas impressas bastam para jogar. Garantir exportação, restauração e reutilização de conteúdo; não depender de armazenamento de navegador para estado compartilhado.

## Progressão aprovada em 02/12/2026

Personagens jogadores recebem, por padrão, PE = max(2, piso(nível alcançado/2)) a cada novo nível; PE não gastos acumulam. O mestre pode configurar ganho proporcional (mínimo e divisor) ou fixo por mesa. A regra nova não recalcula saldos de fichas confirmadas, nem concede pontos novamente ao recuperar níveis já alcançados. As cartas são o mecanismo principal de diferenciação e evolução. O custo de aumentar a Base é o valor pretendido, mínimo 1 por passo; múltiplos passos somam os custos. Formação nova utiliza o orçamento inicial configurável (6 PE por padrão), com o mesmo custo progressivo e até 4 pontos devolvidos por limitações. Fichas confirmadas e saldos anteriores são preservados. Cartas não básicas possuem nível mínimo (1 por padrão) para Mão, equipamento e uso; podem permanecer no Monte antes do requisito. NPCs são isentos. PA e reservas mantêm as regras vigentes.

## Engenharia e segurança

- Preservar a mesa genérica e GURPS: mudanças do RPG 9 devem ser isoladas, exceto melhorias compartilhadas explicitamente justificadas.
- Conferir main e schema/migrações reais antes de escrever. Nunca expor segredos, chaves privilegiadas ou dados privados no GitHub Pages, documentos ou chat. Validar autorização no servidor, isolamento por sala/cena/conta e RLS; esconder botão não é controle de segurança.
- Manter compatibilidade retroativa com cartas, fichas, sessões e campanhas existentes. Usar migrações versionadas, testar alterações e não modificar dados reais desnecessariamente. Prevenir dupla aplicação, concorrência, loops e cobranças duplicadas; manter histórico e recuperação.
- Dar preferência a alterações pequenas, revisão por branch/PR, validações de sintaxe, testes de integração e testes práticos mestre/jogador/NPC em desktop e celular quando pertinentes. Não alegar teste ou deploy sem evidência.
- Registrar decisões, riscos, limitações e estado em PROGRESSO.md e CHANGELOG.md. Não mudar regras centrais ou renumerar etapas sem autorização. Casos exemplificativos não são balanceamento definitivo.
