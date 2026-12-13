# Lobby, armário e perfil — 0.1.1, Etapa 1

Os cinco personagens são entradas do inventário. Os IDs antigos `mr_shadow`, `tuneco` e `martin` e suas raridades Lendárias foram preservados; Kuro e Maino são concedidos gratuitamente sem substituir os personagens antigos. Nick, identidade, XP e seleções existentes são migrados no mesmo arquivo de perfil. Uma seleção de cartão faz a prévia; **Equipar** confirma a alteração. O cartão equipado recebe um indicador, além da cor de raridade.

No lobby, a rotação manual é bloqueada, a frente é restaurada e não há nome da skin. O nick e o nível reais ficam acima da cabeça. No armário, é possível girar o modelo em 360 graus. Um único palco é reutilizado; fica inativo em outras abas e é liberado ao entrar na partida. A iluminação frontal e o enquadramento foram conferidos por capturas OpenGL em 1280 × 720 e 960 × 540.

A coleção de oito novas danças substitui os antigos emotes selecionáveis. A migração converte a escolha anterior e as posições da roda; é possível escolher uma posição da roda e confirmar sua alteração no armário. As animações e os modelos são compartilhados com a partida.

A categoria **Músicas do Lobby** contém a Clássica existente, que continua padrão, e o Remix fornecido pelo criador. A prévia não muda a faixa equipada. O leitor único faz fade de saída, troca e fade de entrada, sem duas músicas simultâneas; ambas usam loop e o barramento Music. Sair do lobby cancela as transições e libera os playbacks. O MP3 e o OGG original são preservados byte a byte; hashes e procedência estão em `audio/menu/MUSICAS_011.json`.

As configurações incluem sensibilidades horizontal/vertical da câmera/mira, modos segurar/tocar, corrida automática, deslizamento, indicadores de acerto, alto contraste, raio de detecção de zumbis e dimensões do marcador azul. O modo de mira anterior é importado uma única vez de `omega_x_inventory.cfg`, sem substituir uma preferência nova explícita. As sensibilidades antigas são migradas para os dois eixos.

A escolha manual de horário/ciclo só é habilitada no Zumbi offline. PVP e salas online exibem os controles desabilitados com a explicação pedida. As preferências do modo Zumbi são salvas separadamente, preservando as chaves antigas para migração. Há seis períodos, incluindo os quatro horários existentes.

## Validação

- Dados/perfil/áudio: 43/43 verificações.
- Interface por toque real: 62/62 verificações.
- Regressões lobby009, lobby010, cosméticos e launcher: 277/277 verificações.
- Fixtures de combate e gameplay atualizadas para danças novas: 55/55 e 243/243 verificações, preservando empunhadura, câmera e ferramentas.
- Total dos oito scripts: 680/680 verificações, sem ERROR/SCRIPT ERROR nos logs finais.
- Capturas OpenGL revisadas: lobby, cinco cartões de personagens, Kuro frente/costas, Maino, músicas e lobby em tela menor. O ajuste eliminou o corte do nickname e a iluminação frontal roxa excessiva.

Resultados e logs em `validacao-011-lobby/`. Os testes de áudio usam driver Dummy, portanto não substituem escuta em um aparelho físico. A validação inicial de cenas/arte foi isolada das alterações simultâneas de rede/loot; os testes de combate/gameplay utilizaram o projeto integrado. A revisão final completa do pacote é conduzida pela integração geral.
