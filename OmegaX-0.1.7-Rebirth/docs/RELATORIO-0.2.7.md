# Relatório 0.2.7 — otimização de travadas (código 47)

## Pedido
"O jogo continua travando bastante algumas vezes": reduzir as travadas (picos de quadro) durante a partida.

## Como foi medido
- Partida real com bots, 120 s, no computador (Linux, OpenGL 3, quadros limitados a 60), com cronômetros temporários em todos os `_process`/`_physics_process` (ferramenta de medição não foi incluída no jogo).
- **Não foi medido num celular de verdade** e não foi medida a GPU (compilação de shaders); só o tempo de processador.

## Causas encontradas
1. **Publicação do estado 10×/s:** a cada 0,1 s a partida montava o estado completo do jogador (`snapshot`), fazia uma cópia profunda dele e redesenhava o saque; média 4,8 ms, 771 de 1201 publicações acima de 4 ms.
2. **Trabalho repetido:** `stage_one_011` também publicava sozinho a cada 0,1 s, mesmo quando a partida já publicava.
3. **Cópias profundas** dos participantes no espectador.
4. **Baús:** a busca do lugar para soltar os itens repetia as mesmas contas de chão e de espaço livre (até 238 testes num baú de POI).

## Correções
- `stage_one_011.gd`: `publish_external_state(periodic)` só publica quando muda vida, escudo, vivo, arma escolhida, espaços ou munição; mudança só de revisão do mundo é publicada no máximo a cada 0,3 s. Quando a partida comanda, o refresh próprio de 0,1 s não roda. Estado próprio não é mais copiado.
- `battle_local_012.gd`: a publicação foi dividida em fatias (`STAGE_MARK`, `PUBLISH_MARK`) distribuídas entre os ticks, junto às fatias dos bots.
- `battle_spectator_012.gd`: cópia rasa dos participantes.
- `stage_authority_011.gd`: memória das contas de chão/espaço livre durante a busca de cada baú (limpa antes e depois). Resultado conferido idêntico em todos os 39 baús × 3 conjuntos de itens.

## Antes × depois (computador, 120 s)
| Medida | Antes | Depois |
|---|---|---|
| Quadro p95 | 22,3 ms | 19,6 ms |
| Quadro p99 | 24,6 ms | 21,1 ms |
| Pior quadro | 52 ms | 28,6 ms |
| Ticks da lógica da partida > 4 ms | 893 (máx. 34 ms) | 238 (máx. 12 ms) |
| `stage_one` `_process` média/máx. | 0,22 / 10 ms | 0,04 / 2,4 ms |
| Busca de saque dos 39 baús (total) | 516 ms | 467 ms |

## O que ainda pode travar
- Abrir baú num canto apertado ainda pode custar dezenas de ms na hora (busca de lugar para os itens).
- O começo da partida (criação dos bots) acontece atrás da tela de carregamento.
- Celulares fracos podem ter travadas da GPU/shaders que não aparecem nesta medição.
- Não afirmo que o jogo está livre de travadas.

## Testes
- 50 testes direcionados (baú, saque, palco, bots, batalha, eliminação, espectador, barra, inventário, granada, consumíveis, faca, royale): todos passaram.
- `bot_slices_021_test.gd` ajustado: o ciclo de fatias agora tem 2 marcas a mais (palco e publicação).
- Varredura completa (224 arquivos de teste): 221 passaram direto; os 3 testes de rede em par (online_room_wire, launcher_online_flow, loading_barrier) passaram no executor próprio `tests/run_pair_016.sh` (anfitrião 19/19, 29/29, 6/6; convidado 12/12, 3/3, 4/4).
