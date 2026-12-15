# Omega X Alpha 0.1.2 — Patch 2

Continuação do projeto entregue anteriormente em `Omega-X-0.1.2-Patch`. Godot 4.6.3, GDScript e OpenGL Compatibility preservados. Android: versão 0.1.2, código interno 20. As pastas das versões anteriores permanecem disponíveis e não foram sobrescritas.

## Causas e correções

- **Faixas grossas nas montanhas:** eram malhas procedurais adicionadas com o nome `MountainFootpaths012`. A entrega anterior corrigiu sua triangulação e mudou seu material, mas não retirou as faixas. Este patch deixa de gerar essas fitas. O relevo, as estradas existentes e as rotas de navegação permanecem.
- **Figueiras fora das florestas:** a escolha anterior apenas preferia proximidade de árvores, permitindo pontos fora do bioma. Agora há uma exigência de interior de uma das três florestas reais, margem de 18 m e pelo menos seis árvores próximas em três direções. Mantidos os testes de todo o círculo de cura: inclinação, água, objetos, prédios, copas e distância entre figueiras. Uma lista validada vazia também não reativa posições antigas inseguras, tanto na Godot quanto no backend.
- **Clareiras e exportação:** seis figueiras conservadas. A criação de clareiras dentro das florestas muda o número de árvores comuns de 773 para 752. Não altera os 16.641 valores de altura do terreno, nove pisos de construções, 426 caixas de obstáculos, 85 formas convexas, 442 objetos e 35 pontos seguros de zumbis. Continuam 101 candidatos de baús, dos quais 25 interiores; 39–50 ativos nas sementes verificadas. O backend recebe o mesmo layout exportado.
- **Espectador sem controle de câmera:** o controle que emitia os movimentos de olhar era bloqueado/escondido na morte; havia também recentralização automática da orientação. O controle de observação passa a ser independente dos comandos de combate. Arrasto touch ou mouse permite 360° horizontais, com inclinação vertical limitada e sem recentralização automática nem controle do personagem observado. O aviso de tempestade também é reposicionado imediatamente para não sobrepor os dados do espectador.
- **Espectador sem sons:** as réplicas tinham áudio de arma desativado e os sons de movimento/ambiente acompanhavam o corpo morto. Agora um AudioListener3D acompanha a cabeça do participante observado. Sons posicionais de tiros e recargas confirmadas, passos por superfície, aterrissagem, planador, vento, casas, baús, fogo e oceano acompanham essa perspectiva. Um pool de dez vozes e o descarte por distância limitam o custo; tiros duplicados são descartados. O mesmo caminho funciona para bots e réplicas de jogadores/amigos. Recargas aceitas de humanos e bots são encaminhadas pela rede.
- **Saltos durante a descida:** a autoridade e a previsão local aplicavam velocidades horizontais de maneiras diferentes, acumulando erro. Havia correções instantâneas na transição de pouso e tratamento de réplicas que podia extrapolar estados aéreos antigos. Jogador e autoridade agora compartilham a integração de aceleração e frenagem; a previsão corrige o erro dentro do passo físico, com limite de velocidade. Uma única origem controla os snapshots BR das réplicas. A frenagem ao abrir o planador é gradual e o pouso não reposiciona instantaneamente o corpo. Animação original de queda com torso horizontal, braços e pernas abertos e transição para a pose do planador, nas cinco skins.
- **Bots aos saltos e presos:** deslocamento executado somente nas decisões de IA de 0,25 s, captura de pontos de rota antes de atravessar portas estreitas, destinos trocados com frequência e recuperação sem medir aproximação real do destino. Agora o movimento continua em cada tick da autoridade, com decisões espaçadas; rotas usam passagens interiores e portas reais, aproximação precisa dos pontos, destinos persistentes, giro suave e recuperação por falta de progresso. Patrulhas consideram o próximo círculo para evitar idas e voltas sem necessidade. Não há teletransporte para recuperar a navegação. Os ajustes também foram aplicados ao backend Node. Na geometria do backend, a extensão da varanda preserva a superfície de rampas explícitas para não achatá-las.

## Preservação

O patch mantém as cinco skins (Mr. Shadow, Tuneco, Martin, Kuro e Maino), o mapa, armas, músicas, emotes, inventário, consumíveis, modos, tempestade, resultados, XP, configurações e salvamentos. Remover as faixas visuais não remove o terreno nem os caminhos utilizados pela IA. O nome do aplicativo, os IDs cosméticos e os caminhos dos recursos existentes são conservados. A exportação Android padrão sem Gradle continua disponível.

## Verificação

| Execução desta entrega | Resultado |
| --- | --- |
| Cena principal: inventário, controles, morte, respawn e transições | 28/28 |
| Espectador: eventos touch reais, órbita 360°, listener, tiros, recarga e passos | 25/25 |
| Cadeia de espectadores, efeitos de morte e XP | 21/21 |
| Queda 60 Hz versus autoridade 10 Hz, perda de pacotes, pouso e poses das cinco skins | 24/24 |
| Regressão de nave, queda, planador e mundo | 36/36 |
| Florestas, figueiras, obstáculos, loot e layout validado vazio | 47/47 |
| Rotas de bots: entrar e sair das nove casas reais, sem atravessar paredes; movimento contínuo | 22/22 |
| PVP autoritativo | 500/500 |
| Interface do jogo | 63/63 |
| ENet real: anfitrião e dois clientes, nave, salto, planador, loot, combate e resultados | 40/40 |
| Backend Node: inclui 18 trajetórias pelas nove casas, recargas e conexão real de 32 sockets | 104/104 |

A partida natural acelerada passou 6/6 verificações: 26 pousos, 21 baús abertos (cinco interiores), 64 coletas, 829 tiros e 24 eliminações por armas; terminou aos 705 segundos simulados com um sobrevivente. O teste continuou a autoridade após a derrota do humano passivo, sem injetar mortes para terminar a partida. Essa bancada isolada registrou um recurso retido na desmontagem; os testes finais da cena principal, espectador e voo encerraram sem esse aviso.

As capturas OpenGL da cena principal mostram as montanhas sem faixas, as seis clareiras de cura, queda livre, planador e três ângulos do espectador. São configurações de reprodução, não uma partida humana completa. Renderização Mesa llvmpipe, 1280×720, áudio Dummy na máquina de teste. Os testes confirmam eventos, recursos sonoros, vozes reproduzindo e posição do ouvinte; não substituem uma escuta em celular físico. O fluxo touch foi exercitado por eventos enviados ao viewport real.

Registros e capturas: `docs/validacao-patch2-012/`. Os cinco GLBs foram comparados por SHA256 e permanecem byte a byte iguais aos da entrega anterior. Registros antigos em `PATCH_0.1.2.md` documentam a entrega anterior e não constituem nova execução de testes.

## Uso

Projeto completo: extrair em uma pasta nova e abrir `project.godot`. Patch compacto: fazer backup e extrair dentro da pasta do projeto **0.1.2 com o primeiro patch**, onde está `project.godot`, substituindo os arquivos. O ZIP compacto inclui apenas as diferenças; os modelos, sons e demais recursos conservados vêm da pasta existente. Compactação sem perda, sem reduzir a qualidade de imagens, modelos ou áudio.

Servidores WebSocket hospedados precisam receber o backend desta entrega. Todos os participantes devem usar o mesmo patch. Nenhum serviço externo foi publicado. Não houve medição de FPS no A07 nem instalação de APK nesta bancada.
