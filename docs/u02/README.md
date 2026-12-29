# RPG 9 · U02 — Reorganização visual da Cena

**29/12/2026 · Em validação** · [Plano Diretor 1.3](../PLANO_DIRETOR_RPG9.md#etapa-u02--reorganização-visual-da-cena) · [Diagnóstico U01](../DIAGNOSTICO_U01.md) · [Medições por percurso](medidas.csv) · [Jogar](https://profallanifba.github.io/rpg-online/)

O tabuleiro inteiro do Pátio de treino aparece na entrada da Cena nos três tamanhos. No notebook, o jogador via apenas 8 px de altura do mapa e o mestre precisava rolar até 1953 px para chegar a ele. Agora os dois veem o tabuleiro de 807 × 454 px, o chat e a barra de habilidades na mesma janela.

**O custo foi abrir mais painéis.** Nos 39 percursos escolhidos, o total passou de 64 para 80 cliques por resolução de computador e de 64 para 85 toques no celular. A página permaneceu no topo em todas as 117 execuções finais. Ainda existe rolagem dentro de painéis, mapa e faixa de habilidades.

| Antes · jogador em 1366 × 768 | Depois · mesmo cenário |
|---|---|
| [![Antes, com os controles sobre o tabuleiro e as defesas à direita](antes-JP1366.jpg)](antes-JP1366.jpg) | [![Depois, com mapa ao centro, defesas e chat à direita e barra na base](depois-JP1366.jpg)](depois-JP1366.jpg) |

## Como jogar pela Cena

A mesa de RPG 9 abre na **Cena**. O cabeçalho informa cena, turno e horário narrativo. A restrição de consulta continua indicada quando aplicável. Os controles respeitam o papel e os dados enviados pelo servidor.

| Para fazer isso | Onde encontrar |
|---|---|
| Trocar de cena, consultar outras abas, ajustar preferências ou sair | **Mesa**. O mestre encontra aí também o controle da mesa e o gerenciamento de cenas. |
| Consultar participantes ou recolher o painel | **Grupo**. Use o mesmo botão para reabrir. |
| Ajudar, consultar condições, interagir ou improvisar | **Ações** e os atalhos já disponíveis na ficha e no ambiente. Para o mestre, **Ações → Mesa física e digital** mantém o acesso ao modo híbrido. |
| Conduzir a sessão, arbitrar e intervir | [**Direção**](direcao.jpg), exclusiva do mestre. Abra **Pendências e testes**, **Turnos e tempo** ou a intervenção na ficha do elenco. **Recolher direção** devolve o espaço ao mapa. |
| Responder a ataque ou teste | Selecione o [aviso destacado](respostas.jpg) no topo. O painel reúne as respostas disponíveis e atalhos para as demais pendências. Os números são por categoria. Uma mesma ação pode gerar uma defesa. Somá-los não dá um total de ações independentes. |
| Conversar ou rolar sem carta | **Chat** alterna a coluna de conversa no computador e abre um painel sobre o mapa no celular ou em tela cheia. **dX** mostra o dado da mesa, por exemplo **d20**, e mantém o bloqueio configurado pelo mestre. |
| Identificar quem age e quem foi escolhido | Confira **Ativo**, **Seleção** e **Alvo** junto ao mapa e o turno no cabeçalho. Selecionar outro pino permite consultá-lo sem trocar o executor da barra. |
| Ver detalhes e voltar à visão ampla | Use **+**, **−**, **Enquadrar** (100%), **Visão geral** e **Mostrar detalhes**. Para consultar uma condição, selecione o pino e use **Opções → Ver condição atual**. Em tela estreita, as iniciais economizam espaço. Selecione ou aproxime para ver nomes e indicadores autorizados. |
| Voltar ao mapa durante um preparo | Use **Ir ao mapa** e depois **Retomar ficha**. A barra inferior continua sendo a barra de habilidades existente. A mão interativa pelo avatar continua planejada para a U03. |

Em [tela cheia](ampliado.jpg), a barra inferior cede espaço ao mapa. O topo continua disponível para abrir o chat, as respostas e os painéis. **Sair da tela cheia** restaura a composição anterior. A ampliação usa a janela da própria página quando o navegador não oferece tela cheia nativa.

## Área útil e capturas

**P** corresponde à Etapa 12 · Pátio de treino, turno 3, nove pinos. **F** corresponde à Etapa 24 · Sob a fortaleza, turno 4, com a perspectiva do Átrio das tochas. Cada par usa o mesmo papel, cenário e tamanho. Abra os links para ver as capturas em tamanho original.

O topo e a altura do documento estão em pixels CSS. A porcentagem é a área do tabuleiro ou ilustração dentro da janela dividida pela área da janela, com a página no topo. Inclui o espaço sob os pinos e exclui as margens do palco. As medidas foram arredondadas após o cálculo.

| Cena e papel | Janela | Topo antes → depois | Área visível antes → depois | Mapa depois | Altura da página antes → depois | Capturas |
|---|---:|---:|---:|---:|---:|---|
| P · Jogador | 1366 × 768 | 760 → 68 | 0,5% → **34,9%** | 807 × 454 | 2301 → 768 | [Antes](antes-JP1366.jpg) · [Depois](depois-JP1366.jpg) |
| P · Jogador | 1920 × 1080 | 717 → 68 | 14,3% → **50,3%** | 1362 × 766 | 2353 → 1080 | [Antes](antes-JP1920.jpg) · [Depois](depois-JP1920.jpg) |
| P · Jogador | 390 × 844 | 1676 → 175 | 0% → **24,7%** | 380 × 214 | 5055 → 844 | [Antes](antes-JP390.jpg) · [Depois](depois-JP390.jpg) |
| P · Mestre | 1366 × 768 | 1953 → 68 | 0% → **34,9%** | 807 × 454 | 2928 → 768 | [Antes](antes-MP1366.jpg) · [Depois](depois-MP1366.jpg) |
| P · Mestre | 1920 × 1080 | 2047 → 68 | 0% → **50,3%** | 1362 × 766 | 3073 → 1080 | [Antes](antes-MP1920.jpg) · [Depois](depois-MP1920.jpg) |
| P · Mestre | 390 × 844 | 3702 → 175 | 0% → **24,7%** | 380 × 214 | 7194 → 844 | [Antes](antes-MP390.jpg) · [Depois](depois-MP390.jpg) |
| F · Jogador | 1366 × 768 | 1518 → 108 | 0% → **32,3%** | 868 × 391 | 2628 → 768 | [Antes](antes-JF1366.jpg) · [Depois](depois-JF1366.jpg) |
| F · Jogador | 1920 × 1080 | 1430 → 108 | 0% → **32,3%** | 1220 × 549 | 2594 → 1080 | [Antes](antes-JF1920.jpg) · [Depois](depois-JF1920.jpg) |
| F · Jogador | 390 × 844 | 2389 → 146 | 0% → **18,1%** | 364 × 164 | 4462 → 844 | [Antes](antes-JF390.jpg) · [Depois](depois-JF390.jpg) |
| F · Mestre | 1366 × 768 | 2582 → 108 | 0% → **32,3%** | 868 × 391 | 3669 → 768 | [Antes](antes-MF1366.jpg) · [Depois](depois-MF1366.jpg) |
| F · Mestre | 1920 × 1080 | 2677 → 108 | 0% → **32,3%** | 1220 × 549 | 3772 → 1080 | [Antes](antes-MF1920.jpg) · [Depois](depois-MF1920.jpg) |
| F · Mestre | 390 × 844 | 4379 → 146 | 0% → **18,1%** | 364 × 164 | 6489 → 844 | [Antes](antes-MF390.jpg) · [Depois](depois-MF390.jpg) |

**Chat e avisos.** No Pátio, a área de mensagens começava abaixo da janela nos três tamanhos da U01. Agora ocupa 4,8% e 6,9% da janela do jogador e 3,9% e 6,3% da do mestre, respectivamente no notebook e no monitor, além da área de respostas. O jogador vê três defesas e o mestre vê quatro e uma resistência nos avisos do Pátio. Na fortaleza há um aviso de diálogo. Em 390 px o histórico começa fechado atrás de **Chat**. A primeira defesa ficava a 3195 px do topo na U01 e agora tem um atalho na primeira tela.

**Ampliação.** No Pátio, com o executor selecionado, a tela cheia usou 72,0%, 79,7% e 24,7% da janela, nessa ordem, nos dois papéis. A U01 registrou 85,7%, 89,7% e 25,7% para o jogador com os controles de conversa fora do palco. A U02 reserva espaço para os avisos e a navegação. No celular em pé, a largura ainda limita o tamanho do mapa enquadrado. Use **+** para examinar uma região.

### Sobreposição de avatares

Pares de botões de pino cujos retângulos se cruzam no Pátio, antes de qualquer seleção. A medida inclui rótulos e indicadores. Uma interseção não implica erro de seleção.

| Papel e modo | 1366 × 768 | 1920 × 1080 | 390 × 844 |
|---|---:|---:|---:|
| Jogador a 100% · antes → depois | 4 → 1 | 2 → 0 | 15 → 3 |
| Mestre a 100% · antes → depois | 6 → 2 | 4 → 0 | 20 → 3 |
| Jogador em visão geral a 100% · antes → depois | 2 → 0 | 1 → 0 | 10 → 3 |
| Jogador em visão geral a 75% · antes → depois | 2 → 0 | 0 → 0 | 8 → 5 |

No computador os nove nomes curtos couberam a 100% e nenhum botão ultrapassou a borda. Na U01 seis dos nove nomes do jogador tinham reticências. Em 390 px, sem seleção, os nomes dão lugar às siglas. Reduzir o zoom a 75% ainda aproxima os pinos. Em um caso simulado com duas posições idênticas, **Escolher personagem** abriu nos três tamanhos.

## Percursos e custo de navegação

Repetimos 25 percursos de jogador e 14 de mestre por tamanho, selecionados entre os [percursos da U01](../u01/PERCURSOS.md). Os números abaixo comparam apenas os mesmos IDs. Cada par mostra **U01 → U02**. As duas colunas de rolagem contam percursos com pelo menos um deslocamento, inclusive automático, e podem se sobrepor.

| Janela | Papel | Percursos | Cliques ou toques | Página | Regiões internas |
|---|---|---:|---:|---:|---:|
| 1366 × 768 | Jogador | 25 | 46 → 52 | 20 → 0 | 4 → 6 |
| 1366 × 768 | Mestre | 14 | 18 → 28 | 12 → 0 | 3 → 3 |
| 1920 × 1080 | Jogador | 25 | 46 → 52 | 16 → 0 | 4 → 5 |
| 1920 × 1080 | Mestre | 14 | 18 → 28 | 12 → 0 | 0 → 1 |
| 390 × 844 | Jogador | 25 | 46 → 56 | 25 → 0 | 6 → 9 |
| 390 × 844 | Mestre | 14 | 18 → 29 | 13 → 0 | 4 → 4 |

- **J01, J11, J16, J23.** Selecionar o avatar ou abrir o dado avulso continua custando um clique. Preparar o golpe e escolher o Guardião pelo mapa exigiu três entradas e a confirmação foi a quarta.
- **J07, J13, J27.** Ajudar passou de um para dois cliques via **Ações**. Consultar o Diário após selecionar e voltar à Cena passou de três para quatro via **Mesa**, preservando o destaque antes perdido. Ampliar e fechar a carta manteve o alvo preparado.
- **J24, J28, M19.** A esquiva continuou com um clique para consultar e dois até o pedido no computador. Em 390 px, o atalho do aviso acrescentou um toque. O mestre chegou a **Resistir** pelo chat com um clique em desktop e dois em tela estreita, ante dois pela direção na U01.
- **M03, M04, M06, M29.** Abrir **Encerrar turno** continuou em um clique. A direção começa recolhida, então medir seu recolhimento agora inclui abri-la. Chegar a **Reservas e PA** pela intervenção passou de dois para três cliques. Em **Mesa**, trocar a cena exibida carregou os nove pinos. A seleção nativa foi automatizada separadamente nos dois ciclos.

Os totais somam tarefas com trechos em comum e recomeçam com os painéis no estado inicial. Um mestre que conserva a direção aberta pode ter outro custo. As medições não estimam o número de cliques de uma partida inteira.

## Verificações e reprodução

1. Use o **Laboratório de Testes** em RPG 9, d20, com o mestre e a conta convidada já vinculada à ficha pertinente. Em **Mesa**, selecione P ou F. Use preferências padrão, escala de página 1, mapa a 100% e a janela indicada. Na versão anterior abra a aba **Cena**. Na atual ela é a inicial.
2. Para repetir as medidas, recomece no topo a cada ID do [CSV](medidas.csv). Registre o retângulo de `.rpg9-cena-quadro` ou `.rpg9-perspectiva`, a altura do documento e as interseções dos botões `.rpg9-cena-pino`. Compare `window.scrollY` depois de cada entrada e observe os eventos de rolagem internos. Os valores da U01 vêm do [CSV original](../u01/medidas.csv). Em uma mesa conectada, pare antes de confirmar operações que consumam recursos ou alterem a campanha.
3. Selecione o executor em P, aproxime até 200%, desloque o mapa e alterne **Mesa**, **Grupo**, **Ações**, **Chat** e, como mestre, **Direção**. Em seis combinações de papel e janela, o zoom, o centro relativo e a seleção voltaram aos valores iniciais. A área disponível pode limitar o deslocamento enquanto o painel está aberto.
4. Digite no chat, selecione parte do texto e simule uma atualização do relógio. Nos seis casos a automação preservou o texto, o foco e a seleção de caracteres. A ficha de preparo permaneceu aberta para o jogador. Na fortaleza, o teste adicional manteve a carta em consulta e o mesmo identificador de alvo após a atualização. Em tela cheia, os dois papéis abriram a fila e o chat, e o jogador chegou ao diálogo de esquiva.
5. Confira as preferências e permissões. Exercitamos temas claro, medieval e escuro, fonte grande, modo compacto e painéis recolhidos. Com dados simulados, a remoção do papel de mestre retirou a direção, o d7 bloqueado permaneceu desabilitado e o aviso sumiu após a remoção das pendências. O mestre acessou **Perguntar pelos dados físicos**. Nos modos genérico e GURPS, com dados sintéticos, verificamos a ida de Fichas à Cena, zoom e retorno. Também passaram os testes HTML existentes de 39 a 49-B, com 41/42 juntos, e os testes Node de 48, 49 e 49-B.

### Versões, ambiente e limites

- **Publicação.** [Base anterior](https://github.com/ProfAllanIFBA/rpg-online/commit/2a25963972502764f14c06bd1653ef67959c9c7d) e [código da U02](https://github.com/ProfAllanIFBA/rpg-online/commit/9ee7bd00deaf7e47172de824f8be278c4947b452). A primeira resposta do Pages após a publicação ainda continha a versão anterior. Após a implantação, `salas.html`, `mesa.html`, `rpg9.js?v=66`, `rpg9-cena.js?v=49`, `rpg9-interface-cena.js?v=1` e `rpg9-interface-cena.css?v=1` coincidiram byte a byte com os arquivos da revisão. SHA-256 de `mesa.html` mudou de `a4bd2e4ea40905d3a90e00fc5952161026d52c1ef0bf1b7aa3b48815c06f2b1b` para `f3464ff3af791fb6b4e970660abb34b0a9bb99004157d98a5278435537598e60`.
- **Supabase.** Projeto ativo e saudável na consulta, última migração registrada `20261229112108 rpg9_consolidacao_fisica_49b`. Laboratório com quatro participantes. Consultamos as funções da aplicação em transações revertidas sob o papel `authenticated`, com contextos distintos do mestre e de duas contas convidadas existentes, conforme a cena. Nenhuma migração, alteração de permissão ou gravação de jogo.
- **Ensaio técnico.** Playwright com Chromium 133, mouse e toque emulado. As duas versões foram renderizadas localmente com as projeções reais por papel, nomes e identificadores protegidos, histórico vazio e presença simulada. As indicações de conexão nas imagens são do ensaio. J23, J25, J26, J28, J29 e M19 chegaram ao pedido interceptado antes da rede. Não houve envio, cobrança nem resolução no servidor.
- **Pontos a observar.** Em uma repetição de J02 no celular, a ficha abriu antes de **Opções** após recargas rápidas. O percurso isolado e a série de 39 com intervalo maior entre recargas passaram. A causa não foi confirmada. Ainda há interseções, rótulos abreviados, rolagem nas regiões internas e mais entradas para abrir controles. A consulta de carta foi exercitada sem reavaliar o corte vertical apontado pela U01. A ergonomia da futura mão permanece fora deste trabalho.
- **Validação pendente.** Não houve partida ao vivo com dois logins, medição de latência ou concorrência real, aparelho físico, observação humana ou aprovação do proprietário. A atualização simulada não cobre toda a sincronização remota. Tempo de descoberta, erros de uso e imersão precisam de observação prática.
