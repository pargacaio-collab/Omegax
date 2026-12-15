# Omega X — ALPHA 0.2.8

Reconstrução da 0.1.6 sem criar um jogo novo: todos os modos, sistemas, salvamentos e o backend foram mantidos e evoluídos. Godot 4.7.2 / GDScript, renderizador GL Compatibility (Android). Android: versão 0.2.8, código 48. Abra `project.godot` e aguarde a importação.

Backup intacto da versão de origem: pasta `OmegaX-0.1.6/` do repositório.

## Novidades da 0.2.8 (arma que não trocava pela barra)

- **Causa achada:** a barra de armas só conhecia as 6 armas originais (faca, rifle, SMG, escopeta, sniper e pesada). Com uma das 3 armas novas (DMR, Escopeta Tática ou SMG Compacta) no espaço, o toque trocava a arma, mas a barra continuava achando que a arma era a anterior e mandava o jogo voltar para ela na mesma hora. Parecia que o espaço "não pegava"; era a arma.
- **Correção:** a barra aceita qualquer arma do jogo e manda a arma que está de fato no espaço.
- Partida real (nave, salto, pouso, armas pegas do chão, toques com o dedo): antes 11 de 23 toques funcionavam (todos os erros nessas 3 armas); depois 24/24 e 37/37. Todas as 8 armas em todos os 6 espaços: antes 30/48, depois 48/48.
- Detalhes em `docs/RELATORIO-0.2.8.md`.

## Novidades da 0.2.7 (menos travadas na partida)

- **Causa achada:** 10 vezes por segundo a partida copiava o estado inteiro do jogador e do mundo (com cópias profundas) só para atualizar a tela, e outra parte do jogo fazia o mesmo trabalho de novo; isso gerava picos de 5 a 30 ms. Ao abrir baús, a busca do lugar para soltar os itens repetia as mesmas contas muitas vezes.
- **Correção:** a atualização só é feita quando algo mudou (vida, escudo, arma, munição, itens) e em fatias separadas; a cópia duplicada foi removida; a busca dos baús guarda resultados já calculados (os itens caem nos mesmos lugares de antes).
- Medido no computador (120 s de partida real): pior quadro de 52 ms para 29 ms; quadros acima de 4 ms na lógica da partida de 893 para 238.
- Detalhes em `docs/RELATORIO-0.2.7.md`.

## Novidades da 0.2.6 (troca de arma pela barra)

- **Causa achada:** no celular o jogo roda em tela cheia e a barra de armas fica na borda de baixo, a faixa que o Android usa para o gesto de "ir para a tela inicial". Se o dedo mexia um pouco ao tocar, o Android tomava o toque e o jogo recebia um "toque cancelado"; a troca só acontecia numa soltura normal e se perdia.
- **Correção:** a arma troca no instante em que o dedo encosta no espaço; a fresta entre os espaços, a faixa até a borda da tela e uma margem curta em volta também contam (sem tomar o toque de outros botões); um espaço vazio pisca em vermelho para mostrar que o toque chegou.
- Detalhes em `docs/RELATORIO-0.2.6.md`.

## Novidades da 0.2.5 (hotfix da nave)

- **Vidro do piloto:** a cabine piscava em manchas porque eram dois cascos sobrepostos; agora é um vidro único com moldura de titânio.
- **Câmera da nave:** não volta mais sozinha para trás da nave ao soltar a tela; fica onde você deixou.
- Detalhes em `docs/RELATORIO-0.2.5.md`.

## Novidades da 0.2.4 (modelos)

- **Nave de transporte nova e maior:** 48 m de comprimento (antes ~20 m), casco de passageiros com 28 janelas acesas, cabine elevada, asas enflechadas com flaps, derivas duplas, rampa de carga e cinco turbinas roxas (quatro sob as asas, ocas, com hélice visível, e o motor principal na cauda). O jato roxo ganhou "diamantes" de choque e núcleo quente perto do bocal. A câmera da nave foi afastada para mostrar a nave inteira.
- **Zumbis refeitos (comum e corrompido, o mesmo corpo):** crânio facetado com sobrancelha, órbitas fundas e olhos acesos, mandíbula caída com dentes, camisa rasgada com farrapos, costelas expostas, cinto, mãos com garras, joelhos e cotovelos articulados, calça rasgada e sapatos. Andar arrastado (cada um manca de um lado e inclina a cabeça de um jeito) e golpe alternado com as garras. O corrompido usa a paleta roxa e tem cristais saindo das costas e do ombro.
- **Locais do mapa com acabamento:** Laboratório, Bunker, Armazéns, Usina, Posto de Observação e Floresta Corrompida ganharam rodapé, quinas, cornija, platibanda, molduras de janelas, letreiros, postes de luz, móveis, prateleiras, tubulações, treliças, passarela, cabos, sacos de areia de verdade, telhado de duas águas, runas acesas e veios roxos no chão. Só visual: colisões, obstáculos e baús continuam iguais.
- **Casas comuns:** almofadas, cadeiras, louça, cobertor, criado-mudo com abajur, armário de cozinha, fogão, quadro e estante com livros.
- **Mais leve:** os móveis de dentro das casas só são desenhados a menos de 55 m (de longe a casa desenha menos triângulos que antes), e a montagem das construções no carregamento deixou de copiar a malha inteira a cada peça.
- Detalhes em `docs/RELATORIO-0.2.4.md`.

## Novidades da 0.2.3 (correções)

- **Barra de itens (troca de arma):** investigado todo o caminho do toque. A barra agora tem prioridade sobre botões que encostam nela (COLETAR/USAR/GRANADA) e sobre a tela da partida, e não depende mais do bloqueio geral dos controles, que podia ficar preso no meio da partida.
- **Instalação de conteúdo:** não volta mais ao trocar a qualidade e voltar, nem por causa do nome da placa de vídeo. Ela continua acontecendo uma vez a cada versão nova.
- **Opções salvas (ex.: tocar para mirar):** gravação à prova de fechamento no meio do salvamento, com cópia de reserva. Se o celular não deixar gravar (armazenamento cheio), o lobby avisa.
- **Sons:** passos na areia mais baixos e som do kit médico refeito (pano, fita, atadura).
- Detalhes em `docs/RELATORIO-0.2.3.md`.

## Novidades da 0.2.2 (hotfix)

- **Troca de arma:** em partidas online/LAN um pacote antigo do servidor desfazia a troca logo depois do toque (a arma "voltava"). Agora a troca prevista fica até o servidor confirmar.
- **Construções:** paredes sem tremer (sem faces no mesmo plano) e baús internos virados para a entrada.
- **Armas:** peças conectadas (sem partes soltas), mais detalhes em todas e arma em 1ª pessoa sem o "bloco preto"; ícone do jogo com o rifle novo.
- **Escudo e kit médico em 3ª pessoa:** animação simples de beber (garrafa na boca, cabeça para trás, goles) e de enfaixar (curvado, olhando o kit, mão girando), mais som contínuo de cura enquanto usa.
- **Tempestade:** som novo (vento elétrico rodopiando, trovões ao longe), efeito novo na tela dentro dela (energia roxa girando nas bordas, riscos de vento, clarões) e alertas quando a zona se forma, quando começa a fechar e tique nos 5 últimos segundos.
- **Sons:** passos na areia próprios, nave com som de propulsores, mar sem o ronco grave que atrapalhava e zumbis de fora sem som quando você está dentro de casas/prédios (só os que entram ou chegam na porta).
- **Telas de carregamento** com o X do Omega X.
- Detalhes em `docs/RELATORIO-0.2.2.md`.

## Novidades da 0.2.1

- **Correções:** sem nuvens 3D baixas; baús dentro do laboratório, bunker e usina sobre o piso; botões redondos sem o tracinho escuro; troca de arma no inventário não trava; GRANADA lança a granada escolhida; nomes do minimapa presos ao lugar; placa roxa embaixo dos cristais removida; som do mar não toca mais na nave do Battle Royale.
- **Marcador do mapa** bem mais alto e grosso (90 m × 3,2 m por padrão), engrossa de longe e mostra nome/distância sempre legíveis.
- **Zumbis corrompidos** também moram na Floresta Corrompida no modo livre e aparecem no minimapa. Bots e zumbis corrompidos se enfrentam. Navegação dos bots refeita.
- **Faca estilo CS:GO:** golpe rápido, golpe forte, dano pelas costas e inspeção.
- **Modelos novos:** armas antigas e facas (Blender), envelopes, emotes, asa-delta, baú roxo místico, pedras, arbustos, carros e casas comuns. Colisões sem mudança.
- **Árvore de cura nova** com aura roxa de cura (brilho, cortina de luz no raio de cura, faíscas e pétalas de luz), flores de luz e coração de cristal.
- **Sons novos de síntese própria:** mar calmo, som místico de cura perto da árvore, noite mística da Floresta Corrompida (grilos e vaga-lumes) e folhas/passarinhos nas florestas, tudo baixinho. Na Floresta Corrompida também há faíscas roxas no ar e neblina roxa.
- **Tela própria de instalação de conteúdo** com porcentagem exata.
- **Desempenho:** fim das travadinhas periódicas com bots, lobby a 30 FPS quando parado, itens do armário pré-carregados, faíscas só simuladas perto.
- Protocolos de rede sem mudança (IP/LAN `0.1.9-r2`; online `0.1.6-r2`).
- Detalhes em `docs/RELATORIO-0.2.1.md`.

## Novidades da 0.2.0

- **Ícone adaptável:** camadas de frente, fundo e monocromática (Android 8+), com a arte dentro da área segura: não corta em celular nem tablet.
- **Sem o logo do Godot** na abertura (tela preta até a abertura Project X).
- **Tablet:** telas conferidas em 4:3, 16:10 e 20:9; o mapa aberto fica acima de todo o HUD, com fundo opaco.
- **Sons novos (CC0)** para abrir/fechar o inventário (zíper e alça de mochila) e para andar na água (respingo real, sem chiado agudo).
- **Minimapa:** cada construção dos locais aparece com o formato real; a Floresta Corrompida aparece em roxo com a borda irregular; os nomes dos locais aparecem também no minimapa pequeno.
- **Laboratório, Bunker e Usina com entrada aberta** e ambiente interno com baú (bancadas, armários, console, turbina e luzes).
- **Floresta Corrompida nova:** região maior (~42 m de raio, borda irregular), árvores místicas corrompidas feitas no Blender (`tools/rebirth/build_corrupted_trees_020.py`) com veias, cipós e frutos que brilham em roxo, árvore-mãe gigante (~21 m) no centro e faíscas roxas no ar.
- **Zumbis corrompidos** (roxos, com aura) vivem na floresta no Battle Royale (solo, IP/LAN e online). Só perseguem quem entra nela e largam munição em 55% das mortes.
- **Preparação geral na primeira abertura** (e depois de cada atualização ou troca de gráfico): o jogo passa pelo mapa do Battle Royale atrás da tela de carregamento e guarda os shaders prontos no aparelho.
- **Queda do céu com detalhe contínuo:** a ilha inteira aparece do avião; ao descer, árvores e casas ganham detalhe pela distância, sem trocar tudo de uma vez numa altura fixa.
- Protocolos de rede sem mudança (IP/LAN `0.1.9-r2`).
- Detalhes em `docs/RELATORIO-0.2.0.md`.

## Novidades da 0.1.9

- **Personagens:** luz corrigida (fim do interior do cabelo branco e do brilho exagerado). Bots e outros jogadores usam uma malha leve.
- **Desempenho:** ruído do terreno pré-calculado, um passe de tela cheia a menos e grama mais leve no Mínimo/Equilibrado. Novas opções gráficas individuais: sombras, resolução 3D, antisserrilhado, efeitos e água.
- **FPS no Mínimo:** figueiras com nível de detalhe, shaders leves, resolução 3D automática de 80%, sol/lua desligados quando apagados e minimapa a 15 Hz. Triângulos por quadro: ~244 mil → ~80 mil.
- **Grama nova:** tufos cheios, com a cor do chão; ao cair do céu ela cresce aos poucos em vez de aparecer de uma vez.
- **Bots renovados:** esquiva em zigue-zague, distância ideal por arma, mira que melhora com o tempo e pressão em inimigo fraco (offline e online).
- **Sons:** motor da nave sem estouro, menos agudos, tiro próprio para cada arma.
- **Pular janelas** quebradas das casas abandonadas; sons de porta excluídos.
- **Sons reais CC0:** 86 sons trocados por gravações de domínio público. Licenças em `audio/LICENSES.txt`.
- **Itens do prompt original que faltavam:**
  - volumes de interface e ambiente;
  - indicador de direção do dano e de tiros por perto;
  - dano de queda;
  - assistência de mira configurável;
  - estatísticas, histórico e missões diárias/semanais;
  - partículas de vento;
  - escalada de obstáculos pequenos.
- **4 equipamentos novos:** Rifle de Precisão Omega, Escopeta Tática, Submetralhadora Compacta e Granada de Impulso (online, IP/LAN e offline; os bots também usam).
- **6 locais novos no mapa:** Laboratório Omega, Bunker, Armazéns, Usina, Posto de Observação e Floresta Corrompida, com 11 baús fixos novos e nomes no minimapa.
- **Voltar para a partida** depois de cair a conexão (servidor online): o personagem espera 60 s e o jogo reconecta sozinho.
- **Mão de apoio na arma** corrigida em todos os personagens (antes ficava aberta e torta sob o cano).
- Protocolo da rede local/IP: `0.1.9-r2`.
- **Ainda pendente:** reconexão no host por IP/LAN.
- Detalhes em `docs/RELATORIO-0.1.9.md`.

## Novidades da 0.1.8

- **Sons:** os 134 efeitos sonoros foram sintetizados de novo em 44,1 kHz (`tools/rebirth/audio018/`), com som próprio por arma e superfície e volume calibrado por categoria. As músicas foram mantidas.
- **Telas novas:** vitória, derrota e espectador, no estilo vidro do HUD.
- **Testes herdados:** as 55 falhas e os 18 estouros de tempo que vinham da 0.1.6 foram resolvidos pela causa. No caminho apareceram defeitos reais, todos corrigidos:
  - consumíveis atravessando a mão;
  - retículo coberto em telas 4:3;
  - câmera voando após teleporte;
  - bônus pago em partida de exatamente 15 s;
  - mapa do servidor desatualizado;
  - BR/PvP inválidos recusados só depois do carregamento.
- **Servidor Node:** 169/169 (era 81/169).
- Detalhes em `docs/RELATORIO-0.1.8.md`.

## O que mudou na 0.1.7

**Rede (protocolo `0.1.7-r1`)**
- Poses binárias (PoseCodec) a 20 Hz, com interpolação com buffer e correção explícita do servidor. Canais ENet confiáveis/não confiáveis separados e ping visível no HUD.
- Battle Royale: estado lento enviado separado do movimento. Medido localmente: cerca de 221 → 41 KB/s.
- Salto do convidado medido de 1,92 m para 0,39 m de erro no teste com dois processos.
- Hub de diagnóstico (desligado por padrão) com relatório de bug exportável, sem dados pessoais ou credenciais.

**Personagens**
- Nove skins com malha nova gerada no Blender (34–55 mil triângulos, subdivisão Catmull-Clark, LOD automático do Godot): Tuneco, Martin, Mr. Shadow, Kuro e Maino reconstruídos, mais as novas Void, Zero, Raven e Vex.
- Shader de pele/tecido próprio (`art/skin_surface_017.gdshader`).
- Lobby: pose própria por personagem, montada por IK de braço (mãos na cintura, para trás, braços cruzados, nos bolsos…). Inclui respiração visível, troca de peso entre as pernas, uma olhada para o lado e um gesto de tédio por ciclo (ajustar gravata, coçar a cabeça, olhar o relógio, alongar…).
- Retratos e ícones do armário renderizados de frente, centrados e com o mesmo enquadramento.

**Mundo**
- Árvores novas esculpidas no Blender (`tools/rebirth/build_trees_017.py`): carvalho com raízes, galhos e copa em tufos; pinheiro com camadas serrilhadas; bétula. Versões perto/longe; o preset Mínimo usa a malha leve.
- Terreno: rocha triplanar (fim das faixas esticadas nas encostas), estratos largos e quentes, grama com variação suave.

**HUD e interface**
- HUD minimalista de vidro (`scripts/hud_style_017.gd`): painéis arredondados translúcidos, botões redondos com ícone grande e legenda discreta, barras finas de vida/escudo, hotbar com traço de raridade.
- Minimapa com moldura arredondada e cabeçalho limpo. Bússola em pílula com escala que esmaece nas bordas.
- Lobby com painéis e botões arredondados.
- Presets gráficos Mínimo / Equilibrado / Alto / Ultra, com limite de FPS separado (30/60/90/120/ilimitado).

**Câmera**
- Corrigido o bug antigo em que, encostado numa parede dentro de casa, o personagem sumia e a câmera virava uma "primeira pessoa" involuntária. Num aperto sem espaço lateral, a lente sobe por cima da cabeça e o próprio personagem esmaece por dithering, sem passe transparente. Teste: `tests/camera_wall_017_test.gd`.

## Testes

- **Godot (216 testes):** rode cada um com `godot --headless --script res://tests/<nome>.gd`.
  - Os testes que leem pixels precisam de tela: `xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --script …`.
  - Os testes de dois processos rodam com `bash tests/run_pair_016.sh <modo>`.
- **Servidor:** dentro de `server_backend`, rode `npm ci` e depois `npm test`. No Node 22, use `node --test --experimental-test-isolation=none <arquivos>`.
- **Integração real:**
  - `python3 tests/test_online.py` (WebSocket);
  - `python3 tests/test_lan_integration.py` (UDP + ENet).
- **Áudio:** `python3 -m unittest tests.test_audio_018`.
- Resultados da 0.2.6: `docs/RELATORIO-0.2.6.md` (anteriores: `docs/RELATORIO-0.2.5.md`, `docs/RELATORIO-0.2.4.md`, `docs/RELATORIO-0.2.3.md`, `docs/RELATORIO-0.2.2.md`, `docs/RELATORIO-0.2.1.md`, `docs/RELATORIO-0.1.8.md`).

## Limites honestos

- O APK é compilado no GitHub Actions (workflow "Omega X APK"), mas não foi instalado nem testado em aparelho físico (Galaxy A07 ou outro). A meta de 30 FPS **não foi medida** no aparelho.
- Os personagens são procedurais e melhoraram muito, mas ainda ficam abaixo de skins feitas à mão por artistas (Fortnite/Free Fire).
- O backend remoto não foi publicado nem testado contra servidor externo.
- Os sons novos da 0.2.1 e da 0.2.2 foram medidos por teste (volume e mistura), mas não foram ouvidos num celular.
- A trava da barra de itens não foi reproduzida num celular; a 0.2.3 remove todos os caminhos de bloqueio encontrados no código e testados no Godot, sem teste num aparelho.
- Nos modos ondas e PvP de zumbis não há horda corrompida (ela existe no modo livre e no Battle Royale).
- O jogo **não** está livre de bugs. Documentos antigos ficam em `docs/` e `docs/historico/`.

## Ferramentas (pasta `tools/rebirth/`)

| Script | O que faz |
| --- | --- |
| `build_characters_017.py` + `characters_017.py` + `character_kit_017.py` | Gera os personagens (`/opt/bpyenv/bin/python … [--model=id]`) |
| `build_trees_017.py` | Gera as árvores |
| `render_portraits.gd` | Retratos e ícones do armário |
| `capture_*.gd` | Capturas de validação visual (lobby, armário, mundo, poses, árvores) |
| `audio018/build.py` | Sintetiza os 148 efeitos sonoros e grava `audio/SFX_018.json`. Precisa de numpy e scipy: `python3 tools/rebirth/audio018/build.py` |
| `audio022/hotfix_022.py` | 0.2.2: sons novos de síntese própria (areia, propulsores, mar, tempestade e alertas, cura). Rode depois do gerador acima: `python3 tools/rebirth/audio022/hotfix_022.py`; o manifesto passa a ter 155 efeitos |
| `capture_results_018.gd` | Capturas das telas de vitória, derrota e espectador |
