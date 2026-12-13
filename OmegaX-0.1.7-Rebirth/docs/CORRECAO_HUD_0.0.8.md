# Correção de arraste e visibilidade do HUD — 0.0.8

## Como usar

1. Abra **EDITAR HUD**. O painel de opções começa fechado, deixando os botões livres para arrastar.
2. Toque e arraste o próprio elemento para movê-lo. Use seu canto amarelo para redimensionar.
3. Para recuperar um elemento vermelho, toque nele e marque **Mostrar item** na barra. Isso recupera também elementos com opacidade zero ou informações configuradas como ocultas.
4. **Opções** abre a lista completa de elementos e os ajustes de posição, tamanho e opacidade. A lista permite selecionar itens ocultos ou sobrepostos. Toque em **Arrastar botões** para fechar o painel e voltar à movimentação livre.
5. **Mover barra** alterna sua posição, liberando qualquer elemento que esteja debaixo dela. O painel também pode ser movido para o outro lado.
6. Toque em **Salvar e sair**. As preferências anteriores continuam no mesmo arquivo; não é necessário apagar os dados do jogo.

No painel, **INFORMAÇÕES NA TELA** permite mostrar vida, arma/munição, zumbis/ondas e sala/jogadores, inclusive no modo solo e com contador de zumbis zero. As informações de arma e zumbis também têm modos Ocultas, Discretas e Completas. A opção **Mostrar item** funciona para todos os elementos registrados, incluindo Modo de uma mão e Dica da câmera, antes ocultos por padrão.

Vermelho indica um elemento desativado por visibilidade, opacidade zero ou modo oculto. Selecionado, o contorno fica amarelo e a barra informa se ele está oculto. Avisos de morte, acerto e dano, além de Sair da sala, continuam aparecendo durante suas situações correspondentes quando habilitados.

## Causas corrigidas

- O painel cobria o joystick e recebia o gesto destinado ao botão. Agora ele só aparece ao abrir Opções.
- Selecionar o efeito de dano, que ocupa a tela inteira, impedia escolher outros elementos. A seleção agora procura a menor área sob o toque; o canto de redimensionamento dos botões permanece funcional.
- O arraste mantém o mesmo dedo ao cruzar a barra ou o painel. Outro dedo não troca o elemento nem aciona opções durante o gesto.
- A barra oferece Mostrar item diretamente, sem precisar procurar a opção no painel rolável.
- A rolagem vertical do painel cancela cliques; o ajuste horizontal dos sliders continua funcionando. Mouse e toque nativo são tratados sem depender de emulação global.

A alteração de código desta entrega está restrita a `scripts/hud_editor.gd`. Mapa, gráficos, armas, sons, rede, versão e configuração de exportação Android são idênticos ao ZIP anterior `Omega-X-0.0.8-HUD-Corrigido.zip`.

## Validação

Godot 4.6.3: dez scripts, **468 verificações aprovadas**, sem erros. O novo teste tem 49 verificações e reproduz os conflitos de arraste, seleção e visibilidade; o teste de toque anterior mantém 41/41 e o de personalização 59/59. Os eventos entram pelo viewport como ScreenTouch/ScreenDrag e mouse, com emulação desligada. Há cobertura de 1280×720 e 960×540, salvamento, recuperação de informações e estados contextuais.

Revisão visual em OpenGL Compatibility concluída, incluindo o painel aberto na tela menor. As imagens estão em `docs/previas/hud-arraste-livre.png` e `docs/previas/hud-opcoes-tela-menor.png`. Não foi compilado ou testado um APK em aparelho Android nesta correção.
