#!/usr/bin/env python3
"""Add Omega X's automatic OpenGL entry point to an installed Godot Gradle template.

Install Android Build Template in Godot first, then run from the project directory:
    python3 tools/configure_android_launcher.py

Only Python's standard library is used. No SDK, network or credentials are read.
"""

from __future__ import annotations

import argparse
import copy
from pathlib import Path
import re
import shutil
import xml.etree.ElementTree as ET

ANDROID = "http://schemas.android.com/apk/res/android"
TOOLS = "http://schemas.android.com/tools"
A = "{" + ANDROID + "}"
ET.register_namespace("android", ANDROID)
ET.register_namespace("tools", TOOLS)
BEGIN = "    // BEGIN PLANO RENDERER LAUNCHER"
END = "    // END PLANO RENDERER LAUNCHER"


def inject_method(source: str, method: str) -> str:
    if BEGIN in source:
        return re.sub(re.escape(BEGIN) + r".*?" + re.escape(END), method.strip("\n"), source, flags=re.S)
    if re.search(r"\bgetCommandLine\s*\(", source):
        raise ValueError("GodotApp já personaliza getCommandLine(); integre o trecho manualmente.")
    close = source.rfind("}")
    if close < 0 or "extends GodotActivity" not in source:
        raise ValueError("A classe GodotApp.java não é um template Java reconhecido.")
    return source[:close] + "\n" + method.strip("\n") + "\n" + source[close:]


def patch(project: Path, build: Path | None = None) -> list[Path]:
    project = project.resolve()
    build = (build or project / "android" / "build").resolve()
    if not build.is_dir():
        raise ValueError("Instale primeiro Project → Install Android Build Template no Godot.")
    sources = [path for path in build.rglob("GodotApp.java") if not any(part in {".gradle", "intermediates"} for part in path.parts)]
    if len(sources) != 1:
        raise ValueError("Esperado um único GodotApp.java no template Android; nada foi alterado.")
    source_path = sources[0]
    source = source_path.read_text(encoding="utf-8")
    match = re.search(r"\bpackage\s+([\w.]+)\s*;", source)
    if not match:
        raise ValueError("Package Java não encontrado em GodotApp.java.")
    package = match.group(1)
    activity_name = package + ".GodotApp"
    launcher_name = package + ".RendererSelectionActivity"
    manifests = []
    for path in [build / "AndroidManifest.xml", build / "src" / "main" / "AndroidManifest.xml"]:
        if path.exists():
            tree = ET.parse(path)
            application = tree.getroot().find("application")
            if application is not None and any(activity.get(A + "name", "").endswith("GodotApp") for activity in application.findall("activity")):
                manifests.append((path, tree, application))
    if len(manifests) != 1:
        raise ValueError("Manifest principal com activity GodotApp não encontrado; nada foi alterado.")
    manifest_path, tree, application = manifests[0]
    game = next(activity for activity in application.findall("activity") if activity.get(A + "name", "").endswith("GodotApp"))
    game.set(A + "name", activity_name)
    selector = next((activity for activity in application.findall("activity") if activity.get(A + "name") == launcher_name), None)
    if selector is None:
        selector = ET.SubElement(application, "activity")
    selector.set(A + "name", launcher_name)
    selector.set(A + "exported", "true")
    selector.set(A + "noHistory", "true")
    selector.set(A + "screenOrientation", game.get(A + "screenOrientation", "landscape"))
    selector.set(A + "configChanges", game.get(A + "configChanges", "orientation|screenSize|keyboardHidden"))
    selector.set(A + "theme", "@android:style/Theme.Material.NoActionBar")
    selector.set(A + "label", game.get(A + "label", "@string/godot_project_name_string"))
    for intent in list(game.findall("intent-filter")):
        categories = {category.get(A + "name") for category in intent.findall("category")}
        if "android.intent.category.LAUNCHER" in categories or "android.intent.category.LEANBACK_LAUNCHER" in categories:
            game.remove(intent)
            # A second run must not duplicate launcher filters.
            serialized = ET.tostring(intent)
            if not any(ET.tostring(existing) == serialized for existing in selector.findall("intent-filter")):
                selector.append(copy.deepcopy(intent))
    # Godot 4.7+: o template abre o jogo por um <activity-alias> (.GodotAppLauncher) com o filtro
    # LAUNCHER. O alias passa a apontar para a Activity OpenGL, que precisa vir antes dele.
    retargeted = False
    for alias in application.findall("activity-alias"):
        target = alias.get(A + "targetActivity", "")
        if not (target.endswith("GodotApp") or target == launcher_name or target.endswith(".RendererSelectionActivity")):
            continue
        categories = {category.get(A + "name") for intent in alias.findall("intent-filter") for category in intent.findall("category")}
        if "android.intent.category.LAUNCHER" not in categories and "android.intent.category.LEANBACK_LAUNCHER" not in categories:
            continue
        alias.set(A + "targetActivity", launcher_name)
        children = list(application)
        if children.index(selector) > children.index(alias):
            application.remove(selector)
            application.insert(list(application).index(alias), selector)
        retargeted = True
    if retargeted:
        for intent in list(selector.findall("intent-filter")):
            selector.remove(intent)
    if not selector.findall("intent-filter") and not retargeted:
        raise ValueError("Não há intent-filter de abertura reconhecido; nada foi alterado.")
    game.set(A + "exported", "false")
    game.set(A + "process", ":plano_game")
    game.set(A + "launchMode", "singleTask")

    templates = project / "android_launcher"
    method = (templates / "GodotApp.renderer-method.txt").read_text(encoding="utf-8")
    patched_source = inject_method(source, method)
    launcher_source = (templates / "RendererSelectionActivity.java").read_text(encoding="utf-8")
    launcher_source = launcher_source.replace("__PACKAGE__", package).replace("__GODOT_ACTIVITY__", activity_name)
    launcher_path = source_path.with_name("RendererSelectionActivity.java")
    # All validation above is read-only; originals are backed up before the first write.
    for path in (source_path, manifest_path):
        backup = path.with_name(path.name + ".plano-launcher.bak")
        if not backup.exists():
            shutil.copyfile(path, backup)
    source_path.write_text(patched_source, encoding="utf-8")
    launcher_path.write_text(launcher_source, encoding="utf-8")
    ET.indent(tree, space="    ")
    tree.write(manifest_path, encoding="utf-8", xml_declaration=True)
    return [source_path, launcher_path, manifest_path]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--build-dir", type=Path)
    args = parser.parse_args()
    try:
        changed = patch(args.project, args.build_dir)
    except (ValueError, OSError, ET.ParseError) as error:
        parser.exit(1, f"Não foi aplicado: {error}\n")
    print("Inicialização automática OpenGL instalada no template Gradle:")
    for path in changed:
        print(path)
    print("O preset opcional com Gradle abre o jogo diretamente em OpenGL, sem seleção de renderizador.")
    print("Refaça este passo se reinstalar o template. A exportação Android padrão não precisa dele.")


if __name__ == "__main__":
    main()
