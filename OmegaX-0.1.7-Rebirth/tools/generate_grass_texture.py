#!/usr/bin/env python3
"""Generate the original seamless cartoon grass albedo used by Plano.

Only Pillow and the Python standard library are required. This is an offline
asset tool; it is never run by Godot or on the Android device.

    python3 tools/generate_grass_texture.py
    python3 tools/generate_grass_texture.py --preview /tmp/grass_tiles.png
"""

from __future__ import annotations

import argparse
import math
from pathlib import Path
import random

from PIL import Image, ImageDraw, ImageFilter


SIZE = 512
SEED = 77193
BASE = (82, 162, 41)       # #52a229
SHADE = (56, 136, 56)      # #388838
LIGHT = (121, 181, 58)     # #79b53a


def mix(a: tuple[int, ...], b: tuple[int, ...], amount: float) -> tuple[int, ...]:
    amount = min(max(amount, 0.0), 1.0)
    return tuple(round(x + (y - x) * amount) for x, y in zip(a, b))


def periodic_field(rng: random.Random, size: int) -> list[float]:
    """Integer-frequency waves repeat continuously across both tile edges."""
    waves = []
    for freq_x, freq_y, amplitude in [
        (1, 0, 0.50), (0, 1, 0.45), (1, 2, 0.28), (2, -1, 0.22),
        (3, 1, 0.16), (1, -4, 0.12), (5, 3, 0.06), (7, -5, 0.035),
    ]:
        phase = rng.random() * math.tau
        # A sine/cosine factorization avoids evaluating a wave per pixel.
        x_cos = [math.cos(math.tau * freq_x * x / size + phase) for x in range(size)]
        x_sin = [math.sin(math.tau * freq_x * x / size + phase) for x in range(size)]
        y_cos = [math.cos(math.tau * freq_y * y / size) for y in range(size)]
        y_sin = [math.sin(math.tau * freq_y * y / size) for y in range(size)]
        waves.append((amplitude, x_cos, x_sin, y_cos, y_sin))
    return [
        sum(amplitude * (xc[x] * yc[y] - xs[x] * ys[y])
            for amplitude, xc, xs, yc, ys in waves)
        for y in range(size) for x in range(size)
    ]


def wrapped_layer(draw_callback, *, blur: float = 0.0) -> Image.Image:
    """Paint a 3x3 repeat and crop its center, including any brush blur."""
    canvas = Image.new("RGBA", (SIZE * 3, SIZE * 3))
    draw = ImageDraw.Draw(canvas)
    for offset_y in (0, SIZE, SIZE * 2):
        for offset_x in (0, SIZE, SIZE * 2):
            draw_callback(draw, offset_x, offset_y)
    if blur:
        canvas = canvas.filter(ImageFilter.GaussianBlur(blur))
    return canvas.crop((SIZE, SIZE, SIZE * 2, SIZE * 2))


def make_texture() -> Image.Image:
    rng = random.Random(SEED)
    values = periodic_field(rng, SIZE)
    image = Image.new("RGB", (SIZE, SIZE))
    image.putdata([
        mix(BASE, LIGHT if value >= 0 else SHADE, abs(value) * 0.50)
        for value in values
    ])

    # Broad, soft brush patches give a painted rather than photographic surface.
    patches = []
    for _ in range(32):
        x, y = rng.uniform(0, SIZE), rng.uniform(0, SIZE)
        width, height = rng.uniform(26, 82), rng.uniform(12, 45)
        color = (*rng.choice([SHADE, LIGHT, (90, 163, 45)]), rng.randint(12, 29))
        patches.append((x, y, width, height, color))

    def paint_patches(draw, ox, oy):
        for x, y, width, height, color in patches:
            draw.ellipse((x + ox - width, y + oy - height,
                          x + ox + width, y + oy + height), fill=color)

    image = Image.alpha_composite(image.convert("RGBA"),
                                 wrapped_layer(paint_patches, blur=5.0))

    # Small leaf silhouettes vary in angle, scale and tint; no grid of stamps.
    sprigs = []
    for _ in range(58):
        sprigs.append((rng.uniform(0, SIZE), rng.uniform(0, SIZE),
                       rng.uniform(0, math.tau), rng.uniform(0.65, 1.30),
                       rng.choice([(*SHADE, 64), (*LIGHT, 75), (93, 173, 46, 68)])))

    def paint_sprigs(draw, ox, oy):
        for x, y, angle, scale, color in sprigs:
            cs, sn = math.cos(angle), math.sin(angle)

            def point(px, py):
                return (x + ox + (px * cs - py * sn) * scale,
                        y + oy + (px * sn + py * cs) * scale)

            for blade in [
                [(-1, 5), (-5, -1), (-10, -8), (-3, -5), (2, 4)],
                [(-1, 5), (-2, -4), (1, -15), (3, -5), (3, 5)],
                [(1, 5), (4, -3), (12, -9), (8, -1), (4, 6)],
            ]:
                draw.polygon([point(*p) for p in blade], fill=color)

    image = Image.alpha_composite(image, wrapped_layer(paint_sprigs, blur=0.45))
    return image.convert("RGB")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path,
                        default=Path(__file__).resolve().parents[1] / "art" / "grass_ground.png")
    parser.add_argument("--preview", type=Path, help="Optional 2x2 repeat preview outside the game.")
    args = parser.parse_args()
    image = make_texture()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    image.save(args.output, optimize=True)
    if args.preview:
        preview = Image.new("RGB", (SIZE * 2, SIZE * 2))
        for y in (0, SIZE):
            for x in (0, SIZE):
                preview.paste(image, (x, y))
        args.preview.parent.mkdir(parents=True, exist_ok=True)
        preview.save(args.preview)
    print(f"{args.output}: {SIZE}x{SIZE}, seed {SEED}, {args.output.stat().st_size} bytes")


if __name__ == "__main__":
    main()
