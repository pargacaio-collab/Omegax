# Revisão dos pedidos — Omega X 0.0.7

> Registro histórico da base anterior. Para esta entrega, veja [ATUALIZACAO_ATUAL.md](ATUALIZACAO_ATUAL.md); o ícone e os sons já foram substituídos.

| Pedido | Implementação e alcance |
| --- | --- |
| Investigar editor conecta e APK falha | Confirmada a diferença entre manifesto do editor e permissões padrão de preset novo. O uso do Android padrão é consistente com `INTERNET` ausente; o APK antigo não foi recebido para comprovar seu conteúdo. |
| Corrigir a exportação | Complemento habilitado aplica permissões de rede, target SDK 36 e configuração do serviço também a presets novos em Godot recente. O engine aplicou a política em um teste real de exportação de recursos; não foi compilado/testado um APK em aparelho aqui. |
| Diagnóstico do aplicativo | Botão Diagnóstico da rede/APK, verificação runtime quando a ponte Android existe e utilitário para ler o manifesto binário do APK. |
| Zumbis pelo mapa | Inimigos verdes ambientais, próximos às construções, com IA, dano e vida. |
| Casas/cabanas abandonadas | Sete construções originais: três casas e quatro cabanas, distribuídas no centro, bosques e áreas isoladas; portas, pisos, rampas, paredes e telhados com colisão. |
| Modo de ondas offline | Botão Zumbis solo e seleção Ondas de zumbis; entrada gradual, progressão e intervalo entre ondas, até 18 inimigos simultâneos. |
| Sangue em acertos/mortes | Efeito vermelho estilizado e limitado, disparado por dano confirmado; morte com animação simples. |
| Zumbis cooperativos | Modo nas abas Rede local e IP/VPN, até seis jogadores, simulação do anfitrião e snapshots para os convidados. O serviço público antigo não fornece a horda. |

Os recursos anteriores de movimento, corrida rápida, agachar, duas perspectivas, armas e inventário foram preservados. A imagem original continua em `icone_original/1000306306.jpg`, sem modificação ou aplicação automática ao ícone.

O aplicativo precisa ser **reexportado e reinstalado** a partir da 0.0.7, com o complemento de exportação ativado. Todos os participantes LAN/IP-VPN devem atualizar juntos.

Regras e exportação de recursos testadas localmente não comprovam uma partida Android. UDP foi bloqueado neste ambiente; o código 77 do teste real significa SKIP. Os resultados completos estão em `VALIDACAO.md`.
