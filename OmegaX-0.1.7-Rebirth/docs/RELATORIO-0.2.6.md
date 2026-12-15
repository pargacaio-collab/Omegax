# Omega X — Relatório da 0.2.6 (troca de arma pela barra)

Android: versão 0.2.6, código 46. Protocolos sem mudança (LAN `0.1.9-r2`, servidor `0.1.6-r2`).

## 1. O que acontecia

No celular, tocar num espaço da barra de armas às vezes não trocava a arma, principalmente no meio da partida.

## 2. Por que os testes anteriores não pegavam

As correções da 0.2.1, 0.2.2 e 0.2.3 trataram causas reais dentro do jogo: camadas da tela engolindo o toque, bloqueio de controles preso, botões por cima da barra, previsão online. Mas todos os testes simulavam um toque "perfeito": encostar bem no centro do espaço e soltar normalmente. Num computador isso sempre funciona.

Nesta versão foram simulados de novo, numa partida real, todos os estados que restavam, e as trocas funcionaram em todos (20 de 20):

- andar com o joystick e mexer a câmera ao mesmo tempo;
- atirando;
- recarregando;
- mirando;
- curando;
- toques muito rápidos;
- toque e soltura no mesmo quadro;
- três tamanhos de tela de celular;
- o caminho completo nave → queda → planador → pouso.

Por isso a investigação passou para o próprio Android. Foi lido o código do Godot 4.7.2 que entrega os toques no Android (`android_input_handler.cpp` e `GodotGestureHandler.kt`).

## 3. Causa encontrada

- **Faixa de gestos do Android.** O APK roda em tela cheia (modo imersivo, `screen/immersive_mode=true`). Nessa versão de tela a barra de armas fica a cerca de 2 a 8 mm da borda de baixo, a faixa que o Android vigia para o gesto de "ir para a tela inicial".
- **Cancelamento de todos os dedos.** Se o dedo mexe um pouco ao tocar ali, o Android toma o toque para o gesto. O jogo então recebe um *toque cancelado*, e o Godot cancela todos os dedos de uma vez (`AMOTION_EVENT_ACTION_CANCEL` vira `_cancel_all_touch()`).
- **A troca esperava a soltura.** O jogo só trocava a arma quando o dedo **soltava normalmente**. Um toque cancelado era ignorado de propósito (havia até um teste da 0.0.5 exigindo isso).
- **Alvo pequeno.** Cada espaço tem cerca de 6 mm no celular, e entre eles há uma fresta de cerca de 0,5 mm. Um dedo que caía na fresta, ou logo abaixo do espaço (entre ele e a borda), virava toque de câmera.

O teste novo reproduz isso no código antigo: **5 de 15** verificações passam, e a falha do toque cancelado aparece.

## 4. Correção

Tudo em `scripts/game_hud.gd`.

- **A troca acontece ao encostar.** `_hotbar_touch` é a primeira coisa que o HUD atende. A arma troca no instante em que o dedo encosta no espaço. A soltura ou o cancelamento desse dedo é só descartado, então nem repete a troca nem aciona outra coisa. Com o inventário aberto, encostar não troca sozinho: lá o toque continua servindo para arrastar e reorganizar.
- **Área de toque tolerante** (`hotbar_slot_at`). Fora do espaço exato, também contam:
  - a fresta entre dois espaços (vale o mais perto);
  - uma margem curta em volta;
  - a faixa até a borda da tela.

  Essa margem nunca toma o toque de outro botão (`_other_control_at`): INVENTÁRIO, COLETAR/USAR/GRANADA, botões de combate e joystick, painéis e camada da partida.
- **Sinal de recusa.** Se a troca for recusada (espaço vazio, caído), o espaço pisca em vermelho por um instante. Assim dá para ver que o toque chegou e que o jogo é que não tinha o que equipar.

## 5. Testes

Executados no computador de testes (Godot 4.7.2, Linux). **Não testado num celular real**: o gesto do Android foi simulado com o mesmo evento que o Godot gera no celular (toque cancelado).

- `tests/hotbar_android_026_test.gd` (novo):
  - com a correção: **15/15**;
  - com o código antigo: **5/15**.

  Cobre:
  - toque cancelado pelo Android;
  - cancelamento geral com o joystick seguro;
  - dedo que escorrega para cima;
  - fresta entre espaços;
  - toque logo abaixo e logo acima do espaço;
  - o botão INVENTÁRIO ao lado não vira espaço;
  - soltar não desfaz a troca;
  - espaço vazio pisca;
  - o inventário aberto continua com arrastar.
- `tests/inventory_005_test.gd`: a regra antiga "toque cancelado não troca" foi trocada pela nova ("encostar troca uma vez; cancelar ou soltar fora não troca de novo nem para outra arma"): 61/61.
- Testes de toque, HUD e inventário:
  - hotbar_touch_023 14/14, hud_touch_hotfix 41/41, hud_011 5768/5768, hud_customization_008 59/59;
  - hud_drag_visibility_fix 50/50, controls_011 26/26, locomotion_controls_006 72/72, match_ui_009 50/50;
  - online_touch_dialog_016 8/8, knife_combat_021 26/26, consumable_stage_015 33/33, loot_runtime_011 24/24;
  - os de espectador também passaram (lista na seção 6).
- Varredura completa: ver seção 6.

## 6. Varredura completa

- 224 arquivos de teste, rodados em 3 frentes ao mesmo tempo.
- **219** passaram direto.
- 5 falharam só com a máquina sobrecarregada. Rodados de novo sozinhos (ou em par, para os de rede), todos passaram:
  - `online_world` 18/18;
  - `render_budget_019` 32/32;
  - `online_room_wire_016` 12/12;
  - `launcher_online_flow_016` 3/3;
  - `loading_barrier_hotfix3_016` 4/4.
- Os testes de espectador também passaram: hud_spectator_p2_015 30/30, spectator_inventory_p2 29/29, spectator_action_p2 7/7, spectator_patch 21/21, pvp_spectator_p2 11/11, pvp_observed_hud_p2 12/12.

## 7. O que ainda pode acontecer

- **A troca recusada de propósito.** Isso continua igual, porque é a regra do jogo, e agora o espaço pisca em vermelho:
  - espaço vazio;
  - jogador caído ou eliminado;
  - partida encerrada;
  - inventário ou mapa grande aberto por cima.
- **Celular real.** Esta versão não foi testada num celular real. Se ainda falhar, o que ajuda a achar a causa:
  - o espaço piscou vermelho ou não;
  - o modo (solo ou sala online);
  - o que estava acontecendo na hora.
