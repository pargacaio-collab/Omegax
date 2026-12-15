# Omega X Alpha 0.1.3

Atualização do projeto existente a partir do Patch6 da0.1.2. Godot/GDScript e OpenGL Compatibility preservados. Android versão0.1.3/código24; mesmo nome/pacote para preservar os dados quando usada a mesma assinatura. Salas e backend passam a anunciar/exigir0.1.3; todos os participantes e o serviço precisam ser atualizados.

## Correções

**Oceano e costa:** a costa visual era uma curva analítica, mas o chão usa triângulos de4,5m. A altura exata na curva podia divergir do plano do mar em até55,1cm. O oceano agora encontra o terreno real nessa borda por uma faixa conectada que se nivela ao mar; a medição em4.096 pontos caiu para3,6mm. Foram acrescentadas subdivisões nos cruzamentos da grade e das diagonais dos triângulos. Mantidos ilha, alturas e colisões. A malha oceânica agora tem11.544 triângulos, ainda em uma superfície, substituindo os triângulos enormes do horizonte.

**Parede da tempestade:** a transformação saltava a cada snapshot de10Hz, e o padrão luminoso mudava com o redimensionamento da malha. A apresentação interpola centro/raio entre atualizações, usa fase estável e suavização dos filamentos na tela. O dano e a geometria autoritativa continuam no servidor. Em amostras de renderização60Hz, o salto de raio passou de0,8m por snapshot para aproximadamente0,13m por quadro.

**Ondas e contador de zumbis:** `remaining` contava só a fila ainda por gerar. Agora o restante total inclui vivos e fila, mantendo `pending_spawn` separado. HUD identifica vivos e inimigos ainda por surgir e não mostra uma contagem regressiva/conclusão incompatível com inimigos presentes. Snapshots antigos não revertem o estado. A autoridade do Patch6 já aguardava todos os vivos e a fila; os testes confirmam que um sobrevivente bloqueia o avanço. A legenda abaixo do minimapa antes dizia ZUMBIS mas mostrava eliminações; agora diz ABATES Z, para não parecer outro contador de vivos.

**Círculos no minimapa:** desenho de arcos visíveis por interseções exatas com a janela do mapa e subdivisão adaptativa, com erro de curva inferior a0,15pixel. Segmentos são recortados independentemente; arcos separados não ganham linhas ligando suas pontas. O raiozero não desenha contorno. Mantidos os centros/raios compartilhados com o mundo e o minimapa instalado.

**Dano e árvore:** tempestade passa a causar2/3/5/8/12/18/24/32HP por segundo, conforme as oito fases, diretamente na vida e ignorando escudo. Cura passiva da figueira reduzida de10 para2HP/s. Fora do círculo atual de um BR ativo, essa cura não ocorre; portanto a árvore não anula a tempestade. Dentro da região segura e nos demais modos, a cura lenta continua. As regras estão integradas ao solo, ENet e backend Node, com validação autoritativa.

**Chuva roxa:** efeito original leve de chuva/névoa violeta na região perigosa da tempestade, fora do círculo seguro. Entra e sai suavemente, acompanha também o participante espectado e desliga nos outros modos e ao terminar a tempestade. Não altera dano, controles ou clima dos demais modos. É uma camada transparente abaixo da HUD, sem recursos de outros jogos.

**Voo:** queda máxima reduzida de24 para18m/s e descida do planador de4 para3m/s, com o mesmo integrador no jogador e nas duas autoridades. Mantidos frenagem gradual, confirmação de pouso, correção de snapshots antigos, salto automático e saída contínua da nave.

**Sniper:** peso primário de arma passou de8% para16%. Tabela atual: rifle18%, SMG28%, escopeta28%, sniper16%, pesada10%. São chances condicionais à seleção principal de uma arma, não à seleção de qualquer item. A chance secundária da sniper também dobrou; antirrepetição e raridade continuam. Não há garantia de sniper em cada sequência curta.

## Testes e evidências

| Grupo | Resultado |
| --- | --- |
| Ondas: contadores, fila, snapshots antigos e dez ondas mantendo um sobrevivente antes de cada fim | 68/68 |
| Conclusão de zumbis / regras / mundo | 9/9,50/50,27/27 |
| Tempestade, árvore e chuva, incluindo vida real em solo e ENet nas oito fases | 34/34 |
| Regressão de regras de tempestade / rede de domínio | 29/29 e40/40 |
| Círculos locais/completos, centros fora da tela, grandes raios e raiozero | 198/198 |
| Projeção minimapa/mundo com interpolação da parede | 1752/1752 |
| Costa e objetos preservados | 6/6 |
| Voo humano real na cena principal | 10/10;2.127 amostras físicas,35,5segundos |
| Relógio e10.000 baús reais | 102/102 |
| Cena principal: itens, combate, morte, replay, lobby e XP | 28/28 |
| Backend Node completo, com rede WebSocket real e32 conexões | 126/126 |

O teste de voo mediu queda máxima18m/s, maior passo0,346m, maior desvio local/autoridade1,76m e nenhum retorno ao ar depois do pouso. Houve aviso ObjectDB ao desmontar essa bancada; não se declara ausência universal de recursos retidos. A integração principal encerrou limpa.

Os10.000 baús produziram1.600 snipers na seleção primária, contra800 da configuração anterior. Todos os seis períodos iniciais de horário continuam funcionando e o ciclo BR permanece9minutos.

Evidências OpenGL reais em `validacao-013/render-stability/`: vídeo curto, antes/depois da emenda, movimentação e giro de câmera na praia de dia/noite, parede diminuindo e chuva fora/dentro da proteção. `minimap-circulos.png` mostra os arcos renderizados. São configurações de reprodução em Mesa llvmpipe/Godot4.6.3, não FPS de um celular. O raio405 de parte da bancada visual é um teste de interpolação, não a configuração inicial do jogo (300m).

## Preservação e limites

Preservados cinco GLBs byte a byte, skins, mapas e relevos, armas, inventário, raridades, munições, consumíveis, escudo roxo, baús, marcador azul, bots, PVP/equipes, espectador, emotes, músicas, Armário, controles, carregamento rápido, XP e salvamentos. Lista de alterações em `ARQUIVOS_0.1.3.json`; hashes em `validacao-013/skins-preservadas.json`.

Não houve teste em A07, Godot4.7.2 Android, instalação/compilação de APK ou32 celulares físicos. Rede foi exercitada com processos/sockets reais locais; latência externa e FPS em dispositivo não foram medidos. A chuva é visual local consistente com o círculo autoritativo. Não há publicação automática de backend; o responsável precisa atualizar o servidor para0.1.3.

## Instalação

Projeto completo: extrair em pasta nova e abrir project.godot. Atualização compacta: exige a última entrega0.1.2 com o Patch6; fazer backup e extrair dentro da pasta onde está project.godot, substituindo arquivos. Não é necessário usar os dois downloads. Ao atualizar Android, preservar pacote e assinatura. Compactação sem perda, sem reduzir modelos, áudio ou texturas. Entrega em projeto Godot, sem APK.
