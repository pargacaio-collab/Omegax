#!/usr/bin/env python3
"""Asset validation: audible distinct PCM, no clipping, small memory footprint."""
from pathlib import Path
import hashlib
import struct
import unittest
import wave

ROOT = Path(__file__).resolve().parents[1]
KINDS = ("melee", "rifle", "smg", "shotgun", "sniper", "heavy")


class WeaponAudioTest(unittest.TestCase):
    def test_pcm_quality_and_budget(self):
        hashes = set()
        total_bytes = 0
        for kind in KINDS:
            for event in ("shot", "reload", "empty"):
                path = ROOT / "audio" / "weapons" / f"{kind}_{event}.wav"
                with self.subTest(kind=kind, event=event), wave.open(str(path), "rb") as stream:
                    self.assertEqual((stream.getnchannels(), stream.getsampwidth(), stream.getframerate()), (1, 2, 22050))
                    self.assertGreater(stream.getnframes(), 1000)
                    self.assertLessEqual(stream.getnframes() / 22050, 4.4)
                    pcm = stream.readframes(stream.getnframes())
                    samples = struct.unpack("<" + "h" * (len(pcm) // 2), pcm)
                    peak = max(abs(v) for v in samples)
                    self.assertGreater(peak, 18000)
                    self.assertLess(peak, 32767, "PCM must retain headroom below full-scale clipping")
                    self.assertEqual(samples[0], 0)
                    self.assertEqual(samples[-1], 0)
                    hashes.add(hashlib.sha256(pcm).digest())
                    total_bytes += len(pcm)
        self.assertEqual(len(hashes), 18, "Every weapon and action needs its own sample")
        self.assertLess(total_bytes, 1000000, "All weapon sounds combined must fit in one MB of PCM")


if __name__ == "__main__":
    unittest.main()
