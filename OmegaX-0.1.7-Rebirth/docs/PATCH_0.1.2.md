# Omega X Alpha 0.1.2 — patch de correções

Este patch continua a versão 0.1.2 existente, em Godot 4/GDScript. A pasta original foi preservada. O nome do projeto e os IDs dos cosméticos permanecem iguais para conservar os dados do jogador. Android mantém versionName 0.1.2 e usa versionCode 19 para permitir atualização da instalação anterior (código 18).

## Correções e causas

- **Personagens fundidos na nave:** as 25 réplicas recebiam a mesma posição de transporte e eram desenhadas sobrepostas. Agora os passageiros, armas, sombras e efeitos ficam ocultos até o salto; cada bot conserva uma única skin completa.
- **Tremores e saltos de câmera:** scripts de apresentação e predição disputavam transformações. A rota usa um único relógio sincronizado; a câmera de transporte tem enquadramento traseiro de três quartos, distância de 34 m e FOV 68. Correções aéreas são limitadas e aplicadas pela física. Planador acompanha a orientação do avatar.
- **Faixa verde no horizonte:** a metade inferior do shader de céu tinha uma cor verde fixa, exposta pelo mar limitado. A cor e a extensão visual do oceano foram corrigidas, preservando os limites jogáveis.
- **Faixas pretas nas montanhas:** as fitas das trilhas ligavam pontos distantes sem acompanhar os triângulos reais do relevo. A malha agora acompanha a superfície com deslocamento pequeno e consistente, mantendo as trilhas.
- **Figueiras e baús:** posições passam por validação de inclinação, bordas, água, área ocupada, árvores, construções e acesso. Seis clareiras determinísticas reservam o espaço das figueiras. Nomes flutuantes foram removidos. A densidade de loot por setor foi mantida. A área inicial do jogador também foi protegida: um baú podia ser sorteado exatamente no spawn central, prendendo o personagem e impedindo a primeira coleta; agora há uma margem livre validada.
- **Efeito roxo aplicado ao jogador indevidamente:** eventos remotos sem posição usavam o jogador como fallback. Agora só uma posição válida da vítima é aceita e os identificadores dos eventos impedem repetição.
- **Combate:** dano e queda com distância são compartilhados por humanos e bots. Percepção usa campo de visão, linha de visão, alcance da arma, reação e erro de mira por dificuldade. Dano zumbi reduzido preserva a progressão das dez ondas.
- **XP zero em derrotas curtas:** havia um limite de 60 segundos antes de recompensar colocação/sobrevivência. Agora o limiar é de 15 segundos; uma derrota de 49 segundos em 22º recebe recompensa proporcional. Vitórias mantêm o bônus elevado. Recibos continuam evitando duplicação.

## Sistemas novos integrados

**Tempestade roxa:** exclusiva de Battle Royale solo/com amigos. Fases de espera, aviso, fechamento, intervalo, fase final e término; círculos sucessivos contidos nos anteriores; dano periódico progressivo direto na vida, preservando o escudo. Bots procuram caminhos até a região segura sem teletransporte. A autoridade compartilha centros, raios e horários; mapa e minimapa mostram as regiões atual e futura. Parede de energia e áudio próprios usam geometria e processamento limitados.

**Espectador em cadeia:** a morte local não termina a simulação BR. A animação tem 1,05 segundo antes de acompanhar o eliminador real. Se ele morrer, há uma transição de 0,85 segundo até o próximo eliminador ou sobrevivente válido. O jogador não controla o observado, não renasce e pode continuar assistindo. Controles, inventário e barras do personagem eliminado ficam ocultos; mapa, bússola e áudio espacial acompanham o alvo observado. O resultado global distingue quem venceu de quem está espectando. Dois botões inferiores permitem sair ou jogar novamente conforme as permissões da sala.

**PVP:** nome atualizado, salas configuráveis de 2 a 32 participantes humanos, todos contra todos, divisão automática ou equipes manuais de 2 a 16 times. O anfitrião configura antes de iniciar; a autoridade valida participantes/equipes e impede dano aliado por padrão. Não existem zumbis, bots automáticos ou tempestade nesse modo.

**Resultados:** VICTORY X usa apresentação própria sem a antiga caixa grande; derrota e espectação mantêm o mundo visível. XP, colocação, eliminações e progressão usam dados reais e recibos persistentes. Voltar ao Lobby e Jogar Novamente limpam a sessão sem apagar cosméticos, configurações ou progresso.

## Preservação

As cinco malhas/rigs originais permanecem byte a byte; mapas, relevo, armas, inventário, vida máxima 100, escudo máximo 100 roxo, curas, loot, emotes, músicas, Armário, modos anteriores, controles e exportação Android padrão continuam no projeto. Não há reprodução de artes, código ou sons proprietários de outros jogos.

## Validação e limites

Os registros finais ficam em `docs/validacao-patch/`. A revisão de entrega informa os testes efetivamente executados, incluindo conexões reais de rede e a cópia extraída do ZIP. Testes com 32 clientes automatizados verificam capacidade e regras de protocolo; não representam 32 pessoas usando celulares físicos. Não houve instalação de APK nem medição de FPS no Samsung A07. Um servidor WebSocket hospedado precisa receber o backend atualizado pelo responsável; nenhum serviço externo foi publicado automaticamente.


## Registro final de validação

| Grupo | Resultado |
| --- | --- |
| Cena principal: controles, itens, morte, respawn, XP, reinício e lobby | 28/28 |
| Espectador em cadeia, alvo real de câmera/mapa, HUD observacional, posição e deduplicação de efeitos, XP | 21/21 |
| Transporte/queda/planador/câmera | 20/20 verificações novas; regressões 36/36 voo, 36/36 réplicas, 37/37 câmera e 22/22 movimento |
| Distribuição de cenário | 43/43; seis figueiras, 101 candidatos de baús, 25 internos e nove setores |
| UI do patch | 63/63; telas pequenas/grandes, resultados, PVP e tempestade |
| Regras BR / tempestade / balanceamento | 44/44 e 29/29; zumbis 50/50 |
| PVP autoritativo | 500/500 verificações de configuração, equipes, spawns e combate |
| ENet real | 25 verificações PVP com host e dois clientes; 40 verificações BR com host e dois clientes |
| Godot ↔ servidor Node real | 16/16 |
| Backend Node | 99/99 na execução completa final; inclui dois testes com 32 sockets simultâneos e tempestade entre dois clientes reais |

A simulação natural com 26 participantes terminou aos 514,1 segundos com um sobrevivente: 26 pousos, 21 baús abertos (cinco internos), 50 coletas, 228 tiros e 23 eliminações por armas; a tempestade também causou eliminações válidas. Nenhuma morte foi injetada para encerrar essa simulação. A bancada continuou a autoridade após a derrota do jogador passivo para observar o restante da partida.

Capturas OpenGL do jogo principal mostram a tempestade e os círculos do mapa, a câmera acompanhando o eliminador real e VICTORY X. A captura de vitória usa uma configuração de teste autoritativa para verificar a apresentação e o recibo; não representa uma vitória humana completa. O renderizador foi Mesa llvmpipe/OpenGL Compatibility, não o hardware do Galaxy A07.

O teste real da tempestade conectou dois clientes WebSocket: ambos receberam a mesma geometria e horário de WARNING/SHRINKING, observaram redução gradual do raio e HP de 100→95→90 com escudo intacto em 100; comandos forjados para mover a zona foram recusados/ignorados.

Os arquivos modificados e adicionados estão em `docs/ARQUIVOS_PATCH_012.json`. Os hashes das cinco skins preservadas e os logs ficam em `docs/validacao-patch-012/final/`; os testes de rede estão documentados em `docs/validacao-patch-012/network/README.md`.

Um teste histórico de limite invisível do personagem permanece incompatível com a costa aberta introduzida na 0.1.2: ele pressupõe uma parede em ±285 m, enquanto o jogo agora tem oceano mortal e limites técnicos distantes. Isso não é uma alteração de colisão deste patch. O teste isolado de voo também emite um aviso de recurso retido na desmontagem da bancada; os testes da cena principal encerram sem esse aviso. Não foi alegada ausência universal de problemas em aparelhos não testados.

## Limites práticos restantes

- Não foram usados 32 celulares físicos. As conexões de carga foram locais e não comprovam latência, estabilidade de internet ou FPS em 32 aparelhos reais.
- Não houve instalação/compilação de APK nem medição de FPS no Samsung A07. A exportação padrão sem Gradle e sem SDK imposto foi preservada; a versão interna Android foi incrementada para 19.
- Servidores WebSocket já hospedados precisam ser atualizados pelo responsável. O patch entrega o backend e não publica serviços automaticamente.
- Partidas BR ativas continuam recusando entrada tardia/reconexão, como na 0.1.2 original. Participantes já presentes recebem continuamente o estado da zona; não há promessa de reconectar alguém a uma partida eliminada.
- O pico central mais íngreme continua sem subida comum; as demais trilhas e o relevo existente foram preservados.

Extraia em uma pasta nova e abra `project.godot`. O pacote compacto mantém todos os recursos usados pelo jogo; exclui somente caches, capturas de documentação e fontes de autoria Blender. O pacote com fontes completas inclui também os cinco arquivos Blender e as capturas do patch. Essa compactação é sem perda e não reduz a qualidade das texturas, modelos ou sons.
