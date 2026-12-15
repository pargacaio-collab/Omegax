# Zumbis e ondas — Omega X 0.0.7

A Exploração agora tem zumbis verdes ambientais perto das casas e cabanas abandonadas. O modo **Ondas de zumbis** acrescenta uma horda progressiva, solo ou cooperativa pela LAN/IP-VPN. Modelos, construções e efeitos são originais, com visual cartoon leve.

## Jogar sozinho

No menu inicial, toque **Zumbis solo · sobreviver às ondas**. Ele usa o perfil de qualidade/renderizador escolhido e funciona offline. **Jogar solo** continua abrindo a Exploração, com inimigos ambientais.

No lobby também é possível escolher **Exploração** ou **Ondas de zumbis** e usar **Jogar solo**.

## Jogar com amigos

1. Todos instalam esta mesma revisão 0.0.7 e usam o mesmo Wi-Fi/hotspot.
2. Abra **Multiplayer online** e selecione **Ondas de zumbis**.
3. Em **Rede local**, um jogador toca **Criar servidor local**. Os demais entram na sala encontrada.
4. O anfitrião mantém o jogo aberto. São até seis jogadores, contando ele.

Para conectar pela VPN, selecione o mesmo modo e use **IP / VPN**: um aparelho hospeda, os outros informam seu IP da VPN e a mesma porta. O modo confirmado pelo anfitrião é o usado pelos convidados, independentemente da seleção anterior de cada cliente.

O antigo serviço público do Render não executa estas ondas; essa opção é bloqueada para zumbis e orienta usar LAN/IP-VPN. As construções e o combate novos também não devem ser considerados validados no backend externo antigo.

## Regras iniciais

- A primeira onda começa após uma contagem curta. Entre ondas há um intervalo de aproximadamente sete segundos.
- Os inimigos entram gradualmente, com **até 18 simultâneos**, para limitar processamento e desenho. Ondas maiores podem ter inimigos ainda aguardando entrada.
- A vida, velocidade e dano aumentam com a onda, com limites. A HUD mostra a onda, os zumbis vivos e quantos ainda aguardam entrada.
- Os zumbis procuram jogadores vivos próximos, caminham pelo relevo e atacam a curta distância. Paredes e outras coberturas bloqueiam dano conforme as consultas do mundo.
- Tiros e melee usam as regras de arma, munição, alcance e recarga. Ao acertar ou matar, eventos confirmados geram sangue vermelho estilizado e animação simples de morte.
- O jogador tem 100 de vida e renasce após três segundos. No modo de ondas, o fogo amigo está desativado; na Exploração, o combate entre jogadores continua disponível.
- Não há migração de anfitrião. Se ele sair, a sala acaba e os convidados retornam ao lobby.

A Exploração começa com oito inimigos ambientais e recompõe a população gradualmente. As sete construções têm portas, janelas, pisos e telhados com colisão. Rampas sob os degraus permitem entrar em fundações mais altas; o agachamento ajuda em espaços baixos.

## Autoridade e apresentação

No solo, `ZombieRules` simula a 10 Hz no próprio jogo. Em uma sala, somente o anfitrião simula a IA, valida dano e envia snapshots/eventos; os clientes interpolam os avatares. Isso mantém os mesmos inimigos, ondas e mortes para os participantes e evita que cada aparelho crie uma horda diferente.

Os avatares e o sangue usam pools fixos, recursos compartilhados e geometria simples. O sangue não tem desmembramento nem efeitos gráficos pesados. A população limitada e o culling reduzem o custo, mas não garantem FPS em qualquer aparelho; confira o perfil Econômico no dispositivo alvo.

## Validação

Consulte `VALIDACAO.md` para os testes efetivamente executados. Regras e apresentação testadas localmente não comprovam uma partida Android real. O ambiente de desenvolvimento bloqueia UDP; **SKIP, código 77**, no teste real de LAN significa teste não executado, não conexão aprovada.
