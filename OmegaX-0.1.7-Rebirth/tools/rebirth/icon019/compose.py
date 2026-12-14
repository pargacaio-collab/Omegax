"""0.1.9: compõe o ícone novo do OmegaX.
Fundo: o logo roxo original (art/icon.png, fornecido pelo dono do projeto).
Frente: personagem do próprio jogo (render_icon_019.gd) e um X metálico desenhado aqui.
uso: python compose.py <hero.png> <saida.png>"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance, ImageChops

S = 1280
root = __file__.rsplit('/tools/', 1)[0]
hero_path, out_path = sys.argv[1], sys.argv[2]

def blade(draw, p0, p1, w0, wmid, w1):
    """Traço de lâmina: pontas finas, meio largo."""
    p0, p1 = np.array(p0, float), np.array(p1, float)
    d = p1 - p0; n = np.array([-d[1], d[0]]) / np.linalg.norm(d)
    pts = []
    for t, w in ((0, w0), (.5, wmid), (1, w1)):
        pts.append(p0 + d * t + n * w)
    for t, w in ((1, w1), (.5, wmid), (0, w0)):
        pts.append(p0 + d * t - n * w)
    draw.polygon([tuple(p) for p in pts], fill=255)

def x_mask(size, box, k=4, barbs=True):
    """Máscara de um X com lâminas cruzadas e pontas em espinho."""
    big = Image.new('L', (size * k, size * k), 0); d = ImageDraw.Draw(big)
    x0, y0, x1, y1 = [v * k for v in box]
    w = (x1 - x0)
    blade(d, (x0, y0), (x1, y1), w * .012, w * .095, w * .03)
    blade(d, (x1, y0), (x0, y1), w * .03, w * .085, w * .012)
    # farpas nas pontas superiores (eco do logo original)
    if barbs: d.polygon([(x0 - w * .06, y0 + w * .02), (x0 + w * .16, y0 + w * .10), (x0 + w * .10, y0 + w * .16)], fill=255)
    if barbs: d.polygon([(x1 + w * .06, y0 + w * .02), (x1 - w * .16, y0 + w * .10), (x1 - w * .10, y0 + w * .16)], fill=255)
    return big.resize((size, size), Image.LANCZOS)

def metal(mask, top, bottom, size):
    """Preenche a máscara com gradiente metálico + brilho diagonal."""
    yy, xx = np.mgrid[:size, :size].astype(float) / size
    t = np.clip(yy, 0, 1)[..., None]
    col = np.array(top) * (1 - t) + np.array(bottom) * t
    sheen = np.exp(-((xx - yy * .55 - .28) ** 2) / .0025)[..., None] * 90
    col = np.clip(col + sheen, 0, 255)
    img = Image.fromarray(col.astype('uint8'), 'RGB').convert('RGBA')
    img.putalpha(mask)
    return img

def glow(mask, color, radius, strength):
    g = mask.filter(ImageFilter.GaussianBlur(radius))
    g = ImageEnhance.Brightness(g).enhance(strength)
    layer = Image.new('RGBA', mask.size, color + (0,)); layer.putalpha(g)
    return layer

# 1) fundo: roxo escuro radial + padrão de pequenos X inclinados
yy, xx = np.mgrid[:S, :S].astype(float)
d = np.hypot(xx - S * .5, yy - S * .42) / S
base = np.array([82, 18, 140]) * np.clip(1 - d * 1.6, 0, 1)[..., None] ** 1.4 + np.array([8, 2, 16])
canvas = Image.fromarray(np.clip(base, 0, 255).astype('uint8'), 'RGB').convert('RGBA')
pattern = Image.new('L', (S, S), 0)
step = 150
for row, y in enumerate(range(-40, S + 80, step)):
    for x in range(-40 + (row % 2) * step // 2, S + 80, step):
        tile = x_mask(90, (14, 14, 76, 76), barbs=False)
        pattern.paste(Image.eval(tile, lambda v: v * .5), (x, y), tile)
pattern = pattern.rotate(-12, resample=Image.BICUBIC)
canvas = Image.alpha_composite(canvas, glow(pattern, (180, 90, 255), 0, .5))
# raios diagonais de energia
rays = Image.new('L', (S, S), 0); rd = ImageDraw.Draw(rays)
for off in (-420, -180, 260, 520):
    rd.polygon([(off, 0), (off + 60, 0), (off + 60 + S, S), (off + S, S)], fill=70)
    rd.polygon([(S - off, 0), (S - off - 60, 0), (S - off - 60 - S, S), (S - off - S, S)], fill=50)
canvas = Image.alpha_composite(canvas, glow(rays.filter(ImageFilter.GaussianBlur(18)), (200, 80, 255), 0, 1.0))

# 2) X gigante de energia atrás do personagem
bigx = x_mask(S, (60, 70, 1220, 1190), barbs=False)
canvas = Image.alpha_composite(canvas, glow(bigx, (170, 50, 255), 50, 1.35))
canvas = Image.alpha_composite(canvas, metal(bigx, (120, 90, 165), (34, 10, 60), S))
edge = ImageChops.subtract(bigx, bigx.filter(ImageFilter.MinFilter(11)))
canvas = Image.alpha_composite(canvas, glow(edge, (215, 120, 255), 6, 2.2))
canvas = Image.alpha_composite(canvas, glow(edge, (250, 225, 255), 1, 1.0))

# 3) personagem com contorno roxo (rim) para destacar do fundo
hero = Image.open(hero_path).convert('RGBA')
hero = hero.resize((int(S * 1.16),) * 2, Image.LANCZOS)
hx, hy = int(S * -.12), S - hero.height + 70
ha = hero.getchannel('A')
layer = Image.new('L', (S, S), 0); layer.paste(ha, (hx, hy))
canvas = Image.alpha_composite(canvas, glow(layer, (200, 90, 255), 26, 2.2))
rim = ImageChops.subtract(layer.filter(ImageFilter.MaxFilter(9)), layer)
canvas = Image.alpha_composite(canvas, glow(rim, (235, 170, 255), 1, 1.0))
canvas.alpha_composite(hero.crop((-hx if hx < 0 else 0, 0, min(hero.width, S - hx), min(hero.height, S - hy))), (max(hx, 0), hy))
# brilho vermelho nos olhos (marca do personagem)
eyes = np.asarray(canvas).astype(float)
red = ((eyes[..., 0] > 170) & (eyes[..., 1] < 70) & (eyes[..., 2] < 80)).astype('uint8') * 255
canvas = Image.alpha_composite(canvas, glow(Image.fromarray(red, 'L'), (255, 30, 40), 16, 2.6))

# 4) emblema X metálico na frente, canto inferior (assinatura do jogo)
ex = Image.new('L', (S, S), 0)
small = x_mask(420, (40, 34, 380, 396), barbs=False)
small = small.filter(ImageFilter.MaxFilter(9))  # lâminas mais grossas para ler bem em 48 px
ex.paste(small, (S - 490, S - 500))
outline = ex.filter(ImageFilter.MaxFilter(15))
canvas = Image.alpha_composite(canvas, glow(ex, (205, 80, 255), 30, 2.4))
dark = Image.new('RGBA', (S, S), (18, 4, 34, 0)); dark.putalpha(outline)
canvas = Image.alpha_composite(canvas, dark)
canvas = Image.alpha_composite(canvas, metal(ex, (255, 250, 255), (165, 70, 245), S))
edge = ImageChops.subtract(ex, ex.filter(ImageFilter.MinFilter(7)))
canvas = Image.alpha_composite(canvas, glow(edge, (255, 235, 255), 1, 1.0))

# 5) vinheta + cantos arredondados como o ícone original
yy, xx = np.mgrid[:S, :S].astype(float)
vig = np.clip(1 - (np.hypot(xx - S / 2, yy - S / 2) / (S * .72)) ** 3, .35, 1)
arr = np.asarray(canvas).astype(float); arr[..., :3] *= vig[..., None]
canvas = Image.fromarray(arr.astype('uint8'), 'RGBA')
mask = Image.new('L', (S * 4, S * 4), 0)
ImageDraw.Draw(mask).rounded_rectangle((40 * 4, 40 * 4, (S - 40) * 4, (S - 40) * 4), radius=230 * 4, fill=255)
mask = mask.resize((S, S), Image.LANCZOS)
final = Image.new('RGB', (S, S), (0, 0, 0)); final.paste(canvas.convert('RGB'), (0, 0), mask)
final.save(out_path)
print('ICON', out_path)
