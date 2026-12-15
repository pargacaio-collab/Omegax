# Omega X — ALPHA 0.2.2 (hotfix da 0.2.1)

Android: versão 0.2.2, código 42 (atualiza por cima da 0.2.1 assinada com a chave fixa).
Protocolos sem mudança: IP/LAN `0.1.9-r2`, online `0.1.6-r2`.

## 1. O que foi pedido e o que foi feito

| Pedido | O que mudou | Onde |
| --- | --- | --- |
| Parede das construções tremendo | As paredes laterais dos prédios (laboratório, bunker, usina…) agora ficam entre a frente e o fundo, sem dividir o mesmo plano nos cantos. Postes de cerca repetidos no mesmo ponto foram removidos. Varanda e janela do sótão das casas não encostam mais no piso/parede no mesmo plano. | `scripts/poi_sites_019.gd`, `scripts/abandoned_settlements.gd` |
| Baús dentro das construções virados para a parede | A frente do baú olha para o lado de onde o jogador chega (porta/entrada). | `scripts/poi_sites_019.gd` (`facing_yaw`), `scripts/loot_layout_012.gd` |
| Armas com peça solta / pouco realistas | Pés da alça da arma pesada encostam na tampa; mira frontal com base; janela de ejeção, alavanca de manejo, trilhos, bandoleira e tampas da luneta nas armas. Em 1ª pessoa a arma fica mais perto e baixa, levemente virada: a coronha deixa a tela por baixo (antes aparecia um "bloco preto" solto); depois foi subida 1,5 cm para a palma da mão direita continuar aparecendo na tela. Todas abaixo de 3000 triângulos. | `tools/rebirth/build_weapons_021.py`, `art/weapons_021/`, `scripts/simple_gun.gd` |
| Arma do coelho no ícone | Ícone e camadas adaptáveis refeitos com o rifle novo (o antigo fica em `icone_original/icone_ate_0.2.1.png`). | `art/icon*.png` |
| Troca de arma que não troca | Nos testes locais a troca funcionou em todos os casos (toque simples, atirando, andando, recarregando, depois da faca, usando escudo, mirando, com luneta, em 16:9, 20:9 e 4:3). A causa encontrada está no jogo em rede: um pacote do servidor feito **antes** do toque chegava **depois** dele e desfazia a troca. Agora a troca prevista é mantida até o servidor confirmar (no máximo 1,5 s). | `scripts/stage_one_011.gd`, `tests/switch_prediction_022_test.gd` |
| Som de areia estranho | A areia tinha o mesmo som da terra. Agora tem 3 passos próprios: grãos secos e macios. | `audio/omega_022/sand_step_*.wav`, `scripts/movement_audio.gd`, `scripts/world_audio_012.gd` |
| Zumbis ouvidos dentro de casas | Dentro de uma casa ou prédio, zumbi de fora não é ouvido; se ele entra na mesma construção, soa normal; se chega perto da porta (até 4,5 m), soa um pouco abafado. Gemido que já tocava para quando o jogador entra. | `scripts/indoor_acoustics_022.gd`, `scripts/zombie_audio.gd` |
| Som da nave não parece propulsor | Laço novo de 8 s: jato contínuo, rugido que respira devagar, ar saindo do bocal e um leve zumbido de turbina. | `audio/omega_014/flight_ship_engine.wav` |
| Som interferindo no mar | O fundo do mar era um ruído grave (35–380 Hz) sempre ligado, que no celular vira um ronco parecido com motor. Ele saiu; o mar agora é quase só as ondas e a espuma. | `tools/rebirth/audio021/ocean_calm.py` |
| Som novo da tempestade | Laço novo de 12 s: vento energizado rodopiando, zumbido elétrico grave pulsando, trovões ao longe e estalos. Dentro da tempestade ele toca cheio; do lado seguro cresce perto da parede. Choque novo ao levar dano. | `audio/match_012/storm_energy.wav`, `audio/omega_015/storm_hit.wav`, `scripts/storm_presentation_012.gd` |
| Efeito novo dentro da tempestade | A chuva roxa antiga foi trocada por energia roxa girando nas bordas, riscos de vento finos cruzando a tela, véu violeta pulsando e clarões curtos. | `shaders/storm_rain_013.gdshader` |
| Sons marcantes quando a tempestade se forma | Alerta quando a zona nova aparece (subida + acorde grave + brilho), alerta diferente quando ela começa a fechar (pulso duplo descendo) e tique em cada um dos 5 últimos segundos antes de fechar. Inspirados no clima de battle royale, sem copiar sons de outro jogo. | `scripts/match_ui_009.gd`, `audio/omega_014/storm_warning.wav`, `audio/omega_022/storm_shrink.wav`, `audio/omega_022/storm_tick.wav` |
| X nas telas de carregamento | X do Omega X à direita (no meio, com o celular em pé), com brilho pulsando e uma faixa de luz correndo pelas hastes. Vale para o lobby e para as partidas. | `scripts/loading_x_022.gd`, `scripts/scene_loader.gd` |
| Animação de escudo e kit em 3ª pessoa (refeita depois da 1ª versão ficar ruim) | A 1ª versão tinha a garrafa encostada nas costas da mão (mão aberta, parecia flutuar), a garrafa tapando o rosto todo e o kit pendurado no quadril como mala. Refeito: **escudo** — pegada como na vida real: a palma encosta no lado de fora da garrafa, os dedos (indicador junto) fecham em volta pela frente e o pulso/antebraço vêm do lado do corpo (numa versão intermediária os dedos apontavam para o próprio peito, com o pulso na frente da garrafa: mão "ao contrário"); sobe em pé até o peito, deita com o gargalo encostado na boca, a cabeça vai para trás e o corpo inclina de leve; dá goles e no fim abaixa. No **escudo grande** a mão esquerda apoia a garrafa por baixo (é pesada). **Kit médico** — o kit fica em pé apoiado na palma direita aberta, na frente da barriga; a mão esquerda pega o curativo no kit (dois toques), leva ao peito e esfrega em círculos, em ciclos de 1,8 s; tronco curvado e olhar no kit. Só da cintura para cima: dá para andar e agachar, e cancelar volta ao normal na hora. Mãos e antebraços não atravessam a garrafa nem o kit em nenhum momento (5 skins, em pé e agachado). Não foi possível assistir vídeos daqui; os movimentos foram feitos a partir da descrição dessas animações simples, sem copiar animações de outro jogo. | `scripts/skin_avatar.gd` |
| Som de cura enquanto usa | Escudo: borbulhas, brilho cristalino subindo e zumbido de energia. Kit: pano/gaze sendo enrolado, cliques de fita e um zumbido quente. Tocam enquanto o item está em uso (também para outros jogadores e bots por perto) e param na hora em que o uso termina. | `scripts/heal_loop_022.gd`, `audio/omega_022/*_use_loop.wav` |

Todos os sons novos são síntese própria (`tools/rebirth/audio022/hotfix_022.py`), sem gravações de terceiros. O banco passou de 148 para 155 efeitos (`audio/SFX_018.json`).

## 2. Imagens de conferência

`docs/validacao-022/`: escudo e kit em pé e agachado (frente e lado, 4 momentos), efeito novo da tempestade e tela de carregamento com o X. `docs/validacao-021/armas_hotfix.png`: armas novas.

## 3. Testes novos

- `tests/switch_prediction_022_test.gd` — pacote antigo não desfaz a troca; confirmação e expiração.
- `tests/zombie_indoor_audio_022_test.gd` — todas as casas e prédios: dentro ouve dentro e a porta, não ouve longe nem atrás da parede.
- `tests/storm_alerts_022_test.gd` — alertas de formação, fechamento e tique; efeito novo.
- `tests/consumable_anim_022_test.gd` — 5 skins: gargalo na boca, garrafa inclinada, dedos fechados, mão esquerda no escudo grande, kit em pé na palma na frente da barriga, mão esquerda trabalhando, braços sem esticar, som de cura local e de outros jogadores.
- Testes ajustados: `consumable_simple_hold_hotfix_015` (agora aceita animação só da cintura para cima), `models_011` (a garrafa sobe até a boca em vez de ficar parada), `test_audio_018.py` (155 sons, 14 laços), `chest_patch2_015` e `weapon_locomotion_006`.
- `consumable_rear_grip_correction_015` (sem mudar o teste): 3.339.516 pontos da mão conferidos e 17.460 checagens de antebraço — 0 atravessando a garrafa ou o kit.

## 4. Varredura

Todos os 220 testes Godot rodados em 3 filas paralelas: 214 passaram de primeira. Os 6 restantes:

- `audio_system_014` (153/154) e `flight_patch2` (23/24): sensíveis a máquina carregada; rodando sozinhos passam (154/154 e 24/24), como já acontecia na 0.2.1.
- `online_room_wire_016`, `launcher_online_flow_016` e `loading_barrier_hotfix3_016`: precisam de dois processos (anfitrião + convidado); com `tests/run_pair_016.sh` passam (12/12, 3/3 e 4/4).
- `view_hands_patch6` (1864/1936): falha de verdade causada pelo hotfix das armas (a palma direita saía da tela em 1ª pessoa). Corrigido subindo a arma 1,5 cm: 1936/1936, e os testes de armas seguem passando (`weapon_polish_008` 18478/18478, `weapon_geometry_015` 507/507, `knife_016` 23798/23798…).

Depois da animação refeita: `consumable_anim_022` 118/118, `consumable_rear_grip_correction_015` 0 atravessando, `consumable_simple_hold_hotfix_015` 1389/1389, `animation_layers_015` 801/801, `consumable_hands_015` 162/162, `consumable_stage_015` 33/33, `consumable_camera_p2` 60/60, `models_011` 220/220, `remote_player` 36/36, `spectator_action_p2` 7/7, `pvp_spectator_p2` 11/11.
Servidor Node: 198/198. Áudio (pytest): 8 passaram.

## 5. Limites honestos

- Nada foi testado num celular: os sons não foram ouvidos num alto-falante de verdade e o FPS do efeito novo da tempestade não foi medido no aparelho (o efeito usa 3 camadas de ruído por pixel, sem texturas).
- A troca de arma: o defeito não apareceu nos testes locais; a correção trata a causa encontrada no jogo em rede. Se continuar acontecendo, vale dizer em qual modo (sozinho com bots, online ou LAN) e em que situação.
- As animações foram feitas por código (sem vídeo de referência) e conferidas em imagens de frente e de lado; podem precisar de ajuste fino depois de vistas no jogo em movimento.
- O jogo **não** está livre de bugs.
