"""Omega X 0.1.9 — banco de efeitos com gravações reais CC0 + síntese onde ela funciona melhor.

Uso (na raiz do projeto Godot):
    python tools/rebirth/audio019/build.py            # gera tudo e o manifesto audio/SFX_018.json
    python tools/rebirth/audio019/build.py door       # só arquivos cujo caminho contém "door"

Os desenhos de tools/rebirth/audio019/cc0.py (armas, passos, casas, portas, interface,
nave, explosão, zumbis...) substituem os sintetizados da 0.1.8; o restante (marcadores
de acerto, eventos de partida, tempestade, vento, oceano, deslizes) continua com a
síntese do tools/rebirth/audio018. Nomes, durações e o pipeline de nível/loops são os
mesmos, então o jogo não precisa de nenhuma mudança de código.
"""
from __future__ import annotations

import hashlib
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "audio018"))
sys.path.append(HERE)

import importlib.util  # noqa: E402

_spec = importlib.util.spec_from_file_location("audio018_build", os.path.join(HERE, "..", "audio018", "build.py"))
base = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(base)
import cc0  # noqa: E402
import dsp  # noqa: E402
import numpy as np  # noqa: E402


def active_rms_db(x) -> float:
    """RMS das partes audíveis (quadros de 20 ms acima de -20 dB do mais forte): a mesma
    medida usada no nivelamento. Gravações curtas dentro de um arquivo mais longo não
    parecem "mais baixas" por causa do silêncio no fim."""
    frame = dsp.samples(0.02)
    frames = len(x) // frame
    blocks = np.asarray(x[:frames * frame]).reshape(frames, frame)
    energies = np.sqrt(np.mean(blocks ** 2, axis=1))
    active = energies[energies >= np.max(energies) * 0.1]
    return round(float(20 * np.log10(np.sqrt(np.mean(active ** 2)) + 1e-12)), 3)

# Tiros gravados têm picos curtos: com teto de -0,8 dBFS a reamostragem do mixer
# chegava a 0,97 (quase estouro). -2,5 dBFS deixa folga (a saturação "quadrada" dos tiros faz a interpolação passar do pico) sem mudar o RMS alvo.
base.LEVEL["weapon shot"] = (base.LEVEL["weapon shot"][0], -2.5)

for path, recipe in cc0.RECIPES.items():
    _, category, duration, loop = base.SOUNDS[path]
    base.SOUNDS[path] = (recipe, category, duration, loop)


def main(argv):
    root = os.getcwd()
    if not os.path.exists(os.path.join(root, "project.godot")):
        raise SystemExit("Rode na raiz do projeto Godot (onde fica project.godot).")
    only = argv[1] if len(argv) > 1 else ""
    manifest_path = os.path.join(root, "audio", "SFX_018.json")
    previous = json.load(open(manifest_path, encoding="utf-8")) if os.path.exists(manifest_path) else {"files": []}
    entries = {e["file"]: e for e in previous.get("files", [])}
    manifest = {
        "version": "0.1.9",
        "generator": "tools/rebirth/audio019/build.py",
        "source": "Gravações reais CC0/domínio público (Kenney, Warfork, Ben Burnes e pacotes CC0; "
                  "fontes e SHA-256 em tools/rebirth/audio019/sources_019.py, licenças em audio/LICENSES.txt) "
                  "para %d efeitos; síntese original (tools/rebirth/audio018) para os demais." % len(cc0.RECIPES),
        "format": "PCM 16-bit mono 44100 Hz",
        "files": [],
    }
    for path in base.SOUNDS:
        if only and only not in path:
            continue
        x, info = base.render(path)
        target = os.path.join(root, path)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        dsp.write_wav(target, x)
        data = open(target, "rb").read()
        info["active_rms_dbfs"] = active_rms_db(x)
        info.update({"file": path, "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
                     "origin": "cc0" if path in cc0.RECIPES else "synth"})
        entries[path] = info
        print(f"{path:58s} {info['origin']:5s} {info['seconds']:.3f}s pico {info['peak_dbfs']:6.1f} rms {info['rms_dbfs']:6.1f}")
    manifest["files"] = [entries[p] for p in base.SOUNDS if p in entries]
    json.dump(manifest, open(manifest_path, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(len(manifest["files"]), "sons no manifesto;", len(cc0.RECIPES), "de gravações CC0")


if __name__ == "__main__":
    main(sys.argv)
