# RPG 9 — Controle de progresso

Atualização inicial: 02/12/2026. Fonte do escopo: [Plano diretor](PLANO_DIRETOR_RPG9.md).

Revisão documental de 11/12/2026: o plano passa a ter 51 etapas, mantendo 01–49 e as 14 fases. A nova Etapa 50 é dedicada à documentação enciclopédica para mestres e IAs; a antiga Etapa 50 (consolidação e lançamento) passa a ser a Etapa 51. Ambas recomendam Astra Extra High. Os registros históricos das revisões anteriores conservam a numeração original. Nenhuma implementação ou teste funcional decorre desta revisão.

Revisão documental de 12/12/2026: GPT-6.3 Astra passa a ser a recomendação para as etapas Astra, com o esforço já definido. As etapas Sol seguem a tabela do [AGENTS.md](../AGENTS.md#modelos-recomendados). Os estados das etapas seguem conforme os registros abaixo.

Estados permitidos: **Planejada**, **Em desenvolvimento**, **Implementada** (código incorporado), **Em validação** (testes práticos pendentes), **Aprovada** (aprovação explícita do proprietário). Registrar bloqueios e trabalho parcial nas notas, sem declarar aprovação por inferência.

Etapa 00: documentação preparada para incorporação à main; nenhuma modificação funcional. Após merge, a documentação é considerada incorporada. Aprovação do proprietário ainda não registrada.

Revisão 00-A (fora das 50 etapas): dX com X=20, por decisão explícita do proprietário. Motor e interface em validação; migração aplicada 20261202101007; faixas verificadas por enumeração e 2.000 rolagens verificadas na migração. Teste prático na mesa pendente. Não inclui revisão de evolução de atributos, PA ou requisitos de nível.

Revisão 00-B (fora das 50 etapas): PE progressivos e nível mínimo das cartas não básicas, NPCs isentos. Em validação; migração 20261202101716 aplicada. Testes SQL de custo, crédito, saldo insuficiente, não duplicação após perda/recuperação de nível, bloqueio de jogador e isenção de NPC executados com reversão das alterações de teste. As 20 cartas existentes continuam nível 1. Teste prático pelo navegador pendente; não encerra etapas 09, 32 ou 33.

Revisão 00-C (fora das 50 etapas): ganho variável de PE, padrão máximo entre 2 e piso(nível/2), configurável pelo mestre (fixo ou proporcional). Migração 20261202113034 aplicada; saldos históricos preservados. Verificados cálculo acumulado, saltos de nível, não duplicação ao recuperar níveis, ganho fixo e rejeição de divisor zero em testes SQL revertidos. Interface e exportação de fichas ajustadas; teste prático pelo navegador pendente. Não encerra a etapa 33.

Revisão 00-D (documental; plano v1.1, 02/12/2026): antecipadas cartas estruturais (raça e arquétipo), Guerreiro piloto e teste de habilidade com PA para a primeira entrega, 01-A. O escopo original de maldições permanece em 01-B. Autossuficiência das cartas, visibilidade autorizada, liberdade de ação sem carta e manual conciso incorporados aos critérios. Mantidas as 50 etapas, 14 fases e registros anteriores. Nenhuma implementação de 01-A ou 01-B foi executada nesta revisão; próximo passo: 01-A, criação e validação em sala de teste. As revisões 00-A/00-B/00-C continuam em validação.

### Revisão 00-E · Dado único configurável e notação · Em validação — 10/12/2026

Em **Controle da mesa → Dado fundamental**, o mestre pode salvar de 3 a 9.999 faces por mesa. A prévia apresenta intervalos, contagens e probabilidades. Para d7, I é 1–2, II é 3–5 e III é 6–7. Os limites acumulados de 30% e 70% arredondam ao inteiro mais próximo, com empates para cima.

Migração `20261210222500_rpg9_dado_configuravel.sql` aplicada no Supabase. Ações e testes registram o dado no início, inclusive para aparo, esquiva e resistências derivadas. As cartas e a impressão usam `1d` e `1d*`. O chat registra dado efetivo, valor natural e conversão por faixa quando aplicável.

A mesma **Espada de teste 00-E** usou d7, d10 e d20 na cena encerrada **Revisão 00-E · Dado único**. O chat principal do **Laboratório de Testes** contém o resumo. Com sementes de teste, as rolagens alcançaram os máximos naturais. Passaram as fronteiras das faixas, entradas inválidas, permissões com a conta convidada, isolamento entre mesas, nova leitura do estado após salvar, continuidade do aparo, defesa direta, testes e resistências, e dez suítes de regressão (01-A, 01-B, PA e 02 a 08). Recuperação de condições e Oficina também passaram em d7. O Laboratório foi restaurado ao d20. [Teste reproduzível](../supabase/tests/rpg9_00e_laboratorio.sql).

A lógica da prévia e o envio do campo foram exercitados com controles simulados. A recarga em navegador autenticado e a aprovação do proprietário estão pendentes.

### 01-A · Aprovada — 02/12/2026

Na sala **Laboratório 01-A · Guerreiro piloto**, a conta administradora é mestre. Há duas fichas independentes, **Guerreiro piloto** e **Guerreiro reserva**, e um **Alvo de treino** visível aos jogadores. O arquétipo experimental concede Firmeza (+1 D efetivo) e Golpe treinado. A raça Humano exemplifica um vínculo sem modificadores. A criação de novas campanhas continua sem esses dados experimentais.

**Como jogar.** Em **Fichas**, abra **Guerreiro piloto → Ver ficha → Cartas estruturais**. Escolha **Alvo de treino** e clique em **Usar Golpe treinado**. O mestre rola a defesa do NPC e, se o golpe acertar, confirma a perda de FV em **Resultados das cartas**. A primeira ação da categoria custa 1 PA, a segunda custa 2 PA. Avançar o turno repõe o saldo. Em **Fichas → Cartas estruturais**, o mestre cadastra modelos, passivos e habilidades. Em **Alterar vínculos estruturais**, escolhe os modelos para cada ficha. Para testar com outra conta, o jogador entra por convite e cria e confirma sua ficha; o mestre lhe atribui Humano e Guerreiro. Para testar a independência de duas fichas, use **Criar NPC a partir desta ficha**.

**Evidências.** As RPCs da plataforma foram exercitadas com identidades de mestre e jogador. A suíte reversível cobre a privacidade das fichas, vínculo exclusivo do mestre, tentativa fora de vez, repetição, nível 1, Firmeza sem duplicação, remoção, ausência das zonas de inventário, integridade da Mão, PA e custo em FM, modo narrativo, uso de carta comum e isolamento de GURPS e genérico. Em uma jogada mantida no histórico, duas submissões concorrentes da mesma revisão produziram um débito de 1 PA e um único ataque. Acerto 21 contra defesa 20, dano de 3 FV confirmado. O alvo recuperou os 3 FV e o turno avançou.

**Interface.** Chromium a 390 e 1280 px, com o estado da sala real, exercitou a navegação da ficha, as regras, a seleção de alvo, o botão de uso, o bloqueio de repetição e a edição da habilidade. O pedido gerado pelo botão foi enviado ao Supabase. A criação da segunda sessão pelo navegador de teste falhou ao iniciar o cadastro. O proprietário testou na plataforma o Golpe treinado como mestre, o débito de PA e os resultados de defesa e acerto. Em 02/12/2026, após testar também com uma segunda conta, o proprietário confirmou a conclusão e aprovou a 01-A. [Teste SQL reproduzível](../supabase/tests/rpg9_01a.sql).

### 01-B · Em validação — 02/12/2026

Entrega registrada na [branch rpg9-etapa-01b](https://github.com/ProfAllanIFBA/rpg-online/tree/rpg9-etapa-01b). A migração `20261203022855_rpg9_vinculos_obrigatorios.sql` foi aplicada no Supabase. A configuração acompanha a carta comum e o vínculo ativo pertence a um exemplar na ficha. Ao liberar, o mestre suspende a reativação automática naquele exemplar enquanto ele estiver na ficha. Pode vinculá-lo novamente por ordem direta. Uma transferência posterior volta a avaliar o gatilho de recebimento na ficha de destino. A Mão, os espaços de equipamento, o nível, PA, reservas e cargas seguem as regras da carta. Enquanto o vínculo está ativo, a carta permanece na ficha mesmo se seu uso normalmente a mandaria ao Monte ou ao Descarte. O efeito de equipamento continua a depender de ela estar equipada.

**Como reproduzir na plataforma**

1. Em **Salas**, abra **Laboratório 01-B · Maldições**. Entre em **Fichas → Portador de teste → Ver ficha**. As quatro **Espadas amaldiçoadas**, a **Espada comum de treino** e o **Anel da Desconfiança** estão liberados para essa ficha. Use **Receber no Monte** e **Preparar**. Quando a mesa estiver usando trocas por turno, avance o turno após preparar. Use uma espada por vez para conservar PA e espaço na Mão.
2. Teste a espada **Ao receber** imediatamente no Monte. Na **Ao equipar**, confira que o aviso aparece ao clicar em **Equipar**. Na **Ao usar**, equipe a espada e use **Usar carta** com o Portador no menu de dados. Confira o débito de 1 PA e o aviso ao voltar à ficha. Na **Ordem do mestre**, clique em **Vincular por ordem do mestre** na linha da carta possuída.
3. Com o vínculo ativo na Mão, tente **Desequipar**, **Guardar** e **Descartar**. **Transferir** fica indisponível ao mestre. Recarregue a página e abra a ficha novamente. O mestre pode clicar em **Liberar vínculo** e testar os mesmos controles conforme as permissões normais.
4. Equipe o **Anel da Desconfiança** no Portador. O ajuste de −1 C começa ao equipar e termina ao desequipar após a liberação. A **Reserva de teste** já tem outro anel vinculado para verificar que liberar um exemplar não libera o outro. A **Espada comum de treino** pode ser usada e movida normalmente.
5. Para repetir com uma segunda conta, entre com o convite do laboratório, crie e confirme sua ficha. Na conta do mestre, abra **Cartas → nome da espada → Acesso por ficha** e libere a carta para essa ficha. Na conta do jogador, receba, prepare e ative a espada. Reabra após recarregar, confira o indicador e os controles indisponíveis e peça ao mestre para liberar aquele exemplar. O jogador deve voltar a desequipar, guardar ou descartar se as regras de turno permitirem. A transferência continua reservada ao mestre.

**Testes executados.** [Suíte 01-B](../supabase/tests/rpg9_01b.sql) no Supabase, com reversão das alterações: quatro ativações, quatro bloqueios por RPC, recusa de liberação e transferência pelo jogador, proteção contra importação e revogação de acesso, liberação individual, transferências normais, custos de PA, FM e carga, custo da Mão, uso da espada comum e efeito de −1 C do anel. A leitura em outra transação confirmou o anel ativo da Reserva. A [suíte 01-A](../supabase/tests/rpg9_01a.sql) passou novamente, incluindo Golpe treinado, Firmeza e isolamento de GURPS e genérico. A interface foi exercitada em Chromium a 390 e 1280 px com estados retornados pelo Supabase, incluindo recarga, diferença entre papéis, controles da carta comum, cadastro e solicitação de liberação. A ficha reaproveita a sincronização existente. O indicador é retornado no estoque já autorizado da ficha, sem consulta adicional.

**Pendente.** Repetir o roteiro com duas sessões autenticadas na plataforma e registrar a aprovação do proprietário. [Cadastro reproduzível do laboratório](../supabase/tests/rpg9_01b_laboratorio.sql).

### Ajuste de PA nas cartas de combate — 03/12/2026

A migração `20261203131049_rpg9_cartas_de_combate_progressivas.sql` foi aplicada no Supabase. As cinco espadas do laboratório 01-B antes configuradas com ataque de custo fixo agora seguem a progressão da categoria. As três cópias do Escudo de ferro e as três da Espada de ronda compartilham a progressão de Defesa. Usar essas defesas com base de 0 PA no mesmo turno custa 0, 1, 2, 4… PA, inclusive ao trocar de equipamento. A rolagem de defesa sem carta continua com o atributo definido para o ataque e fica fora dessa contagem. A opção de custo fixo permanece disponível para configurar outras cartas e ações.

**Validação.** [Suíte de PA em combate](../supabase/tests/rpg9_pa_cartas_combate.sql) executada e revertida no Supabase. Confirmou a progressão ao alternar duas espadas no ataque, a combinação de bloqueio e aparo, a recusa da defesa de 8 PA sem saldo, a defesa direta com A sem débito e o reset ao avançar o turno. As suítes 01-A e 01-B também passaram. A prévia de custos foi verificada em JavaScript. Para repetir na plataforma, coloque dois ataques contra o mesmo personagem no mesmo turno. Use Escudo de ferro e Espada de ronda equipados na primeira e na segunda defesa. Compare 0 PA e 1 PA e escolha **Rolar** para verificar a alternativa sem carta. Teste prático com duas contas permanece pendente.

**Limites escritos nas cartas.** Para usos especiais, o texto deve dizer qual é a condição de repetição. Exemplos de formulação são `(1*) — uma vez por cena` para uma ação social e `(1*) — uma vez por pessoa atendida por dia` para Primeiros Socorros. O limite por cena já pode ser configurado. A Etapa 07 valida o limite por pessoa e dia no relógio narrativo.

### Laboratório de Testes

**Laboratório de Testes**, antigo **Laboratório 02 · Espada piloto**, é a sala padrão para os próximos pilotos manuais. Reaproveite a conta convidada e sua ficha confirmada. Cadastre NPCs e cartas novos nessa mesma sala.

### 02 · Dano e consequências independentes · Aprovada — 03/12/2026

A confirmação do mestre resolve o uso da carta e abre uma resistência para cada consequência e cada alvo exposto. O dano usa a potência e a proteção da resolução original. A resistência decide apenas seu próprio desfecho. O custo de PA pertence ao uso da carta. O mestre configura a mesma regra em cartas comuns e habilidades estruturais pelo botão **Adicionar consequência independente**. Pode atingir quem usou a carta, os alvos atingidos ou fichas que ele selecionar ao confirmar. Cada efeito admite ajustes imediatos, por turno ou enquanto ativo, duração e visibilidade. A ficha e a carta impressa exibem as regras. A migração `20261203142610_rpg9_consequencias_independentes.sql` foi aplicada no Supabase. As cartas anteriores continuam usando sua configuração.

**Teste rápido como mestre**

1. Entre em **Salas → Laboratório de Testes → Usar carta**. Escolha **Espadachim**, marque **Espada do torpor** e selecione **Alvo de treino** com defesa **A**. A espada já está equipada. Confirme o envio ao chat.
2. Em **Defesas pendentes**, escolha **Confirmar acerto sem defesa** para ir direto à resistência. Para jogar a defesa, use **Defender → Rolar → Confirmar defesa**. Uma defesa que iguale ou supere o ataque encerra o golpe.
3. Em **Resultados das cartas → Resolver**, clique em **Aplicar aos alvos**. Confira o dano de 1, 2 ou 3 FV. No chat, clique em **Realizar teste**. Com `1dX + V ≥ 12`, o alvo conserva apenas o dano. Na falha, recebe também **Torpor**, −1 A por dois turnos. Avance o turno para recuperar PA antes de repetir.

**Executado.** A [suíte 02](../supabase/tests/rpg9_02.sql) exerceu as RPCs do laboratório com reversão dos testes. Cobriu defesa bem-sucedida, acerto seguido de sucesso ou falha na resistência, duração do Torpor, PA, recusa a um observador e repetição do uso, da confirmação e da resistência. Uma habilidade estrutural temporária atingiu o usuário com um efeito direto e abriu uma resistência em outro alvo, com duração e efeito de sucesso diferentes. Um alvo inválido reverteu a confirmação inteira. Passaram também o dX avulso e as suítes 01-A, 01-B e PA em combate.

**Recarga e concorrência.** Em Chromium a 390 e 1280 px, os componentes de jogo usaram o estado real do laboratório. Os pedidos produzidos pelos botões foram enviados à RPC no contexto de mestre por uma ponte de teste. A página foi recarregada com nova leitura do banco entre uso, defesa, confirmação e resistência. Duas chamadas simultâneas de confirmação e duas de resistência deixaram um uso de 1 PA, um dano de 3 FV e um único teste. Nesse golpe o alvo resistiu. O laboratório ficou no turno 2 com 2 PA para o espadachim. [Cadastro do laboratório](../supabase/tests/rpg9_02_laboratorio.sql).

**Aprovação.** Em 03/12/2026, o proprietário informou que testou a espada piloto na plataforma e aprovou a Etapa 02. O teste também pode ser repetido com a conta já cadastrada no laboratório anterior. Use **Laboratório 01-B · Maldições → Jogadas → Usar carta**, com **Personagem Etapa 02** empunhando a **Espada do torpor**. A Resistência Avulsa com revisão no chat, a ficha pelo avatar e o atalho de repetir ações continuam nas etapas 12, 13 e 17.

### 03 · Gatilhos automáticos — Em validação — 03/12/2026

O mestre configura **Gatilhos automáticos** no cadastro da carta comum, da habilidade, da raça ou do arquétipo. O mesmo motor atende equipar e desequipar, vincular e desvincular o modelo, usar, acertar, errar, defender com sucesso, receber dano, avançar turno e obter uma face natural no dX. A regra indica a própria carta ou o portador e aplica o efeito ao portador ou ao oponente quando este existe. Cada dado usa a face original antes de somar ajustes. “Máximo” acompanha o número de faces da rolagem.

O ataque dirigido que a defesa evita produz o erro do atacante e a defesa bem-sucedida do alvo. O acerto produz seu gatilho na confirmação pelo mestre. Dano recebido exige dano positivo depois da proteção. Uma nova ativação da mesma regra renova o efeito contínuo no mesmo alvo. O efeito contínuo de equipar ou vincular termina quando o vínculo correspondente acaba. A mesma ocorrência tem uma identidade estável, e aplicar o efeito termina o processamento. O motor usa as transações e a sincronização da mesa, com consultas às cartas configuradas e uma gravação do efeito apenas quando a regra se aplica. A emissão de gatilhos é interna ao servidor.

**Teste rápido.** Na mesa principal de **Laboratório de Testes**, entre como mestre e abra **Jogadas → Usar carta**. Escolha **Espadachim**, marque **Espada do torpor**, selecione **Personagem Etapa 03** em **Alvo do ataque** e envie ao chat. Em **Defesas pendentes → Defender**, selecione **Escudo de revide** e confirme. Se a defesa empatar ou superar o ataque, o chat mostra **Defendeu · Desequilibrado (E…)** e a ficha do Espadachim recebe −1 A por um turno. Se o golpe passar, o mestre continua com a confirmação da espada. Avance o turno para repor os PA e repetir. A sala estava sem ficha de jogador e sem convidado no cadastro do piloto. Os dois NPCs já estão equipados.

**Executado.** A suíte 03 passou no Supabase com reversão, incluindo os onze eventos, as duas origens de carta, recusa ao observador, confirmação repetida, defesa sem carta, renovação e retirada de passivos, absorção integral, isolamento de cena e ajuste imediato de FV sem recursão. O dX avulso foi exercitado com e sem ficha, e o natural também em teste direcionado e disputa com NPC. Em duas requisições concorrentes para a mesma defesa, o banco registrou um aparo, um uso da categoria, uma mensagem e um efeito no atacante. Os dados temporários desse ensaio foram removidos. O editor, a recarga e a seleção do escudo passaram em Chromium a 390 e 1280 px com estado retornado pelo Supabase. As suítes 01-A, 01-B, 02 e PA em combate passaram. O seletor da suíte 01-B foi delimitado às cinco espadas originais porque o prefixo passou a incluir também a Espada do torpor.

**Pendente.** Teste manual do proprietário na plataforma e aprovação da 03. A validação manual da 01-B continua aberta. A 02 está aprovada.

[Implementação](https://github.com/ProfAllanIFBA/rpg-online/tree/rpg9-etapa-03) · [Migração aplicada](../supabase/migrations/20261203151027_rpg9_gatilhos_automaticos.sql) · [Suíte 03](../supabase/tests/rpg9_03.sql) · [Cadastro do piloto](../supabase/tests/rpg9_03_laboratorio.sql)

### 04 · Condições restritivas — Aprovada — 03/12/2026

O mestre configura restrições em **Turnos → Adicionar efeito** ou nos efeitos de **Consequências independentes** e **Gatilhos automáticos** ao editar uma carta ou habilidade. Uma condição pode atingir cartas específicas, categorias, uso de carta, reação, defesa, teste, movimento voluntário e recuperação de FV, FM e FE. O ajuste de PA é somado enquanto o efeito estiver ativo e entra no saldo disponível junto dos PA reservados por proteções. A duração e o encerramento seguem o ciclo de vida dos efeitos. Vínculos estruturais permanecem na ficha.

A ficha explica cada bloqueio. Em **Condições restritivas → Autorizar uma exceção**, o mestre libera uma execução da ação ou carta escolhida para o personagem naquele turno e cena. A autorização cobre os efeitos que bloqueavam a ação naquele momento. O servidor consome a autorização junto com a ação e conserva os custos e as demais validações da mesa. Para recuperação, a exceção vale no **Registrar descanso**. O mestre ainda pode arbitrar manualmente pela edição da ficha. O dX avulso continua disponível conforme as permissões da mesa.

**Teste rápido no Laboratório de Testes**

Para testar como jogador, use a conta convidada e a ficha já confirmada no Laboratório de Testes. As ações Centelha de treino e Postura de treino também estão disponíveis nessa ficha. No Supabase, a mesma conta usou as duas ações em um teste revertido.

1. Em **Turnos → Adicionar efeito**, escolha **Silêncio**, marque **Personagem Etapa 04** e aplique. Em **Jogadas → Usar carta**, a **Centelha de treino** deve indicar o bloqueio. Na ficha do NPC, **Cartas estruturais → Postura de treino** continua utilizável.
2. Na ficha, abra **Autorizar uma exceção** e selecione a Centelha. Use-a em **Jogadas**. Confira que o bloqueio retorna após o uso. Encerre o Silêncio e avance o turno para repor PA.
3. Aplique o modelo **Paralisia** ao mesmo NPC com duração de um turno. O pino do NPC no mapa fica imóvel e a Postura de treino continua visível com o motivo do bloqueio. Avance o turno e confirme que ambos voltam a funcionar.
4. Para verificar as opções adicionais, configure **Ajuste de PA** ou **Bloquear recuperação de FV, FM e FE** no efeito. **Registrar descanso** informa o motivo da recusa enquanto durar o bloqueio. O NPC começa sem condições ativas.

**Executado.** A suíte 04 passou com reversão no Supabase. Verificou Silêncio seletivo, bloqueio por carta, preservação do vínculo estrutural, movimento, defesa, PA positivo e negativo, dX avulso, recuperação imediata e por turno, dano, expiração, recusa de concessão pelo jogador, uso único da exceção, preservação da autorização quando falta PA e integração com as etapas 02 e 03. As suítes 01-A, 01-B, 02, 03 e PA em combate passaram na validação da migração. Os módulos JavaScript carregaram, e os cálculos, descrições e motivos foram testados no Node. O proprietário aprovou a etapa em 03/12/2026, após conferência do fluxo de defesa bloqueada. Com **Defender** marcado em **Ações bloqueadas**, o diálogo de defesa do jogador ofereceu **Receber sem defesa**.

[Migração aplicada](../supabase/migrations/20261203173152_rpg9_condicoes_restritivas.sql) · [Suíte 04](../supabase/tests/rpg9_04.sql) · [Cadastro do piloto](../supabase/tests/rpg9_04_laboratorio.sql)

### 05 · Recuperação e encerramento de condições — Aprovada — 03/12/2026

O mestre configura atributo, ND, custo em PA e limite em **Turnos → Adicionar efeito → Restrições da condição → Recuperação da condição**. Também pode ajustar a regra com **Editar condição**. A ficha mostra a fórmula, o custo e as tentativas usadas. O servidor aplica o dX da mesa, o atributo atual, os ajustes efetivos e o redutor de Forças. Cada tentativa aceita cobra PA e conta para aquele alvo enquanto aquela aplicação durar. O sucesso encerra a condição no alvo escolhido e recalcula seus bloqueios. A falha mantém a condição ativa. A contagem pausada suspende o gasto de PA. O limite de tentativas por aplicação continua valendo.

O mestre pode habilitar a ajuda de um aliado e definir o custo no ajudante. Jogadores usam a própria ficha para ajudar alvos de uma condição pública visível na cena. Cartas comuns e habilidades estruturais podem configurar **Remover uma condição compatível** em um desfecho. A regra compara o tipo cadastrado e encerra a condição ativa compatível mais antiga em cada alvo resolvido. O custo da carta é cobrado no uso. O mestre pode encerrar todos os alvos de um efeito por **Encerrar efeito**. O histórico no chat registra os resultados.

**Teste no Laboratório de Testes**

1. Abra **Fichas → Personagem Etapa 05 → Ver ficha → Escapar de condições**. A Imobilização piloto já está ativa no NPC e bloqueia o movimento. A regra inicial é **F contra ND 11, 1 PA e duas tentativas**. Em **Turnos**, use **Editar condição** para mudar a ND. A aplicação também está disponível como modelo **Imobilização** em **Adicionar efeito**.
2. Para reproduzir o sucesso com o NPC nas condições iniciais, defina **ND 1** e clique em **Tentar escapar por conta própria**. Confira o débito de 1 PA, a saída da condição na ficha, o movimento liberado e o resultado no chat. Para testar como jogador, aplique o modelo à ficha **Allan1** e use a conta convidada existente.
3. Para reproduzir a falha, aplique uma nova Imobilização com **ND 9.999** e limite de **uma tentativa**. Confira que o movimento segue bloqueado e a ficha mostra o limite atingido. Para testar PA insuficiente no NPC, recupere seus 2 PA ao avançar o turno e aplique uma nova condição com ND 9.999 e limite de **três tentativas**. Após duas falhas, o botão fica indisponível por falta de PA. Uma nova aplicação cria seu próprio contador.
4. Em **Turnos e efeitos**, clique em **Ajudar [nome]** numa Imobilização pública e escolha quem gasta 1 PA para ajudar. Para testar a carta, use **Soltar amarras** na ficha de **Allan1** ou do NPC, selecione um alvo distinto ou o próprio usuário conforme a jogada e confirme em **Resultados das cartas → Resolver**. Confira a remoção do tipo `imobilizacao` e a manutenção de outras condições. Reaplique o modelo e use **Turnos → Encerrar efeito** para verificar a intervenção do mestre.

**Evidências.** A suíte 05 no Supabase exercitou mestre e convidado, sucesso e falha, escopo por alvo, permissão de ficha, cena divergente, bloqueio de teste por outra condição, limite, PA insuficiente, pedido desatualizado, ajuda permitida e recusada, sigilo, remoção por carta, encerramento manual, contagem pausada e dX avulso. As suítes 01-A, 01-B, 02, 03, 04 e PA em combate também passaram. Um ensaio com duas requisições simultâneas no Laboratório registrou uma tentativa, um débito de 1 PA e uma mensagem. O saldo inicial do NPC foi restaurado, a condição do ensaio foi encerrada e a Imobilização piloto segue disponível. Os demais ensaios SQL foram revertidos. Chromium a 390 e 1280 px verificou os controles de escape, ajuda, edição do modelo e remoção com estado simulado.

**Aprovação.** Em 03/12/2026, o proprietário confirmou a conclusão da Etapa 05 e indicou a continuidade na Etapa 06. Os ajustes de consulta de cartas e condições na cena ficaram planejados nas etapas 12, 13 e 15.

#### Complemento da Etapa 05 · Ajuda externa e recuperação por turnos

- Como mestre, abra **Turnos e efeitos → Editar condição → Recuperação da condição**. Em **Custo em PA para um aliado encerrar a condição**, use 0 para ajuda gratuita ou deixe vazio para desativar toda a ajuda. Desmarque **Ajuda automática, sem teste** para configurar o atributo de quem ajuda e a ND externa. Em branco, a ND externa usa a ND do escape. Sem teste de escape, informe uma ND externa.
- Configure **Turnos até encerrar a condição após a ajuda**. Use 0 para liberação imediata. Com contagem ativa e valor maior que zero, uma ajuda bem-sucedida agenda o vencimento do alvo, antecipando-o se a condição durar mais. A duração própria do efeito continua configurável em **Adicionar efeito → Duração a partir da ativação → Unidade da duração: Turnos**. Para manter o ajudante parado durante uma ação demorada, o mestre pode aplicar a ele um efeito temporário de movimento. A latência de ativação do motor de efeitos segue na Etapa 07.
- No Laboratório, aplique uma Imobilização pública ao NPC da Etapa 05 e use **Cena → Cartas e condições em jogo → Imobilização → Ajudar Personagem Etapa 05** na conta de Allan1. O diálogo informa quem ajuda e quem recebe a ajuda. Para a tentativa da própria ficha, use **Tentar escapar por conta própria**. Deixe **Tipo para cartas de remoção (opcional)** em branco se o efeito não precisar de remoção por carta.
- Com a ajuda custando 1 PA e Allan1 sem PA disponíveis, abra a Imobilização. **Ajudar [nome]** aparece desativado e informa o custo e o saldo. Ao recuperar 1 PA disponível, reabra o efeito e confira a habilitação do botão. O Chromium a 390 e 1280 px verificou esse comportamento, incluindo PA reservado, ajuda gratuita e fichas com saldos diferentes para o mestre.
- Compare ajuda automática com ajuda por teste em atributo diferente do escape. Para ensaios determinísticos, use ND 9.999 para falhar e ND 1 com atributo efetivo não negativo para passar. Com atraso de 2 turnos, confira o bloqueio após o primeiro avanço e a liberação no segundo. Se houver dois alvos, só a recuperação do escolhido deve ser agendada.
- A suíte SQL 05 passou com mestre e convidado, ajuda direta legada, falha com ND própria, sucesso com ND herdada e outro atributo, débito e reenvio, tentativa repetida com recuperação agendada, isolamento do segundo alvo e duração independente da ajuda. As jogadas da suíte foram revertidas. O proprietário confirmou o funcionamento do complemento e pediu ajustes nos textos. O Chromium a 390 e 1280 px verificou os rótulos e o diálogo com estado simulado. O histórico registra **Escape próprio** ou **Ajuda de aliado**.

[Migração aplicada](../supabase/migrations/20261203212511_rpg9_recuperacao_condicoes.sql) · [Suíte 05](../supabase/tests/rpg9_05.sql) · [Cadastro do piloto](../supabase/tests/rpg9_05_laboratorio.sql)

### 06 · Tipos de dano, imunidades e vulnerabilidades — Em validação — 03/12/2026

Etiquetas configuráveis identificam o dano, cada teste de resistência e cada efeito. A carta comum e a habilidade estrutural usam as mesmas regras. Em **Cartas estruturais**, o mestre edita as afinidades de raças e arquétipos vinculados. Em **Fichas → Editar ficha**, configura afinidades próprias de NPCs e criaturas. Em **Cartas → Editar carta e acesso**, configura as afinidades de equipamentos e suas etiquetas de uso. As afinidades do equipamento valem enquanto estiver equipado e pronto. As consultas usam as permissões da ficha, da carta e da condição. O histórico informa o resultado, sem identificar a fonte de afinidades privadas.

**Ordem de cálculo.** No momento da confirmação, cada alvo que recebe dano é calculado em separado.

1. Determine o dano bruto pela rolagem ou pelo valor informado pelo mestre. Dano bruto zero fica em zero.
2. Se houver imunidade a alguma etiqueta do dano, o dano fica em zero e a proteção não gasta Estrutura.
3. Some as reduções das etiquetas correspondentes e subtraia do dano até o mínimo de zero. Some então as amplificações em pontos. Uma amplificação pode voltar a elevar o valor depois da redução.
4. Se houver um só alvo, dano à FV e uma proteção selecionada, a Estrutura disponível absorve o dano restante até se esgotar. A reserva recebe apenas o excedente. A redução passiva do equipamento vale mesmo quando o mestre não usa sua Estrutura.

Cada etiqueta entra uma vez por fonte. As fontes válidas acumulam valores, e uma única imunidade ou proteção correspondente basta para impedir o dano ou o efeito respectivo. No instante em que a resistência é rolada, some os ajustes de tipo, positivos ou negativos, ao dX, atributo e demais termos do teste. Cada desfecho usa suas próprias etiquetas. Um acerto que resulte em zero dano ainda pode liberar resistência ou aplicar um efeito independente. Se o efeito for impedido, o dano e os outros desfechos continuam sendo resolvidos. A etiqueta usada aqui e o tipo opcional para **remover** condições são campos separados. O mestre mantém a opção de ignorar a proteção ao adicionar manualmente um efeito.

**Teste no Laboratório de Testes**

1. Entre com a conta convidada **Allan1**. Abra **Fichas → Allan1 → Ver ficha** e receba e prepare uma carta piloto por vez. Se a Mão estiver cheia, guarde uma carta. Quando houver preparo por turno, aguarde o mestre avançar. No menu de dados, use **Usar carta**. Em **Resultados das cartas → Resolver**, o mestre escolhe os alvos. O uso custa 1 PA em turnos.
2. Use **Chama de prova** no **Personagem Etapa 06**. Com a **Placa de prova** selecionada, confira que os 4 de fogo viram 0 e que a Estrutura fica em 2. A **Marca de fuligem** aparece por um turno. Compare com o **Alvo de treino**, que recebe os 4 de fogo.
3. Use **Estilhaço de gelo** no **Personagem Etapa 06**. O dano passa de 4 para 6, com −1 da Placa e +3 da vulnerabilidade. Selecione a Placa para absorver 2 e aplicar 4 FV. No chat do mestre, role a resistência do NPC e confira **+3 de resistência por tipo**. Uma falha acrescenta **Geada**, com −1 A por um turno. Se repetir o ensaio, o mestre pode repor a Estrutura e a FV pelos controles da ficha.
4. Use **Névoa imobilizante de prova**. Marque o **Personagem Etapa 06** e o **Alvo de treino** na mesma confirmação. Apenas o Alvo de treino recebe a condição. Em **Turnos → Adicionar efeito**, o mestre também pode marcar **Aplicar mesmo com proteção contra estas etiquetas** para arbitrar uma exceção manual.
5. Confira as afinidades próprias na ficha do NPC, as da Placa na ficha e na carta e as etiquetas nos detalhes das três magias. Antes de um equipamento ser revelado, confira que o jogador não consulta as afinidades privadas do NPC. A mesma confirmação reenviada deve manter o resultado único.

**Evidências.** A suíte SQL 06 exercitou mestre e convidado, acesso às fichas e cartas, recusa de autoatribuição de imunidade e de confirmação pelo jogador, imunidade, amplificação, redução, Estrutura, PA, resolução por alvo, bônus e redutor de resistência, proteção contra condições, aplicação manual, habilidade estrutural, dX avulso e repetição de confirmação e de teste. As suítes 01-A, 01-B, PA em combate, 02, 03, 04 e 05 também passaram, incluindo carta sem etiquetas, defesa e isolamento entre RPG 9, genérico e GURPS. As suítes SQL reverteram as jogadas. Duas confirmações simultâneas no Laboratório produziram 4 FV de dano, consumiram 2 de Estrutura e geraram uma única mensagem. FV e Estrutura do piloto foram restauradas. O Chromium a 390 e 1280 px verificou os editores, detalhes e visual de impressão das cartas e a seleção de proteção no diálogo, com dados simulados.

**Pendente.** Validação pelo proprietário no Laboratório com as sessões autenticadas de mestre e convidado.

[Migração aplicada](../supabase/migrations/20261204021205_rpg9_afinidades_dano_efeitos.sql) · [Suíte 06](../supabase/tests/rpg9_06.sql) · [Cadastro do piloto](../supabase/tests/rpg9_06_laboratorio.sql)

### 07 · Relógio narrativo — Em validação — 03/12/2026

Em **Turnos e efeitos**, o mestre pode avançar minutos, horas e dias de jogo. O relógio começa no Dia 1 às 00:00 e é compartilhado pelas cenas da sala. Os turnos conservam o contador de cada cena. No mesmo marco narrativo, os efeitos vencem e as cartas recarregam antes das novas ativações. A recarga horária usa 60 minutos desde o uso. A recarga diária libera na virada do dia. Em Primeiros Socorros, a pessoa é escolhida ao usar a carta e continua sendo o alvo na confirmação. O limite é compartilhado por quem usa a carta naquela pessoa. Os custos são lançados ao usar a carta, como nas demais ações.

Em **Adicionar efeito** e nos editores das cartas, **Ativar após** e **Duração a partir da ativação** têm unidades próprias. Um efeito pendente só produz ajustes, restrições ou dano ao ativar. O Veneno de treino permite ver a ordem em turnos: no segundo avanço começam a valer o modificador e a restrição. Os ajustes periódicos ocorrem nos três avanços seguintes, com o último ajuste na transição que encerra o efeito. **Ativar agora** inicia a duração no marco atual e **Cancelar efeito** encerra o agendamento. A agenda fica no contexto em que foi criada e os efeitos pendentes são encerrados com a cena. O dano calculado na confirmação usa as proteções da ação original, e as proteções contra condições pendentes são verificadas na ativação.

**Teste no Laboratório de Testes**

1. O chat principal traz o resumo. Em **Cena**, consulte o histórico de **Etapa 07 · Relógio narrativo** para ver os avanços do **Veneno de treino** e de **Pulso retardado**, a habilidade do **Observador do tempo**. Ambos ativaram no segundo avanço e encerraram no quinto. Veneno de treino aplicou três ajustes de −1 FV. O **Foco da ampola** encerrou ao avançar uma hora e liberou uma única recarga para a **Ampola de foco**.
2. Para repetir, escolha o **Personagem Etapa 07** em **Jogadas → Usar carta**. Use **Veneno de treino** ou, na ficha do personagem, use **Pulso retardado** em **Cartas estruturais**. Confirme em **Resultados das cartas**, com o alvo escolhido. Acompanhe o estado e avance em **Turnos e efeitos**. Para repetir o caso de uma hora, use e confirme **Ampola de foco** e avance uma hora em **Avançar tempo**.
3. Em **Fichas → Allan1 → Ver ficha**, receba e prepare **Primeiros Socorros** com a conta convidada já cadastrada. Em **Usar carta**, escolha o **Personagem Etapa 07** e confirme no painel do mestre. Confira a recusa de repetir no mesmo alvo e a permissão de tratar outra pessoa visível. Ao chegar ao próximo dia narrativo, a primeira pessoa fica disponível novamente.

**Evidências.** No Supabase, passaram a suíte 07 e as regressões 01-A, 01-B, PA em combate, 02, 03, 04, 05 e 06. A suíte 07 reverteu suas jogadas e cobriu cobrança de PA e FM, proteção e resistência, gatilho, cancelamento, antecipação, remoção por carta, visibilidade, avanço longo, isolamento entre cenas e o limite diário com a identidade de Allan1. Na demonstração persistida, dois pedidos simultâneos com a mesma referência avançaram o relógio de 00:00 para 01:00 uma única vez, com um vencimento e uma recarga no chat. A cena foi encerrada após o ensaio. O relógio do Laboratório ficou no Dia 1 às 01:00. O Chromium a 390 e 1280 px verificou os controles de mestre e jogador, os editores, o calendário e a escolha da pessoa atendida, com dados simulados.

**Pendente.** Validação de ponta a ponta pelo proprietário, com login no navegador nas sessões de mestre e convidado, seguida de aprovação.

[Migração aplicada](../supabase/migrations/20261204032126_rpg9_relogio_narrativo.sql) · [Suíte 07](../supabase/tests/rpg9_07.sql) · [Cadastro do piloto](../supabase/tests/rpg9_07_laboratorio.sql)

### 08 · Fabricação, reparação e consumíveis — Em validação — 04/12/2026

Em **Oficina**, o mestre cadastra receitas de fabricação ou reparação. Define as quantidades dos ingredientes, a duração narrativa, a carta produzida ou os pontos de Estrutura e, opcionalmente, o atributo e a ND. O servidor consome os ingredientes ao iniciar. Quando há teste, o dX é rolado com os ajustes da ficha no início e o resultado é revelado no prazo. A falha encerra o trabalho sem devolver os ingredientes. O mestre escolhe quais receitas os jogadores podem iniciar com suas próprias fichas.

O relógio conclui cada trabalho no seu marco, inclusive quando um avanço cruza vários prazos. A fabricação entrega ao inventário. Quando o saldo máximo ou um bloqueio impede a entrega, o resultado fica na Oficina para recolher depois. A reparação soma os pontos autorizados até a Estrutura máxima da arma ou proteção. O ajuste manual na ficha continua disponível ao mestre.

Em **Cartas**, o editor de uso permite definir quantas doses ou cargas a ação gasta e o destino ao esgotar. Em **Usar carta**, a quantidade sai do mesmo exemplar em que o mestre consulta o saldo. PA, reservas e confirmação seguem o fluxo da jogada. Um vínculo obrigatório ativo mantém o exemplar na ficha, mesmo vazio.

**Roteiro no Laboratório de Testes**

1. Abra o chat principal para ver Allan1 consumir 2 Folhas do Vau e 1 Seiva de Névoa e receber 1 dose de **Veneno do Vau** no Monte após uma hora. A dose permanece na ficha convidada. Em **Oficina → Veneno do Vau → Fabricar**, a receita pode ser repetida com ingredientes disponíveis. Avance o relógio em **Turnos e efeitos**.
2. Em **Cena → Etapa 08 · Oficina**, o histórico mostra **Reparo de oficina** gastar 1 Placa de reparo e recuperar o escudo do **Personagem Etapa 08** de 2 para 4/5 de Estrutura. Para repetir, escolha uma arma ou proteção danificada em **Oficina → Reparo de oficina → Reparar** e avance 10 minutos de jogo.
3. O mesmo histórico registra as três tochas, cada uma por 1 PA, e o Descarte do conjunto vazio. A ficha Allan1 tem outro conjunto de três no Monte para repetir por **Preparar → Usar carta**. Avance o turno se precisar repor PA.

**Evidências.** A suíte reversível passou no Supabase com falta de ingredientes, teste opcional com sucesso e falha, avanço além do prazo, arma e proteção, teto de Estrutura, permissão de mestre e convidado, nova leitura de estado, última carga, duas unidades por uso, custos em PA/FM, vínculo obrigatório e confirmação reenviada. Passaram também as nove suítes de regressão das etapas anteriores e do PA. Em teste reversível, um inventário no limite manteve o resultado na Oficina e aceitou uma única retirada após liberar espaço. Na demonstração persistida, requisições em conexões concorrentes reutilizaram um único trabalho de fabricação e um único reparo. Um avanço repetido foi recusado. Na última tocha, houve um único débito de 1 PA e uma única baixa de estoque. Uma nova consulta com a identidade de Allan1 retornou a fabricação concluída e exatamente uma dose. O Chromium recarregou a Oficina com os estados retornados pelo Supabase e conferiu os controles de convidado a 390 px e de mestre a 1280 px, com o envio dos formulários simulado. As migrações aplicadas são `20261204040519` e `20261204052650`. [Publicação verificada no GitHub Pages](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/47296382451).

**Pendente.** Ensaio de ponta a ponta com login e envio dos formulários pela plataforma publicada. A aprovação do proprietário continua pendente.

[Migração da Oficina](../supabase/migrations/20261204040519_rpg9_fabricacao.sql) · [Suíte 08](../supabase/tests/rpg9_08.sql) · [Cadastro do piloto](../supabase/tests/rpg9_08_laboratorio.sql)

### 09 · Inventário, equipamentos e recompensas · Em validação — 10/12/2026

**Como usar**

1. Em **Cartas → Cadastrar carta** ou **Editar carta**, abra **Custo, maldição, reação e consequência**. Informe **Local de uso** e **Espaços ocupados**. Defina o nível mínimo e, quando aplicável, os requisitos de atributo Base. Uma arma que ocupa duas mãos mostra **Duas mãos** na carta e na impressão.
2. Em **Fichas → Cadastrar modelo**, selecione **Personagem**, **NPC** ou **Criatura**. Abra **Avançado → Anatomia** para editar partes presentes e capacidades. Use zero para uma parte ausente. Os modelos de personagem aparecem na criação da ficha. Para NPCs e criaturas, abra o modelo e clique em **Criar NPC a partir desta ficha**.
3. Em **Ver ficha → Espólios e recompensas**, use **Configurar espólios** no modelo ou na ficha da criatura. A queda de FV de um valor positivo para zero ou menos libera os espólios uma vez. O mestre pode usar **Entregar espólios** antes ou depois da derrota e escolher uma ficha para receber o lote. **Entregar carta de recompensa** concede uma carta avulsa. **Transferir**, na linha de um exemplar possuído, continua reservado ao mestre.
4. Em **Ver ficha → Mão**, confira a ocupação corporal. **Trocar equipamento** retira uma peça e equipa a outra na mesma operação. O mestre pode autorizar uma exceção de espaço e atributo Base por exemplar. A exceção não se transfere e a liberação da maldição continua sendo uma operação própria.

**Compatibilidade.** Cartas antigas sem localização cadastrada mantêm a regra anterior. Fichas e modelos sem anatomia específica usam o padrão humano. Conservados o nível mínimo, a isenção de nível dos NPCs, as regras de PA e o dado único configurável. A entrega vai ao inventário e respeita quantidade, Estrutura e vínculo obrigatório. O backup do mestre inclui espólios e o do jogador só inclui os modelos de personagem disponíveis para criação.

**Evidências.** As migrações `20261211015321` e `20261211015459` foram aplicadas no Supabase. Passaram a suíte 09, as dez suítes 01-A, 01-B, PA e 02 a 08, e a demonstração da Revisão 00-E com reversão. O piloto usou a ficha convidada **Allan1** e ficou no chat do **Laboratório de Testes**, com detalhes na cena encerrada **Etapa 09 · Equipamentos e espólios**. As duas solicitações simultâneas de entrega geraram um único lote. O Chromium verificou os controles em 390 e 1280 px com estado e envio simulados. A validação autenticada dos formulários e a aprovação do proprietário estão pendentes.

[Migração de inventário](../supabase/migrations/20261211015321_rpg9_inventario_espolios.sql) · [Migração de exportação](../supabase/migrations/20261211015459_rpg9_inventario_exportacao.sql) · [Suíte e piloto 09](../supabase/tests/rpg9_09.sql)

### 10 · Comportamento semiautomático de NPCs · Em validação — 10/12/2026

**Onde usar.** Como mestre, abra **Cena → Comportamento de NPCs**, selecione o NPC e clique em **Configurar comportamento**. Cadastre ações básicas, cartas da Mão ou habilidades estruturais vinculadas. Escolha **Sempre** ou uma condição com FV, FM ou FE atual acima ou abaixo do limiar. O sorteio prioriza as condições satisfeitas e oferece as outras ações válidas para substituição. Na própria cena, confira **Ação sugerida**, **Alvo sugerido** e **Confirmar sugestão**. **Desativar** conserva a configuração. A opção de defesa com dado aparece em **Defesas pendentes** junto dos controles manuais de defesa.

**Piloto.** No Laboratório de Testes, a FV do **Personagem Etapa 10** caiu de 14 para 13. O mestre recebeu e confirmou **Postura de treino** por 1 PA. A cena encerrada **Etapa 10 · Sugestões de NPCs** guarda as jogadas. O resumo está no chat da sessão. O NPC está disponível na cena geral com FV 13, 6 PA e comportamento ativo para repetir o exemplo.

**Verificações.** As migrações `20261211021542` e `20261211025336` estão aplicadas. A [suíte da etapa](../supabase/tests/rpg9_10.sql) passou pelas RPCs de jogo com o mestre e pela autorização da ficha convidada Allan1. Verificou limiares de FV, FM e FE, equipamento, isenção de nível, substituição da habilidade por carta comum e ataque, alvos da cena, progressão de PA, recusa sem saldo e bloqueios por condição. Duas consultas seguidas conservaram a exceção de uso único para a confirmação. A defesa opcional conservou o d7 do ataque após a troca do dado da mesa. O teste cobriu desativação, uso manual, dado avulso e perda do vínculo estrutural. O laboratório voltou ao d20.

Duas transações simultâneas enviaram a mesma confirmação. Uma gerou uma ação com débito de 1 PA e a outra recebeu a recusa de sugestão desatualizada. A exportação do mestre incluiu o perfil. Passaram as regressões 01-A, 01-B, 02 a 09, PA de combate e Revisão 00-E (identificadores temporários, com reversão). O Chromium exercitou os controles em 390 e 1280 px com dados capturados do Laboratório e envio simulado. Conferida a ausência do painel nos módulos genérico e GURPS.

**Pendente.** Validação pelo proprietário em sessão autenticada na interface publicada e aprovação da etapa.

### 11 · Interações automatizadas com o cenário · Em validação — 11/12/2026

**Onde usar.** Em **Cena → Novo objeto de cenário**, o mestre escolhe porta, baú ou armadilha, posição, alcance, soluções, consequências e conteúdo. Pelo pino ou por **Objetos da cena**, pode **Configurar objeto**, **Posicionar no mapa** ou **Arbitrar tentativa**. Cada solução admite carta de inventário, teste ou ambos. Um requisito de posse aceita o exemplar no Monte ou na Mão. A interação mostra o resultado no chat e guarda o último desfecho no objeto. Uma falha permite nova tentativa.

O jogador toca no pino ou escolhe o objeto na lista. Ao entrar no alcance com seu personagem, aparece também **Interagir por proximidade**. Um teste gera o botão **Realizar teste** no chat. Ao rolar, o servidor confere novamente o participante, a posse e a distância. O mestre pode cancelar o teste, arbitrar sucesso ou falha, ou definir um teste improvisado e seu custo em minutos narrativos.

**Laboratório de Testes.** Na cena **Etapa 11 · Câmara do tesouro**, Allan1 abriu o **Baú da chave** e usou gazuas contra ND 6. Na primeira tentativa, o resultado 4 no teste com d7 custou 1 FV, sem moeda. Na seguinte, o resultado 15 com d20 abriu o baú e entregou a moeda. O **Personagem Etapa 11**, sem chave nem gazuas, arrombou a porta com F contra ND 3. O relógio avançou três minutos uma vez. As jogadas continuam no chat da cena encerrada e há um resumo no chat da sessão. Para experimentar, abra **Mesa principal → Cena → Objetos da cena → Baú para experimentar · Etapa 11**. Esse baú ficou fechado, com chave ou gazuas como alternativas.

**Verificação no servidor.** Migração `20261211031307_rpg9_objetos_cena.sql` aplicada. A [suíte 11](../supabase/tests/rpg9_11.sql) passou no Supabase. Cobriu alcance, posse na confirmação, autorização do jogador, isolamento de cena, dado preservado no teste, repetição de falha e sucesso, cancelamento, reversão da abertura quando o inventário recusa a recompensa, nova leitura do estado, dado avulso e isolamento dos modos genérico e GURPS. Passaram também as suítes 09 e 10 com reversão.

**Concorrência.** Duas requisições HTTP autenticadas de **Jogador101** confirmaram a mesma revisão do **Baú de duas confirmações**. O PostgreSQL registrou as duas conexões em espera antes da liberação do bloqueio da sala. Uma abriu o baú e a outra recebeu a recusa por revisão antiga. A leitura independente encontrou revisão 2, uma moeda na ficha **Explorador · Etapa 11** e um único efeito do selo. A ficha foi criada para a conta convidada existente, que ainda não tinha personagem nessa sala. [Roteiro SQL com duas conexões](../supabase/tests/rpg9_11_concorrencia.sql).

**Interface e publicação.** Os formulários do mestre, a posição por clique e a arbitragem passaram em Chromium a 390 e 1280 px, com envio simulado. Na interface ligada ao Supabase, Jogador101 abriu o **Baú da varanda** com a chave e o encontrou aberto após recarregar. Na largura de celular, a lista de objetos também permite escolher pinos sobrepostos. O GitHub Pages publicou a [implementação](https://github.com/ProfAllanIFBA/rpg-online/pull/27). O HTML, o CSS e os módulos alterados servidos pelo site coincidiram com os arquivos da main. O teste autenticado no site publicado reencontrou o resultado no diálogo do baú.

**Pendente.** Teste do mestre com sua própria conta na interface publicada e aprovação do proprietário.

### 12 — Interface integrada de jogo · Em validação · 11/12/2026

**Onde jogar.** Na aba **Cena**, o mestre abre **Personagens da cena**, escolhe o executor pelo nome, tipo e PA disponível/total e usa suas cartas ou habilidades. A intervenção **Aplicar efeito em…** traz o destinatário marcado. O jogador abre a própria ficha de jogo por **Usar carta**. Em uma ação direcionada, **Selecionar alvo pelo mapa** usa os pinos já carregados. Abaixo do mapa ficam **Condições em que posso atuar** e **Resultados das cartas**. O mestre conserva os controles de revelação e ocultação.

**Demonstração.** No **Laboratório de Testes**, abra **Etapa 12 · Pátio de treino**. O histórico guarda a Postura de treino, o Toque do torpor, a defesa com o amuleto, a troca de A por V, a validação com ajuste, a consequência e a ajuda externa. Ficaram uma defesa para **Allan1**, uma tentativa do **Guardião do pátio** para o mestre revisar e uma corda com ajuda habilitada. O valor do dado fundamental da mesa foi restaurado após o ensaio com d7.

**Servidor.** A [suíte 12](../supabase/tests/rpg9_12.sql) executou as operações do mestre e do controlador da ficha, recusou outra cena e uma revisão substituída, preservou o dado de sete faces depois da troca da configuração e verificou bônus por etiqueta, proposta improvisada, ajustes positivos e negativos, PA, habilidade estrutural e efeito único. A ajuda recusada por PA pôde ser repetida depois de restabelecer o saldo. Passaram também as suítes 01-A, 01-B, 02 a 11 e PA de combate, com reversão. Migrações [interface integrada](../supabase/migrations/20261211133810_rpg9_interface_integrada.sql) e [recargas e aparo](../supabase/migrations/20261211134455_rpg9_recargas_e_aparo_na_cena.sql) aplicadas.

**Concorrência e persistência.** Em transações independentes, a confirmação sem ajuste da defesa de Allan1 validou 10 contra 8. O reenvio encontrou a defesa encerrada. Dois pedidos para usar o amuleto do Guardião geraram uma rolagem e reduziram o saldo de 8 para 7 PA. Depois, duas validações da resistência contra ND 12 corrigiram 22 para −8 uma vez e geraram um único Torpor (E52). O estado de revisão foi lido em outra conexão e os controles foram reconstruídos a partir desse estado.

**Interface.** Em Chromium, a 1280 e 390 px, os controles usaram dados de cena retornados pelo Supabase. O envio dos formulários foi simulado nessa verificação. O ensaio cobriu a lista sem presença online e com PA zero, a própria ficha do jogador, regra completa, alvo pelo mapa, habilidade estrutural, destinatário da intervenção, os três controles de revisão e a ajuda visível com custo e saldo zero. As mesmas operações de jogo foram exercitadas no banco pela suíte. A largura de 390 px foi emulada.

**Publicação.** O [GitHub Pages](https://github.com/ProfAllanIFBA/rpg-online/actions/runs/48795852183) concluiu a implantação do [commit da Etapa 12](https://github.com/ProfAllanIFBA/rpg-online/commit/95697680f24e945100cf93864e710c3272dc5b1d). O HTML, o CSS e os 13 módulos JavaScript alterados ou novos servidos pelo endereço público coincidiram byte a byte com a `main`.

**Validação manual pendente.** Entre na cena como mestre. Na mensagem do Guardião, escolha **Validar com ajuste** e confira o total original e o corrigido. Como jogador, use **Resistência Avulsa** na defesa de Allan1. Como mestre, peça **Refazer** com outro atributo. Recarregue a página do jogador, faça a nova rolagem e confirme pelo chat do mestre. Confira também a corda no painel de ajuda. Aprovação do proprietário pendente.

### 13 — Ficha visual de personagens, NPCs e criaturas · Em validação · 11/12/2026

**Como abrir.** Na aba **Cena**, dê duplo clique no avatar. No computador, o clique direito abre o menu contextual. Em tela de toque, selecione o avatar e pressione **Opções**. O mestre também abre o mesmo painel por **Personagens da cena**, que lista tipo e PA do elenco, inclusive fichas de jogadores desconectados. O jogador abre a própria ficha pelo atalho **Usar carta**. O painel deixa o mapa e o chat acessíveis. A edição e a gestão de inventário continuam na aba **Fichas**.

**Como jogar.** Em **Personagem**, confira retrato, nível, PE, barras de FV/FM/FE e PA, atributos efetivos, raça e arquétipo. A ficha descreve os passivos e mostra os botões das habilidades ativas. Em **Cartas e habilidades**, confira regra completa, custo atual, reservas, equipamento, doses, cargas, recarga e bloqueios aplicáveis. Selecione a ação. Use **Selecionar alvo pelo mapa** ou abra **Opções** no avatar do alvo e escolha **Selecionar como alvo**. Revise o alvo e use **Confirmar e enviar ao chat**. A intervenção **Aplicar efeito em…** está em **Personagem**, e o dX avulso continua disponível na cena.

**Consultas e respostas.** O mestre e o dono da ficha podem abrir **Ver ficha completa**. Em avatares de terceiros, o jogador consulta **Ver cartas reveladas** e **Ver condição atual**, com as permissões da cena. O painel de condições próprias e de ajuda continua abaixo do mapa. Use **Responder jogada pendente** no avatar relacionado e escolha a entrada que indica origem, alvo e ação. A entrada abre os controles do chat, incluindo **Resistência Avulsa** e revisão quando autorizadas. O menu e a consulta podem ser abertos sem débito ou rolagem.

**Demonstração.** Em **Laboratório de Testes → Etapa 12 · Pátio de treino**, consulte a **Postura de treino** e o **Toque da névoa** nas cartas reveladas de **Personagem Etapa 13**. Como mestre, abra **Cartas e habilidades** para conferir as duas doses e o motivo de bloqueio do **Frasco lacrado**. **Allan1** tem duas defesas novas. A **Criatura Etapa 13** tem uma resistência para o mestre e uma condição pública com ajuda externa. O cenário anterior segue na mesma cena, pois a ficha da conta convidada só pode estar em uma cena aberta por vez. O roteiro também está no chat.

**Servidor.** A [migração da ficha visual](../supabase/migrations/20261211144734_rpg9_ficha_visual.sql) foi aplicada. A ficha reaproveita o estado autorizado da mesa e os dados do mapa. O retrato da ficha completa e a origem das pendências chegam na consulta existente, sem uma consulta por avatar. A regra de uma carta revelada é consultada ao abri-la. Passaram no Supabase as suítes 01-A, 05, 09 e 11–13. As suítes 05, 09 e 11 usaram o Laboratório com as cenas abertas isoladas dentro da transação revertida. A [suíte 13](../supabase/tests/rpg9_13.sql) conferiu permissões, carta privada, efeito público, múltiplas pendências, leitura sem débito e resolução de defesa, Resistência Avulsa e resistência direcionada.

**Interface.** O Chromium abriu a página da mesa a 1440 px com mouse e a 390 px com toque emulado. Os ensaios usaram os estados do mestre e da conta convidada retornados pelo Supabase, com envio dos formulários simulado no navegador. Foram exercitados a própria ficha, aliado, NPC e criatura, o painel do mestre, habilidade estrutural, carta bloqueada, cartas de jogadas anteriores, escolha de alvo pelo mapa e pelo menu, duas defesas independentes, Resistência Avulsa, resistência direcionada e atualização dos controles após resposta. As operações correspondentes foram testadas no Supabase. A sessão autenticada do mestre no site publicado e a aprovação do proprietário permanecem pendentes.


### 14 — Miniaturas e visualização das cartas · Em validação · 11/12/2026

**Como consultar.** Abra **Cartas e habilidades** na ficha de jogo, **Cartas reveladas** pelo avatar ou na cena e as miniaturas nas jogadas do chat. Clique ou toque em uma carta para abrir a ampliação HTML. Use **Fechar carta**, **Ir ao mapa** ou **Ir ao chat** para seguir na mesa. O mestre pode administrar a revelação no painel **Cartas e condições em jogo**. A ficha continua exibindo as regras e os controles de uso, inclusive de cartas indisponíveis. Em **Personagem**, a ampliação de personagem, raça e arquétipo usa moldes próprios. As regras dos passivos e das habilidades ativas continuam expostas na ficha.

**PA e limites.** O cabeçalho usa o PA base. No editor, **Máximo de usos por turno** gera, por exemplo, `1 PA (2)`. Quando há progressão e o personagem começa pelo primeiro uso da categoria, os custos efetivos são 1 e 2 PA. **Máximo de usos por cena** gera `1 PA (3*)`, e **Uma vez por cena** ou a recarga por pessoa atendida por dia podem gerar `1 PA (1*)`. Uma carta sem teto próprio de usos pode mostrar `2 PA (∞)`. Se houver mais de uma restrição, o cabeçalho prioriza o limite por turno e as regras explicitam os demais. Proteções que reservam PA continuam indicando a reserva. O estoque do exemplar mostra, por exemplo, `0 PA (3!) neste exemplar` com três cargas disponíveis. A definição da carta informa o gasto por uso e o destino ao esgotar, pois o total de cargas é estoque da ficha. A seleção e a confirmação da ação mostram os custos efetivos, doses, cargas, recargas e bloqueios.

**Impressão.** Abra **Imprimir / PDF** na ampliação ou imprima pelo catálogo. A imagem, as regras e os símbolos vêm do mesmo HTML da prévia. Em A4, o molde comum mede 64 × 89 mm. Regras que excedem o espaço a 8 pt recebem o aviso **Regras completas no anexo**. O anexo conserva nome, código, custo, alvo, duração e texto integral. A Etapa 49 define os tamanhos físicos dos moldes estruturais e as soluções de corte ou continuação para cartas extensas.

**Demonstração.** Em **Laboratório de Testes → Etapa 12 · Pátio de treino**, as jogadas de **Personagem Etapa 14** apresentam **Passo de treino** (1 PA com dois usos por turno), **Manual de campo** (três usos por cena, regras extensas) e **Postura de treino** (habilidade estrutural). Como mestre, consulte **Lanterna de treino** com três cargas e **Sinal reservado** com 2 PA e sem teto próprio. Como convidado, confira as cartas reveladas no chat e no avatar. O chat da cena e o principal contêm o roteiro.

**Verificações.** [Migração aplicada](../supabase/migrations/20261211192105_rpg9_miniaturas_cartas.sql) e [suíte 14](../supabase/tests/rpg9_14.sql). Passaram as suítes 12–14 no Supabase. A suíte 14 usou as identidades do mestre e da conta convidada e verificou miniaturas, regras extensas, consultas sem gastar PA ou cargas, ocultação, carta privada e isolamento por sala e cena. O Chromium a 1280 e 390 px exerceu ficha, cena, chat, ampliação, notação, cache, mudança de cena e remoção de acesso com estados retornados pelo Supabase. A prévia do editor e o PDF do navegador foram conferidos, incluindo dimensões e o fim do texto no anexo.

**Limites.** As miniaturas do chat cobrem até as 100 últimas mensagens vinculadas a usos na conversa da cena atual. Mensagens históricas sem vínculo de carta conservam sua apresentação textual. Cartas antigas com imagem e sem miniatura própria mostram a identificação na miniatura e carregam a imagem completa ao abrir. A validação autenticada do proprietário no site e a aprovação da etapa estão pendentes.


### 15 — Visibilidade dinâmica das informações · Em validação · 12/12/2026

**Mestre.** Em **Cena → Personagens da cena**, abra a ficha e escolha **Visibilidade**. Também é possível usar o avatar e **Ver ficha completa**. Cada alteração vale para aquela ficha e para os demais jogadores participantes da cena. O mestre e o proprietário continuam com a ficha completa. Uma alteração feita sobre uma revisão antiga é recusada.

| Controle | Padrão | O que o outro jogador pode consultar |
|---|---|---|
| Estado geral | Sim | **Ferido** quando os FV registrados estão abaixo do máximo. **Imobilizado** tem prioridade se uma condição pública ativa bloqueia o movimento. Uma restrição privada não gera esse rótulo. Sem estado aplicável, nenhum rótulo é exibido. |
| FV, FM e FE | Não | Valores atuais com os ajustes ativos e máximos das três reservas. |
| Atributos Base e Atual | Não | Os nove pares Base / Atual. Se Atual estiver em branco, vale a Base. |
| Raça, arquétipo e habilidades | Não | Vínculos, passivos e regras das ações ativas em **Cartas reveladas**. Consultar uma estrutura não dá controle da ficha. |
| Revelar cartas ao usar | Sim | Os próximos usos expõem as cartas. Para uma jogada reservada, desative antes de usar e oculte as cartas já expostas. Reative para retomar a divulgação automática. |

**Cartas e condições.** Para divulgar uma carta manualmente, use **Cena → Cartas e condições em jogo → Revelar carta**. Use **Ocultar** na lista ou em **Cartas reveladas** na ficha do mestre. Uma regra também pode ser conhecida por outro vínculo legítimo, como a própria Mão. Para uma condição, use **Mostrar na Cena** ou **Ocultar da Cena** na seção **Visibilidade**. Essa escolha vale para todos os alvos da mesma condição. A consulta de terceiros exibe apenas os alvos visíveis com a condição ativa. Notas e inventário de terceiros ficam de fora. O Monte mantém a proteção configurada na mesa.

**Demonstração.** No **Laboratório de Testes → Etapa 12 · Pátio de treino**, abra as opções de **Personagem Etapa 15** com clique direito ou toque seguido de **Opções**. Como convidado, mantenha **Ver condição atual** aberta. O estado inicial é **Ferido**, com a condição pública **Faixa de treino**. Quando o mestre libera **FV, FM e FE**, aparecem **7/12 FV**. Ao ocultar as reservas, volta a aparecer apenas o estado geral e a condição pública. Libere os atributos para conferir **Força 3 / 1**. Em **Ver cartas reveladas**, amplie **Sinal de treino**. Libere as estruturas para ler **Postura de treino** e o passivo do arquétipo, sem botão de uso por terceiros. O piloto ficou com os padrões restaurados. O roteiro está no chat da cena e no principal.

**Servidor e sincronização.** Na branch `etapa-15-visibilidade`, a [migração de visibilidade](../supabase/migrations/20261212105231_rpg9_visibilidade_dinamica.sql) e o [ajuste de referências](../supabase/migrations/20261212105938_rpg9_visibilidade_referencias.sql) foram aplicados no Supabase. As consultas parciais vêm agrupadas no estado da mesa. O acesso à cena nomeada exige elenco participante, cena aberta e sessão ativa para jogadores. A leitura de cartas, miniaturas e efeitos é revalidada no servidor. As tabelas privadas têm RLS e nenhum acesso direto dos clientes. As permissões da mesa principal são limpas ao mudar a sessão ou iniciar outra cena de ações. A ficha, a ampliação e o chat usam os avisos existentes, sem consulta periódica. Para as jogadas, um aviso sem conteúdo solicita a página recente do histórico aos jogadores, agrupando os eventos da transação.

**Chat e limites.** O mestre conserva o histórico completo. Jogadores recebem resumos de resultados e referências autorizadas, com detalhes próprios quando identificados. Lançamentos automáticos sem resumo seguro, inclusive antigos, podem aparecer como **Registro da mesa · detalhes reservados**. O texto livre escrito pelos participantes continua visível no chat correspondente. A revogação retira a consulta atual e as referências futuras. Ela não recolhe informações que alguém já leu, copiou ou imprimiu. Permanecem os limites de miniaturas da Etapa 14.

**Validação.** A [suíte 15](../supabase/tests/rpg9_15.sql) usa o mestre, os donos de Allan1 e Allan2 e um participante fora do elenco. Verificou permissões diretas, RLS de eventos, efeitos por número, uso reservado, miniaturas, ocultação, estruturas, Monte protegido, saldo, revisão desatualizada e isolamento de sala e cena. As suítes 05 e 12–15 passaram com reversão, incluindo o dado avulso e as verificações de modo genérico e GURPS da 05. A suíte 11 passou após a primeira migração. As suítes 05 e 11 isolaram as cenas abertas dentro da transação. Em Chromium local a 1366 e 390 px, a página da mesa usou respostas do Supabase e as mudanças do mestre foram enviadas às operações reais do piloto. Foram verificados mouse, toque emulado, ficha própria, consulta aberta, entrada posterior, recarga, retirada da miniatura no chat e fechamento da carta, estrutura e condição abertas. A autenticação do navegador e os avisos de atualização foram simulados. Faltam a conferência entre sessões autenticadas no site publicado e a aprovação do proprietário. Os indicadores nos pinos ficam para a Etapa 16.

### 16 · Mapa com indicadores de jogo · Em validação — 12/12/2026

**Pinos e consulta.** Em **Cena**, o retrato ganha indicadores de seleção, **Alvo preparado**, **Da vez**, condições ativas e **Fora de combate**. Use duplo clique para abrir a ficha ou clique direito para as opções. No celular, toque no pino e depois em **Opções**. **Ver condição atual** abre a consulta autorizada. O pino abrevia a lista de condições quando há mais de duas. A dica e o rótulo acessível incluem a lista autorizada.

**Visibilidade.** O mestre e o dono veem FV, FM e FE. Para os demais, o mestre pode liberar as barras em **Visibilidade → FV, FM e FE**. Com apenas **Estado geral** liberado, o pino pode mostrar **Ferido**, **Imobilizado** ou **Fora de combate**. Para terceiros, os rótulos derivados usam as reservas registradas na ficha e as condições públicas da cena. Um modificador ou bloqueio privado fica fora desses rótulos. **Mostrar na Cena** e **Ocultar da Cena** controlam a divulgação de cada condição. Ocultar retira os dados do pino, da dica e do rótulo acessível quando o mapa recebe a atualização.

**Movimento.** Arraste o pino, ou selecione-o e toque no ponto de destino. Com foco no retrato, use as setas para mover. Com **Vez livre** ou com a contagem de turnos pausada, cada jogador move seu próprio pino visível, se puder participar da cena e se a ficha estiver apta. Ao usar **Turnos e efeitos → Liberar vez**, os pinos do participante da vez recebem **Da vez**, e só esse participante pode mover os seus. A vez corresponde ao participante e pode marcar mais de uma ficha dele. O mestre mantém a movimentação manual sujeita às condições e ao estado de combate. O Supabase grava a posição final e valida a sala, a cena, o controle, a vez e os bloqueios. O canal privado avisa da alteração, e cada cliente consulta os dados autorizados. O arraste é local.

**Roteiro no Laboratório de Testes.**

1. Abra **Etapa 12 · Pátio de treino** e localize **Personagem Etapa 15**. Com o mapa de outro jogador aberto, use o controle de reservas na ficha do mestre para ver **Ferido → 7/12 FV → Ferido**. Confira **Faixa de treino** e alterne a visibilidade de uma condição.
2. Arraste o próprio pino, recarregue e confira com outro participante. Tente mover um pino alheio. Em **Turnos e efeitos**, libere a vez para um integrante e depois retorne a **Vez livre**.
3. Na seção **Cartas e habilidades** da própria ficha, escolha uma ação dirigida e abra **Selecionar alvo pelo mapa**. Também é possível preparar a ação e usar **Selecionar como alvo** no menu do avatar. Confira **Alvo preparado** e revise a ação antes de confirmar. Fechar a ficha retira o indicador dessa preparação.
4. Para repetir a indicação de **Fora de combate** no piloto, use uma reserva em −5, com **Estado geral** permitido. Confira a indicação para o convidado e restaure o valor original ao encerrar.

**Evidências.** A [migração](../supabase/migrations/20261212123253_rpg9_indicadores_mapa.sql) foi aplicada no Supabase. A [suíte 16](../supabase/tests/rpg9_16.sql) passou com reversão das mudanças, com as identidades do mestre, dos donos de Allan1 e Allan2 e de um participante fora do elenco. Verificou posições em novas leituras, limites de coordenadas, pino próprio e alheio, vez livre e controlada, condições públicas e privadas, reservas, fora de combate, isolamento de salas e cenas e conteúdo do aviso de movimento. Também passaram as suítes 12–15 e a 05, esta com as cenas abertas isoladas na transação para verificar os modos genérico e GURPS. O dado avulso foi exercitado.

**Interface e limites.** O Chromium local usou as respostas autorizadas do servidor a 1366 px com mouse e 390 px com toque emulado. Foram verificados os três papéis, o menu do avatar, o alvo preparado, os indicadores atualizados com o mapa aberto, a recarga e uma chamada de movimento ao soltar, sem chamadas durante o arraste. As sessões e os avisos foram simulados nesse ensaio local.

**Publicação e demonstração.** O [GitHub Pages](https://profallanifba.github.io/rpg-online/) publicou a [entrega da Etapa 16](https://github.com/ProfAllanIFBA/rpg-online/pull/32). No site, em desktop, a conta convidada viu **Ferido → 7/12 FV → Ferido** sem recarregar. Também conferiu **Da vez**, **Fora de combate**, arraste do próprio pino, tentativa de arrastar outro pino, posição após recarga e **Alvo preparado** no **Golpe desarmado (soco ou chute)**, com confirmação disponível. Uma nova consulta com a identidade de outro jogador confirmou a posição gravada. A participação temporária do convidado no elenco, a vez e as reservas do piloto voltaram ao estado inicial. O chat da cena registra a demonstração. A validação prática com os demais papéis em sessões autenticadas no site e a aprovação do proprietário seguem pendentes.

### 17 · Interface de combate e barra de habilidades · Em validação — 12/12/2026

**Onde jogar.** Abra **Cena**. Sob o mapa, escolha uma ficha do elenco controlado ou abra a ficha pelo avatar. O mestre pode trocar entre jogadores, NPCs e criaturas. A barra mostra PA disponíveis/total, custo atual, reservas cobradas, limites, doses, cargas e impedimentos. Deslize a lista ou use as setas. Clique na miniatura para ler a carta inteira mesmo sem PA. **Ficha → Personagem → Intervenção do mestre** permanece independente do saldo. **Encerrar turno** abre a escolha da vez seguinte para o mestre, com a contagem ativa. Só **Avançar turno** efetiva a mudança.

**Preparar e repetir.** Use **Preparar** para revisar uma carta ou habilidade, ou **Combinar cartas** para ordenar usos da Mão e ações básicas. Escolha o alvo na lista, em **Selecionar alvo pelo mapa** ou no menu do pino enquanto a ficha estiver aberta. A opção de deixar a escolha para **Resultados das cartas** continua disponível quando a regra permite. **Cancelar preparo** e a consulta não gastam recursos. **Repetir ação** recupera a última configuração confirmada por ficha, sala, usuário, papel, sessão e cena nesta aba do navegador. Mantém a ordem, ajustes e alvo editável, sem guardar resultados. A recarga da página preserva essa preferência se o navegador permitir armazenamento de sessão. A execução usa o estado atual e uma nova rolagem quando cabível. A preferência antiga **Lembrar seleção neste navegador** continua separada.

**Configuração da defesa.** No editor de uso da carta, em **Defesa contra o acerto desta ação**, defina **Respostas automáticas**. O padrão legado admite atributo, aparo ou bloqueio. Pode limitar a atributo ou bloqueio, ou somente atributo. **Atributo do alvo** permite fixar a defesa de uma carta comum ou deixar a escolha na jogada. Habilidades conservam o campo estrutural próprio. Marque **Oferecer uma defesa separada com esta carta** para cadastrar uma defesa, inclusive em habilidade vinculada. Na modalidade padrão Proteção bloqueia e os demais tipos aparam. Custo, progressão e atributo seguem a regra de defesa. O tipo Magia sozinho não define as respostas.

**Pendências.** Clique com o botão direito no pino ou toque no avatar e em **Opções**. Expanda a pendência pelo identificador, também exibido na barra e no chat. A defesa contra acerto usa o atributo escolhido, carta compatível ou **Receber sem defesa**. Uma resistência liberada pelo mestre tem sua própria ND e pode ser secundária. Cada jogador responde pelo seu personagem. O mestre responde pelos NPCs, arbitra as tentativas e pode intervir manualmente. **Resposta aberta** usa a Resistência Avulsa com atributo, carta ou habilidade opcional, descrição de até 240 caracteres e ajuste proposto. O uso opcional é cobrado na primeira rolagem confirmada. **Confirmar**, **Validar com ajuste** e **Refazer** preservam essa cobrança única. O dX da origem é mantido. A descrição fica nos detalhes autorizados. Dado avulso e resolução narrativa permanecem disponíveis conforme as permissões. A Etapa 45 continua separada.

**Demonstração no Laboratório de Testes.** Em **Etapa 12 · Pátio de treino**, consulte o chat do turno 3. **Personagem Etapa 17** usou **Golpe de treino** contra Allan1 e repetiu contra o Guardião. Acertos 9 e 15, resposta aberta ajustada, um uso do amuleto e resistência secundária de Vigor (10 contra ND 12). **Eco arcano** teve acerto 21, sem defesa, seguido de resistência de Inteligência (4 contra ND 11). Ambas as resistências falharam. A magia entrou em recarga por uma hora narrativa. Para ver as três opções físicas, direcione um ataque compatível ao NPC. Ele tem **Guarda do pátio** para bloquear, **Golpe de treino** para aparar e esquiva sem carta. **Sinal livre** custa 0 PA.

**Evidências e limites.** [Migração aplicada](../supabase/migrations/20261212133738_rpg9_barra_combate.sql) e [suíte transacional](../supabase/tests/rpg9_17.sql). Testados os perfis do mestre e de Allan1 por RPC autenticada em SQL, permissões, repetição, atributo e alvo inválidos, defesa incompatível, reação estrutural, refazer, PA zero, saldo insuficiente, recarga, avanço e troca do dado após a ação. Em duas conexões com transações sobrepostas, uma validação da resposta do Guardião venceu e a outra encontrou a defesa encerrada. Dois envios concorrentes de Eco arcano produziram uma ação de 1 PA e uma rejeição por revisão desatualizada. Suítes 01-A, 04 e 12–17 passaram. As antigas 06, 09 e 10 exigiram isolar o elenco do Pátio dentro da transação revertida.

Chromium local com módulos da entrega, dados autorizados do Pátio, respostas de rede reproduzidas e envio separado das jogadas ao Supabase. Verificados mouse a 1440 px e toque emulado a 390 px, avatar, chat, barra, miniaturas, troca de NPC, preparo, cancelamento, troca de alvo, recarga da página, pendências simultâneas e ausência de carta compatível. Mesa genérica e GURPS abriram a cena sem a barra. Sem teste em aparelho físico nem aprovação do proprietário.

**Publicação e conta convidada.** A [PR 35](https://github.com/ProfAllanIFBA/rpg-online/pull/35) foi incorporada à main. Os 16 arquivos da interface obtidos do [GitHub Pages](https://profallanifba.github.io/rpg-online/) conferiram byte a byte com a entrega. No site publicado, em desktop, a conta convidada já conectada usou **Explorador · Etapa 11**. Os dois ataques do **Personagem Etapa 17** apareceram com os mesmos identificadores na barra, avatar e chat. A Resposta aberta sem carta pelo avatar (19 contra 6) permaneceu após recarga. A esquiva pelo chat venceu o outro ataque (21 contra 18). O resultado da arbitragem do mestre por RPC chegou à tela do jogador. **Preparar → Selecionar alvo pelo mapa → Cancelar preparo** retirou a indicação de alvo e preservou os 2/2 PA do convidado. Restauradas participação e visibilidade anteriores do Explorador, com a posição original. O NPC ficou com 7/12 PA, sem pendências da Etapa 17. A sessão de mestre no site e o celular físico ainda não foram verificados.

## Quadro de etapas

| Etapa | Funcionalidade | Estado | Notas |
|---|---|---|---|
| 01 | Cartas estruturais, template piloto e vínculos obrigatórios | Em validação | 01-A aprovada. 01-B em validação. |
| 02 | Dano e consequências independentes | Aprovada | Piloto testado e aprovado pelo proprietário em 03/12/2026. |
| 03 | Gatilhos automáticos | Em validação | Escudo de revide cadastrado e verificado no Laboratório de Testes. Aguarda aprovação manual. |
| 04 | Condições restritivas | Aprovada | Aprovada pelo proprietário após conferir a defesa bloqueada em 03/12/2026. |
| 05 | Recuperação e encerramento de condições | Aprovada | Aprovada pelo proprietário em 03/12/2026. Imobilização e Soltar amarras seguem no Laboratório de Testes. |
| 06 | Tipos de dano, imunidades e vulnerabilidades | Em validação | Piloto cadastrado no Laboratório de Testes. Aguarda validação prática do proprietário. |
| 07 | Relógio narrativo | Em validação | Pilotos e resultados no chat do Laboratório de Testes. Aguarda validação prática do proprietário. |
| 08 | Fabricação, reparação e consumíveis | Em validação | Oficina, receitas, reparação e consumíveis. Pilotos e testes no Laboratório. |
| 09 | Inventário, equipamentos e recompensas | Em validação | Anatomia, ocupação corporal, trocas, espólios e recompensas. Piloto e evidências no Laboratório de Testes. |
| 10 | Comportamento semiautomático de NPCs | Em validação | Piloto na cena geral, demonstração no chat, revalidação e concorrência testadas. |
| 11 | Interações automatizadas com o cenário | Em validação | Objetos e soluções no mapa, teste no chat, arbitragem, persistência e entrega única verificadas no Laboratório. |
| 12 | Interface integrada de jogo | Em validação | Ações clicáveis, custo e disponibilidade durante a partida. Resistência Avulsa com confirmação, ajuste ou nova rolagem no chat. Lista Personagens da cena para mestre, com PA e acesso por ficha; jogador mantém Usar carta e vê abaixo do mapa as condições próprias e as de outros alvos que pode ajudar. |
| 13 | Ficha visual de personagens, NPCs e criaturas | Em validação | Ficha de jogo acessível pelo avatar, com cartas e ação rápida. Lista do mestre e avatar abrem a mesma ficha de jogo. Menu no avatar para consultas autorizadas, seleção de alvo e acesso a defesas/resistências pendentes da Etapa 12. |
| 14 | Miniaturas e visualização das cartas | Em validação | Miniaturas autorizadas na ficha, na cena e no chat. Ampliação HTML, PA compacto e anexo de impressão para regras extensas. Piloto no Laboratório de Testes. |
| 15 | Visibilidade dinâmica das informações | Em validação | Controles na ficha do mestre, consulta por avatar, projeção por cena e chat protegido. Demonstração no Pátio de treino. |
| 16 | Mapa com indicadores de jogo | Em validação | Pinos com autorização por consulta, alvo preparado, vez, condições e posição final persistida. Roteiro no Pátio de treino. |
| 17 | Interface de combate e barra de habilidades | Em validação | Barra por ficha, preparo e repetição, respostas compatíveis, Resposta aberta e demonstração no Pátio de treino. |
| 18 | Eventos e feedback visual | Planejada | Inclui compactação e recolhimento do painel de participantes no desktop, com preferência individual e ganho de espaço para a cena. |
| — | [Auditoria Geral 1](PLANO_DIRETOR_RPG9.md#auditoria-geral-1) | Planejada | Após a Etapa 18 e antes da 19. Revisões da base e Etapas 01–18, com foco na partida de ponta a ponta. GPT-6.3 Astra Extra High. |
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
| — | [Auditoria Geral 2](PLANO_DIRETOR_RPG9.md#auditoria-geral-2) | Planejada | Após a Etapa 31 e antes da 32. Revisão cumulativa até a 31, com foco nas integrações das Etapas 19–31 e nas regressões da primeira auditoria. GPT-6.3 Astra Extra High. |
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
| 43 | Modo de intervenção rápida do mestre | Planejada | Aplicação/remoção direta de condições sem débito de PA ou contador do alvo; uso normal de cartas conserva custos. |
| 44 | Histórico de operações, correção e desfazer | Planejada | — |
| 45 | Ações improvisadas transformadas em regras | Planejada | Ampliar a Resposta aberta da Etapa 17 para ações e reações improvisadas com custos, testes e consequências estruturadas sob arbitragem; reutilização opcional como regra, carta ou evento. |
| — | [Revisão focal após a Etapa 45](PLANO_DIRETOR_RPG9.md#revisão-focal-após-a-etapa-45) | Planejada | Condicional a falhas nos testes de integração das Etapas 39–45. Revisão antes da Etapa 46 com GPT-6.3 Astra High em velocidade Padrão. |
| 46 | Bestiário e biblioteca de personagens | Planejada | Expandir o núcleo de modelos entregue em 01-A. |
| 47 | Conjuntos de cartas e expansões | Planejada | — |
| 48 | Simulador de regras e balanceamento | Planejada | — |
| 49 | Integração entre RPG físico e digital | Planejada | — |
| 50 | Documentação enciclopédica e referência para IAs | Planejada | Referência pública, modular e versionada de regras, configurações e exemplos verificados; Markdown, índice/llms.txt, versão consolidada e PDF pesquisável; auditoria de cobertura, privacidade e consulta. GPT-6.3 Astra Extra High. |
| 51 | Consolidação e lançamento da Primeira Edição | Planejada | Escopo integral da antiga Etapa 50, com revisão final da documentação enciclopédica conforme a versão lançada. GPT-6.3 Astra Extra High. |

## Linha de base anterior à Etapa 00

Referência: commit c0761bcfabd87cd68b8adac05760f702d5398570 (PR #1). Chat, dados, salas, fichas, cartas, mapas e mecanismos RPG 9 já existentes não são declarados integralmente verificados nesta etapa documental. Resistência opcional da carta integrada aos testes direcionados; migração aplicada, validação de configurações positivas/inválidas e sintaxe JS verificadas na conversa anterior; teste prático em sessão pendente. Consequências de resistência aceitam ajustes fixos, não dano variável de outra rolagem. Na linha de base, nenhuma das etapas do plano então composto por 50 etapas foi marcada como concluída apenas por haver componentes existentes.

## Registro por implementação

Para cada mudança acrescentar data, etapa/subetapa, branch/commit/PR, arquivos/migrações, critérios atendidos, testes executados e resultados, testes não executados, impacto no consumo/permissões, limitações e próximo passo. Registrar aprovação somente quando o proprietário confirmar. Se houver execução simultânea, atualizar apenas a etapa pertinente e reconciliar conflitos antes de publicar.
