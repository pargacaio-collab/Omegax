"""Gera os ícones do Sun Time a partir da foto do chaveiro (referencias/1000407966.jpg).
Recorta só o relógio redondo (sem mão, argola ou fundo) com máscara circular.
Uso: python3 tools/gerar_icone.py
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

RAIZ = Path(__file__).resolve().parent.parent
FOTO = RAIZ / "referencias" / "1000407966.jpg"
CX, CY, R = 173.0, 245.5, 150  # círculo do relógio na foto (inclui o aro metálico)
FUNDO = (13, 13, 13, 255)


def recorte(tamanho: int) -> Image.Image:
    foto = Image.open(FOTO).convert("RGB")
    caixa = (int(CX - R), int(CY - R), int(CX + R), int(CY + R))
    rel = foto.crop(caixa).resize((tamanho, tamanho), Image.LANCZOS).convert("RGBA")
    ss = 4
    m = Image.new("L", (tamanho * ss, tamanho * ss), 0)
    ImageDraw.Draw(m).ellipse((0, 0, tamanho * ss - 1, tamanho * ss - 1), fill=255)
    rel.putalpha(m.resize((tamanho, tamanho), Image.LANCZOS))
    return rel


def main() -> None:
    destino = RAIZ / "assets" / "icone"
    destino.mkdir(parents=True, exist_ok=True)
    icone = recorte(512)
    icone.save(RAIZ / "icon.png")
    icone.save(destino / "icon_512.png")
    recorte(192).save(destino / "icon_192.png")
    # Adaptativo Android: frente (relógio na zona segura) e fundo #0D0D0D
    frente = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    r = recorte(300)
    frente.alpha_composite(r, (66, 66))
    frente.save(destino / "adaptativo_frente_432.png")
    Image.new("RGBA", (432, 432), FUNDO).save(destino / "adaptativo_fundo_432.png")
    mono = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    alfa = r.split()[3]
    branco = Image.new("RGBA", (300, 300), (255, 255, 255, 255))
    branco.putalpha(alfa)
    mono.alpha_composite(branco, (66, 66))
    mono.save(destino / "adaptativo_mono_432.png")
    # Splash: ícone com "brilho" laranja suave em fundo transparente
    splash = Image.new("RGBA", (640, 640), (0, 0, 0, 0))
    brilho = Image.new("RGBA", (640, 640), (0, 0, 0, 0))
    ImageDraw.Draw(brilho).ellipse((40, 40, 600, 600), fill=(255, 122, 0, 110))
    splash.alpha_composite(brilho.filter(ImageFilter.GaussianBlur(28)))
    splash.alpha_composite(recorte(520), (60, 60))
    splash.save(destino / "splash.png")
    print("ícones gerados em", destino)


if __name__ == "__main__":
    main()
