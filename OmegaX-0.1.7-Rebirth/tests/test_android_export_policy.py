#!/usr/bin/env python3
"""Exercise Godot's export hook without changing Android's build workflow.

Builds a PCK, not an APK: requires the Godot editor binary but no Android SDK.
No sockets are opened by this test. The editor may report a blocked debugger
socket in a restricted container; only export/code/policy failures fail this test.
"""
from pathlib import Path
import importlib.util
import os
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    godot = shutil.which("godot") or shutil.which("godot4")
    if not godot:
        raise SystemExit("Godot editor não encontrado.")
    with tempfile.TemporaryDirectory(prefix="omega-export-policy-") as temporary:
        project = Path(temporary)
        addon = project / "addons" / "omega_android_export"
        shutil.copytree(ROOT / "addons" / "omega_android_export", addon)
        (project / "network").mkdir()
        (project / "network" / "service.cfg").write_text('[service]\nurl="wss://example.invalid/play"\n')
        (project / "audio").mkdir()
        (project / "audio" / "LICENSES.txt").write_text("Omega X: créditos de áudio de teste.\n")
        (project / "audio" / "CREDITS.txt").write_text("Omega X: autoria dos sons de teste.\n")
        (project / "art" / "references").mkdir(parents=True)
        for name in ("navigation_015.json", "loot_ground_bounds_015.json"):
            (project / "art" / name).write_text('{"export_fixture":true}\n')
        # A normal default preset must keep the actual logo but skip editable
        # design references and the superseded shader, even with no filters set.
        for name in ("project_x.jpg", "tuneco.jpg"):
            shutil.copyfile(ROOT / "art" / "references" / name,
                            project / "art" / "references" / name)
        for name in ("menu_background.gdshader", "runtime_fixture.gdshader"):
            (project / "art" / name).write_text("shader_type canvas_item;\n")
        (project / "validate_export.gd").write_text(
            'extends SceneTree\nfunc _initialize():\n'
            '\tvar okay := load("res://art/references/project_x.jpg") is Texture2D\n'
            '\tokay = okay and load("res://art/runtime_fixture.gdshader") is Shader\n'
            '\tokay = okay and not FileAccess.file_exists("res://art/references/tuneco.jpg.import")\n'
            '\tokay = okay and not FileAccess.file_exists("res://art/menu_background.gdshader")\n'
            '\tif not okay:\n\t\tprint("OMEGA_EXPORTED_RESOURCES_LOAD_FAIL")\n\t\tquit(1)\n\t\treturn\n'
            '\tprint("OMEGA_EXPORTED_RESOURCES_LOAD_PASS")\n\tquit()\n'
        )
        (project / "project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="Omega export policy test"\n'
            '[editor_plugins]\nenabled=PackedStringArray("res://addons/omega_android_export/plugin.cfg")\n'
        )
        # Default Android must keep Gradle disabled and the template's target SDK.
        # An explicitly configured Gradle target must also remain unchanged.
        (project / "export_presets.cfg").write_text(
            '[preset.0]\nname="Android default"\nplatform="Android"\nrunnable=false\n'
            'export_filter="all_resources"\ninclude_filter=""\nexclude_filter=""\n'
            '[preset.0.options]\npermissions/internet=false\n'
            'gradle_build/use_gradle_build=false\ngradle_build/target_sdk=""\n'
            '[preset.1]\nname="Android Gradle custom"\nplatform="Android"\nrunnable=false\n'
            'export_filter="all_resources"\ninclude_filter=""\nexclude_filter=""\n'
            '[preset.1.options]\npermissions/internet=false\n'
            'gradle_build/use_gradle_build=true\ngradle_build/target_sdk="35"\n'
        )
        source = addon / "export_policy.gd"
        original = source.read_text()
        # 0.1.8: o comentário-âncora mudou na 0.1.5 e a injeção falhava em silêncio.
        anchor = '\t# Preserve the original network config'
        if anchor not in original:
            raise AssertionError('Âncora do hook de exportação não encontrada em export_policy.gd.')
        source.write_text(original.replace(
            anchor,
            '\tvar actual: Object = get_export_preset()\n'
            '\tassert(actual.get("permissions/internet") == true)\n'
            '\tvar custom_gradle: bool = _path.get_file() == "custom.pck"\n'
            '\tassert(bool(actual.get("gradle_build/use_gradle_build")) == custom_gradle)\n'
            '\tassert(str(actual.get("gradle_build/target_sdk")) == ("35" if custom_gradle else ""))\n'
            '\tprint("OMEGA_NATIVE_POLICY_PASS ", "Android Gradle custom" if custom_gradle else "Android default", " internet=true gradle/sdk preserved")\n'
            + anchor,
        ))
        environment = dict(os.environ)
        for variable, suffix in (("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")):
            environment[variable] = str(project / suffix)
        for arguments in (["--editor", "--import", "--quit"],
                          ["--export-pack", "Android default", str(project / "policy.pck")],
                          ["--export-pack", "Android Gradle custom", str(project / "custom.pck")]):
            result = subprocess.run([godot, "--headless", "--path", str(project), *arguments],
                                    env=environment, text=True, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, timeout=40)
            if result.returncode != 0 or "SCRIPT ERROR:" in result.stdout or "Parse Error:" in result.stdout:
                raise AssertionError(result.stdout)
            if "--export-pack" in arguments:
                expected = "OMEGA_NATIVE_POLICY_PASS " + arguments[1] + " internet=true gradle/sdk preserved"
                if expected not in result.stdout:
                    raise AssertionError("O hook não preservou Gradle/SDK do preset.\n" + result.stdout)
        spec = importlib.util.spec_from_file_location("apk_inspector", ROOT / "tools" / "inspect_android_apk.py")
        inspector = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(inspector)
        names = inspector._pck_paths((project / "policy.pck").read_bytes())
        if "network/service.cfg" not in names:
            raise AssertionError("O preset novo perdeu o endereço do serviço no PCK.")
        if "audio/LICENSES.txt" not in names:
            raise AssertionError("O preset novo perdeu os créditos dos sons no PCK.")
        if "audio/CREDITS.txt" not in names:
            raise AssertionError("O preset novo perdeu o registro de autoria dos sons.")
        for name in ("art/navigation_015.json", "art/loot_ground_bounds_015.json"):
            if name not in names:
                raise AssertionError("O preset novo perdeu dados obrigatórios de navegação/loot: " + name)
        for name in ("art/menu_background.gdshader", "art/references/tuneco.jpg"):
            if any(name + suffix in names for suffix in ("", ".remap", ".import")):
                raise AssertionError("Recurso exclusivo de fontes foi incluído no PCK: " + name)
        if not any("art/references/project_x.jpg" + suffix in names for suffix in ("", ".remap", ".import")) or "art/runtime_fixture.gdshader" not in names:
            raise AssertionError("O filtro retirou o logo ou um shader normal do jogo.")
        # Run away from the source tree: FileAccess in an editor binary can
        # otherwise fall back to source-only files absent from the actual pack.
        runtime_folder = project / "isolated_runtime"
        runtime_folder.mkdir()
        shutil.copyfile(project / "policy.pck", runtime_folder / "game.pck")
        runtime = subprocess.run(
            [godot, "--headless", "--path", str(runtime_folder),
             "--main-pack", str(runtime_folder / "game.pck"),
             "--script", "res://validate_export.gd"], cwd=runtime_folder, env=environment,
            text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=20)
        if runtime.returncode != 0 or "OMEGA_EXPORTED_RESOURCES_LOAD_PASS" not in runtime.stdout:
            raise AssertionError("Recursos exportados não carregam no Godot.\n" + runtime.stdout)
        print("PASS: Android padrão sem Gradle/SDK imposto; alvo Gradle personalizado preservado; rede e registro de autoria incluídos.")
        print("PASS: dados JSON de navegação/loot incluídos; referências e shader substituído excluídos; logo e shader normal preservados.")
        print("Limite: PCK exportado; não foi compilado ou instalado um APK neste teste.")


if __name__ == "__main__":
    main()
