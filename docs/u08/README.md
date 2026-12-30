# U08 · Improvisação, intervenção e correção rápida

**30/12/2026 · Em validação** · [Jogar](https://profallanifba.github.io/rpg-online/) · [Implementação](https://github.com/ProfAllanIFBA/rpg-online/commit/c1f74044771820fe54d5828374f2f235ad01f94c) · [Ensaio isolado no navegador](https://profallanifba.github.io/rpg-online/tests/rpg9_u08.html)

## A barricada no Pátio de treino

Use o **Laboratório de Testes** com o mestre e um convidado na mesma cena aberta. Para experimentar a narrativa, basta imaginar a porta e a mesa. Não é preciso criar cartas ou objetos, liberar a estalagem da U07 ou transferir o grupo. Na partida normal, os comandos confirmados ficam registrados. O ensaio isolado acima usa dados de demonstração e não altera a sala.

1. **Jogador.** Selecione seu avatar. Em **Ações → Improvisar ação**, escreva “Quero bloquear a porta com uma mesa”. Informe um título público, por exemplo “Barricada”. Escolha os alvos sugeridos, se houver, e use **Enviar proposta**. A descrição vai ao mestre. Propor não gasta PA nem rola dados.
2. **Mestre.** Em **Direção → Pendências**, abra **Arbitrar improvisação**. Confira o executor. Use **Solicitar teste ao jogador**, escolha atributo, ND e modificador e clique em **Enviar teste à Cena**. Para o piloto, escolha uma ND fácil para a ficha. O título aparece no chat.
3. **Jogador.** Na fila da Cena, confira o título e o personagem e use **Realizar teste**. O mestre pode acompanhar pela fila. Na modalidade híbrida, mantenha o registro do dado físico pelos controles da mesa.
4. **Mestre.** Volte à proposta ou use **Atualizar** se a lista continuou aberta. Confira total e ND. Em **Arbitrar**, o resultado do teste já orienta a arbitragem narrativa. Não há segunda rolagem. No desfecho correspondente ao resultado, escolha **Impedir movimento** por dois turnos. Para exercitar a correção, selecione de propósito o alvo errado entre duas fichas do ensaio. Deixe o objeto em **Nenhum** para não executar a regra própria da porta. Confira a prévia e use **Autorizar regra**. Use **Confirmar e executar** se a proposta aguardar confirmação.
5. **Mestre.** No resultado da improvisação no chat, clique em **Rever**. Se houver vários registros, abra o vínculo da condição. Em **Corrigir alvo da condição**, escolha **Novo alvo → Ver prévia**. Confira origem, destino, duração restante e restrições. Preencha **Motivo obrigatório** e use **Confirmar correção**.
6. **Ambos.** Confira o estado visível de cada ficha segundo as permissões. Como mestre, verifique que só o destino conserva a condição, que o custo da ação não foi cobrado de novo e que o registro da correção aponta para o original. Feche a consulta e prossiga pela Cena. Ao fim do piloto, retire a condição de teste pela intervenção do mestre se ela ainda estiver ativa.

## Atalhos e decisões da mesa

| Ponto de partida | Controle e alcance |
|---|---|
| Avatar ou mão | **Improvisar ação ou reação**, **Ações → Improvisar ação** ou **Aventura → Improvisar**. A seleção atual sugere o executor e os alvos. O campo de descrição aceita aliados e objetos adicionais. Sem título, usa “Tentativa improvisada”. |
| Objeto interativo | **Improvisar ação** com o objeto sugerido. O mestre precisa selecionar explicitamente **Objeto da cena** para resolver as consequências próprias do objeto. **Histórico do objeto** consulta seus registros. |
| Defesa ou resistência pendente | **Improvisar reação** conserva a origem. **Resposta aberta** segue a revisão da U04. Na arbitragem, os atalhos das pendências relacionadas abrem a fila. O tipo de resposta depende da jogada original. |
| Proposta | **Cancelar** recusa a tentativa. **Arbitrar** permite teste, disputa elegível ou decisão narrativa, inclusive com dado avulso. **Solicitar teste ao jogador** usa um teste dirigido por ação independente. Conclua ou cancele o teste antes de encerrar a proposta. |
| Autorização | Abra **Custos, esforço e tempo**, **Objeto ou carta de referência**, **Sucesso** ou **Falha**. Cada alvo selecionado recebe o desfecho aplicável. O servidor confere as regras. Manual e Híbrido aguardam confirmação. Máximo só executa ao autorizar se a opção estiver marcada. |
| Resultado | **Conferir ou corrigir** abre o histórico. **Criar carta de regra** e **Salvar na cena** continuam disponíveis após execução, conforme a Etapa 45. |
| Mestre no avatar | **Agir como** usa os comandos e custos da ficha. **Intervenção rápida** identifica o alvo e permite ajustar reservas, PA bruto e atributos com −1, +1 ou edição direta. **Registrar ajuste** grava. A alteração administrativa não consome um uso de carta. |
| Intervenção | **Efeitos e condições** permite aplicar, ajustar, remover ou consultar **Origem e correção**. **Cartas comuns** controla exemplares. **Reposicionar no mapa** usa coordenadas percentuais para pinos móveis. Também há teste dirigido, rolagem avulsa e histórico. |
| Chat e eventos | **Arbitrar** parte de uma mensagem narrativa. **Rever** procura o grupo auditado de um resultado. **Histórico do evento** está disponível para execuções de fluxo na direção. A busca usa o contexto atual e respeita as permissões do mestre. |

## O que pode ser corrigido

- **Desfazer** restaura uma alteração isolada de reserva quando o servidor confirma que o estado ainda é compatível. Operações posteriores podem impedir a reversão.
- **Corrigir alvo** de um ataque elegível restitui o dano até o máximo e ajusta a reserva do destino conforme a prévia. A defesa, a rolagem e os custos permanecem registrados.
- **Corrigir alvo da condição** move um vínculo ativo de restrição simples aplicado diretamente ou por improvisação. Conserva os passos restantes ou o prazo narrativo. Efeitos compartilhados, alterados, com ajustes, etiquetas, gatilhos ou recuperação podem exigir arbitragem separada. Não repita a jogada para corrigir o alvo.
- **Encerrar condição** conserva alterações imediatas anteriores. **Compensar valor** aplica somente a diferença escolhida. **Registrar arbitragem** acrescenta uma justificativa sem alterar os valores. Se a prévia ficar desatualizada, consulte outra antes de confirmar.
- O vínculo automático do chat vale para novas publicações do motor com grupo auditado. Uma mensagem antiga ou sem vínculo pode exigir **Ver todo o histórico**. O sistema não deduz a operação pelo texto. Nenhum botão promete restaurar uma sequência inteira de eventos.

## Comparação com a U01

[Percursos originais](../u01/PERCURSOS.md) · [Teste U08](../../tests/rpg9_u08.html). Contagens de controles em cenários automatizados. Seleções e preenchimentos aparecem à parte. Os pontos de partida diferem entre as duas interfaces. Os mesmos passos foram exercitados em 1366 × 768, 1920 × 1080 e 390 × 844.

| Tarefa | U01 | U08 | Interrupção ou dificuldade |
|---|---|---|---|
| Abrir proposta | J10, 2 cliques | Objeto → Improvisar ação, 2 cliques | Uma janela substitui a consulta. Executor, alvo e objeto já sugeridos. |
| Abrir ajuste | M06, 2 cliques a partir do elenco | Intervenção rápida → Reservas e PA, 2 cliques com menu aberto | Um clique por incremento. A gravação é separada. |
| Encontrar uma operação | M15, 2 cliques com registro conhecido | Rever, 1 clique no resultado com uma operação principal | Vários registros possíveis exigem escolher a origem. |
| Chegar à prévia | M20, 3 cliques e valor para compensar FV | Rever → Ver prévia, 2 cliques e seleção do novo alvo | As correções são diferentes. O motivo e a confirmação continuam obrigatórios para gravar. |

Nenhum desses percursos exigiu trocar de aba administrativa. Na arbitragem, o teste dirigido exige esperar a resposta do jogador. O resumo de custos e desfechos ocupa espaço adicional, em especial no celular. O ensaio não mede hesitação nem tempo humano.

## Evidências e limites

- **Interface simulada.** Chromium 133 e Playwright com pedidos interceptados. A U08 passou em 27 verificações por tamanho, incluindo dupla submissão, atualização durante a escrita, alvo preparado, autorização, prévia de dano, correção de condição e incrementos. Repetição na página publicada com os mesmos resultados. Em ensaio local adicional a 1366 × 768, a rede foi desligada antes do envio simulado e reativada após o erro. A descrição permaneceu e o reenvio concluiu o percurso uma vez. As páginas de 43–45, 49-B e U02–U07 também passaram nas três dimensões.
- **Supabase conectado.** [Migração](../../supabase/migrations/20261230225551_rpg9_u08_arbitragem.sql) e [ensaio da barricada](../../supabase/tests/rpg9_u08.sql). Chamadas SQL às funções da aplicação no Laboratório, com identidades de teste alternadas e reversão da transação. Verificados autoria, acesso negado ao jogador, automação máxima, teste dirigido, cobrança única, restrição no alvo incorreto, prévia invalidada, transferência, reenvio, vínculo, leitura do estado, FV/FM/FE/PA e remoção direta. Regressões SQL 43–45 e U04. Na 44, conferido também o vínculo do grupo de dano à mensagem nos três níveis.
- **Concorrência.** Duas conexões simultâneas no [ensaio da Etapa 44](../../supabase/tests/rpg9_44_concorrencia.sql) disputaram a intervenção. Uma obteve exclusividade e a outra atingiu o limite de espera de 500 ms. O reenvio e a mudança entre prévia e confirmação da U08 foram exercitados separadamente.
- **Publicação.** [Implantação do Pages](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/52858596448) concluída. Os 19 arquivos da implementação conferem byte a byte com a main, incluindo a página da mesa e os módulos versionados.
- **Pendências.** Partida com navegadores autenticados simultaneamente, queda e retorno da conexão durante a arbitragem, disputa simultânea da mesma transferência, toque em aparelho físico, dados físicos em partida e avaliação do proprietário. A leitura de estado após uma operação não comprova reconexão. Sem aprovação registrada.
