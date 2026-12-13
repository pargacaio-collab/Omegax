# Omega X Alpha 0.1.2 — Patch 3

Projeto existente preservado, Godot 4.6.3/GDScript/OpenGL Compatibility. Esta entrega continua o Patch 2. Android mantém versão 0.1.2, código interno 21; nome, pacote e configurações de exportação padrão permanecem. As pastas anteriores não foram sobrescritas.

## Correções e causas

- **PVP travado no lobby:** o tratamento global de ScreenTouch consumia os toques antes do PopupMenu nativo do OptionButton. Seletores embutidos substituem as janelas popup, com capacidade 2–32, equipes automáticas/manuais e rolagem do painel. Fechar pelo botão Concluído continua acessível em telas pequenas.
- **Drops de zumbis suspensos:** a posição de morte podia representar olhos/corpo, e era reutilizada sem consultar apoio; a apresentação ainda acrescentava oscilação vertical. A autoridade resolve o chão ou superfície física válida, e a base da malha assenta nela. O item continua coletável e sincronizado.
- **Munições:** preservada a chance geral configurável de 62% de um zumbi deixar munição. Quando o drop ocorre, cada um dos cinco calibres existentes tem 20% de chance, independentemente da arma equipada. Não há munição infinita. Godot e backend usam a mesma regra.
- **Feed BR:** três mensagens pequenas de eliminação, fundo transparente, nomes reais e desaparecimento após seis segundos. A antiga caixa escura grande foi retirada desse modo. Modos solo preservam suas regras de chat.
- **Costa:** a antiga borda era quadrada. Um contorno original oval e irregular com enseadas altera somente a faixa externa, conectando praia e fundo oceânico. Mantidos 64 chunks/32.768 triângulos e 9.260 alturas interiores. A costa, água mortal, navegação e backend compartilham a mesma regra. O minimapa reflete o contorno real. Não foram usados recursos de Athena ou outros jogos.
- **Loot na ilha:** preservados 101 candidatos, 25 dentro de casas, com distribuição validada por centro e oito direções da ilha. Mantidos seis pontos válidos de cura, 442 objetos e 35 spawns seguros de zumbis. Duas árvores comuns que ficaram sobre a nova costa foram excluídas dessa distribuição: total 750.
- **Queda e planador:** queda limitada a 24 m/s e planagem a 4 m/s, com aceleração/frenagem graduais. O pouso previsto antes não recebia confirmação da autoridade; depois de 0,6 s, snapshots aéreos podiam recolocar o personagem no ar. Agora o pouso é validado contra apoio e colisão, confirmado uma vez e não é desfeito por pacotes antigos. A réplica também parou de extrapolar além do horizonte de previsão de 0,2 s. Corrigida a animação de salto permanente de humanos remotos após o pouso.
- **Bots nas casas:** o movimento podia substituir instantaneamente a altura por um piso inferior ao passar pela varanda/telhado. Agora há passos de apoio limitados e queda física nas diferenças grandes, com estado de animação próprio para pequenas quedas. Desvios ficam estáveis e objetivos persistem. Corrigido ainda um filtro que fazia um bot com somente ferramenta melee parar de procurar armas. A IA é original do Omega X, sem código de jogos proprietários.
- **Mãos em primeira pessoa:** braços e mãos usavam material branco comum. Materiais próprios de cada instância agora seguem pele, luvas e mangas da skin equipada, nas cinco skins; não mudam as cores de outro jogador.
- **Lobby:** a prévia perdia metade da resolução quando a largura passava de 640 px. Agora usa resolução nativa limitada, mantém idle/respiração e conserva um único viewport. Emotes virou um botão compacto de 150×38 px.
- **Autoria na interface:** o nome do criador foi retirado da abertura, carregamento e rodapés. Fica somente em Configurações → Sobre a Project X, junto com o nome e a logo da equipe; a mesma opção existe no menu de pausa.
- **Carregamento:** o overlay opaco agora permanece até a textura completa do minimapa e os buffers de vegetação de toda a ilha estarem prontos. A geometria, casas, árvores e objetos são criados antes disso. Na partida solo, a nave/ondas e controles só são liberados ao concluir a preparação. Não há pausa global das outras pessoas online. Mantidos LOD e pool limitado de renderização: os dados estão preparados, mas não se desenha a ilha inteira com detalhe máximo. A grama começa a aparecer suavemente durante a aproximação abaixo de 55 m; objetos próximos retomam seu LOD antes do pouso. O shader instanciado de grama também é aquecido sob a tela de carregamento.

## Verificação desta entrega

| Teste | Resultado |
| --- | --- |
| PVP/lobby: touch real, seleção, 32 participantes manuais, rolagem e fechamento | 18/18 em 1280×720; 18/18 em 640×360; 18/18 com OpenGL |
| Launcher e abertura, incluindo autoria removida | 35/35 e 5/5 |
| Drops, distribuição, mãos e feed | 36/36 |
| Costa / distribuição do mundo | 9/9 e 48/48 |
| Carregador real até liberar HUD, minimapa pronto e cache em quatro quadrantes | 9/9 no preset baixo; 9/9 no máximo |
| Cena principal: combate, itens, morte, replay, lobby e XP | 28/28 |
| Voo humano em tempo real | 10/10; 31,8 s, 1.905 amostras físicas |
| Regras de voo/pouso / regressão / apresentação de réplicas | 48/48, 24/24 e 22/22 |
| Bots: nove casas, 18 trajetórias de entrada/saída e nove saídas dos telhados | 40/40 |
| Bot com melee continua buscando arma | 4/4 |
| Partida natural acelerada de bots | 6/6 |
| Servidor Node, incluindo 32 conexões WebSocket e tempestade compartilhada | 110/110 |
| ENet real: anfitrião e dois clientes | 40/40 |

Em 10.000 mortes simuladas foram emitidas 6.185 munições, com 1.206–1.264 ocorrências por calibre. A distribuição é aleatória; não garante a munição desejada a cada sequência de mortes.

No teste de voo em tempo real: maior deslocamento entre amostras 0,438 m, queda máxima 24 m/s e maior desvio local/autoridade 2,21 m; pouso legítimo confirmado sem voltar ao estado aéreo. Isso não promete ausência de correções sob qualquer latência externa.

Nas trajetórias Godot das casas: maior passo vertical no chão 0,306 m, em queda 0,900 m e horizontal 0,460 m por tick de 0,1 s; sem atravessar paredes. O servidor Node verificou os mesmos nove telhados e apoio físico.

A partida acelerada terminou aos 521,1 segundos simulados com um sobrevivente: 22 baús abertos, três internos, 43 coletas, 236 tiros e 23 eliminações por armas. Nenhuma morte foi injetada. Essa bancada valida principalmente a IA; a física humana foi exercitada separadamente em tempo real.

O carregador mediu aproximadamente 9,9 s no preset baixo e 25,4 s no máximo nesta máquina de teste; tempos variam por dispositivo. Cache de grama: 5,6 MB e 70,7 MB, respectivamente. Trocar entre quatro quadrantes após o carregamento não precisou gerar novamente os tufos. Renderização continua limitada pelos pools e LOD. Um teste que antes escrevia JSON de baús em res:// foi corrigido para emitir somente um arquivo em /tmp; não altera mais os recursos ao ser executado.

## Preservação e arquivos

As cinco skins e seus GLBs permanecem byte a byte iguais ao Patch 2 (hashes em `validacao-patch3-012/skins-preservadas.json`). Mantidos inventário, armas, raridades, consumíveis, escudo roxo, músicas, emotes, marcador azul, tempestade, espectador, modos, XP, cosméticos e preferências. A borda mudou por pedido explícito; os locais interiores existentes foram conservados. Nenhuma funcionalidade usa assets ou código proprietário de outro jogo.

Arquivos modificados/adicionados: `ARQUIVOS_PATCH3_012.json`. Grupos principais: `pvp_options_012`, `pvp_touch_choice_013`, launcher/lobby/preview/boot/pause/About; stage_authority/loot_world/item_catalog/simple_gun/online_world/feed; coastline/terrain/world_environment/world_rules/loot_layout/forest/shaders/exportações; flight_motion/player/remote_player/flight_presentation/battle_rules/battle_presentation; scene_loader/loading_overlay/grass_field/main; e os módulos correspondentes do backend Node.

## Limitações e evidências

Capturas reais em `validacao-patch3-012/lobby`, `loot` e `coast`, produzidas em OpenGL/Mesa llvmpipe. As imagens de itens e interface usam configurações de reprodução; não são uma partida humana completa. O teste de carregamento máximo, a bancada isolada de apresentação e a captura isolada da costa apresentaram avisos de recurso/ObjectDB ao desmontar; as execuções principais de voo, integração, lobby e carregamento baixo encerraram sem esse aviso. Não se afirma ausência universal de vazamentos com base nessas bancadas.

Não houve teste em Samsung A07, medição de FPS em aparelho, instalação/compilação de APK ou sessão com 32 celulares físicos. Testes de rede são processos e sockets reais locais; internet móvel, latência externa e carga de renderização em 32 dispositivos continuam sem medição. Um servidor WebSocket hospedado precisa receber o backend atualizado; nenhum serviço externo foi publicado automaticamente.

## Instalação

Projeto completo: extrair em uma pasta nova e abrir `project.godot`. Patch compacto: exige o projeto0.1.2 com o **Patch 2**; fazer backup e extrair dentro da pasta onde está `project.godot`, substituindo os arquivos. Não precisa usar os dois downloads. Todos os participantes devem usar o mesmo patch. Para atualizar Android sem perder dados, manter pacote e assinatura. Compactação sem perda: não reduz modelos, texturas, sons ou efeitos. A entrega é um projeto Godot, sem APK.
