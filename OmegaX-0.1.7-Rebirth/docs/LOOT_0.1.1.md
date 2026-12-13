# Loot, consumíveis e granadas — Etapa 1

O projeto existente usa `StageOne011` como ponte de integração. O solo executa `StageAuthority011`; salas enviam somente pedidos por `Session.request_stage_action` e recebem o estado da autoridade. O inventário da partida não altera os cosméticos, nickname ou salvamentos permanentes.

## Conteúdo e regras

- Seis slots com ferramenta e rifle iniciais; os demais modelos de armas existentes continuam como loot. Slots vazios aceitam novos itens. Pilhas têm limites; munições alimentam reservas por calibre em vez de ocupar slots. A ferramenta cosmética permanece disponível.
- Mini Escudo: 2 s, +25 até 50, início permitido somente abaixo de 50. Escudo Grande: 5 s, +50 até 100. Kit Médico: 8 s, HP até 100 sem alterar escudo. Itens só são gastos ao concluir. Movimento, dano, eliminação ou uma ação prioritária interrompem o uso.
- HP e escudo máximos de 100 cada. Dano consome escudo antes de HP. O domínio mantém referência ao estado autoritativo do jogador, evitando uma segunda cópia independente de vida.
- Recarga usa reservas finitas: rifle/média, SMG/leve, escopeta/cartuchos, sniper/precisão, metralhadora pesada/cinta. Cada instância de arma mantém seu carregador ao ser descartada e coletada.
- Baús de metal escuro com runas roxas, tampa articulada, colisão sólida e áudio espacial. Pontos predefinidos nos quintais/clareiras, distribuição sorteada pela semente da partida. Cada baú abre uma vez e libera quatro pilhas, incluindo arma e munição compatível. Sniper e metralhadora têm pesos menores.
- Granadas: pilha máxima seis, arremesso com gravidade, colisão por segmento físico e rebote, fusível de 3 s, raio 7,5 m. A explosão é um evento autoritativo; os sistemas existentes aplicam dano/eliminação e verificam obstáculos. O cliente não envia dano nem alvos.
- Troca de inventário cheio requer um slot explícito; sem confirmação, o item permanece no chão. Arrastar entre slots só reorganiza/troca; descarte é uma ação separada. O item substituído reaparece no chão com suas propriedades.

Regras, tempos, limites e pesos podem ser ajustados em `item_catalog_011.gd` (`ITEMS`, `CHEST_WEIGHTS`, `DEFAULT_RESERVES`, `chest_weights`). As cores vêm exclusivamente de `RarityCatalog011`, separadas da energia roxa do escudo e do marcador azul.

## Integração

`StageOne011.configure(world, session, online_world)` conecta a apresentação ao mapa já criado. Sinais: `inventory_changed`, `vitals_changed`, `action_changed`, `interaction_changed`. O HUD recebe snapshots seguros, escolhe slots e envia comandos de uso, interação, troca e descarte. Não existem itens de demonstração na interface do produto.

O controlador oferece `select_slot`, `use_slot`, `move_slot`, `drop_slot`, `interact_nearest`, `replace_with_nearest`, `throw_grenade`, `cancel_action`, `has_weapon`, `take_reload_ammo`, `get_ammo_reserve`, `record_magazine`, `get_weapon_magazine` e `reset_player`. `get_selected_item_id` serve às consultas por quadro sem copiar o inventário. `absorb_damage` processa o dano completo no solo e atualiza o combate existente uma única vez.

## Recursos e desempenho

`ItemModels011` combina cada modelo de pickup em uma superfície e compartilha geometria/material. `ItemIcons011` usa desenhos vetoriais originais. Anéis de raridade usam um MultiMesh de até 128 itens; fumaça/faíscas usam um pool de seis efeitos com 12 peças cada. Lotes vazios não renderizam. Itens distantes deixam de aparecer; só baús próximos reproduzem o hum. Não são criadas luzes dinâmicas para cada item ou granada.

Nove efeitos sonoros originais são gerados offline por `tools/generate_loot_audio_011.py`. SHA-256 e autoria estão em `audio/loot_011/ORIGINAL.json`. Não contêm amostras externas.

## Verificação deste módulo

- `tests/loot_domain_011_test.gd`: 37 verificações de pilhas, limite de inventário, troca explícita, reservas, calibres, consumíveis, referência de vida, interrupções, baús únicos, coleta, fusível, requests malformados, reprodução por semente e obstáculos.
- `tests/loot_runtime_011_test.gd`: 23 verificações da ponte, apresentação e modelos, seleção sem uso acidental, carregadores de duas armas iguais, limpeza de animação, limites de pools, tampa aberta e rebote contra uma parede física real.
- Captura OpenGL real dos dois shaders e modelos em `previas/loot-011.png`.

Os testes deste módulo usam Godot 4.6.3; validação multiplayer integrada e FPS no aparelho são registrados separadamente na revisão geral. Esta etapa não implementa um Battle Royale completo.
