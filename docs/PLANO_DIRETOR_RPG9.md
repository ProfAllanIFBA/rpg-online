# RPG 9 — Plano diretor canônico da Primeira Edição

**Versão:** 1.0 do planejamento · **Data:** 02/12/2026 · **Meta:** RPG 9 Primeira Edição (plataforma v1.0 e jogo físico).

Este documento consolida as 50 etapas e 14 fases acordadas na conversa de planejamento. A Etapa 00 é exclusivamente documental e não integra a contagem de 50. O plano é referência de desenvolvimento, não declaração de que todas as funcionalidades já existem. A numeração, os objetivos e os princípios só podem mudar com autorização explícita do proprietário. Dependências e critérios de conclusão abaixo são orientações técnicas adicionadas para execução verificável; podem ser refinados sem alterar o escopo acordado. Etapas complexas podem ser subdivididas (ex.: 02A, 02B), sem renumerar o roteiro. A aprovação de uma etapa é distinta da sua implementação.

## Revisão da base — dX

Em 02/12/2026, o proprietário autorizou dX com X=20. O dado do RPG 9 é centralizado no motor; as três faixas de dano/efeito mantêm 30%/40%/30% (1–6, 7–14, 15–20). Esta revisão não renumera nem amplia as 50 etapas. O balanceamento das NDs existentes continua sujeito à revisão do mestre.

## Visão do produto

RPG eletrônico híbrido: o mestre é parte humana do motor de jogo, interpreta situações imprevistas, define regras e controla narrativa; o motor digital calcula, aplica regras, sincroniza estados e apresenta o mundo. Referências conceituais: Baldur's Gate (liberdade e interação), Arcana/SNES (cartas e exploração), Final Fantasy (progressão e invocações), Chrono Trigger (cooperação). Não reproduzir conteúdo protegido desses jogos.

**Regra de ouro:** nenhuma limitação da plataforma limita a aventura. DX avulso, anotação e intervenção manual devem estar sempre disponíveis ao mestre. As partidas podem ocorrer antes da conclusão de todas as etapas. Automação é assistência, não condição para jogar.

Acompanhar os estados em [PROGRESSO.md](PROGRESSO.md), princípios em [PRINCIPIOS_RPG9.md](PRINCIPIOS_RPG9.md) e mudanças em [CHANGELOG.md](CHANGELOG.md). Instruções para agentes na raiz em [AGENTS.md](../AGENTS.md).

## Índice das fases

| Fase | Etapas | Tema |
|---|---|---|
| I | 01–03 | Ampliação das cartas |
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
| XIV | 48–50 | Preparação da Primeira Edição |

## Fase I — Ampliação das cartas

### Etapa 01 — Maldições e vínculos obrigatórios

**Complexidade:** Baixa–média. **Dependências indicativas:** Base atual.

**Escopo:** Vínculo por personagem/carta, ativado ao receber, equipar, usar ou por ordem do mestre; bloqueio de desequipar, guardar, descartar e transferir; liberação individual pelo mestre; indicador visual.

**Critério de conclusão:** Equipar um anel com −1 C e comprovar que o jogador não o remove por nenhuma rota, inclusive RPC; mestre libera apenas o exemplar escolhido; bônus/redutor acompanha equipamento.

### Etapa 02 — Dano e consequências independentes

**Complexidade:** Média–alta. **Dependências indicativas:** Base atual.

**Escopo:** Múltiplas consequências por uso, dano separado da resistência, efeitos no sucesso e na falha, alvos e durações distintos. Preservar configuração legada.

**Critério de conclusão:** Espada causa dano normal no acerto e abre resistência independente; sucesso evita apenas efeito secundário; falha aplica efeito uma única vez.

### Etapa 03 — Gatilhos automáticos

**Complexidade:** Média–alta. **Dependências indicativas:** 01–02.

**Escopo:** Gatilhos ao equipar/desequipar, usar, acertar/errar, defender, receber dano, avançar turno e obter resultado natural no dX. Evitar ciclos de eventos.

**Critério de conclusão:** Escudo aplica efeito ao atacante após defesa bem-sucedida; evento não dispara duas vezes nem gera recursão infinita.

## Fase II — Condições dos personagens

### Etapa 04 — Condições restritivas

**Complexidade:** Média–alta. **Dependências indicativas:** 02–03.

**Escopo:** Restringir cartas, categorias ou ações; modificar PA; bloquear movimento voluntário e recuperação de reservas; mestre pode liberar exceção.

**Critério de conclusão:** Silêncio impede categoria definida; paralisia bloqueia movimento e ações configuradas; servidor valida; mestre consegue intervir.

### Etapa 05 — Recuperação e encerramento de condições

**Complexidade:** Média. **Dependências indicativas:** 02–04.

**Escopo:** Teste para escapar, custo em PA, limite de tentativas, sucesso encerra condição; carta ou aliado pode remover efeito compatível.

**Critério de conclusão:** Imobilização pode terminar após F contra ND e custo de 1 PA; falha respeita limite; mestre encerra manualmente.

### Etapa 06 — Tipos de dano, imunidades e vulnerabilidades

**Complexidade:** Média. **Dependências indicativas:** 02–04.

**Escopo:** Etiquetas configuráveis para dano e efeitos; imunidade, redução/amplificação de dano, bônus/redutor de resistência e proteção contra condições.

**Critério de conclusão:** Criatura imune a fogo recebe zero dano de fogo conforme regra; vulnerabilidade ao gelo é calculada; interação com proteção tem ordem definida.

## Fase III — Recursos e tempo

### Etapa 07 — Relógio narrativo

**Complexidade:** Média. **Dependências indicativas:** 03.

**Escopo:** Minutos, horas e dias avançados pelo mestre; prazo de condições e recargas; processamento discreto, sem polling ou relógio real obrigatório.

**Critério de conclusão:** Avançar uma hora encerra efeito vencido e libera recarga uma única vez; relógio permanece após reconexão.

### Etapa 08 — Fabricação, reparação e consumíveis

**Complexidade:** Média. **Dependências indicativas:** 07.

**Escopo:** Receitas, ingredientes, duração, teste opcional, doses/cargas, reparação de arma/proteção e conclusão automática.

**Critério de conclusão:** Fabricar Veneno do Vau por uma hora; ingredientes consumidos conforme regra; dose disponível ao concluir; reparação restaura estrutura configurada.

### Etapa 09 — Inventário, equipamentos e recompensas

**Complexidade:** Média–alta. **Dependências indicativas:** 01–02, 08.

**Escopo:** Espaços e limites opcionais de equipamento, requisitos de nível/atributo, sorteio, espólios, cartas de recompensa e transferência autorizada.

**Critério de conclusão:** Derrotar criatura libera espólios configurados sem duplicação; requisitos e limites validados; mestre pode entregar manualmente.

## Fase IV — Automação do jogo

### Etapa 10 — Comportamento semiautomático de NPCs

**Complexidade:** Alta. **Dependências indicativas:** 02–06.

**Escopo:** Ações predefinidas, seleção de ataques, escolha aleatória ou condicional, reações defensivas opcionais, sugestões de alvo e condições FV/FM/FE.

**Critério de conclusão:** NPC usa habilidade quando FV cai abaixo do limiar, respeitando PA e permissões; mestre confirma, substitui ou desativa comportamento.

### Etapa 11 — Interações automatizadas com o cenário

**Complexidade:** Alta. **Dependências indicativas:** 02–05, 09.

**Escopo:** Objetos interativos: portas, baús, armadilhas, testes, requisitos de cartas, recompensas, interação/aproximação.

**Critério de conclusão:** Abrir baú com chave ou teste de gazuas; sucesso entrega conteúdo, falha tem consequência; estado persiste; alternativa manual permanece.

### Etapa 12 — Interface integrada de jogo

**Complexidade:** Alta. **Dependências indicativas:** 01–11 (por incrementos).

**Escopo:** Integração funcional de ações rápidas, seleção de alvos no mapa, FV/FM/FE/PA, condições, indisponibilidade e recarga; reduzir cliques e abertura de fichas.

**Critério de conclusão:** Executar ataque, defesa, resistência e consequência pela cena sem editar ficha; dX avulso e intervenção disponíveis.

## Fase V — Interface visual e imersão

### Etapa 13 — Ficha visual de personagens, NPCs e criaturas

**Complexidade:** Média. **Dependências indicativas:** Base atual, 12 (integração).

**Escopo:** Ficha de consulta distinta da edição simples: retrato, barras FV/FM/FE, PA, atributos efetivos, condições e miniaturas; abrir por clique em personagem ou pino; respeitar visibilidade.

**Critério de conclusão:** Clicar em personagem próprio, aliado e criatura mostra dados autorizados; edição continua simples; responsivo em celular.

### Etapa 14 — Miniaturas e visualização das cartas

**Complexidade:** Baixa–média. **Dependências indicativas:** 13; componente de impressão existente.

**Escopo:** Miniaturas clicáveis em ficha/cena/chat quando autorizadas; ampliar a carta HTML no mesmo molde físico/PDF (6,4 × 8,9 cm como referência), sem gerar PDF a cada clique; cartas usadas públicas por padrão, salvo sigilo escolhido pelo mestre.

**Critério de conclusão:** Clicar em carta revelada abre representação completa e legível; carta oculta não é acessível indevidamente; impressão permanece funcional.

### Etapa 15 — Visibilidade dinâmica das informações

**Complexidade:** Média. **Dependências indicativas:** 13–14.

**Escopo:** Mestre define dados revelados: reservas exatas ou estado geral, atributos, cartas utilizadas/reveladas, condições públicas, cartas no Monte e anotações privadas; sigilo excepcional.

**Critério de conclusão:** Jogador não recebe dados privados do NPC nem por chamada direta; mestre e proprietário acessam dados permitidos; revelação atualiza a cena.

### Etapa 16 — Mapa com indicadores de jogo

**Complexidade:** Média. **Dependências indicativas:** 13, 15.

**Escopo:** Pinos com retratos, barras autorizadas, condições, personagem da vez, seleção e indicação de fora de combate; movimento livre ou controlado; persistir posição final.

**Critério de conclusão:** Mover pino próprio autorizado, selecionar alvo, ver estado permitido e turno; não sincronizar cada pixel do movimento.

### Etapa 17 — Interface de combate e barra de habilidades

**Complexidade:** Média–alta. **Dependências indicativas:** 12–16.

**Escopo:** Barra permanente de habilidades e cartas com miniaturas, PA, doses, recarga e bloqueios; seleção de alvo, encerramento de turno; refinamento visual da integração funcional de 12.

**Critério de conclusão:** Carta sem PA ou em recarga fica desabilitada com motivo; executar ação e ver resultado sem abrir ficha de edição.

### Etapa 18 — Eventos e feedback visual

**Complexidade:** Baixa–média. **Dependências indicativas:** 12–17.

**Escopo:** Animações locais opcionais de dano, cura, teste, efeito, turno e mudança de estado; acessibilidade e desempenho.

**Critério de conclusão:** Evento recebido gera feedback uma vez, sem tráfego por quadro; desligar animações mantém a informação legível.

## Fase VI — Apresentação da aventura

### Etapa 19 — Cenários e ambientação

**Complexidade:** Média. **Dependências indicativas:** 13–16.

**Escopo:** Alternar mapa tático e ilustração de cena; imagens, descrição, retratos, áudio autorizado opcional e revelação pelo mestre.

**Critério de conclusão:** Mestre muda ambiente e participantes autorizados veem descrição/retratos; mídias não expõem cenas privadas.

### Etapa 20 — Diálogos e decisões interativas

**Complexidade:** Média–alta. **Dependências indicativas:** 11, 19.

**Escopo:** Opções narrativas, testes associados e consequências; preparar antes ou criar durante a sessão; ação livre sempre disponível.

**Critério de conclusão:** NPC oferece negociação com C contra ND; jogador escolhe opção ou propõe alternativa ao mestre; resultado registrado.

### Etapa 21 — Diário da aventura e missões

**Complexidade:** Média. **Dependências indicativas:** 11, 20.

**Escopo:** Objetivos principais e secundários, descobertas, locais visitados, progresso, recompensas e objetivos ocultos; atualização manual ou por eventos.

**Critério de conclusão:** Concluir objetivo atualiza diário e libera próximo quando configurado; objetivos ocultos não vazam.

### Etapa 22 — Personalização e refinamento geral

**Complexidade:** Média. **Dependências indicativas:** 13–21.

**Escopo:** Temas claro/escuro/medieval, fontes e cartas ajustáveis, painéis recolhíveis/redimensionáveis, modo compacto e tela cheia, sons/animações opcionais; preferências individuais.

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

## Fase IX — Progressão e economia

### Etapa 32 — Árvores de habilidades

**Complexidade:** Média. **Dependências indicativas:** 09.

**Escopo:** Progressão por cartas e pré-requisitos de nível, atributo ou outra carta; classes fixas não obrigatórias; exceção autorizada.

**Critério de conclusão:** Técnica fica disponível quando pré-requisitos são cumpridos; mestre pode conceder excepcionalmente.

### Etapa 33 — Experiência e progressão automática

**Complexidade:** Média. **Dependências indicativas:** 21, 32.

**Escopo:** XP por missões, descoberta, solução, interpretação, treinamento e combate; avanço de nível e pontos de progressão conforme regras aprovadas.

**Critério de conclusão:** XP concedida libera nível/pontos e cartas elegíveis sem duplicar; não inventar tabela de XP definitiva.

### Etapa 34 — Comércio e mercadores

**Complexidade:** Média. **Dependências indicativas:** 09, 33.

**Escopo:** Moedas ou recursos configuráveis, preço, estoque, compra/venda autorizada, negociação e reputação quando integrada.

**Critério de conclusão:** Compra desconta saldo e entrega carta atomicamente; estoque e autorização impedem duplicação.

### Etapa 35 — Identificação e raridade de itens

**Complexidade:** Média. **Dependências indicativas:** 01, 09, 15.

**Escopo:** Cartas desconhecidas, raridade, identificação por teste, revelação parcial, risco de equipar item amaldiçoado.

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

**Escopo:** Módulos exportáveis/importáveis com mapas, cenas, criaturas, cartas, diálogos, recompensas, testes e eventos; separar modelos e estado das campanhas.

**Critério de conclusão:** Importar aventura para dois grupos cria instâncias independentes; alterações de uma não afetam outra.

### Etapa 41 — Painel de direção do mestre

**Complexidade:** Média–alta. **Dependências indicativas:** 12, 21, 39–40.

**Escopo:** Painel com elenco, estados, testes pendentes, eventos preparados, revelação, recompensa, relógio e navegação rápida.

**Critério de conclusão:** Mestre acompanha cena e dispara teste/evento com poucos cliques; jogador não acessa comandos administrativos.

### Etapa 42 — Automação configurável da mesa

**Complexidade:** Alta. **Dependências indicativas:** 03–41 (mecanismos aplicáveis).

**Escopo:** Resolução manual, híbrida ou máxima por mecanismo, carta ou cena; mestre sempre pode intervir; sem automação obrigatória.

**Critério de conclusão:** Alternar modo sem perder estado; dano, condição, NPC, evento e recompensa respeitam nível de automação escolhido; dX avulso permanece.

## Fase XII — Liberdade narrativa e controle

### Etapa 43 — Modo de intervenção rápida do mestre

**Complexidade:** Baixa–média. **Dependências indicativas:** 13, 41.

**Escopo:** Painel rápido para FV/FM/FE/PA, atributos, condições, cartas, testes e desbloqueios; sem ficha editável extensa.

**Critério de conclusão:** Clicar em NPC, alterar FV, aplicar/remover efeito e solicitar teste; sincronização autorizada e registro.

### Etapa 44 — Histórico de operações, correção e desfazer

**Complexidade:** Média–alta. **Dependências indicativas:** 02–03, 43.

**Escopo:** Auditoria de alterações; reversão segura de operações quando possível; correção compensatória diante de dependências; preservar histórico.

**Critério de conclusão:** Corrigir dano aplicado a alvo errado sem apagar histórico nem sobrescrever operações posteriores incompatíveis.

### Etapa 45 — Ações improvisadas transformadas em regras

**Complexidade:** Média. **Dependências indicativas:** 02, 39, 43–44.

**Escopo:** Ação temporária com atributo, ND, PA, alvos e consequências estruturadas de sucesso/falha; salvar para cena ou como carta/evento reutilizável.

**Critério de conclusão:** Derrubar lustre mediante teste; efeito automático de sucesso/falha; converter ação em modelo reutilizável sem perder opção narrativa.

## Fase XIII — Construção de conteúdo

### Etapa 46 — Bestiário e biblioteca de personagens

**Complexidade:** Média. **Dependências indicativas:** 13–15, 30–31.

**Escopo:** Modelos reutilizáveis de criaturas/NPCs, atributos, reservas, cartas, imunidades, comportamento, recompensas e impressão; instanciar múltiplos exemplares independentes.

**Critério de conclusão:** Inserir cinco goblins de um modelo; dano em um não afeta outros nem modelo; mestre imprime fichas/cartas.

### Etapa 47 — Conjuntos de cartas e expansões

**Complexidade:** Média. **Dependências indicativas:** 09, 40, 46.

**Escopo:** Conjuntos importáveis/exportáveis, conjunto básico e expansões temáticas (maldições, elementos, tecnologia etc.); seleção por campanha e versionamento.

**Critério de conclusão:** Importar conjunto sem colisões/duplicação; escolher conteúdo permitido; preservar cartas existentes e direitos de arte.

## Fase XIV — Preparação da Primeira Edição

### Etapa 48 — Simulador de regras e balanceamento

**Complexidade:** Baixa–média. **Dependências indicativas:** 02, 06, 29, 32–33.

**Escopo:** Ambiente de teste isolado; probabilidade de dX, disputas, dano esperado, consumo PA e simulação de combate; processamento local.

**Critério de conclusão:** Verificar probabilidade de 1dX+ATR+B≥ND por enumeração, respeitar exceções aprovadas e testar combinações sem alterar campanha real.

### Etapa 49 — Integração entre RPG físico e digital

**Complexidade:** Média. **Dependências indicativas:** 14, 40, 46–48.

**Escopo:** Imprimir conjuntos, fichas e criaturas; exportar estado; registrar dados físicos; código/QR opcional; modo presencial com somente mestre conectado.

**Critério de conclusão:** Jogar cenário com dX físico e cartas impressas ou digitalmente com regras equivalentes; importar/exportar campanha com integridade.

### Etapa 50 — Consolidação e lançamento da Primeira Edição

**Complexidade:** Alta. **Dependências indicativas:** 01–49; escopo aprovado pelo proprietário.

**Escopo:** Revisão integrada, compatibilidade, segurança, desempenho e consumo Supabase, backups/restauração, playtests; Manual do Jogador, Manual do Mestre, Bestiário Básico, Conjunto Básico, fichas, aventura introdutória e plataforma v1.0.

**Critério de conclusão:** Testar campanha completa, inclusive improvisação e modo manual, celular/desktop, permissões, restauração; corrigir bloqueadores; proprietário aprova regras, materiais e lançamento.


## Execução

Implementar uma etapa ou subetapa por vez, com testes proporcionais ao risco e revisão do proprietário. Não tomar exemplos, NDs, custos, valores de atributos, XP ou dano como regras definitivas sem aprovação. Reavaliar o código real antes de implementar, pois parte de uma etapa pode já existir. As etapas 13–14 e 43 podem ser antecipadas mediante solicitação do proprietário, respeitando dependências reais e sem alterar seus números. Não iniciar automaticamente a etapa seguinte.
