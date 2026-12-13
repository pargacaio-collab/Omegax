# Omega X Alpha 0.1.2 — Patch 4

Continuação do Patch 3, sem recriar o jogo. Godot/GDScript e OpenGL Compatibility preservados. Android: versão0.1.2, código22. As pastas anteriores foram conservadas. Todas as cinco skins continuam byte a byte iguais.

## Causas e correções

**Crash ao voltar/repetir:** o manipulador de toque emitia pressed, o botão podia trocar a cena, e o código então chamava get_viewport() na interface que acabara de sair da árvore. Agora o toque é consumido antes de emitir ações, e as ações finais são adiadas e deduplicadas. O mesmo problema existia no tratamento genérico da HUD. Foram exercitados quatro caminhos reais: lobby e replay pelo espectador e pelos resultados, com substituição real da cena.

**Sessão e marcadores:** a iteração por keys() já usava uma cópia; não se atribui o crash simplesmente a essa linha da print. O risco encontrado era uma notificação síncrona deixar/resetar a sala enquanto uma mensagem antiga ainda continuava sendo aplicada. Atualizações de marcadores agora são atômicas e observam a revisão da sala, inclusive saída e entrada novamente na mesma sala. Eventos antigos deixam de reconstruir marcadores ou iniciar uma partida após a saída. As dezenas de entradas amarelas nas imagens são avisos de script; não são todas provas de falha fatal.

**Nuvens e tempestade cortadas na frente da câmera:** o plano distante da câmera era reduzido para a distância dos objetos (120–480m). Nuvens e a parede da tempestade ficam além disso; a rotação da câmera mudava o trecho cortado. O limite atmosférico agora é2400m, independente do orçamento de LOD dos objetos. A tempestade transparente também deixa de escrever profundidade opaca. Árvores e objetos não foram colocados em detalhe máximo até2400m.

**Praia e borda piscando:** pedras grandes eram incentivadas perto das extremidades e testadas só no centro; suas bases podiam ficar suspensas na encosta costeira. Um filtro determinístico verifica distância à costa, suporte e área ocupada antes de criar malhas e colisores. Retirados13 rochedos e76 arbustos inadequados; os353 objetos restantes são um subconjunto exato dos anteriores, mantendo18 carros. Todas as16.641 alturas,750 árvores, seis figueiras,101 candidatos de baús (25 interiores) e35 spawns foram conservados. Para o piscar, terreno e oceano estavam quase coplanares na margem. Uma máscara de costa estática compartilhada define qual superfície desenha cada fragmento, retirando a disputa de profundidade sem esconder a praia.

**Carregamento e nave no fim do mapa:** o Patch3 preparava todos os buffers de grama antes de liberar a partida. Isso aumentava a espera; enquanto a autoridade solo estava parada, o relógio visual da nave continuava avançando. Agora o relógio visual fica alinhado com a autoridade durante a preparação e na liberação. A área inicial é preparada primeiro; as áreas próximas e o restante da ilha entram em trabalhos distribuídos durante o transporte/queda, com prioridade à região do jogador. Mantidos pools fixos, LOD e entrada gradual de detalhes antes do pouso. Não se espera toda a grama da ilha para começar.

**Salto e saída da nave:** todos os passageiros ainda a bordo são ejetados uma única vez no último ponto seguro da rota,18m para dentro da costa. A nave vazia continua em linha reta e mantém velocidade, seguindo2600m além da saída antes de ser ocultada. Há uma trajetória autoritativa compartilhada, sem reposicionar a nave no fim. Uma simulação de40s de carregamento confirmou autoridade/visual ainda no início; a liberação não saltou a nave para o final.

**Minimapa instalado:** o projeto distribui uma textura real512×512 e metadados de assinatura do terreno, casas, árvores e objetos. Na ilha original ela fica pronta durante ready, sem gerar pixels a cada partida. O minimapa compacto passou de232×260 para184×208 na base1280×720, com menos controles. Toque abre o mapa completo; marcar, limpar, ampliar, fechar e reabrir continuam funcionais. Mapas editados rejeitam a textura obsoleta, geram uma alternativa e a salvam no perfil. Ajustes personalizados de HUD são preservados; a migração trata os padrões antigos sem sobrescrever posições personalizadas.

**Horário do Battle Royale:** sorteio inicial continua sendo feito uma vez pela autoridade, incluindo amanhecer, manhã, tarde, entardecer, noite e madrugada. O ciclo BR passou de1200 para540s por24h (nove minutos). Partidas iniciadas no entardecer seguem para a noite e depois para o dia. Outros modos conservam1200s; escolha manual continua exclusiva do Zumbi. O backend compartilha horário e velocidade entre os clientes.

**Sniper e metralhadora pesada:** pesos primários de armas agora são AR18%, SMG32%, escopeta32%, sniper8% e pesada10%. São chances condicionais à escolha de uma arma, não de qualquer item do baú. Pesos secundários também aumentaram e foram alinhados entre Godot/Node. A proteção contra repetição permanece e pode alterar ligeiramente a distribuição observada no servidor. Nenhuma arma foi inventada nem removida.

## Testes executados nesta entrega

| Grupo | Resultado |
| --- | --- |
| Crash: consumo do toque, ações únicas, troca real de cena e reentrância da sessão | 19/19 |
| Cena principal: quatro caminhos de lobby/replay por toque real | 14/14 |
| Integração principal / UI | 28/28 e63/63 |
| Recorte atmosférico, dois modos de câmera, nuvens e tempestade em múltiplas direções | 112/112;36 recortes antigos reproduzidos |
| Costa, suporte e exclusão de objetos ruins | 6/6; regressões de costa9/9 e mundo48/48 |
| Nave, espera de40s, salto automático, trajetória e saída do horizonte | 12/12 Godot e2/2 Node |
| Minimap instalado, assinatura/pixels, tamanhos e eventos touch reais | 24/24 |
| Carregamento no preset máximo, preparação inicial e trabalhos distribuídos | 11/11 |
| Horário e loot Godot | 102/102 |
| Backend completo | 117/117, incluindo32 sockets reais e tempestade/horário compartilhados |
| ENet real: anfitrião e dois clientes | 40/40 |

Nesta bancada, o preset máximo ficou pronto em4,44s na execução final (5,62s na primeira), comparado a25,36s da preparação completa no Patch3. São tempos desta máquina, não medição de celular ou promessa de segundos fixos. Ao liberar a partida, o cache inicial usava aproximadamente0,95MB; o restante seguia em segundo plano. O orçamento de trabalho é verificado entre células; uma célula ou a escalonação do sistema pode ultrapassar a meta nominal por quadro. Nenhum FPS no A07 foi medido.

Em10.000 seleções primárias Godot:1800 rifles,3200 SMGs,3200 escopetas,800 snipers e1000 pesadas. Na amostra Node com antirrepetição:1809 rifles,834 snipers e1101 pesadas. Trinta partidas cobriram os seis períodos iniciais; clientes conectados receberam o mesmo relógio.

As capturas reais de nuvens, tempestade e costa estão em `validacao-patch4-012/render` e `coast`; renderização Mesa llvmpipe/OpenGL. São configurações de reprodução, não testes de FPS em telefone. Os testes de transição principal, minimapa e carregamento encerraram sem erros de script. Uma bancada isolada de UI mantém aviso de recursos na desmontagem; não se afirma ausência universal de vazamentos.

## Preservação, arquivos e limites

Mantidos os cinco GLBs originais, inventário, armas, raridades, curas, granadas, escudo roxo, emotes, Armário, músicas, marcador azul, tempestade, bots, zumbis, modos, equipes, XP e salvamentos. Arquivos alterados/adicionados: `ARQUIVOS_PATCH4_012.json`. Grupos principais: spectator_overlay/match_results/match_ui/session; orbit_camera/main/flight_presentation/stormshader; world_props/world_environment/oceanshader/exportações; minimap/hud_layout/PNG/metadados/bake; grass/loading; battle_rules/clock/time_rules/stage_authority e módulos correspondentes do backend.

O ambiente disponível usa Godot4.6.3. As imagens do usuário mostram4.7.2; essa versão não estava instalada e não foi declarada testada. As causas de ciclo de vida foram reproduzidas e corrigidas na versão disponível. Não houve teste em A07, compilação/instalação de APK ou32 celulares físicos. Testes de rede usam processos/sockets reais locais. A simulação online não é pausada durante o carregamento local. Um servidor WebSocket hospedado precisa receber o backend atualizado; nenhum serviço foi publicado automaticamente.

## Instalação

Projeto completo: extrair em pasta nova e abrir project.godot. Patch compacto: exige o projeto0.1.2 com o **Patch3**; fazer backup e extrair dentro da pasta que contém project.godot, substituindo arquivos. Todos da sala devem usar o mesmo patch. Android22 mantém pacote e assinatura para preservar dados. Compactação sem perda; entrega de projeto Godot, sem APK.
