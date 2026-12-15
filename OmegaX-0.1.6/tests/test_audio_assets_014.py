"""Actual generated PCM, manifest reproducibility, material diversity and loop seams."""
from pathlib import Path
import hashlib
import json
import struct
import unittest
import wave

ROOT = Path(__file__).resolve().parents[1]


class AudioAssets014(unittest.TestCase):
    def test_manifest_pcm_and_budget(self):
        manifest = json.loads((ROOT / "audio/omega_014/ORIGINAL.json").read_text())
        hashes = set()
        total = 0
        self.assertEqual(len(manifest["files"]), 49)
        for entry in manifest["files"]:
            path = ROOT / entry["file"]
            with self.subTest(path=path.name), wave.open(str(path)) as stream:
                self.assertEqual((stream.getnchannels(),stream.getsampwidth(),stream.getframerate()),(1,2,22050))
                duration = stream.getnframes()/22050
                self.assertAlmostEqual(duration,entry["seconds"])
                self.assertGreater(duration,.12)
                self.assertLess(duration,3.2)
                samples = struct.unpack("<%dh" % stream.getnframes(),stream.readframes(stream.getnframes()))
                self.assertGreater(max(map(abs,samples)),12000)
                self.assertLess(max(map(abs,samples)),27000)
                rms = (sum(n*n for n in samples)/len(samples))**.5
                self.assertGreater(rms,300)
                self.assertLess(abs(sum(samples)/len(samples)),250)
                if entry["loop"]:
                    self.assertEqual(samples[0],samples[-1],"Crossfaded loop joins at identical sample")
                else:
                    self.assertEqual((samples[0],samples[-1]),(0,0))
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            self.assertEqual(digest,entry["sha256"])
            hashes.add(digest)
            total += path.stat().st_size
        self.assertEqual(len(hashes),49,"Every authored event/variant is distinct")
        self.assertLess(total,1_500_000,"All new original PCM stays below 1.5MB")


if __name__ == "__main__":
    unittest.main()
