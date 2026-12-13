# Omega X — ALPHA 0.1.6 · Hotfix 4

Hotfix 4: chat de partida habilitado em todos os modos online, inclusive Exploração e Zumbi; antes dependia incorretamente da condição do feed competitivo. Painel de mensagens centralizado, acima dos controles e com prioridade de toque. Feed de eliminações reposicionado abaixo dos botões CHAT/EQUIPE, respeitando o HUD salvo. A sobreposição não comprova a causa dos congelamentos; nenhuma correção de crash foi declarada neste hotfix. Protocolo 0.1.6-r2 e demais correções do Hotfix 3 preservados.

Projeto completo e editável em Godot 4.7.2 / GDScript, OpenGL Compatibility. Inclui os recursos e o backend. Abra `project.godot` e aguarde a importação. Mantidos a versão visível ALPHA 0.1.6, Android 0.1.6/código 36, os salvamentos e as alterações dos hotfixes anteriores.

- Botão EMOTES do ONLINE utiliza exatamente o mesmo construtor, estilos, dimensão mínima 150×38, alinhamento e fonte do botão do lobby normal.
- Toques continuam válidos ao deslizar dentro do mesmo botão. Contêineres sem conteúdo rolável deixam de cancelar toques como se fossem gestos de rolagem.
- Corrigida a chave do ícone padrão de exportação Android para `launcher_icons/main_192x192`, inclusive em presets Android novos. O arquivo `export_policy.gd` fornecido pelo proprietário foi preservado; permissões de rede permanecem.
- ENet e backend WebSocket aguardam a confirmação individual do carregamento dos participantes antes de iniciar a simulação. A nave, bots, relógio e combate não avançam durante a espera. Desconexão ou falha nessa etapa cancela a partida sem vitória, eliminações ou XP.
- Carregamento possui prazo de 180 segundos; a inicialização gráfica confirma dois quadros com espera limitada de 30 segundos, evitando a espera infinita por um sinal de renderização. A tolerância ENet foi ampliada para evitar desconectar um aparelho em uma pausa longa de carregamento.

## Usar em dois aparelhos

Exporte e instale o Hotfix 3 nos dois aparelhos. O protocolo interno passou a **0.1.6-r2** em cliente, host, descoberta LAN e backend para impedir misturar versões que não confirmam o carregamento. LAN e IP/VPN continuam independentes de contas e do Render. O backend incluído não foi publicado remotamente; servidor externo permanece sujeito à confirmação real de disponibilidade e compatibilidade.

Efeitos visuais e áudio já são renderizados por cada cliente. O host mantém a autoridade sobre bots, dano, inventários e resultados; esses estados não foram transferidos para clientes. Não foi comprovado que o congelamento durante combate tenha essa causa.

## Verificação e limites

Teste direcionado com dois processos ENet reais: início conjunto de dois humanos e 25 bots após confirmação, atraso simulado do convidado e cancelamento sem vitória quando ele desconecta carregando. Verificados logicamente igualdade do botão e eventos de toque com movimento de 48 unidades em viewport 1600×1000, sem aparelho físico. Três testes específicos do backend passaram para confirmação, desconexão e prazo de carregamento. Não houve novas imagens nem repetição da suíte geral.

Não houve acesso físico ao tablet fotografado ou ao Galaxy A07, nem teste de instalação do APK. A foto não permite determinar modelo, Android ou GPU. Compatibilidade física, o ícone do APK exportado e a causa restante dos congelamentos precisam de validação no aparelho; não foram declarados resolvidos nem foi garantido FPS. A correção do ícone exige exportar um novo APK. A suíte histórica permanece incluída, mas não foi integralmente adaptada ou repetida para o protocolo r2; os testes novos documentam a barreira de carregamento. Documentos antigos em `docs/` são históricos.
