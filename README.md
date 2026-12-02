# rpg-online
Plataforma virtual de RPG de mesa.

## RPG 9 — Primeira Edição

O desenvolvimento segue o [plano diretor canônico de 50 etapas](docs/PLANO_DIRETOR_RPG9.md), os [princípios permanentes](docs/PRINCIPIOS_RPG9.md), o [controle de progresso](docs/PROGRESSO.md) e o [histórico de alterações](docs/CHANGELOG.md). Colaboradores e agentes devem consultar também [AGENTS.md](AGENTS.md) antes de implementar uma etapa.

## Contas e salas

O acesso é por nome de usuário e senha. O cadastro feito no navegador em que as mesas antigas aparecem mantém a identidade daquelas mesas. Em um segundo navegador antigo, entrar na mesma conta reúne os dados. A opção **Transferir as salas antigas com um código** permite mover as salas sem trocar o login naquele navegador. Se houver duas fichas de RPG 9 ou jogadas conflitantes na mesma mesa, a transferência informa qual mesa ficou na origem.

**Administração** administra os códigos de criação de sala. Cada código abre uma mesa e pode ser revogado antes do uso. A primeira ativação usa a chave de ativação já configurada no banco. Para convidar alguém para jogar, o mestre usa o código de convite da mesa.

## Backups

Em **Minhas salas**, escolha a mesa e clique em **Baixar backup da mesa**. O JSON inclui o histórico do chat, as sessões, as fichas, os dados de jogo e as imagens disponíveis para a conta. **Baixar backup do banco de cartas** exporta os modelos guardados pelo autor.

Os arquivos têm campos `formato` e `versao`. Em uma migração para outra instalação, associe os registros pelas chaves de sala, ficha, sessão e carta. Os arquivos de mídia estão nos campos `midias[].arquivo`, como URLs de dados. O campo `sessao_rpg9_id` associa cada mensagem a uma sessão. Nas mensagens da sessão inicial, o campo é nulo. A instalação de destino precisa importar esse formato e relacionar as contas dos participantes.
