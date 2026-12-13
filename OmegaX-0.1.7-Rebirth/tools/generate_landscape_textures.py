#!/usr/bin/env python3
"""Deterministic, tileable technical PBR textures for Omega X 0.0.8.

Original mathematical material synthesis, no sampled artwork or game assets.
Requires numpy and Pillow only to regenerate; Godot uses the saved PNG files.
"""
from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1] / 'art'
RNG = np.random.default_rng(80031)


def periodic_noise(size, cells):
    small = RNG.random((cells, cells)).astype('float32')
    # Extend one periodic row/column before bicubic interpolation.
    extended = np.pad(small, ((0, 1), (0, 1)), mode='wrap')
    image = Image.fromarray(extended).resize((size + size // cells, size + size // cells), Image.Resampling.BICUBIC)
    return np.asarray(image, dtype=np.float32)[:size, :size]


def fbm(size):
    return sum(periodic_noise(size, cells) * weight for cells, weight in ((4, .38), (11, .30), (28, .21), (75, .11)))


def save_color(name, pixels):
    Image.fromarray(np.clip(pixels, 0, 255).astype('uint8'), 'RGB').save(ROOT / name, optimize=True)


def save_normal(name, height, strength):
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength
    normal = np.stack((-dx, -dy, np.ones_like(dx)), axis=2)
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    save_color(name, (normal * .5 + .5) * 255)


def ground():
    size = 1024
    noise = fbm(size)
    variation = (noise - .5)[..., None]
    color = np.array([83., 133., 38.]) + variation * np.array([51., 47., 31.])
    image = Image.fromarray(np.clip(color, 0, 255).astype('uint8'))
    brush = ImageDraw.Draw(image)
    # Small overlapping grass bundles, with wrapping at image boundaries.
    for _ in range(17500):
        x, y = RNG.integers(0, size, 2)
        length = float(RNG.uniform(5, 20)); angle = float(RNG.uniform(-1.25, 1.25))
        dx, dy = math.sin(angle) * length, -math.cos(angle) * length
        tone = int(RNG.integers(-17, 20)); shade = (83 + tone, 132 + tone, 38 + tone // 2)
        for offset_x in (-size, 0, size):
            for offset_y in (-size, 0, size):
                brush.line((x + offset_x, y + offset_y, x + dx + offset_x, y + dy + offset_y), fill=shade, width=int(RNG.integers(1, 3)))
    image = image.filter(ImageFilter.GaussianBlur(.32))
    image.save(ROOT / 'grass_ground.png', optimize=True)
    heights = np.asarray(image, dtype=np.float32)[..., 1] / 255
    save_normal('grass_ground_normal.png', heights, 2.5)


def bark():
    size = 512; yy, xx = np.mgrid[0:size, 0:size] / size
    noise = fbm(size)
    grooves = np.power(np.maximum(0, np.cos(xx * math.tau * 18 + np.sin(yy * math.tau * 2) * .75 + noise * 4)), 7)
    grain = np.cos(xx * math.tau * 67 + np.sin(yy * math.tau * 6) + noise * 7) * .035
    height = noise * .35 - grooves * .27 + grain
    color = np.array([119., 84., 52.]) + (height - .10)[..., None] * np.array([91., 77., 55.])
    save_color('tree_bark.png', color)
    save_normal('tree_bark_normal.png', height, 5.5)


def foliage():
    size = 512; noise = fbm(size)
    image = Image.fromarray(np.clip(np.array([100., 151., 43.]) + (noise - .5)[..., None] * [64, 59, 36], 0, 255).astype('uint8'))
    brush = ImageDraw.Draw(image)
    # Dense painted leaf scales create rounded silhouettes without alpha overdraw.
    for _ in range(2350):
        x, y = RNG.integers(0, size, 2); w = int(RNG.integers(4, 12)); h = int(RNG.integers(5, 16)); shade = int(RNG.integers(-22, 23))
        for ox in (-size, 0, size):
            for oy in (-size, 0, size):
                brush.ellipse((x + ox, y + oy, x + w + ox, y + h + oy), fill=(103 + shade, 155 + shade, 44 + shade // 2))
                if shade > 4:
                    brush.line((x + w * .45 + ox, y + 2 + oy, x + w * .55 + ox, y + h - 2 + oy), fill=(119 + shade, 166 + shade, 56 + shade // 2), width=1)
    image = image.filter(ImageFilter.GaussianBlur(.24))
    image.save(ROOT / 'tree_foliage.png', optimize=True)
    save_normal('tree_foliage_normal.png', np.asarray(image, dtype=np.float32)[..., 1] / 255, 1.4)


def cliff():
    size = 512; yy, xx = np.mgrid[0:size, 0:size] / size
    noise = fbm(size)
    strata = np.sin(yy * math.tau * 11 + np.sin(xx * math.tau * 2) * .8 + noise * 3)
    height = noise * .6 + strata * .055
    save_color('cliff_rock.png', np.array([147., 132., 106.]) + (height - .3)[..., None] * [89, 81, 69])
    save_normal('cliff_rock_normal.png', height, 3.)


def blade():
    h, w = 256, 128
    yy, xx = np.mgrid[0:h, 0:w]
    x = xx / w; y = yy / h
    veins = (np.cos(x * math.tau * 13 + y * 5) * .07 + np.cos(x * math.tau * 4) * .05)
    highlights = np.exp(-((x - .52) * 12) ** 2) * .13
    pixels = np.empty((h, w, 3))
    for channel, base in enumerate([.83, .94, .64]):
        pixels[..., channel] = (base + veins + highlights) * 255
    save_color('grass_blade_detail.png', pixels)


if __name__ == '__main__':
    ROOT.mkdir(parents=True, exist_ok=True)
    ground(); bark(); foliage(); cliff(); blade()
    print('Generated nine original tileable material/detail textures in', ROOT)
