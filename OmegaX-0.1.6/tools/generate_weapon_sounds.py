#!/usr/bin/env python3
"""Gera somente recarga e clique seco originais; preserva o tiro existente.

Python padrão, amostras PCM16 mono/22050 Hz. O volume final no jogo é -24 dB
(-27 dB para o clique). Não são gravações ou assets de terceiros.
"""
from pathlib import Path
import math
import random
import struct
import wave

RATE = 22050
OUTPUT = Path(__file__).resolve().parents[1] / "audio"


def write_sound(filename, duration, events):
    rng = random.Random(4004)
    samples = [0.0] * round(duration * RATE)
    for start, length, level, tone in events:
        count = round(length * RATE)
        offset = round(start * RATE)
        previous = 0.0
        for index in range(count):
            t = index / RATE
            # Ataque curto suavizado e decaimento para evitar estalos digitais.
            envelope = min(t / 0.0015, 1.0) * math.exp(-6.0 * index / count)
            raw = rng.uniform(-1.0, 1.0)
            previous = previous * 0.55 + raw * 0.45
            signal = previous * 0.65 + math.sin(2 * math.pi * tone * t) * 0.35
            if offset + index < len(samples):
                samples[offset + index] += signal * envelope * level
    OUTPUT.mkdir(exist_ok=True)
    with wave.open(str(OUTPUT / filename), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(RATE)
        output.writeframes(b"".join(struct.pack("<h", round(max(-0.8, min(0.8, s)) * 32767)) for s in samples))


def main():
    write_sound("reload.wav", 0.86, [
        (0.00, 0.055, 0.65, 680),
        (0.11, 0.110, 0.38, 270),
        (0.39, 0.080, 0.60, 430),
        (0.65, 0.100, 0.72, 720),
        (0.71, 0.070, 0.42, 960),
    ])
    write_sound("empty.wav", 0.10, [(0.0, 0.065, 0.6, 820)])


if __name__ == "__main__":
    main()
