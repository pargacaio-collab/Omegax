# Relatório de entrega — Omega X ALPHA 0.1.8

Base: a 0.1.7 REBIRTH entregue antes, sem remover nenhum modo ou sistema. O backup da 0.1.6 continua intacto na pasta `OmegaX-0.1.6/` do repositório.

Versões:

| Item | Valor |
| --- | --- |
| Versão do jogo | `ALPHA 0.1.8` |
| Android | versão 0.1.8, código 38 |
| Rede direta / LAN | `0.1.8-r1` |
| Protocolo online | `0.1.6-r2`, sem mudança de formato; agora numa constante única (`Session.ONLINE_PROTOCOL`) |
| Mapa autoritativo do servidor | `0.1.8-r1` |

## 1. Sons e efeitos sonoros

- Os **134 efeitos sonoros** do jogo foram sintetizados de novo, um por um, por um gerador procedural novo: `tools/rebirth/audio018/` (`dsp.py`, `sounds.py`, `build.py`).
- Formato: WAV PCM 16 bits mono a 44,1 kHz. Na 0.1.7, 122 dos 134 arquivos estavam em 22,05 kHz.
- Cada som segue o que ele representa:
  - **Tiros:** estalo de boca, corpo grave e cauda de reverberação, diferentes por arma (SMG, fuzil, escopeta, sniper, arma pesada e o tiro genérico);
  - **Recarga:** cliques metálicos por síntese modal;
  - **Passos:** grama, madeira e água distintos;
  - **Interface:** toques curtos e limpos;
  - **Zumbis, baús, portas, tempestade, nave, planador, vento de queda, vitória e derrota:** cada um com seu próprio desenho de som.
- O volume é calibrado por categoria. Os finais são naturais (sem cortes secos) e os sons em loop emendam sem estalo.
- O manifesto `audio/SFX_018.json` registra, por arquivo: duração, pico, RMS, offset DC e SHA-256.
- Os geradores antigos foram guardados em `tools/legacy_audio_pre018/`, sem apagar nada.
- As **músicas** (MusicDirector) não foram alteradas.
- Teste novo: `tests/test_audio_018.py`. Ele confere formato, pico abaixo de 0 dBFS, ausência de DC, finais em silêncio, emenda dos loops, volume coerente por categoria e o hash de cada arquivo no manifesto (8/8).
- Espectrogramas de conferência: `docs/validacao-018/spec_*.png`.

## 2. Telas de vitória, derrota e espectador

Capturas antes e depois em 1280 e 640 px: `docs/validacao-018/telas/`. Gerador: `tools/rebirth/capture_results_018.gd`.

- **Resultados** (`scripts/match_results_012.gd`):
  - o mundo continua visível atrás de uma vinheta suave;
  - um único cartão inferior mostra colocação, eliminações e tempo, mais XP contado com animação e barra de nível;
  - as recompensas aparecem detalhadas linha a linha, com botões de vidro.
- **Vitória:** mantém o banner "OMEGAX!".
- **Derrota:** cabeçalho "ELIMINADO" com destaque vermelho.
- **Espectador** (`scripts/spectator_overlay_012.gd`): cartão compacto com legenda, nick do jogador observado e caveira com as eliminações dele.
- **Bugs corrigidos junto:**
  - erro de array tipado com objeto já liberado ao esconder widgets do HUD;
  - HUD que ficava visível na derrota;
  - chamada de HUD sem proteção no espectador.

## 3. Falhas e estouros de tempo herdados da 0.1.6

Na 0.1.7 havia **55 testes falhando e 18 estourando o tempo**. Todos já se comportavam assim na 0.1.6. Cada um foi aberto e corrigido pela causa.

### 3.1 Estouros de tempo

Quase todos eram **erros de script que congelavam o teste**, e não lentidão:

- números de protocolo antigos escritos fixos no teste;
- APIs renomeadas;
- espera por eventos que mudaram de nome.

Esses testes agora usam as constantes do jogo (`DirectPeer.VERSION`, `LanDiscovery.VERSION`, `Session.ONLINE_PROTOCOL`).

Os testes que medem pixels (`frame_post_draw`) precisam de renderizador. Rodam com tela virtual (`xvfb-run … --rendering-driver opengl3`). Em modo headless, eles avisam e encerram em vez de travar.

Os três testes de dois processos rodam com `tests/run_pair_016.sh`, que dá um perfil separado (`XDG_DATA_HOME`) ao anfitrião e ao convidado:

- `online_room_wire_016`;
- `launcher_online_flow_016`;
- `loading_barrier_hotfix3_016`.

### 3.2 Defeitos reais do jogo encontrados pelos testes (corrigidos)

| Defeito | Correção |
| --- | --- |
| Escudos e maleta médica atravessavam a mão de várias skins | O encaixe agora usa o volume real da mão de cada skin (`skin_avatar.gd`). Penetrações medidas caíram de 486.626 amostras para 0. |
| Em telas 4:3 (ex.: 960×720), os botões Interagir/Consumir cobriam o retículo | Um controle que invade o retículo é deslocado na vertical, para o lado do próprio centro (`hud_layout.gd`). |
| Depois de um teleporte (respawn, nave), a câmera "voava de volta" pela pose interpolada antiga | Se o ponto interpolado está a mais de 4 m do jogador, a câmera usa a posição real (`orbit_camera.gd`). |
| Uma partida de exatamente 15 s pagava bônus de participação | Agora exige mais de 15 s (`match_rewards_012.gd`). |
| O servidor Node usava um mapa autoritativo desatualizado em relação ao cliente: 133 alturas, 3 pisos e 16 pontos de loot divergentes | `world.json` e `chest_points_012.json` foram reexportados (`export_world.gd`, `0.1.8-r1`). |
| No servidor online, Battle Royale só com aliados e PvP com equipes inválidas eram recusados apenas **depois** da tela de carregamento | Agora são recusados antes de carregar, igual ao anfitrião LAN (`game.mjs`). |
| Revisão do protocolo online repetida em dois lugares | Virou a constante `Session.ONLINE_PROTOCOL`. |

### 3.3 Testes com contrato antigo (atualizados, cada um com comentário)

A maioria das falhas herdadas verificava regras que **mudaram de propósito** em versões anteriores. Exemplos:

- barreira de carregamento da 0.1.6 (`world_ready`);
- mapa em ilha;
- 9 skins de superfície única;
- presets de horário `TimeSettings016`;
- roda de emotes;
- armário com 6 abas;
- `MusicDirector` único;
- autoridade em `_physics_process`;
- faca que causa dano no quadro de impacto;
- balanceamento atual de SMG e sniper;
- respawn por clique;
- capacidade de 32 jogadores;
- nick obrigatório.

Esses testes foram alinhados ao jogo atual. Nenhum foi apagado, pulado ou desligado, e cada mudança tem um comentário dizendo o que mudou e desde quando.

### 3.4 Servidor online (Node)

- Suíte completa (`server_backend`): na 0.1.6 passavam **81 de 169**; agora passam **169 de 169**.
- O helper novo `server_backend/test_helpers016.mjs` completa a barreira de carregamento como um cliente real faria.
- Os clientes WebSocket dos testes confirmam o mapa ao receber `match_start`.
- Comando usado: `node --test --experimental-test-isolation=none <arquivos do package.json>`. O Node 22 instalado aqui não aceita `--test-isolation`.

### 3.5 Integração real com processos

| Teste | Resultado |
| --- | --- |
| `tests/test_online.py`: servidor Node + 8 clientes Godot por WebSocket real | Passa (2/2 execuções) |
| `tests/test_lan_integration.py`: descoberta UDP + ENet real com 7 processos | Passa (3/3 execuções) |
| `tests/run_pair_016.sh`, nos 5 modos | Todos passam |

Os dois testes Python agora seguem o contrato atual: iniciam a partida, passam pela barreira de carregamento, causam a morte com 4 tiros e pedem o respawn por clique.

Os 5 modos do `run_pair_016.sh`: `online_room_wire`, `online_room_wire_lan`, `launcher_online_flow`, `loading_barrier` e `loading_barrier_leave`.

## 4. Resultado da varredura completa (Godot)

Mesma suíte, rodada inteira depois de todas as mudanças. Limite de 180 s por teste, em 3 fatias paralelas, cada uma com `user://` separado. Os testes de pixel rodam com tela virtual.

| Versão | Testes | Passam | Falham | Estouram o tempo |
| --- | --- | --- | --- | --- |
| 0.1.6 (original) | 181 | 106 | 56 | 19 |
| 0.1.7 (entrega anterior) | 185 | 112 | 55 | 18 |
| **0.1.8** | **185** | **182** | **3\*** | **0** |

\* Os 3 restantes são os testes de dois processos (`online_room_wire_016`, `launcher_online_flow_016` e `loading_barrier_hotfix3_016`). Sozinhos, eles esperam um parceiro que não existe. Rodados como foram feitos para rodar (`tests/run_pair_016.sh`, anfitrião e convidado), os três passam, nos 5 modos.

Também passam:

| Suíte | Resultado |
| --- | --- |
| Servidor Node | 169/169 |
| `test_online.py` | passa |
| `test_lan_integration.py` | passa |
| `test_audio_018` | 8/8 |
| `test_android_standard_export` | OK |
| `test_inspect_android_apk` | OK |

## 5. APK compilado no GitHub Actions

O workflow `.github/workflows/omegax-apk.yml` ("Omega X APK") compila dois APKs de debug, confere cada um por dentro e publica os dois como artefatos.

| Artefato | Preset |
| --- | --- |
| `OmegaX-0.1.8-apk-padrao` | "Omega X Android Debug" (sem Gradle) |
| `OmegaX-0.1.8-apk-gradle` | "Omega X Seletor (Gradle)" |

Na conferência, os dois APKs mostraram:
- versão 0.1.8 e código 38;
- target SDK 36;
- arm64-v8a;
- permissão INTERNET presente;
- os scripts de rede e o `service.cfg` dentro do pacote.

O primeiro build real expôs três problemas, todos corrigidos:
- Os presets sem Gradle definiam `min_sdk="24"`, e o Godot 4.7 recusa exportar assim. Agora o campo fica vazio, e o mínimo vem do template.
- O template Gradle do Godot 4.7 abre o app por um `activity-alias`, e o patcher `tools/configure_android_launcher.py` não o reconhecia. Agora mantém o alias, que o exportador regenera, e força o OpenGL no próprio `GodotApp`. O teste de regressão está em `android_launcher/test_patcher.py`.
- `tests/test_android_export_policy.py` falhava desde a 0.1.5 (também na 0.1.6): a âncora de injeção tinha mudado. Ele agora usa a âncora atual e falha com mensagem clara se ela sumir de novo.

A assinatura é de **debug**, com uma chave gerada a cada execução. Para atualizar uma versão já instalada, pode ser preciso desinstalar a anterior. O APK não serve para publicar na loja.

## 6. Limites honestos

- O APK foi compilado e conferido no GitHub Actions, mas **não** foi instalado nem testado em aparelho físico. Os 30 FPS no Galaxy A07 continuam **não medidos**.
- Os sons novos foram validados por medição (pico, RMS, DC, emendas, espectrograma) e pelos testes de áudio do jogo. A **avaliação de gosto** é de quem ouve: vale testar com fone no celular.
- A rede foi testada com processos locais na mesma máquina, sem perda nem latência reais de internet móvel. O backend não foi publicado num servidor externo.
- Passar nos testes não prova ausência de defeitos. O jogo **não** está livre de bugs.
