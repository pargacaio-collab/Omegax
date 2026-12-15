# Omega X 0.1.5 — correções

- Versão visível e Android versionName: **0.1.5**; Android versionCode: **28**. Menus e carregamento não exibem “Patch” nem “-p1”. O protocolo de rede permanece compatível com a entrega anterior.
- Corrigido o ciclo do cache compartilhado de armas: sair da árvore liberava recursos, mas uma prévia reutilizada ainda tentava acessá-los. Reentrada e alterações de equipamento agora restauram os recursos; descarte libera o cache corretamente.
- Corrigidos os avisos identificados nas capturas: nomes que ocultavam propriedades/sinais, alternativas de tipos incompatíveis e truncamentos inteiros agora explícitos. As capturas mostram avisos, sem uma pilha que comprove a causa de um crash.
- Pose neutra universal no Lobby e Armário, com ciclo de respiração discreto de 4,8 s. Pés, escala e posição ficam estáveis; emotes e ações de partida mantêm sua prioridade.
- Carta removida de Mr. Shadow no modelo GLB, fonte Blender e gerador. Ossos, pesos e demais geometrias preservados. Ícones das cinco skins atualizados a partir dos modelos reais.

Validado com Godot **4.7.2 / OpenGL Compatibility**. Conferidos prévias, trocas de equipamentos, rig, camadas de animação, toques no Armário e transições reais de partida. As imagens em `docs/validacao-015-p1/pose-universal/` e `wardrobe/` são capturas OpenGL do projeto. Não foram executados testes em aparelhos Android/iOS nem gerados APK/IPA nesta entrega.

Para pasta nova, use `OmegaX-015-Corrigido-Jogo.zip` e abra `project.godot`. A atualização compacta pode ser extraída na pasta existente da 0.1.5 que contém esse arquivo, permitindo substituir/mesclar. Preserve pacote, assinatura e dados ao exportar Android. As notas anteriores são históricas.
