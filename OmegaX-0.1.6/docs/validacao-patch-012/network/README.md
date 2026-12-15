# Validação da rede — 0.1.2 Patch

Executado no projeto `Omega-X-0.1.2-Patch`, com Node 24.22.1 e Godot 4.6.3. A versão original foi preservada.

- `npm test`: 99/99 testes aprovados, incluindo regressões e sockets WebSocket reais.
- `tools/test_websocket_godot_012.py`: 16/16 verificações do cliente Godot contra o processo Node de produção.
- `tests/pvp_network_012_test.gd`: 500/500 verificações da autoridade Godot de PVP.
- Primeiro caso de `websocket_pvp_load012.test.mjs`: 32 conexões simultâneas ao processo de produção; 16 equipes de dois; 33ª entrada recusada; inimigos separados por pelo menos 24 m no cenário exportado; vitória da equipe após desconexões; um recibo de recompensa por sobrevivente.
- Segundo caso: 32 conexões simultâneas à mesma `GameService` com cenário plano e posições de teste; tiro aliado não causa dano; tiros inimigos, morte e snapshots chegam aos 32 clientes; renascimento recusado; saída de jogador replicada; ausência de zumbis e de tempestade no PVP. Apenas o teste controla posições, e as ações passam por JSON/WebSocket.
- Tempestade BR em WebSocket real: dois clientes recebem a mesma fase `WARNING`/`SHRINKING`, centro, raio interpolado e horário autoritativo. Dois pulsos reduzem HP 100→95→90 sem reduzir escudo 100, mesmo com proteção de início ativa. Pedidos falsos para alterar a zona são ignorados ou rejeitados. O teste acelera apenas os tempos na autoridade de teste.
- Metadados BR: teste de cadeia A→B→C confirma eliminador, nome, posição, horário e identificador estáveis nos snapshots e no recibo, mesmo após desconexão do eliminador.
- Exportação final: 101 candidatos de baús, 25 interiores, 6 figueiras e 773 árvores; menor distância de candidato ao início central de 12 m. Os candidatos de `world.json` e `chest_points_012.json` são idênticos.

Os sockets foram executados na mesma máquina. Não foram usados 32 celulares físicos e não há medição de FPS móvel, latência de internet ou teste de hospedagem pública.
