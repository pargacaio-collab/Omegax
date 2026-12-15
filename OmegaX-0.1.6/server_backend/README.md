# Omega X — autoridade online 0.1.2

O servidor mantém movimento, dano, escudo, inventário, baús, granadas, horário, zumbis, transporte aéreo e resultado das partidas. `npm ci && npm start` inicia `/health` e `/play`; use WSS em produção. Execute `npm test` para os testes de domínio e de WebSocket real.

## PVP humano

Crie com `game_mode: "pvp"` e `pvp_options: {max_players: 2..32, team_mode: "ffa"|"auto"|"manual", team_count: 2..16}`. O dono pode atualizar `pvp_options` antes do início e atribuir equipes manuais com `pvp_assign: {target, team_id}`. Cada equipe configurada precisa estar ocupada; no modo livre cada humano é adversário. O padrão permite 32 humanos em modo livre.

`pvp_state` replica equipes, participantes, eliminações e vencedor. O início posiciona inimigos com ao menos 24 m de distância e preserva 100 HP, zero escudo e a arma inicial. Aliados não causam dano; não há bots, zumbis, tempestade ou renascimento em PVP. A última equipe viva vence, inclusive após desconexão dos adversários; companheiros eliminados recebem a vitória da equipe. Novas entradas são bloqueadas após o início.

## Battle Royale

Crie a sala com `game_mode: "battle_royale"` e `battle_options: {max_players: 2|4|8|16|32, bot_count: 0..25, difficulty: "easy"|"normal"|"hard"}`. O limite humano é respeitado; no início os bots são reduzidos para nunca ultrapassar 32 participantes. Apenas o dono inicia. São necessárias duas facções adversárias. Os cinco visuais são preservados. Todos começam com 100 HP, zero escudo e inventário vazio.

`battle_action` recebe salto, direção e planador. O servidor simula nave, queda e planagem; posições arbitrárias enviadas por clientes não movem atores aéreos. `battle_state` inclui rota, estados dos participantes e configuração do voo. Bots usam o mesmo inventário, baús, munição finita e cálculo de tiros dos jogadores. O estado normal de jogadores não repete os bots: eles são apresentados por `battle_state`.

`battle_state.storm` fornece aviso, zonas atual/seguinte e fechamento autoritativo exclusivo do BR. Seu dano reduz HP diretamente sem consumir escudo nem respeitar proteção de renascimento. Após uma eliminação, `battle_state.participants` e o recibo pessoal preservam `killer_id`, `killer_nick`, `elimination_id`, `elimination_position` e `eliminated_at` para acompanhar o eliminador; o resultado global atualiza o recibo sem conceder XP outra vez.

O início de cada partida sorteia um horário compartilhado, que continua com os menus abertos. Marcadores pertencem ao autor e à equipe aceita; adversários não os recebem. Não são permitidas novas entradas no Battle Royale iniciado: reconexão e espectador tardio não estão implementados. Crie uma nova sala para trocar a composição da partida.

## Mundo, recursos e encerramento

`chest_points_012.json` contém pontos exportados e validados no cenário Godot, incluindo interiores e florestas. O sorteio usa 3–5 baús por região, máximo 64, espaçamento e proteção moderada contra repetição de armas; rifle de assalto tem peso primário 18/100. O oceano elimina ignorando escudo/proteção apenas ao tocar a água ou cruzar limites técnicos. `world_state` sincroniza as figueiras, cura, incêndio e carbonização.

O modo Zumbi termina em dez ondas; há dois renascimentos. Ondas intermediárias concedem reservas finitas diretamente ao inventário, inclusive se o limite de itens no chão estiver cheio; certas transições reabastecem baús distantes. Exploração mantém renascimento sem limite.

`match_result` tem recibo estável `match_id`, resultado, estatísticas e a recompensa calculada pelo servidor. XP por eliminação já creditado é descontado do prêmio adicional; o perfil persistente do cliente registra o recibo uma vez. Vitória BR concede base 3.000 XP + primeiro lugar 1.000; Zumbi base 1.200 + ondas e bônus final. Os clientes não podem declarar vitória nem informar o valor do prêmio. Servidor/cliente locais não substituem uma conta autenticada: persistência de conta e Google OAuth ainda exigem a infraestrutura externa preparada na etapa anterior.

`play_again`/`restart_match` só reinicia imediatamente uma sala terminal com um único humano e seu dono. Com outros humanos, transmite pedido e exige nova sala/aceite: nunca reinicia a partida dos outros unilateralmente. A simulação não pausa globalmente com interfaces abertas.

## Validação

A suíte cobre regressões anteriores, dez ondas completas, abastecimento com pool cheio, distribuição de baús, amostra de 5.000 armas, limites de renascimento, oceano, figueiras, voo, privacidade de marcadores e combate real através de sockets com vitória, XP e proteção contra repetição. `websocket_pvp_load012.test.mjs` abre 32 sockets WebSocket reais no processo de produção e valida 16 equipes, capacidade, pontos de início e vitória após desconexões. Um segundo caso abre 32 sockets contra a mesma autoridade com posições controladas pelo teste e verifica tiros aliados, dano/morte inimigos, snapshots para todos, ausência de renascimento e desconexão. Isso não representa 32 celulares físicos. O teste Godot↔Node de produção fica em `tools/test_websocket_godot_012.py` na raiz do projeto. FPS no celular precisa ser medido no aparelho.

