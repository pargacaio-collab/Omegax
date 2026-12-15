# Exportar e verificar o APK — Omega X 0.1.1

Esta revisão usa **versionName 0.1.1 e versionCode 17**. Importe a pasta inteira do projeto, incluindo `addons/`, e exporte um APK novo. Um APK antigo já instalado não recebe as alterações apenas porque o projeto foi atualizado no editor. O jogo usa OpenGL ES 3 (`gl_compatibility`), sem escolha de renderizador nos menus.

## Por que o editor pode conectar e o APK não

O editor Android do Godot declara `android.permission.INTERNET` em seu próprio manifesto. Os presets Android novos do exportador começam com permissões desmarcadas. Eles não herdam automaticamente a configuração dos presets **Omega X** fornecidos com o projeto.

Sem `INTERNET` no manifesto do aplicativo instalado, o Android pode bloquear tanto Internet quanto sockets locais: criar sala, conectar por IP/VPN e procurar servidores LAN podem falhar. O relato de uso do preset padrão é consistente com essa causa. **Não foi recebido o APK antigo para confirmar seu manifesto**, portanto a causa específica do aparelho não foi inspecionada diretamente.

O arquivo `network/service.cfg` é outra diferença de exportação: ele não é um recurso importado e um preset novo pode esquecer sua inclusão. Isso afeta o endereço do serviço WebSocket. A proteção da 0.0.7 também o acrescenta ao pacote exportado.

Fontes oficiais: [manifesto do editor Android](https://github.com/godotengine/godot/blob/master/platform/android/java/editor/src/main/AndroidManifest.xml), [exportador Android](https://github.com/godotengine/godot/blob/master/platform/android/export/export_plugin.cpp) e [exportação Android no manual](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html).

## Exportar novamente

1. Abra o **`project.godot` da 0.1.1** e aguarde a importação dos recursos.
2. Em **Projeto → Configurações do projeto → Plugins**, confirme **Omega X Android Network Export** ativado. O complemento é interno ao projeto, sem serviço externo ou AAR.
3. Use **Projeto → Exportar → Adicionar → Android**, com **Usar Compilador Gradle** desligado e **SDK Alvo vazio/padrão**, como no fluxo padrão do editor. Os presets fornecidos continuam disponíveis; o template Gradle personalizado é opcional.
4. Confira os templates da mesma versão exata do editor. Se você usa Godot 4.7.2, use os templates 4.7.2. No computador, configure o JDK/SDK exigido por essa versão. No editor Android, siga o fluxo de exportação suportado por ele; se já exportava APKs, mantenha seus templates compatíveis.
5. Resolva os avisos de assinatura e ferramentas do editor, exporte e instale o **APK novo**.
6. Abra pelo ícone instalado e confirme **0.1.1** no menu. Teste primeiro com dois aparelhos no mesmo Wi-Fi/hotspot e a mesma revisão.

Para atualizar uma instalação existente, mantenha o identificador do pacote e a mesma chave de assinatura. O versionCode 17 diferencia esta revisão. Se o Android exigir desinstalar por incompatibilidade de assinatura, as preferências locais dessa instalação podem ser perdidas.

## O que a proteção aplica

`addons/omega_android_export/` registra um `EditorExportPlugin`. Nas versões recentes do Godot, ele sobrescreve as opções de rede de **qualquer preset Android**, inclusive um criado depois de importar o projeto:

| Opção | Valor aplicado |
| --- | --- |
| `permissions/internet` | `true` |
| `permissions/access_network_state` | `true` |
| `permissions/access_wifi_state` | `true` |
| `permissions/change_wifi_multicast_state` | `true` |

O complemento inclui `network/service.cfg` e a documentação de autoria do áudio mesmo sem filtro manual. Gradle, SDKs, assinatura e arquitetura continuam sendo os escolhidos no preset.

O teste do fluxo de exportação de recursos confirma as permissões e a preservação de Gradle/SDK tanto no Android padrão quanto em um preset Gradle com alvo personalizado. Esse teste **não compila nem instala um APK Android**. A correção do bloqueio de SDK está em [CORRECAO_EXPORTACAO_ANDROID.md](CORRECAO_EXPORTACAO_ANDROID.md).

A API de sobrescrita existe em engines recentes. Em **Godot 4.2**, use os presets fornecidos, já configurados, ou marque essas permissões no próprio preset. O complemento também oferece injeção de permissões no manifesto no fluxo Gradle compatível. Não presuma que um template antigo satisfaz requisitos atuais de loja, SDK e páginas de memória de 16 KB.

## Target SDK e rede local em versões novas do Android

**Sem Gradle, deixe o campo SDK Alvo vazio/padrão:** o alvo vem do template Android. O complemento não impõe um SDK. Com Gradle, o alvo configurado é preservado. No Android 17/API 37, aplicativos que usam target 37 ou superior precisam da permissão de rede local e de autorização em runtime; aplicativos com target até 36 seguem o comportamento compatível por `INTERNET`. Veja [a documentação Android sobre permissão de rede local](https://developer.android.com/privacy-and-security/local-network-permission).

O guard de runtime tenta consultar SDK, target e permissões efetivas por meio da ponte Android disponível em Godot recente. Ele só bloqueia antecipadamente quando detecta ausência confirmada de permissão; uma ponte indisponível é mostrada como verificação inconclusiva. Também pode manter um lock Wi-Fi durante a descoberta para reduzir filtragem de pacotes, liberando-o ao sair.

`INTERNET` é uma permissão normal: não espere necessariamente uma janela de autorização ao abrir o APK nem um interruptor com esse nome nas configurações do celular. Ela precisa estar declarada no manifesto exportado.

## Diagnóstico no próprio APK

Abra **Multiplayer online → Diagnóstico da rede/APK**. O relatório informa, quando disponíveis:

- versão do Godot e se está no editor ou no aplicativo exportado;
- versão Android/SDK e target SDK;
- permissão `INTERNET` presente, ausente ou não verificada;
- último erro de rede, com número.

Se `INTERNET` aparecer **AUSENTE**, reexporte e reinstale o APK com o complemento ativo/preset correto. Ligar o Wi-Fi não altera um manifesto que foi exportado sem essa permissão. Depois de uma correção de exportação, teste novamente o APK instalado, sem manter uma partida do editor como substituto desse teste.

## Inspecionar o APK real no computador

O utilitário lê o manifesto Android binário e os recursos empacotados, sem inferir permissões a partir do preset:

```sh
python3 tools/inspect_android_apk.py caminho/do/omega-x.apk
python3 tools/inspect_android_apk.py caminho/do/omega-x.apk --json
```

Ele verifica `INTERNET`, target SDK e os recursos de rede. Um manifesto correto ainda não comprova conectividade entre aparelhos. O utilitário não recebe chaves de assinatura nem envia o APK a serviços externos.

## Inicialização Android personalizada — opcional

O APK comum já abre diretamente o menu do jogo em OpenGL ES 3. O preset legado **Omega X Seletor (Gradle)** e o patcher foram preservados para projetos que usam o template personalizado. Na 0.0.8, essa Activity também abre automaticamente o jogo em OpenGL, sem tela de seleção nem opção Vulkan. O nome do preset foi mantido para preservar as configurações existentes.

Se já usa esse fluxo opcional:

1. Instale o Android Build Template da mesma versão do editor em `android/build`.
2. Na raiz do projeto, execute `python3 tools/configure_android_launcher.py`.
3. Exporte pelo preset Gradle do seletor e abra pelo ícone instalado.

O patcher preserva o ciclo de vida de `GodotApp`, atualiza a Activity de entrada e passa OpenGL ao processo do jogo. Reaplique-o se havia instalado a versão anterior da tela nativa ou se reinstalou o template. As antigas preferências de qualidade e distância são usadas apenas na primeira migração, quando ainda não há configurações gráficas salvas pelo jogo; depois valem as opções do menu.

Os testes de fontes/manifest não equivalem à compilação Gradle ou ao teste real de GPU. Consulte [android_launcher/README.md](../android_launcher/README.md). Esse fluxo não é necessário para a exportação Android padrão nem para a correção de rede.

## Assinatura, distribuição e teste no aparelho

Use ARM64 para os presets fornecidos. Instale SDK/JDK e templates conforme o editor e confira as políticas de target API da loja antes de publicar. A assinatura release e suas credenciais são privadas; não envie `.godot/`, keystores ou arquivos de credenciais no ZIP compartilhado.

No computador, após exportar o preset de debug:

```sh
adb devices
adb install -r builds/omega-x-debug.apk
```

Teste início pelo ícone, duas redes/aparelhos, criação de sala, lotação, cancelamento, saída do anfitrião e retorno do app após perder foco. Na LAN/IP-VPN, o anfitrião precisa manter o jogo em primeiro plano. Redes com isolamento entre clientes podem bloquear comunicação mesmo com as permissões corretas.

Não houve compilação APK/AAB, partida Android física, medição de FPS/RAM no Galaxy A07, escuta física dos sons ou revisão de GPU nesta execução. Os presets e os testes locais não substituem essas verificações. O relato e os limites estão em `VALIDACAO.md`.

O logo roxo com X está aplicado como ícone oficial em `art/icon.png`, no projeto e nos três presets Android. O original está em `icone_original/1000310094.jpg`, fora do aplicativo. Exporte e instale um novo APK para atualizar o ícone no aparelho.
