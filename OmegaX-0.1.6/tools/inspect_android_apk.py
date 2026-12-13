#!/usr/bin/env python3
"""Read the actual APK manifest and Godot resources; no SDK or network required.

Usage: python3 tools/inspect_android_apk.py path/to/game.apk [--json]
This does not infer permissions from export_presets.cfg or from strings in dex.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import struct
import xml.etree.ElementTree as ET
import zipfile

ANDROID = "http://schemas.android.com/apk/res/android"
A = "{" + ANDROID + "}"
REQUIRED = (
    "network/session.gd", "network/direct_peer.gd",
    "network/lan_discovery.gd", "network/service.cfg",
)


def _chunk(data: bytes, offset: int) -> tuple[int, int, int]:
    if offset + 8 > len(data):
        raise ValueError("Cabeçalho Android truncado.")
    kind, header, size = struct.unpack_from("<HHI", data, offset)
    if header < 8 or size < header or offset + size > len(data):
        raise ValueError("Tamanho de chunk Android inválido.")
    return kind, header, size


def _length8(data: bytes, offset: int) -> tuple[int, int]:
    value = data[offset]
    return (((value & 0x7F) << 8) | data[offset + 1], offset + 2) if value & 0x80 else (value, offset + 1)


def _length16(data: bytes, offset: int) -> tuple[int, int]:
    value = struct.unpack_from("<H", data, offset)[0]
    return (((value & 0x7FFF) << 16) | struct.unpack_from("<H", data, offset + 2)[0], offset + 4) if value & 0x8000 else (value, offset + 2)


def _strings(data: bytes, offset: int, header: int, size: int) -> list[str]:
    if header < 28:
        raise ValueError("String pool Android inválido.")
    count, _styles, flags, start, _styles_start = struct.unpack_from("<IIIII", data, offset + 8)
    if count > 100000 or header + count * 4 > size:
        raise ValueError("String pool Android excede os limites.")
    result = []
    for index in range(count):
        relative = struct.unpack_from("<I", data, offset + header + index * 4)[0]
        position = offset + start + relative
        if flags & 0x100:
            _characters, position = _length8(data, position)
            length, position = _length8(data, position)
            end = position + length
            codec = "utf-8"
        else:
            length, position = _length16(data, position)
            end = position + length * 2
            codec = "utf-16-le"
        if end > offset + size:
            raise ValueError("String Android truncada.")
        result.append(data[position:end].decode(codec))
    return result


def parse_manifest(data: bytes) -> ET.Element:
    """Parse ordinary XML or Android AXML, including typed integer SDK attributes."""
    if data.lstrip().startswith(b"<"):
        return ET.fromstring(data)
    kind, header, total = _chunk(data, 0)
    if kind != 3:
        raise ValueError("AndroidManifest.xml não é XML/AXML reconhecido.")
    strings: list[str] = []
    stack: list[ET.Element] = []
    root = None
    offset = header
    while offset < total:
        kind, chunk_header, size = _chunk(data, offset)
        if kind == 1:
            strings = _strings(data, offset, chunk_header, size)
        elif kind == 0x102:
            ext = offset + 16
            _ns, name, attribute_start, attribute_size, count = struct.unpack_from("<IIHHH", data, ext)
            if attribute_size < 20 or name >= len(strings):
                raise ValueError("Elemento AXML inválido.")
            element = ET.Element(strings[name])
            for index in range(count):
                position = ext + attribute_start + index * attribute_size
                if position + 20 > offset + size:
                    raise ValueError("Atributo AXML truncado.")
                ns, attr_name, raw = struct.unpack_from("<III", data, position)
                value_type = data[position + 15]
                value_data = struct.unpack_from("<I", data, position + 16)[0]
                if raw != 0xFFFFFFFF:
                    value = strings[raw]
                elif value_type == 3:
                    value = strings[value_data]
                elif value_type == 18:
                    value = "true" if value_data else "false"
                else:
                    value = str(value_data)
                key = strings[attr_name]
                if ns != 0xFFFFFFFF:
                    key = "{" + strings[ns] + "}" + key
                element.set(key, value)
            if stack:
                stack[-1].append(element)
            else:
                root = element
            stack.append(element)
        elif kind == 0x103:
            if not stack:
                raise ValueError("Fechamento AXML sem elemento.")
            stack.pop()
        offset += size
    if root is None or stack:
        raise ValueError("Manifesto AXML incompleto.")
    return root


def _pck_paths(data: bytes) -> set[str]:
    if len(data) < 100 or data[:4] != b"GDPC":
        raise ValueError("PCK não reconhecido.")
    version = struct.unpack_from("<I", data, 4)[0]
    if version not in (2, 3, 4):
        raise ValueError(f"PCK versão {version} não suportado pelo inspetor.")
    flags = struct.unpack_from("<I", data, 20)[0]
    if flags & 1:
        raise ValueError("Diretório PCK criptografado: não é possível inspecionar sem chave.")
    # Godot 4.7 PCK v4 keeps the v3 directory layout for unencrypted packs.
    # Its additional salt applies only to encrypted sparse bundles, rejected above.
    offset = struct.unpack_from("<Q", data, 32)[0] if version in (3, 4) else 96
    if offset > len(data) - 4:
        raise ValueError("Offset do diretório PCK inválido.")
    count = struct.unpack_from("<I", data, offset)[0]
    offset += 4
    if count > 200000:
        raise ValueError("Número de recursos PCK inválido.")
    paths = set()
    for _index in range(count):
        length = struct.unpack_from("<I", data, offset)[0]
        offset += 4
        if length > 1024 * 1024 or offset + length + 36 > len(data):
            raise ValueError("Diretório PCK truncado.")
        paths.add(data[offset:offset + length].rstrip(b"\0").decode("utf-8").removeprefix("res://"))
        offset += length + 36  # offset8 + size8 + md5(16) + flags4
    return paths


def inspect_apk(path: Path) -> dict:
    with zipfile.ZipFile(path) as archive:
        manifest = parse_manifest(archive.read("AndroidManifest.xml"))
        permissions = sorted({node.get(A + "name", "") for node in manifest.findall("uses-permission")})
        sdk = manifest.find("uses-sdk")
        target = int(sdk.get(A + "targetSdkVersion", "-1")) if sdk is not None else -1
        paths = {name.removeprefix("assets/") for name in archive.namelist() if name.startswith("assets/")}
        packed = []
        for name in archive.namelist():
            if name.startswith("assets/") and name.endswith(".pck"):
                packed.append(name)
                paths.update(_pck_paths(archive.read(name)))
        resources = {}
        for name in REQUIRED:
            variants = [name, name + ".remap", name.removesuffix(".gd") + ".gdc"] if name.endswith(".gd") else [name]
            resources[name] = any(option in paths for option in variants)
        problems = []
        if "android.permission.INTERNET" not in permissions:
            problems.append("INTERNET ausente no APK: Android bloqueia LAN, IP/VPN e Internet.")
        if target >= 37:
            problems.append("Target SDK37+: acesso LAN requer ACCESS_LOCAL_NETWORK e autorização em runtime.")
        for name, present in resources.items():
            if not present:
                problems.append("Recurso de rede ausente: " + name)
        return {"apk": str(path), "package": manifest.get("package", ""),
                "version_name": manifest.get(A + "versionName", ""), "target_sdk": target,
                "permissions": permissions, "network_resources": resources, "pck_archives": packed,
                "problems": problems, "network_manifest_ok": "android.permission.INTERNET" in permissions}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("--json", action="store_true")
    arguments = parser.parse_args()
    try:
        report = inspect_apk(arguments.apk)
    except (OSError, ValueError, KeyError, IndexError, struct.error, UnicodeError, ET.ParseError, zipfile.BadZipFile) as error:
        parser.exit(2, f"Não foi possível inspecionar o APK: {error}\n")
    if arguments.json:
        print(json.dumps(report, ensure_ascii=False, indent=2))
    else:
        print(f"Pacote: {report['package']}  Versão: {report['version_name']}  Target SDK: {report['target_sdk']}")
        print("INTERNET no manifesto:", "SIM" if report["network_manifest_ok"] else "NÃO")
        for name, present in report["network_resources"].items():
            print(("OK " if present else "AUSENTE ") + name)
        for problem in report["problems"]:
            print("ATENÇÃO:", problem)
        if not report["problems"]:
            print("Manifesto/recursos de rede conferidos. Isso não comprova uma partida entre aparelhos.")
    raise SystemExit(1 if report["problems"] else 0)


if __name__ == "__main__":
    main()
