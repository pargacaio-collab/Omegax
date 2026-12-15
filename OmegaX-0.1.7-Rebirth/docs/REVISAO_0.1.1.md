# Revisão — Omega X ALPHA V0.1.1 — Etapa 1 de 2

## Alterações e preservação

Esta revisão parte da 0.1.0. Preserva o terreno, construções, armas existentes, cenas, controles configuráveis, nick/XP, cosméticos anteriores, modos, equipes, respawn, sons e renderizador OpenGL Compatibility. As três skins antigas mantêm seus IDs e identidades: Mr. Shadow (coelho branco/terno/olhos vermelhos), Tuneco (jaqueta vermelha/cabelo preto/coração no rosto) e Martin (cabelo branco/jaqueta azul e branca). Sua raridade Lendária já constava do catálogo; não foi inventada nesta atualização.

Kuro e Maino são novos itens Lendários gratuitos. As cinco malhas usam esqueleto humanoide real, pesos normalizados e deformação por ossos, substituindo a montagem rígida anterior. Há um material/superfície por modelo e movimento secundário amortecido e limitado de cabelos/orelhas. Animações e ações compartilham controlador, com sockets compatíveis com as armas existentes. As fontes Blender e o gerador estão em `art/models/sources/` e `tools/build_skins_011.py`; dados em `art/models/skin_stats_011.json`. Frente/costas/laterais e poses reais constam em `previas/modelos-011/`.

A mira conserva analógico, câmera e tiro com dedos independentes; as áreas de mira e tiro também aceitam arrastar a câmera. Preferência segurar/tocar e eixos de sensibilidade são migrados/salvos. Corrida automática tem botão próprio e cancelamento; agachar em movimento suficiente inicia slide físico, com cápsula e animação próprias. A câmera de tiro livre também mantém o personagem fora do retículo; a câmera lateral verifica paredes; a obstrução entre jogador, cano e alvo continua impedindo tiros através de cobertura.

O HUD possui minimapa quadrado grande no topo direito, bússola com graus e marcadores no topo central, vida/escudo embaixo à esquerda, joystick acima das barras e slots/ações à direita. Margens seguras e diversos tamanhos/notches são verificados. Ajustes personalizados existentes são preservados; somente posições antigas reconhecidas como padrão migram automaticamente. O editor mantém arraste e visibilidade por elemento.

A coluna de localização azul não foi removida. Agora usa núcleo luminoso/gradiente, base, dimensões configuráveis e pouca geometria. Mesmo ponto em mapa, minimapa, bússola e mundo, compartilhado apenas com equipe, atualizado sem duplicação e removido ao cancelar. Zumbis detectados têm pontos vermelhos dentro do raio configurável; isso não cria um radar geral de adversários competitivos.

Vida/escudo100+100, consumíveis com conclusão/cancelamento, granadas físicas e loot são integrados à autoridade existente. O inventário possui seis slots, pilhas e reservas por calibre; carregadores pertencem à instância da arma. A seleção não usa consumíveis automaticamente, o descarte exige confirmação e o inventário cheio oferece troca explícita. Baús têm colisão, tampa animada, áudio espacial e estado aberto permanente na partida. Regras e APIs detalhadas em [LOOT_0.1.1.md](LOOT_0.1.1.md).

O armário possui cinco skins e categorias de ferramentas, envelopes, emotes e músicas. Nome de skin aparece no armário; lobby exibe nick/LVL reais, personagem frontal e giro manual bloqueado. A Clássica continua padrão e preservada em bytes. Remix é o MP3 fornecido pelo criador, opcional; prévia não altera a preferência equipada. Oito danças originais substituem os três emotes antigos, com migração de IDs e seleção/ordem salvas. Veja [LOBBY_0.1.1.md](LOBBY_0.1.1.md).

## Tempo e menus por modo

- Zumbi offline: horário/ciclo manuais preservados no lobby e horário ajustável durante a partida. Preferência separada `world.zombie_time_of_day`/`zombie_day_night_enabled`, com migração dos campos antigos.
- Exploração/PVP offline: início automático sorteado, sem aplicar a hora salva do Zumbi. A pausa real de treino/offline permanece quando aplicável.
- Qualquer sala online: início sorteado na autoridade e ciclo compartilhado, incluindo entrada tardia. Pedido local de horário manual não é aceito. Abrir mapa, inventário, configurações, editor de HUD ou emotes não congela mundo/física/cronômetros nem protege o personagem.
- Futuro Battle Royale: política automática/sem pausa já definida em `TimeRules011`. O modo completo, bots/fluxo específicos e a Etapa2 não foram criados.

## Rede, exportação e recursos

Protocolo0.1.1 com `features_011` diferencia servidores capazes de validar escudos/loot. ENet e WebSocket validam posse, distância, obstáculos, pilhas, tempos e dano, incluindo granadas e munição finita. O cliente não concede vida ou itens por conta própria. Marcadores usam a equipe da autoridade. A revisão inclui correção de envio ENet para peer desconectado.

Presets Android diferem da0.1.0 apenas em `version/name=0.1.1` e `version/code=17`; o addon exportador foi preservado. Perfil e configurações mantêm seus caminhos anteriores para migração. O servidor público precisa ser atualizado pelo responsável; esta entrega não modifica hospedagem nem configura Google OAuth.

Modelos/materiais compartilhados, cache limitado, prévia desligada quando oculta, esqueletos distantes com frequência reduzida e pools de efeitos preservam o foco mobile. Drop rings e explosões usam MultiMesh limitado, com lotes ociosos ocultos. Os sons novos são gerados offline; a procedência do Remix fornecido e dos sons próprios está em `AUDIO_CREDITS.md` e nos manifests de áudio.

## Verificação e limites

**84/84 scripts Godot aprovados**, sem `ERROR`/`SCRIPT ERROR` nos logs finais; **72/72 testes Node** e **52/52 verificações ENet reais** com anfitrião e dois clientes. As duas verificações de exportação Android (política e validação nativa sem Gradle) passaram. Resultados consolidados e logs finais: [validacao-011/resultados.json](validacao-011/resultados.json). Incluem regras de inventário/consumo, deformação real da malha, animações nas cinco skins, multitouch, colisões, retículo bloqueado por parede, HUD em diferentes resoluções, cenas reais e anfitrião ENet. A rede também foi exercitada com três processos ENet e WebSocket real.

Godot4.6.3 e OpenGL Compatibility foram usados no ambiente de desenvolvimento. Capturas em `previas/` mostram o conteúdo efetivamente renderizado. Não houve compilação/instalação de APK, medição de FPS no A07 ou validação térmica prolongada; não há promessa de60+FPS no aparelho. Áudio em testes automatizados usa driverDummy; volumes e sinais são validados, sem avaliação auditiva no celular.

## Integração com a Etapa2

A Etapa1 entrega catálogo/raridades, inventário/autoridade, eventos de combate, relógio por modo e interfaces de marcação reutilizáveis. O próximo estágio poderá definir suas regras de partidas competitivas usando essas APIs. Não existe botão de Battle Royale fictício nem simulação de um serviço de contas inexistente.
