#!/usr/bin/env python3
"""Offline regression tests for old/new Godot template layouts; no Android SDK."""

from pathlib import Path
import importlib.util
import shutil
import tempfile
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("configure_android_launcher", ROOT / "tools" / "configure_android_launcher.py")
PATCHER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PATCHER)
A = PATCHER.A
SOURCE = """package com.godot.game;
import org.godotengine.godot.GodotActivity;
public class GodotApp extends GodotActivity {
    @Override public void onCreate(android.os.Bundle state) {
        setTheme(R.style.GodotAppMainTheme);
        super.onCreate(state);
    }
}
"""
MANIFEST = """<manifest xmlns:android="http://schemas.android.com/apk/res/android" xmlns:tools="http://schemas.android.com/tools">
<application android:label="@string/godot_project_name_string"><activity android:name=".GodotApp"
android:exported="true" android:screenOrientation="landscape" android:theme="@style/GodotAppSplashTheme">
<intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter>
</activity></application></manifest>"""

# Godot 4.7: a Activity do jogo não é exportada e o ícone abre por um activity-alias.
MANIFEST_ALIAS = """<manifest xmlns:android="http://schemas.android.com/apk/res/android" xmlns:tools="http://schemas.android.com/tools">
<application android:label="@string/godot_project_name_string"><activity android:name=".GodotApp"
android:exported="false" android:screenOrientation="landscape" android:theme="@style/GodotAppSplashTheme"/>
<activity-alias android:name=".GodotAppLauncher" android:targetActivity=".GodotApp" android:exported="true">
<intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.DEFAULT"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter>
</activity-alias></application></manifest>"""


class PatcherTests(unittest.TestCase):
    def fixture(self, modern=False):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        project = Path(tmp.name)
        shutil.copytree(ROOT / "android_launcher", project / "android_launcher")
        build = project / "android" / "build"
        source = build / ("src/main/java/com/godot/game/GodotApp.java" if modern else "src/com/godot/game/GodotApp.java")
        source.parent.mkdir(parents=True)
        source.write_text(SOURCE)
        manifest = build / ("src/main/AndroidManifest.xml" if modern else "AndroidManifest.xml")
        manifest.parent.mkdir(parents=True, exist_ok=True)
        manifest.write_text(MANIFEST)
        return project, source, manifest

    def test_legacy_and_modern_templates_keep_lifecycle_and_get_real_flags(self):
        for modern in (False, True):
            with self.subTest(modern=modern):
                project, source, manifest = self.fixture(modern)
                changed = PATCHER.patch(project)
                self.assertEqual(len(changed), 3)
                text = source.read_text()
                self.assertIn("super.onCreate(state)", text)
                self.assertIn("setTheme(R.style.GodotAppMainTheme)", text)
                self.assertIn("--rendering-method", text)
                self.assertIn("--rendering-driver", text)
                self.assertIn("--plano-native-selector", text)
                self.assertIn("--plano-quality=", text)
                self.assertIn("--omega-view-distance=", text)
                launcher = source.with_name("RendererSelectionActivity.java").read_text()
                self.assertIn("omega_view_distance", launcher)
                self.assertIn("Omega X 0.0.8", launcher)
                self.assertIn('game.putExtra(RENDERER_EXTRA, "gl_compatibility")', launcher)
                self.assertNotIn("RadioGroup", launcher)
                self.assertNotIn("setContentView", launcher)
                self.assertNotIn('"mobile"', launcher)
                self.assertNotIn("__PACKAGE__", source.with_name("RendererSelectionActivity.java").read_text())

    def test_activity_isolated_and_only_selector_is_launcher(self):
        project, _, manifest = self.fixture()
        PATCHER.patch(project)
        application = ET.parse(manifest).getroot().find("application")
        game, selector = application.findall("activity")
        self.assertEqual(game.get(A + "exported"), "false")
        self.assertEqual(game.get(A + "process"), ":plano_game")
        self.assertEqual(selector.get(A + "exported"), "true")
        self.assertEqual(len(game.findall("intent-filter")), 0)
        self.assertEqual(len(selector.findall("intent-filter")), 1)

    def test_godot_47_launcher_alias_keeps_godot_target_and_forces_opengl(self):
        project, source, manifest = self.fixture(modern=True)
        manifest.write_text(MANIFEST_ALIAS)
        for _run in range(2):
            changed = PATCHER.patch(project)
            self.assertEqual(len(changed), 2)
            application = ET.parse(manifest).getroot().find("application")
            self.assertEqual([child.get(A + "name") for child in application], ["com.godot.game.GodotApp", ".GodotAppLauncher"])
            alias = application.find("activity-alias")
            self.assertEqual(alias.get(A + "targetActivity"), ".GodotApp")
            self.assertEqual(len(alias.findall("intent-filter")), 1)
            game = application.find("activity")
            self.assertEqual(len(game.findall("intent-filter")), 0)
            self.assertEqual(game.get(A + "process"), ":plano_game")
            self.assertFalse(source.with_name("RendererSelectionActivity.java").exists())
        text = source.read_text()
        self.assertIn('renderer = "gl_compatibility"', text)
        self.assertEqual(text.count("BEGIN PLANO RENDERER LAUNCHER"), 1)

    def test_repeated_patch_is_idempotent_and_preserves_first_backups(self):
        project, source, manifest = self.fixture()
        PATCHER.patch(project)
        first_source, first_manifest = source.read_bytes(), manifest.read_bytes()
        PATCHER.patch(project)
        self.assertEqual(source.read_bytes(), first_source)
        self.assertEqual(manifest.read_bytes(), first_manifest)
        self.assertEqual(source.read_text().count("BEGIN PLANO RENDERER LAUNCHER"), 1)
        self.assertEqual(source.with_name(source.name + ".plano-launcher.bak").read_text(), SOURCE)

    def test_custom_host_method_is_rejected_before_any_write(self):
        project, source, manifest = self.fixture()
        source.write_text(SOURCE.replace("public class", "// getCommandLine() custom\npublic class"))
        before = manifest.read_bytes()
        with self.assertRaises(ValueError):
            PATCHER.patch(project)
        self.assertEqual(manifest.read_bytes(), before)
        self.assertFalse(source.with_name("RendererSelectionActivity.java").exists())

    def test_missing_template_fails_with_clear_instruction(self):
        with tempfile.TemporaryDirectory() as path:
            with self.assertRaisesRegex(ValueError, "Install Android Build Template"):
                PATCHER.patch(Path(path))


if __name__ == "__main__":
    unittest.main(verbosity=2)
