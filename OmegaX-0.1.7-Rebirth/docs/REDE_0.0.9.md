# Rede e partida 0.0.9

As salas de Exploração e Zumbis aceitam até 32 jogadores. PVP X1 aceita dois jogadores, não cria zumbis e não permite formar equipe entre os adversários. A capacidade é um limite de protocolo; o desempenho de uma sala cheia depende do aparelho do anfitrião e da conexão.

Após criar ou entrar em uma sala, o jogador permanece no lobby da sala. É possível conversar, adicionar perfis à lista local de amigos e convidar aliados antes de começar. O anfitrião inicia a partida para todos. Convites de equipe precisam ser aceitos; a equipe comporta até quatro jogadores e não sofre fogo amigo. Marcadores de mapa são distribuídos à equipe correspondente.

O nick precisa ser criado no perfil local antes de abrir ou entrar em uma sala. O anfitrião recusa nicks repetidos na mesma sala. O nick do perfil permanece salvo e não pode ser alterado pela mensagem de cosméticos. Unicidade global, login Google e presença de amigos em outros servidores dependem do serviço de contas, ainda sem configuração nesta entrega. A presença local mostra amigos online quando compartilham a sala.

Vida, tiros, headshots, XP da partida, eliminações, derrubadas e resgates são confirmados pela autoridade. Há trinta segundos para resgatar um aliado derrubado. Reviver exige quatro segundos dentro de três metros, mantendo um aliado vivo por perto. Sem resgate, o jogador é eliminado. Renascer exige clicar depois do intervalo mínimo de três segundos; esperar não ressuscita automaticamente. O jogador eliminado também pode alternar a câmera para espectadores disponíveis, dando preferência aos aliados.

O emote selecionado no armário é diferente do emote em execução. Somente executar um emote inicia a animação na partida; ela é replicada para os outros jogadores e interrompida por movimento, mira ou tiro. Isso evita personagens dançando automaticamente ao entrar.

Chat de texto e kill feed usam sinais separados. Ocultar o chat não oculta o histórico de eliminações e entradas. Textos são limitados a 180 caracteres, com limitação de frequência pelo anfitrião. Digitar no chat não aciona tiro, mira, troca de arma ou recarga.

O serviço público existente precisa receber o conteúdo atualizado de `server_backend/` para atender o protocolo 0.0.9. O cliente identifica um servidor antigo e informa que a atualização do serviço é necessária. Rede local e IP/VPN usam o código atualizado incluído no projeto.

## Verificação reproduzível

- `godot --headless --path . --script res://tests/network_social_009_test.gd`: 72 verificações de capacidade, nickname, convites, tiros em aliados, headshot, morte, resgate, PVP, spawn seguro, descoberta e protocolo do lobby.
- `python tools/test_enet_009.py`: anfitrião e dois clientes em três processos reais, conectados por ENet em loopback. Foram aprovadas 27 verificações de chat no lobby, início de partida, equipe aceita, marcador somente para aliados, emote remoto, tiro de cliente, kill/XP, ausência de respawn automático, respawn por pedido e resgate de aliado.

O teste ENet usa somente a máquina local e grava seus logs em um diretório temporário. Testar em Android físico, Wi-Fi com vários aparelhos e uma sala com 32 jogadores continua sendo uma etapa de validação em dispositivos reais.
