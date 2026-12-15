"""Verifiable own-source foley: deterministic rebuilding and valid bounded PCM."""
from pathlib import Path
import hashlib
import importlib.util
import json
import math
import struct
import tempfile
import unittest
import wave

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('original_foley',ROOT/'tools/generate_original_foley_010.py')
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class OriginalFoley(unittest.TestCase):
    def test_original_bank_rebuilds_byte_for_byte(self):
        manifest = json.loads((ROOT/'audio/ORIGINAL_FOLEY_010.json').read_text())
        self.assertEqual(len(manifest['files']),7)
        self.assertFalse((ROOT/'tools/audio_sources').exists())
        with tempfile.TemporaryDirectory(prefix='omega-original-foley-') as folder:
            rebuilt = module.generate(Path(folder))
            self.assertEqual(rebuilt,manifest)
            total = 0
            for entry in manifest['files']:
                original = ROOT/'audio'/entry['name']
                self.assertEqual(original.read_bytes(),(Path(folder)/entry['name']).read_bytes())
                self.assertEqual(hashlib.sha256(original.read_bytes()).hexdigest(),entry['sha256'])
                total += original.stat().st_size
            self.assertLess(total,170_000)

    def test_footsteps_have_headroom_fades_and_no_dc(self):
        for kind,count in [('water',4),('wood',3)]:
            for variant in range(1,count+1):
                with self.subTest(kind=kind,variant=variant):
                    with wave.open(str(ROOT/'audio'/f'{kind}_step_{variant}.wav'),'rb') as wav:
                        self.assertEqual((wav.getnchannels(),wav.getsampwidth(),wav.getframerate()),(1,2,22050))
                        raw=wav.readframes(wav.getnframes())
                    samples=struct.unpack('<'+'h'*(len(raw)//2),raw)
                    self.assertEqual(samples[0],0)
                    self.assertEqual(samples[-1],0)
                    self.assertLess(abs(sum(samples)/len(samples)),1)
                    self.assertLess(max(abs(x) for x in samples),26000)
                    self.assertGreater(math.sqrt(sum(x*x for x in samples)/len(samples)),300)


if __name__ == '__main__': unittest.main()
