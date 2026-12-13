# Revisão 0.0.8 — entrega final

Esta versão continua o projeto corrigido da 0.0.7 e implementa os pedidos da atualização 0.0.8. Modelos, texturas técnicas e shaders novos são próprios; a referência visual é cartoon vibrante, inspirada no Capítulo 1.

## Implementação

| Área | Resultado |
| --- | --- |
| Gráficos mais altos | Quatro perfis, grama 16/32/48/64/96/128 m, mundo 120/220/360/480 m, normais e materiais detalhados, vento e sombras dinâmicas nos perfis altos. |
| Céu, sol e nuvens | Céu procedural novo, auréola solar, cúmulos volumosos, cirrus, gradientes de horizonte, lua e estrelas. |
| Reflexos | Reflexo solar analítico na água com normais animadas e contribuição do céu. Não usa SSR ou ray tracing; roda em Compatibility/GLES3. |
| Dia e noite | Ciclo de 1.200 s, transições suaves, sol e lua alternando a iluminação e as sombras; horário inicial e pausa no menu. Água e luzes das casas acompanham o ciclo. |
| Texturas e bosques | Chão de 1.024 px, detalhes e normais de árvores/rochas, 780 árvores de três variedades e LOD; distribuição idêntica entre os perfis. |
| Casas | Nove casas novas, três arquétipos, varandas, telhas, tijolos, madeira, interiores e móveis. 16.224 triângulos em malhas combinadas; rampas e entradas verificadas com personagens reais. |
| Física e som das casas | Pisos identificados como madeira, colisores estáticos compartilhados, 390 OBBs e 21 prismas convexos exportados à autoridade. Rangidos originais em pool de duas vozes. |
| Menu | Novo menu com perfis, alcances, ciclo e hora. Removidas as escolhas de renderizador; OpenGL é fixo, inclusive na Activity do fluxo Gradle opcional preservado. |
| Inventário | Painel de equipamentos com ícones próprios, dados completos, organização dos seis atalhos e persistência automática. |
| HUD | Modos oculto/discreto/completo, editor de todos os controles/ícones/painéis registrados, arraste, redimensionamento, opacidade e visibilidade individual. Lista recupera itens ocultos; painel pode mudar de lado. |
| Armas | Modelos chanfrados e detalhados, posições/apoios/IK corrigidos e proteção de torso/cabeça em poses extremas. Revisão geométrica da linha de mira e disparos junto a paredes finas. |
| Android | Correção anterior de SDK preservada: sem imposição de alvo ou Gradle; ícone oficial mantido. Versão 0.0.8/code14 nos presets fornecidos. |

## Polimento encontrado na revisão

- Contador discreto de zumbis agora tem altura real para desenhar o texto, sem painel vazio.
- Controles personalizados mantêm o tamanho lógico ao mudar a resolução; o toque segue o desenho.
- Apoios da alça da arma pesada foram separados para liberar a linha de mira em primeira pessoa.
- Tab não abre inventário por baixo do editor; perda de foco cancela arrastes.
- Voltar fecha primeiro o overlay ativo; o estado anterior de pausa é restaurado.
- Entrada da varanda mais alta recebeu patamar para impedir que o personagem prendesse na borda.
- Olhos→cano detecta parede fina já ultrapassada pelo modelo da arma, antes de criar o impacto.

## Desempenho e limites

Grama usa até 289 chunks reutilizados, quatro atualizações por tick e LOD distante. O maior orçamento testado fica abaixo de 12.000 tufos, mesmo no Épico a 128 m. A floresta inteira compartilha lotes e um pool de 32 colisores próximos. Sombras de água/partículas permanecem poupadas; há apenas um mapa de sombra solar ou lunar ativo por vez.

Validado em Linux com **Godot 4.6.3**, testes headless/áudio dummy e revisão gráfica em **OpenGL Compatibility/Mesa llvmpipe**. As capturas são renderização por software, não benchmark de GPU de celular. Não foi compilado/instalado APK em aparelho, nem avaliado volume real dos sons ou desempenho/bateria no Android. Use Alto/Épico conforme a capacidade do aparelho.

As partidas LAN/IP-VPN exigem a mesma revisão 0.0.8. O backend incluído foi atualizado; nenhuma hospedagem externa foi publicada nesta tarefa.

## Validação

**54/54 scripts Godot aprovados**, com resultados em `RESULTADOS_0.0.8.json`. Destaques: integração 0.0.8 40/40, editor do HUD 59/59, paisagem 162/162, casas 45/45 e construções 122/122, modelos 145/145, poses/miras 12.138/12.138 e cobertura 8/8. Também houve auditoria independente de 892 verificações de física e 3.744 transições/ataques das armas. A suíte cobre os testes anteriores ainda aplicáveis e as novas integrações, edição real do HUD, seis alcances de grama, nove entradas de casas, ciclo, materiais e poses das armas.

Aprovados também 22 testes do backend, 4 testes de casas no servidor, 5 testes do fluxo Android legado, 7 testes do inspetor APK, teste de áudio das armas e os testes de política/exportação Android. PCK completo exportado e conferido com o jogo iniciado fora da pasta de fontes. O teste nativo de `--export-debug` compara o bloqueio de SDK/Gradle antes/depois com fixtures temporários de validação: não gera um APK utilizável e não substitui a compilação no editor do aparelho.

## Prévias

Capturas reais do projeto: [dia](previas/casas-dia.png), [noite](previas/casas-noite.png), [HUD](previas/hud.png), [inventário](previas/inventario.png) e [editor do HUD](previas/editor-hud.png).
