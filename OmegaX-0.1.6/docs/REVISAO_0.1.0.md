# Revisão — Omega X 0.1.0

## Objetivo e limite da medição

Revisão de desempenho e jogabilidade sobre a 0.0.9, preservando o renderizador OpenGL Compatibility, os níveis gráficos e os efeitos. O aparelho informado é Samsung A07, 4 GB de RAM. Não houve medição nesse aparelho nem compilação/instalação de APK; 60+ FPS é a meta, não um resultado comprovado desta entrega.

As comparações de renderização usam a cena real, Godot 4.6.3, OpenGL Compatibility e Mesa llvmpipe no computador de desenvolvimento. Renderização por software não prevê FPS Android. Resolução, mapa, qualidade, horário e efeitos são iguais entre as versões comparadas; o limite de FPS só é removido pela ferramenta de medição.

## Causas identificadas e mudanças

- O minimapa da 0.0.9 desenhava centenas de árvores e objetos em primitivas separadas a cada atualização. O terreno e os objetos fixos agora ficam em uma textura compartilhada, construída incrementalmente com orçamento de CPU; somente jogadores e marcadores precisam de atualizações frequentes. Há limite de duas texturas em cache e o mapa fechado deixa de processar entradas/quadros.
- O lobby da 0.0.9 já era liberado ao entrar no jogo; não foi encontrado vazamento dele na partida. Nesta revisão, um único palco é compartilhado entre Jogar e Armário. Quando oculto, para de renderizar e animar; a prévia ativa atualiza a 30 Hz. Música e autorizações pendentes são encerradas ao sair.
- Martin passou de 65 para 19 superfícies, Tuneco de 62 para 19 e Mr. Shadow de 44 para 19, com um material compartilhado. Os modelos preservam os detalhes, acrescentam mãos articuladas e integram olhos/nariz à cabeça. As fontes Blender, retratos e o gerador estão incluídos. Dados em `MODELOS_0.1.0.json` e captura em `previas/perfis-personagens-010.png`.
- As armas deixam de recalcular limites de geometria e candidatos de empunhadura várias vezes por quadro. A pose só é refeita quando necessário; a mão de apoio acompanha a arma, o agachamento mantém os pés no chão e os cosméticos conservam a postura.
- As 12 partículas de cada efeito de materialização/eliminação agora usam MultiMesh. Nos dois pools da cena, isso elimina 132 nós de geometria, preservando os fragmentos. Sombras não são reativadas indevidamente em partículas ou números de dano.
- As cinco pistas de áudio de spawn/morte/reviver/marcar são geradas offline. O primeiro evento não sintetiza milhares de amostras durante o quadro. Números de dano e materiais dos efeitos são preparados atrás da tela de carregamento, com controles bloqueados, e o pool temporário é removido antes da partida.
- Configurações e perfil usam leituras em cache; mudanças reais atualizam iluminação/poses em vez de repetir o mesmo trabalho. As sombras do sol continuam dinâmicas; a atualização do mapa de iluminação do céu tem frequência limitada.

## Comparação da cena real

| Perfil/caso | Desenhos por quadro 0.0.9 → 0.1.0 | Redução |
| --- | ---: | ---: |
| Equilibrado, repouso | 1237 → 343 | 72,3% |
| Equilibrado, efeitos | 1294 → 334 | 74,2% |
| Ultra, repouso | 1761 → 767 | 56,4% |
| Ultra, efeitos | 1821 → 761 | 58,2% |

No llvmpipe, o tempo mediano de quadro Ultra permaneceu semelhante; essa redução de submissões não comprova recuperação de FPS no A07. A amostra é curta (12 quadros por caso) e não estabelece estabilidade térmica ou taxa de travamentos. O cache e a preparação acrescentaram aproximadamente 1–2 MiB no monitor de memória estática; não houve redução comprovada de RAM total.

Método, tempos, limites e demais dados em [PERFORMANCE_0.1.0.md](../tools/PERFORMANCE_0.1.0.md) e [benchmark_results_010.json](../tools/benchmark_results_010.json).

## Jogabilidade e interface

- Exploração e Sobrevivência: renascimento normal por botão, sem tela de espectador, chat de equipe ou kill feed. Em salas cooperativas, os convites, equipes, marcadores e reviver aliados continuam disponíveis. A quantidade de jogadores fica oculta no solo, inclusive com HUD antigo salvo.
- PVP em sala: chat ocultável, kill feed obrigatório e espectador preservados. A versão de rede é 0.1.0; atualize todos os clientes e o backend da partida juntos.
- Minimapa: posição ajustada, X vermelho destacado para fechar e botão MAPA para reabrir/ampliar. Coordenadas, escala e marcadores continuam derivados do terreno real.
- Emotes: botão próprio com inventário adquirido, troca livre e Parar. Saudação com braço/cotovelo/punho articulados, fim automático e restauração da arma. Em primeira pessoa, emotes mudam temporariamente para terceira pessoa e restauram a câmera ao parar.
- Armário: quatro abas de personagens, ferramentas, envelopes e emotes. Todas usam destaque de seleção, com os três personagens como itens normais do inventário. A prévia mostra a ferramenta e o envelope equipados.
- Ferramentas corpo a corpo voltam a aparecer após emotes. Empunhadura bilateral e agachamento verificados nas três skins.
- A parte inferior do céu usa cor coerente com o terreno e deixa de criar a faixa azul distante. Água, nuvens, sol e dia/noite foram mantidos.

## Sons e textos

Vozes de zumbis mais audíveis; spawn e morte têm volume/polifonia/distância limitados para não abafá-las. Sete passos de água/madeira foram substituídos por sínteses originais. Os disparos mantêm seus timbres, com fade de 5 ms no final para evitar cliques. Geradores e manifestação SHA-256 do foley estão incluídos.

A seção de créditos, frases promocionais e Emote Prévia saíram do menu. Criador, estúdio, versão e copyright permanecem. A documentação de autoria dos sons próprios fica em `audio/` e `AUDIO_CREDITS.md`. Não há gravações de áudio externas no pacote 0.1.0.

## Compatibilidade

Presets Android idênticos aos da 0.0.9, exceto `version/code=16` e `version/name=0.1.0`. O addon de exportação continua idêntico. Android padrão sem Gradle, SDK Alvo padrão e permissões de rede preservados. O teste nativo valida a ausência do antigo erro SDK/Gradle, sem produzir APK utilizável.

Nicks, preferências e inventário local são migrados. O serviço Google/contas não foi configurado pelo criador: a integração opcional e o modo local continuam disponíveis, sem simular login ou unicidade global. Veja `CONTAS_0.0.9.md`. A entrega não publica o backend em nenhum serviço externo.

## Verificação final

- **73/73 scripts Godot aprovados**, incluindo as cenas reais, toques/HUD, carregamento, modelos, armas, modos, rede e migração local; sem `ERROR` ou `SCRIPT ERROR` nos logs finais.
- **53/53 testes do backend**, incluindo WebSocket real com clientes locais.
- **27/27 verificações ENet**, com anfitrião e dois clientes em processos separados: emotes, chat, marcadores, queda, morte e reviver aliados.
- **10 testes Python** de sons originais/PCM e inspeção de APK, mais **duas verificações de exportação Android** (política e validação nativa padrão sem Gradle).
- Capturas OpenGL reais do lobby, das abas do armário/emotes e da partida revisadas em `previas/*-010.png`; nenhum erro de renderização. Após a transição: zero SubViewports, nenhum pool temporário e partida despausada.
- Importação final limpa. Os testes de áudio usam driver Dummy e validam sinais/volumes/PCM, sem avaliação auditiva no celular.

Resultados e logs finais em [validacao-010/resultados.json](validacao-010/resultados.json). Para executar um teste, use por exemplo `godot --headless --path . --script res://tests/gameplay_010_test.gd`. Os testes de servidor são executados com `npm test` dentro de `server_backend/` após instalar suas dependências; o teste de três clientes ENet usa `python3 tools/test_enet_009.py`.

As imagens/documentos com versões anteriores são históricos. A comparação do horizonte está em `previas/horizonte-009-antes.png` e `previas/horizonte-010-depois.png`.
