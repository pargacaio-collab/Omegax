package __PACKAGE__;

import android.app.Activity;
import android.app.ActivityManager;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Bundle;

/** Omega X 0.0.8: legacy Gradle entry point forwards directly to the game menu. */
public final class RendererSelectionActivity extends Activity {
    public static final String RENDERER_EXTRA = "plano_renderer";

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        stopPreviousGameProcess();
        SharedPreferences preferences = getSharedPreferences("plano_renderer", MODE_PRIVATE);
        // Keep the existing entry point and extras for installed Godot templates.
        // Graphics choices now live in the game menu; every launch uses OpenGL.
        preferences.edit().putString("renderer", "gl_compatibility").apply();
        boolean economy = preferences.getBoolean("economy", false);
        int distance = preferences.getInt("view_distance", economy ? 120 : 220);
        if (distance != 120 && distance != 220 && distance != 360) distance = 220;
        Intent game = new Intent();
        game.setClassName(this, "__GODOT_ACTIVITY__");
        game.putExtra(RENDERER_EXTRA, "gl_compatibility");
        game.putExtra("plano_quality", economy ? "economy" : "balanced");
        game.putExtra("omega_view_distance", distance);
        startActivity(game);
        finish();
    }

    private void stopPreviousGameProcess() {
        // Preserve the template's isolated-process lifecycle on a fresh app launch.
        // Only this app's same-UID game process is eligible.
        ActivityManager manager = (ActivityManager) getSystemService(ACTIVITY_SERVICE);
        if (manager == null || manager.getRunningAppProcesses() == null) return;
        String gameProcess = getPackageName() + ":plano_game";
        for (ActivityManager.RunningAppProcessInfo process : manager.getRunningAppProcesses()) {
            if (gameProcess.equals(process.processName) && process.uid == android.os.Process.myUid()
                    && process.pid != android.os.Process.myPid()) {
                android.os.Process.killProcess(process.pid);
            }
        }
    }
}
