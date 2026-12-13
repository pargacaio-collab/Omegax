#!/usr/bin/env python3
"""New soft wood heel/sole contacts; writes only four footstep WAVs and manifests.

No source recording or old waveform is sampled. Requires Python 3 and numpy.
Use --check to prove unrelated 0.1.5 sounds remain byte-identical. The subsequent
water patch has its own generator and independent waveform/hash checks.
"""
from pathlib import Path
import argparse
import hashlib
import json
import math
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
BASELINE = ROOT.parent / "Omega-X-0.1.5"
RATE = 22050
PATHS = [f"audio/wood_step_{i}.wav" for i in range(1, 5)]
SOURCE = "tools/generate_wood_steps_015_patch.py; newly synthesized damped heel pressure, rubber sole friction and short floor contact; no old audio sampled"

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def synthesize(index):
    duration = [.178, .188, .198, .208][index - 1]
    count = round(duration * RATE)
    t = np.arange(count) / RATE
    rng = np.random.default_rng(0x51F7B310 + index * 9143)
    def grain(width):
        kernel = np.hanning(width)
        kernel /= kernel.sum()
        raw = rng.uniform(-1, 1, count + width - 1)
        data = np.convolve(raw, kernel, mode="valid")
        return data / max(.00001, np.std(data))
    # Two rounded contacts, with no long bright ring or hinge-like chirp.
    heel_attack = .005 + index * .0004
    heel_env = (1 - np.exp(-t / heel_attack)) * np.exp(-t / (.020 + index * .001))
    sole_time = np.maximum(0, t - (.035 + index * .002))
    sole_env = np.where(t > .035 + index * .002,
                        (1 - np.exp(-sole_time / .009)) * np.exp(-sole_time / .023), 0)
    body = np.sin(math.tau * (68 + index * 3) * t) * np.exp(-t / .020)
    floor = np.sin(math.tau * (143 + index * 7) * t) * np.exp(-t / .014)
    data = heel_env * grain(23) * .31 + sole_env * grain(15) * .19
    data += body * np.minimum(1, t / .004) * .075 + floor * np.minimum(1, t / .003) * .025
    fade = np.minimum(1, t / .003) * np.minimum(1, (duration - t) / .025)
    fade[-1] = 0
    data *= fade
    data -= data.sum() / fade.sum() * fade
    data *= .59 / np.max(np.abs(data))
    return np.rint(data * 32767).astype("<i2")

def generate():
    entries = []
    prior = json.loads((ROOT / "audio/ORIGINAL_SFX_015.json").read_text())
    previous_entries = {entry["file"]: entry for entry in prior["files"]}
    for index, relative in enumerate(PATHS, 1):
        path = ROOT / relative
        pcm = synthesize(index)
        with wave.open(str(path), "wb") as output:
            output.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
            output.writeframes(pcm.tobytes())
        previous = BASELINE / relative
        entry = {**previous_entries.get(relative, {}), "file": relative,
                 "seconds": len(pcm) / RATE, "sha256": digest(path),
                 "previous_014_sha256": previous_entries.get(relative, {}).get("previous_014_sha256"),
                 "previous_015_sha256": digest(previous) if previous.exists() else None,
                 "bytes": path.stat().st_size,
                 "layers": ["rounded low heel pressure", "filtered rubber sole friction", "brief damped timber floor body"],
                 "loop": False, "peak_dbfs": round(20 * math.log10(.59), 3),
                 "rms_dbfs": round(20 * math.log10(np.sqrt(np.mean(pcm.astype(float) ** 2)) / 32767), 3),
                 "dc_offset": round(float(pcm.mean()) / 32767, 8), "seam_delta": 0,
                 "category": "movement wood", "source": SOURCE}
        entries.append(entry)
    # Update affected entries only; all other bank identities and proofs remain intact.
    for relative in ["audio/ORIGINAL_SFX_015.json", "audio/ORIGINAL_FOLEY_010.json"]:
        path = ROOT / relative
        manifest = json.loads(path.read_text())
        replacements = {entry["file"]: entry for entry in entries}
        result = []
        for entry in manifest["files"]:
            result.append(replacements.pop(entry["file"], entry))
        result.extend(replacements.values())
        manifest["files"] = result
        manifest["wood_patch_source"] = SOURCE
        path.write_text(json.dumps(manifest, indent=2) + "\n")
    (ROOT / "audio/WOOD_STEPS_015_PATCH.json").write_text(json.dumps({
        "version": "0.1.5-Patch", "source": SOURCE,
        "format": "PCM signed 16-bit mono 22050 Hz", "files": entries,
        "scope": "Only wood_step_1..4.wav written here; subsequent water patch has separate manifest; unrelated audio unchanged",
        "listening": "No subjective audition performed in this environment"}, indent=2) + "\n")
    check()

def check():
    manifest = json.loads((ROOT / "audio/WOOD_STEPS_015_PATCH.json").read_text())
    hashes = set()
    for entry in manifest["files"]:
        path = ROOT / entry["file"]
        assert digest(path) == entry["sha256"]
        assert entry["sha256"] not in hashes
        hashes.add(entry["sha256"])
        if (BASELINE / entry["file"]).exists():
            assert digest(BASELINE / entry["file"]) != digest(path), "Old wood waveform retained"
        with wave.open(str(path)) as source:
            assert (source.getnchannels(), source.getsampwidth(), source.getframerate()) == (1, 2, RATE)
            pcm = np.frombuffer(source.readframes(source.getnframes()), dtype="<i2").astype(float)
        assert pcm[0] == pcm[-1] == 0
        assert max(abs(pcm)) < 20000 and abs(pcm.mean()) < 1
        assert .16 < len(pcm) / RATE < .22
    preserved = 0
    for path in (BASELINE / "audio").rglob("*"):
        if path.suffix.lower() not in [".wav", ".ogg", ".mp3"]: continue
        relative = str(path.relative_to(BASELINE))
        water_patch = (ROOT / "audio/WATER_STEPS_015_PATCH.json").exists()
        if relative in PATHS or (water_patch and relative in [f"audio/water_step_{i}.wav" for i in range(1, 5)]): continue
        assert digest(ROOT / relative) == digest(path), "Unrelated audio changed: " + relative
        preserved += 1
    print(f"PASS: four new soft wood variants; {preserved} other audio assets byte-identical to 0.1.5")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    if parser.parse_args().check: check()
    else: generate()
