# Validação — Omega X PROTOTYPE 0.0.7

> Registro histórico da base anterior. Para esta entrega, veja [ATUALIZACAO_ATUAL.md](ATUALIZACAO_ATUAL.md); o ícone e os sons já foram substituídos.

Executado em Linux com Godot 4.6.3, renderer headless/dummy e Python3. O usuário informou exportação com Godot 4.7.2 e uso do Android padrão. O APK antigo e a versão Android do aparelho não foram fornecidos; portanto não foi inspecionado o manifesto daquele aplicativo instalado.

## Investigação editor versus APK

O código oficial do Godot mostra que o editor Android tem INTERNET no próprio manifesto e que presets Android novos começam com permissões desativadas. Os presets Omega fornecidos na 0.0.6 já tinham INTERNET, mas criar um preset padrão novo não herda esses valores. Isso explica o mecanismo compatível com editor abrindo sockets e APK exportado falhando ao criar/conectar uma sala; o estado exato do APK anterior continua sem confirmação.

A 0.0.7 inclui complemento de exportação habilitado em project.godot. Em Godot 4.4+ ele força INTERNET, ACCESS_NETWORK_STATE, ACCESS_WIFI_STATE, CHANGE_WIFI_MULTICAST_STATE e target SDK 36 para qualquer preset Android, além de incluir network/service.cfg. Em 4.2 use os presets fornecidos; a injeção de manifesto também cobre o fluxo Gradle. O target 36 evita a exigência nova de permissão local para aplicativos direcionados a API 37/Android 17. Isso é prevenção, não prova de que o usuário estivesse nesse Android.

**Teste real do exportador aprovado:** `python3 tests/test_android_export_policy.py` criou um preset Android novo com INTERNET=false, target 37 e sem include_filter. O callback nativo confirmou INTERNET=true e target 36; o PCK resultante contém service.cfg. Foi exportado um pacote de recursos; não foi compilado um APK.

Também foi exportado o PCK completo do jogo, iniciado fora da pasta de fontes e executado na cena principal. Session, rede direta, ZombieRules e ZombieWorld estão presentes/carregáveis; testes e a foto original ficam fora do pacote do aplicativo. Isso descarta perda desses scripts no fluxo verificado. Não comprova a instalação Android.

## Testes Godot

**44 scripts / 1923 verificações aprovadas.** Os testes afetados pelos últimos ajustes foram repetidos. Preferências isoladas por script.

| Script | Resultado |
| --- | --- |
| `ammo_server_test.gd` | 78/78 |
| `android_network_guard_test.gd` | 17/17 |
| `atmosphere_test.gd` | 16/16 |
| `audio_test.gd` | 20/20 |
| `camera_modes_test.gd` | 36/36 |
| `direct_peer_test.gd` | 62/62 |
| `direct_session_test.gd` | 62/62 |
| `direct_zombies_007_test.gd` | 24/24 |
| `features_004_test.gd` | 79/79 |
| `features_005_test.gd` | 73/73 |
| `features_006_test.gd` | 16/16 |
| `features_007_test.gd` | 31/31 |
| `grass_field_test.gd` | 27/27 |
| `hud_004_test.gd` | 19 verificações |
| `inventory_005_test.gd` | 61 verificações |
| `lan_discovery_test.gd` | 52/52 |
| `lan_lobby_006_test.gd` | 46/46 |
| `lan_session_006_test.gd` | 58/58 |
| `launcher_test.gd` | 40/40 |
| `locomotion_controls_006_test.gd` | 72/72 |
| `materials_test.gd` | 46/46 |
| `mobile_controls_test.gd` | 117 verificações |
| `movement_006_test.gd` | 32/32 |
| `network_movement_006_test.gd` | 12/12 |
| `online_world_test.gd` | 15/15 |
| `player_test.gd` | 19/19 |
| `remote_player_test.gd` | 32/32 |
| `room_registry_test.gd` | 30/30 |
| `session_005_test.gd` | 18/18 |
| `session_retry_test.gd` | 47/47 |
| `settlements_007_test.gd` | 68/68 |
| `terrain_test.gd` | 13/13 |
| `vpn_lobby_test.gd` | 56/56 |
| `water_audio_integration_test.gd` | 12/12 |
| `water_test.gd` | 16/16 |
| `weapon_effects_test.gd` | 107/107 |
| `weapon_locomotion_006_test.gd` | 37/37 |
| `weapon_model_test.gd` | 145/145 |
| `weapons_005_test.gd` | 53/53 |
| `world_test.gd` | 18/18 |
| `zombie_presentation_007_test.gd` | 32/32 |
| `zombie_rules_007_test.gd` | 50/50 |
| `zombie_ui_007_test.gd` | 32/32 |
| `zombie_world_007_test.gd` | 27/27 |

A integração 007 usa a cena principal real e confere sete construções, ondas/HUD, tiro/munição, dano aos zumbis, sangue uma vez por acerto, melee, morte do jogador, reaparecimento e manutenção da primeira pessoa. Construções foram testadas com raios e caminhada real de CharacterBody3D pela entrada da fundação mais alta. As regras cooperativas usam o domínio autoritativo com transporte simulado.

## Outros testes

- Inspetor binário AndroidManifest.xml/PCK: 7/7 testes Python aprovados.
- Seletor Android: 5/5 testes Python aprovados; isso verifica fontes/manifest de exemplo, não compilação Java/Gradle.
- Política de exportação: execução nativa aprovada, descrita acima.
- Cenário principal: execução headless em fontes e no PCK exportado, sem erros de script/runtime.
- Teste UDP real: `tests/test_lan_integration.py` retornou SKIP/código 77 porque o ambiente bloqueia socket UDP com PermissionError. Esse resultado não foi contado como aprovação de rede.

## Limites

Não foi testado APK instalado, ponte Java do diagnóstico, partida por Wi-Fi/VPN entre aparelhos, GPU real, escuta dos sons nem desempenho no Galaxy A07. A causa específica do APK antigo só pode ser comprovada pelo manifesto/log desse arquivo; a diferença de permissões e a correção do novo fluxo de exportação foram verificadas.

O cooperativo zumbi desta revisão funciona pelo caminho implementado de Rede local/IP-VPN, com IA executada pelo anfitrião. O serviço Render antigo não implementa hordas; a interface informa essa limitação. Não houve alteração da hospedagem pública.

## Arquivos

Versão 0.0.7, Android versionCode 13, protocolos LAN/IP 0.0.7 e serviço externo legado 0.0.5. A foto original continua intacta, SHA-256 `d607a8f58f159feb886b3fd9b44ef0bf6dc7e01dacfbad958a857640cd81b35f`. O ZIP de fontes não inclui caches, node_modules ou bytecode Python. SDK, templates e assinatura continuam necessários para gerar o APK.

Guias: ANDROID.md, ZUMBIS.md e REDE_LOCAL.md.
