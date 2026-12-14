# Omega X — Relatório ALPHA 0.1.9

Versão Android 0.1.9, código 39. Protocolo da rede local/IP: `0.1.9-r1` (anfitrião e convidados precisam estar na mesma versão). O backup da 0.1.6 continua intacto em `OmegaX-0.1.6/`.

Esta versão atende dois pedidos:
1. as reclamações com capturas do celular: luz dos personagens, travamentos, grama feia e sons estranhos;
2. a conferência do prompt original da 0.1.7 REBIRTH (36 seções): implementar só o que **comprovadamente não existia**, sem mexer no que já estava pronto.

## 1. Reclamações do celular

### Luz dos personagens
- **O problema:** o lado de dentro do cabelo e das roupas ficava branco e o corpo inteiro ficava claro demais.
- **A causa:** o shader de pele (`art/skin_surface_017.gdshader`) somava emissão própria e não dividia a luz difusa por π. Com isso, faces internas recebiam luz como se fossem externas.
- **A correção:**
  - emissão removida;
  - luz difusa física;
  - faces internas escurecidas;
  - piso de luz menor;
  - contorno de luz de fundo suave.

### Travamentos e desempenho
- **Bots e outros jogadores usam uma malha leve.** São 9 skins, com cerca de 1/3 dos vértices animados (ex.: Kuro com 8 mil vértices) e o mesmo esqueleto. O jogador local só usa a malha leve no preset Mínimo; o lobby sempre mostra a completa.
- **Terreno mais barato:** o ruído do chão era calculado por pixel, com várias oitavas. Agora vem de uma textura pronta (`art/noise_fbm_019.png`), e a grama usa a mesma textura.
- **Um passe extra de tela cheia a menos:** o ajuste de cor só fica ligado em Alto/Ultra.
- **Grama mais leve:** nos presets Mínimo e Equilibrado, cada tufo tem 6 lâminas em vez de 9 (1/3 menos triângulos). Alto/Ultra mantêm as 9.
- **Configurações gráficas individuais (seção 3)** deixam o jogador desligar sombras e efeitos ou baixar a resolução 3D.

> **Honestidade sobre os números:** as medições foram feitas no `llvmpipe`, uma placa de vídeo emulada por CPU no servidor. Servem só para comparar versões, variam bastante de uma rodada para outra e **não** representam o FPS do celular. No preset Econômico, o chão foi de 74,4 ms (0.1.8) para 68,7 ms. No Equilibrado, a fase no chão continuou mais pesada que na 0.1.6 nessas medições (≈ 77–81 ms contra 60 ms), por causa da grama mais cheia, das árvores e do modelo completo do jogador. O ganho real só pode ser confirmado no aparelho.

### Grama
- **Grama nova** (`art/grass_blades.gdshader`, `scripts/grass_field.gd`):
  - tufos cheios e arredondados;
  - lâminas largas inclinadas para fora;
  - cor tirada do mesmo ruído e da mesma paleta do chão, então grama e chão combinam;
  - pontas mais claras e secas;
  - luz atravessando as folhas.

### Sons
- **86 sons trocados por gravações reais em CC0** (domínio público): armas, recarga, passos por superfície, madeira das casas, interface, explosão, fogo, motor da nave e zumbis. Os 2 sons de porta foram excluídos: o jogo nunca os tocava (as portas das casas são decoração fixa, sempre abertas).
- **Origem:** a coleção "free-sfx-library", com os pacotes:
  - Kenney;
  - Warfork / Team Forbidden;
  - Ben Burnes;
  - Red Eclipse;
  - pacotes numerados da coleção, todos CC0.
- **Conferência:** cada arquivo baixado é conferido por SHA-256.
- **Créditos:** a lista completa está em `audio/LICENSES.txt` e `audio/CREDITS.txt`.
- **O que foi evitado:** a biblioteca de tiros "Free Firearm Sound Library", porque **não** é CC0 e proíbe redistribuição.
- **Sons sintetizados:** os outros 46 continuam com a síntese da 0.1.8.
- **Reconstrução:** `tools/rebirth/audio019/`.

## 1b. Segunda rodada: FPS no Mínimo, grama caindo do céu, sons e bots

### Por que o jogo ficava em 2–8 FPS no celular
Medindo o processador sem a "pausa" do modo servidor, a lógica do jogo gasta ~1 ms por passo de física com 25 bots e ~0,34 ms por quadro no chão. Ou seja: **quem trava é a placa de vídeo**, não a lógica. O maior culpado eram as figueiras gigantes: ~195 mil triângulos desenhados sempre, mesmo longe.

| O que mudou | Efeito |
| --- | --- |
| Figueiras com níveis de detalhe (LOD) e distância máxima de desenho; no Mínimo a copa não faz sombra | copa cai de 23,9 mil para 3,7 mil triângulos de longe |
| Shaders "leves" para chão, grama e árvores no Mínimo (sem mapa de relevo, sem brilho especular, menos leituras de textura) | menos trabalho por pixel |
| Resolução 3D automática de 80% no Mínimo (a opção "100" força 100%) | 36% menos pixels 3D |
| Grama no Mínimo limitada a 48 m | menos lâminas |
| Sol e lua desligados quando não iluminam (noite/dia) | uma luz a menos com sombra |
| Minimapa redesenhado 15 vezes por segundo no Mínimo (antes, todo quadro) | menos desenho de interface |

**Triângulos por quadro no Mínimo (cena de referência): de ~244 mil para ~75–81 mil (−67%).** Esse número é exato, não depende da placa emulada.

### Grama aparecendo de uma vez ao cair do céu
Antes, ao chegar perto do chão a grama inteira aparecia num quadro só. Agora ela "cresce" do centro para fora em pouco mais de 1 segundo, enquanto os blocos de grama são ligados aos poucos. Medido na descida: nenhum passo passou de 4 ms (`render_budget_019`, 28/28).

### Sons
- **Motor da nave:** refeito com gravações CC0 de máquina e ventilação, sem o grave que estourava (energia abaixo de 80 Hz: de 92% para 0%) e sem o apito em 5,2 kHz.
- **Sons agudos/estranhos:** filtros contra agudo excessivo na interface, saque, cura, equipar e recarga; volume de todos nivelado por audição (K-weighting), não só por pico.
- **Armas:** cada arma tem sua própria mistura de gravações CC0 (incluindo o pacote plinkfx, CC0): SMG curta e rápida (0,15 s), rifle seco (0,21 s), escopeta com estrondo (0,48 s), sniper com estalo e eco (0,57 s), pesada grave (0,46 s). A semelhança máxima entre duas armas caiu de 0,97 para 0,89.

### Bots
Mesmas regras no jogo offline/host direto e no servidor online:
- **esquiva em zigue-zague** durante o tiroteio, trocando de lado a cada 0,7–1,8 s;
- **distância ideal por arma** (escopeta 7 m, SMG 12 m, pesada 20 m, rifle 28 m, sniper 55 m): avançam atirando quando longe e recuam com rifle/sniper/pesada quando o inimigo chega muito perto;
- **mira progressiva:** os primeiros tiros num alvo novo erram mais e a precisão melhora em ~1,4 s; alvo correndo é 25% mais difícil;
- **pressão:** bot com vida cheia corre para cima de inimigo fraco.

Testes: `bot_ai_019` 9/9, servidor `bot_tactics019` (3 testes); `bot_ai_014`, `battle_royale_012`, `bot_budget_015`, `bot_navigation_patch2` continuam passando.

### Sobre 120 FPS no Galaxy A07
A tela do A07 é de ~90 Hz, então o máximo que ele **mostra** é 90 quadros por segundo; 120 não aparece na tela dele. A meta realista é 60 estável no Mínimo. **O FPS no aparelho não foi medido** (não há celular aqui); os números acima são de triângulos e de tempo de processador.

## 2. Conferência do prompt original: o que faltava e foi feito

Cada item abaixo foi confirmado como ausente procurando no código (scripts, cenas, rede e servidor) antes de ser feito. O que já existia não foi alterado.

| Item do prompt | Situação antes | O que foi feito | Teste |
| --- | --- | --- | --- |
| Volume da interface e do ambiente | Só havia música e efeitos | Canais de áudio "UI" e "Ambient" (vento, mar, fogo, rangidos das casas), com controle no lobby e na pausa | `audio_system_014` 138/138 |
| Indicador de direção do dano | Não existia | Arco vermelho no HUD aponta de onde veio o tiro (ou o zumbi mais próximo) | `direction_indicator_019` 10/10 |
| Indicador visual de som | Não existia | Marcas brancas mostram tiros ouvidos por perto, até 120 m | idem |
| Dano de queda | Não existia | Queda acima de ~4,8 m tira vida (não escudo); 10 m tiram ~33. Paraquedas e planador não contam. O cliente só informa dano contra si mesmo; o anfitrião e o servidor limitam o valor | `fall_aim_assist_019` 13/13, servidor `fall019` |
| Assistência de mira configurável | Não existia | Controle de 0 a 1 (0 desliga). Puxa levemente o tiro para um inimigo visível quase sob a mira (cone de até 6°); não move a câmera | `fall_aim_assist_019` |
| Estatísticas | Só XP/nível | Partidas, vitórias, abates, zumbis, tempo sobrevivido, top 10 e melhor colocação | `player_stats_019` 24/24 |
| Histórico de partidas | Não existia | As últimas 20 partidas | idem |
| Missões diárias e semanais | Não existiam | 3 diárias + 2 semanais, com XP | idem |
| Configurações gráficas individuais | Só distância do mundo e da grama | Sombras, resolução 3D (50/75/100%), antisserrilhado, efeitos de luz e água. "AUTO" segue o preset, igual a antes | `graphics_overrides_019` 24/24 |
| Partículas de vento | Não existiam | Folhas e poeira levadas pelo vento perto da câmera (desligado no Mínimo; sem sombra; escondido no alto) | `wind_particles_019` 20/20 |
| Escalar obstáculos pequenos | Não existia | Pular de frente para caixa, mureta ou carro de ~1 a 1,9 m sobe nele, se houver espaço livre em cima | `mantle_019` 14/14 |

**Como as estatísticas e missões funcionam:**
- Ficam em um arquivo próprio (`user://omega_x_stats_019.cfg`), separado do perfil, que não mudou.
- Cada partida conta uma vez só (recibo pelo `match_id`).
- O arquivo é gravado primeiro em `.tmp` e só depois substitui o anterior, para não corromper se o app fechar no meio.
- O painel fica no lobby, em "ESTATÍSTICAS E MISSÕES".

## 3. O que do prompt original **ainda não** foi feito

Estes itens são grandes e mexem em várias partes ao mesmo tempo: servidor Node, regras GDScript, saque dos baús, modelos, sons, ícones, mapa e dezenas de testes de paridade. Fazer pela metade criaria remendos, e o pedido proíbe isso. Ficam registrados como pendentes:

- **4 novos equipamentos:**
  - Rifle de Precisão Omega;
  - Escopeta Tática;
  - nova submetralhadora;
  - Granada de Impulso.

  Hoje existem faca, rifle, submetralhadora, escopeta, sniper, arma pesada e granada.
- **Novos locais do mapa:** laboratório, bunker, usina, armazéns, posto de observação e floresta corrompida.
- **Reconexão automática a uma partida em andamento:** o servidor ainda diz "Reconexão/espectador tardio indisponíveis nesta versão" (`server_backend/game.mjs`).

**Já feito depois:** pular pelas janelas quebradas das casas abandonadas (`window_vault_019`) e exclusão dos sons de porta.

## 4. Testes

**Testes novos desta versão, todos passando:**

| Teste | Resultado |
| --- | --- |
| `direction_indicator_019` | 10/10 |
| `fall_aim_assist_019` | 13/13 |
| `player_stats_019` | 24/24 |
| `graphics_overrides_019` | 24/24 |
| `wind_particles_019` | 20/20 |
| `mantle_019` | 14/14 |
| `lite_models_019` | 32/32 |
| Servidor `fall019` | passa |

**Outras suítes:**

| Suíte | Resultado |
| --- | --- |
| Servidor Node | 173/173 (com os testes novos de dano de queda e táticas dos bots) |
| `test_audio_018` (Python) | 8/8 |

A varredura completa do Godot está na seção 5.

**Falha que já existia:** `launcher_online_flow_016` rodado sozinho dá 20/27, igual à versão anterior sem as mudanças desta entrega (conferido com `git stash`). Ele foi feito para rodar em par, com `tests/run_pair_016.sh`.

## 5. Varredura completa (Godot)

Configuração da rodada:
- todos os 192 testes (185 antigos + 7 novos);
- 3 fatias em paralelo, com tela virtual e OpenGL;
- limite de 180 s por teste;
- `user://` separado por fatia.

A lista completa está em `docs/varredura-0.1.9.txt`.

| Versão | Testes | Passam na varredura |
| --- | --- | --- |
| 0.1.8 | 185 | 182 |
| **0.1.9** | **192** | **185** |

As 7 que não passaram na varredura, uma a uma:

| Teste | O que era | Situação final |
| --- | --- | --- |
| `online_room_wire_016`, `launcher_online_flow_016`, `loading_barrier_hotfix3_016` | Testes de dois processos rodados sozinhos, como na 0.1.8 | Passam com `tests/run_pair_016.sh`, nos 5 modos |
| `integration_009` | O teste esperava todos os sons no canal de efeitos e 6 controles na pausa. Agora vento, mar, fogo e rangidos vão para o canal Ambiente, e a pausa tem assistência de mira e mais 2 volumes | Teste atualizado ao contrato novo (com comentário): 44/44 |
| `audio_render_015` | **Defeito real:** os tiros gravados tinham pico tão alto que, ao reamostrar no mixer, chegavam a 0,97 (quase estouro) | Teto dos tiros baixado para −2,5 dBFS, sem mudar o volume médio. 5 execuções seguidas: 402/402 |
| `flight_patch2`, `mobile_controls` | Falharam só com 3 fatias disputando a CPU | Sozinhos passam sempre (3/3 e 5/5) |

**Também passam:**

| Suíte | Resultado |
| --- | --- |
| Servidor Node | 170/170 |
| `test_online.py` | passa |
| `test_lan_integration.py` | passa |
| `test_android_export_policy.py` | passa |
| `test_android_standard_export` | passa |
| `test_inspect_android_apk` | passa |
| `test_audio_018` | 8/8 |

## 6. Limites honestos

- O APK é compilado e conferido no GitHub Actions, mas **não** foi instalado num celular físico durante este trabalho. O FPS real no aparelho continua **não medido**.
- A assistência de mira e o dano de queda foram ajustados por cálculo e por testes, não por partidas reais. Os valores podem precisar de ajuste depois de jogar.
- O servidor online (Node) aceita o dano de queda, mas **não** foi publicado num servidor externo neste trabalho.
- Passar nos testes não prova ausência de defeitos. O jogo **não** está livre de bugs.
