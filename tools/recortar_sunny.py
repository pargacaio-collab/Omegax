"""Recorta as poses da Sunny das duas folhas de referência.

- Folha A (referencias/1000407968.jpg): fundo branco, 2 colunas x 3 linhas.
- Folha B (referencias/1000407967.jpg): fundo preto, 4 colunas x 2 linhas.

Para cada célula: remove o fundo por flood fill a partir das bordas (tolerância baixa,
com "abertura" morfológica para não vazar por contornos finos e escuros), separa os
componentes: o maior é a Sunny; balões de fala são descartados; os demais objetos e
efeitos soltos vão para assets/sunny/efeitos/. Todas as poses saem na mesma tela
(800x900), alinhadas pelo centro-inferior e na mesma escala entre as folhas.

Uso: python3 tools/recortar_sunny.py
Gera também tools/preview_sunny.png (sobre magenta) e tools/crops.json.
Requer: Pillow, numpy, scipy.
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

RAIZ = Path(__file__).resolve().parent.parent
SAIDA = RAIZ / "assets" / "sunny"
EFEITOS = SAIDA / "efeitos"
TELA = (800, 900)
# Altura de referência (px da folha) que ocupa a tela inteira: mesma escala para A e B.
ESCALA = 1.25

# Cortes manuais (coordenadas da folha) onde a Sunny vizinha encosta: x0, y0, x1, y1
CORTES = {
    "sunny_pensando": [(1100, 0, 1224, 560)],     # cabelo da "entediada" ao lado
    "sunny_dica_reaplicar": [(0, 0, 627, 430), (0, 824, 627, 1254)],  # poses de cima e de baixo
}

# Nomes significativos para os efeitos/objetos soltos (os demais ficam numerados)
NOMES_EFEITOS = {
    "dica_protetor_4": "protetor", "dica_reaplicar_2": "relogio", "dica_hidratar_3": "gota",
    "dica_horario_1": "proibido_sol", "dica_chapeu_1": "coracao", "dica_chapeu_2": "escudo",
    "dica_oculos_1": "brilho", "risada_1": "brilho_x", "entediada_1": "espiral",
    "triste_1": "coracao_partido", "descolada_1": "brilho_2", "surpresa_1": "exclamacao",
}

FOLHAS = [
    {
        "arquivo": "1000407968.jpg", "colunas": 2, "linhas": 3, "fundo": "branco",
        "nomes": ["sunny_dica_protetor", "sunny_dica_oculos", "sunny_dica_reaplicar",
                  "sunny_dica_hidratar", "sunny_dica_horario", "sunny_dica_chapeu"],
        "escala": 1.0,
    },
    {
        "arquivo": "1000407967.jpg", "colunas": 4, "linhas": 2, "fundo": "preto",
        "nomes": ["sunny_falando", "sunny_risada", "sunny_entediada", "sunny_pensando",
                  "sunny_brava", "sunny_triste", "sunny_surpresa", "sunny_descolada"],
        "escala": 1.0,
    },
]


def fundo_da_borda(rgb: np.ndarray, fundo: str):
    """Retorna (fundo conectado às bordas, candidatos a fundo)."""
    rgb = rgb.astype(int)
    if fundo == "branco":
        # branco neutro (o interior dos balões é creme e não entra aqui)
        cand = (rgb.min(axis=2) >= 236) & ((rgb.max(axis=2) - rgb.min(axis=2)) <= 9)
    else:
        # preto neutro: canal máximo baixo (a camisa é marrom-escura, não preto puro)
        cand = rgb.max(axis=2) <= 14
    # abertura: o preenchimento não passa por corredores finos (contornos escuros)
    aberto = ndimage.binary_opening(cand, structure=np.ones((3, 3)), iterations=2)
    rot, _ = ndimage.label(aberto)
    borda = set(np.unique(np.concatenate([rot[0], rot[-1], rot[:, 0], rot[:, -1]]))) - {0}
    semente = np.isin(rot, list(borda))
    fundo_m = semente.copy()
    for _ in range(6):  # reconstrução: recupera as bordas finas do fundo
        fundo_m = (ndimage.binary_dilation(fundo_m) & cand) | semente
    return fundo_m, cand


def eh_balao(rgb: np.ndarray, comp: np.ndarray) -> bool:
    """Balões de fala: componente majoritariamente branco (texto escuro por dentro)."""
    px = rgb[comp].astype(int)
    if len(px) < 500:
        return False
    return (px.min(axis=1) >= 225).mean() > 0.45


def alfa_suave(m: np.ndarray) -> np.ndarray:
    a = ndimage.binary_erosion(m, iterations=1).astype(np.float32)
    a = ndimage.gaussian_filter(a, 0.7)
    return (np.clip(a * 1.6, 0, 1) * 255).astype(np.uint8)


def processar() -> None:
    SAIDA.mkdir(parents=True, exist_ok=True)
    EFEITOS.mkdir(parents=True, exist_ok=True)
    for antigo in EFEITOS.glob("*.png"):
        antigo.unlink()
    crops = {}
    previews = []
    for folha in FOLHAS:
        img = Image.open(RAIZ / "referencias" / folha["arquivo"]).convert("RGB")
        rgb = np.array(img)
        h, w = rgb.shape[:2]
        cw, ch = w / folha["colunas"], h / folha["linhas"]
        fundo_m, cand = fundo_da_borda(rgb, folha["fundo"])
        frente = ~fundo_m
        # Balões de fala (folha branca): interior branco fechado com texto dentro.
        r_, g_, b_ = rgb[..., 0].astype(int), rgb[..., 1].astype(int), rgb[..., 2].astype(int)
        creme = (r_ >= 245) & (g_ >= 232) & (b_ >= 220) & (r_ - b_ >= 8) & (r_ - b_ <= 35)
        rot_b, nb = ndimage.label(creme & frente)
        balao = np.zeros_like(frente)
        for i, sl in enumerate(ndimage.find_objects(rot_b), start=1):
            reg = rot_b[sl] == i
            area = reg.sum()
            if area < 4000:
                continue
            cheio = ndimage.binary_fill_holes(reg)
            if cheio.sum() - area > 150 or folha["fundo"] == "branco":  # tem texto dentro
                m = np.zeros_like(frente)
                m[sl] = cheio
                balao |= ndimage.binary_dilation(m, iterations=9)
        frente &= ~balao
        frente = ndimage.binary_opening(frente, iterations=1)
        rot, n = ndimage.label(frente, structure=np.ones((3, 3)))
        idx = range(1, n + 1)
        tam = ndimage.sum(np.ones_like(rot), rot, idx)
        # Balões restantes (folha preta): componentes majoritariamente brancos
        for i in idx:
            if tam[i - 1] >= 500 and eh_balao(rgb, rot == i):
                frente &= rot != i
        rot, n = ndimage.label(frente, structure=np.ones((3, 3)))
        idx = range(1, n + 1)
        tam = ndimage.sum(np.ones_like(rot), rot, idx)
        centros = ndimage.center_of_mass(frente, rot, idx)
        caixas = ndimage.find_objects(rot)
        # Sementes: o miolo de cada célula identifica a Sunny daquela célula.
        sementes = np.zeros(rot.shape, dtype=np.int32)
        for k in range(len(folha["nomes"])):
            cx0, cy0 = (k % folha["colunas"]) * cw, (k // folha["colunas"]) * ch
            miolo = np.zeros_like(frente)
            miolo[int(cy0 + ch * 0.3):int(cy0 + ch * 0.75), int(cx0 + cw * 0.3):int(cx0 + cw * 0.7)] = True
            r_m, n_m = ndimage.label(frente & miolo)
            if n_m:
                t_m = ndimage.sum(np.ones_like(r_m), r_m, range(1, n_m + 1))
                sementes[r_m == int(np.argmax(t_m)) + 1] = k + 1
        # Crescimento geodésico: cada semente cresce só por dentro da figura,
        # então cabelos que se tocam ficam com a Sunny certa.
        # 1ª fase numa máscara "aberta" (rompe contatos finos entre pontas de cabelo),
        # 2ª fase na máscara completa.
        mais_proxima = sementes.copy()
        for mascara in (ndimage.binary_opening(frente, iterations=6), frente):
            for _ in range(3000):
                viz = ndimage.grey_dilation(mais_proxima, size=(3, 3))
                novos = (mais_proxima == 0) & mascara & (viz > 0)
                if not novos.any():
                    break
                mais_proxima[novos] = viz[novos]
        com_semente = set(np.unique(rot[sementes > 0])) - {0}
        for k, nome in enumerate(folha["nomes"]):
            corpo = np.isin(rot, list(com_semente)) & (mais_proxima == k + 1)
            for (a0, b0, a1, b1) in CORTES.get(nome, []):
                corpo[b0:b1, a0:a1] = False
            r_c, n_c = ndimage.label(corpo, structure=np.ones((3, 3)))
            if n_c == 0:
                print("AVISO: pose não encontrada:", nome)
                continue
            t_c = ndimage.sum(np.ones_like(r_c), r_c, range(1, n_c + 1))
            corpo = r_c == int(np.argmax(t_c)) + 1
            # bolsões fechados de fundo dentro da Sunny (ex.: entre braço e cabelo)
            rot2, n2 = ndimage.label(cand & corpo)
            if n2:
                t2 = ndimage.sum(np.ones_like(rot2), rot2, range(1, n2 + 1))
                limite = 1500 if folha["fundo"] == "branco" else 3000
                for j, t in enumerate(t2, start=1):
                    if t >= limite:
                        corpo &= rot2 != j
            comps = []
            for i in idx:
                cy, cx = centros[i - 1]
                if i not in com_semente and tam[i - 1] >= 150 and int(cy // ch) * folha["colunas"] + int(cx // cw) == k:
                    comps.append(i)
            principal = -1
            ys, xs = np.nonzero(corpo)
            x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
            rgba = np.dstack([rgb, alfa_suave(corpo)])
            pose = Image.fromarray(rgba[y0:y1, x0:x1], "RGBA")
            pose = pose.resize((max(1, round(pose.width * ESCALA)), max(1, round(pose.height * ESCALA))), Image.LANCZOS)
            if pose.width > TELA[0] or pose.height > TELA[1]:
                print("AVISO: pose maior que a tela, reduzida:", nome)
                f = min(TELA[0] / pose.width, TELA[1] / pose.height)
                pose = pose.resize((int(pose.width * f), int(pose.height * f)), Image.LANCZOS)
            tela = Image.new("RGBA", TELA, (0, 0, 0, 0))
            tela.alpha_composite(pose, ((TELA[0] - pose.width) // 2, TELA[1] - pose.height))
            tela.save(SAIDA / f"{nome}.png")
            previews.append(tela)
            crops[nome] = {"folha": folha["arquivo"], "recorte": [int(x0), int(y0), int(x1), int(y1)], "efeitos": []}
            # efeitos e objetos soltos da mesma célula
            for j, i in enumerate(sorted(comps)):
                comp = rot == i
                sl = caixas[i - 1]
                ef = np.dstack([rgb, alfa_suave(comp)])[sl]
                nome_ef = f"{nome.replace('sunny_', '')}_{j + 1}"
                nome_ef = NOMES_EFEITOS.get(nome_ef, nome_ef)
                Image.fromarray(ef, "RGBA").save(EFEITOS / f"{nome_ef}.png")
                crops[nome]["efeitos"].append({"arquivo": f"efeitos/{nome_ef}.png",
                    "recorte": [sl[1].start, sl[0].start, sl[1].stop, sl[0].stop]})
    (RAIZ / "tools" / "crops.json").write_text(json.dumps(crops, indent=2, ensure_ascii=False), encoding="utf-8")
    # Prévia sobre magenta (as poses e, na última linha, os efeitos)
    colunas = 7
    esc = 0.32
    pw, ph = int(TELA[0] * esc), int(TELA[1] * esc)
    efs = sorted(EFEITOS.glob("*.png"))
    lin = (len(previews) + colunas - 1) // colunas
    prev = Image.new("RGBA", (colunas * pw, lin * ph + 140), (255, 0, 255, 255))
    for i, t in enumerate(previews):
        prev.alpha_composite(t.resize((pw, ph), Image.LANCZOS), ((i % colunas) * pw, (i // colunas) * ph))
    x = 0
    for e in efs:
        im = Image.open(e)
        im.thumbnail((120, 120))
        if x + im.width > prev.width:
            break
        prev.alpha_composite(im, (x, lin * ph + 10))
        x += im.width + 8
    prev.convert("RGB").save(RAIZ / "tools" / "preview_sunny.png")
    print(f"{len(previews)} poses e {len(efs)} efeitos salvos em {SAIDA}")


if __name__ == "__main__":
    processar()
