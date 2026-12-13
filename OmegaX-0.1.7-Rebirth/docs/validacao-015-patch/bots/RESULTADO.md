# Bots nativos: prova da correção 0.1.5 Patch

A pausa vinha das ligações temporárias de cada caminho: a origem em movimento quase nunca reutilizava a chave exata do cache. Cada pedido validava até 32 conectores com amostras a cada 35 cm e três raios por amostra. O grafo de 634 pontos/2624 arestas já estava em cache; essas consultas de ponta ainda aconteciam durante a partida.

A autoridade agora distribui esse trabalho entre os bots, com teto compartilhado de 192 unidades e 2 ms por tick, preservando cada teste real de parede, apoio e inclinação. O conector válido mais próximo é tentado primeiro, com continuação até os 16 candidatos originais quando necessário. Caminhos aceitos e locomoção em cada tick continuam ativos enquanto outro pedido avança. O grafo compatível é instalado durante a carga. Visão e audição compartilham células espaciais; distância precede o raio de audição. Alvos de loot já bloqueados são validados antes de reclassificar o mapa, e consultas de catálogo deixam de copiar estruturas imutáveis.

Medição controlada: mesma cena real, semente 1515, 25 bots, 200 ticks de autoridade de 0,1 s. A versão anterior é carregada em memória a partir da pasta original, sem alterá-la.

| CPU por tick | 0.1.5 anterior | Patch |
|---|---:|---:|
| média | 27,217 ms | 3,157 ms |
| p95 | 130,862 ms | 5,324 ms |
| máximo | 231,247 ms | 7,213 ms |
| raios p95 | 7408 | 236 |

Os 25 bots se deslocaram; zero travessias de parede; maior passo horizontal/vertical combinado 0,598 m. O trabalho de navegação medido ficou em até 2,025 ms por tick. Em teste separado, 25 pedidos simultâneos receberam caminhos em 27 ticks (espera máxima 2,6 s), com no máximo uma conclusão por tick; cada segmento foi novamente validado contra o mundo real.

Partida natural completa, sem comandos de eliminação: 26 participantes pousaram, 36 baús abertos (7 internos), 130 coletas reais, 455 tiros, 3870 de dano, 24 eliminações em combate e um sobrevivente aos 551,9 s simulados. Inventário, munição finita, cura, granadas, tempestade, nove casas e recuperação nos desníveis passaram nas verificações existentes. O teste de partida usa apenas salto/direção legais do humano; não equipa nem reposiciona bots.

Verificações: IA 28/28; portas/navegação 22/22; recuperação 6/6; objetivos 4/4; altura 40/40; estabilidade/espectador 16/16; loot de eliminação 27/27; regras BR 48/48; partida completa 6/6; orçamento simultâneo 4/4. Dados e logs completos: [proof.json](proof.json), [checks.json](checks.json).

Os números são CPU de Godot neste computador, sem equivalência afirmada com FPS de Android físico. O orçamento de tempo é cooperativo e pode exceder alguns microssegundos ao terminar uma consulta individual; o teto de unidades também se aplica. Avisos finais de recursos de áudio no teste do mundo foram inspecionados com `--verbose`: não apontaram objetos da IA/navegação.
