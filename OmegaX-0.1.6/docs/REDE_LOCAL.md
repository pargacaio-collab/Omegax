# Rede local — Omega X 0.0.7

A aba inicial do multiplayer é **Rede local**. Um aparelho hospeda e os outros encontram sua sala no mesmo Wi-Fi ou hotspot. Ela suporta **Exploração** e **Ondas de zumbis**, sem servidor externo, código de sala ou VPN. São até seis jogadores, contando o anfitrião.

## Criar e entrar

1. Todos usam APKs exportados desta mesma revisão **0.0.7**, preferencialmente com a mesma versão exata do Godot.
2. Conecte todos ao mesmo Wi-Fi/hotspot. No APK instalado, confira **Diagnóstico da rede/APK** se a criação falhar.
3. Abra **Multiplayer online** e escolha **Exploração** ou **Ondas de zumbis**.
4. Em um aparelho, toque **Criar servidor local** e mantenha o jogo aberto em primeiro plano.
5. Nos outros, aguarde a sala aparecer e toque **Entrar**. A lista mostra nome, endereço, ocupação e lotação. **Atualizar** solicita uma nova busca; a procura já é automática.

O menu usa os IPs das interfaces conectadas, sem trocar a rede ou ler SSID. Enquanto a aba está aberta, confere mudanças de IP a cada três segundos. A descoberta usa broadcast e respostas unicast; uma busca complementar na rede privada preferida é repetida com pausas. Uma sala é removida da lista quando deixa de responder.

O modo recebido do anfitrião prevalece para quem entra. Em ondas, o anfitrião também controla os zumbis, vida, sangue confirmado e progressão. Veja `ZUMBIS.md`.

## Se funcionava no editor e falha no APK

Um preset Android padrão novo pode ter sido exportado sem `INTERNET`, embora o editor tenha essa permissão. A 0.0.7 inclui uma proteção de exportação para aplicar permissões e configuração do serviço também a presets novos. **Reexporte e reinstale o APK da 0.0.7 com o complemento ativado.** O APK antigo não muda sozinho.

Abra **Diagnóstico da rede/APK** no lobby e confira o erro e a permissão. O guia de exportação e a ferramenta de inspeção do manifesto estão em `ANDROID.md`. O APK antigo do relato não foi recebido, portanto não foi possível confirmar seu conteúdo diretamente.

## Se a sala não aparecer

Confirme que o anfitrião abriu a partida, que todos estão na mesma revisão e que a rede permite comunicação entre aparelhos. Redes de convidados/AP isolation, firewalls e alguns hotspots bloqueiam descoberta ou UDP. A proteção de exportação não remove regras do roteador.

Se houver uma rota válida, a aba **IP / VPN** permite informar o IP do anfitrião e a porta mostrada no jogo. Ela é uma alternativa quando a descoberta é filtrada. Se o próprio tráfego entre os aparelhos estiver bloqueado, será necessário usar uma rede que o permita.

O anfitrião não pode fechar o aplicativo. Esta implementação não mantém um serviço Android de hospedagem em segundo plano nem migra o host para outro jogador.

## Portas e versões

A descoberta usa **UDP 7001**. O jogo tenta escolher uma porta livre em **7000** ou entre **7002 e 7010**, reservando 7001 para descoberta. A aba Rede local dispensa digitação desses valores.

LAN e IP/VPN usam protocolo **0.0.7**. Clientes 0.0.6 devem ser atualizados. O aplicativo usa versionName **0.0.7** e versionCode **13**. O serviço externo antigo preserva protocolo WebSocket 0.0.5, separado desta modalidade, e não fornece a horda cooperativa.

## Teste real

Em uma máquina com Godot e permissão para UDP, execute:

```sh
python3 tests/test_lan_integration.py
```

O teste usa processos Godot e rede reais, sem Render. Neste ambiente, a abertura de UDP é bloqueada: o código **77** significa **SKIP**, sem partida aprovada. Consulte `VALIDACAO.md`; o teste entre celulares ainda depende dos aparelhos e da rede.
