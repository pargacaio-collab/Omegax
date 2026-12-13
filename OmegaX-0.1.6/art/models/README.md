# Skins Omega X 0.1.5

Os cinco GLBs e as fontes editáveis em `sources/` foram reconstruídos por `tools/build_skins_015.py`. Execute `blender -b --threads 3 --python tools/build_skins_015.py`; para uma skin, acrescente `-- --model=kuro`; `--no-renders` dispensa imagens.

Tuneco mantém jaqueta vermelha, coração, glifos e cabelo preto curto espetado. Martin tem cabelo branco, olhos azuis e painéis técnicos brancos/pretos/azuis próprios. Mr. Shadow é um humano de terno, luvas brancas, sapatos formais pretos e máscara branca com orelhas longas e olhos vermelhos; `ShadowAceCard` é uma malha separada, ponderada na mão direita e ocultada durante combate/ações.

Kuro mantém cabelo volumoso roxo `#7135B5`, olhos semicerrados, camiseta `#101010`, faixa branca e calça cinza clara muito ampla. Maino mantém corpo masculino delicado sem camisa, olhos cansados, cabelo preto com duas pequenas mechas laterais presas, cigarro, shorts pretos rasgados, cinto marrom e sapatos pretos. Kuro/Maino usam a identidade dos GLBs anteriores e o texto original; não há imagem de referência disponível para eles.

Rostos têm planos contínuos, olhos/lids/íris, nariz curvo integrado e boca. Mechas curvas e raízes ponderadas mantêm movimento secundário independente. Ombros inclinados, cotovelos/joelhos contínuos e pesos normalizados usam os mesmos nomes, hierarquia e matrizes de repouso do rig 0.1.1 (28/30 ossos). Os sockets e IDs de recursos permanecem iguais.

Um material de cores por vértice mantém a superfície corporal em uma chamada de desenho, com uma segunda para a carta de Shadow. Sem texturas grandes nem Draco. `skin_stats_015.json` registra orçamento real de triângulos, vértices, pesos e arquivos. Retratos ficam nestes caminhos originais; frente/costas/pose das cinco skins em `docs/previas/modelos-015/`. As imagens verificam formas e articulação; não medem desempenho em aparelho físico.
