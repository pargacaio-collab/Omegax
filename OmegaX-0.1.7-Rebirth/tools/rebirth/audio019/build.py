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
# 0.1.9 revisão: alvo 1,5 dB mais baixo (com o nivelamento por audição) para o limitador
# quase não agir: menos "bloco" saturado na escopeta e na arma pesada.
base.LEVEL["weapon shot"] = (-12.5, -3.5)

# ---------------------------------------------------------------- 0.1.9 revisão: celular
# Alto-falante de celular não reproduz abaixo de ~150 Hz: grave forte ali só vira
# distorção ("estourado"). Cada categoria recebe um corte de graves seguro e os sons
# curtos de interface/itens/recarga perdem a aspereza acima de ~6 kHz.
SPEAKER_HIGHPASS = {
    "weapon shot": 70, "explosion": 70, "impact": 80, "weapon melee": 80, "projectile": 90,
    "zombie voice": 90, "footstep": 100, "movement": 100, "world": 100,
    "ambient loop": 100, "vehicle loop": 110,
    "ui": 140, "loot": 120, "consumable": 120, "weapon equip": 120, "weapon reload": 120,
    "weapon empty": 120, "hit marker": 140, "elimination": 120, "event": 70,
}
SOFT_HIGHS = {"ui", "loot", "consumable", "weapon equip", "weapon reload", "weapon empty", "hit marker"}


def speaker_safe(x, category):
    x = dsp.highpass(x, SPEAKER_HIGHPASS.get(category, 90), order=4)
    # bordas muito íngremes (saturação dos tiros) passavam do pico na reamostragem do mixer
    x = dsp.lowpass(x, 16000)
    if category in SOFT_HIGHS:
        # prateleira suave: ~-5 dB acima de 6 kHz e corte acima de 12 kHz (sem "agulha")
        x = x - 0.45 * dsp.highpass(x, 6000)
        x = dsp.lowpass(x, 12000)
        spectrum = np.abs(np.fft.rfft(x)) ** 2
        freqs = np.fft.rfftfreq(len(x), 1 / dsp.SR)
        if spectrum[freqs > 6000].sum() > 0.25 * spectrum.sum():
            # cliques metálicos muito brilhantes (recarga da SMG etc.): mais um corte
            x = dsp.lowpass(x, 8000)
    return x


def k_weight(x):
    """Pré-filtro de audibilidade (como o K-weighting da ITU-R BS.1770): graves contam
    menos e 2-8 kHz contam mais. Nivelar por ele evita agudos "mais altos" que o resto."""
    y = dsp.highpass(x, 100)
    return y + 0.58 * dsp.highpass(y, 1500)


def loudness_k(x, rms_db, ceiling_db):
    weighted = k_weight(x)
    frame = dsp.samples(0.02)
    frames = len(x) // frame
    if frames:
        blocks = weighted[:frames * frame].reshape(frames, frame)
        energies = np.sqrt(np.mean(blocks ** 2, axis=1))
        active = energies[energies >= np.max(energies) * 0.1]
        current = 20 * np.log10(np.sqrt(np.mean(active ** 2)) + 1e-12)
    else:
        current = 20 * np.log10(np.sqrt(np.mean(weighted ** 2)) + 1e-12)
    # um sinal de referência (ruído rosa médio) mede ~+1,2 dB a mais ponderado: manter
    # os alvos de RMS de sempre como referência perceptiva.
    x = x * 10 ** ((rms_db + 1.2 - current) / 20)
    # Nunca "achatar" o som no teto: se mais de 1,5% das amostras encostam no limite,
    # baixa 1 dB por vez (um som grave muito forte ficava um bloco distorcido).
    ceiling = 10 ** (ceiling_db / 20)
    for _ in range(10):
        if np.mean(np.abs(x) > ceiling * 0.85) <= 0.015:
            break
        x = x * 10 ** (-1.0 / 20)
    return _ceiling(x, ceiling_db)


def _ceiling(x, ceiling_db):
    ceiling = 10 ** (ceiling_db / 20)
    over = np.abs(x) > ceiling * 0.7
    if np.any(over):
        knee = ceiling * 0.7
        excess = np.abs(x[over]) - knee
        x[over] = np.sign(x[over]) * (knee + (ceiling - knee) * np.tanh(excess / (ceiling - knee)))
    return x


def render019(path):
    build, category, duration, loop = base.SOUNDS[path]
    import zlib
    r = dsp.Rand(zlib.crc32(path.encode()))
    if loop:
        crossfade = 0.25
        raw = dsp.fit(build(r, duration + crossfade), duration + crossfade)
        raw = speaker_safe(raw, category)
        x = dsp.loop_seamless(raw, crossfade)
    else:
        x = dsp.fit(build(r, duration), duration)
        x = speaker_safe(x, category)
        x = dsp.fade(x, 0.0015, min(0.03, duration * 0.12))
    x = dsp.fit(x, duration)
    x = x - np.mean(x)
    rms_db, ceiling = base.LEVEL[category]
    x = loudness_k(x, rms_db, ceiling)
    if not loop:
        x = base.release(x, base.RELEASE.get(category, 0.22))
    info = {"seconds": len(x) / dsp.SR, "rate": dsp.SR, "loop": loop, "category": category}
    info.update(dsp.stats(x))
    if loop:
        info["seam_delta"] = round(float(abs(x[0] - x[-1])), 6)
    return x, info


base.render = render019

# 0.1.9: armas novas e Granada de Impulso herdam categoria/duração de um par existente.
NEW_019 = {
    "audio/weapons/dmr_shot.wav": "audio/weapons/rifle_shot.wav",
    "audio/weapons/tactical_shotgun_shot.wav": "audio/weapons/shotgun_shot.wav",
    "audio/weapons/compact_smg_shot.wav": "audio/weapons/smg_shot.wav",
    "audio/weapons/dmr_empty.wav": "audio/weapons/rifle_empty.wav",
    "audio/weapons/tactical_shotgun_empty.wav": "audio/weapons/shotgun_empty.wav",
    "audio/weapons/compact_smg_empty.wav": "audio/weapons/smg_empty.wav",
    "audio/weapons/dmr_reload.wav": "audio/weapons/rifle_reload.wav",
    "audio/weapons/tactical_shotgun_reload.wav": "audio/weapons/shotgun_reload.wav",
    "audio/weapons/compact_smg_reload.wav": "audio/weapons/smg_reload.wav",
    "audio/omega_014/equip_dmr.wav": "audio/omega_014/equip_rifle.wav",
    "audio/omega_014/equip_tactical_shotgun.wav": "audio/omega_014/equip_shotgun.wav",
    "audio/omega_014/equip_compact_smg.wav": "audio/omega_014/equip_smg.wav",
    "audio/loot_011/impulse_burst.wav": "audio/loot_011/grenade_explode.wav",
}
for path, twin in NEW_019.items():
    base.SOUNDS[path] = base.SOUNDS[twin]
# A duração da escopeta tática/rifle de precisão segue o caráter (mais curtas/longas que o par).
_b, _c, _d, _l = base.SOUNDS["audio/weapons/dmr_shot.wav"]
base.SOUNDS["audio/weapons/dmr_shot.wav"] = (_b, _c, max(_d, 0.75), _l)
# Cada arma tem um disparo de duração própria (o jogo distingue as armas também por isso).
_b, _c, _d, _l = base.SOUNDS["audio/weapons/compact_smg_shot.wav"]
base.SOUNDS["audio/weapons/compact_smg_shot.wav"] = (_b, _c, round(_d * 0.82, 3), _l)  # mais seca e curta
_b, _c, _d, _l = base.SOUNDS["audio/weapons/tactical_shotgun_shot.wav"]
base.SOUNDS["audio/weapons/tactical_shotgun_shot.wav"] = (_b, _c, round(_d * 0.88, 3), _l)  # semiautomática, cauda menor

# 0.2.0: a mochila precisa de um pouco mais de tempo que o bipe antigo (zíper + tecido).
for _path, _seconds in (("audio/omega_014/inventory_open.wav", 0.36), ("audio/omega_014/inventory_close.wav", 0.32)):
    _b, _c, _d, _l = base.SOUNDS[_path]
    base.SOUNDS[_path] = (_b, _c, _seconds, _l)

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
    # 0.2.2: estes sons vêm de tools/rebirth/audio022/hotfix_022.py (síntese nova);
    # rode aquele gerador depois deste. Aqui eles não são refeitos.
    _hf_spec = importlib.util.spec_from_file_location("hotfix_022", os.path.join(HERE, "..", "audio022", "hotfix_022.py"))
    _hf = importlib.util.module_from_spec(_hf_spec)
    _hf_spec.loader.exec_module(_hf)
    for path in base.SOUNDS:
        if only and only not in path:
            continue
        if path in _hf.SOUNDS:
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
    # Mantém também as entradas geradas por outros geradores (0.2.1 natureza, 0.2.2 hotfix).
    manifest["files"] = [entries[p] for p in base.SOUNDS if p in entries] + [e for p, e in entries.items() if p not in base.SOUNDS]
    json.dump(manifest, open(manifest_path, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(len(manifest["files"]), "sons no manifesto;", len(cc0.RECIPES), "de gravações CC0")


if __name__ == "__main__":
    main(sys.argv)
