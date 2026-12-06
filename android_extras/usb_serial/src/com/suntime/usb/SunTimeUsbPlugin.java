package com.suntime.usb;

import android.app.Activity;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.hardware.usb.UsbDevice;
import android.hardware.usb.UsbDeviceConnection;
import android.hardware.usb.UsbManager;
import android.os.Build;
import android.util.Log;

import androidx.annotation.NonNull;

import com.hoho.android.usbserial.driver.CdcAcmSerialDriver;
import com.hoho.android.usbserial.driver.ProbeTable;
import com.hoho.android.usbserial.driver.UsbSerialDriver;
import com.hoho.android.usbserial.driver.UsbSerialPort;
import com.hoho.android.usbserial.driver.UsbSerialProber;
import com.hoho.android.usbserial.util.SerialInputOutputManager;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * Plugin Android (v2) do Sun Time: lê o ESP32 do UVWATCH por USB serial (cabo OTG)
 * usando a biblioteca usb-serial-for-android (mik3y, MIT; CP210x, CH340, FTDI, CDC)
 * e publica notificações locais do sistema.
 *
 * API para o GDScript (singleton "SunTimeUsb"):
 *   listar_dispositivos() -> PackedStringArray
 *   conectar(baud) -> bool          (pede a permissão USB se precisar e retorna false)
 *   desconectar()
 *   esta_conectado() -> bool
 *   notificar(titulo, corpo) -> bool
 *   pedir_permissao_notificacoes()
 * Sinais: linha_recebida(texto), usb_desconectado()
 */
public class SunTimeUsbPlugin extends GodotPlugin implements SerialInputOutputManager.Listener {
    private static final String TAG = "SunTimeUsb";
    private static final String ACAO_PERMISSAO = "com.suntime.usb.PERMISSAO_USB";
    private static final String CANAL = "alertas_uv";
    private static final int ESPRESSIF_VID = 0x303A;

    private UsbSerialPort porta;
    private SerialInputOutputManager io;
    private final StringBuilder buffer = new StringBuilder();
    private boolean aguardandoPermissao = false;
    private boolean receptorRegistrado = false;
    private int idNotificacao = 1000;

    private final BroadcastReceiver receptor = new BroadcastReceiver() {
        @Override
        public void onReceive(Context context, Intent intent) {
            String acao = intent.getAction();
            if (ACAO_PERMISSAO.equals(acao)) {
                aguardandoPermissao = false; // o GDScript tenta de novo em 3 s
            } else if (UsbManager.ACTION_USB_DEVICE_DETACHED.equals(acao)) {
                if (porta != null) {
                    fechar();
                    emitir("usb_desconectado");
                }
            }
        }
    };

    public SunTimeUsbPlugin(Godot godot) {
        super(godot);
    }

    @NonNull
    @Override
    public String getPluginName() {
        return "SunTimeUsb";
    }

    @NonNull
    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> sinais = new HashSet<>();
        sinais.add(new SignalInfo("linha_recebida", String.class));
        sinais.add(new SignalInfo("usb_desconectado"));
        return sinais;
    }

    // ------------------------------------------------------------------ USB

    private UsbManager gerenciador() {
        Activity a = getActivity();
        return a == null ? null : (UsbManager) a.getSystemService(Context.USB_SERVICE);
    }

    private List<UsbSerialDriver> drivers(UsbManager m) {
        List<UsbSerialDriver> lista = new ArrayList<>(UsbSerialProber.getDefaultProber().findAllDrivers(m));
        if (lista.isEmpty()) {
            // ESP32-S2/S3/C3 com USB nativo (CDC) da Espressif
            ProbeTable tabela = new ProbeTable();
            tabela.addProduct(ESPRESSIF_VID, 0x1001, CdcAcmSerialDriver.class);
            tabela.addProduct(ESPRESSIF_VID, 0x0002, CdcAcmSerialDriver.class);
            tabela.addProduct(ESPRESSIF_VID, 0x1002, CdcAcmSerialDriver.class);
            lista.addAll(new UsbSerialProber(tabela).findAllDrivers(m));
        }
        return lista;
    }

    private void registrarReceptor() {
        Activity a = getActivity();
        if (a == null || receptorRegistrado) return;
        IntentFilter filtro = new IntentFilter();
        filtro.addAction(ACAO_PERMISSAO);
        filtro.addAction(UsbManager.ACTION_USB_DEVICE_DETACHED);
        if (Build.VERSION.SDK_INT >= 33) {
            a.registerReceiver(receptor, filtro, Context.RECEIVER_NOT_EXPORTED);
        } else {
            a.registerReceiver(receptor, filtro);
        }
        receptorRegistrado = true;
    }

    @UsedByGodot
    public String[] listar_dispositivos() {
        UsbManager m = gerenciador();
        if (m == null) return new String[0];
        List<String> nomes = new ArrayList<>();
        for (UsbSerialDriver d : drivers(m)) {
            UsbDevice dev = d.getDevice();
            nomes.add(String.format("%s (%04X:%04X)", d.getClass().getSimpleName().replace("SerialDriver", ""),
                    dev.getVendorId(), dev.getProductId()));
        }
        return nomes.toArray(new String[0]);
    }

    @UsedByGodot
    public boolean conectar(int baud) {
        if (porta != null) return true;
        Activity a = getActivity();
        UsbManager m = gerenciador();
        if (a == null || m == null) return false;
        registrarReceptor();
        List<UsbSerialDriver> lista = drivers(m);
        if (lista.isEmpty()) return false;
        UsbSerialDriver driver = lista.get(0);
        UsbDevice dev = driver.getDevice();
        if (!m.hasPermission(dev)) {
            if (!aguardandoPermissao) {
                aguardandoPermissao = true;
                Intent intent = new Intent(ACAO_PERMISSAO);
                intent.setPackage(a.getPackageName());
                int flags = Build.VERSION.SDK_INT >= 31 ? PendingIntent.FLAG_MUTABLE : 0;
                m.requestPermission(dev, PendingIntent.getBroadcast(a, 0, intent, flags));
            }
            return false;
        }
        UsbDeviceConnection conexao = m.openDevice(dev);
        if (conexao == null) return false;
        try {
            UsbSerialPort p = driver.getPorts().get(0);
            p.open(conexao);
            p.setParameters(baud, 8, UsbSerialPort.STOPBITS_1, UsbSerialPort.PARITY_NONE);
            try {
                // O ESP32 pode reiniciar ao abrir a porta (DTR/RTS); o app ignora os primeiros 2 s.
                p.setDTR(true);
                p.setRTS(true);
            } catch (Exception ignorada) {
                // alguns chips não suportam
            }
            porta = p;
            synchronized (buffer) {
                buffer.setLength(0);
            }
            io = new SerialInputOutputManager(porta, this);
            io.start();
            return true;
        } catch (Exception e) {
            Log.w(TAG, "Falha ao abrir a porta", e);
            fechar();
            return false;
        }
    }

    @UsedByGodot
    public void desconectar() {
        fechar();
    }

    @UsedByGodot
    public boolean esta_conectado() {
        return porta != null;
    }

    private void fechar() {
        if (io != null) {
            io.setListener(null);
            io.stop();
            io = null;
        }
        if (porta != null) {
            try {
                porta.close();
            } catch (Exception ignorada) {
            }
            porta = null;
        }
    }

    @Override
    public void onNewData(byte[] dados) {
        String texto = new String(dados, StandardCharsets.UTF_8);
        List<String> linhas = new ArrayList<>();
        synchronized (buffer) {
            buffer.append(texto);
            int pos;
            while ((pos = buffer.indexOf("\n")) >= 0) {
                linhas.add(buffer.substring(0, pos));
                buffer.delete(0, pos + 1);
            }
            if (buffer.length() > 4096) buffer.setLength(0);
        }
        for (String linha : linhas) {
            emitir("linha_recebida", linha);
        }
    }

    @Override
    public void onRunError(Exception e) {
        Log.w(TAG, "Erro na leitura serial", e);
        fechar();
        emitir("usb_desconectado");
    }

    private void emitir(final String sinal, final Object... args) {
        runOnRenderThread(() -> emitSignal(sinal, args));
    }

    // ---------------------------------------------------------- Notificações

    @UsedByGodot
    public void pedir_permissao_notificacoes() {
        Activity a = getActivity();
        if (a == null || Build.VERSION.SDK_INT < 33) return;
        if (a.checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED) {
            a.requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, 4711);
        }
    }

    @UsedByGodot
    public boolean notificar(String titulo, String corpo) {
        Activity a = getActivity();
        if (a == null) return false;
        if (Build.VERSION.SDK_INT >= 33
                && a.checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED) {
            return false;
        }
        NotificationManager nm = (NotificationManager) a.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm == null) return false;
        Notification.Builder b;
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationChannel canal = new NotificationChannel(CANAL, "Alertas de radiação UV", NotificationManager.IMPORTANCE_HIGH);
            canal.enableVibration(true);
            nm.createNotificationChannel(canal);
            b = new Notification.Builder(a, CANAL);
        } else {
            b = new Notification.Builder(a);
        }
        Intent abrir = a.getPackageManager().getLaunchIntentForPackage(a.getPackageName());
        if (abrir != null) {
            abrir.setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
            int flags = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 23 ? PendingIntent.FLAG_IMMUTABLE : 0);
            b.setContentIntent(PendingIntent.getActivity(a, 0, abrir, flags));
        }
        b.setSmallIcon(a.getApplicationInfo().icon)
                .setContentTitle(titulo)
                .setContentText(corpo)
                .setStyle(new Notification.BigTextStyle().bigText(corpo))
                .setAutoCancel(true);
        nm.notify(idNotificacao++, b.build());
        return true;
    }

    @Override
    public void onMainDestroy() {
        fechar();
        Activity a = getActivity();
        if (a != null && receptorRegistrado) {
            try {
                a.unregisterReceiver(receptor);
            } catch (Exception ignorada) {
            }
        }
        super.onMainDestroy();
    }
}
