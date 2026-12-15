# Sobrevivência e recompensas — Alpha 0.1.2

## Ondas e renascimento

`network/zombie_rules.gd` mantém os inimigos e o combate existentes, mas encerra o modo Zumbi após **10 ondas** por padrão. A configuração aceita de 1 a 50 ondas e intervalo de 0 a 120 segundos. A primeira onda é a 1. A próxima só começa quando todos os inimigos e todos os spawns pendentes da anterior terminam. A última onda concluída emite um único evento de fim de partida; não existe onda 11 no padrão.

O limite simultâneo continua em 18 zumbis. Para um jogador, o padrão contém 8, 10, 12, ..., 26 inimigos por onda: 170 no total. O Battle Royale não inicia a simulação de zumbis. O modo Exploração conserva as regras anteriores.

`MatchRewards012.respawn_limit(mode)` define 2 renascimentos no Zumbi, nenhum no Battle Royale e preservação da política anterior nos outros modos. A interface e a autoridade da partida aplicam a política; a classe de recompensas não instancia jogadores.

## Recursos finitos

As nove transições anteriores à vitória fornecem a cada jogador vivo 90 munições médias, 120 leves, 20 cartuchos, 10 pesadas e 100 de cinta. `StageAuthority011.on_wave_completed` entrega esses valores diretamente às reservas, respeitando os limites de cada calibre. Só o excedente pode virar item no chão. Assim, um pool cheio de 128 drops não elimina a reposição necessária às ondas seguintes. O evento é deduplicado por partida e onda; a última onda e o Battle Royale não fornecem essa reposição.

Nas transições 3, 6 e 9, até cinco baús abertos podem ser reabastecidos se estiverem a pelo menos 24 metros de todos os jogadores vivos. Eliminações podem fornecer munição adicional com chance configurada na autoridade. Não há munição infinita.

Verificação matemática e de inventário do padrão solo: os 170 zumbis requerem 780 tiros corporais do rifle existente, com 25 de dano e o HP real de cada onda. O carregador/reserva iniciais fornecem 120 tiros; as nove reposições fornecem 810. Sobram 150 dos 930 tiros garantidos, antes de contar baús ou drops. Isso demonstra disponibilidade suficiente para acertos corporais, sem equivaler a uma campanha humana concluída ou a garantia de vitória para qualquer precisão.

## XP e persistência

`scripts/match_rewards_012.gd` centraliza o cálculo configurável:

- Zumbi: vitória 1.200 XP, ondas concluídas 10 × número da onda (550 no padrão completo), última onda 200 XP, eliminações 25 XP cada.
- Battle Royale: vitória 3.000 XP, primeiro lugar mais 1.000 XP, eliminações 100 XP cada. Derrotas com ao menos 60 segundos também recebem bônus proporcional à colocação.
- Sobrevivência: 5 XP por 30 segundos completos, após participação mínima de 60 segundos, até 300 XP.

O XP de eliminações já entregue durante a partida é deduzido por `kill_xp_credited`. `calculate` devolve `xp` como o valor **adicional** a creditar e `total_xp` como o total da partida. Não se deve conceder novamente o XP das ondas ou das eliminações fora dessa política.

`Profile009.award_match_result` valida o resultado e salva XP e recibo da partida juntos. Resultados repetidos com o mesmo `match_id` não concedem XP novamente, inclusive após reabrir o perfil. O histórico privado guarda os últimos 512 recibos; nenhum nome, skin, música ou progresso anterior é reinicializado. Em rede, o método deve receber somente resultados provenientes da autoridade da sessão, nunca valores arbitrários enviados por clientes.

## Integração

`ZombieWorld` expõe os sinais `wave_started(event)`, `wave_completed(event)`, `enemy_eliminated(event)` e `match_finished(result)`. `get_match_result()` devolve uma cópia do resultado concluído. `finish_attempt(false)` encerra uma derrota; vitória antecipada é rejeitada enquanto as ondas não estiverem concluídas. Configurar nova partida produz outro `match_id`.

O resultado contém `match_id`, `mode`, `won`, `finished`, `status`, `placement`, `duration`, `kills`, `zombie_kills`, `wave`, `max_waves`, `waves_completed`, `stats`, `xp` e o detalhamento `rewards`. O snapshot da simulação inclui `completed`, `phase`, `max_waves` e `waves_completed`.

## Verificação focada

- `tests/zombies_rewards_012_test.gd`: 25/25 verificações; dez ondas reais da regra de combate, 170 eliminações, limite simultâneo, término único, derrotas, cálculo de XP, persistência e deduplicação após recarregar o perfil.
- `tests/zombie_completion_012_test.gd`: 9/9 verificações; uma onda curta com `ZombieWorld` real e apresentação, ataques válidos, resultados/sinais únicos e reinício com outra identidade.
- `tests/zombie_resources_012_test.gd`: 10/10 verificações; pool de drops saturado, limites de reserva, deduplicação, exclusão do Battle Royale e dez ondas usando recargas reais do inventário.
- `tests/zombie_rules_007_test.gd`: 50/50 verificações anteriores aprovadas.

Os testes foram executados em Godot 4.6.3 headless, com dependências isoladas dos arquivos ainda em edição por outras frentes. Não medem FPS no Samsung A07 nem substituem a revisão visual e a partida integrada em dispositivo.
