# OMEGA X — ALPHA 0.1.4

Atualização aplicada sobre a 0.1.3 existente. Godot 4 / GDScript, renderizador Compatibility. Android: versão 0.1.4, código 25. Abra `project.godot`; não é um APK.

## Alterações integradas

- **Espectador:** segue a cadeia real de eliminadores mesmo quando há várias mortes durante a transição; protege contra ciclos, pacotes atrasados e alvos ambientais/inválidos. Exibe nome, vida, escudo, arma e eliminações, preservando órbita e ouvinte do alvo.
- **IA:** continua procurando munição compatível, consumíveis e melhorias depois de obter uma arma. Compara raridade, troca itens em mochila cheia, usa recursos finitos, reage a sons sem rastrear inimigos ocultos, mantém cobertura e prioriza a tempestade. Quatro perfis: agressivo, defensivo, explorador e longa distância, além das dificuldades existentes. Navegação AStar3D nativa, portas e colisões reais preservadas. A malha de caminhos passa a ser construída depois que a física registra as paredes; arestas seguem o piso e validam colisões, corrigindo os dois travamentos reproduzidos em casas.
- **Voo:** o corpo físico deixa de ser reposicionado pela apresentação a cada frame. Salto manual e automático usam a posição atual da nave; confirmação de pouso não encerra a queda antes do contato físico local. Estados locais explícitos, abertura/recolhimento e inclinação visual do planador, incluindo réplicas.
- **Modelos originais:** nova nave com fuselagem afilada, painéis, asas e motores de aros rebaixados; PLANADOR GRAVITACIONAL OMEGA com quatro segmentos articulados e núcleo violeta. Dois materiais compartilhados; 2.896 triângulos na nave e 2.012 no planador.
- **Áudio:** 49 novos WAVs de síntese original, com gerador e hashes em `audio/omega_014/ORIGINAL.json`, combinados aos sons anteriores. Integra passos por superfície, deslizamento, equipamento, impactos, vento de queda/planagem, nave, abertura/recolhimento, coleta, consumíveis, interface, XP e resultados. Pools limitados, áudio posicional, atenuação, deduplicação e respeito ao volume de efeitos. O espectador usa o ouvinte do personagem observado.

## Verificação

- Renderização real da nave e do planador com as cinco skins em Godot 4.6.3 / Mesa Compatibility.
- Cena real de salto, queda, planagem e pouso: 10/10 verificações; passo máximo observado de aproximadamente 0,35 m, sem retorno ao voo após pousar. Estados e propriedade física: 13/13.
- Partida acelerada real de 26 participantes: terminou com um sobrevivente em 309,7 segundos simulados; 41 baús abertos (9 internos), 135 coletas, 359 disparos e 24 eliminações por combate. Sem eliminações artificiais injetadas. Esse ensaio verifica a autoridade dos bots; o humano passivo não representa um jogador físico em tempo real.
- Trocas reais de cena pelos botões de resultado/espectador: 14/14. ENet com anfitrião e dois clientes reais: 40/40.
- Testes específicos de cadeia de espectador: 20/20; áudio e interface: 16/16; regressões de espectador/órbita: 46/46.

- IA nativa: 28/28 verificações de inventário, consumo, combate, percepção e prioridades, além de 6/6 nos dois travamentos em casas e 22/22 na navegação existente. Áudio: serviço 127/127, movimento 20/20, modelo de armas 145/145 e arquivos PCM conferidos.
- Backend: suíte de 133 testes aprovada, incluindo 32 conexões WebSocket reais em PVP; depois do ajuste de navegação, 19 testes focados também passaram, incluindo as duas posições problemáticas da partida.

## Preservação e limites

Mapa, terreno, cinco modelos de personagens, modos, inventário, raridades, armas, perfil e caminhos de salvamento anteriores permanecem. Nenhum sistema foi recriado do zero. O backend incluído precisa ser atualizado junto dos clientes; esta entrega não publica um servidor externo.

Não foram feitos builds nem testes em aparelhos Android/iOS, medições de FPS mobile ou avaliação acústica em alto-falantes de celulares. Os novos efeitos são síntese original; gravações profissionais externas não foram incorporadas. Portas interativas e outros mecanismos ausentes no projeto não foram inventados apenas para acionar sons.

Faça backup antes de aplicar o ZIP de atualização sobre a pasta que contém o `project.godot` da **0.1.3**. O ZIP completo pode ser extraído em uma pasta nova. Preserve pacote e assinatura ao exportar para manter dados da instalação.
