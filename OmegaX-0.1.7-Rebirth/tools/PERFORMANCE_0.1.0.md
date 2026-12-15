# Medição de desempenho — Omega X 0.1.0

A versão 0.1.0 reduziu as chamadas de desenho da cena medida em 72–74% no perfil Equilibrado e 56–58% no Ultra. Os tempos desta máquina não demonstram 60 FPS no celular. A renderização por software manteve tempos Ultra semelhantes aos da 0.0.9.

## Método

Rodadas sequenciais de 0.0.9 e 0.1.0 em 2026-11-13, mesma janela sem outros processos Godot/Blender/testes concorrentes. Godot 4.6.3, OpenGL Compatibility, llvmpipe LLVM 19.1.7, viewport 1280×720, cota de 2 núcleos CPU. VSync desligado e limite de quadros 0 somente na ferramenta; preferências normais do jogo permanecem intactas.

Entrada real pelo lobby, passando pelo carregamento e aguardando a remoção de LoadingOverlay010. Cena Exploração com jogador local, minimapa concluído e efeitos reais. Mesmo caminho por índice de quadro, horário 9h e ciclo desativado. Equilibrado: distância 220 m / grama 1; Ultra: 480 m / grama 5 (128 m). 30 quadros de aquecimento e 12 amostras por caso. A construção incremental do minimapa foi concluída pelo instrumento antes do aquecimento, registrando o custo separadamente, sem alterar o agendamento do jogo.

O caso FX emite 6 efeitos de spawn/morte e 8 números de dano em posições visíveis iguais nas duas versões. Não houve clientes remotos conectados nem carga de IA de zumbis ativos.

## Resultados

| Perfil/caso | Desenhos 0.0.9 | Desenhos 0.1.0 | Redução | Quadro p50(ms) 0.0.9→0.1.0 | Quadro p95(ms) 0.0.9→0.1.0 |
|---|---:|---:|---:|---:|---:|
| balanced/idle | 1237.0 | 343.0 | 72.3% | 129.925 → 123.923 | 167.214 → 160.245 |
| balanced/travel | 1209.2 | 315.1 | 73.9% | 131.345 → 120.700 | 162.832 → 157.104 |
| balanced/vfx | 1293.6 | 333.5 | 74.2% | 138.316 → 121.262 | 501.479 → 201.823 |
| ultra/idle | 1761.0 | 767.0 | 56.4% | 810.620 → 802.485 | 873.156 → 918.533 |
| ultra/travel | 1712.9 | 720.5 | 57.9% | 960.207 → 954.856 | 1052.931 → 1201.784 |
| ultra/vfx | 1820.8 | 760.8 | 58.2% | 967.272 → 996.944 | 1495.020 → 1086.276 |

São 12 amostras por caso; p95 coincide com o máximo desta amostra curta. Os valores descrevem esta execução e não permitem afirmar uma taxa estável de travamentos ou FPS em Android. O monitor TIME_PROCESS acompanha a cadência do motor e pode incluir espera de renderização; não é um perfil isolado do tempo de GDScript.

O máximo MEMORY_STATIC foi 76,05→77,14 MiB no Equilibrado e 81,22→82,66 MiB no Ultra. Esse monitor não mede RAM total do aplicativo ou memória da GPU. O cache de mapa e o pré-aquecimento têm custo real; não há evidência de redução global de RAM.

A referência histórica 0.0.8 Equilibrado registrou 297 desenhos em repouso e 281,9 em movimento. Ela foi medida em outra data, com entrada direta na cena, então serve de referência estrutural e não como comparação válida de tempos. O Ultra 0.0.8 anterior excedeu o limite de tempo e não gerou resultado válido.

## Auditoria da transição e das estruturas

| Medida após entrar na partida | 0.0.9 | 0.1.0 |
|---|---:|---:|
| SubViewports/lobby retidos | 0/0 | 0/0 |
| Nós órfãos | 0 | 0 |
| Nós de cena (Equilibrado) | 2357 | 2230 |
| MeshInstances | 690 | 548 |
| Superfícies de malhas | 789 | 620 |
| Avatar local com arma: superfícies | 64 | 39 |
| Meshes que projetam sombras (Ultra) | 439 | 363 |

Os dois Viewports do lobby 0.0.9 já eram descartados corretamente ao entrar no jogo. A auditoria não encontrou vazamento do lobby em nenhuma das versões.

Fontes de custo identificadas e mudanças implementadas pela equipe:

- Minimapa redesenhava centenas de círculos e estruturas estáticas a cada atualização; 0.1.0 reutiliza textura estática e atualiza apenas elementos dinâmicos. O total do bake foi ~202–208 ms na 0.0.9 e ~227–236 ms na 0.1.0 nesta CPU, separado dos casos de renderização; no jogo ele continua distribuído entre quadros com orçamento de tempo.
- Modelos com 17 nós escondiam 44/62/65 superfícies por personagem. Os modelos otimizados têm 19 superfícies cada, mantendo a geometria e os detalhes principais.
- Cada efeito de spawn/morte tinha anel + 12 meshes de fragmentos. Agora tem anel + 1 MultiMesh com os 12 fragmentos animados no shader. Os dois pools reduziram 156 para 24 nós de geometria.
- A ativação recursiva de sombras da 0.0.9 reativava sombras em efeitos e textos. A 0.1.0 preserva a exclusão desses objetos; as sombras do mundo continuam ativas no Ultra.
- Leituras repetidas de configurações/perfil copiavam dicionários completos; os valores escalares usados por quadro usam getters diretos, preservando cópias nas APIs de snapshots.
- A prévia do personagem no lobby deixou de renderizar ininterruptamente e deixa de processar quando oculta. O pré-aquecimento de efeitos/fontes ocorre sob o carregamento para evitar primeira compilação em combate.

## Reprodução

```sh
python tools/benchmark_010.py /caminho/Omega-X-0.0.9 /caminho/Omega-X-0.1.0 \
  --profiles balanced,ultra --warmup 30 --frames 12 --display :95 --via-lobby \
  --output /tmp/omega010-final-benchmark --timeout 150
```

O driver força `LIBGL_ALWAYS_SOFTWARE=1` para reproduzir esta medição Linux. Para validar no aparelho é necessário medir a versão Android no próprio A07, com temperatura, bateria, resolução e sessão de jogo controladas. A ferramenta não exporta nem altera configurações Android.

Dados completos com process/physics, memória, objetos, primitivas, tempos e contagem da árvore: `tools/benchmark_results_010.json`. Os logs originais desta execução ficaram em `/tmp/omega010-final-benchmark/`.
