# Relatório 0.2.8 — arma que não trocava pela barra (código 48)

## Relato
"O bug é sempre no terceiro slot da arma, que eu clico e não vai. Depois do início da partida. Talvez o problema seja as próprias armas que estejam bugadas, não o inventário."

## Causa (reproduzida)
`scripts/game_hud.gd` guarda uma lista antiga `INVENTORY_IDS` só com as 6 armas originais
(`melee, rifle, smg, shotgun, sniper, heavy`). As 3 armas da 0.1.9 (`dmr`, `tactical_shotgun`,
`compact_smg`) não estão nela. Ao tocar num espaço com uma delas:

1. `select_slot` selecionava o espaço e o mundo equipava a arma nova;
2. `set_selected_weapon(id)` ignorava a arma (não estava na lista), e `_selected_weapon` ficava com a anterior;
3. `weapon_selected.emit(_selected_weapon)` mandava a arma **anterior** para `online_world.select_weapon`,
   que procurava o espaço dela e voltava para lá na mesma hora.

Para o jogador o toque "não pegava". Não era o espaço: era a arma. As 3 armas saem dos baús com o
mesmo peso das outras (1 em cada 3 armas pegas), por isso aparecia em quase toda partida.

## Correção
- `set_selected_weapon` aceita qualquer arma válida (`ItemCatalog.is_weapon`).
- O toque no espaço envia a arma que está de fato no espaço (`item.id`), nunca a anterior.
- A lista antiga continua igual (é a ordem salva do modo sem baús); nada foi removido.

## Provas
| Teste | Antes | Depois |
|---|---|---|
| 8 armas × 6 espaços, toque de dedo (`tests/weapon_slots_028_test.gd`) | 30/48 (todas as 18 falhas em DMR, Escopeta Tática e SMG Compacta) | 48/48 |
| Partida real: nave → salto → planador → pouso → 6 armas pegas do chão pelo COLETAR → toques por 60 s com bots | 11/23 (as 12 falhas só nessas 3 armas) | 24/24 |
| Mesma partida real, outra sequência de toques, 90 s | — | 37/37 |

Medido no computador com toques de tela simulados (InputEventScreenTouch), não num celular físico.

## Testes
- Novo: `tests/weapon_slots_028_test.gd` (48/48), também confere o nome da arma na barra.
- `hotbar_android_026` 15/15 (toque cancelado pelo Android, fresta, borda continuam valendo).
- Varredura completa (225 arquivos de teste): 220 passaram direto; `online_world` (18/18) e `audio_system_014` (154/154) passaram sozinhos; os 3 testes de rede em par passaram no `tests/run_pair_016.sh` (anfitrião 19/19, 29/29, 6/6; convidado 12/12, 3/3, 4/4).
- Não afirmo que o jogo está livre de bugs; este bug específico foi reproduzido antes e não aparece mais depois da correção.
