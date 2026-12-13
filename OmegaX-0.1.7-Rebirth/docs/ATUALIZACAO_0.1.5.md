# OMEGA X — ALPHA 0.1.5

Atualização sobre a **0.1.4** existente, em Godot 4 / GDScript. Android: versão 0.1.5, código 26. O download contém fontes Godot, não APK/IPA.

## Alterações

- **Congelamento:** a primeira rota dos bots da 0.1.4 bloqueou a linha principal por 7.221 ms no teste local. O mapa agora usa um grafo previamente validado contra as colisões reais; ligações dos destinos são reutilizadas e somente uma busca pode começar por tick da autoridade. A busca inicial caiu para aproximadamente 20–40 ms neste ambiente. O ensaio de dez mortes consecutivas do alvo do espectador terminou sem bloqueio; maior processamento de troca observado: aproximadamente 6 ms.
- **Personagens:** Tuneco, Mr. Shadow, Martin, Maino e Kuro possuem GLBs e fontes Blender reconstruídos, com rostos, cabelos, ombros, roupas e materiais aprimorados. Identidades, coração de Tuneco, símbolos, máscara/cartão de Shadow, faixa/cabelo de Kuro e maria-chiquinhas/cigarro de Maino mantidos. Hierarquia e transformações de repouso dos rigs anteriores preservadas. Modelos de 8.759 a 21.598 triângulos.
- **Animações:** camadas e prioridades reorganizadas; braços de consumíveis usam alvos alcançáveis relativos à postura. Agachar e curar mantém pernas/quadril. Oito emotes receberam entrada, movimento e saída próprios. Locomoção direcional, combate, queda, planagem e interrupções integrados. Mãos de uso em primeira pessoa acompanham a skin e o objeto; cancelar elimina os visuais associados.
- **Armário:** categorias compactas, 34 ícones renderizados dos modelos reais, prévias centralizadas com rotação e zoom. O Lobby conserva a apresentação frontal. Oito cores de planador, seleção salva e sincronizada, com materiais independentes por instância.
- **Equipamentos:** receptores, coronhas, empunhaduras, carregadores e mira da sniper refinados. As armas no chão utilizam a geometria da arma equipada em um lote estático, sem instanciar controladores de tiro/áudio. Ícones novos também aparecem no HUD/inventário.
- **Áudio:** os **118 efeitos WAV anteriores foram substituídos**, com 12 efeitos adicionais: 130 arquivos únicos, total de 3.848.980 bytes. As duas músicas permanecem idênticas. Manifesto e prova de cobertura: `audio/ORIGINAL_SFX_015.json`; gerador: `tools/generate_audio_015.py --check`. Import settings e UIDs existentes mantidos.
- **Drop de eliminação:** transferência autoritativa e única por vida de todos os slots, reservas de cada calibre, raridades, pilhas e munição carregada. Coletas parciais preservam o restante; trocas e disputas não duplicam itens. Espalhamento balístico determinístico termina em superfície validada; itens em repouso não recebem atualização física contínua. Eliminações aéreas/oceano usam superfície acessível. O inventário é transferido antes da remoção do corpo ou da animação.
- **Rede:** estados de loot grandes passam por fragmentos ordenados menores que 48 KiB, com montagem atômica no cliente, limites de memória e fila com controle de envio. Isso evita rejeitar inventários que ultrapassem o limite antigo de 64 KiB. Não há sincronização de física de corpos em repouso a cada frame.

## Verificações essenciais

- Cena real de estabilidade/espectador: **16/16**, incluindo grafo instalado e dez trocas sucessivas; retorno ao Lobby/replay: **14/14**; ENet real com três processos: **40/40**.
- Personagens: **124/124** e **59/59**; camadas de animação: **440/440**; mãos de consumíveis: **90/90**; integração de uso: **30/30**. Renders nativos das cinco skins, emotes, consumíveis e Armário incluídos nas fontes completas.
- Armário: **28/28**, UI existente **62/62**, layout do Lobby **16/16**. Modelo de armas **145/145**.
- Áudio: **390/390** verificações de saída do mixer real, além de eventos **135/135**, movimento **20/20**, zumbis **25/25** e áudio/VFX **32/32**. Todos os 130 arquivos decodificados; sem clipping na origem. Qualidade subjetiva não foi avaliada em alto-falantes físicos.
- Drops nativos: **27/27**; apresentação **13/13**, incluindo **352 itens** simultâneos, snapshots e repouso. Loot existente **37/37**, runtime **23/23**, recursos de zumbi **10/10** e PvP **500/500**.
- Partida real acelerada de 26 participantes: 26 pousos, 35 baús abertos, 146 coletas, 358 disparos, 23 eliminações por combate e um sobrevivente aos 330,7 segundos simulados. Não foram injetadas eliminações artificiais nesse ensaio.
- Backend: suíte **145/145**; depois da integração do transporte, **22/22** testes de transporte/WebSocket, incluindo 32 conexões PvP. Cliente Godot: **19/19**, com reconstrução exata de 352 drops produzidos pelo Node (127.786 bytes, quatro fragmentos).

## Preservação e limites

Tabelas, probabilidades, quantidades e ondas dos zumbis preservadas; o drop completo não se aplica aos inimigos zumbis nem modifica as regras dos humanos nesse modo. Cosméticos de conta não entram no inventário derrubado. IDs, equipamentos salvos, XP, modos, mapas e controles continuam existentes.

Não foram executados builds, medição de FPS ou testes em aparelhos Android/iOS. O bloqueio de navegação foi reproduzido e corrigido localmente; sem logs do aparelho não se pode confirmar que era a única causa do congelamento relatado. Entrada tardia/reconexão em BR/PvP continua sujeita às restrições existentes dessas partidas; estados completos de loot são enviados quando a entrada é permitida.

Atualize o backend incluído junto dos clientes para usar 0.1.5; nenhum servidor público foi publicado nesta entrega. Faça backup antes de extrair o patch dentro da pasta da **0.1.4 que contém project.godot**. O ZIP completo pode ser extraído em uma pasta nova. Preserve pacote e assinatura ao exportar.
