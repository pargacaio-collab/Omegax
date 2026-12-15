"""Omega X 0.1.7 Rebirth: especificações das skins (designs originais Project X)."""
import math
import random

from mathutils import Matrix, Vector

from character_kit_017 import P, MALE, FEMALE, SLIM, smooth, lerp, circle, band, star, heart, almond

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
        ch.lock(tuple(root), [tuple(mid), tuple(tip)], width * rng.uniform(.85, 1.15), p, thick=.55, normal=n, taper=.6)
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


def curtain(ch, paint, light, length, front_open=1.0, inflate=.016, flare=.012, clumps=11, bottom_front=None):
    """Volume sólido de cabelo caindo ao redor da cabeça (chanel/médio), aberto na frente do rosto."""
    part = ch.p('HairCurtain', 'hair:HairBack')
    cz = HEAD.z + CENTER.z * SC
    top = HEAD.y + (CENTER.y + .065) * SC
    eq = HEAD.y + CENTER.y * SC
    bottom = HEAD.y + length
    rx0, rf0, rb0 = .096 * SC + inflate, .080 * SC + inflate, .106 * SC + inflate
    rings = [{'c': (0, top, cz + .004), 'rx': rx0 * .90, 'rf': rf0 * .9, 'rb': rb0 * .92, 'e': 2.1},
             {'c': (0, eq, cz), 'rx': rx0, 'rf': rf0, 'rb': rb0, 'e': 2.1},
             {'c': (0, (eq + bottom) / 2, cz), 'rx': rx0 * .98 + flare * .5, 'rf': rf0 * .95, 'rb': rb0 * .97 + flare * .5,
              'e': 2.1},
             {'c': (0, bottom, cz + .004), 'rx': rx0 * .96 + flare, 'rf': rf0 * .92 + flare * .5, 'rb': rb0 * .94 + flare,
              'e': 2.1}]

    def shape(u, theta):
        return 1 + .045 * max(0.0, math.sin(theta * clumps)) * smooth((u - .3) / .6)

    def col(u, theta, pos):
        return light if math.sin(theta * clumps + .8) > .86 else paint
    ch.kit.loft(part, rings, 44, 3, col, theta_range=(front_open, math.tau - front_open), shape=shape)
    return part


def earring(ch, side, paint, y=-.034, r=.0065):
    part = ch.p('Earring', 'head')
    c = HEAD + hs((side * .100, y, .012))
    pts = [c + Vector((0, math.cos(a) * r, math.sin(a) * r)) for a in [i * math.tau / 10 for i in range(11)]]
    ch.kit.tube(part, pts, .0016, 5, 1, paint, cap_start=False, cap_end=False)


def hood_roll(ch, paint, lining, bulk=1.0, gap=.55):
    """Capuz abaixado: gola alta aberta na frente + volume do capuz caído nas costas."""
    part = ch.p('Hood', 'torso')
    n = ch.B['neck']
    rings = [{'c': (0, 1.475, .012), 'rx': .150 * bulk, 'rf': .118 * bulk, 'rb': .118 * bulk, 'e': 2.4},
             {'c': (0, 1.535, .016), 'rx': n * 1.95 * bulk, 'rf': n * 1.75, 'rb': n * 1.95 * bulk, 'e': 2.2},
             {'c': (0, 1.590, .020), 'rx': n * 1.55 * bulk, 'rf': n * 1.40, 'rb': n * 1.65 * bulk, 'e': 2.1},
             {'c': (0, 1.625, .024), 'rx': n * 1.42 * bulk, 'rf': n * 1.30, 'rb': n * 1.55 * bulk, 'e': 2.1}]

    def hood_paint(u, theta, pos):
        a = (theta + math.pi) % math.tau - math.pi
        return lining if abs(abs(a) - gap) < .12 or u > .9 else paint
    ch.kit.loft(part, rings, 30, 3, hood_paint, theta_range=(gap, math.tau - gap))
    back = ch.p('HoodBack', 'torso')

    def deform(p):
        return Vector((p.x, p.y, p.z + .025 * (1 - min(1.0, (p.x / .13) ** 2))))
    ch.kit.blob(back, Vector((0, 1.47, .125)), (.125 * bulk, .095 * bulk, .05), paint, 10, 18, deform=deform)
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
    skin = P('EFC6AC', .75)
    return {'body': MALE, 'skin_paint': skin, 'build': build_tuneco}


def build_tuneco(ch):
    skin = ch.spec['skin_paint']
    black = P('17171C', .9)
    ink = P('0D0D11', .9)
    red = P('C4142B', .82)
    red_dark = P('8E0C1E', .85)
    silver = P('B8BEC8', .35, .3)
    hair = P('15151B', .92)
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
    spiky_crop(ch, hair, P('0B0B10', .8), hair_l, 7, count=34, lift=-.004, forward=.030, length=(.050, .075), fringe=5, fringe_drop=.040, width=.036)
    for s in (-1, 1):
        earring(ch, s, silver)
    ch.neck(skin)
    # moletom preto por baixo + cós da calça
    hoodie = ch.torso(lambda u, t, p: black if p.y < .99 else ink, .004, 1.538, .83)
    ch.emblem([hoodie], [(q[0] * .7, q[1] * .55) for q in tuneco_emblem(1.0)], (0, 1.33, -.4), red)
    drawstrings(ch, P('DADADA', .8), P('B0B4BA', .4, .3))
    # jaqueta vermelha aberta
    gap = .50
    jacket = ch.torso(jacket_paint(red, black, silver, gap, .985, black), .034, 1.49, .925, theta_range=(gap, math.tau - gap),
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



# =========================================================================== utilidades compartilhadas
def pants_waist(ch, paint, belt=None, buckle=None, loops=None):
    waist = ch.torso(paint, .020, 1.025, .92, name='PantsWaist')
    # a parte de baixo do tronco (entre as pernas) passa a ter a cor da calça
    for part in ch.kit.parts:
        if part.name == 'Torso':
            for i, f in enumerate(part.faces):
                if sum(part.verts[q].y for q in f) / len(f) < 1.0:
                    part.paints[i] = paint if not callable(paint) else part.paints[i]
    if belt:
        B = ch.B
        part = ch.p('Belt', 'torso')
        rx = (B['hip'] + B['waist']) * .5 + .030
        rf = (B['hip_f'] + B['waist_f']) * .5 + .030
        rb = (B['hip_b'] + B['back']) * .5 + .028
        ch.kit.loft(part, [{'c': (0, .985, 0), 'rx': rx, 'rf': rf, 'rb': rb, 'e': 2.3},
                           {'c': (0, 1.018, 0), 'rx': rx - .002, 'rf': rf - .002, 'rb': rb - .002, 'e': 2.3}], 30, 1, belt)
        if buckle:
            ch.kit.box(part, (0, 1.001, -rf - .004), (.046, .036, .010), buckle)
            ch.kit.box(part, (0, 1.001, -rf - .008), (.030, .020, .006), belt)
        if loops:
            for a in (-1.0, -.45, .45, 1.0):
                x = math.sin(a) * rx
                z = -math.cos(a) * rf
                ch.kit.box(part, (x, 1.0, z - .002), (.012, .050, .008), loops)
    return waist


def frayed_hem(ch, side, paint, y, radius, count=18, seed=3):
    """Barra desfiada (bermuda rasgada): pontas irregulares penduradas."""
    rng = random.Random(seed + side)
    tag = 'L' if side < 0 else 'R'
    part = ch.p('Fray' + tag, 'leg_' + tag)
    x = side * .105
    z0 = -.055 * max(0.0, (.51 - y) / .465)
    for i in range(count):
        a = math.tau * i / count + rng.uniform(-.1, .1)
        r = radius * rng.uniform(.96, 1.02)
        root = Vector((x + math.sin(a) * r, y + .006, z0 - math.cos(a) * r))
        L = rng.uniform(.012, .034)
        tip = root + Vector((math.sin(a) * .006, -L, -math.cos(a) * .006))
        ch.kit.tube(part, [root, tip], [rng.uniform(.006, .010), .0008], 4, 1, paint, flatten=.35,
                    front_ref=Vector((math.sin(a), 0, -math.cos(a))))


def shirtless(ch, skin, shade):
    torso = ch.torso(skin, 0.0, 1.538, .83)
    f = Vector((0, 0, 1))
    lines = [
        [(-.095, 1.385), (-.050, 1.365), (-.012, 1.372)], [(.095, 1.385), (.050, 1.365), (.012, 1.372)],  # peitoral
        [(-.012, 1.36), (0, 1.30), (0, 1.07)],  # linha alba
        [(-.050, 1.255), (-.010, 1.262)], [(.050, 1.255), (.010, 1.262)],
        [(-.048, 1.185), (-.010, 1.19)], [(.048, 1.185), (.010, 1.19)],
        [(-.046, 1.115), (-.010, 1.12)], [(.046, 1.115), (.010, 1.12)],
        [(-.110, 1.10), (-.075, 1.02), (-.045, .99)], [(.110, 1.10), (.075, 1.02), (.045, .99)],  # oblíquos
        [(-.120, 1.50), (-.050, 1.505), (-.020, 1.49)], [(.120, 1.50), (.050, 1.505), (.020, 1.49)],  # clavícula
    ]
    for pts in lines:
        ch.emblem([torso], band(pts, [.0025] + [.004] * (len(pts) - 2) + [.0025]), (0, 0, -.5), shade, f, .0008)
    ch.emblem([torso], circle(.006, 10, 0, 1.045, .009), (0, 0, -.5), shade, f, .0008)
    # costas: coluna e escápulas
    b = Vector((0, 0, -1))
    for pts in [[(0, 1.47), (0, 1.25), (0, 1.05)], [(-.10, 1.40), (-.065, 1.31), (-.030, 1.28)],
                [(.10, 1.40), (.065, 1.31), (.030, 1.28)]]:
        ch.emblem([torso], band(pts, [.003, .0045, .003]), (0, 0, .5), shade, b, .0008)
    return torso


def bandana(ch, side, paint, shade, y=1.24):
    tag = 'L' if side < 0 else 'R'
    part = ch.p('Bandana' + tag, 'arm_' + tag)
    x = side * .242
    r = ch.B['bicep'] + .012
    ch.kit.loft(part, [{'c': (x, y + .022, 0), 'rx': r + .003}, {'c': (x, y, 0), 'rx': r + .006},
                       {'c': (x, y - .022, 0), 'rx': r + .002}], 18, 2, paint)
    knot = Vector((x + side * (r + .008), y, -.006))
    ch.kit.blob(part, knot, (.012, .014, .012), paint, 6, 10)
    for dy, dz in ((.018, -.012), (-.020, .008)):
        ch.kit.tube(part, [knot, knot + Vector((side * .030, dy, dz)), knot + Vector((side * .046, dy * 1.4, dz * 1.6))],
                    [.010, .009, .002], 6, 2, shade if dy < 0 else paint, flatten=.35, front_ref=Vector((0, 0, -1)))


def ace_card(ch, side):
    tag = 'L' if side < 0 else 'R'
    part = ch.p('AceCard', 'hand_' + tag, subdiv=False)
    W = Vector((side * .242, .835, -.004))
    c = W + Vector((-side * .012, -.070, -.040))
    u = Vector((1, 0, 0))
    v = Vector((0, .94, -.34)).normalized()
    outline = [(-.030, -.044), (.030, -.044), (.030, .044), (-.030, .044)]
    ch.kit.prism(part, outline, .0025, c, u, v, P('F4F4F2', .6))
    n = u.cross(v).normalized()
    deco = ch.p('AceDeco', 'hand_' + tag, subdiv=False)
    for sign in (1, -1):
        face_c = c + n * (.0014 * sign)
        spade = [(q[0], -q[1]) for q in heart(.026, 0, .004)] + []
        tri = ch.kit.prism(deco, [(x * 1, y) for x, y in spade], .0004, face_c, u * sign, v, P('101012', .6))
        ch.kit.prism(deco, [(-.004, -.020), (.004, -.020), (.0015, -.006), (-.0015, -.006)], .0004, face_c, u * sign, v,
                     P('101012', .6))
        for cx, cy in ((-.021, .033), (.021, -.033)):
            ch.kit.prism(deco, [(cx - .004, cy - .006), (cx + .004, cy - .006), (cx + .004, cy + .006), (cx - .004, cy + .006)],
                         .0004, face_c, u * sign, v, P('101012', .6))


# =========================================================================== MARTIN
def martin():
    return {'body': MALE, 'skin_paint': P('F2CDB8', .75), 'build': build_martin}


def build_martin(ch):
    skin = ch.spec['skin_paint']
    black = P('141419', .88)
    ink = P('0B0B0F', .9)
    white = P('E9ECF3', .82)
    blue = P('1D5BFF', .6)
    silver = P('C3C8D2', .35, .3)
    hair = P('DCE1F0', .85)
    hair_d = P('9AA3BE', .85)
    hair_l = P('F7F8FF', .85)
    region = hairline(.070, .030, -.075)
    ch.head(skin)
    head = ch.head_part
    for i, f in enumerate(head.faces):
        c = sum((head.verts[q] for q in f), Vector()) / len(f) - (HEAD + CENTER)
        if region(c):
            head.paints[i] = hair
    ch.face('15306E', '2E8CFF', '9AA3BE', mouth_shape='serious', lower_lid='C79E8E', eye_h=.025)
    ch.hair_shell(hair, region, .013)
    layered_hair(ch, hair, hair_d, hair_l, 21, sides_len=.085, back_len=.10, fringe=7, fringe_len=.085, count=30,
                 width=.036, part_x=.18, spread=1.15)
    ch.neck(skin)
    tee = ch.torso(ink, .004, 1.538, .83)
    ch.emblem([tee], star(4, .055, .011, 0, 1.33), (0, 0, -.5), blue)
    gap = .48

    def jacket_extra(u, a, pos):
        aa = abs(a)
        # painéis brancos no peito/ombros com friso azul
        if pos.y > 1.16 and 1.05 < aa < 1.75:
            return blue if abs(aa - 1.05) < .05 or abs(aa - 1.75) < .05 else white
        if pos.y < 1.16 and 1.12 < aa < 1.40:
            return blue
        if aa > 2.3 and abs(aa - 2.75) < .05 and pos.y > 1.0:
            return blue
        return None
    jacket = ch.torso(jacket_paint(black, blue, silver, gap, .985, black, jacket_extra), .034, 1.49, .925,
                      theta_range=(gap, math.tau - gap), sides=40, name='Jacket')
    ch.emblem([jacket], star(4, .085, .020, 0, 1.30), (0, 0, .5), blue, Vector((0, 0, -1)), .002)
    hood_roll(ch, black, blue)
    for s in (-1, 1):
        def sleeve_paint(u, t, p, s=s):
            a = (t + math.pi) % math.tau - math.pi
            if p.y > 1.18 and (a * s) > .4 and abs(a) < 2.0:
                return white
            if abs(abs(a) - 1.57) < .07 and (a * s) > 0:
                return blue
            if 1.00 < p.y < 1.02:
                return blue
            return black
        ch.arm(s, skin, start=6)
        ch.sleeve(s, sleeve_paint, .875, .020, cuff=black, folds=.03)
        part = ch.p('ArmStrap', 'arm_' + ('L' if s < 0 else 'R'))
        ch.kit.loft(part, [{'c': (s * .242, 1.325, 0), 'rx': .074}, {'c': (s * .242, 1.305, 0), 'rx': .074}], 18, 1, ink)
        ch.kit.box(part, (s * (.242 + .075), 1.315, -.004), (.010, .026, .030), silver)
        ch.hand(s, skin, glove=P('101014', .7), cuff=blue)
    pants_waist(ch, ink, P('1A1A20', .7), silver)
    for s in (-1, 1):
        def pants_paint(u, t, p, s=s):
            a = (t + math.pi) % math.tau - math.pi
            if abs(a - s * 1.2) < .08 and p.y > .45:
                return blue
            if .27 < p.y < .34 and abs(a + s * .3) < .9:
                return white
            return ink
        ch.pants_leg(s, pants_paint, bag=1.25, hem_y=.10, cuff=black, folds=.04)
        ch.cargo_pocket(s, black, blue, y=.60)
        ch.sneaker(s, dict(sole=P('F2F2F2', .7), outsole=P('1D5BFF', .7), upper=P('141418', .7), toe=P('F2F2F2', .7),
                           panel=P('1D5BFF', .7), collar=P('141418', .7), lace=P('F4F4F4', .8), tongue=P('1D5BFF', .8),
                           accent=P('F2F2F2', .7)))


# =========================================================================== MR. SHADOW
def mr_shadow():
    return {'body': SLIM, 'skin_paint': P('F4F4F6', .55), 'build': build_mr_shadow, 'extra_bones': 'ears'}


def rabbit_head(ch, white, inner, eye, outline):
    part = ch.p('RabbitMask', 'head')
    ch.head_part = part
    sc = SC

    def deform(p):
        x, y, z = p.x, p.y, p.z
        low = smooth((-y + .01) / .10)
        front = smooth((-z - .01) / .08)
        x *= 1 - .30 * low
        z -= .040 * low * front          # focinho
        y += .010 * low * front
        if z < -.074:
            z = -.074 + (z + .074) * .85
        cheek = smooth((-y + .02) / .05) * smooth((abs(x) - .02) / .05) * front
        x += math.copysign(.004 * cheek, x)
        return Vector((x, y, z)) * sc
    ch.kit.blob(part, HEAD + CENTER, (.092, .114, .104), white, 26, 34, deform=deform, e=2.1)
    for s in (-1, 1):
        bone = 'EarLeft' if s < 0 else 'EarRight'
        ear = ch.p('RabbitEar', 'ear:' + bone)
        base = HEAD + Vector((s * .048, .120, .006))
        pts = [base, base + Vector((s * .020, .090, .002)), base + Vector((s * .038, .200, .006)),
               base + Vector((s * .048, .300, .012)), base + Vector((s * .050, .340, .014))]
        ch.kit.tube(ear, pts, [.028, .036, .036, .026, .004], 14, 3, white, flatten=.38, front_ref=Vector((0, 0, -1)))
        inside = ch.p('RabbitEarInner', 'ear:' + bone, subdiv=False)
        ch.kit.decal(inside, [ear], band([(0, .04), (0, .14), (0, .24), (0, .31)], [.020, .034, .030, .010]),
                     Vector((base.x + s * .02, base.y, -.3)), Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)), .0015,
                     inner, subdiv=2, max_dist=.5)
    deco = ch.p('MaskDetails', 'head', subdiv=False)
    o = Vector((0, HEAD.y, -.3))
    for s in (-1, 1):
        cx = s * .040 * sc
        sh = almond(.044 * sc, .022 * sc, 24, cx=cx, cy=.012, outer_lift=s * .45, lower=.7)
        area = sum(sh[i][0] * sh[(i + 1) % len(sh)][1] - sh[(i + 1) % len(sh)][0] * sh[i][1] for i in range(len(sh)))
        if area < 0:
            sh = sh[::-1]
        big = almond(.056 * sc, .032 * sc, 24, cx=cx, cy=.012, outer_lift=s * .45, lower=.7)
        if sum(big[i][0] * big[(i + 1) % len(big)][1] - big[(i + 1) % len(big)][0] * big[i][1] for i in range(len(big))) < 0:
            big = big[::-1]
        ch.kit.decal(deco, [part], big, o, Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)), .0010, outline, 2, .5)
        ch.kit.decal(deco, [part], sh, o, Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)), .0018, eye, 2, .5)
        ch.kit.decal(deco, [part], circle(.004, 10, cx - s * .006, .018), o, Vector((1, 0, 0)), Vector((0, 1, 0)),
                     Vector((0, 0, 1)), .0026, P('FF8A8A', .3), 0, .5)
    nose = [(-.009, -.058), (.009, -.058), (0, -.070)]
    ch.kit.decal(deco, [part], nose, o, Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)), .0012, P('B9A6AE', .6), 2, .5)
    ch.kit.decal(deco, [part], band([(0, -.070), (0, -.083)], .0018), o, Vector((1, 0, 0)), Vector((0, 1, 0)),
                 Vector((0, 0, 1)), .0012, P('9A8C93', .7), 1, .5)
    for s in (-1, 1):
        ch.kit.decal(deco, [part], band([(0, -.083), (s * .010, -.090), (s * .018, -.088)], .0016), o, Vector((1, 0, 0)),
                     Vector((0, 1, 0)), Vector((0, 0, 1)), .0012, P('9A8C93', .7), 1, .5)
    return part


def build_mr_shadow(ch):
    white = P('F2F2F5', .45)
    suit = P('15151A', .9)
    lapel = P('23232B', .62)
    shirt = P('F1F2F4', .8)
    tie = P('09090C', .55)
    rabbit_head(ch, white, P('D9C8D2', .6), P('E0061E', .25), P('1A1015', .6))
    ch.neck(P('F1F2F4', .8))

    def suit_paint(u, t, p):
        a = (t + math.pi) % math.tau - math.pi
        y = p.y
        open_w = max(0.0, (y - 1.20) / .30) * .34
        if abs(a) < open_w:
            if abs(a) < .075 + (y - 1.20) * .06 and y < 1.47:
                return tie
            return shirt
        if abs(a) < open_w + .10 and y > 1.17:
            return lapel
        if p.y < 1.0 and abs(a) < .03:
            return lapel
        return suit
    jacket = ch.torso(suit_paint, .026, 1.575, .80, sides=44, name='SuitJacket')
    for y in (1.125, 1.175):
        ch.emblem([jacket], circle(.007, 10, 0, y), (0, 0, -.5), P('050507', .4), Vector((0, 0, 1)), .002)
    ch.emblem([jacket], [(-.105, 1.36), (-.065, 1.36), (-.068, 1.375), (-.082, 1.385), (-.095, 1.372)], (0, 0, -.5), shirt,
              Vector((0, 0, 1)), .002)
    for s in (-1, 1):
        ch.emblem([jacket], band([(s * .06, 1.045), (s * .13, 1.04)], .006), (0, 0, -.5), lapel, Vector((0, 0, 1)), .002)
    collar = ch.p('ShirtCollar', 'neck')
    n = ch.B['neck']
    ch.kit.loft(collar, [{'c': (0, 1.555, .010), 'rx': n * 1.18, 'rf': n * 1.05, 'rb': n * 1.15},
                         {'c': (0, 1.595, .012), 'rx': n * 1.10, 'rf': n * .98, 'rb': n * 1.08}], 22, 1, shirt,
                theta_range=(.18, math.tau - .18))
    for s in (-1, 1):
        ch.sleeve(s, suit, .875, .018, cuff=shirt, folds=.015)
        ch.hand(s, white, glove=white, glove_fingers=True)
    ace_card(ch, 1)
    pants_waist(ch, suit, P('0A0A0C', .5), P('B8BEC8', .3, .4))
    for s in (-1, 1):
        def trouser(u, t, p):
            a = (t + math.pi) % math.tau - math.pi
            return lapel if abs(a) < .03 else suit
        ch.pants_leg(s, trouser, bag=1.05, hem_y=.075, folds=.012, jogger=False)
        ch.dress_shoe(s, P('0B0B0F', .3, .1), P('050506', .6))


# =========================================================================== KURO
def kuro():
    return {'body': SLIM, 'skin_paint': P('F3D3C6', .75), 'build': build_kuro}


def build_kuro(ch):
    skin = ch.spec['skin_paint']
    tee = P('101012', .9)
    white = P('E6E6EC', .85)
    white_d = P('B9B9C6', .85)
    purple = P('8B3FD9', .85)
    purple_d = P('5E2499', .85)
    purple_l = P('A86AF0', .85)
    region = hairline(.080, .020, -.10)
    ch.head(skin)
    head = ch.head_part
    for i, f in enumerate(head.faces):
        c = sum((head.verts[q] for q in f), Vector()) / len(f) - (HEAD + CENTER)
        if region(c):
            head.paints[i] = purple
    ch.face('1A1A22', '4F4E60', '3B2560', lid=.45, mouth_shape='open', lower_lid='B89A92', eye_h=.022)
    ch.hair_shell(purple, region, .016)
    curtain(ch, purple, purple_l, -.155, front_open=1.05, inflate=.020, flare=.030, clumps=13)
    layered_hair(ch, purple, purple_d, purple_l, 33, sides_len=.17, back_len=.21, fringe=9, fringe_len=.10, count=34,
                 width=.060, spread=1.9)
    rng = random.Random(4)
    for i in range(10):
        az = rng.uniform(-2.8, 2.8)
        root = scalp(az, .9, .01)
        n = outward(az, .4)
        ch.lock(tuple(root), [tuple(root + n * .05 + Vector((0, .01, 0))), tuple(root + n * .085 + Vector((0, -.02, 0)))],
                .030, purple_l if i % 3 == 0 else purple, thick=.45, normal=n)
    ch.lock(tuple(scalp(0.1, 1.4, .01)), [tuple(hs((.01, .19, .00))), tuple(hs((.035, .215, .015)))], .016, purple,
            bone='HairFront', normal=Vector((0, 0, -1)))
    ch.neck(skin)
    ch.torso(tee, .010, 1.538, .83)
    for s in (-1, 1):
        ch.arm(s, skin, start=2)
        ch.sleeve(s, tee, 1.20, .022, loose=1.18)
        ch.hand(s, skin)
    bandana(ch, -1, white, white_d, 1.15)
    pants_waist(ch, white, None)
    for s in (-1, 1):
        ch.pants_leg(s, white, bag=1.75, hem_y=.045, folds=.075, jogger=False, flare=.08, sides=28)
        ch.sneaker(s, dict(sole=P('1A1A1E', .8), outsole=P('0A0A0C', .9), upper=P('121216', .8), toe=P('121216', .8),
                           panel=P('1A1A20', .8), collar=P('121216', .8), lace=P('2A2A30', .8), tongue=P('121216', .8),
                           accent=P('26262C', .8)), high=False)


# =========================================================================== MAINO
def maino():
    return {'body': SLIM, 'skin_paint': P('EBC9B8', .75), 'build': build_maino}


def build_maino(ch):
    skin = ch.spec['skin_paint']
    shade = P('C9A08E', .8)
    black = P('121215', .9)
    black_l = P('2A2A2E', .9)
    hair = P('121218', .9)
    hair_l = P('262634', .9)
    region = hairline(.080, .020, -.09)
    ch.head(skin)
    head = ch.head_part
    for i, f in enumerate(head.faces):
        c = sum((head.verts[q] for q in f), Vector()) / len(f) - (HEAD + CENTER)
        if region(c):
            head.paints[i] = hair
    ch.face('2A1A14', '5A3A2A', '1A1416', lid=.40, mouth_shape='serious', lower_lid='8E6A62', eye_h=.022)
    # olheiras + cicatriz costurada sob o olho esquerdo
    deco = ch.p('MainoMarks', 'head', subdiv=False)
    o = Vector((0, HEAD.y, -.3))
    for sx in (-1, 1):
        ch.kit.decal(deco, [ch.head_part], band([(sx * .025 * SC, -.022 * SC + .002), (sx * .045 * SC, -.026 * SC + .002),
                                                  (sx * .060 * SC, -.020 * SC + .002)], .004), o, Vector((1, 0, 0)),
                     Vector((0, 1, 0)), Vector((0, 0, 1)), .0006, P('B48C82', .8), 1, .5)
    scar = [(.030 * SC, -.040 * SC), (.050 * SC, -.058 * SC), (.062 * SC, -.075 * SC)]
    ch.kit.decal(deco, [ch.head_part], band(scar, .0028), o, Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)), .0009,
                 P('6E4A46', .8), 1, .5)
    for t in (.2, .5, .8):
        cxy = Vector(scar[0]).lerp(Vector(scar[2]), t)
        ch.kit.decal(deco, [ch.head_part], band([(cxy.x - .006, cxy.y - .004), (cxy.x + .006, cxy.y + .004)], .0016), o,
                     Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)), .0012, P('3A2624', .8), 1, .5)
    ch.hair_shell(hair, region, .014)
    curtain(ch, hair, hair_l, -.105, front_open=1.05, inflate=.016, flare=.014, clumps=12)
    layered_hair(ch, hair, P('08080C', .9), hair_l, 55, sides_len=.12, back_len=.13, fringe=8, fringe_len=.10, count=28,
                 width=.056, spread=1.6)
    for s in (-1, 1):
        bone = 'HairLeft' if s < 0 else 'HairRight'
        tie = HEAD + hs((s * .098, -.092, .040))
        part = ch.p('PigtailTie', 'hair:' + bone)
        ch.kit.loft(part, [{'c': tie + Vector((0, .010, 0)), 'rx': .016}, {'c': tie - Vector((0, .010, 0)), 'rx': .016}], 14, 1,
                    P('E8E8EE', .6))
        rng = random.Random(9 + s)
        for j in range(6):
            off = Vector((s * rng.uniform(.006, .02), 0, rng.uniform(-.012, .012)))
            ch.lock(tuple(tie - HEAD), [tuple(tie - HEAD + off + Vector((s * .02, -.04, 0))),
                                         tuple(tie - HEAD + off * 2 + Vector((s * .03, -.085 - rng.uniform(0, .02), .004)))],
                    .026, hair_l if j == 2 else hair, thick=.5, bone=bone, normal=Vector((s, 0, -.3)).normalized())
    # cigarro no canto da boca
    cig = ch.p('Cigarette', 'head')
    m = HEAD + hs((.010, -.080, -.098))
    ch.kit.tube(cig, [m, m + Vector((.045, -.010, -.030))], .0032, 8, 1, P('EDE6DC', .7))
    ch.kit.tube(cig, [m - Vector((.004, -.001, -.002)), m + Vector((.010, -.002, -.007))], .0034, 8, 1, P('C08A55', .7))
    ch.kit.blob(cig, m + Vector((.046, -.010, -.031)), (.0034, .0034, .0034), P('E0502A', .4), 4, 8)
    ch.neck(skin)
    shirtless(ch, skin, shade)
    for s in (-1, 1):
        ch.arm(s, skin)
        ch.hand(s, skin)
    pants_waist(ch, black, P('4B3027', .7), P('B0B4BA', .35, .4), loops=black)
    for s in (-1, 1):
        ch.pants_leg(s, black, bag=1.28, hem_y=.50, folds=.03, jogger=False, flare=.08)
        frayed_hem(ch, s, black, .50, (ch.B['knee'] + .016) * 1.30 * 1.06, 20, 5)
        ch.leg(s, skin, start=3)
        tag = 'L' if s < 0 else 'R'
        # rasgos
        legs = [q for q in ch.kit.parts if q.name == 'PantsLeg' + tag]
        ch.emblem(legs, [(-.03, .0), (.0, .012), (.032, .004), (.02, -.008), (-.01, -.012)],
                  (s * .105, .58, -.5), skin, Vector((0, 0, 1)), .0014)
        ch.sneaker(s, dict(sole=P('1A1A1E', .8), outsole=P('0A0A0C', .9), upper=P('141418', .75), toe=P('141418', .75),
                           panel=P('1E1E24', .8), collar=P('141418', .8), lace=P('26262C', .8), tongue=P('141418', .8),
                           accent=P('1E1E24', .8)), high=False)


# =========================================================================== VOID (nova, Lendária)
def void():
    return {'body': MALE, 'skin_paint': P('E2C2B2', .75), 'build': build_void}


def omega_symbol(r=.06, t=.012):
    pts = []
    n = 24
    for i in range(n + 1):
        a = math.radians(-50) + math.radians(280) * i / n
        pts.append((math.cos(a + math.pi / 2) * r * -1 if False else math.sin(a) * r, math.cos(a) * r))
    outer = [(x, y) for x, y in pts]
    inner = [(x * (r - t) / r, y * (r - t) / r) for x, y in pts]
    return outer + inner[::-1]


def build_void(ch):
    skin = ch.spec['skin_paint']
    coat = P('1B1428', .85)
    coat_d = P('120D1C', .9)
    violet = P('A64DFF', .35)
    mask = P('17121F', .7)
    ch.head(skin)
    ch.face('F4E6FF', 'C77DFF', '0E0E12', lashes='0E0E12', glow=True, mouth='0E0E12', mouth_shape='serious', sclera='B66CFF', eye_h=.020)
    # rosto na sombra do capuz: tudo escuro menos os olhos
    for i, f in enumerate(ch.head_part.faces):
        c = sum((ch.head_part.verts[q] for q in f), Vector()) / len(f) - (HEAD + CENTER)
        if -c.z / max(.001, c.length) > .2:
            ch.head_part.paints[i] = mask
    for part in ch.kit.parts:
        if part.name == 'Nose':
            part.paints = [mask] * len(part.faces)
    # capuz levantado
    hood = ch.p('VoidHood', 'head')

    def hood_region(d):
        dd = d / SC
        front = -dd.z / max(.001, dd.length)
        return not (front > .55 and dd.y < .085)
    ch.hair_shell(coat, hood_region, .040, 'VoidHood')
    hood_edge = [p for p in ch.kit.parts if p.name == 'VoidHood'][-1]
    ch.hair_shell(violet, lambda d: (lambda dd: .44 < (-dd.z / max(.001, dd.length)) <= .55 and dd.y > -.11)(d / SC), .043,
                  'VoidHoodTrim')
    ch.neck(mask)
    ch.torso(coat_d, .006, 1.575, .83)
    gap = .30

    def coat_paint(u, t, p):
        a = (t + math.pi) % math.tau - math.pi
        if abs(abs(a) - gap) < .06:
            return violet
        if p.y < .50:
            return violet if p.y < .47 else coat
        return coat
    coat_part = ch.p('LongCoat', 'torso')
    B = ch.B
    rings = [{'c': (0, .42, .01), 'rx': .25, 'rf': .19, 'rb': .21, 'e': 2.2},
             {'c': (0, .62, .01), 'rx': .23, 'rf': .17, 'rb': .19, 'e': 2.2},
             {'c': (0, .84, 0), 'rx': B['hip'] + .05, 'rf': B['hip_f'] + .05, 'rb': B['hip_b'] + .05, 'e': 2.3},
             {'c': (0, 1.02, 0), 'rx': B['waist'] + .045, 'rf': B['waist_f'] + .04, 'rb': B['back'] + .04, 'e': 2.2},
             {'c': (0, 1.30, 0), 'rx': B['chest'] + .04, 'rf': B['chest_f'] + .04, 'rb': B['back'] + .045, 'e': 2.4},
             {'c': (0, 1.43, .002), 'rx': B['shoulder'] + .035, 'rf': .135, 'rb': .14, 'e': 2.9},
             {'c': (0, 1.50, .008), 'rx': B['shoulder'] * .70, 'rf': .10, 'rb': .115, 'e': 2.4},
             {'c': (0, 1.57, .012), 'rx': B['neck'] * 1.5, 'rf': .075, 'rb': .085, 'e': 2.0}]
    ch.kit.loft(coat_part, rings, 40, 3, coat_paint, theta_range=(gap, math.tau - gap))
    ch.emblem([coat_part], omega_symbol(.075, .016), (0, 1.25, .5), violet, Vector((0, 0, -1)), .002)
    pants_waist(ch, coat_d, P('0B0B0E', .6), violet)
    for s in (-1, 1):
        def sl(u, t, p):
            return violet if p.y < .90 else coat
        ch.sleeve(s, sl, .865, .024, folds=.03)
        ch.hand(s, skin, glove=P('0E0E12', .6), glove_fingers=True)
        ch.pants_leg(s, P('0F0F13', .9), bag=1.1, hem_y=.10, cuff=coat_d, folds=.03)
        ch.sneaker(s, dict(sole=P('A64DFF', .5), outsole=P('120D1C', .9), upper=P('15151B', .7), toe=P('15151B', .7),
                           panel=P('1E1830', .7), collar=P('15151B', .7), lace=P('A64DFF', .5), tongue=P('15151B', .8),
                           accent=P('A64DFF', .5)))


# =========================================================================== ZERO (nova, Épica)
def zero():
    return {'body': MALE, 'skin_paint': P('E9C3AA', .75), 'build': build_zero}


def build_zero(ch):
    plate = P('E8ECF2', .45)
    plate_d = P('AEB6C4', .5)
    suit = P('262B35', .8)
    cyan = P('2DE2FF', .2)
    visor = P('0A1A24', .15, .3)
    helm = ch.p('Helmet', 'head')
    ch.head_part = helm

    def deform(p):
        low = smooth((-p.y - .02) / .1)
        return Vector((p.x * (1 - .12 * low), p.y, p.z)) * SC
    ch.kit.blob(helm, HEAD + CENTER - Vector((0, .01, 0)), (.108, .128, .118), plate, 24, 32, deform=deform, e=2.3)
    vis = ch.p('Visor', 'head')

    def vdef(p):
        return Vector((p.x, p.y, p.z))
    ch.kit.blob(vis, HEAD + CENTER + Vector((0, -.012, -.074)) * SC, (.090 * SC, .050 * SC, .055 * SC),
                lambda d: cyan if d.y > .040 * SC else visor, 12, 24, e=2.6)
    deco = ch.p('HelmetStripe', 'head', subdiv=False)
    ch.kit.decal(deco, [helm], [(x * SC, .024 + (y - .024) * SC) for x, y in band([(0, .16), (0, .085)], .012)],
                 Vector((0, HEAD.y, -.3)), Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)), .0015, cyan, 1, .5)
    for s in (-1, 1):
        ant = ch.p('Antenna', 'head')
        b = HEAD + Vector((s * .118, .03, .02))
        ch.kit.blob(ant, b, (.016, .030, .030), plate_d, 6, 10)
        ch.kit.tube(ant, [b + Vector((s * .01, .02, .01)), b + Vector((s * .012, .11, .05))], [.006, .002], 6, 1, cyan)
    ch.neck(suit)
    torso = ch.torso(suit, .006, 1.575, .83)
    chest = ch.p('ChestPlate', 'torso')
    B = ch.B
    ch.kit.loft(chest, [{'c': (0, 1.12, -.01), 'rx': B['waist'] + .03, 'rf': B['waist_f'] + .035, 'rb': .02},
                        {'c': (0, 1.30, -.01), 'rx': B['chest'] + .03, 'rf': B['chest_f'] + .035, 'rb': .02},
                        {'c': (0, 1.46, -.005), 'rx': B['shoulder'] * .85, 'rf': .11, 'rb': .02}], 30, 3,
                lambda u, t, p: cyan if abs(p.y - 1.22) < .007 else plate, theta_range=(-1.55, 1.55))
    ch.emblem([chest], x_mark(.035, .035, .012), (0, 1.36, -.5), cyan, Vector((0, 0, 1)), .002)
    pack = ch.p('Backpack', 'torso')
    ch.kit.box(pack, (0, 1.30, .17), (.22, .28, .09), plate_d)
    ch.kit.box(pack, (0, 1.30, .218), (.12, .16, .012), cyan)
    for s in (-1, 1):
        tag = 'L' if s < 0 else 'R'
        ch.sleeve(s, suit, .875, .012, folds=.01)
        pad = ch.p('ShoulderPad', 'arm_' + tag)
        ch.kit.blob(pad, Vector((s * .245, 1.43, 0)), (.080, .055, .080), lambda d: cyan if abs(d.y + .02) < .005 else plate,
                    8, 16, e=2.5)
        guard = ch.p('Forearm', 'arm_' + tag)
        ch.kit.loft(guard, [{'c': (s * .242, 1.06, -.002), 'rx': .070}, {'c': (s * .242, .93, -.003), 'rx': .064},
                            {'c': (s * .242, .88, -.004), 'rx': .058}], 18, 2,
                    lambda u, t, p: cyan if abs(p.y - .99) < .006 else plate)
        ch.hand(s, P('E9C3AA', .7), glove=P('2E3440', .7), glove_fingers=True)
    pants_waist(ch, suit, plate_d, cyan)
    for s in (-1, 1):
        tag = 'L' if s < 0 else 'R'
        ch.pants_leg(s, suit, bag=1.06, hem_y=.10, folds=.012, cuff=plate_d)
        thigh = ch.p('ThighPlate', 'leg_' + tag)
        ch.kit.box(thigh, (s * .115, .74, -.075), (.10, .16, .04), plate, rotation=Matrix.Rotation(.05, 3, 'X'))
        knee = ch.p('KneePad', 'leg_' + tag)
        ch.kit.blob(knee, Vector((s * .105, .51, -.068)), (.052, .052, .030), lambda d: cyan if d.length < .02 else plate, 8, 14)
        ch.sneaker(s, dict(sole=P('2E3440', .6), outsole=P('14181F', .8), upper=P('E8ECF2', .45), toe=P('AEB6C4', .5),
                           panel=P('2E3440', .6), collar=P('E8ECF2', .45), lace=P('2DE2FF', .3), tongue=P('2E3440', .6),
                           accent=P('2DE2FF', .3)))


# =========================================================================== RAVEN (nova, Épica)
def raven():
    return {'body': FEMALE, 'skin_paint': P('E8BFA6', .72), 'build': build_raven}


def build_raven(ch):
    skin = ch.spec['skin_paint']
    hair = P('0E1220', .7)
    hair_l = P('2A3A66', .7)
    navy = P('1A2033', .8)
    feather = P('121620', .7)
    feather_l = P('2E3D66', .7)
    plum = P('2C1A2E', .85)
    violet = P('8E5BFF', .4)
    region = hairline(.070, .020, -.10)
    ch.head(skin)
    for i, f in enumerate(ch.head_part.faces):
        c = sum((ch.head_part.verts[q] for q in f), Vector()) / len(f) - (HEAD + CENTER)
        if region(c):
            ch.head_part.paints[i] = hair
    ch.face('2A1840', '8E5BFF', '14121C', lashes='0A0A10', mouth='A0525E', mouth_shape='smirk', lower_lid='6A4A8A',
            eye_w=.040, eye_h=.024)
    ch.hair_shell(hair, region, .015)
    # chanel assimétrico: franja longa lateral
    curtain(ch, hair, hair_l, -.12, front_open=1.0, inflate=.016, flare=.020, clumps=12)
    layered_hair(ch, hair, P('080A12', .7), hair_l, 77, sides_len=.13, back_len=.12, fringe=7, fringe_len=.11, count=28,
                 width=.058, part_x=-.35, spread=1.6)
    ch.neck(skin)
    ch.torso(P('16131C', .85), .004, 1.53, .83)
    gap = .62
    jacket = ch.torso(jacket_paint(navy, violet, P('B8BEC8', .3, .3), gap, 1.17, navy), .028, 1.49, 1.15,
                      theta_range=(gap, math.tau - gap), name='CropJacket')
    rng = random.Random(12)
    for s in (-1, 1):
        tag = 'L' if s < 0 else 'R'
        for i in range(11):
            a = rng.uniform(-.9, .9)
            base = Vector((s * (.17 + .05 * i / 10), 1.50 - .012 * i, math.sin(a) * .07))
            tip = base + Vector((s * (.08 + rng.uniform(0, .04)), -.10 - rng.uniform(0, .05), math.sin(a) * .02))
            part = ch.p('Feather', 'arm_' + tag)
            ch.kit.tube(part, [base, (base + tip) / 2 + Vector((0, .01, 0)), tip], [.022, .020, .002], 6, 2,
                        feather_l if i % 3 == 0 else feather, flatten=.25, front_ref=Vector((0, 1, 0)))
        ch.sleeve(s, navy, .875, .016, cuff=violet, folds=.02)
        ch.hand(s, skin, glove=P('141418', .6))
    pants_waist(ch, plum, P('111114', .5), violet)
    for s in (-1, 1):
        def legging(u, t, p, s=s):
            a = (t + math.pi) % math.tau - math.pi
            if .62 < p.y < .90 and abs(a - s * 1.4) < .35:
                return violet
            return plum
        ch.pants_leg(s, legging, bag=.95, hem_y=.24, folds=.01, jogger=False)
        tag = 'L' if s < 0 else 'R'
        boot = ch.p('Boot', 'foot_' + tag)
        x = s * .105
        ch.kit.loft(boot, [{'c': (x, .40, -.030), 'rx': .064}, {'c': (x, .26, -.034), 'rx': .056},
                           {'c': (x, .14, -.040), 'rx': .050}], 18, 2,
                    lambda u, t, p: violet if p.y > .385 else P('0E0E12', .5), cap_start=False)
        ch.sneaker(s, dict(sole=P('0E0E12', .6), outsole=P('08080A', .8), upper=P('0E0E12', .5), toe=P('0E0E12', .5),
                           panel=P('16161C', .5), collar=P('0E0E12', .5), lace=P('8E5BFF', .5), tongue=P('0E0E12', .6),
                           accent=P('8E5BFF', .5)))


# =========================================================================== VEX (nova, Rara)
def vex():
    return {'body': FEMALE, 'skin_paint': P('D6A184', .72), 'build': build_vex}


def build_vex(ch):
    skin = ch.spec['skin_paint']
    pink = P('FF3D9A', .8)
    pink_d = P('C21E72', .8)
    pink_l = P('FF7BC0', .8)
    yellow = P('FFD02A', .7)
    black = P('141418', .85)
    teal = P('1F8C8C', .85)
    teal_d = P('16696A', .85)
    region = hairline(.075, .035, -.06)
    side = hairline(.075, .005, -.08)
    ch.head(skin)
    for i, f in enumerate(ch.head_part.faces):
        c = sum((ch.head_part.verts[q] for q in f), Vector()) / len(f) - (HEAD + CENTER)
        if region(c):
            ch.head_part.paints[i] = pink
        elif side(c) and c.x > 0:
            ch.head_part.paints[i] = P('3A1A2A', .9)
    ch.face('3A1E12', '7A4A22', '2A1612', mouth='9E4A52', mouth_shape='smirk', lower_lid='9A6A52', blush='D97A78',
            eye_w=.040, eye_h=.025)
    ch.hair_shell(pink, lambda d: region(d) and d.x < .06 * SC, .013)
    rng = random.Random(31)
    for i in range(22):
        az = rng.uniform(-2.4, .9)
        el = rng.uniform(.5, 1.3)
        root = scalp(az, el, .004)
        n = outward(az, el)
        tip = root + (n * .5 + Vector((-.9, -.25, -.25))).normalized() * rng.uniform(.06, .10)
        ch.lock(tuple(root), [tuple((root + tip) / 2 + n * .02), tuple(tip)], .034, pink_l if i % 4 == 0 else
                (pink_d if i % 5 == 0 else pink), thick=.45, normal=n, taper=.7)
    for s in (-1, 1):
        earring(ch, s, P('FFD02A', .3, .5), r=.008)
    ch.neck(skin)
    ch.torso(black, .004, 1.538, .83)
    gap = .70

    def jk(u, a, pos):
        if 1.20 < pos.y < 1.26:
            return black
        return None
    ch.torso(jacket_paint(yellow, black, P('202024', .4), gap, 1.10, black, jk), .030, 1.49, 1.07,
             theta_range=(gap, math.tau - gap), name='CropJacket')
    ch.torso(skin, 0.0, 1.07, .98, name='Midriff') if False else None
    hood_roll(ch, yellow, black, .92, gap=.75)
    for s in (-1, 1):
        def sp(u, t, p):
            return black if (1.20 < p.y < 1.26 or p.y < .905) else yellow
        ch.arm(s, skin, start=6)
        ch.sleeve(s, sp, .875, .020, folds=.035)
        ch.hand(s, skin)
    pants_waist(ch, teal, P('141418', .6), P('FFD02A', .3, .4), loops=teal_d)
    for s in (-1, 1):
        ch.pants_leg(s, teal, bag=1.3, hem_y=.10, cuff=teal_d, folds=.05)
        ch.cargo_pocket(s, teal_d, teal, y=.60)
        ch.sneaker(s, dict(sole=P('F4F4F4', .7), outsole=P('FF3D9A', .7), upper=P('F4F4F4', .7), toe=P('F4F4F4', .7),
                           panel=P('FF3D9A', .7), collar=P('F4F4F4', .7), lace=P('FFD02A', .7), tongue=P('FF3D9A', .7),
                           accent=P('141418', .7)))


SKINS = {'tuneco': tuneco, 'martin': martin, 'mr_shadow': mr_shadow, 'kuro': kuro, 'maino': maino,
         'void': void, 'zero': zero, 'raven': raven, 'vex': vex}
