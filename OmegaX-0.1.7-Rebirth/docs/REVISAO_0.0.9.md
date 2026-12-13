# Revisão da entrega — Omega X 0.0.9

## Base e alterações

Esta entrega continua a 0.0.8 com a correção de arraste/visibilidade do HUD. Os arquivos da versão anterior permanecem no seu próprio ZIP. O projeto atual é Godot 4, versão 0.0.9, versionCode Android 15, equipe Project X.

- **Lobby:** fundo roxo, palco 3D, armário, amigos, configurações e loja indisponível. Música instrumental de 44,65 s e quatro sons de interface originais, com volumes separados. Abertura Project X com fade em fundo preto e carregamento por thread. Nome do criador, versão e copyright aparecem nas telas solicitadas. Slogans “um novo horizonte” e equivalentes foram removidos.
- **Personagens:** Mr. Shadow, Tuneco e Martin, todos Lendários, com GLBs, fontes Blender e retratos renderizados. Refinamento adicional de frente/costas conforme as imagens: rostos/olhos, cabelo/nuca, capuzes, mangas, dobras, zíperes, lapelas, tênis, orelhas em V e cores. Martin usa preto/branco/azul e Tuneco vermelho/preto/branco. Pivôs e proporções físicas do jogador são preservados; as orelhas e o cabelo têm molas visuais, e há repouso, locomoção, agachamento e três emotes originais. Malhas e materiais compartilhados, 17 nós de malha por skin. Os modelos interpretam as referências no estilo cartoon do jogo.
- **Cosméticos:** quatro envelopes, três lâminas e emotes com raridades e cores correspondentes. Aplicação em primeira e terceira pessoa, sem alterar estatísticas.
- **Perfil:** nick local obrigatório e permanente, ID local, XP, nível, cosméticos e amigos persistidos. Nick duplicado é recusado na mesma sala. O usuário confirmou que não há serviço de contas; integração HTTP/OAuth opcional está preparada, com Google indisponível por padrão. Unicidade global e recuperação na nuvem dependem desse serviço real.
- **Multiplayer:** até 32 participantes em Exploração/Zumbis; PVP X1 com duas vagas e sem NPCs. Lobby de sala com espera e início pelo anfitrião. Chat, convites aceitos, equipes de até quatro, ausência de dano aliado, presença na sala, emotes e marcadores replicados. O servidor valida tiros, headshots, dano, vida, XP, resgate e respawn. Servidor WebSocket e anfitrião ENet atualizados; saída do dono WebSocket transfere a autorização de iniciar para quem permanece.
- **Partida:** chat ocultável e feed obrigatório independente; contadores de eliminações e XP/nível. Tiros na cabeça e números de dano, sniper/escopeta letais quando aplicável. Morte e materialização com efeitos originais; espectador com preferência por aliados; morte aguarda botão de respawn após três segundos. Aliados derrubados têm trinta segundos para resgate, com canal de quatro segundos a até três metros.
- **Mapa:** 576×576 m, mantendo 64 chunks e 32.768 triângulos de terreno. 780 árvores, nove casas, 360 arbustos, 64 rochas e 18 carros abandonados. Regiões de rocha mais evidentes e deslizamento em encostas. Grama não nasce dentro dos props sólidos; surgimento de zumbis evita casas, varandas, água e volumes sólidos.
- **Minimapa:** textura construída em faixas a partir do relevo, água, árvores, casas e props reais. Projeção em metros, direção e posição do jogador/aliados, ampliação e marcadores visíveis também em 3D.
- **Armas/áudio:** escopeta ampliada para 72 m, dez projéteis e retículo maior; sniper até 280 m; bônus de cabeça. Seis disparos individuais originais, escopeta mais forte, passos em madeira ampliados, sons de spawn/morte/marcação. Todos os sons de jogo usam o volume SFX; a música tem controle separado.
- **Configurações/HUD:** português padrão e inglês, câmera/mira, gráficos e FPS. Voltar/fechar e retorno da suspensão abrem o mini menu. O editor preserva o arraste livre, Mostrar item, lista de ocultos, tamanhos e opacidade. Modais bloqueiam teclado e toque de gameplay; digitar no chat não aciona WASD ou disparos. O kill feed fica fora das opções ocultáveis.

## Revisão e evidências

Godot **4.6.3**: **66 scripts de teste aprovados**, totalizando **15.251 verificações**, sem erros nos testes. O total inclui muitas verificações de geometria de armas; não é uma medição de desempenho ou de fidelidade artística. As fixtures antigas foram atualizadas para os contratos intencionais da 0.0.9, mantendo verificações de física, colisões e entrada real.

- Novo domínio de rede: 72/72.
- Integração com a cena real: 43/43, incluindo toque, chat/teclado, pausa, áudio, HUD, emotes, marcadores e respawn manual.
- Cosméticos finais: 63/63, com compartilhamento de recursos e preservação de pivôs/armas.
- Interface/minimapa: 50/50.
- Lobby: 33/33; contas opcionais: 19/19; abertura/carregamento real: 5/5.
- Node.js 24: 53 testes de salas, sociais, zumbis, mapa/props e WebSocket, todos aprovados. A suíte inclui seis cenários de rede com servidor real e clientes WebSocket locais.
- ENet real: anfitrião e dois clientes em três processos, 27/27 verificações aprovadas, sem erros nos logs.
- OpenGL Compatibility/Mesa: revisão visual do lobby, armário, três skins de frente/costas/rosto, partida, pausa e editor. Capturas em `docs/previas/`.

Relatórios: `RESULTADOS_0.0.9.json`, `RESULTADOS_ARTE_0.0.9.json`, `RESULTADOS_ENET_0.0.9.json` e `RESULTADOS_WEBSOCKET_0.0.9.txt`. A importação final dos assets foi conferida. O ZIP é verificado por integridade, estrutura e abertura em uma extração limpa antes da entrega.

## Exportação Android

O addon é idêntico ao da 0.0.8. Comparação dos presets confirma alterações somente de versão: 14→15 e 0.0.8→0.0.9. O novo ícone está no mesmo caminho `res://art/icon.png`. Renderizador OpenGL Compatibility continua fixo, e o Android padrão continua sem Gradle e sem imposição de SDK Alvo.

Os testes nativos de exportação padrão/política passaram: o erro antigo de SDK/Gradle foi reproduzido na fixture de controle e ficou ausente no addon atual. Templates/SDK/chaves privadas não acompanham o projeto.

## Dependências externas e limites da validação

Conforme combinado, a entrega opera com perfil local. Não houve login Google real, publicação de serviço de contas ou reserva global de nick. O adaptador/documentação permitem integrar esses serviços depois de configurados; o botão não simula autenticação bem-sucedida.

O backend 0.0.9 incluído precisa ser implantado pelo mantenedor no serviço público existente. Este trabalho não alterou a instalação externa nem criou hospedagem. Rede local e IP/VPN usam o próprio aplicativo atualizado como anfitrião. Amigos fora da sala não são declarados offline globalmente: a interface informa presença na sala.

Não foi compilado/instalado APK em Android físico, nem testada uma sala de 32 aparelhos. As conexões reais foram locais no ambiente de desenvolvimento. O limite de 32 é a capacidade do protocolo; o desempenho depende do anfitrião, conexão e perfil gráfico.

© 2026 Project X. Todos os direitos reservados. Os créditos e licenças dos recursos de áudio anteriores permanecem incluídos.
