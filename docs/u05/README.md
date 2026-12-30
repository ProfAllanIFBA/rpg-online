# U05 — Objetos visuais e exploração imersiva

**Em validação · 30/12/2026** · [Abrir RPG Online](https://profallanifba.github.io/rpg-online/) · [Código e evidências](https://github.com/ProfAllanIFBA/rpg-online/commit/ef21e47ad365156439d3ac1394f7575cc1fb72e3) · [Ensaio isolado](https://profallanifba.github.io/rpg-online/tests/rpg9_u05.html)

## Primeiro teste

Em **Laboratório de Testes → Mesa → Gerenciar cenas**, procure **U05 · O depósito da fortaleza** e clique em **Abrir cena**. A cena está em preparação. Antes de ler o roteiro dos objetos, tente reconhecer o que vale a pena examinar. Clique no cenário e feche a consulta. Depois ligue **Regiões** para conferir os limites e o raio de aproximação. Desligue para voltar à ilustração.

| Jogador antes da descoberta | Mestre com Regiões |
|---|---|
| [![Depósito sem indicações de objetos](antes.jpg)](antes.jpg) | [![Limites dos sete objetos e alcance da alavanca](mestre.jpg)](mestre.jpg) |
| Descoberta individual | Compartilhamento com o grupo |
| [![Consulta reservada, sem solução](individual.jpg)](individual.jpg) | [![Solução liberada](grupo.jpg)](grupo.jpg) |

As capturas usam a Cena em ensaio local, com objetos projetados pelo Supabase real e identificadores substituídos. Os personagens, a barra de título, o catálogo e a camada de transporte do ensaio são de teste. As imagens da demonstração foram criadas para a U05 e publicadas intencionalmente. Evite publicar capturas de segredos de campanhas reais.

### Como liberar para jogar

As três fichas convidadas do elenco preparado já participam de outras cenas abertas. Nenhuma foi deslocada na preparação. Para experimentar o mapa como mestre, basta abrir a preparação. Para liberar interações com jogadores, use **Editar elenco e liberação → Situação → Liberada**. A interface desmarca as fichas ocupadas. Salve e, em **Gerenciar cenas → Mover personagens entre cenas**, escolha a origem indicada para cada ficha, o depósito e quem deve participar. Isso altera os elencos. Combine a transferência com os participantes e use a mesma opção para voltar à origem. Evite encerrar cenas anteriores. Use uma sessão de jogador separada para validar permissões.

1. Selecione o avatar. Examine o **Cofre de viagem** à esquerda. Feche e confira se a mão se manteve. **Levantar a tampa** efetiva a solução. O cofre é uma imagem WebP transparente.
2. O **Baú ferrado** à direita está pintado entre barris e caixas. **Tentar a fechadura** requer a **Chave de bronze · Etapa 11** e usa A contra ND 10. **Examinar o mecanismo** usa I contra ND 10. Resolva o teste no chat. A consulta e o fechamento não rolam o dado. [Ver consulta](consulta.jpg).
3. Toque na **Argola** para escolher entre a peça e a **Porta de carvalho**. Aproxime o pino da **Alavanca** até entrar no raio de 16%. **Improvisar ação** abre a proposta livre da Etapa 45. O mestre também pode **Arbitrar tentativa** no próprio objeto.
4. Use **Explorar → Procurar** para buscar o **Fio de pressão** por Percepção, ND 10. **Explorar → Investigar** abre a busca por conhecimento. Uma descrição direciona a proposta ao mestre. É possível iniciar uma busca sem localizar previamente um segredo.
5. Em **Segredos da cena**, revele a **Passagem na alvenaria** a uma ficha. Compare a parede à esquerda da porta nas duas contas. Só a ficha autorizada deve ter consulta. Compartilhe com o grupo para permitir a interação. O fio também permite revelação individual e coletiva. Faça primeiro os testes de sigilo. As descobertas e soluções efetivadas na partida persistem.
6. Em **Configurar exploração**, ative a primeira pessoa. Na **Galeria**, inspecione o cofre pintado e clique no arco para seguir à **Cripta**. A volta usa um comando convencional. A passagem da parede no depósito é um objeto do mapa. A transição entre ambientes é a saída da Galeria.

## Preparar outro objeto

- **Explorar → Novo objeto de cenário** ou **objeto → Configurar objeto**. O editor reúne nome público, tipo, apresentação, alcance, descoberta, soluções, consequências e recompensas. O tipo continua sendo Porta, Baú ou Armadilha. A alavanca demonstra a reutilização do comportamento de porta com outro nome e outra solução. Objetos já resolvidos ou com teste pendente mantêm as restrições anteriores de edição.
- **Marcador** mantém a apresentação convencional. Um cadastro antigo sem configuração visual conserva símbolo, estado e nomes. Quando há personalização, o jogador recebe um tipo genérico para evitar revelar sua natureza. O nome público pode aparecer no chat. Reserve informações de bastidor para **Nota só do mestre**.
- **Imagem própria** aceita PNG, WebP ou JPG de até 20 MB e até 50 milhões de pixels. Escolha **Imagem inicial** e, se desejar, **Imagem após resolução**. Confira **Ver estado resolvido** e **Manter proporção**. Para remover a imagem inicial, substitua-a ou mude a apresentação. A retirada não altera cópias em outros objetos.
- **Região na ilustração** dispensa imagem adicional. Clique na prévia para fixar o centro, arraste para mover e use o círculo dourado no canto para dimensionar. Ajuste também por teclado nos campos percentuais. Escolha retângulo ou elipse e camada de 0 a 9. O centro determina a distância no motor. A área de toque corresponde à caixa ou elipse, inclusive margens transparentes. [Ver prévia](editor.jpg).
- A região e a imagem começam com o nome **Só na consulta**, sem realce ao apontar. **Permanente** mostra o nome. **Sem rótulo** usa a identificação genérica “Examinar local”. **Realçar ao apontar** é opcional. O foco de teclado continua visível. Use **Explorar por lista** como alternativa para áreas pequenas. A lista fica recolhida e não anuncia contagens.
- Para um elemento **discreto**, mantenha **Sem regra de descoberta**. Para um **segredo**, escolha revelação manual, percepção ou conhecimento e o público individual ou grupo. Só retirar um rótulo não protege dados. O que está pintado no fundo já pode ser visto. Use uma imagem sem a pista, um objeto secreto separado ou a revelação da ambientação. Não inclua pistas secretas na descrição pública ou nos nomes das soluções liberadas.
- **Salvar objeto** envia uma operação com revisão. **Fechar** ou Esc descarta a prévia. Um conflito de revisão exige reabrir. A prévia por personagem no painel de objetos filtra visualmente o mapa pelas descobertas da ficha. É uma simulação do mestre e conserva seus privilégios. Ela não reproduz a sessão inteira do convidado.
- Para primeira pessoa, edite uma saída ou um ponto em **Configurar exploração** e escolha **Região na ilustração**. Posicione sobre a vista e salve. Um ponto pode ter descrição própria e ligar-se a um objeto. A região substitui a numeração. Uma saída ainda pede confirmação de viagem. A prévia de uma imagem personalizada depende de o fundo desse ambiente estar carregado. Se estiver indisponível, confira as coordenadas na vista de destino antes de liberar.

## Medições e limites

| Percurso | Referência | U05 |
|---|---|---|
| Consultar objeto | U01 e U02, J17, dois cliques no cofre de primeira pessoa | Um clique no objeto do mapa ou na região ligada a ele |
| Acionar solução simples | Percurso U01 no cofre, ponto → interação → solução | Dois cliques com executor já definido. Escolher entre sobreposições acrescenta um |
| Investigar | Busca geral da U02 em Ações | Objeto → Investigar ou Explorar → Investigar, dois até o formulário e mais um para enviar |
| Procurar | U01 J22, um até abrir. U02, dois | Explorar → Procurar, dois até abrir e mais um para enviar |
| Mover objeto existente | Sem medida equivalente anterior | Objeto → Configurar objeto → posição → Salvar objeto, quatro. Ajustar o tamanho acrescenta um arraste |

Contagem por percurso, sem digitação, rolagem interna ou escolhas adicionais. Não é necessário abrir ficha nem aba administrativa para consultar e interagir. A busca geral não recebe automaticamente o objeto como alvo. O editor pode exigir rolagem interna. A U03 forneceu a mão e a U04 a preparação. Nenhuma das duas mediu novamente estes trajetos de exploração.

No ensaio isolado, o fundo mediu 1189 × 669 px em 1366 × 768, 1743 × 981 em 1920 × 1080 e 378 × 213 em 390 × 844. A altura da página coincidiu com a janela. A U03 registrou 991 × 455, 1460 × 767 e 380 × 355 para o mapa do Pátio com mão. As composições e proporções são diferentes. O ensaio U05 isola o palco sem chat lateral nem mão completa e não demonstra ganho de espaço na mesa inteira. Antes da descoberta, nenhum dos cinco objetos perceptíveis exibe nome, número ou contorno permanente no depósito.

[50%](zoom-50.jpg) · [75%](zoom-75.jpg) · [100%](zoom-100.jpg) · [150%](zoom-150.jpg) · [200%](zoom-200.jpg) · [300%](zoom-300.jpg)

Como na U02, abaixo de 100% o fundo segue enquadrado e os pinos convencionais diminuem. A imagem do cofre e as regiões mantêm suas proporções no fundo. O erro de centro medido ficou abaixo de 1 px nas seis escalas. O seletor de porta e argola respondeu em todas. Testados também toque emulado, rotação de 390 × 844 para 844 × 390, foco e Enter, largura intermediária de 990 px, tela cheia e consulta do cofre.

## Evidência técnica

- **Interface local**. Chromium, três resoluções. [U05](../../tests/rpg9_u05.html) verifica imagem, marcador, região, zoom, troca intencional do executor, consulta sem cobrança, duplo clique, retirada remota e reuso de 200 áreas sintéticas. Em ensaios adicionais, um personagem à frente da porta entrou no seletor, o editor manteve o rascunho após atualização, o centro passou de 24,70% para 41%, o canto redimensionou e cancelar não enviou operação. Salvar com WebP produziu um pedido interceptado. O teste de primeira pessoa interceptou a confirmação da saída. Os pedidos da interface de ensaio não gravaram no servidor.
- **Supabase real**. A migração [20261230095713_rpg9_u05](../../supabase/migrations/20261230095713_rpg9_u05.sql) já estava aplicada quando este trabalho começou. O repositório recebeu a cópia da migração registrada. Nenhuma segunda aplicação. A cena, o elenco preparado, o JPEG no acervo de anexos da aventura, os sete objetos, as regras e os dois ambientes foram salvos no Laboratório. A imagem inicial do cofre ocupa 42.144 bytes. As variantes são WebP de até 96 KiB cada no JSON do objeto, com leitura autorizada em lotes de até 100 IDs e cache por revisão. Não houve novo bucket, serviço pago, função de borda ou polling.
- **Operações revertidas**. Abertura temporária da cena, com participação remanejada dentro da transação, chamadas sob os papéis do mestre e dos convidados, consulta do fundo, autorização e revelação. Duas projeções de jogador receberam 5/5 objetos, depois 7/5 com revelação individual dos dois segredos e 7/7 com compartilhamento. O estado individual omitiu soluções. Um cofre tornado secreto temporariamente não entregou imagem a nenhum jogador, depois entregou somente à ficha autorizada. Pedir edição como jogador não retornou a variante final. Nenhuma nota interna na projeção do jogador.
- **Motor real**. Recusou edição por jogador, segredo não liberado, pino distante, solução sem chave e segunda interação da mesma revisão. Aceitou alavanca próxima com PA zero, uso da chave por outro personagem, teste sem chave por solução alternativa, resolução simples, improviso arbitrado e viagem Galeria → Cripta. Uma busca geral por Percepção foi aceita sem indicar um alvo. A resolução do cofre trocou a imagem servida de 56.192 para 4.160 caracteres Base64 usando uma variante reduzida no ensaio. A Etapa 11 não cobra PA ou reservas diretamente nessas soluções. Um teste pendente não comprova execução de suas consequências. Captura e reinstalação interna da aventura mantiveram sete configurações visuais. Os testes foram revertidos. Ao final restaram sete objetos na revisão inicial, sem teste, resolução ou descoberta.
- **Regressões**. U02 com 24 personagens e 16 objetos, U03 com 16 verificações e U04 com 27, incluindo consulta durante a mira. Passaram também os ensaios HTML de 40, 41/42, 45, 49 e 49-B e os de Node de 48, 49 e 49-B. Sintaxe dos módulos verificada.
- **Ainda por validar**. Duas conexões SQL independentes executaram as edições em sequência. Não houve comprovação de simultaneidade. Faltam partida com duas contas conectadas, percepção espontânea, aparelho físico, latência, avaliação visual da troca de arte em partida, ciclo de arquivo exportado e reimportado pela interface, histórico e chat durante reconexão e sincronização de todos os painéis com a mão completa. Não houve teste com pessoas nem aprovação.

## Publicação

A conferência inicial da U04 encontrou o mesmo HTML da main em 8694b93. Após a implantação da U05, os 28 arquivos de ef21e47 coincidiram byte a byte no GitHub Pages. O HTML passou a referenciar rpg9.js?v=70, rpg9-modo.js?v=81 e rpg9-interface-cena.css?v=5. SHA-256 de mesa.html `6bcb24f33f6547f609e935ef365900635173f69e0fb022b461df4a10726e1604`.

O ensaio público da U05 retornou **OK** no Chromium em 1366 × 768. O ensaio usa dados sintéticos e não acessa contas.
