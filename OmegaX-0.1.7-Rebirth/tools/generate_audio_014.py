#!/usr/bin/env python3
"""Omega X 0.1.4 original layered PCM library (no external samples).

Offline only: deterministic friction noise, pressure bodies, inharmonic resonances,
cloth, and musical intervals. Existing weapon/wood/water/menu recordings remain in
their original folders. Run from any directory; manifest records actual WAV bytes.
"""
from __future__ import annotations

import hashlib
import json
import math
from pathlib import Path
import random
import struct
import wave

RATE = 22050
ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "audio" / "omega_014"
MANIFEST: list[dict] = []


def rng_for(name: str) -> random.Random:
    return random.Random(int.from_bytes(hashlib.sha256(name.encode()).digest()[:8], "little"))


def buffer(seconds: float) -> list[float]:
    return [0.0] * round(seconds * RATE)


def layer(data: list[float], start: float, duration: float, level: float,
          frequency: float, noise: float, seed: str, decay: float = 5.5,
          lowpass: float = 0.22, sweep: float = 0.0) -> None:
    rng = rng_for(seed)
    low = 0.0
    offset = round(start * RATE)
    for n in range(round(duration * RATE)):
        i = offset + n
        if i >= len(data):
            break
        t = n / RATE
        raw = rng.uniform(-1, 1)
        low += lowpass * (raw - low)
        # Fast but click-free attack, decaying pressure and non-harmonic body.
        env = min(1.0, t / 0.002) * math.exp(-decay * t / duration)
        tone = math.sin(math.tau * (frequency * t + sweep * t * t))
        tone += 0.34 * math.sin(math.tau * frequency * 1.731 * t)
        grain = low * 2.4 + (raw - low) * 0.12
        data[i] += level * env * (tone * (1 - noise) + grain * noise)


def write(name: str, data: list[float], description: str, loop: bool = False) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    mean = sum(data) / len(data)
    data = [math.tanh((v - mean) * 1.15) for v in data]
    if loop:
        # Circular crossfade joins the last 60 ms onto the start without silence.
        count = round(0.06 * RATE)
        for n in range(count):
            weight = n / (count - 1)
            joined = data[-count + n] * (1 - weight) + data[n] * weight
            data[n] = joined
        data = data[:-count]
        data[-1] = data[0]
    else:
        for n in range(len(data)):
            fade = max(0.0, min(1.0, n / (RATE * .002), (len(data) - 1 - n) / (RATE * .018)))
            data[n] *= fade
    scale = 0.76 * 32767 / max(0.00001, max(abs(v) for v in data))
    pcm = struct.pack("<%dh" % len(data), *(round(v * scale) for v in data))
    path = OUT / (name + ".wav")
    with wave.open(str(path), "wb") as stream:
        stream.setnchannels(1)
        stream.setsampwidth(2)
        stream.setframerate(RATE)
        stream.writeframes(pcm)
    MANIFEST.append({"file": str(path.relative_to(ROOT)), "seconds": len(data) / RATE,
                     "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                     "layers": description, "loop": loop})


def foley() -> None:
    for surface, freq, noise, length, lp in [
        ("dirt", 95, .92, .28, .10), ("stone", 220, .62, .24, .30),
        ("metal", 460, .25, .34, .45)]:
        for variant in range(1, 4):
            name = f"{surface}_step_{variant}"
            data = buffer(length)
            layer(data, 0, .12, .8, 75 + variant * 5, .45, name + "heel", lowpass=.08)
            layer(data, .014, length - .02, .56, freq * (1 + variant * .035), noise,
                  name + "grain", decay=5, lowpass=lp)
            layer(data, .065, .1, .19, freq * 2.17, noise, name + "toe", decay=6, lowpass=lp)
            write(name, data, "heel pressure, material friction, toe contact")
    for index, surface in enumerate(["grass", "dirt", "stone", "wood", "metal", "water"]):
        name = "slide_" + surface
        data = buffer(.43)
        layer(data, 0, .43, .65, [140, 95, 260, 160, 530, 320][index],
              [.98, .98, .80, .70, .32, .94][index], name, decay=1.5,
              lowpass=[.17, .09, .36, .19, .48, .045][index])
        for j in range(5):
            layer(data, .03 + j * .07, .05, .12, 80 + j * 70, .6, name + str(j))
        write(name, data, "sustained material scrape, granular contact pulses")
    data = buffer(.23)
    layer(data, 0, .21, .4, 180, 1, "crouchcloth", decay=3, lowpass=.07)
    layer(data, .10, .10, .24, 680, .8, "crouchstrap", decay=5)
    write("crouch_cloth", data, "cloth friction and harness tension")


def equipment() -> None:
    for index, weapon in enumerate(["melee", "rifle", "smg", "shotgun", "sniper", "heavy"]):
        name = "equip_" + weapon
        data = buffer(.34 + index * .025)
        layer(data, 0, .16, .35, 130, .97, name + "cloth", lowpass=.08)
        layer(data, .055, .13, .6, 510 - index * 51, .35, name + "latch", decay=7)
        layer(data, .14 + index * .017, .15, .5, 880 - index * 70, .23, name + "rack", decay=8)
        write(name, data, "grip cloth, category-sized latch, mechanical rack")
    for index, surface in enumerate(["stone", "wood", "metal", "dirt", "water"]):
        name = "impact_" + surface
        data = buffer(.26 + index * .025)
        layer(data, 0, .045, .8, 430, .88, name + "contact", decay=7)
        layer(data, .008, len(data) / RATE - .01, .7, [390, 170, 1250, 75, 230][index],
              [.72, .54, .18, .98, .93][index], name + "tail", decay=5,
              lowpass=[.4, .15, .5, .07, .04][index], sweep=-80 if surface == "water" else 0)
        write(name, data, "projectile contact and material-specific resonance/debris")
    data = buffer(.19)
    layer(data, 0, .19, .4, 1650, .85, "bulletwhiz", decay=2, lowpass=.14, sweep=-4000)
    write("bullet_whiz", data, "pitched air displacement and narrow friction hiss")


def flight() -> None:
    for name, freq in [("flight_deploy", 230), ("flight_retract", 340)]:
        data = buffer(.68 if name.endswith("deploy") else .44)
        length = len(data) / RATE
        layer(data, 0, .16, .7, 740, .37, name + "latch", decay=8)
        layer(data, .04, length - .05, .62, freq, .96, name + "canopy", decay=2.5, lowpass=.065)
        layer(data, .16, .19, .28, 110, .7, name + "tension", decay=3)
        write(name, data, "harness latch, canopy fabric, tensioned frame")
    for name in ["flight_fall_wind", "flight_glide_wind", "flight_ship_engine"]:
        duration = 3.06
        data = buffer(duration)
        rng = rng_for(name)
        low = 0.0
        for i in range(len(data)):
            t = i / RATE
            raw = rng.uniform(-1, 1)
            low += (.026 if "fall" in name else .012) * (raw - low)
            if "engine" in name:
                motor = sum(math.sin(math.tau * hz * t) * gain for hz, gain in
                            [(52, .35), (104, .17), (156, .07), (323, .035)])
                data[i] = motor * (1 + .08 * math.sin(math.tau * 4 * t)) + low * .9
            else:
                gust = .8 + .2 * math.sin(math.tau * 2 * t / 3)
                data[i] = low * gust * 2.7 + (raw - low) * (.045 if "fall" in name else .018)
                if "glide" in name:
                    data[i] += math.sin(math.tau * 112 * t) * .024 * (1 + math.sin(math.tau * 3 * t))
        write(name, data, "filtered turbulent air and pressure modulation" if "wind" in name else
              "four engine harmonics, rotor modulation, filtered exhaust", loop=True)
    data = buffer(.45)
    layer(data, 0, .35, .8, 62, .55, "flightlandthump", decay=5, lowpass=.06)
    layer(data, .035, .35, .35, 160, .97, "flightlandcloth", decay=4, lowpass=.1)
    write("flight_land", data, "body landing pressure and canopy settling")


def cues() -> None:
    specs = {
        "ui_error": ([310, 230], .24), "inventory_open": ([640, 900], .20),
        "inventory_close": ([900, 520], .18), "item_drop": ([420, 190], .25),
        "heal_start": ([270, 405], .4), "heal_complete": ([440, 660, 880], .62),
        "shield_start": ([360, 720], .42), "shield_complete": ([520, 780, 1040], .65),
        "storm_warning": ([146, 155, 220], 1.1), "match_start": ([330, 440, 660], .95),
        "defeat": ([330, 294, 220, 165], 1.3), "xp_gain": ([660, 880], .24),
        "level_up": ([440, 554.37, 659.25, 880], 1.15)}
    for name, (notes, duration) in specs.items():
        data = buffer(duration)
        for n, note in enumerate(notes):
            start = n * duration * .40 / len(notes)
            layer(data, start, duration - start, .45, note, .025, name + str(n), decay=5)
        if "inventory" in name or name == "item_drop":
            layer(data, 0, duration * .75, .35, 190, .9, name + "cloth", decay=4, lowpass=.1)
        write(name, data, "layered interval cue with softened transients")
    for name in ["ambient_birds", "ambient_insects"]:
        data = buffer(1.65 if "birds" in name else 1.2)
        rng = rng_for(name)
        for n in range(6 if "birds" in name else 13):
            layer(data, n * (.24 if "birds" in name else .08), .16 if "birds" in name else .06,
                  .18, rng.uniform(1700, 2600) if "birds" in name else 4100,
                  .045, name + str(n), decay=2, sweep=1900 if n % 2 else -1600)
        write(name, data, "original stylized chirps; synthetic, no animal recordings")


def main() -> None:
    foley()
    equipment()
    flight()
    cues()
    manifest = {"version": "0.1.4", "author": "Omega X project original synthesis",
                "source": "tools/generate_audio_014.py; deterministic synthesis, no external samples",
                "format": "PCM signed 16-bit mono 22050 Hz", "files": MANIFEST}
    (OUT / "ORIGINAL.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Generated {len(MANIFEST)} original WAVs, {sum((ROOT / a['file']).stat().st_size for a in MANIFEST):,} bytes")


if __name__ == "__main__":
    main()
