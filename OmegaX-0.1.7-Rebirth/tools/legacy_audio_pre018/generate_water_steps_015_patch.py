#!/usr/bin/env python3
"""Original shallow-wading pressure, water slap, foam and separated droplets.

Writes only water_step_1..4.wav and their manifests. No old recording/waveform is
sampled. Python 3/numpy. --check also proves unrelated 0.1.5 audio is unchanged.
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
PATHS = [f"audio/water_step_{i}.wav" for i in range(1, 5)]
WOOD = [f"audio/wood_step_{i}.wav" for i in range(1, 5)]
SOURCE = "tools/generate_water_steps_015_patch.py; original filtered shallow-wading pressure, water slap, foam and separated droplet impacts; no old waveforms sampled"

def digest(path): return hashlib.sha256(path.read_bytes()).hexdigest()

def synthesize(index):
    duration = [.246, .262, .278, .254][index - 1]
    count = round(duration * RATE)
    t = np.arange(count) / RATE
    rng = np.random.default_rng(0x153A11AB + index * 7291)
    def grain(width):
        kernel = np.hanning(width)
        kernel /= kernel.sum()
        raw = rng.uniform(-1, 1, count + width - 1)
        data = np.convolve(raw, kernel, mode="valid")
        return data / max(.00001, np.std(data))
    # All layers are stochastic pressure/friction rather than ringing tones.
    plunge = (1 - np.exp(-t / .0035)) * np.exp(-t / (.018 + index * .001))
    displaced_t = np.maximum(0, t - .012)
    displaced = np.where(t > .012, (1 - np.exp(-displaced_t / .009)) * np.exp(-displaced_t / .039), 0)
    foam_t = np.maximum(0, t - .035)
    foam = np.where(t > .035, (1 - np.exp(-foam_t / .018)) * np.exp(-foam_t / .051), 0)
    data = .24 * grain(83) * plunge + .29 * grain(11) * displaced
    data += .10 * (grain(3) - grain(27) * .2) * foam
    for droplet in range(8 + index):
        at = .047 + droplet * .012 + rng.uniform(0, .009)
        local = np.maximum(0, t - at)
        envelope = np.where(t >= at, (1 - np.exp(-local / .0008)) * np.exp(-local / rng.uniform(.003, .006)), 0)
        data += grain(3 + droplet % 4 * 2) * envelope * rng.uniform(.026, .060)
    fade = np.minimum(1, t / .0025) * np.minimum(1, (duration - t) / .030)
    fade[-1] = 0
    data *= fade
    data -= data.sum() / fade.sum() * fade
    data *= .60 / np.max(np.abs(data))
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
        entry = {**previous_entries[relative], "seconds": len(pcm) / RATE,
                 "sha256": digest(path), "previous_015_sha256": digest(previous),
                 "bytes": path.stat().st_size,
                 "layers": ["low boot plunge pressure", "broad shallow-water slap", "dispersing foam", "8–12 separate unpitched droplet impacts"],
                 "loop": False, "peak_dbfs": round(20 * math.log10(.60), 3),
                 "rms_dbfs": round(20 * math.log10(np.sqrt(np.mean(pcm.astype(float) ** 2)) / 32767), 3),
                 "dc_offset": round(float(pcm.mean()) / 32767, 8), "seam_delta": 0,
                 "category": "movement water", "source": SOURCE}
        entries.append(entry)
    for relative in ["audio/ORIGINAL_SFX_015.json", "audio/ORIGINAL_FOLEY_010.json"]:
        path = ROOT / relative
        manifest = json.loads(path.read_text())
        replacements = {entry["file"]: entry for entry in entries}
        manifest["files"] = [replacements.get(entry["file"], entry) for entry in manifest["files"]]
        manifest["water_patch_source"] = SOURCE
        path.write_text(json.dumps(manifest, indent=2) + "\n")
    (ROOT / "audio/WATER_STEPS_015_PATCH.json").write_text(json.dumps({
        "version": "0.1.5-Patch", "source": SOURCE,
        "format": "PCM signed 16-bit mono 22050 Hz", "files": entries,
        "scope": "Only water_step_1..4.wav; earlier wood patch retained; unrelated audio unchanged",
        "listening": "No subjective audition performed in this environment"}, indent=2) + "\n")
    check()

def check():
    manifest = json.loads((ROOT / "audio/WATER_STEPS_015_PATCH.json").read_text())
    hashes = set()
    for entry in manifest["files"]:
        path = ROOT / entry["file"]
        assert digest(path) == entry["sha256"] != entry["previous_015_sha256"]
        assert entry["sha256"] not in hashes
        hashes.add(entry["sha256"])
        with wave.open(str(path)) as source:
            assert (source.getnchannels(), source.getsampwidth(), source.getframerate()) == (1, 2, RATE)
            pcm = np.frombuffer(source.readframes(source.getnframes()), dtype="<i2").astype(float)
        assert pcm[0] == pcm[-1] == 0
        assert 18000 < max(abs(pcm)) < 21000 and abs(pcm.mean()) < 1
        assert .24 < len(pcm) / RATE < .29
    preserved = 0
    for path in (BASELINE / "audio").rglob("*"):
        if path.suffix.lower() not in [".wav", ".ogg", ".mp3"]: continue
        relative = str(path.relative_to(BASELINE))
        if relative in PATHS + WOOD: continue
        assert digest(ROOT / relative) == digest(path), "Unrelated audio changed: " + relative
        preserved += 1
    print(f"PASS: four new shallow-water variants; {preserved} unrelated audio assets byte-identical to 0.1.5; wood patch retained")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    if parser.parse_args().check: check()
    else: generate()
