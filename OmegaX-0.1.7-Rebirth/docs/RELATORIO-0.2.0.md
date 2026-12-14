# Omega X — Relatório ALPHA 0.2.0

Versão Android 0.2.0, código 40. Protocolo da rede local/IP: `0.1.9-r2` (sem mudança). Servidor online: versão e protocolo `0.1.6-r2` (sem mudança). O backup da 0.1.6 continua intacto em `OmegaX-0.1.6/`.

## 1. Ícone, abertura e tablet

### Ícone cortado no celular
- **O problema:** o Android recorta o ícone em círculo, quadrado arredondado ou "squircle", e o ícone antigo era uma imagem só, sem margem. As bordas (e parte do coelho e do X) sumiam.
- **A correção:** ícone **adaptável** (Android 8+), com 3 camadas de 432 px:
  - `art/icon_adaptive_frente.png` (coelho e X, dentro da área segura central);
  - `art/icon_adaptive_fundo.png` (fundo, pode ser cortado à vontade);
  - `art/icon_adaptive_mono.png` (ícone monocromático do Android 13+).
- O ícone clássico (`art/icon.png`, aparelhos antigos) ficou sem cantos pretos.
- Prévias dos três formatos de recorte em `docs/icone_original/proposta_020/`.

### Logo do Godot na abertura
- Removido: a imagem de abertura do motor foi desligada (`boot_splash`). O jogo abre direto na tela preta da abertura Project X.

### Tablet
- Todas as telas foram fotografadas em 4:3 (iPad / tablets Android), 16:10 e 20:9 com `tools/rebirth/capture_tablet_020.gd`: lobby, loja, configurações, HUD da partida, inventário e mapa.
- **Defeito achado e corrigido:** com o mapa aberto, botões e a bússola do HUD apareciam por cima/atrás dele. Agora o mapa fica acima de todo o HUD, a bússola some enquanto ele está aberto e o painel tem fundo quase opaco (alfa 0,96, antes 0,62).

## 2. Sons novos (CC0)

- **Andar na água:** o som antigo era um respingo agudo, parecido com "slime". Agora é gravação real de água em movimento, com o baque do pé molhado e um respingo baixo.
- **Abrir/fechar inventário:** saiu o bipe de interface; entrou um zíper de mochila com couro/tecido.
- Fontes CC0 1.0 (domínio público): pacote "100 CC0 SFX #2" e `sfx-kit`. Registro em `audio/LICENSES.txt`; o gerador `tools/rebirth/audio019/build.py` recria os arquivos.

## 3. Minimapa

- **Fim dos quadrados genéricos.** Cada construção dos locais é desenhada com o seu formato e tamanho reais (lidos do próprio mapa por `get_poi_footprints`).
- A Floresta Corrompida aparece como uma mancha roxa com a borda irregular de verdade e pontinhos roxos nas árvores corrompidas.
- **Nomes no minimapa pequeno:** ao chegar perto de um local, o nome aparece também no minimapa do canto (antes só no mapa aberto).
- Imagem do mapa refeita (`art/minimap_012.png`), formato de cache 5.

## 4. Laboratório, Bunker e Usina com entrada

- As portas fechadas foram trocadas por **vãos abertos**.
- Cada um ganhou um interior com chão, luz e móveis próprios (bancadas, armários, console, turbina) e **um baú dentro**.
- O servidor online respeita a altura do baú interno (antes ele "grudava" no terreno). Os arquivos do servidor (`world.json`, `chest_points_012.json`, `fixed-chests.json`) foram regerados.

## 5. Floresta Corrompida nova

### Região
- Raio passou de 22 m para **~42 m**, com borda irregular (não é mais um círculo perfeito). Centro em (-55, 134).

### Árvores místicas (Blender)
- Modelos novos feitos no Blender por script (`tools/rebirth/build_corrupted_trees_020.py`), no espírito da árvore de cura, porém maiores e mais místicos:
  - tronco retorcido com raízes saltadas e galhos tortos;
  - copa violeta pontuda;
  - **veias em espiral, cipós pendurados e frutos que brilham em roxo** (com pulsação);
  - cristais na base.
- 3 níveis de detalhe para cada árvore (perto / médio / longe). A versão "longe" tem 158 triângulos, para não pesar na vista do céu.
- **Árvore-mãe** no centro, com cerca de 21 m, círculo de pedras, cristais e 2 baús.
- **Faíscas roxas no ar** (partículas): 70, 140, 220 ou 300 conforme o gráfico (Mínimo → Ultra). Luz roxa extra só em Alto/Ultra.
- Shader próprio: `art/corrupted_tree_020.gdshader`.

### Zumbis corrompidos
- Mesmo modelo dos zumbis, porém **roxos**, com olhos brilhando e aura de partículas.
- Vivem só na floresta, no **Battle Royale** (solo, IP/LAN e online): até 7 vivos, 18 por partida, voltam a aparecer a cada 22 s.
- Vida 110, dano 9, velocidade 2,35. Perseguem quem entra na floresta e voltam para casa se o jogador se afastar.
- **Largam munição em 55% das mortes.**
- A mesma regra existe no GDScript (`network/zombie_rules.gd`) e no servidor Node (`server_backend/zombies009.mjs`).

## 6. Preparação geral antes de jogar

Parecido com o "baixando/otimizando recursos" de outros jogos mobile.

- **Quando roda:** na primeira abertura e depois de uma atualização, troca de qualidade gráfica ou troca de placa de vídeo.
- **O que faz:** atrás da tela de carregamento (com dica e barra), o jogo abre o mapa do Battle Royale sem som e passa a câmera por 34 pontos:
  - vista do céu;
  - todos os locais e casas;
  - todas as skins (completa e leve);
  - zumbis normais e corrompidos.
- Assim o aparelho compila e **guarda no armazenamento** os shaders desse conteúdo (`user://shader_cache`; 32 MB na medição). Na primeira partida de verdade eles já estão prontos.
- Não conta como partida (XP e estatísticas não mudam) e volta para o lobby sozinho.
- Na medição (computador sem placa de vídeo real), o passeio levou cerca de 15 s.
- Arquivos: `scripts/game_prepare_020.gd`, `scripts/boot_009.gd`, `scripts/loading_overlay_010.gd`.

## 7. Vista do céu ao cair

Antes, árvores e casas sumiam ou trocavam de modelo todas juntas numa altura fixa.

- Agora a ilha inteira aparece desde o avião.
- Cada bloco de árvores (64 m) e cada casa troca de detalhe **pela distância até a câmera**: longe usa a versão simples, perto usa a completa.
- Ao descer, o detalhe aparece aos poucos, de perto para longe, como nos grandes battle royales.
- O orçamento de triângulos da vista aérea continua abaixo de 110 mil (teste `world_layout_012`).

## 8. Testes

**Testes novos desta versão:**

| Teste | Resultado |
| --- | --- |
| `corrupted_forest_020` | 58/58 |
| `minimap_020` | 8/8 |
| `game_prepare_020` | 15/15 |
| Servidor `corrupted020` | 6/6 |

**Outras suítes:**

| Suíte | Resultado |
| --- | --- |
| Servidor Node | 186/186 |
| `poi_sites_019` (interiores) | 109/109 |
| `chest_patch2_015` | 25/25 |
| `minimap_installed_patch4` | 24/24 |

**Testes antigos ajustados nesta versão:**
- `world_layout_012`: vista aérea com detalhe contínuo;
- `features_008`: mapa acima do HUD;
- `boot_loading_009`: agora parte do estado "já preparado"; a preparação tem teste próprio;
- `houses.test.mjs`: novos interiores;
- `zombies_rewards_012`: no Battle Royale agora só podem existir os zumbis corrompidos da floresta;
- `mobile_controls`: o teste passa a começar com "Mira: segurar" (outro teste deixava "alternar" salvo na mesma pasta e ele falhava só na varredura).

**Teste real no app:** abertura com dados limpos → carregamento → passeio de preparação (34 pontos) → lobby. A marca de "preparado" foi gravada, o cache de shaders tinha 32 MB e o perfil ficou com XP 0.

## 9. Varredura completa (Godot)

Configuração da rodada:
- todos os testes;
- 4 fatias em paralelo, com tela virtual e OpenGL;
- limite de 180 s por teste.

O resultado está em `docs/varredura-0.2.0.txt`.

| Versão | Testes | Passam na varredura |
| --- | --- | --- |
| 0.1.9 | 198 | 194 |
| **0.2.0** | **201** | **190** |

As 11 que não passaram na varredura foram rodadas de novo:

| Teste | Situação |
| --- | --- |
| `online_room_wire_016`, `launcher_online_flow_016`, `loading_barrier_hotfix3_016` | Testes de dois processos; sozinhos falham, como antes. Com `tests/run_pair_016.sh` passam: 19/19 + 12/12, 29/29 + 3/3 e 6/6 + 4/4 |
| `audio_system_014`, `flight_patch2`, `render_budget_019`, `launcher`, `online_world` | Dependem de tempo; falham só com 4 fatias disputando a CPU. Sozinhos: 146/146, 24/24, passa, 32/32 e 18/18. O `flight_patch2` também falha na 0.1.9 com a máquina ocupada |
| `boot_loading_009` | Ajustado para a preparação da primeira abertura: 5/5 |
| `zombies_rewards_012` | Ajustado para os zumbis corrompidos: 25/25 |
| `mobile_controls` | Ajustado (configuração salva por outro teste): 117/117 |

Ou seja: os 201 passam, sozinhos ou em par.

## 10. Limites honestos

- O APK é compilado no GitHub Actions, mas **não** foi instalado num celular físico durante este trabalho. O FPS real e a redução de travadas na primeira partida **não foram medidos** no aparelho; as medições daqui usam placa de vídeo emulada por CPU.
- O cache de shaders depende do driver do aparelho. A preparação roda de novo após atualização, troca de gráfico ou troca de placa de vídeo.
- Zumbis (normais ou corrompidos) não atacam bots.
- **Reconexão no host por IP/LAN** continua pendente; no servidor online funciona.
- Passar nos testes não prova ausência de defeitos. O jogo **não** está livre de bugs.
