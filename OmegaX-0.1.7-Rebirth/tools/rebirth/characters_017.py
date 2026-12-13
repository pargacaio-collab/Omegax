"""Omega X 0.1.7 Rebirth: especificações das skins (designs originais Project X)."""
import math
import random

from mathutils import Matrix, Vector

from character_kit_017 import P, MALE, FEMALE, SLIM, smooth, lerp, circle, band, star, heart

HEAD = Vector((0, 1.71, -.004))
CENTER = Vector((0, .024, .004))  # centro do crânio relativo ao osso Head
SC = MALE['head']


def hs(v):
    """Converte coordenada de design (cabeça escala 1) para a cabeça real."""
    v = Vector(v)
    return CENTER + (v - CENTER) * SC


def hairline(front, side, back, nape_x=None):
    """Linha do cabelo: altura (relativa ao centro do crânio) por azimute (0 = frente)."""
    def thr(d):
        az = abs(math.atan2(d.x, -d.z))
        if az < 1.45:
            return lerp(front, side, smooth((az - .35) / 1.1))
        return lerp(side, back, smooth((az - 1.45) / 1.3))

    def region(d):
        d = d / SC
        return d.y > thr(d)
    region.thr = thr
    return region


def scalp(az, el, inflate=.012):
    """Ponto aproximado na casca do cabelo (relativo ao osso Head). az 0 = frente, el = elevação."""
    rx, ry, rz = .095 + inflate, .118 + inflate, .106 + inflate
    x = math.sin(az) * math.cos(el) * rx
    z = -math.cos(az) * math.cos(el) * rz
    if z < -.064:
        z = -.064 + (z + .064) * .78
    y = math.sin(el) * ry
    return CENTER + Vector((x, y, z)) * SC


def outward(az, el):
    return Vector((math.sin(az) * math.cos(el), math.sin(el), -math.cos(az) * math.cos(el))).normalized()


def spiky_crop(ch, paint, dark, light, seed, count=26, lift=.030, forward=.012, length=(.045, .070), fringe=5,
               fringe_drop=.040, width=.024):
    """Topo volumoso e texturizado (corte curto bagunçado)."""
    rng = random.Random(seed)
    for i in range(count):
        az = rng.uniform(-2.6, 2.6)
        el = rng.uniform(.55, 1.35) if abs(az) < 1.9 else rng.uniform(.25, .9)
        root = scalp(az, el, .004)
        n = outward(az, el)
        L = rng.uniform(*length)
        tip_dir = (n * .9 + Vector((0, lift * 12, 0)) + Vector((0, 0, -forward * 14)) +
                   Vector((rng.uniform(-.3, .3), 0, rng.uniform(-.3, .3)))).normalized()
        mid = root + n * .018 + tip_dir * L * .45
        tip = root + n * .010 + tip_dir * L
        p = light if i % 6 == 0 else (dark if i % 5 == 0 else paint)
        ch.lock(tuple(root), [tuple(mid), tuple(tip)], width * rng.uniform(.85, 1.15), p, thick=.5, normal=n)
    for j in range(fringe):
        t = (j - (fringe - 1) / 2) / max(1, fringe - 1)
        root = scalp(t * .9, 1.05, .006)
        n = outward(t * .9, 1.05)
        mid = hs((t * .06, .105, -.098))
        tip = hs((t * .07 + rng.uniform(-.008, .008), .105 - fringe_drop * rng.uniform(.8, 1.1), -.104))
        ch.lock(tuple(root), [tuple(mid), tuple(tip)], width * 1.05, paint if j % 2 else light, thick=.45,
                normal=Vector((0, .3, -1)).normalized(), bone='HairFront')


def layered_hair(ch, paint, dark, light, seed, sides_len=.11, back_len=.14, fringe=7, fringe_len=.09, count=30,
                 width=.034, part_x=.0, spread=1.0):
    """Cabelo médio em camadas (franja, laterais até a bochecha, nuca)."""
    rng = random.Random(seed)
    for i in range(count):
        az = -math.pi + math.tau * i / count + rng.uniform(-.08, .08)
        if abs(az) < .7:
            continue
        el = rng.uniform(.75, 1.15)
        root = scalp(az, el, .006)
        n = outward(az, 0.15)
        down = sides_len if abs(az) < 2.2 else back_len
        down *= rng.uniform(.85, 1.15)
        side = scalp(az, .05, .022 * spread)
        mid = (root + side) * .5 + n * .012
        tip = side + Vector((0, -down + .05, 0)) + n * .010 * spread
        p = light if i % 5 == 0 else (dark if i % 7 == 0 else paint)
        ch.lock(tuple(root), [tuple(mid), tuple(side), tuple(tip)], width * rng.uniform(.9, 1.15), p, thick=.42, normal=n)
    for j in range(fringe):
        t = (j - (fringe - 1) / 2) / max(1, (fringe - 1) / 2)
        root = scalp(t * .55 + part_x, 1.15, .006)
        mid = hs((t * .055 + part_x * .04, .108, -.096))
        tip = hs((t * .068 + rng.uniform(-.006, .006) + part_x * .05, .108 - fringe_len * rng.uniform(.75, 1.05), -.103))
        ch.lock(tuple(root), [tuple(mid), tuple(tip)], width * .95, light if j % 3 == 1 else paint, thick=.4,
                normal=Vector((0, .25, -1)).normalized(), bone='HairFront')


def earring(ch, side, paint, y=-.034, r=.0065):
    part = ch.p('Earring', 'head')
    c = HEAD + hs((side * .100, y, .012))
    pts = [c + Vector((0, math.cos(a) * r, math.sin(a) * r)) for a in [i * math.tau / 10 for i in range(11)]]
    ch.kit.tube(part, pts, .0016, 5, 1, paint, cap_start=False, cap_end=False)


def hood_roll(ch, paint, lining, bulk=1.0):
    """Capuz abaixado: rolo em volta da gola + volume nas costas."""
    part = ch.p('Hood', 'torso')
    pts = [(-.080, 1.40, -.080), (-.120, 1.49, -.010), (-.090, 1.54, .070), (0, 1.555, .100), (.090, 1.54, .070),
           (.120, 1.49, -.010), (.080, 1.40, -.080)]
    rings = [{'c': p, 'rx': .030 * bulk, 'rf': .036 * bulk, 'e': 2.2} for p in pts]
    ch.kit.loft(part, rings, 14, 3, paint, front_ref=Vector((0, 1, 0)), cap_start=True, cap_end=True)
    back = ch.p('HoodBack', 'torso')

    def deform(p):
        return Vector((p.x, p.y, p.z + .02 * (1 - (p.x / .14) ** 2)))
    ch.kit.blob(back, Vector((0, 1.455, .118)), (.135 * bulk, .085 * bulk, .045), lambda d: lining if d.z < -.02 else paint,
                8, 18, deform=deform)
    return part


def drawstrings(ch, paint, tip):
    part = ch.p('Drawstring', 'torso')
    for s in (-1, 1):
        x = s * .045
        ch.kit.tube(part, [(x, 1.47, -.105), (x * 1.05, 1.40, -.128), (x * 1.1, 1.31, -.135)], .0035, 6, 2, paint)
        ch.kit.blob(part, Vector((x * 1.1, 1.300, -.135)), (.006, .012, .006), tip, 4, 8)


def jacket_paint(base, lining, zip_paint, gap, hem, hem_paint, extra=None):
    def f(u, theta, pos):
        a = (theta + math.pi) % math.tau - math.pi
        if extra:
            r = extra(u, a, pos)
            if r is not None:
                return r
        if abs(abs(a) - gap) < .05:
            return zip_paint
        if abs(abs(a) - gap) < .13:
            return lining
        if pos.y < hem:
            return hem_paint
        return base
    return f


def strap(ch, pts, paint, width=.016, thick=.004, cat='torso', buckle=None):
    part = ch.p('Strap', cat)
    pts = [Vector(p) for p in pts]
    ch.kit.tube(part, pts, width / 2, 6, 3, paint, flatten=thick / width * 2, front_ref=Vector((0, 0, -1)))
    if buckle:
        mid = pts[len(pts) // 2]
        ch.kit.box(part, mid + Vector((0, 0, -.004)), (.024, .020, .006), buckle)
    return part


def tuneco_emblem(size=1.0):
    """Emblema original de Tuneco: estrela de 4 pontas com lâmina inferior longa."""
    s = size
    return [(0, .060 * s), (.012 * s, .016 * s), (.060 * s, .010 * s), (.016 * s, -.004 * s), (.004 * s, -.110 * s),
            (-.004 * s, -.110 * s), (-.016 * s, -.004 * s), (-.060 * s, .010 * s), (-.012 * s, .016 * s)]


def x_mark(w, h, t):
    """X estilizado em polígono único (cruz diagonal)."""
    return [(-w, h), (-w + t, h), (0, t * .9), (w - t, h), (w, h), (t * .9, 0), (w, -h), (w - t, -h), (0, -t * .9),
            (-w + t, -h), (-w, -h), (-t * .9, 0)]


# =========================================================================== TUNECO
def tuneco():
    skin = P('D9A98F', .75)
    return {'body': MALE, 'skin_paint': skin, 'build': build_tuneco}


def build_tuneco(ch):
    skin = ch.spec['skin_paint']
    black = P('17171C', .9)
    ink = P('0D0D11', .9)
    red = P('C4142B', .82)
    red_dark = P('8E0C1E', .85)
    silver = P('B8BEC8', .35, .3)
    hair = P('15151B', .8)
    hair_l = P('2A2A36', .8)
    fade = P('3A3236', .9)
    top = hairline(.072, .040, -.040)
    sides = hairline(.072, .004, -.075)
    ch.head(skin, None, None)
    # pinta o degradê lateral (fade) e o topo do cabelo na própria cabeça
    head = ch.head_part
    for i, f in enumerate(head.faces):
        c = sum((head.verts[q] for q in f), Vector()) / len(f) - (HEAD + CENTER)
        if top(c):
            head.paints[i] = hair
        elif sides(c):
            head.paints[i] = fade
    ch.face('6B3B12', 'D8A12A', '17151A', heart_mark=('D11A30', 1), star_mark=('111114', -1), mouth_shape='serious',
            lower_lid='B98E7E')
    ch.hair_shell(hair, top, .011)
    spiky_crop(ch, hair, P('0B0B10', .8), hair_l, 7, count=28, lift=.010, forward=.022, length=(.048, .072), fringe=4, fringe_drop=.035, width=.030)
    for s in (-1, 1):
        earring(ch, s, silver)
    ch.neck(skin)
    # moletom preto por baixo + cós da calça
    hoodie = ch.torso(lambda u, t, p: black if p.y < .99 else ink, .004, 1.52, .83)
    ch.emblem([hoodie], [(q[0] * .7, q[1] * .55) for q in tuneco_emblem(1.0)], (0, 1.33, -.4), red)
    drawstrings(ch, P('DADADA', .8), P('B0B4BA', .4, .3))
    # jaqueta vermelha aberta
    gap = .50
    jacket = ch.torso(jacket_paint(red, black, silver, gap, 1.02, black), .024, 1.49, .955, theta_range=(gap, math.tau - gap),
                      sides=40, name='Jacket')
    ch.emblem([jacket], tuneco_emblem(1.9), (0, 1.27, .4), ink, normal=Vector((0, 0, -1)), offset=.002)
    hood_roll(ch, red, black)
    for s in (-1, 1):
        def sleeve_paint(u, t, p, s=s):
            if .99 < p.y < 1.05 or 1.20 < p.y < 1.25:
                return black
            a = (t + math.pi) % math.tau - math.pi
            if p.y < 1.33 and abs(abs(a) - math.pi / 2) < .22 and (a * s) > 0:
                return black
            return red
        ch.arm(s, skin, start=6)
        ch.sleeve(s, sleeve_paint, .875, .020, cuff=black, folds=.035)
        # tiras com fivela no braço
        y = 1.31
        part = ch.p('ArmStrap', 'arm_' + ('L' if s < 0 else 'R'))
        ch.kit.loft(part, [{'c': (s * .242, y + .010, 0), 'rx': .074}, {'c': (s * .242, y - .010, 0), 'rx': .074}], 18, 1, black)
        ch.kit.box(part, (s * (.242 + .075), y, -.004), (.010, .026, .030), silver)
        ch.hand(s, skin, glove=P('101014', .7), cuff=black)
    # calça cargo preta jogger
    for s in (-1, 1):
        ch.pants_leg(s, ink, bag=1.28, hem_y=.10, cuff=black, folds=.045)
        ch.cargo_pocket(s, black, ink, y=.60)
        tag = 'L' if s < 0 else 'R'
        x = s * .205
        strap(ch, [(s * .16, .98, -.07), (x, .86, -.05), (x + s * .012, .72, -.02), (x + s * .010, .62, .02)], red,
              cat='leg_' + tag, buckle=silver)
        ch.sneaker(s, dict(sole=P('EDEDED', .7), outsole=P('B3131F', .8), upper=P('C4142B', .7), toe=P('F2F2F2', .7),
                           panel=P('141418', .7), collar=P('141418', .7), lace=P('F4F4F4', .8), tongue=P('141418', .8),
                           accent=P('F2F2F2', .7)))
    # emblema vermelho na canela esquerda
    ch.emblem([p for p in ch.kit.parts if p.name == 'PantsLegL'], [(q[0] * .8, q[1] * .8) for q in tuneco_emblem(.9)],
              (-.105, .38, -.4), red)


SKINS = {'tuneco': tuneco}
