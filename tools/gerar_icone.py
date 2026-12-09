"""Gera os ícones do Sun Time a partir de referencias/icone_sunny.png (Sunny de óculos, 1024x1024).

- icon.png (512) e icon_192.png: imagem inteira com cantos arredondados.
- Ícone adaptativo Android: fundo = imagem "afastada" (cabe inteira na área visível da máscara),
  frente transparente; monocromático = silhueta simples de sol.
- splash.png: o ícone arredondado.
Uso: python3 tools/gerar_icone.py
"""
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

RAIZ = Path(__file__).resolve().parent.parent
ORIGEM = RAIZ / "referencias" / "icone_sunny.png"
DESTINO = RAIZ / "assets" / "icone"


def arredondar(im: Image.Image, raio_rel: float = 0.22) -> Image.Image:
    t = im.width
    ss = 4
    m = Image.new("L", (t * ss, t * ss), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, t * ss - 1, t * ss - 1), int(t * ss * raio_rel), fill=255)
    out = im.convert("RGBA")
    out.putalpha(m.resize((t, t), Image.LANCZOS))
    return out


def afastada(im: Image.Image, escala: float = 0.72) -> Image.Image:
    """A imagem menor no centro, com os raios do fundo continuando em volta (borda suavizada)."""
    t = im.width
    fundo = raios(t)
    menor = im.resize((int(t * escala), int(t * escala)), Image.LANCZOS).convert("RGBA")
    # máscara com borda suave para esconder a emenda
    n = menor.width
    m = Image.new("L", (n, n), 0)
    borda = int(n * 0.08)
    for i in range(borda):
        v = int(255 * (i + 1) / borda)
        ImageDraw.Draw(m).rectangle((i, i, n - 1 - i, n - 1 - i), outline=v)
    ImageDraw.Draw(m).rectangle((borda, borda, n - 1 - borda, n - 1 - borda), fill=255)
    menor.putalpha(m)
    o = (t - n) // 2
    fundo.alpha_composite(menor, (o, o))
    return fundo


def raios(t: int) -> Image.Image:
    """Fundo de raios de sol nas cores do ícone (sem a Sunny)."""
    claro, escuro = (255, 196, 92), (255, 128, 16)
    im = Image.new("RGBA", (t, t), escuro + (255,))
    d = ImageDraw.Draw(im)
    for r in range(int(t * 0.75), 0, -4):
        k = r / (t * 0.75)
        d.ellipse((t / 2 - r, t / 2 - r, t / 2 + r, t / 2 + r),
                  fill=tuple(int(claro[i] * (1 - k) + escuro[i] * k) for i in range(3)) + (255,))
    camada = Image.new("RGBA", (t, t), (0, 0, 0, 0))
    dc = ImageDraw.Draw(camada)
    for k in range(18):
        a = k * math.tau / 18
        w = math.tau / 72
        dc.polygon([(t / 2, t / 2), (t / 2 + t * math.cos(a - w), t / 2 + t * math.sin(a - w)),
                    (t / 2 + t * math.cos(a + w), t / 2 + t * math.sin(a + w))], fill=(255, 225, 150, 70))
    return Image.alpha_composite(im, camada)


def sol_mono(t: int) -> Image.Image:
    im = Image.new("RGBA", (t, t), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = t / 2
    d.ellipse((c - t * 0.12, c - t * 0.12, c + t * 0.12, c + t * 0.12), fill=(255, 255, 255, 255))
    for k in range(8):
        a = k * math.tau / 8
        p1 = (c + math.cos(a) * t * 0.17, c + math.sin(a) * t * 0.17)
        p2 = (c + math.cos(a) * t * 0.27, c + math.sin(a) * t * 0.27)
        d.line((p1, p2), fill=(255, 255, 255, 255), width=int(t * 0.04))
    return im


def main() -> None:
    DESTINO.mkdir(parents=True, exist_ok=True)
    im = Image.open(ORIGEM).convert("RGB")
    arred = arredondar(im.resize((512, 512), Image.LANCZOS))
    arred.save(RAIZ / "icon.png")
    arred.save(DESTINO / "icon_512.png")
    arredondar(im.resize((192, 192), Image.LANCZOS)).save(DESTINO / "icon_192.png")
    afastada(im).resize((432, 432), Image.LANCZOS).save(DESTINO / "adaptativo_fundo_432.png")
    Image.new("RGBA", (432, 432), (0, 0, 0, 0)).save(DESTINO / "adaptativo_frente_432.png")
    sol_mono(432).save(DESTINO / "adaptativo_mono_432.png")
    arredondar(im.resize((560, 560), Image.LANCZOS)).save(DESTINO / "splash.png")
    print("ícones gerados em", DESTINO)


if __name__ == "__main__":
    main()
