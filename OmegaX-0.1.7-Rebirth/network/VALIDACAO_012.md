# Rede Alpha 0.1.2

A fachada `Session` preserva ENet/IP/VPN e WebSocket. O protocolo 0.1.2 anuncia `features_012`, os mesmos cinco personagens e oito emotes. Battle Royale usa o identificador `battle_royale`.

- A autoridade controla nave, salto, queda, planador, pouso, dano, oceano, loot, figueiras, relógio, eliminações e resultados. Pacotes de posição aérea validam a previsão, sem reposicionar a nave. Inventários de outros participantes permanecem privados.
- Capacidade humana configurável entre 2 e 32; bots adicionais respeitam o total de 32. Salas sem adversários e sem bots não iniciam uma vitória gratuita. Entradas tardias em Battle Royale ativo são rejeitadas com uma mensagem explícita; não há reconexão automática de eliminado.
- Marcações são compartilhadas somente com aliados. O cliente recebe o mesmo ponto nos mapas e mundo. Mudar equipe durante BR ativo é bloqueado.
- BR não permite renascimento. Zumbi permite dois renascimentos por tentativa; Exploração preserva o renascimento. Resultados possuem `match_id` e uma única recompensa de conclusão; XP de eliminações já creditado é descontado. Pedir replay não reinicia a partida dos outros participantes.
- O oceano elimina mesmo durante proteção de spawn e com escudo. Figueiras curam ou queimam pela autoridade, e seus estados são enviados em `world_state`.

## Verificação executada

- `tests/network_012_test.gd`: 38/38 verificações de autoridade e regressões.
- `tests/network_011_test.gd`: 37/37 verificações preservadas; exigência de versão atualizada para 0.1.2.
- `tests/time_rules_011_test.gd`: 55/55 verificações de relógio.
- `python3 tools/test_enet_011.py`: 52/52 verificações em três processos Godot reais, inclusive entrada tardia em Exploração, escudo, consumo, baús, munição por slot, granadas e marcas somente para aliados.
- `python3 tools/test_enet_012.py`: 40/40 verificações em três processos Godot reais, inclusive nave acima de 100m, salto/planador, mapa aliado, relógio, figueiras, inventário vazio, coleta real, combate com escudo, vitória de equipe, colocação, bloqueio de renascimento e recompensa persistida uma vez.

- `python3 tools/test_websocket_godot_012.py`: 16/16 verificações com o serviço Node de produção e cliente Godot real, incluindo health 0.1.2, capacidade de voo, relógio, inventário vazio, ausência de avatares duplicados de bots e regra explícita de renascimento.
- `cd server_backend && npm test`: 82/82 testes Node aprovados, incluindo WebSocket real; relatório do backend em `server_backend/README.md`.

As verificações ENet foram locais e não medem latência de internet ou FPS no Galaxy A07. A implantação de um servidor público e testes entre celulares não foram executados nesta sessão. Os testes e relatório do backend Node ficam em `server_backend`.
