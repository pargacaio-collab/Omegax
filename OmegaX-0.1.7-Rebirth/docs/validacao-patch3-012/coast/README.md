# Costa do Patch 3

- `coastline_012.gd` define uma ilha original oval/irregular com três enseadas e transição gradual para praia/fundo do mar. A antiga borda quadrada fica submersa.
- 9/9 verificações de costa: 144 direções, mesma máscara de navegação/dano, praia seca e voo preservados, 9.260 alturas interiores originais sem mudança, nove casas preservadas.
- 48/48 verificações de mundo: seis figueiras em clareiras válidas, 101 candidatos de baús, 25 interiores e nove regiões do novo contorno; 38–52 ativos nas sementes testadas.
- Os nove setores de loot agora são o centro e oito direções da ilha, usando os IDs existentes. Pontos dos antigos cantos quadrados que ficaram no oceano são realocados para solo validado. Há 12 candidatos exteriores centrais e oito em cada setor exterior; todos mantêm as verificações anteriores de água, inclinação, espaço e acesso.
- Exportação: 16.641 alturas, 750 árvores, 442 props, seis figueiras, 101 candidatos e 35 pontos seguros de zumbis. `world.json.loot_candidates` e `chest_points_012.json` são idênticos, incluindo vetores de aproximação numéricos.
- O orçamento geométrico do terreno permanece 32.768 triângulos/64 chunks. O oceano é um plano de dois triângulos.
- O material da praia reaproveita o chão existente; a espuma usa uma faixa suave, sem os blocos claros produzidos pelo limiar anterior.

As imagens foram capturadas na cena principal real com posições de câmera de revisão: visão geral da ilha e enseada, além da textura real do minimapa. São fixtures de apresentação, não partida humana completa. Renderizador Mesa llvmpipe/OpenGL3, 1280×720. A bancada GL isolada registra um aviso de ObjectDB na desmontagem; não houve erro de script ou shader nas capturas. Não foi medido FPS em Android.
