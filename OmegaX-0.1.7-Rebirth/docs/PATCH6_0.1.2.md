# Omega X Alpha0.1.2 — Patch6

Continua a última entrega disponível, Patch4. Não foi encontrado um Patch5 no workspace; o número6 segue o pedido do usuário. Projeto Godot/GDScript preservado, Android versão0.1.2/código23. Pastas anteriores não foram sobrescritas.

## Alterações

- **Praias sem grama:** a geração de tufos antes verificava água, inclinação e altitude, mas não a superfície de areia. Agora exclui a faixa costeira esculpida (com margem para a largura do tufo) e a mistura de areia do próprio shader. A vegetação interior continua. Não houve alteração de alturas, mapas, colisões, árvores ou objetos.
- **Lobby simétrico:** painéis laterais com300px na resolução base, margens e alinhamentos equivalentes e personagem no eixo central. O antigo texto3D amarelo e contornado foi substituído por uma placa2D nítida com nickname real e badge de LVL, projetada acima da cabeça/orelhas. Mantidos controles, PVP, emotes, salvamento e idle. Layout exercitado em1280×720 e640×360.
- **Braços e mãos:** o primeiro modelo usava cápsulas estreitas e uma mão girada sem dedos construídos. Agora há antebraços com perfil elíptico e espessura variável, transição de punho, palma e dedos/polegares articulados em segmentos para gatilho, apoio e melee. Cores de pele, mangas e luvas continuam específicas de cada skin. A profundidade do viewmodel foi ajustada para mostrar a mão de gatilho, preservando o centro de mira e as poses de mundo, ADS, recuo e recarga.
- **Safe zone:** o teste antigo validava somente o centro da próxima zona; um círculo grande podia avançar muito para o oceano. Cada próxima zona agora valida o contorno costeiro com margem interior e a contenção na zona anterior. Finais também verificam água e terreno acessível. O círculo inicial de300m envolve a ilha (cuja costa chega a285m), com pequena faixa de mar inicial; os círculos seguintes ficam contidos em terra, sem deslocamentos arbitrários para o oceano. Godot e Node compartilham seleção determinística. Minimap e parede3D representam o mesmo centroX/Z e raio, inclusive raiozero final; o minimapa projeta o perímetro pelo mesmo mapeamento dos ícones.

## Verificação

- Praia:5/5 verificações;8.457 tufos de áreas arenosas ficaram invisíveis, zero tufos visíveis na areia,2.532 preservados em áreas interiores e64 na amostra central. Capturas com grama efetivamente habilitada mostram praia/enseada e interior.
- Lobby:16/16 verificações de layout com OpenGL,18/18 de toque e62/62 de equipamentos, emotes, perfil e configurações.
- Mãos:716/716 verificações específicas das cinco skins e seis armas, além de145/145 modelos/ADS/recuo/recarga,37/37 locomoção e36/36 regressões de materiais e efeitos. Quinze capturas reais de renderização em `validacao-patch6-012/hands/`.
- Tempestade:369.736 verificações de geometria com64 sementes e todas as fases;1.749 de mapeamento minimapa/mundo;29/29 de balanceamento existente. Oito testes Node do sistema de tempestade e geometria passaram. Testes adicionais consultaram o terreno exportado real nas oito fases para três sementes. Contenção avaliada no perímetro, não somente no centro.
- Cena principal:28/28 verificações de combate, inventário, morte, replay, lobby e XP.

As capturas são reproduções controladas em Godot4.6.3/OpenGL/Mesa llvmpipe, não medição em aparelho. FPS no A07, Godot4.7.2 Android, internet móvel e partidas com32 celulares físicos não foram testados nesta entrega. Não foi gerado APK. Os testes de tempestade desta entrega são focados; não se declara que toda a suíte de rede foi repetida.

## Preservação e arquivos

Cinco GLBs preservados byte a byte (hashes em `validacao-patch6-012/skins-preservadas.json`). Mantidos mapas, armas, loot, inventário, vida/escudo, zumbis, bots, multiplayer, emotes, músicas, câmera, carregamento rápido, minimapa instalado, transições e progresso. Não foram importados recursos de outros jogos. Servidores WebSocket hospedados precisam receber os módulos atualizados; nenhum serviço externo foi publicado.

Lista: `ARQUIVOS_PATCH6_012.json`. Principais scripts: `terrain.gd`, `grass_field.gd`, `launcher.gd`, `skin_preview.gd`, `simple_gun.gd`, `storm_rules_012.gd`, `storm012.mjs`, `minimap_009.gd`, `storm_presentation_012.gd`, testes e ferramentas de reprodução.

## Instalação

Projeto completo: extrair em pasta nova e abrir project.godot. Patch compacto: exige a última entrega **Patch4**; fazer backup e extrair dentro da pasta que contém project.godot, substituindo os arquivos. Use apenas um dos downloads. Mantendo pacote e assinatura ao exportar Android, os dados existentes são preservados. Compactação sem perda de modelos, texturas e áudio.
