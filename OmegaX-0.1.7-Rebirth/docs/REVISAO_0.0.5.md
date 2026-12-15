# Revisão dos oito pedidos — Omega X PROTOTYPE 0.0.5

> Registro histórico da base anterior. Para esta entrega, veja [ATUALIZACAO_ATUAL.md](ATUALIZACAO_ATUAL.md); o ícone e os sons já foram substituídos.

| Pedido | Implementação e verificação |
| --- | --- |
| 1. Online automático | Aba Online com endereço automático; opção IP/VPN restaurada com host no celular e conexão ENet por IP. Cliente WebSocket TLS, salas privadas com seis caracteres e sala pública única, máximo seis. Servidor e protocolo incluídos. **Endereço Render configurado:** `wss://omega-x-online.onrender.com/play`. Verificação externa registrada em `VALIDACAO.md`. |
| 2. Arma nas duas câmeras | Empunhadura, mãos, inclinação e marcador real do cano. Profundidade normal corrige sobreposição das peças. Testes de transformações passaram; visual em GPU/Android precisa de conferência. |
| 3. Várias armas | Rifle, SMG, escopeta, sniper e metralhadora pesada com dano, cadência, carregador, alcance e recarga próprios. Troca preserva munição de cada arma. |
| 4. Mira fixa opcional | “Segurar Mira Automaticamente” salva a preferência. Ligada: toque alterna. Desligada: segurar. Funciona em primeira e terceira pessoa, com zoom próprio da sniper. |
| 5. Áudio | Dezoito WAVs originais, tiro/recarga/clique por arma. Tiro em −10 dB; recarga e clique mais baixos; passos preservados. PCM16 sem clipping. Sons próprios são locais. |
| 6. Efeitos de tiro | Clarão no cano, fumaça, faíscas, impactos e rastros. Pools fixos, materiais simples, sem luzes dinâmicas; sem processamento de efeitos ociosos. |
| 7. Melee | Faca com botão próprio/tecla E, animação, impacto, dano40, alcance2,25m e intervalo0,7s. Regras online autoritativas incluídas. No solo vazio, golpe e impactos funcionam; não foram acrescentados inimigos. |
| 8. Inventário | Seis slots mobile, seleção rápida, modo ORDENAR com setas e preferência persistida. Teclas1–6/roda do mouse. Estado equipado sincronizado no protocolo. |

A versão preserva pulo, terreno verde com grama, árvores, relevo, lagos, rio, sol, nuvens, sons de movimento, gráficos configuráveis, vida e respawn. A foto original permanece intacta em `icone_original/1000306306.jpg` e não foi aplicada automaticamente como ícone.

As regras de combate e o protocolo foram testados localmente. Multiplayer pela internet, desempenho no Galaxy A07 e exportação Android exigem respectivamente serviço publicado, aparelho real e SDK/templates. Consulte `VALIDACAO.md` para os testes executados e `MULTIPLAYER.md` para a infraestrutura.


Revisão IP/VPN: host no próprio aparelho, endereço/porta persistidos, até seis jogadores, protocolo 0.0.5 mantido e Android versionCode 11. Botão Verificar servidor público adicionado. O resultado da consulta externa permanece indeterminado; veja VALIDACAO.md e IP_VPN.md.
