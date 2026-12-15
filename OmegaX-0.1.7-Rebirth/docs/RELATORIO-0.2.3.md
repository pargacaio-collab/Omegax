# Omega X — Relatório da 0.2.3 (correções)

Android: versão 0.2.3, código 43. Protocolos sem mudança (LAN `0.1.9-r2`, servidor `0.1.6-r2`).

Foco desta versão: o toque na barra de itens (inventário) que parava de funcionar no meio da partida, a instalação de conteúdo que voltava a cada abertura, opções que não ficavam salvas, o som da areia alto demais e o som do kit médico.

## 1. Toque na barra de itens travando no meio da partida

### O que foi investigado

Todo o caminho de um toque num espaço da barra, do Android até a troca de arma:

| Camada | O que podia engolir ou recusar o toque |
|---|---|
| Tela da partida (`match_ui_009.gd`) | Recebe o toque **antes** do HUD. Engolia qualquer toque em cima de um controle dela (mapa, estatísticas, chat, emotes, esquadrão) e qualquer toque enquanto um dedo dela estivesse "preso". |
| Bloqueio dos controles (`input_blocked`) | Liga por muitos motivos: chat com foco, mapa grande, painéis, carregamento, pausa, morte e fim de partida. Com ele ligado, o HUD cancelava **todo** toque, inclusive na barra. Se algum desses motivos não desligasse, a barra morria até o fim da partida. |
| HUD (`game_hud.gd`) | Os botões COLETAR/ABRIR, USAR e GRANADA aparecem e somem durante a partida e eram testados **antes** dos espaços da barra: num HUD personalizado em que encostassem na barra, o toque virava "coletar" ou "usar" em vez de trocar de arma. |
| Inventário (`stage_one_011.gd`, `battle_local_012.gd`, `stage_authority_011.gd`) | Só recusa espaço vazio, jogador morto/caído ou partida encerrada (correto). |

### Correção

- **A barra vem primeiro no HUD:** um toque num espaço da barra é sempre troca de arma, mesmo que COLETAR/USAR/GRANADA estejam encostados nela.
- **A tela da partida nunca engole um toque na barra** quando não há painel de verdade por cima (resultado, morte, convite, emotes, esquadrão, mapa grande, carregamento ou pausa). Dedo "preso" e controles encostados na barra deixam de levar a troca junto.
- **A barra não depende mais do bloqueio geral dos controles.** Ela só exige o que a troca precisa: estar vivo, jogo sem pausa, sem editor de HUD e sem painel por cima. Assim, se algum motivo do bloqueio ficar preso, a troca de arma continua.
- Com outro dedo na tela (mover/mirar) e o bloqueio preso, as trocas também funcionam.

### Testes

- `tests/hotbar_touch_023_test.gd` (novo, partida real de Battle Royale com toques de dedo): **14/14**. Com o código antigo, o mesmo teste falha em 8 de 13 verificações (bloqueio preso, botão encostado na barra, controle da partida por cima da barra, dedo preso).
- `input_switch_grenade_021` 18/18, `hud_011` 5768/5768, `hud_touch_hotfix` 41/41, `hud_customization_008` 59/59, `hud_drag_visibility_fix` 50/50, `match_ui_009` 50/50, `spectator_inventory_p2` 29/29, `pvp_observed_hud_p2` 12/12, `hud_spectator_p2_015` 30/30, `minimap_020` 8/8, `minimap_installed_patch4` 24/24, `online_touch_dialog_016` 8/8, `player_input_gate_009` 17/17, `tablet_input_hotfix3_016` 4/4, `inventory_005` 61/61, `hud_004` 19/19.

## 2. Instalação de conteúdo voltando a cada abertura

### Causas encontradas

1. A marca de "conteúdo instalado" guardava **um único** perfil gráfico e também o **nome da placa de vídeo**. Trocar a qualidade no lobby (Mínimo ↔ Equilibrado), ou o driver do celular informar o nome da GPU de outro jeito, invalidava a marca e a instalação inteira voltava.
2. Os arquivos de configuração eram gravados apagando e reescrevendo o arquivo. Se o Android fechasse o jogo nesse instante (deslizar para fechar, falta de memória), o arquivo ficava vazio: na abertura seguinte a marca sumia e as opções voltavam ao padrão.

No computador de testes (abrir → instalar → fechar → abrir), a marca ficou salva e a instalação não repetiu. A falha não foi reproduzida num celular.

### Correção

- A marca agora vale **por versão do jogo** e guarda **todos os perfis gráficos já instalados**. Voltar a um perfil já instalado não reinstala. O nome da GPU não conta mais. Marcas da 0.2.2 da mesma versão continuam valendo.
- A instalação continua acontecendo na primeira abertura de cada versão nova (os efeitos visuais mudam a cada atualização).

## 3. Opções que não ficavam salvas (ex.: "tocar para mirar")

- O código de salvar estava certo: no teste (ligar "tocar para mirar" → fechar → abrir três vezes) a opção ficou ligada.
- O mesmo problema de gravação interrompida do item 2 explica perder a opção no celular.
- **Gravação segura nova** (`scripts/safe_config_023.gd`):
  - grava uma cópia ao lado, confere e só então troca;
  - guarda a versão anterior como reserva;
  - na leitura, se o arquivo principal estiver vazio ou estragado, usa a cópia nova ou a reserva.
- A gravação segura vale para: opções gerais, gráficos, horário, HUD, inventário, perfil e a marca da instalação.
- **Aviso no lobby:** ao abrir, o jogo testa se consegue gravar. Se o celular não deixar (por exemplo, armazenamento cheio), aparece um aviso pedindo para liberar espaço, em vez de as opções sumirem em silêncio.
- Testes:
  - `tests/safe_config_023_test.gd` (novo): **20/20** (inclui: arquivo apagado de propósito continua apagado);
  - `game_prepare_020` 22/22 (com perfis guardados, marca antiga e troca de versão);
  - `launcher` 32/32, `graphics_overrides_019` 25/25, `time_rules_011` 55/55, `display_settings_016` 207/207, `player_stats_019` 24/24, `controls_011` 26/26.

## 4. Sons

- **Areia:**
  - passos 6 dB mais baixos;
  - chiado agudo reduzido;
  - agora fica uns 6 dB abaixo dos passos de grama/terra (volume ativo −25,6 dB contra cerca de −19 dB).
- **Kit médico:** o som contínuo foi refeito, sem nota musical:
  - pano mexendo;
  - fita/velcro sendo puxada;
  - duas puxadas de atadura enrolando;
  - estalinhos de plástico.

  Síntese própria (`tools/rebirth/audio022/hotfix_022.py`).
- **Alerta de tempestade:** o aviso da zona se formando começava subindo do silêncio por meio segundo e o começo se perdia; agora já começa audível (achado pela varredura: `audio_render_015` 465/465).
- `tests/test_audio_018.py`: 8 testes (640 subtestes) aprovados; `storm_alerts_022` 14/14.

## 5. Varredura completa

- **222 testes Godot**, com tela virtual (xvfb, OpenGL), em 3 lotes paralelos. 214 passaram de primeira.
- Achados e corrigidos na hora:
  - `boot_loading_009`: a cópia de reserva "ressuscitava" um perfil apagado. Agora a reserva só vale quando o arquivo existe mas está estragado. Ficou 5/5.
  - `audio_render_015`: o alerta de tempestade começava mudo. Ficou 465/465.
- Passam rodando sozinhos (sensíveis a tempo com a máquina carregada):
  - `flight_patch2` 24/24;
  - `online_world` 18/18.
- Testes de dois processos (`run_pair_016.sh`): `online_room_wire` 12/12, `launcher_online_flow` 3/3, `loading_barrier` 4/4.
- Partida longa simulada de Battle Royale com o código novo (nave, queda, pouso, mapa grande, chat, abrir/fechar inventário, usando escudo e kit): troca de arma por toque OK em todas as 9 etapas.
- O servidor não mudou nesta versão; os testes Node não foram rodados de novo.

## 6. Limites honestos

- Nada desta versão foi testado num celular físico. Os toques foram simulados no Godot com eventos de dedo reais (vários dedos, pausa, chat, mapa, bloqueio preso).
- Se a barra ainda travar em algum caso que não foi coberto, é preciso saber o momento exato (o que estava na tela, o que tinha acabado de fazer) para reproduzir.
- Os sons foram medidos por teste, mas não foram ouvidos num alto-falante de celular.
- O jogo **não** está livre de bugs.
