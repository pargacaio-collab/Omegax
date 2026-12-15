# Relatório de entrega — Omega X ALPHA 0.1.7 REBIRTH

Este relatório diz o que foi feito, o que foi testado e o que **não** foi testado. Os números de teste vêm de execuções reais neste ambiente (Linux, Godot 4.7.2 headless/Xvfb), não de estimativas.

## 1. Base e backup

- Origem: `OmegaX-0.1.6-Hotfix6-Transicao-1`, guardada intacta em `OmegaX-0.1.6/`.
- Nenhum modo, sistema, salvamento ou recurso foi removido. Battle Royale, Zumbis, LAN/online, armário, loot, voo/planador, espectador e progressão continuam lá.
- Android: versão `0.1.7`, código `37`.

## 2. O que mudou

### Rede (protocolo `0.1.7-r1`)
- Poses binárias (PoseCodec) a 20 Hz, interpolação com buffer e correção explícita de posição pelo anfitrião.
- Canais ENet confiáveis e não confiáveis separados (5 canais). Ping e qualidade da conexão aparecem no HUD.
- Battle Royale: o estado lento vai separado do movimento. Medido localmente, o tráfego caiu de cerca de 221 KB/s para 41 KB/s.
- Erro do salto do convidado: de 1,92 m para 0,39 m no teste com dois processos.
- Validação de posição no servidor mais rígida: aceita no máximo 0,6 m abaixo do chão.

### Personagens e animação
- Nove skins com malha nova gerada no Blender: subdivisão Catmull-Clark, 34–55 mil triângulos e LOD automático.
- Tuneco, Martin, Mr. Shadow, Kuro e Maino foram reconstruídos. Void, Zero, Raven e Vex são novos.
- Lobby: cada personagem tem a sua pose, montada por IK de braço. O ciclo de 12 s tem respiração, troca de peso, uma olhada para o lado e um gesto de tédio próprio de cada um.
- Retratos e ícones do armário foram renderizados de frente, centrados e com o mesmo enquadramento.
- Consumíveis seguem o encaixe real da mão nas 9 skins.

### Mundo e gráficos
- Árvores esculpidas no Blender (carvalho, pinheiro e bétula), em três níveis de detalhe:
  - **alto:** presets Alto e Ultra;
  - **perto:** preset Equilibrado;
  - **longe:** distância e preset Mínimo.
- Terreno com rocha triplanar: acabaram as faixas esticadas nas encostas.
- Presets gráficos Mínimo, Equilibrado, Alto e Ultra, com limite de FPS separado. O Equilibrado mantém as sombras do sol desligadas, pensando no Galaxy A07.

### HUD e interface
- HUD minimalista de vidro: painéis arredondados, botões redondos, barras finas, hotbar com faixa de raridade.
- Minimapa com moldura limpa e bússola em pílula.
- Painéis e botões do lobby redesenhados.

### Câmera
- **Corrigido:** encostado numa parede dentro de casa, o personagem sumia e a câmera virava primeira pessoa. Agora, sem espaço lateral, a lente sobe por cima da cabeça e o personagem esmaece por dithering.

### Diagnóstico
- Hub de diagnóstico desligado por padrão. Mostra FPS, tempo de quadro, chamadas de desenho, memória, rede e câmera.
- Exporta relatório de bug em JSON para `user://relatorios`, sem tokens nem dados pessoais.
- Desligado, o hub não cria interface nem roda por quadro. Ele só confere a configuração a cada 0,5 s e liga na hora quando o jogador ativa.

## 3. Bugs pedidos no prompt

| Bug | Situação |
| --- | --- |
| Câmera em 1ª pessoa / personagem some na parede | Corrigido. Teste `camera_wall_017`: 9/9. |
| Mãos invertidas, braços deformados, consumíveis fora do lugar | Mãos e consumíveis corrigidos nas 9 skins: `consumable_simple_hold` 1308/1308, `animation_layers_015` 801/801. |
| Aviso de tempestade errado na nave ou fora do minimapa | Testes de tempestade iguais aos da 0.1.6 (todos os que passavam continuam passando). Validado só por teste automático, não numa partida real. |

## 4. Testes — comparação real 0.1.6 × 0.1.7

A suíte inteira rodou nas duas versões com o mesmo limite de 120 s por teste.

| Versão | Testes | Passam | Falham | Estouram o tempo |
| --- | --- | --- | --- | --- |
| 0.1.6 (original) | 181 | 106 | 56 | 19 |
| 0.1.7 (entrega) | 185 | 112 | 55 | 18 |

- **Melhoraram:**
  - `animation_layers_015` falhava e agora passa;
  - `cosmetics_009` estourava o tempo e agora passa.
- **Novos (todos passam):**
  - `camera_wall_017`;
  - `rebirth_pose_codec_017`;
  - `rebirth_diagnostics_017`;
  - `rebirth_diagnostics_toggle_017`.
- **Regressões achadas na varredura e corrigidas:**
  - `atmosphere`;
  - `battle_royale_012`;
  - `materials`;
  - `room_registry`;
  - `audio_render_015`: o teste capturava a cauda do som anterior somada ao som medido. Na 0.1.6 ele já media 0,94 de pico, contra um limite de 0,95, para um arquivo de pico 0,68. Agora o teste espera o mixer silenciar antes de medir, com os mesmos limites por arquivo (6/6 execuções aprovadas). O hub de diagnóstico também passou a ficar leve quando desligado.

  Todas foram rodadas de novo depois da correção.
- **Falhas que já existiam na 0.1.6 e continuam iguais:** a maioria verifica textos, números ou arquivos de versões antigas, não um defeito visível no jogo. Não foram mascaradas nem apagadas.

  `audio`, `bot_ai_014`, `camera_modes`, `consumable_rear_grip_correction_015`, `direct_peer`, `features_004/005/007/008`, `flight_world_012`, `grass_distance_008`, `houses_008`, `hud_011`, `integration_011`, `lan_discovery`, `landscape_008`, `launcher_online_flow_016`, `loading_barrier_hotfix3_016`, `loading_world_patch3/patch4`, `lobby_009/010/011_data`, `lobby_integration_016`, `models_010/011`, `movement_006/011`, `network_social_009`, `online_room_wire_016`, `player_input_gate_009`, `player`, `remote_player`, `session_005`, `session_retry`, `ship_patch4`, `spectator_audio_orbit_patch2`, `spectator_patch`, `spectator_ui_audio_014`, `terrain`, `time_rules_011`, `ui_patch_012`, `ui_results_012`, `view_hands_patch6`, `water_audio_integration`, `water_impacts_008`, `water`, `weapon_audio_hotfix_015`, `weapon_effects`, `weapon_model`, `weapons_005`, `world_009`, `world`, `zombie_world_007`, `zombies_rewards_012`.
- **Estouram o tempo tanto na 0.1.6 quanto na 0.1.7:** em geral, testes de rede ou interface longos demais para 120 s em modo headless.

  `direct_battle_lifecycle_016`, `direct_zombies_007`, `integration_009`, `lan_lobby_006`, `launcher`, `lobby_011_ui`, `loot_hands_feed_patch3`, `match_ui_009`, `network_011`, `network_012`, `online_touch_dialog_016`, `online_world`, `pvp_network_012`, `storm_map_015_p2`, `storm_ocean_revision_015`, `ui_modes_010`, `vpn_lobby`, `zombie_ui_007`.

Também foram feitas checagens visuais por captura de tela: HUD, lobby, armário, poses das 9 skins, câmera na parede, árvores e encostas.

## 5. Limites honestos

- **Não** houve teste em aparelho físico, nem exportação e instalação do APK. A meta de 30 FPS no Galaxy A07 **não foi medida**.
- Os personagens são procedurais. Melhoraram muito em relação à 0.1.6, mas ainda ficam abaixo de skins feitas à mão por artistas profissionais.
- O backend online não foi publicado nem testado contra um servidor externo. A rede foi testada com processos locais (anfitrião e convidado na mesma máquina), sem perda ou latência reais de internet móvel.
- Os testes que já falhavam ou estouravam o tempo na 0.1.6 não foram consertados nesta versão.
- O jogo **não** está livre de bugs.

## 6. Próximos passos sugeridos

1. Exportar o APK e medir FPS e temperatura no Galaxy A07, com o hub de diagnóstico ligado, em cada preset.
2. Fazer uma partida online real entre dois celulares em redes diferentes e exportar o relatório de bug de cada um.
3. Atualizar ou aposentar os testes históricos que verificam textos e números de versões antigas.
4. Se houver orçamento, revisar os personagens com um artista 3D usando as malhas atuais como base.
