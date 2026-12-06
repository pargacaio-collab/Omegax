# Sun Time

Aplicativo do projeto **UVWATCH**, um relógio inteligente experimental que monitora a radiação
ultravioleta (UV). O app recebe os dados do ESP32 do relógio (por cabo USB OTG), mostra o índice e o
nível de radiação, avisa quando o nível está alto, registra os dados e orienta a proteção.
Quem mede a radiação é o **sensor UV do relógio**: o app não mede UV.
A mascote **Sunny** é uma assistente simples e offline, com respostas pré-salvas (sem internet, sem IA).

Feito em **Godot 4.7** (renderer Compatibility), para celular Android em modo retrato.

---

## Como exportar o APK no celular (Build 1, sem PC)

A Build 1 tem o app completo (Demonstração, telas, alertas, registro e Sunny), **sem** o plugin USB.
Não precisa de PC, JDK nem Android SDK.

1. **Baixe o projeto**: no GitHub, toque em **Code > Download ZIP** e extraia o ZIP no celular
   (ex.: na pasta `Download/SunTime`). A pasta certa é a que tem o arquivo `project.godot`.
2. **Instale o editor Godot para Android** (versão 4.7 ou mais nova): pela Google Play
   ("Godot Engine 4") ou pelo APK em godotengine.org/download/android.
3. **Abra o projeto**: no Gerenciador de Projetos, toque em **Importar**, escolha a pasta extraída
   e o `project.godot`. Dê permissão de acesso aos arquivos se o editor pedir.
   Na primeira abertura o editor importa as imagens (pode levar alguns minutos).
4. **Instale os modelos de exportação**: menu **Editor > Gerenciar Modelos de Exportação >
   Baixar e Instalar** (precisa de internet só nesta etapa).
5. **Confira o preset Android**: menu **Projeto > Exportar...** e selecione **Android**.
   Ele já vem configurado: pacote `com.suntime.app`, retrato, permissões VIBRATE e POST_NOTIFICATIONS,
   e **"Use Gradle Build" DESLIGADO** (deixe assim na Build 1).
   A keystore de debug costuma ser criada sozinha pelo editor. Se ele reclamar de keystore, veja
   **Editor > Configurações do Editor > Exportar > Android**.
6. **Exporte o APK de debug**: **Exportar Projeto...**, mantenha **Exportar com Depuração** marcado,
   salve como `SunTime.apk`.
7. **Instale**: abra o `SunTime.apk` no gerenciador de arquivos e permita "instalar apps de fontes
   desconhecidas" quando o Android pedir.

> Alternativa sem editor: a cada push, o GitHub Actions deste repositório tenta gerar o APK de debug
> (aba **Actions > Exportar APK (Build 1)** > artefato `SunTime-apk`). Veja "Workflow" no fim.

### Primeiro uso
- O app abre em **Demonstração** (leituras simuladas). O selo no topo mostra sempre o modo atual.
- No Monitor, o card "Modo demonstração" tem um slider de 0 a 12 para testar todos os níveis.
- A **engrenagem** abre as configurações: fonte de dados (Demonstração | USB), baud (115200) e
  limiar de alerta (padrão: índice 6, "Alto"). Na Build 1 aparece "USB indisponível nesta build".

---

## Build 2: com o plugin USB (exige o app GABE)

A leitura do relógio pelo cabo USB precisa de um plugin Android (código em
`android_extras/usb_serial/`), que só entra em builds com **Gradle**. No celular isso exige o
**GABE** (Godot Android Build Environment). Siga **nesta ordem**:

1. **Instale o GABE e o Rootfs** (o ambiente de compilação Gradle para o editor Android), seguindo as
   instruções do próprio GABE.
2. **Instale o template Gradle**: **Projeto > Instalar Modelo de Compilação Android**. Isso cria a
   pasta `res://android/build` (não está no repositório e não deve ser criada à mão).
3. **Rode o script** `tools/aplicar_plugin_usb.gd`: abra-o no editor de scripts e use
   **Arquivo > Executar** (EditorScript). Ele copia o plugin para `android/build`, adiciona o
   repositório JitPack e a dependência `usb-serial-for-android` (mik3y, MIT; CP210x, CH340, FTDI, CDC)
   ao Gradle e registra o plugin v2 e o `uses-feature android.hardware.usb.host` (required=false) no
   AndroidManifest. Pode rodar mais de uma vez (não duplica nada). Se o template não estiver
   instalado, ele avisa e não faz nada.
4. **Ligue "Use Gradle Build"** no preset Android (Projeto > Exportar > Android).
5. **Exporte** como na Build 1.

Depois, nas configurações do app, escolha **USB**. Ao ligar o relógio, o Android pede permissão de USB.
O ESP32 reinicia quando a porta é aberta (DTR/RTS), então o app ignora as linhas dos primeiros 2 s.

**Se o build Gradle falhar, volte à Build 1** (desligue "Use Gradle Build"): o app continua completo em
modo Demonstração.

A Build 2 também traz notificações do sistema (o mesmo plugin publica a notificação local e pede
POST_NOTIFICATIONS no Android 13+). Na Build 1, o alerta é o banner colorido + vibração.

---

## Formato da linha serial (ESP32 -> app)

115200 baud, 8N1, **uma linha por leitura, a cada ~2 s**:

```
{"indice_uv": 7, "uv_mw_cm2": 8.5, "bateria": 80}
```

- Só `indice_uv` é obrigatório. Também vale uma linha só com o número: `7`.
- `uv_mw_cm2` e `bateria` só aparecem na tela se vierem.
- O índice UV vem **pronto** do ESP32: o app **não** converte mW/cm² em índice.
- Linhas partidas, CRLF, logs de boot e lixo são ignorados sem travar.
- Estados: **Conectado (USB)**, **Aguardando dados** (nenhuma linha válida há 5 s),
  **Desconectado** (tenta de novo a cada 3 s) e **Demonstração**.

Exemplo mínimo de firmware: `firmware/uvwatch_esp32/uvwatch_esp32.ino`. A leitura do sensor, a
calibração e o motor de vibração estão marcados como TODO: **são por conta da equipe**.

## Hardware necessário

- Relógio UVWATCH (ESP32 + sensor UV + display OLED + motor de vibração).
- **Cabo USB de dados** (não serve cabo só de carga) + **adaptador OTG**.
- Celular Android **com suporte a OTG** (USB host).

## Classificação do índice UV

| Índice | Nível | Alerta | Ação |
|---|---|---|---|
| 0 a 2 | Baixo | Seguro | Sem risco. |
| 3 a 5 | Moderado | Atenção | Use protetor. |
| 6 a 7 | Alto | Exposição alta | Reforce a proteção. |
| 8 a 10 | Muito alto | Risco elevado | Evite o sol. |
| 11 ou mais | Extremo | Risco extremo | Evite a exposição. |

Fonte única no código: `scripts/autoload/uv_levels.gd` (usa o índice arredondado).

## Alertas e registro

- O "Alerta de Radiação" dispara quando o índice atinge o limiar (padrão 6) e quando sobe de nível
  depois disso, com intervalo mínimo de 5 min para o mesmo nível.
- Em primeiro plano: banner na cor do nível + vibração (Alto 1 pulso, Muito alto 2, Extremo 3).
- Registro em `user://registro_uv.json` (7 dias): a cada mudança de índice ou a cada 30 s.
- Tempo de exposição de hoje: soma dos intervalos entre leituras válidas (lacunas > 10 s são ignoradas)
  com índice >= 1, total e por nível, zerando à meia-noite.
- Histórico: gráfico do dia, alertas, exposição por nível, **Exportar CSV** (salvo em
  `user://exports`; o caminho aparece na tela) e limpar histórico.

## Limitações (honestas)

- **Sem serviço em segundo plano**: o app só recebe dados e alerta **enquanto está aberto**.
- **USB depende do plugin** (Build 2). Na Build 1 não há leitura do relógio, só Demonstração.
- Notificações do sistema só na Build 2; na Build 1 o alerta é o banner + vibração.
- A Sunny só responde o que está programado em `data/knowledge_base.json`; o resto cai no
  "essa eu ainda não sei".

---

## Opcional: PC (Windows)

1. Instale o Python 3. Ligue o ESP32 no PC.
2. Rode `iniciar_ponte.bat` (ou `python tools/serial_bridge.py`). A ponte detecta CP210x / CH340 /
   FTDI / Espressif (ou use `--porta COM5`) e serve o último JSON válido em
   `http://127.0.0.1:8765/uv`. Sem relógio: `iniciar_ponte.bat --simular`.
3. No app para desktop (preset **Windows Desktop**, gera `.exe`), escolha a fonte **PC** na engrenagem.

## Estrutura

```
project.godot            projeto (abra esta pasta no editor)
cenas/                   splash, main e Sunny.tscn
scripts/autoload/        uv_levels, configuracoes, fonte_de_dados, registro, alertas,
                         notification_service, sunny_brain
scripts/dados/           serial_parser.gd (mesmo parser para USB e PC)
scripts/ui/              telas, visor do relógio, gráfico, ícones desenhados
scripts/sunny/           avatar animado e máquina de escrever
data/knowledge_base.json base da Sunny (gerada por tools/gerar_knowledge_base.py)
assets/                  ícones, poses da Sunny, imagens dos componentes
android_extras/          código do plugin USB (Build 2)
firmware/                exemplo para o ESP32
tools/                   recorte da Sunny, ícones, tema, plugin, ponte serial
tests/                   testes (rode: sh tests/rodar_testes.sh)
referencias/             imagens originais do projeto
```

Ferramentas (PC, opcionais): `python3 tools/recortar_sunny.py` (Pillow, numpy, scipy; gera
`tools/preview_sunny.png` e `tools/crops.json`), `python3 tools/gerar_icone.py`,
`godot --headless -s res://tools/gerar_tema.gd`.

## Testes

```
sh tests/rodar_testes.sh
```
Classificação UV (fronteiras e inválidos), parser serial (JSON, número, lixo, linhas partidas, CRLF),
cérebro da Sunny (55 perguntas, erros de digitação e 12 perguntas fora do assunto que devem cair no
fallback), alertas/exposição e o instalador do plugin (idempotência no template Gradle real).

## Workflow (GitHub Actions)

`.github/workflows/exportar-apk.yml` exporta o APK de debug da Build 1 com o Godot headless e publica
como artefato `SunTime-apk` (baixe pelo celular na aba Actions, extraia o ZIP e instale o APK).

## Créditos e licenças

- Fonte **Nunito** (SIL Open Font License 1.1) - `fontes/OFL.txt`.
- **usb-serial-for-android** (mik3y, MIT) - baixada pelo Gradle só na Build 2.
- Imagens de referência e da Sunny: equipe do projeto UVWATCH.
