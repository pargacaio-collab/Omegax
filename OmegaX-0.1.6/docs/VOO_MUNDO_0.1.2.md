# Voo e apresentação do mundo — Alpha 0.1.2

Nave de transporte original e planador gravitacional com estrutura metálica e energia roxa, feitos em geometria compartilhada (dois lotes de material por modelo). As cinco skins existentes continuam utilizando seus modelos, esqueletos, materiais e controladores; novas poses aéreas são sobreposições suaves de passageiro, queda livre e planagem. Os modelos não foram substituídos. A aterrissagem usa a ação existente e mantém a visão em terceira pessoa.

O jogador usa colisão real de CharacterBody3D. A simulação de queda, abertura automática de segurança e pouso continua quando a entrada está bloqueada pelos menus. A ação de salto/planador reutiliza o botão circular Pular no mesmo lugar do HUD. A autoridade continua validando estados e posições; a apresentação não atribui dano, recompensa ou vitória.

Réplicas de bots utilizam as mesmas cinco skins e os modelos originais de armas. Avatares fora do campo de visão deixam de atualizar o esqueleto; o controlador existente reduz animações/cabelos distantes. Outros jogadores online recebem as mesmas poses e planadores por RemotePlayer.

O oceano ocupa quatro faixas fora dos limites originais ±288 m. Rio, lagos, altura e colisão do terreno permanecem preservados. Ondas, espuma e iluminação são calculadas num shader simples; há apenas um áudio de ondas e uma voz espacial de fogo para o incêndio mais próximo. As paredes técnicas ficam afastadas; a decisão de eliminação pelo oceano é autoritativa.

Figueiras usam uma malha compartilhada por estado, raízes aparentes e copa volumosa. Halo violeta, fogo e carbonização seguem os estados recebidos da autoridade. Não existe uma segunda simulação de cura ou incêndio na apresentação.

Casas e carros preservam modelos, colisões e distribuição existentes. Umidade, tinta gasta, pequenas rachaduras, hera e vidro trincado são geometria/cor incorporadas nas mesmas malhas e materiais. Carros recebem ferrugem, poeira e trincas. Nenhum colisor foi adicionado por esses detalhes.

Seis montanhas possuem trilhas visuais sobre caminhos do relevo original. As rotas são calculadas uma vez e disponibilizadas para a navegação. O pico central mais íngreme continua inacessível por subida comum; não foi alterado o relevo para forçar uma sétima rota. As trilhas não acrescentam colisão nem alteram a altura amostrada. `get_height()` e `get_normal()` permanecem exatamente como na 0.1.1.

O foley de pedra utiliza síntese própria: passos, aterrissagem e deslizamento, com até doze fragmentos minerais leves. Madeira, água e grama mantêm suas regras e vozes existentes.

## Arquivos

- `scripts/flight_models_012.gd`: modelos originais e geometria compartilhada.
- `scripts/flight_presentation_012.gd`: integração com estado autoritativo, áudio de voo, transporte e apresentação local.
- `scripts/battle_presentation_012.gd`: réplicas visuais dos bots e descarte entre partidas.
- `scripts/world_environment_012.gd`: oceano, litoral, figueiras e trilhas.
- `scripts/player.gd`, `orbit_camera.gd`, `mobile_controls.gd`, `skin_avatar.gd`, `remote_player.gd`: integração das poses, física e ação aérea no sistema existente.
- `scripts/terrain.gd`: somente consulta adicional de seis rotas naturais com cache.
- `scripts/abandoned_settlements.gd`, `world_props_009.gd`: acabamento dos objetos existentes.
- `scripts/movement_audio.gd`: material rochoso, passos, impacto e deslizamento.
- `art/ocean_012.gdshader`, `fig_energy_012.gdshader`, `fig_fire_012.gdshader`: shaders simples para compatibilidade/mobile.
- `audio/world_012/`: seis sons originais, com procedência e hashes em `ORIGINAL.json`.
- `tools/generate_world_audio_012.py`: gerador determinístico dos sons.
- `tools/capture_flight_world_012.gd`: capturas reais pelo renderizador da Godot.
- `tests/flight_world_012_test.gd`: física, poses, réplicas, oceano, estados das figueiras, trilhas e pedra.

## Integração

`FlightPresentation012.configure(world, session, combat)` recebe o mundo atual. Em modo local, conectar `action_requested(Dictionary)` à autoridade Battle Royale e chamar `apply_snapshot(snapshot)`. Online, o componente usa `Session.send_battle_action()` e `battle_state_received`. `RemotePlayer.set_flight_state(state, armed)` aplica pose e planador às réplicas humanas.

`WorldEnvironment012.configure(world)` prepara oceano e apresentação. `apply_state(figs)` aceita a lista autoritativa de figueiras ou um dicionário com `figs`. O sinal `ocean_contact(body)` permite antecipar a consulta autoritativa, sem decidir a eliminação no cliente.

## Verificação executada

Godot 4.6.3, mantendo renderização de compatibilidade do projeto:

- Voo/mundo/pedra: **36/36** verificações aprovadas. Queda física continua com entrada bloqueada, planador automático funciona, descida é limitada, recolhimento em baixa altura é negado e pouso usa chão real. As cinco skins mantêm poses finitas e identificação correta. Estados de figueira, oceanos, rotas e foley de pedra foram verificados.
- Regressão de materiais de movimento 0.0.8: **10/10** verificações aprovadas.
- Regressão das construções existentes: **122/122**, nove casas, **19.464 triângulos**, incluindo portas, paredes, pisos e telhados físicos.
- Capturas reais OpenGL de compatibilidade, Mesa llvmpipe: nave, planador, oceano e três estados de figueira; cinco skins em queda e planagem. Arquivos em `docs/previas/012-voo-mundo/`. Sem erros de shader. O driver de software emite apenas aviso de V-Sync indisponível.

As capturas são prévias dos componentes dentro da Godot; o teste integrado da partida utiliza a autoridade e os menus do projeto. FPS e áudio audível no Galaxy A07 não foram medidos neste ambiente. Não há promessa de 60 FPS baseada no renderizador de software.
