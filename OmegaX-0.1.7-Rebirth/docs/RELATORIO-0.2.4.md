# Omega X — Relatório da 0.2.4 (modelos)

Android: versão 0.2.4, código 44. Protocolos sem mudança (LAN `0.1.9-r2`, servidor `0.1.6-r2`).
Nenhuma colisão, obstáculo, baú ou regra de jogo mudou: tudo desta versão é visual (mais uma melhora de desempenho no carregamento e no desenho das casas).

Foco desta versão: nave de transporte maior e futurista, zumbis (comum e corrompido) refeitos e acabamento de todas as construções e regiões adicionadas ao mapa.

## 1. Nave de transporte

Arquivo: `scripts/flight_models_012.gd` (`ship()`), efeito em `scripts/ship_energy_015.gd` e `shaders/ship_energy_015.gdshader`, câmera em `scripts/orbit_camera.gd`.

- **Tamanho:** 48 m de comprimento (constante `SHIP_LENGTH`, também gravada no nó como `length_m`). A nave antiga tinha cerca de 20 m e não parecia caber a partida inteira.
- **Casco de passageiros** largo e alto (5,1 m de meia-largura, 7,5 m de altura), com juntas de painel, espinha blindada com escotilhas, cabine elevada com vidro escuro e moldura de titânio, 14 janelas acesas de cada lado, portas de embarque, faixa violeta, grelhas de ventilação, trem de pouso recolhido, antena e luz vermelha na barriga.
- **Asas enflechadas** (envergadura de 46 m) com painel externo, três flaps, bordo de ataque de titânio, veios violeta e luzes de navegação (vermelha à esquerda, verde à direita). Canards perto da cabine, derivas duplas inclinadas com luz branca na ponta, estabilizadores e rampa de carga traseira.
- **Cinco turbinas roxas:** duas internas grandes e duas externas menores sob as asas, presas por pilones, mais o motor principal da cauda. As turbinas das asas são ocas: na frente se vê o lábio de titânio, o túnel escuro, a hélice de 12 pás e o cone central; atrás, anéis escalonados, 10 pétalas de bocal variável, anel roxo e núcleo claro.
- **Jato roxo:** o mesmo efeito de antes (fitas aditivas e faíscas presas ao bocal), escalado ao tamanho de cada turbina. Nas turbinas grandes aparecem "diamantes de choque" (faixas brilhantes repetidas no jato) e um núcleo quente perto do bocal. Faíscas limitadas a 50 no total; luz de cada bocal sem sombra e com alcance limitado (até 9 m).
- **Câmera:** na nave a câmera fica a 74 m (antes 34 m) e um pouco mais alta, para enquadrar a nave inteira.

## 2. Zumbis (comum e corrompido)

Arquivos: `scripts/zombie_model_024.gd` (novo, geometria) e `scripts/zombie_avatar.gd` (montagem e animação).

- **Mesmo corpo para os dois**, como pedido; o corrompido muda a paleta (pele roxa, roupa escura, feridas brilhando) e ganha cristais roxos rompendo as costas e o ombro esquerdo, além da aura que já existia.
- **Cabeça:** crânio facetado, sobrancelha saliente, órbitas fundas com olhos acesos, nariz quebrado, maçãs do rosto fundas, orelhas (uma mordida), cabelo ralo com falhas, ferida na cabeça, corte na bochecha e boca escancarada com dentes de cima e mandíbula caída.
- **Corpo:** camisa rasgada com farrapos na barra, barriga aberta com costelas, rasgo no ombro, colarinho rasgado, cinto com fivela, pescoço magro com tendões, mangas rasgadas, braços magros, mãos ossudas com quatro garras, joelho rasgado, calça esfarrapada no tornozelo e sapatos gastos com sola e cadarço.
- **Articulações novas:** joelhos e cotovelos. **Andar arrastado:** cada zumbi manca de um lado, inclina a cabeça de um jeito e um em cada quatro anda com um braço caído (varia pelo número do zumbi). Tronco encurvado balança a cada passo. **Ataque:** golpes alternados com as garras, de cima para a frente.
- **Desempenho:** 12 partes por zumbi (antes 13), malhas compartilhadas entre todos os zumbis e um material só com cores por vértice para quase tudo. Sem luzes e sem partículas novas.

## 3. Locais do mapa (Laboratório, Bunker, Armazéns, Usina, Posto e Floresta Corrompida)

Arquivo: `scripts/poi_sites_019.gd` (seção "0.2.4: acabamento"). Tudo sem colisão: colisões (135), obstáculos (112 caixas + 23 convexos) e baús (11) iguais aos da 0.2.3, e por isso o `world.json` do servidor não muda.

- **Prédios ocos (Laboratório, Bunker, casa de turbinas):** rodapé escuro, quinas, cornija, platibanda no terraço, calhas, batente da porta, soleira e luminária acesa sobre a entrada; por dentro rodapé, lambri, vigas no teto e juntas no piso.
- **Laboratório:** molduras das janelas, marquise com pilares e faixa acesa, letreiro com o símbolo Ω aceso; bancadas com monitores, capela de exaustão com duto, frascos; prateleiras com amostras e caixas; quadros brancos; tubulação no teto; tanque de amostras com tampas e faixa zebrada; placas solares e ar-condicionado no terraço; postes de luz, calçada até a portaria e portal com letreiro.
- **Bunker:** aba de concreto sobre a seteira, camuflagem pintada, porta blindada aberta com volante, zebrado no batente, sirene, periscópios; dentro rádios, cadeira, mapa com alfinetes, armários, caixas de munição e tubos; trincheiras com sacos de areia empilhados de verdade.
- **Armazéns:** piso de concreto (antes era grama dentro), chapa ondulada nas paredes, telhado com nervuras, claraboias e calhas, treliças, luminárias penduradas acesas, estante industrial com caixas, zebrado na borda aberta, números 1 e 2 pintados e tambores.
- **Usina:** torre de resfriamento com faixas, base com entradas de ar e escada; turbina com flanges e tampas, tubos até o teto, guarda-corpo, painel de controle com botões e mostradores, passarela de manutenção; chaminé listrada com escada; transformadores com aletas e isoladores; torres de transmissão com treliça e cabos.
- **Posto de Observação:** tábuas no piso e no parapeito, mãos-francesas em X, telhado de duas águas com cumeeira, bandeira, mesa com rádio, binóculo e mapa, lampião com moldura, travessas e corrimãos na rampa e sacos de areia.
- **Floresta Corrompida:** pedras antigas com runas acesas, topo lascado e base; veios roxos brilhando no chão das raízes até o círculo; bases de rocha e lascas de cristal inclinadas em volta dos cristais.
- Triângulos dos seis locais: 27.752 (limite de 30.000), ainda em 3 malhas por local.

## 4. Casas comuns

Arquivo: `scripts/abandoned_settlements.gd`.

- Detalhes novos (sem colisão): almofadas no sofá, duas cadeiras na mesa, pratos e vaso com flor, cobertor, criado-mudo com abajur, armário alto de cozinha, fogão com bocas, torneira, quadro na divisória e estante com livros.
- **Interior só de perto:** os móveis passaram para uma malha própria desenhada a menos de 55 m e sem sombra. De longe, as 9 casas desenham 26.844 triângulos (antes cerca de 29.000, sem os detalhes novos). O interior tem 7.236 triângulos e só aparece perto.

## 5. Desempenho no carregamento

`_append` (locais) e `_append_box`/`_append_facade_face` (casas) liam o lote do dicionário, cresciam e devolviam. Como os arrays empacotados do Godot copiam na escrita, cada peça copiava o lote inteiro (custo quadrático). Agora a referência é solta antes de crescer. Os seis locais, com todo o acabamento novo, montam em cerca de 7 a 10 ms cada no computador de testes.

## 6. Testes

Executados no computador de testes (Godot 4.7.2, Linux, OpenGL via xvfb). Não testado num celular real.

- **Varredura completa:** 222 arquivos de teste rodados em 3 filas paralelas. Todos passam, contando as repetições abaixo.
- Sob carga (3 filas ao mesmo tempo) falharam testes que dependem de tempo e de duas instâncias. Repetidos sozinhos, todos passam: `audio_system_014` 154/154, `flight_patch2` 24/24, `online_world` 18/18, `flight_main_patch3` 10/10, `launcher` 33/33; e pelo `run_pair_016.sh`: `online_room_wire` 12/12, `launcher_online_flow` 3/3, `loading_barrier` 4/4.
- Nave: `ship_energy_patch2_015` 40/40 (atualizado para as cinco turbinas: no máximo 50 faíscas e luz de até 9 m), `flight_world_012` 36/36, `ship_patch4` 12/12.
- Zumbis: `zombie_presentation_007` 32/32, `corrupted_forest_020` 59/59, `combat_009` 57/57, `game_prepare_020` 22/22.
- Locais e casas: `poi_sites_019` 111/111, `indoor_chests_021` 26/26, `settlements_007` 124/124 (duas verificações novas: interiores numa malha separada e leve, desenhados só de perto e sem sombra).
- Imagens de antes e depois da nave, dos zumbis, dos seis locais e do interior de uma casa foram geradas e conferidas no computador de testes (não fazem parte do repositório).

## 7. Limites honestos

- Não foi testado num celular real nesta versão; o efeito no FPS da nave maior e dos locais detalhados no celular não foi medido. A otimização geral de FPS para celulares fracos vem na próxima etapa.
- O jogo não está livre de bugs; esta versão não mudou regras, rede nem servidor.
