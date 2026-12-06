# Plugin USB serial do Sun Time (Build 2)

Código do plugin Android v2 `SunTimeUsb` (Java). Não é usado na Build 1.

- `src/com/suntime/usb/SunTimeUsbPlugin.java`: leitura serial (usb-serial-for-android, mik3y, licença MIT)
  e notificações locais.
- Instalação: rode `tools/aplicar_plugin_usb.gd` no editor Godot **depois** de instalar o template
  Gradle (Projeto > Instalar Modelo de Compilação Android). Veja o README principal.

O script copia este arquivo para `res://android/build/src/main/java/com/suntime/usb/`, adiciona o JitPack e a
dependência `com.github.mik3y:usb-serial-for-android` ao Gradle e registra o plugin no AndroidManifest:

```xml
<uses-feature android:name="android.hardware.usb.host" android:required="false" />
<meta-data android:name="org.godotengine.plugin.v2.SunTimeUsb" android:value="com.suntime.usb.SunTimeUsbPlugin" />
```
