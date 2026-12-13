#!/usr/bin/env python3
"""Pacotes de download sem perda: padrão apenas planeja; --build gera e verifica.

python3 tools/package_012.py --build
python3 tools/package_012.py --build --full-source

Cada ZIP numerado é independente: extraia TODOS na mesma pasta. Não são
volumes binários e não precisam de aplicativo para juntar arquivos .001.
"""
from __future__ import annotations

import argparse
import collections
import dataclasses
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import sys
import tempfile
import zipfile

PREFIX = "Omega-X-0.1.5-Patch2"
BASE = "OmegaX-015-Patch2"
CACHE_DIRS = {".godot", ".git", "node_modules", "__pycache__", ".pytest_cache", ".mypy_cache", ".cache"}
BUILD_SUFFIXES = {".apk", ".aab", ".pck", ".exe", ".pyc", ".pyo", ".keystore", ".jks"}
RUNTIME_DIRS = {"art", "audio", "scenes", "scripts", "network", "shaders", "addons", "android_launcher", "icone_original"}
NOTE_NAME = "LEIA-ME-DOWNLOAD-015.txt"
NOTE = """OMEGA X 0.1.5 — DOWNLOAD DO PROJETO ATUALIZADO

O arquivo OmegaX-015-Patch2-Jogo.zip contém o projeto completo para abrir no Godot.
Se o celular não conseguir baixá-lo, use os ZIPs numerados:

1. Baixe TODOS os arquivos OmegaX-015-Patch2-Parte-NN-de-NN.zip.
2. Extraia cada ZIP na MESMA pasta de destino, permitindo mesclar pastas.
3. Todos criam a mesma pasta Omega-X-0.1.5-Patch2. Não aninhe uma pasta na outra.
4. Abra Omega-X-0.1.5-Patch2/project.godot e aguarde a importação inicial.

Os ZIPs são independentes; não renomeie nem tente concatenar partes binárias.
A compactação é sem perda. Não reduz texturas, modelos, músicas ou efeitos.
O pacote de jogo exclui somente caches, prévias de documentação, projetos
editáveis Blender e builds exportados. Os modelos GLB usados no jogo ficam.
Os geradores Python, os testes, o backend, os documentos e configurações ficam.
O pacote opcional Fontes-Completas inclui também os arquivos Blender editáveis.

Use uma pasta nova. Preserve os dados e a assinatura de sua instalação Android.
Este é um projeto Godot, não um APK. Leia README.md para jogar e exportar.
""".encode("utf-8")


@dataclasses.dataclass(frozen=True)
class Entry:
    path: str
    size: int
    sha256: str
    runtime: bool


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def exclusion(relative: Path, full_source: bool = False) -> str | None:
    parts = relative.parts
    lower = relative.name.lower()
    if any(part in CACHE_DIRS for part in parts):
        return "cache"
    if len(parts) >= 2 and parts[:2] == ("docs", "previas"):
        return "documentation_previews"
    if len(parts) >= 2 and parts[0] == "docs" and (relative.suffix.lower() in {".png", ".jpg", ".jpeg", ".webp", ".mp4"} or any(lower.endswith(ext + ".import") for ext in [".png", ".jpg", ".jpeg", ".webp"])):
        return None if full_source else "documentation_previews"
    if relative.suffix.lower() in BUILD_SUFFIXES:
        return "export_or_generated_binary"
    if lower.endswith(".blend") or lower.endswith(".blend1"):
        return None if full_source else "editable_blender_source"
    if lower in {".ds_store", "thumbs.db"}:
        return "desktop_metadata"
    return None


def collect(source: Path, full_source: bool = False) -> tuple[list[Entry], list[dict]]:
    entries: list[Entry] = []
    excluded: list[dict] = []
    for current, dirs, files in os.walk(source):
        folder = Path(current)
        dirs.sort()
        # Prune generated directories without reading their entire contents.
        for name in dirs[:]:
            path = folder / name
            relative = path.relative_to(source)
            reason = exclusion(relative, full_source)
            if reason:
                excluded.append({"path": relative.as_posix() + "/", "reason": reason})
                dirs.remove(name)
                continue
            if path.is_symlink():
                raise ValueError(f"Pasta simbólica não aceita: {relative}")
        for name in sorted(files):
            path = folder / name
            relative = path.relative_to(source)
            reason = exclusion(relative, full_source)
            if reason:
                excluded.append({"path": relative.as_posix(), "reason": reason})
                continue
            if path.is_symlink():
                raise ValueError(f"Arquivo simbólico não aceito: {relative}")
            entries.append(Entry(relative.as_posix(), path.stat().st_size, sha256_file(path),
                                 relative.parts[0] in RUNTIME_DIRS or relative.name == "project.godot"))
    entries.sort(key=lambda entry: entry.path)
    if not any(entry.path == "project.godot" for entry in entries):
        raise ValueError("A pasta escolhida não contém project.godot.")
    # A GLB is the Android runtime model. A .blend may be omitted only alongside it.
    present = {entry.path for entry in entries}
    for item in excluded:
        if item["reason"] == "editable_blender_source" and item["path"].endswith(".blend"):
            alternate = "art/models/" + Path(item["path"]).stem + ".glb"
            if item["path"].startswith("art/models/sources/") and alternate not in present:
                raise ValueError(f"Não há GLB exportado para {item['path']}: {alternate}")
    return entries, excluded


def write_zip(target: Path, source: Path, entries: list[Entry]) -> None:
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        archive.writestr(f"{PREFIX}/{NOTE_NAME}", NOTE)
        for entry in entries:
            archive.write(source / entry.path, f"{PREFIX}/{entry.path}")


def verify_zip(target: Path, expected: list[Entry]) -> dict:
    entries = {f"{PREFIX}/{entry.path}": entry for entry in expected}
    expected_names = set(entries) | {f"{PREFIX}/{NOTE_NAME}"}
    with zipfile.ZipFile(target) as archive:
        names = archive.namelist()
        if len(set(names)) != len(names) or set(names) != expected_names:
            raise ValueError(f"Conteúdo inesperado ou duplicado em {target.name}")
        bad = archive.testzip()
        if bad:
            raise ValueError(f"CRC inválido em {target.name}: {bad}")
        if archive.read(f"{PREFIX}/{NOTE_NAME}") != NOTE:
            raise ValueError(f"Instruções danificadas em {target.name}")
        for name, entry in entries.items():
            digest = hashlib.sha256()
            with archive.open(name) as stream:
                for block in iter(lambda: stream.read(1024 * 1024), b""):
                    digest.update(block)
            if digest.hexdigest() != entry.sha256 or archive.getinfo(name).file_size != entry.size:
                raise ValueError(f"Arquivo mudou durante a compactação: {entry.path}")
    return {"name": target.name, "bytes": target.stat().st_size, "sha256": sha256_file(target),
            "project_files": len(expected), "crc_verified": True, "file_hashes_verified": True}


def partition(primary: Path, entries: list[Entry], limit: int) -> list[list[Entry]]:
    # Zip headers plus conservative per-part margin; actual sizes are checked after writing.
    with zipfile.ZipFile(primary) as archive:
        weights = {entry.path: archive.getinfo(f"{PREFIX}/{entry.path}").compress_size +
                   76 + 2 * len(f"{PREFIX}/{entry.path}".encode("utf-8")) for entry in entries}
    margin = len(NOTE) + 8192
    if limit <= margin:
        raise ValueError("Limite por parte insuficiente.")
    bins: list[list[Entry]] = []
    sizes: list[int] = []
    for entry in sorted(entries, key=lambda item: (-weights[item.path], item.path)):
        weight = weights[entry.path]
        if weight + margin >= limit:
            raise ValueError(f"{entry.path} excede o limite sozinho; nenhuma qualidade será reduzida.")
        destination = next((index for index, size in enumerate(sizes) if size + weight + margin < limit), None)
        if destination is None:
            bins.append([entry])
            sizes.append(weight)
        else:
            bins[destination].append(entry)
            sizes[destination] += weight
    for group in bins:
        group.sort(key=lambda entry: entry.path)
    return bins


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--output", type=Path, default=Path("/workspace/library-files"))
    parser.add_argument("--build", action="store_true", help="Gera os arquivos após o congelamento das fontes.")
    parser.add_argument("--full-source", action="store_true", help="Gera também o ZIP opcional com fontes Blender.")
    parser.add_argument("--part-bytes", type=int, default=4_800_000, help="Limite estrito por ZIP independente; padrão 4.8 MB.")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    source, output = args.source.resolve(), args.output.resolve()
    if source == output or source in output.parents:
        raise ValueError("A saída deve ficar fora da pasta do projeto.")
    entries, excluded = collect(source)
    summary = {"source": str(source), "project_files": len(entries), "raw_bytes": sum(e.size for e in entries),
               "runtime_files": sum(e.runtime for e in entries), "runtime_bytes": sum(e.size for e in entries if e.runtime),
               "excluded": dict(collections.Counter(item["reason"] for item in excluded)),
               "part_limit_bytes_exclusive": args.part_bytes, "lossless": True}
    if not args.build:
        print(json.dumps({"dry_run": True, **summary, "build_command": "python3 tools/package_012.py --build"}, ensure_ascii=False, indent=2))
        return 0
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".omega012-package-", dir=output) as temporary:
        staging = Path(temporary)
        primary = staging / f"{BASE}-Jogo.zip"
        write_zip(primary, source, entries)
        artifacts = [verify_zip(primary, entries)]
        parts = partition(primary, entries, args.part_bytes)
        union: set[str] = set()
        for index, group in enumerate(parts, 1):
            target = staging / f"{BASE}-Parte-{index:02d}-de-{len(parts):02d}.zip"
            write_zip(target, source, group)
            artifact = verify_zip(target, group)
            if artifact["bytes"] >= args.part_bytes:
                raise ValueError(f"Parte acima do limite: {target.name}")
            names = {entry.path for entry in group}
            if union & names:
                raise ValueError("Arquivo de projeto duplicado entre as partes.")
            union.update(names)
            artifacts.append(artifact)
        if union != {entry.path for entry in entries}:
            raise ValueError("As partes não reconstituem todos os arquivos do projeto.")
        if args.full_source:
            full_entries, _ = collect(source, full_source=True)
            full_target = staging / f"{BASE}-Fontes-Completas.zip"
            write_zip(full_target, source, full_entries)
            artifacts.append(verify_zip(full_target, full_entries))
        # Refuse to publish a mixture of files from ongoing edits.
        final_entries, _ = collect(source)
        if final_entries != entries:
            raise ValueError("As fontes mudaram durante o empacotamento. Congele as edições e execute novamente.")
        if args.full_source and collect(source, full_source=True)[0] != full_entries:
            raise ValueError("As fontes Blender mudaram durante o empacotamento. Execute novamente após congelar as edições.")
        manifest = {"format": 1, "created_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
                    "prefix": PREFIX + "/", **summary, "part_count": len(parts),
                    "runtime_preserved_sha256": True, "parts_union_verified": True,
                    "artifacts": artifacts, "files": [dataclasses.asdict(entry) for entry in entries], "omitted": excluded}
        manifest_name = f"{BASE}-Manifesto.json"
        (staging / manifest_name).write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        (staging / f"{BASE}-SHA256SUMS.txt").write_text("".join(f"{item['sha256']}  {item['name']}\n" for item in artifacts) +
            f"{sha256_file(staging / manifest_name)}  {manifest_name}\n", encoding="utf-8")
        (staging / f"{BASE}-COMO-EXTRAIR.txt").write_bytes(NOTE)
        for target in staging.iterdir():
            os.replace(target, output / target.name)
        # Remove only stale part-count variants created by this tool.
        fresh_names = {item["name"] for item in artifacts}
        for stale in output.glob(f"{BASE}-Parte-*-de-*.zip"):
            if stale.name not in fresh_names:
                stale.unlink()
        print(json.dumps({"output": str(output), "manifest": manifest_name, **summary,
                          "part_count": len(parts), "verified": True, "artifacts": artifacts}, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError, zipfile.BadZipFile) as exc:
        print(f"Empacotamento interrompido: {exc}", file=sys.stderr)
        raise SystemExit(1)
