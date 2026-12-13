#!/usr/bin/env python3
"""Original layered Omega X weapon sounds. Standard library, no external samples.

Run once offline; gameplay only loads the compact PCM16 mono assets. A short
attack, noise filtered in several bands, pitched body, mechanics and reflections
give each fictional weapon its own character without harsh full-scale peaks.
"""
from __future__ import annotations

import hashlib
import math
from pathlib import Path
import random
import struct
import wave

RATE = 22050
OUT = Path(__file__).resolve().parents[1] / "audio" / "weapons"
PROFILES = {
    # shot length, bass frequency, bass decay, noisy crack, reflection strength
    "rifle": (0.30, 105.0, 20.0, 0.90, 0.14),
    "smg": (0.19, 155.0, 33.0, 0.78, 0.07),
    "shotgun": (0.48, 64.0, 12.0, 1.00, 0.22),
    "sniper": (0.58, 79.0, 11.0, 1.18, 0.28),
    "heavy": (0.35, 88.0, 16.0, 0.93, 0.17),
}
RELOAD_TIMES = {"rifle": 1.6, "smg": 2.0, "shotgun": 3.2, "sniper": 3.4, "heavy": 4.4, "melee": 0.5}


def seeded(key: str) -> random.Random:
    return random.Random(int.from_bytes(hashlib.sha256(key.encode()).digest()[:8], "little"))


def write(name: str, values: list[float], peak: float = 0.88) -> None:
    # Remove DC, soften both ends and retain fixed headroom after normalization.
    mean = sum(values) / len(values)
    shaped = []
    for i, value in enumerate(values):
        fade = min(1.0, i / (RATE * 0.0007), (len(values) - 1 - i) / (RATE * 0.008))
        shaped.append(math.tanh((value - mean) * 1.2) * max(0.0, fade))
    scale = peak * 32767.0 / max(max(abs(x) for x in shaped), 0.0001)
    pcm = [round(x * scale) for x in shaped]
    OUT.mkdir(exist_ok=True, parents=True)
    with wave.open(str(OUT / name), "wb") as stream:
        stream.setnchannels(1)
        stream.setsampwidth(2)
        stream.setframerate(RATE)
        stream.writeframes(struct.pack("<" + "h" * len(pcm), *pcm))


def shot(kind: str) -> None:
    duration, bass, decay, crack, echo = PROFILES[kind]
    rng = seeded(kind + "shot")
    data = []
    low = 0.0
    bass_noise = 0.0
    for i in range(round(duration * RATE)):
        t = i / RATE
        noise = rng.uniform(-1.0, 1.0)
        low += 0.18 * (noise - low)
        bass_noise += 0.036 * (noise - bass_noise)
        # Band-limited pressure thump, broad dry crack and a quick mechanical snap.
        body = math.sin(2.0 * math.pi * (bass * t + 0.6 * (1 - math.exp(-t * 22))))
        body *= math.exp(-decay * t) * 0.34
        punch = bass_noise * math.exp(-decay * t) * 2.2
        snap = (noise - low) * math.exp(-t * (60 if kind == "shotgun" else 100)) * crack
        air = low * math.exp(-t * 25) * 0.5
        mechanism = math.sin(2 * math.pi * 1350 * t) * math.exp(-t * 140) * 0.09
        data.append(body + punch + snap + air + mechanism)
    dry = data[:]
    # Two very short outdoor reflections add scale, without a looping reverb bus.
    for delay, weight in [(0.027, echo), (0.061, echo * 0.5)]:
        offset = round(delay * RATE)
        for i in range(offset, len(data)):
            data[i] += dry[i - offset] * weight
    if kind in ("shotgun", "sniper"):
        mechanical_event(data, 0.20 if kind == "shotgun" else 0.30, 0.08, 0.18, 650, rng)
    write(kind + "_shot.wav", data)


def mechanical_event(data: list[float], start: float, length: float, level: float, tone: float, rng: random.Random) -> None:
    offset = round(start * RATE)
    previous = 0.0
    for j in range(round(length * RATE)):
        t = j / RATE
        raw = rng.uniform(-1.0, 1.0)
        previous += 0.40 * (raw - previous)
        envelope = min(t / 0.001, 1.0) * math.exp(-7 * t / length)
        # Inharmonic partials sound like a light fictional mechanism, not a beep.
        tone_part = math.sin(2 * math.pi * tone * t) * 0.20
        tone_part += math.sin(2 * math.pi * tone * 1.43 * t) * 0.12
        sample = (previous * 0.8 + tone_part) * envelope * level
        if offset + j < len(data):
            data[offset + j] += sample


def reload_and_empty(kind: str, index: int) -> None:
    rng = seeded(kind + "reload")
    duration = RELOAD_TIMES[kind]
    data = [0.0] * round(duration * RATE)
    tone = 520.0 + index * 57
    # Magazine out, cloth/grip motion, magazine insert and bolt/slide closure.
    events = [(0.015, 0.06, 0.8, tone), (duration * 0.18, 0.13, 0.38, tone * 0.45),
              (duration * 0.57, 0.09, 0.9, tone * 0.8),
              (duration * 0.82, 0.12, 1.0, tone * 1.15),
              (duration * 0.89, 0.055, 0.5, tone * 1.72)]
    if kind == "shotgun":
        events = [(0.02, 0.07, 0.7, tone)] + [
            (duration * fraction, 0.095, 0.8, tone * (0.75 + fraction * 0.2))
            for fraction in (0.25, 0.43, 0.61, 0.79)]
        events.append((duration * 0.90, 0.12, 0.95, tone * 0.6))
    for event in events:
        mechanical_event(data, *event, rng)
    write(kind + "_reload.wav", data, 0.72)
    click = [0.0] * round((0.13 if kind != "melee" else 0.11) * RATE)
    mechanical_event(click, 0.003, 0.045, 0.9, tone * 1.7, rng)
    mechanical_event(click, 0.035, 0.025, 0.24, tone * 0.8, rng)
    write(kind + "_empty.wav", click, 0.66)


def melee() -> None:
    rng = seeded("melee swing")
    data = []
    previous = 0.0
    for i in range(round(RATE * 0.32)):
        t = i / RATE
        raw = rng.uniform(-1, 1)
        previous += 0.22 * (raw - previous)
        whoosh = math.exp(-((t - 0.12) / 0.06) ** 2)
        data.append(previous * whoosh + math.sin(2 * math.pi * 100 * t) * whoosh * 0.06)
    mechanical_event(data, 0.185, 0.10, 0.4, 150, rng)
    write("melee_shot.wav", data, 0.75)


def main() -> None:
    for kind in PROFILES:
        shot(kind)
    melee()
    for index, kind in enumerate(RELOAD_TIMES):
        reload_and_empty(kind, index)
    print(f"Generated 18 original mono PCM16 {RATE} Hz sounds in {OUT}")


if __name__ == "__main__":
    main()
