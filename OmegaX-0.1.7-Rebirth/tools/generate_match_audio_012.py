#!/usr/bin/env python3
"""Original Project X victory cue. Deterministic synthesis, no samples."""
from pathlib import Path
import hashlib
import json
import math
import struct
import wave

RATE = 22050
ROOT = Path(__file__).resolve().parents[1]

def generate():
    duration = 2.4
    notes = (220.0, 277.18, 329.63, 440.0, 554.37, 659.25)
    samples = []
    for index in range(round(RATE * duration)):
        t = index / RATE
        value = 0.0
        for note_index, frequency in enumerate(notes):
            local = t - note_index * 0.14
            if local >= 0:
                envelope = min(1.0, local / 0.015) * math.exp(-local * 2.4)
                value += (math.sin(math.tau * frequency * local)
                          + 0.22 * math.sin(math.tau * frequency * 2 * local)) * envelope
        value += math.sin(math.tau * 110 * t) * math.exp(-t * 3) * 0.4
        value *= min(1.0, (duration - t) / 0.12)
        samples.append(value)
    peak = max(abs(v) for v in samples) or 1
    pcm = b''.join(struct.pack('<h', round(v / peak * 25000)) for v in samples)
    target = ROOT / 'audio/match_012/victory.wav'
    target.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(target), 'wb') as stream:
        stream.setnchannels(1)
        stream.setsampwidth(2)
        stream.setframerate(RATE)
        stream.writeframes(pcm)
    manifest = {'author': 'Project X', 'copyright': '2026 Project X',
                'source': 'Original deterministic synthesis; no third-party samples',
                'files': [{'file': str(target.relative_to(ROOT)), 'seconds': duration,
                           'sha256': hashlib.sha256(target.read_bytes()).hexdigest()}]}
    target.with_name('ORIGINAL.json').write_text(json.dumps(manifest, indent=2) + '\n')

if __name__ == '__main__':
    generate()
