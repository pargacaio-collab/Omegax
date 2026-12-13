# Inicialização Android OpenGL — 0.0.8

A 0.0.8 usa **OpenGL ES 3 (`gl_compatibility`)**. A Activity nativa abre o jogo diretamente, sem tela intermediária nem escolha entre OpenGL e Vulkan. As opções de qualidade, distância e grama ficam no menu do jogo.

Os nomes legados `RendererSelectionActivity`, `plano_renderer`, `:plano_game` e **Omega X Seletor (Gradle)** foram preservados para manter compatibilidade com os templates e presets existentes. A Activity atualiza a preferência do renderizador para OpenGL em cada abertura. As antigas preferências de economia e distância são enviadas ao jogo para migração somente quando ainda não existe `user://graphics.cfg`; as configurações salvas no menu têm prioridade nas aberturas seguintes.

O jogo continua em um processo separado. Ao abrir pelo ícone, a Activity encerra apenas um processo anterior `:plano_game` do mesmo aplicativo e encaminha a execução para `GodotApp`. Nenhum outro aplicativo é encerrado.

**A exportação padrão não precisa deste patcher:** use **Projeto → Exportar → Adicionar → Android**, com Gradle desligado e SDK Alvo vazio/padrão. Veja [docs/ANDROID.md](../docs/ANDROID.md). As instruções abaixo se aplicam somente ao template Gradle opcional.

## Preparação da exportação

1. Instale os templates da mesma versão do editor.
2. Use **Project → Install Android Build Template**.
3. Na pasta do projeto, execute:

   ```sh
   python3 tools/configure_android_launcher.py
   ```

4. Exporte com o preset opcional **Omega X Seletor (Gradle)**. Resolva os requisitos de SDK, JDK, assinatura e templates no editor.
5. Abra o APK pelo ícone e confirme que chega diretamente ao menu da 0.0.8 em OpenGL. Teste também fechar e reabrir o aplicativo.

O script preserva o `GodotApp.java` original e seus métodos de ciclo de vida, acrescentando somente `getCommandLine()`. Ele adiciona ou atualiza a Activity de entrada e move o filtro de abertura para ela. Os caminhos antigos e novos dos templates Godot 4.2 e 4.6 são reconhecidos. O script é idempotente e cria arquivos `*.plano-launcher.bak` antes da primeira edição. Execute-o novamente para substituir a antiga tela de seleção ou depois de reinstalar o template.

Esse fluxo não precisa de plugin, AAR externo ou conta. O multiplayer do jogo usa a permissão INTERNET, já habilitada nos presets. O patcher não altera o SDK Alvo, a assinatura nem os presets. A imagem original enviada pelo usuário fica separada e o patcher não a modifica.

## Verificação

```sh
python3 android_launcher/test_patcher.py
python3 tests/test_android_export_policy.py
python3 tests/test_android_standard_export.py
```

Os testes verificam o patch de fontes/manifests, a idempotência, o ciclo de vida preservado e a ausência de uma tela nativa de seleção. Os testes de exportação usam projetos temporários para conferir permissões e a validação de SDK/Gradle. Nenhum deles produz um APK utilizável; o APK nativo ainda exige compilação com Android SDK e teste no aparelho.

Referências oficiais usadas para conferir o ponto de extensão: [GodotHost 4.2](https://github.com/godotengine/godot/blob/4.2/platform/android/java/lib/src/org/godotengine/godot/GodotHost.java), [GodotActivity 4.6](https://github.com/godotengine/godot/blob/4.6/platform/android/java/lib/src/main/java/org/godotengine/godot/GodotActivity.kt), [GodotApp 4.6](https://github.com/godotengine/godot/blob/4.6/platform/android/java/app/src/main/java/com/godot/game/GodotApp.java).
