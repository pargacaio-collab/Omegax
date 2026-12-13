#!/usr/bin/env python3
"""Reproduce the native APK validation error for Android without Gradle.

This checks Godot's actual --export-debug validation, not merely PCK export.
SDK commands and Android templates below are deliberately unusable placeholders
inside a temporary directory. They only let validation reach the project-option
checks when no Android SDK is installed. No usable APK is built or distributed.
The positive control injects the former SDK override; the corrected addon must
remove its exact native validation error with the same non-Gradle preset.
"""

from pathlib import Path
import json
import os
import re
import shutil
import subprocess
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[1]
NATIVE_ERROR = '"Target SDK" can only be overridden when "Use Gradle Build" is enabled.'


class StandardAndroidExportTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if os.name != "posix":
            raise unittest.SkipTest("The isolated SDK-command fixtures require POSIX.")
        cls.godot = shutil.which("godot") or shutil.which("godot4")
        if not cls.godot:
            raise unittest.SkipTest("Godot editor is unavailable; native APK validation was not run.")
        java = shutil.which("java")
        if not java:
            raise unittest.SkipTest("Java is unavailable; native APK validation was not run.")
        cls.java_sdk = Path(java).resolve().parent.parent
        result = subprocess.run([cls.godot, "--version"], text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=15)
        match = re.search(r"(?m)^(4\.\d+\.\d+\.[A-Za-z0-9]+)", result.stdout)
        if not match:
            raise unittest.SkipTest("Could not identify the Godot 4 template directory.")
        cls.template_version = match.group(1)
        cls.settings_version = ".".join(cls.template_version.split(".")[:2])

    def fixture(self, directory: Path, former_override: bool):
        directory.mkdir()
        addon = directory / "addons" / "omega_android_export"
        shutil.copytree(ROOT / "addons" / "omega_android_export", addon)
        if former_override:
            policy = addon / "export_policy.gd"
            source = policy.read_text()
            needle = '\treturn Rules.overrides_for_os(platform.get_os_name())'
            self.assertEqual(source.count(needle), 1, "Update the negative-control hook after refactoring the addon.")
            source = source.replace(needle,
                                    '\tvar options := Rules.overrides_for_os(platform.get_os_name())\n'
                                    '\toptions["gradle_build/target_sdk"] = "36"\n'
                                    '\treturn options')
            policy.write_text(source)
        (directory / "project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="OmegaExportValidation"\n'
            'run/main_scene="res://main.tscn"\n'
            '[editor_plugins]\nenabled=PackedStringArray("res://addons/omega_android_export/plugin.cfg")\n')
        (directory / "main.tscn").write_text('[gd_scene format=3]\n[node name="Main" type="Node"]\n')
        (directory / "network").mkdir()
        (directory / "network" / "service.cfg").write_text('[service]\nurl="wss://example.invalid/play"\n')
        (directory / "export_presets.cfg").write_text(
            '[preset.0]\nname="Android default"\nplatform="Android"\nrunnable=false\n'
            'export_filter="all_resources"\ninclude_filter=""\nexclude_filter=""\n'
            '[preset.0.options]\ngradle_build/use_gradle_build=false\n'
            'gradle_build/target_sdk=""\npackage/unique_name="org.example.exportvalidation"\n'
            'package/signed=false\narchitectures/arm64-v8a=true\narchitectures/armeabi-v7a=false\n'
            'architectures/x86=false\narchitectures/x86_64=false\n')
        environment = dict(os.environ)
        for variable, suffix in (("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")):
            environment[variable] = str(directory / suffix)

        # Validation-only fixtures; these cannot build, sign, install or run APKs.
        sdk = directory / "sdk-validation-fixture"
        for relative in ("platform-tools/adb", "build-tools/36.0.0/apksigner", "build-tools/36.0.0/zipalign"):
            command = sdk / relative
            command.parent.mkdir(parents=True, exist_ok=True)
            command.write_text('#!/bin/sh\nprintf "36.0.0\\n"\nexit 0\n')
            command.chmod(0o755)
        templates = directory / "data" / "godot" / "export_templates" / self.template_version
        templates.mkdir(parents=True)
        for name in ("android_debug.apk", "android_release.apk"):
            with zipfile.ZipFile(templates / name, "w") as archive:
                archive.writestr("VALIDATION_FIXTURE.txt", "Not a usable Android export template.")
                archive.writestr("lib/arm64-v8a/libgodot_android.so", b"\x7fELF" + bytes(64))
                archive.writestr("AndroidManifest.xml", '<manifest package="org.example.exportvalidation"/>')
        settings = directory / "config" / "godot" / f"editor_settings-{self.settings_version}.tres"
        settings.parent.mkdir(parents=True)
        settings.write_text('[gd_resource type="EditorSettings" format=3]\n[resource]\n'
                            f'export/android/java_sdk_path = {json.dumps(str(self.java_sdk))}\n'
                            f'export/android/android_sdk_path = {json.dumps(str(sdk))}\n')
        return environment

    def run_apk_validation(self, directory: Path, environment: dict):
        for arguments in (["--editor", "--import", "--quit"],
                          ["--export-debug", "Android default", str(directory / "validation-only.apk")]):
            result = subprocess.run([self.godot, "--headless", "--path", str(directory), *arguments],
                                    env=environment, text=True, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, timeout=40)
            self.assertNotIn("SCRIPT ERROR:", result.stdout, result.stdout)
            self.assertNotIn("Parse Error:", result.stdout, result.stdout)
            if arguments[0] == "--editor":
                self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('Cannot export project with preset "Android default" due to configuration errors:',
                      result.stdout, "The validation-only fixture must never produce a usable APK.\n" + result.stdout)
        return result.stdout

    def test_standard_android_preserves_template_sdk(self):
        with tempfile.TemporaryDirectory(prefix="omega-android-validation-") as temporary:
            root = Path(temporary)
            before = root / "former-override"
            after = root / "corrected-addon"
            before_output = self.run_apk_validation(before, self.fixture(before, former_override=True))
            self.assertIn(NATIVE_ERROR, before_output,
                          "The control must reproduce the user's exact native validation error.\n" + before_output)
            after_output = self.run_apk_validation(after, self.fixture(after, former_override=False))
            self.assertNotIn(NATIVE_ERROR, after_output,
                             "The corrected addon must preserve the standard Android preset without Gradle.\n" + after_output)
            print("PASS: native APK validation reproduces the SDK/Gradle blocker before the fix and removes it after.")
            print("Limit: validation-only SDK/templates; no usable APK was compiled or installed.")


if __name__ == "__main__":
    unittest.main(verbosity=2)
