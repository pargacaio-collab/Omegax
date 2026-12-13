# IP / VPN — Omega X 0.0.7

Esta aba conecta diretamente ao aparelho que hospeda, usando Godot ENet/UDP. Ela suporta Exploração e Ondas de zumbis, com até seis jogadores. Para a procura automática no mesmo Wi-Fi, use Rede local.

## Conectar os amigos

1. Todos usam APKs desta mesma revisão **0.0.7**, exportados com permissões de rede. Se apenas o editor funcionar, consulte `ANDROID.md` e reexporte o APK novo.
2. Conecte uma VPN que ofereça comunicação entre os aparelhos, como Tailscale ou ZeroTier, com as rotas/permissões necessárias. Uma VPN comercial que só troca o IP de navegação não cria necessariamente uma rede entre amigos.
3. Escolha **Exploração** ou **Ondas de zumbis** no lobby e abra **IP / VPN**.
4. O anfitrião deixa a porta **7000** e toca **Hospedar no celular**. Ele obtém seu IP no aplicativo da VPN e compartilha com os amigos. O campo IP não precisa ser preenchido para hospedar.
5. Os amigos informam o IP da VPN do anfitrião, usam a mesma porta e tocam **Entrar por IP**.

Aceita IPv4 e IPv6. Não coloque prefixos `http://`/`ws://` nem a porta no campo IP; há um campo separado para a porta UDP, de 1 a 65535. A configuração válida mais recente é salva no aparelho. O modo recebido do anfitrião prevalece na entrada.

## Regras e saída

O host valida ações, munição, colisões, vida e respawn. Em ondas ele também controla toda a horda; os clientes recebem posições e eventos. Casas, telhados e outras coberturas fazem parte do mundo desta revisão. Ao sair um convidado, a vaga é liberada; ao sair o anfitrião, a sala termina.

Mantenha o jogo em primeiro plano no aparelho que hospeda. O projeto não instala um serviço Android para continuar hospedando depois que o jogo é fechado ou suspenso.

## Diagnóstico

Se não conectar, confira IP da VPN, mesma porta UDP, mesma revisão do jogo e comunicação permitida entre os membros. Rotas excluindo o jogo, bloqueio de UDP ou isolamento entre clientes impedem a conexão. O Render não participa deste modo.

No próprio APK, abra **Diagnóstico da rede/APK**. Permissão `INTERNET` ausente exige exportar e reinstalar; apenas ligar o Wi-Fi não altera o manifesto. Detalhes em `ANDROID.md`.

A execução real de rede não foi comprovada neste ambiente: UDP é bloqueado. Os testes de regras e mensagens simuladas ficam separados desse resultado em `VALIDACAO.md`.
