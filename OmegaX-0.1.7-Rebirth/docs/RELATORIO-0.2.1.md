# Omega X — Relatório ALPHA 0.2.1

Versão Android 0.2.1, código 41. Protocolo da rede local/IP: `0.1.9-r2` (sem mudança). Servidor online: versão e protocolo `0.1.6-r2` (sem mudança; campos novos são opcionais e servidores/clientes antigos os ignoram). O backup da 0.1.6 continua intacto em `OmegaX-0.1.6/`.

Imagens de conferência desta versão: `docs/validacao-021/`.

## 1. Correções pedidas

| Pedido | O que foi feito | Como foi conferido |
|---|---|---|
| Nuvens 3D baixas feias | Os blocos de nuvem sobre o mapa saíram; ficam as nuvens do céu. | teste e foto |
| Baús dentro das construções enterrados | A altura de pisar considera o piso do laboratório, bunker e usina; o baú interno nasce sobre o piso (solo, LAN e servidor). | `indoor_chests_021` |
| Tracinho escuro nos botões redondos (COLETAR, ABRIR, GRANADA) | Raio do canto corrigido; não sobra faixa central de largura zero. | teste de pixel `hud_seam_021` |
| Som da nave estourado | Zumbido suave + sopro de ar (CC0), mais baixo. | teste de áudio |
| Troca de arma no inventário falhando | Toques "presos" (soltura perdida) são descartados; toque lento ou na borda ainda troca. | `input_switch_grenade_021` |
| GRANADA lança a granada errada | Lança a granada na mão ou a última escolhida (comum ou impulso); o botão mostra o tipo e a quantidade. | `input_switch_grenade_021` |
| Placa roxa plana embaixo dos cristais | Removida. | `marker_horde_021` e foto |
| Marcador do mapa pequeno | 90 m de altura e 3,2 m de grossura por padrão (ajustável 30–140 m e 1,5–6 m), halo suave, engrossa com a distância para continuar visível de longe, nome e distância sempre legíveis. Quem tinha o tamanho antigo salvo recebe o novo uma vez. | `marker_horde_021`, `hud_011`, foto |
| Zumbis da Floresta Corrompida fora do minimapa | Causa: a horda só existia no Battle Royale. Agora também mora na floresta no modo livre (solo, LAN e servidor) e aparece no minimapa como os zumbis comuns. No modo de ondas e no PvP ela continua fora (travaria o fim das ondas). | `marker_horde_021` (cena real, modo livre e BR) |
| Som do mar tocando na nave do Battle Royale | Medido: a 110 m de altura o mar tocava no volume máximo (a regra só via a distância da costa). Agora o mar some acima de ~45 m do chão/água e volta suave ao descer. | `nature_021` (cena real) |
| Nomes andando no minimapa | O nome do local não é mais empurrado para a borda; o rótulo de casas usa uma grade fixa no mundo. | `minimap_labels_021` |

## 2. Novidades

- **Instalação de conteúdo:** tela própria (X do Omega X ao fundo, "INSTALANDO CONTEÚDO" e barra com a porcentagem exata); som mudo durante ela.
- **Armas antigas e facas refeitas no Blender**, envelopes e emotes novos, **asa-delta nova** (2432 triângulos, mesmas 8 cores e pontos das mãos).
- **Faca estilo CS:GO:** golpe rápido (40, combo 25), golpe forte com o botão de mira (65), pelas costas (90 / 180), inspeção ao recarregar, corrida um pouco mais rápida com a faca. Mesmas regras no solo, LAN e servidor.
- **Bots x zumbis corrompidos** se enxergam e se atacam (solo, LAN e online). **Navegação dos bots refeita** com os locais novos (0 trechos atravessando paredes; eram 73).
- **Modelos novos:**
  - baú "Relicário Omega" roxo místico (runas e cristais acesos, X do Omega na fechadura; mesma área e mesma animação de abrir);
  - pedras facetadas, arbustos em tufos (um com flores) e carros arredondados com vidros por fora da lataria (corrigido o vidro com a cor do carro);
  - casas comuns com cores pastel, telhados variados, venezianas, floreiras, calhas, chaminé, porta colorida, plaquinha e água-furtada.
  - Colisões de casas, carros e pedras **sem mudança**.
- **Árvore de cura nova:** casca prateada-lilás, copa lavanda, cachos pendentes de flores de luz que balançam, frutos de luz, coração de cristal girando, veios roxos vivos e **aura roxa de cura** (brilho em volta da copa, cortina de luz no raio de cura de 8 m, faíscas subindo e pétalas de luz caindo). Queimando, a aura some. A regra de cura e a colisão não mudaram.
- **Sons novos (síntese própria, `tools/rebirth/audio021/`):**
  - mar calmo da praia (laço de 20 s no lugar do chiado de 3 s);
  - zumbido místico de cura vindo da árvore quando se chega perto (até 30 m);
  - Floresta Corrompida: zumbido grave, grilos e brilhinhos de vaga-lume, bem baixo;
  - florestas comuns: folhas e passarinhos, bem baixo.
- **Clima da Floresta Corrompida:** faíscas roxas flutuando em volta do jogador e neblina levemente roxa ao entrar.

## 3. Desempenho

Medido no computador de desenvolvimento com `tools/profile_br_021.gd` (processador, partida BR real com bots). Serve para comparar; **não é o FPS de um celular**.

| Medida | Antes das otimizações | Depois | Com todo o conteúdo novo |
|---|---|---|---|
| Quadro p95 | 17,4 ms | 11,6 ms | ~10,6 ms |
| Quadro mais lento | 22,7 ms | 13,1 ms | 11–17 ms (oscila entre execuções) |
| Quadro médio | — | — | 6,9 ms |

O que foi feito:
- bots pensam/andam em 5 grupos, um por quadro, e a atualização da tela tem quadro próprio (fim das travadinhas a cada 0,1 s);
- bots visuais parados no chão são atualizados em 3 quadros;
- lobby parado por 10 s desenha a 30 FPS (esquenta menos); qualquer toque devolve o limite escolhido;
- skins, armas, emotes e asas pré-carregados na tela de carregamento (primeiro clique no armário: ~80 ms em vez de ~220 ms no computador de teste);
- faíscas das árvores de cura e da Floresta Corrompida só são simuladas perto do jogador;
- casas novas: 29.220 triângulos no total (orçamento de 30 mil); flores de luz da árvore: 3.608 triângulos compartilhados pelas 6 árvores; aura e flores somem de longe no gráfico Mínimo.

## 4. Testes

- Testes novos desta versão: `indoor_chests_021`, `hud_seam_021`, `install_screen_021`, `bot_navigation_021`, `bots_zombies_021`, `knife_combat_021`, `input_switch_grenade_021`, `lobby_warmup_021`, `bot_slices_021`, `idle_throttle_021`, `minimap_labels_021`, `chest_model_021`, `chest_open_021`, `marker_horde_021`, `nature_021`; no servidor `knife021`, `bot_navigation021`, `bots_zombies021`.
- Testes antigos ajustados só onde a regra mudou de propósito (modo livre com a horda corrompida; árvore com peças novas no teste de orçamento; contagem de sons no teste de áudio).
- Resultado da varredura completa: ver a seção 6.

## 5. Limites honestos

- O APK é compilado no GitHub Actions, mas **não foi instalado nem testado em aparelho físico**. O FPS no celular **não foi medido**.
- Os sons foram conferidos por máquina (formato, níveis, emenda dos laços); **não foram ouvidos** num celular.
- Os testes `online_room_wire_016`, `launcher_online_flow_016` e `loading_barrier_hotfix3_016` precisam de dois processos; sozinhos falham, como antes; em dupla (`tests/run_pair_016.sh`) passam.
- Nos modos ondas e PvP de zumbis não há horda corrompida (ela existe no modo livre e no Battle Royale).
- Os identificadores internos (nomes de arquivos e classes antigas como `fig`) foram mantidos para não quebrar salvamentos e rede.
- O jogo **não** está livre de bugs.

## 6. Varredura completa

Todos os 216 testes Godot rodaram em 3 fatias paralelas (xvfb, limite de 180 s cada):

- **207 passaram** de primeira.
- **3** são testes de dois processos (`online_room_wire_016`, `launcher_online_flow_016`, `loading_barrier_hotfix3_016`). Em dupla passaram: 19/19 + 12/12, 29/29 + 3/3 e 6/6 + 4/4.
- **2** falharam só pela disputa de CPU da varredura paralela e passaram sozinhos: `online_world` 18/18 e `flight_patch2` 24/24.
- **4** mostraram problemas e foram corrigidos:
  - `ship_patch4` (11/12, falha intermitente, depende da rota sorteada). O salto automático da nave às vezes acontecia um passo depois do ponto escolhido, já colado na margem da praia. **Correção no jogo e no servidor:** o ponto de salto só é aceito se o trecho logo à frente também for terra. Em 400 rotas sorteadas, nenhuma saiu da margem. Resultado: 12/12 em 4 execuções seguidas.
  - `input_switch_grenade_021` (3/18) e `knife_combat_021` (24/26) dependiam da rota sorteada: o jogador do teste caía da nave direto no mar. **Correção no teste:** o jogador é posto num ponto de pouso em terra e protegido. Resultados: 18/18 (3 execuções) e 26/26.
  - `avatar_patch_015` (93/94): o emote "Torcida" novo tem um instante com o braço direito parado, justo onde o teste olhava. **Correção no teste:** ele observa 1,2 s. Resultado: 94/94.
- Depois das correções: voo (`flight_patch2` 24/24, `flight_stability_patch` 22/22, `flight_world_012` 36/36), `game_prepare_020` 15/15 e servidor Node 198/198.
- Áudio (pytest): 8 passaram, com 612 subtestes.
