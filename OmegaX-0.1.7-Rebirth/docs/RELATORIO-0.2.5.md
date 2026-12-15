# Omega X — Relatório da 0.2.5 (hotfix da nave)

Android: versão 0.2.5, código 45. Protocolos sem mudança (LAN `0.1.9-r2`, servidor `0.1.6-r2`).

## 1. Vidro do piloto "bugado"

**Causa:** a cabine era feita de dois cascos quase do mesmo tamanho, um em cima do outro (moldura de titânio e vidro escuro, com diferença de poucos centímetros). A placa de vídeo não conseguia decidir qual face ficava na frente e a cabine piscava em manchas claras e escuras (z-fighting). Três hastes ainda atravessavam o vidro de um lado ao outro.

**Correção** (`scripts/flight_models_012.gd`, `_cockpit`): um único vidro facetado assentado no nariz, com moldura de titânio nas quinas e nas travessas, montante central no para-brisa, base escura de cada lado, faixa de reflexo do céu e o painel aceso por baixo do vidro. Sem faces sobrepostas.

## 2. Câmera da nave voltando sozinha

**Causa:** em `scripts/orbit_camera.gd`, um segundo depois de soltar a tela a câmera da nave voltava devagar para a posição fixa atrás da nave.

**Correção:** depois que o jogador mexe a câmera na nave, ela fica exatamente onde ele deixou até sair da nave. Num embarque novo (outra partida), ela começa atrás da nave como antes.

## 3. Testes

Executados no computador de testes (Godot 4.7.2, Linux). Não testado num celular real.

- `tests/ship_camera_024_test.gd` (novo): **6/6**. Com o código antigo da câmera: 3/6 (a câmera voltava para trás da nave).
- `camera_modes` 37/37, `flight_world_012` 36/36, `ship_energy_patch2_015` 40/40, `ship_patch4` 12/12, `flight_patch2` 24/24, `flight_stability_patch` 22/22, `render_clip_patch4` 92/92, `flight_014_state` 13/13, `flight_main_patch3` 10/10, `spectator_chain_014` 20/20.
- A cabine nova foi conferida em imagens de quatro ângulos.
