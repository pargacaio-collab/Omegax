# Interface Alpha 0.1.2

O lobby oferece Battle Royale solo com 25 bots e dificuldade Fácil, Normal ou Difícil. A tela de salas oferece capacidade e bots adicionais configuráveis antes da conexão. A seleção manual de horário continua sujeita às regras existentes: somente Zumbi offline.

## Morte e resultados

A causa reproduzida do painel de morte foi o cálculo do tamanho mínimo do texto antes de receber uma largura válida. O `Container` expandia até aproximadamente 1.900 pixels de altura e mantinha esse tamanho mesmo depois da quebra de linhas. A correção define a largura antes da quebra e refaz a centralização após as mudanças do tamanho mínimo. O botão `RENASCER` tem altura mínima de 52 pixels; a contagem regressiva aparece no texto separado. A permissão vem do estado da partida. Battle Royale não oferece renascimento.

`MatchUI.show_match_result(result)` apresenta os resultados validados. A interface não concede XP. Lê XP e níveis anteriores/novos do recibo salvo, mostra estatísticas e dispara os sinais `lobby_requested` e `replay_requested`. Em salas, jogar novamente exige autorização explícita no resultado. Morte e resultado fecham sobreposições concorrentes e bloqueiam controles de combate. Fechar uma pausa offline restaura a interface de morte mesmo quando o contador de renascimento já chegou a zero e não existem novos eventos de vida.

VICTORY X possui animação de entrada, fundo roxo com shader original de raios analíticos, 18 partículas 2D e som original gerado por `tools/generate_match_audio_012.py`. Não utiliza gravações de terceiros.

## Verificações

- `tests/ui_results_012_test.gd`: **112/112** verificações aprovadas no projeto integrado 0.1.2, Godot 4.6.3 headless.
- Geometria real dos controles em 1280×720, 960×540 e 960×720; quatro modos; permissão de renascimento; legenda intacta; estado de controles; ações por toque; bloqueio de replay online; ausência de concessão de XP na interface.
- Capturas OpenGL da cena real `main.tscn` com a interface nova em cópia isolada da base 0.1.1, sem depender das alterações concorrentes de simulação. 960×540 inclui margem de notch. Dados da tela VICTORY X nessas capturas são uma fixture visual, sem conceder XP.
- Capturas: `previas/death-012-960.png`, `previas/death-012-1280.png`, `previas/victory-012-960.png`, `previas/victory-012-1280.png`.

Os testes da simulação integrada, resultados autoritativos, rede e recompensas pertencem aos respectivos módulos. Não foi medido FPS em um Galaxy A07 físico.

## Capturas integradas da versão final

`tools/capture_main_ui_012.gd` também executou a cena `main.tscn` real da 0.1.2: nave com 26 participantes, salto e direção por comandos válidos, abertura automática do planador e pouso confirmado no terreno. Capturas `previas/main-br-ship-012.png`, `previas/main-br-glider-012.png` e `previas/main-br-landed-012.png` preservam minimapa, bússola e barras nas mesmas posições.

`previas/main-victory-012.png` usa uma fixture explícita de eliminações na autoridade, acionando a condição de último sobrevivente, cálculo real de XP, recibo persistido e interface final; não representa uma partida vencida manualmente. `previas/main-explore-death-012.png` reproduz dano real e morte no modo Exploração.
