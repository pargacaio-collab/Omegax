# Multiplayer — Omega X 0.0.7

| Modalidade | Servidor | Modos desta revisão |
| --- | --- | --- |
| Rede local | Um dos aparelhos, encontrado automaticamente no mesmo Wi-Fi/hotspot | Exploração e Ondas de zumbis |
| IP / VPN | Um dos aparelhos, acessado por IP/porta | Exploração e Ondas de zumbis |
| Online externo | Serviço WebSocket publicado | Compatibilidade básica com o serviço legado; ondas de zumbis indisponíveis |

Use a mesma revisão **0.0.7** em todos os aparelhos LAN/IP-VPN. Há seis vagas, incluindo o anfitrião. Cada jogador mantém a própria câmera. O anfitrião executa as regras de vida, munição, dano, colisão e respawn; nas ondas ele simula os inimigos uma única vez e envia seus estados aos amigos. O fogo amigo é desativado apenas na horda.

O modo recebido do anfitrião prevalece para quem entra. Quando ele sai, a sala termina; não existe migração de host ou serviço Android em segundo plano. Veja `REDE_LOCAL.md`, `IP_VPN.md` e `ZUMBIS.md`.

## APK instalado

A 0.0.7 inclui o complemento **Omega X Android Network Export**, habilitado em `project.godot`, que aplica permissões e inclui `network/service.cfg` também ao criar presets Android novos em engines recentes. O editor tem seu próprio manifesto; a configuração de um preset não é herdada automaticamente por outro.

O relato de uso do Android padrão é consistente com um APK sem `INTERNET`, mas esse APK antigo não foi recebido para inspeção. Reexporte o projeto completo, instale o APK novo e use **Diagnóstico da rede/APK** para conferir o estado real. Os detalhes e o inspetor do manifesto estão em `ANDROID.md`.

## Serviço público legado

O endereço informado pelo mantenedor foi preservado:

```ini
[service]
url="wss://omega-x-online.onrender.com/play"
```

Identificador administrativo Render: `srv-dblskje417fc73beenp0`. Isso não é um código de sala. As salas privadas do serviço usam seis caracteres; a sala pública dispensa código e tem limite de seis.

A saúde em `/health` e o handshake desse serviço usam protocolo **0.0.5** por compatibilidade. A interface bloqueia sua seleção para **Ondas de zumbis** e orienta usar LAN/IP-VPN, pois o serviço antigo não executa a horda desta revisão.

O backend externo antigo também não conhece automaticamente as novas construções e suas colisões. Uma resposta HTTP correta não comprova que o mapa/combate 0.0.7 estejam completamente sincronizados nele. Esta entrega não anuncia compatibilidade integral da atualização com um serviço remoto que não foi atualizado.

O botão **Verificar servidor público** consulta a saúde pela rede do aparelho. O cliente possui tentativas iniciais limitadas a 90 segundos para tolerar o despertar de hospedagens gratuitas. Isso não transforma um plano suspenso em um servidor permanentemente ativo. A disponibilidade real desse endereço não foi confirmada neste ambiente.

## Código externo incluído

`server_backend/` contém o serviço Node/WebSocket de referência, sua receita de implantação e os dados de mapa anteriores. Ele não se torna um servidor cooperativo de zumbis apenas por estar no ZIP. Não use essa pasta como substituta do host ENet da opção Rede local.

Se mantiver esse serviço, use uma instância para que as conexões compartilhem as mesmas salas em memória. Reiniciar encerra as salas. Implantação, assinatura e credenciais de hospedagem são atividades separadas da exportação do jogo; não há tokens de hospedagem no cliente.

## Dados e tratamento de falhas

Posição/animação usam snapshots limitados; controles de munição e ações usam entrega confiável. Revisões de equipamento evitam ACK antigo de uma arma e gerações de respawn descartam ações da vida anterior. Zumbis têm sequência própria de snapshots e eventos confirmados de sangue/morte. Os sons de arma continuam locais.

Código/IP inválido, sala cheia, versões incompatíveis, saída e perda do anfitrião têm mensagens e limpeza de estado. Isso não elimina bloqueios do Android, roteador ou VPN: consulte o diagnóstico e o manifesto do APK quando houver falha.

O teste real `tests/test_lan_integration.py` exige UDP permitido; o código 77 significa **SKIP**, sem conexão comprovada. O teste externo `tests/test_online.py` requer o serviço Node e sua dependência `ws`. Os testes efetivamente executados e seus limites estão em `VALIDACAO.md`.
