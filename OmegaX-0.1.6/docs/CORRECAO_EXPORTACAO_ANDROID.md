# Correção da exportação Android padrão

O erro da captura recebida é: **“SDK Alvo só pode ser substituído quando Usar
Compilador Gradle está ativado”**. A regra automática de SDK 36 do complemento
`Omega X Android Network Export` também era aplicada aos presets sem Gradle.

## Comparação com o ZIP original

Na primeira entrega, `export_rules.gd` permaneceu idêntico ao original: a regra
de SDK 36 já estava nele. Em `export_policy.gd` foram acrescentados apenas os
créditos dos novos sons. Em `export_presets.cfg` mudaram apenas o novo ícone e
a inclusão desses créditos; em `project.godot`, apenas o ícone.

Na primeira entrega também foram acrescentados rolagem do menu para acomodar
as opções de grama, créditos dos sons, testes e documentação.

O teste de PCK anterior não verificava esse bloqueio na configuração Android.
Ele não comprovava que o botão Exportar Projeto estaria habilitado no editor.

## Correção atual

- Removida a imposição de SDK alvo do complemento. As permissões de rede e a
  inclusão do serviço/créditos são mantidas.
- Nos dois presets fornecidos sem Gradle, SDK Alvo ficou vazio, usando o
  template. O preset opcional do seletor Gradle mantém sua configuração.
- O usuário pode adicionar o **Android padrão**, mantendo **Usar Compilador
  Gradle desligado**. Nenhuma troca de renderizador, assinatura ou arquitetura
  é exigida por esta correção.
- Os arquivos de jogabilidade são idênticos aos da primeira entrega atualizada:
  não foram modificados novamente para corrigir a exportação.

## Abrir esta entrega

Extraia a nova pasta e importe seu `project.godot`. Se estiver substituindo os
arquivos do projeto já aberto, feche e reabra o editor para recarregar o
complemento. Adicione Android normalmente e use os templates da mesma versão
do editor, como antes. SDK Alvo deve permanecer vazio/padrão quando Gradle
estiver desligado.

Testes aprovados em Godot 4.6.3:

- Regras/diagnóstico de rede: 18/18 verificações.
- Exportação de PCK: Android padrão e Gradle com SDK personalizado preservados,
  permissões de rede e serviço/créditos incluídos.
- `tests/test_android_standard_export.py`: 1/1, reproduzindo a mensagem exata
  pela validação nativa de `--export-debug` antes e removendo-a depois. O teste
  usa placeholders temporários de SDK/templates apenas para chegar à validação;
  não produz um APK utilizável.

Não foi compilado nem instalado um APK no celular neste ambiente.
