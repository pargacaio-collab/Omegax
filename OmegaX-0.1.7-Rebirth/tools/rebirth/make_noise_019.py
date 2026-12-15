"""Gera art/noise_fbm_019.png: ruído fbm periódico (RGBA, 4 sementes).

Substitui o ruído procedural por pixel do terreno (0.1.7): uma leitura de
textura de 256 px no lugar de ~12 avaliações de value noise. Cada canal é um
fbm de 3 oitavas com a mesma forma do shader antigo (pesos 0.55/0.28/0.17),
periódico em PERIOD unidades: no shader, fbm(p) ~= texture(noise, p / PERIOD).
"""
import sys
import numpy as np
from PIL import Image

SIZE = 256
PERIOD = 32  # unidades de ruído cobertas por uma repetição da textura


def value_noise(period, seed, size):
    rng = np.random.default_rng(seed)
    lattice = rng.random((period, period))
    coords = np.arange(size) * period / size
    i = np.floor(coords).astype(int)
    f = coords - i
    f = f * f * (3 - 2 * f)
    i0, i1 = i % period, (i + 1) % period
    # linhas = y, colunas = x
    a = lattice[np.ix_(i0, i0)]
    b = lattice[np.ix_(i0, i1)]
    c = lattice[np.ix_(i1, i0)]
    d = lattice[np.ix_(i1, i1)]
    fx = f[None, :]
    fy = f[:, None]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(seed):
    return (value_noise(PERIOD, seed, SIZE) * 0.55
            + value_noise(PERIOD * 2, seed + 101, SIZE) * 0.28
            + value_noise(PERIOD * 4, seed + 202, SIZE) * 0.17)


def main(out):
    channels = [fbm(s) for s in (19, 47, 83, 131)]
    rgba = np.stack(channels, axis=-1)
    img = Image.fromarray(np.clip(np.round(rgba * 255), 0, 255).astype(np.uint8), "RGBA")
    img.save(out, optimize=True)
    print(out, [round(float(c.min()), 3) for c in channels], [round(float(c.max()), 3) for c in channels])


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "art/noise_fbm_019.png")
