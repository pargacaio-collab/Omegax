#!/usr/bin/env python3
"""The fixtures are real binary AXML, not a grep over manifest byte strings."""
from pathlib import Path
import importlib.util
import struct
import tempfile
import unittest
import zipfile

source = Path(__file__).resolve().parents[1] / "tools" / "inspect_android_apk.py"
spec = importlib.util.spec_from_file_location("apk_inspector", source)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


def axml(internet=True, target=36, utf8=True):
    strings = ["manifest", "package", "com.example.omega", "uses-sdk", "targetSdkVersion",
               module.ANDROID, "uses-permission", "name", "android.permission.INTERNET"]
    chunks = []
    data = bytearray()
    offsets = []
    for value in strings:
        offsets.append(len(data))
        encoded = value.encode("utf-8" if utf8 else "utf-16-le")
        data.extend(bytes([len(value), len(encoded)]) + encoded + b"\0" if utf8 else struct.pack("<H", len(value)) + encoded + b"\0\0")
    while len(data) % 4:
        data.append(0)
    pool_size = 28 + len(strings) * 4 + len(data)
    chunks.append(struct.pack("<HHIIIIII", 1, 28, pool_size, len(strings), 0, 0x100 if utf8 else 0, 28 + len(strings) * 4, 0)
                  + b"".join(struct.pack("<I", value) for value in offsets) + data)

    def start(name, attrs):
        body = struct.pack("<IIIIHHHHHH", 1, 0xFFFFFFFF, 0xFFFFFFFF, name, 20, 20, len(attrs), 0, 0, 0)
        for namespace, key, raw, kind, value in attrs:
            body += struct.pack("<IIIHBBI", namespace, key, raw, 8, 0, kind, value)
        return struct.pack("<HHI", 0x102, 16, 8 + len(body)) + body

    def end(name):
        return struct.pack("<HHIIIII", 0x103, 16, 24, 1, 0xFFFFFFFF, 0xFFFFFFFF, name)

    chunks.append(start(0, [(0xFFFFFFFF, 1, 2, 3, 2)]))
    chunks.append(start(3, [(5, 4, 0xFFFFFFFF, 16, target)]))
    chunks.append(end(3))
    if internet:
        chunks.append(start(6, [(5, 7, 8, 3, 8)]))
        chunks.append(end(6))
    chunks.append(end(0))
    content = b"".join(chunks)
    return struct.pack("<HHI", 3, 8, len(content) + 8) + content


class ApkInspectorTests(unittest.TestCase):
    def inspect(self, **kwargs):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "game.apk"
            with zipfile.ZipFile(path, "w") as archive:
                archive.writestr("AndroidManifest.xml", axml(**kwargs))
                for resource in module.REQUIRED:
                    archive.writestr("assets/" + resource, b"fixture")
            return module.inspect_apk(path)

    def test_binary_manifest_has_internet(self):
        report = self.inspect()
        self.assertEqual(report["package"], "com.example.omega")
        self.assertEqual(report["target_sdk"], 36)
        self.assertTrue(report["network_manifest_ok"])
        self.assertEqual(report["problems"], [])

    def test_binary_permission_absent_is_not_inferred_from_source(self):
        report = self.inspect(internet=False)
        self.assertFalse(report["network_manifest_ok"])
        self.assertTrue(any("INTERNET ausente" in problem for problem in report["problems"]))

    def test_utf16_string_pool(self):
        report = self.inspect(utf8=False)
        self.assertTrue(report["network_manifest_ok"])
        self.assertEqual(report["target_sdk"], 36)

    def test_new_target_requires_real_runtime_permission(self):
        report = self.inspect(target=37)
        self.assertTrue(any("SDK37" in problem for problem in report["problems"]))

    def test_plain_xml_also_supported(self):
        root = module.parse_manifest(b'<manifest package="a"><uses-permission name="x"/></manifest>')
        self.assertEqual(root.get("package"), "a")

    def test_corrupted_binary_manifest_fails_explicitly(self):
        with self.assertRaises(ValueError):
            module.parse_manifest(axml()[:-4])

    def test_missing_resources_are_reported(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "empty.apk"
            with zipfile.ZipFile(path, "w") as archive:
                archive.writestr("AndroidManifest.xml", axml())
            report = module.inspect_apk(path)
            self.assertFalse(any(report["network_resources"].values()))
            self.assertEqual(len(report["problems"]), len(module.REQUIRED))


if __name__ == "__main__":
    unittest.main(verbosity=2)
