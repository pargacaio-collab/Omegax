"""Banco de efeitos sonoros 0.1.8: formato, integridade, níveis, finais limpos e loops sem emenda.

Verificação de máquina (bytes e amostras). Não substitui ouvir os sons no aparelho.
"""
import hashlib
import json
import struct
import unittest
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "audio" / "SFX_018.json"


def read_pcm(path: Path):
    with wave.open(str(path), "rb") as handle:
        params = handle.getparams()
        frames = handle.readframes(params.nframes)
    samples = struct.unpack("<%dh" % (len(frames) // 2), frames)
    return params, samples


def rms_db(values):
    if not values:
        return -200.0
    mean = sum(v * v for v in values) / len(values)
    import math
    return 20 * math.log10(math.sqrt(mean) / 32768 + 1e-12)


class Audio018(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
        cls.entries = cls.manifest["files"]

    def test_manifest_covers_every_shipped_sfx(self):
        listed = {entry["file"] for entry in self.entries}
        shipped = {p.relative_to(ROOT).as_posix() for p in (ROOT / "audio").rglob("*.wav")}
        self.assertEqual(listed, shipped)
        # 0.1.9 somou os sons das armas e locais novos: 145 efeitos.
        # 0.2.1: +3 laços de natureza (árvore de cura, Floresta Corrompida, florestas).
        # 0.2.2: +3 passos na areia, +2 alertas da tempestade, +2 laços de cura.
        self.assertEqual(len(listed), 155)

    def test_bytes_match_manifest_hash(self):
        for entry in self.entries:
            with self.subTest(path=entry["file"]):
                data = (ROOT / entry["file"]).read_bytes()
                self.assertEqual(hashlib.sha256(data).hexdigest(), entry["sha256"])

    def test_pcm16_mono_44k_and_durations(self):
        for entry in self.entries:
            with self.subTest(path=entry["file"]):
                params, samples = read_pcm(ROOT / entry["file"])
                self.assertEqual((params.nchannels, params.sampwidth, params.framerate), (1, 2, 44100))
                self.assertAlmostEqual(params.nframes / 44100, entry["seconds"], places=4)
                # 0.2.1: o mar da praia e os laços de natureza são longos (16-20 s)
                # para não soarem repetitivos.
                long_loops = {"audio/world_012/ocean_waves.wav", "audio/world_021/heal_tree_hum.wav",
                              "audio/world_021/corrupted_forest_night.wav", "audio/world_021/forest_day.wav",
                              # 0.2.2: propulsores da nave (8 s) e tempestade (12 s) sem repetição marcada.
                              "audio/omega_014/flight_ship_engine.wav", "audio/world_012/ship_engine.wav",
                              "audio/match_012/storm_energy.wav"}
                limit = 21.0 if entry["file"] in long_loops else 3.0
                self.assertLess(params.nframes / 44100, limit)

    def test_levels_headroom_and_no_dc(self):
        for entry in self.entries:
            with self.subTest(path=entry["file"]):
                _, samples = read_pcm(ROOT / entry["file"])
                peak = max(abs(v) for v in samples)
                self.assertGreater(peak, 3000, "inaudível")
                self.assertLess(peak, 31500, "sem headroom")
                self.assertLess(abs(sum(samples) / len(samples)), 120, "offset DC")
                self.assertLess(sum(1 for v in samples if abs(v) >= 32767), 1, "clipping")

    def test_one_shots_end_in_silence(self):
        for entry in self.entries:
            if entry["loop"]:
                continue
            with self.subTest(path=entry["file"]):
                _, samples = read_pcm(ROOT / entry["file"])
                tail = samples[-max(16, len(samples) // 33):]
                self.assertLess(rms_db(tail), -40.0, "termina cortado")
                self.assertLess(abs(samples[0]), 400, "começa com estalo")

    def test_loops_are_seamless(self):
        loops = [entry for entry in self.entries if entry["loop"]]
        self.assertEqual(len(loops), 14)
        for entry in loops:
            with self.subTest(path=entry["file"]):
                _, samples = read_pcm(ROOT / entry["file"])
                # a emenda não pode saltar mais que a variação típica entre amostras vizinhas
                typical = sorted(abs(samples[i + 1] - samples[i]) for i in range(0, len(samples) - 1, 7))
                limit = typical[int(len(typical) * 0.99)] + 64
                self.assertLess(abs(samples[0] - samples[-1]), limit)
                head = rms_db(samples[:2205])
                tail = rms_db(samples[-2205:])
                self.assertLess(abs(head - tail), 4.5, "volume salta na volta do loop")

    def test_categories_have_consistent_loudness(self):
        # 0.1.9: compara o RMS das partes audíveis (active_rms_dbfs). Gravações reais curtas
        # (um passo em pedra de 0,1 s num arquivo de 0,26 s) teriam o RMS do arquivo inteiro
        # puxado para baixo pelo silêncio final, sem soar mais baixas no jogo.
        groups = {}
        for entry in self.entries:
            groups.setdefault(entry["category"], []).append(entry.get("active_rms_dbfs", entry["rms_dbfs"]))
        for category, values in groups.items():
            with self.subTest(category=category):
                self.assertLess(max(values) - min(values), 9.0)
        shots = [e["peak_dbfs"] for e in self.entries if e["category"] == "weapon shot"]
        ui = [e["peak_dbfs"] for e in self.entries if e["category"] == "ui"]
        self.assertGreater(min(shots), max(ui), "disparos devem ser mais altos que a interface")

    def test_old_generators_are_not_in_the_active_tools(self):
        self.assertFalse((ROOT / "tools" / "generate_audio_015.py").exists())
        self.assertTrue((ROOT / "tools" / "legacy_audio_pre018" / "README.md").exists())


if __name__ == "__main__":
    unittest.main()
