# Omega X — ALPHA 0.1.7 REBIRTH

Reconstrução da 0.1.6 sem criar um jogo novo: todos os modos, sistemas, salvamentos e o backend foram mantidos e evoluídos. Godot 4.7.2 / GDScript, renderizador GL Compatibility (Android). Android: versão 0.1.7, código 37. Abra `project.godot` e aguarde a importação.

Backup intacto da versão de origem: pasta `OmegaX-0.1.6/` do repositório.

## O que mudou

**Rede (protocolo `0.1.7-r1`)**
- Poses binárias (PoseCodec) a 20 Hz, com interpolação com buffer e correção explícita do servidor. Canais ENet confiáveis/não confiáveis separados e ping visível no HUD.
- Battle Royale: estado lento enviado separado do movimento. Medido localmente: cerca de 221 → 41 KB/s.
- Salto do convidado medido de 1,92 m para 0,39 m de erro no teste com dois processos.
- Hub de diagnóstico (desligado por padrão) com relatório de bug exportável, sem dados pessoais ou credenciais.

**Personagens**
- Nove skins com malha nova gerada no Blender (34–55 mil triângulos, subdivisão Catmull-Clark, LOD automático do Godot): Tuneco, Martin, Mr. Shadow, Kuro e Maino reconstruídos, mais as novas Void, Zero, Raven e Vex.
- Shader de pele/tecido próprio (`art/skin_surface_017.gdshader`).
- Lobby: pose própria por personagem, montada por IK de braço (mãos na cintura, para trás, braços cruzados, nos bolsos…). Inclui respiração visível, troca de peso entre as pernas, uma olhada para o lado e um gesto de tédio por ciclo (ajustar gravata, coçar a cabeça, olhar o relógio, alongar…).
- Retratos e ícones do armário renderizados de frente, centrados e com o mesmo enquadramento.

**Mundo**
- Árvores novas esculpidas no Blender (`tools/rebirth/build_trees_017.py`): carvalho com raízes, galhos e copa em tufos; pinheiro com camadas serrilhadas; bétula. Versões perto/longe; o preset Mínimo usa a malha leve.
- Terreno: rocha triplanar (fim das faixas esticadas nas encostas), estratos largos e quentes, grama com variação suave.

**HUD e interface**
- HUD minimalista de vidro (`scripts/hud_style_017.gd`): painéis arredondados translúcidos, botões redondos com ícone grande e legenda discreta, barras finas de vida/escudo, hotbar com traço de raridade.
- Minimapa com moldura arredondada e cabeçalho limpo. Bússola em pílula com escala que esmaece nas bordas.
- Lobby com painéis e botões arredondados.
- Presets gráficos Mínimo / Equilibrado / Alto / Ultra, com limite de FPS separado (30/60/90/120/ilimitado).

**Câmera**
- Corrigido o bug antigo em que, encostado numa parede dentro de casa, o personagem sumia e a câmera virava uma "primeira pessoa" involuntária. Num aperto sem espaço lateral, a lente sobe por cima da cabeça e o próprio personagem esmaece por dithering, sem passe transparente. Teste: `tests/camera_wall_017_test.gd`.

## Testes

- Os testes foram rodados nas duas versões (0.1.6 e 0.1.7), e os resultados da 0.1.7 foram comparados com os da 0.1.6.
- Muitos testes históricos já falhavam ou estouravam o tempo na 0.1.6. Esses continuam iguais e estão listados no relatório da entrega.
- Testes alterados por mudança intencional:
  - `cosmetics_009` e `presentation_idle_015`: 9 skins em vez de 5;
  - `storm_balance_012`: rodízio equilibrado de 25 bots entre 9 skins.
- Novos testes: `camera_wall_017`, `rebirth_pose_codec_017`, `rebirth_diagnostics_017` e `rebirth_diagnostics_toggle_017`.
- Suíte completa (limite de 120 s por teste): na 0.1.6, 106 passam, 56 falham e 19 estouram o tempo (181 testes); na 0.1.7, 112 passam, 55 falham e 18 estouram o tempo (185 testes). Detalhes em `docs/RELATORIO-0.1.7.md`.

## Limites honestos

- Não houve teste em aparelho físico (Galaxy A07 ou outro), nem exportação e instalação do APK. A meta de 30 FPS **não foi medida** no aparelho.
- Os personagens são procedurais e melhoraram muito, mas ainda ficam abaixo de skins feitas à mão por artistas (Fortnite/Free Fire).
- O backend remoto não foi publicado nem testado contra servidor externo.
- O jogo **não** está livre de bugs. Documentos antigos ficam em `docs/` e `docs/historico/`.

## Ferramentas (pasta `tools/rebirth/`)

| Script | O que faz |
| --- | --- |
| `build_characters_017.py` + `characters_017.py` + `character_kit_017.py` | Gera os personagens (`/opt/bpyenv/bin/python … [--model=id]`) |
| `build_trees_017.py` | Gera as árvores |
| `render_portraits.gd` | Retratos e ícones do armário |
| `capture_*.gd` | Capturas de validação visual (lobby, armário, mundo, poses, árvores) |
