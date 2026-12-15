"""Omega X 0.1.7 Rebirth: personagens reconstruídos do zero.

Uso:  /opt/bpyenv/bin/python tools/rebirth/build_characters_017.py [--model=tuneco,martin] [--lite]
      --lite (0.1.9): versão leve sem o nível de subdivisão, gravada como <skin>_lite.glb,
      usada por bots e outros jogadores (e pelo jogador no preset Economia).
Saída: art/models/<id>.glb (mesmo esqueleto/nomes de ossos das versões anteriores),
       art/models/skin_stats_017.json.
Estilo: proporções robustas de battle royale cartoon (cabeça um pouco maior,
mãos grandes, sola grossa), sombreamento suave, cores sólidas por face.
"""
import json
import math
import sys
from pathlib import Path

import bpy  # noqa: F401
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from character_kit_017 import (Kit, Paint, smooth, lerp, circle, almond, band, clip_convex, mirror_u,  # noqa: E402
                               star, heart, FRONT, RIGHT, UP, P, MALE, FEMALE, SLIM)

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'art/models'
HEAD = Vector((0, 1.71, -.004))
SHOULDER_X = .242

def torso_rings(B, inflate=0.0, top=1.535, bottom=.83):
    d = inflate
    rings = [
        (bottom, B['hip'] * .97, B['hip_f'], B['hip_b'] * .95, 2.3, 0),
        (.92, B['hip'], B['hip_f'], B['hip_b'], 2.3, 0),
        (1.02, B['waist'] + .010, B['waist_f'] + .002, B['back'] - .002, 2.2, 0),
        (1.11, B['waist'], B['waist_f'], B['back'] - .006, 2.2, 0),
        (1.21, (B['waist'] + B['chest']) / 2 + .006, B['chest_f'] - .010, B['back'] - .002, 2.3, 0),
        (1.30, B['chest'], B['chest_f'], B['back'] + .004, 2.4, 0),
        (1.38, B['chest'] + .012, B['chest_f'] - .010, B['back'] + .004, 2.6, 0),
        (1.43, B['shoulder'], .098, .102, 2.9, .002),
        (1.47, B['shoulder'] * .94, .086, .094, 2.8, .004),
        (1.505, B['shoulder'] * .66, .070, .082, 2.4, .008),
        (1.538, B['neck'] * 1.30, .058, .066, 2.0, .010),
        (1.575, B['neck'] * 1.12, .052, .058, 2.0, .012),
    ]
    out = []
    for y, rx, rf, rb, e, dz in rings:
        if y > top + 1e-6 or y < bottom - 1e-6:
            continue
        out.append({'c': (0, y, dz), 'rx': rx + d, 'rf': rf + d, 'rb': rb + d, 'e': e})
    return out


def y_mapper(rings):
    ys = [r['c'][1] for r in rings]
    n = len(ys) - 1

    def f(u):
        x = u * n
        i = min(n - 1, int(x))
        return lerp(ys[i], ys[i + 1], x - i)
    return f


def bust_shape(B, rings):
    ymap = y_mapper(rings)
    if B['bust'] <= 0:
        return None

    def shape(u, theta):
        y = ymap(u)
        a = (theta + math.pi) % math.tau - math.pi
        lobe = max(0.0, 1 - ((abs(a) - .42) / .34) ** 2)
        vertical = max(0.0, 1 - ((y - 1.30) / .075) ** 2)
        return 1 + B['bust'] * 4.0 * lobe * vertical
    return shape


def arm_points(side):
    x = side * SHOULDER_X
    return [(side * .196, 1.432, .004), (side * .232, 1.405, .002), (x, 1.32, 0), (x, 1.22, 0), (x, 1.14, 0),
            (x, 1.04, -.002), (x, .94, -.003), (x, .853, -.004)]


def arm_radii(B, inflate=0.0):
    # (lateral, frente, costas)
    r = [B['delt'] * .82, B['delt'], B['bicep'] * 1.05, B['bicep'], B['elbow'], B['forearm'], B['forearm'] * .86,
         B['wrist']]
    return [(v + inflate) for v in r]


def leg_points(side):
    x = side * .105
    def z(y):
        return -.055 * max(0.0, (.51 - y) / .465)
    return [(side * .084, 1.015, .004), (side * .098, .87, -.002), (x, .70, -.004), (x, .57, -.004), (x, .50, z(.5)),
            (x, .40, z(.40) + .006), (x, .28, z(.28) + .004), (x, .16, z(.16)), (x, .11, z(.11))]


def leg_radii(B, inflate=0.0):
    r = [B['thigh'] * 1.03, B['thigh'], B['thigh'] * .90, B['knee'] * 1.05, B['knee'], B['calf'], B['calf'] * .86,
         B['ankle'] * 1.05, B['ankle']]
    return [v + inflate for v in r]


# =========================================================================== peças
class Character:
    def __init__(self, spec):
        self.spec = spec
        self.kit = Kit()
        self.B = spec['body']
        self.head_part = None
        self.extra_bones = spec.get('extra_bones', 'hair')

    def p(self, name, cat, flat=False, subdiv=True):
        return self.kit.part(name, cat, flat, subdiv)

    # ------------------------------------------------------------------ tronco
    def torso(self, paint, inflate=0.0, top=1.535, bottom=.83, theta_range=None, sides=36, name='Torso', cat='torso'):
        rings = torso_rings(self.B, inflate, top, bottom)
        part = self.p(name, cat)
        self.kit.loft(part, rings, sides, 3, paint, theta_range=theta_range, shape=bust_shape(self.B, rings),
                      cap_start=(theta_range is None and bottom < .9) and .02)
        return part

    def neck(self, paint):
        part = self.p('Neck', 'neck')
        n = self.B['neck']
        self.kit.loft(part, [{'c': (0, 1.48, .012), 'rx': n * 1.15, 'rf': n * 1.0, 'rb': n * 1.1},
                             {'c': (0, 1.56, .010), 'rx': n, 'rf': n * .92, 'rb': n},
                             {'c': (0, 1.66, .012), 'rx': n * .95, 'rf': n * .88, 'rb': n * .95}], 16, 2, paint)
        return part

    # ------------------------------------------------------------------ braços
    def arm(self, side, paint, inflate=0.0, start=0, end=None, name='Arm', sides=18, shape=None, cap_end=False,
            cap_start=True):
        pts = arm_points(side)
        rad = arm_radii(self.B, inflate)
        end = len(pts) if end is None else end
        pts, rad = pts[start:end], rad[start:end]
        rings = [{'c': c, 'rx': r, 'rf': r * 1.02, 'rb': r * 1.04} for c, r in zip(pts, rad)]
        part = self.p(name + ('L' if side < 0 else 'R'), 'arm_' + ('L' if side < 0 else 'R'))
        self.kit.loft(part, rings, sides, 3, paint, cap_start=cap_start, cap_end=cap_end, shape=shape)
        return part

    def sleeve(self, side, paint, length_y, inflate=.014, name='Sleeve', cuff=None, sides=20, folds=0.0, loose=1.0):
        pts = arm_points(side)
        rad = arm_radii(self.B, inflate)
        rings = []
        for c, r in zip(pts, rad):
            if c[1] < length_y - 1e-6:
                break
            rings.append({'c': c, 'rx': r * loose, 'rf': r * 1.03 * loose, 'rb': r * 1.06 * loose})
        # termina exatamente na altura pedida
        last = Vector(rings[-1]['c'])
        if abs(last.y - length_y) > .005:
            x = side * SHOULDER_X
            rings.append({'c': (x, length_y, -.003), 'rx': rings[-1]['rx'] * .98, 'rf': rings[-1]['rf'] * .98,
                          'rb': rings[-1]['rb'] * .98})
        shape = None
        if folds:
            ymap = y_mapper(rings)
            def shape(u, theta):
                y = ymap(u)
                return 1 + folds * math.sin(theta * 3 + y * 40) * math.sin(y * 25) ** 2
        part = self.p(name + ('L' if side < 0 else 'R'), 'arm_' + ('L' if side < 0 else 'R'))
        self.kit.loft(part, rings, sides, 3, paint, cap_start=True, shape=shape)
        if cuff:
            c = Vector(rings[-1]['c'])
            r = rings[-1]['rx']
            ring = self.p('Cuff' + ('L' if side < 0 else 'R'), part.category)
            self.kit.loft(ring, [{'c': c + Vector((0, .018, 0)), 'rx': r + .002}, {'c': c - Vector((0, .006, 0)), 'rx': r + .003},
                                 {'c': c - Vector((0, .012, 0)), 'rx': r - .004}], sides, 1, cuff)
        return part

    # ------------------------------------------------------------------ mãos
    def hand(self, side, skin, glove=None, glove_fingers=False, cuff=None):
        s = side
        W = Vector((s * SHOULDER_X, .835, -.004))
        tag = 'L' if s < 0 else 'R'
        palm = self.p('Palm' + tag, 'hand_' + tag)
        pc = glove or skin
        # Palma robusta (estilo cartoon), dorso levemente convexo.
        self.kit.blob(palm, W + Vector((0, -.038, -.002)), (.019, .043, .041), pc, 8, 16, e=2.6, e_vert=2.4,
                      rotation=Matrix.Rotation(math.radians(90), 3, 'Y'))
        if cuff:
            band_part = self.p('WristBand' + tag, 'hand_' + tag)
            self.kit.loft(band_part, [{'c': W + Vector((0, .018, 0)), 'rx': .036, 'rf': .033},
                                      {'c': W + Vector((0, -.006, 0)), 'rx': .037, 'rf': .034}], 16, 2, cuff)
        lengths = [.052, .058, .054, .043]
        radii = [.0102, .0106, .0100, .0088]
        for i, name in enumerate(['Index', 'Middle', 'Ring', 'Pinky']):
            fx = W.x + (-s) * (.027 - i * .018)
            k = Vector((fx, .762, -.004))
            L = lengths[i]
            r = radii[i]
            finger = self.p(name + tag, 'finger_' + tag + '_' + name)
            fpaint = glove if (glove and glove_fingers) else skin
            pts = [k + Vector((0, .010, .002)), k, k + Vector((0, -L * .48, -.006)), k + Vector((0, -L * .86, -.016)),
                   k + Vector((0, -L, -.022))]
            self.kit.tube(finger, pts, [r, r, r * .95, r * .86, r * .55], 10, 2, fpaint, flatten=.92)
            if glove and not glove_fingers:
                ring = self.p(name + 'GloveEdge' + tag, 'finger_' + tag + '_' + name)
                self.kit.tube(ring, [k + Vector((0, .006, .0)), k + Vector((0, -.012, -.002))], [r * 1.12, r * 1.10], 10, 1,
                              glove, cap_start=False, cap_end=False)
        thumb = self.p('Thumb' + tag, 'finger_' + tag + '_Thumb')
        base = W + Vector((-s * .030, -.026, -.012))
        pts = [base, base + Vector((-s * .010, -.020, -.014)), base + Vector((-s * .012, -.040, -.026)),
               base + Vector((-s * .010, -.050, -.032))]
        self.kit.tube(thumb, pts, [.0135, .0122, .0105, .006], 10, 2, glove if (glove and glove_fingers) else skin)
        if glove and not glove_fingers:
            tip = self.p('ThumbGlove' + tag, 'finger_' + tag + '_Thumb')
            self.kit.tube(tip, pts[:2], [.0145, .0132], 10, 1, glove, cap_start=False, cap_end=False)
        return palm

    # ------------------------------------------------------------------ pernas
    def leg(self, side, paint, inflate=0.0, name='Leg', start=0, end=None, sides=20, shape=None, cap_end=False):
        pts = leg_points(side)
        rad = leg_radii(self.B, inflate)
        end = len(pts) if end is None else end
        rings = [{'c': c, 'rx': r, 'rf': r * .98, 'rb': r * 1.05} for c, r in zip(pts[start:end], rad[start:end])]
        part = self.p(name + ('L' if side < 0 else 'R'), 'leg_' + ('L' if side < 0 else 'R'))
        self.kit.loft(part, rings, sides, 3, paint, cap_end=cap_end, shape=shape)
        return part

    def pants_leg(self, side, paint, bag=1.0, hem_y=.10, cuff=None, name='PantsLeg', folds=.03, sides=24, top_y=.99,
                  flare=0.0, jogger=None):
        pts = leg_points(side)
        rad = leg_radii(self.B, .016)
        rings = []
        for c, r in zip(pts, rad):
            if c[1] > top_y + 1e-6:
                continue
            y = c[1]
            loose = 1 + (bag - 1) * smooth((.95 - y) / .35)
            rings.append({'c': c, 'rx': r * loose, 'rf': r * loose, 'rb': r * loose * 1.04})
        if jogger is None:
            jogger = hem_y <= .12
        if not jogger:
            rings = [r for r in rings if r['c'][1] >= hem_y + .03]
            last = rings[-1]
            x = side * .105
            zz = -.055 * max(0.0, (.51 - hem_y) / .465)
            rings.append({'c': (x, hem_y, zz), 'rx': last['rx'] * (1 + flare), 'rf': last['rf'] * (1 + flare),
                          'rb': last['rb'] * (1 + flare)})
        else:
            # Calça tipo jogger: punho preso acima do cano do tênis, com volume empilhado.
            rings = [r for r in rings if r['c'][1] > .20]
            x = side * .105
            rings.append({'c': (x, .175, -.042), 'rx': self.B['ankle'] + .016, 'rf': self.B['ankle'] + .016,
                          'rb': self.B['ankle'] + .020})
            rings[-2]['rx'] *= 1.08
            rings[-2]['rf'] *= 1.08
        ymap = y_mapper(rings)

        def shape(u, theta):
            y = ymap(u)
            wrinkle = math.sin(theta * 2 + y * 31) * math.sin(y * 21) ** 2
            stack = smooth((.36 - y) / .20) * math.sin(y * 70 + theta) * .5
            return 1 + folds * (wrinkle + stack)
        part = self.p(name + ('L' if side < 0 else 'R'), 'leg_' + ('L' if side < 0 else 'R'))
        self.kit.loft(part, rings, sides, 3, paint, shape=shape)
        if cuff and jogger:  # punho do jogger
            last = rings[-1]
            c = Vector(last['c'])
            band_part = self.p('PantsCuff' + ('L' if side < 0 else 'R'), part.category)
            self.kit.loft(band_part, [{'c': c + Vector((0, .028, 0)), 'rx': last['rx'] + .002, 'rb': last['rb'] + .002},
                                      {'c': c, 'rx': last['rx'] + .003, 'rb': last['rb'] + .003},
                                      {'c': c - Vector((0, .006, 0)), 'rx': last['rx'] - .004, 'rb': last['rb'] - .004}],
                          sides, 1, cuff)
        return part

    def cargo_pocket(self, side, paint, flap, y=.62, strap=None):
        tag = 'L' if side < 0 else 'R'
        part = self.p('CargoPocket' + tag, 'leg_' + tag)
        x = side * (.105 + self.B['thigh'] * 1.0 + .03)
        self.kit.box(part, (x, y, .004), (.036, .105, .085), paint, rotation=Matrix.Rotation(-side * .06, 3, 'Z'))
        self.kit.box(part, (x + side * .004, y + .048, .002), (.038, .026, .090), flap,
                     rotation=Matrix.Rotation(-side * .06, 3, 'Z'))
        return part

    # ------------------------------------------------------------------ tênis
    def sneaker(self, side, colors, high=True, name='Sneaker'):
        """colors: dict sole, upper, toe, panel, collar, lace, accent."""
        tag = 'L' if side < 0 else 'R'
        part = self.p(name + tag, 'foot_' + tag)
        x = side * .105
        k = self.kit
        sole_c = Vector((x, .022, -.062))
        # Sola grossa arredondada (2 tons: borda branca, solado escuro)
        k.box(part, sole_c, (.128, .050, .320), lambda d: colors['outsole'] if d.y < -.012 else colors['sole'],
              bevel_e=3.2, rows=8, cols=24)

        def upper_paint(d):
            pz = d.z
            if pz < -.075:
                return colors['toe']
            if d.y > .045:
                return colors['collar']
            if abs(d.x) > .035 and -.06 < pz < .06 and d.y < .045:
                return colors['panel']
            return colors['upper']

        def deform(p):
            # frente baixa e arredondada, calcanhar alto
            front = smooth((-p.z) / .13)
            p = Vector((p.x * (1 - .10 * front), p.y * (1 - .52 * front) - .014 * front, p.z))
            return p
        k.blob(part, Vector((x, .080, -.060)), (.058, .066, .142), upper_paint, 10, 22, deform=deform, e=2.4, e_vert=2.2)
        if high:
            collar = self.p(name + 'Collar' + tag, 'foot_' + tag)
            k.loft(collar, [{'c': (x, .10, .006), 'rx': .050, 'rf': .046, 'rb': .054},
                            {'c': (x, .145, .004), 'rx': .049, 'rf': .045, 'rb': .053, 'e': 2.2},
                            {'c': (x, .168, .002), 'rx': .051, 'rf': .047, 'rb': .055}], 18, 2,
                   lambda u, t, p: colors['collar'] if u > .55 else colors['panel'])
            # língua
            k.box(collar, (x, .150, -.040), (.040, .060, .018), colors['tongue'],
                  rotation=Matrix.Rotation(-.35, 3, 'X'))
        # cadarços: barras transversais
        for i in range(4):
            z = -.030 - i * .020
            y = .116 - i * .014
            k.box(part, (x, y, z), (.050, .009, .011), colors['lace'], rotation=Matrix.Rotation(.45, 3, 'X'), rows=4, cols=8)
        # faixa lateral original (raio "X") nos dois lados
        for out in (-1, 1):
            pts = [(-.040, .060), (.010, .085), (.050, .055)]
            k.decal(part, [part], band(pts, [.012, .016, .006]), Vector((x + out * .2, 0, -.060)) + Vector((0, 0, 0)),
                    Vector((0, 0, -1)), Vector((0, 1, 0)), Vector((-out, 0, 0)), .0012, colors['accent'], subdiv=1)
        return part

    def dress_shoe(self, side, color, sole):
        tag = 'L' if side < 0 else 'R'
        part = self.p('DressShoe' + tag, 'foot_' + tag)
        x = side * .105
        self.kit.box(part, (x, .014, -.060), (.100, .028, .275), sole, bevel_e=3.0, rows=6, cols=20)

        def deform(p):
            front = smooth((-p.z) / .12)
            return Vector((p.x * (1 - .14 * front), p.y * (1 - .55 * front) - .01 * front, p.z))
        self.kit.blob(part, Vector((x, .062, -.058)), (.047, .050, .126), color, 10, 22, deform=deform, e=2.3)
        collar = self.p('Sock' + tag, 'foot_' + tag)
        self.kit.loft(collar, [{'c': (x, .09, .004), 'rx': .044}, {'c': (x, .13, .0), 'rx': .042}], 16, 1, color)
        return part

    # ------------------------------------------------------------------ cabeça
    def head(self, skin, hair_paint=None, hairline=None, shell=None):
        """Cabeça esculpida: crânio arredondado, maçãs, mandíbula e queixo definidos."""
        part = self.p('Head', 'head')
        self.head_part = part
        k = self.kit
        scale = self.B.get('head', 1.0)
        jaw = self.spec.get('jaw', 1.0)

        def deform(p):
            x, y, z = p.x, p.y, p.z
            low = smooth((-y - .005) / .105)
            x *= 1 - (.12 * jaw) * low
            front = smooth((-z - .02) / .08)
            y = y * (1 + .16 * front * smooth(-y / .08))
            z += -.010 * low * front
            if z < -.064:
                z = -.064 + (z + .064) * .72
            cheek = math.exp(-((y + .018) / .028) ** 2) * math.exp(-((abs(x) - .066) / .022) ** 2) * front
            x += math.copysign(.006 * cheek, x)
            z -= .004 * cheek
            back = smooth(z / .06) * smooth((y + .02) / .06)
            z += .010 * back
            nape = smooth(z / .05) * smooth((-y - .05) / .05)
            y += .018 * nape
            z -= .02 * nape
            return Vector((x, y, z)) * scale

        def paint(d):
            if hairline and hairline(d):
                return hair_paint
            return skin
        k.blob(part, HEAD + Vector((0, .024, .004)), (.095, .118, .106), paint, 24, 32, deform=deform, e=2.1)
        # orelhas
        for s in (-1, 1):
            ear = self.p('Ear' + ('L' if s < 0 else 'R'), 'head')
            sc = self.B.get('head', 1.0)
            ec = HEAD + Vector((0, .024, .004)) + (Vector((s * .093, -.020, .012))) * sc
            k.blob(ear, ec, (.012 * sc, .028 * sc, .019 * sc), skin, 6, 10,
                   rotation=Matrix.Rotation(s * .25, 3, 'Y'))
            k.blob(ear, ec + Vector((s * .009 * sc, 0, -.002)), (.004, .017 * sc, .011 * sc), P('B98377'), 4, 8,
                   rotation=Matrix.Rotation(s * .25, 3, 'Y'))
        if shell:
            self.hair_shell(*shell)
        return part

    def surface(self, x, y, part=None, direction=Vector((0, 0, 1)), origin_z=-.5):
        part = part or self.head_part
        tree = part.bvh()
        hit = tree.ray_cast(Vector((x, y, origin_z)), direction, 2.0)
        return hit[0], hit[1]

    def face(self, eyes, iris, brow, lashes='1A1214', mouth='8A5558', nose=True, heart_mark=None, star_mark=None,
             lid=0.0, eye_w=.039, eye_h=.024, eye_y=.0, eye_x=.040, lower_lid=None, brow_tilt=0.0, freckles=None,
             blush=None, mouth_shape='neutral', glow=False, sclera='F4F1EE', skin=None):
        k = self.kit
        h = self.head_part
        dirv = Vector((0, 0, 1))
        ax_u, ax_v = Vector((1, 0, 0)), Vector((0, 1, 0))
        deco = self.p('FaceDetails', 'head', subdiv=False)
        hy = HEAD.y
        sc = self.B.get('head', 1.0)

        def S(outline):
            return [(u * sc, .024 + (v - .024) * sc) for u, v in outline]
        def dec(outline, *args, **kwargs):
            return k.decal(deco, [h], S(outline), *args, **kwargs)
        for s in (-1, 1):
            cx = s * eye_x
            o = Vector((0, hy, -.2))
            shape = almond(eye_w, eye_h, 28, cx=cx, cy=eye_y, outer_lift=s * .10, lower=.62)
            if s < 0:
                shape = shape[::-1]
            # garante CCW
            area = sum(shape[i][0] * shape[(i + 1) % len(shape)][1] - shape[(i + 1) % len(shape)][0] * shape[i][1]
                       for i in range(len(shape)))
            if area < 0:
                shape = shape[::-1]
            dec(shape, o, ax_u, ax_v, dirv, .0007, P(sclera, .6), subdiv=2)
            ir = eye_h * .52
            iris_c = (cx + s * .001, eye_y - eye_h * .05)
            if lid > 0:
                iris_c = (iris_c[0], iris_c[1] - lid * eye_h * .18)
            iris_poly = clip_convex(circle(ir, 22, *iris_c), shape)
            if len(iris_poly) >= 3:
                dec(iris_poly, o, ax_u, ax_v, dirv, .0013, P(iris, .5), subdiv=2)
            inner = clip_convex(circle(ir * .62, 18, iris_c[0], iris_c[1] - ir * .08), shape)
            if len(inner) >= 3:
                dec(inner, o, ax_u, ax_v, dirv, .0017, P(eyes, .5), subdiv=1)
            pupil = clip_convex(circle(ir * .38, 14, *iris_c), shape)
            if len(pupil) >= 3:
                dec(pupil, o, ax_u, ax_v, dirv, .0021, P('0A0A10' if not glow else 'FFFFFF', .4), subdiv=1)
            hl = circle(ir * .22, 10, iris_c[0] - s * ir * .35, iris_c[1] + ir * .38)
            dec(hl, o, ax_u, ax_v, dirv, .0025, P('FFFFFF', .3), subdiv=0)
            # pálpebra superior/cílios: faixa grossa seguindo o arco de cima
            top = [(cx - s * eye_w * .55, eye_y - eye_h * .05 + .001)]
            for i in range(1, 10):
                t = i / 10
                u = -eye_w / 2 + eye_w * t
                v = math.sin(math.pi * t) * eye_h / 2 + .10 * (u / (eye_w / 2)) * eye_h * .5 * s
                top.append((cx + s * u if s > 0 else cx - u, eye_y + v))
            top = sorted(top, key=lambda q: q[0])
            outer_end = (cx + s * eye_w * .60, eye_y + eye_h * .32)
            top = [q for q in top]
            if s > 0:
                top.append(outer_end)
            else:
                top.insert(0, outer_end)
            widths = [.0016 + .0032 * math.sin(math.pi * i / (len(top) - 1)) + lid * .006 for i in range(len(top))]
            dec(band(top, widths), o, ax_u, ax_v, dirv, .0029, P(lashes, .7), subdiv=1)
            if lid > 0:
                # pálpebra pesada: cobre a metade de cima com pele
                lid_poly = clip_convex([(cx - eye_w, eye_y + eye_h), (cx + eye_w, eye_y + eye_h),
                                        (cx + eye_w, eye_y + eye_h * (.5 - lid)), (cx - eye_w, eye_y + eye_h * (.5 - lid))], shape)
                area = 0
                if len(lid_poly) >= 3:
                    dec(lid_poly, o, ax_u, ax_v, dirv, .0027, skin or P('E0B8A6'), subdiv=1)
            if lower_lid:
                low = [(cx - s * eye_w * .30, eye_y - eye_h * .40), (cx, eye_y - eye_h * .47), (cx + s * eye_w * .40, eye_y - eye_h * .30)]
                low = sorted(low, key=lambda q: q[0])
                dec(band(low, [.0008, .0014, .0006]), o, ax_u, ax_v, dirv, .0012, P(lower_lid, .8), subdiv=1)
            # sobrancelha
            by = eye_y + eye_h * .95 + .006
            bpts = [(cx - s * .019, by - .001 + brow_tilt), (cx - s * .002, by + .0045), (cx + s * .017, by + .003),
                    (cx + s * .025, by - .003)]
            bpts = sorted(bpts, key=lambda q: q[0])
            bw = [.0052, .0060, .0046, .0018] if s > 0 else [.0018, .0046, .0060, .0052]
            dec(band(bpts, bw), o, ax_u, ax_v, dirv, .0018, P(brow, .8), subdiv=1)
        # nariz pequeno: volume suave + sombra
        if nose:
            tip, n = self.surface(0, hy + .024 + (-.040 - .024) * sc)
            if tip:
                nz = self.p('Nose', 'head')
                k.blob(nz, tip + Vector((0, .008, .003)), (.0095 * sc, .013 * sc, .0065 * sc), self.spec['skin_paint'], 6, 10)
                dec(band([(-.008, -.044), (-.003, -.047), (.003, -.047), (.008, -.044)],
                                        [.0012, .0016, .0016, .0012]), Vector((0, hy, -.2)), ax_u, ax_v, dirv, .0008,
                        P('B27E70', .8), subdiv=1)
        # boca
        my = -.074
        if mouth_shape == 'smirk':
            mpts = [(-.016, my + .001), (-.004, my - .0015), (.010, my - .0005), (.019, my + .004)]
        elif mouth_shape == 'open':
            mpts = None
            dec(almond(.016, .008, 16, cy=my - .001, lower=1.0), Vector((0, hy, -.2)), ax_u, ax_v, dirv,
                    .0010, P('4A2226', .8), subdiv=1)
        elif mouth_shape == 'serious':
            mpts = [(-.015, my), (0, my - .0008), (.015, my)]
        else:
            mpts = [(-.016, my + .002), (0, my - .001), (.016, my + .002)]
        if mpts:
            dec(band(mpts, [.0012] + [.0026] * (len(mpts) - 2) + [.0012]), Vector((0, hy, -.2)), ax_u,
                    ax_v, dirv, .0010, P(mouth, .8), subdiv=1)
            dec(band([(-.006, my - .009), (0, my - .010), (.006, my - .009)], [.001, .0026, .001]),
                    Vector((0, hy, -.2)), ax_u, ax_v, dirv, .0008, P('C99484', .8), subdiv=1)
        if heart_mark:
            dec(heart(.022, -.058 * heart_mark[1], -.030), Vector((0, hy, -.2)), ax_u, ax_v, dirv, .0012,
                    P(heart_mark[0], .7), subdiv=1)
        if star_mark:
            dec(star(4, .021, .005, star_mark[1] * .040, .023), Vector((0, hy, -.2)), ax_u, ax_v, dirv,
                    .0032, P(star_mark[0], .7), subdiv=1)
        if blush:
            for s in (-1, 1):
                dec(circle(.012, 14, s * .052, -.036, .007), Vector((0, hy, -.2)), ax_u, ax_v, dirv,
                        .0005, P(blush, .9), subdiv=1)
        return deco

    # ------------------------------------------------------------------ cabelo
    def hair_shell(self, paint, region, inflate=.010, name='HairShell'):
        """Casca de volume acompanhando o crânio, só onde region(d) é verdadeiro."""
        part = self.p(name, 'head')
        scale = self.B.get('head', 1.0)

        def deform(p):
            low = smooth((-p.y - .005) / .105)
            x = p.x * (1 - .25 * low)
            z = p.z
            if z < -.064:
                z = -.064 + (z + .064) * .80
            back = smooth(z / .06) * smooth((p.y + .02) / .06)
            z += .014 * back
            return Vector((x, p.y, z)) * scale
        r = (.095 + inflate, .118 + inflate, .106 + inflate)
        self.kit.blob(part, HEAD + Vector((0, .024, .004)), r, lambda d: paint if region(d) else None, 22, 32,
                      deform=deform, e=2.1)
        kept = [(f, c) for f, c in zip(part.faces, part.paints) if c is not None]
        part.faces = [f for f, c in kept]
        part.paints = [c for f, c in kept]
        return part

    def lock(self, root, path, width, paint, thick=.45, sides=6, bone=None, normal=None, steps=3, taper=.9):
        """Mecha: faixa curva e afunilada (cabelo em tufos)."""
        pts = [HEAD + Vector(root)] + [HEAD + Vector(q) for q in path]
        if bone is None:
            tip = Vector(path[-1])
            d = tip - Vector((0, .05, 0))
            if d.y < -.02 and d.z > .03:
                bone = 'HairBack'
            elif d.z < -.04 and d.y > -.04:
                bone = 'HairFront'
            elif d.x < -.03:
                bone = 'HairLeft'
            elif d.x > .03:
                bone = 'HairRight'
            else:
                bone = 'HairBack' if d.z > 0 else 'HairFront'
        part = self.p('HairLock', 'hair:' + bone)
        n = len(pts)
        widths = [width * (1.0 - taper * smooth(i / (n - 1)) ** 1.3) if i else width * .85 for i in range(n)]
        if normal is None:
            mid = pts[n // 2] - HEAD - Vector((0, .02, 0))
            normal = -mid.normalized()
        self.kit.tube(part, pts, widths, sides, steps, paint, flatten=thick, front_ref=normal,
                      right_ref=Vector(normal).cross(UP) if abs(Vector(normal).dot(UP)) < .9 else RIGHT, cap_start=True,
                      cap_end=False)
        return part

    # ------------------------------------------------------------------ emblemas
    def emblem(self, targets, outline, center, paint, normal=Vector((0, 0, 1)), offset=.0015, up=Vector((0, 1, 0)),
               subdiv=2, depth=.5):
        """Projeta um contorno no tronco. normal = sentido do raio (frente: +Z, costas: -Z)."""
        normal = Vector(normal).normalized()
        u = Vector(up).cross(normal).normalized()
        cat = targets[0].category
        part = self.p('Emblem', cat, subdiv=False)
        self.kit.decal(part, targets, outline, Vector(center), u, Vector(up), normal, offset, paint, subdiv, depth)
        return part


# =========================================================================== esqueleto e pesos
ARM_BONES = ['UpperArm', 'LowerArm', 'Hand']


def bone_layout(extra):
    bones = [('Hips', (0, .94, 0), (0, 1.08, 0), None), ('Spine', (0, 1.25, 0), (0, 1.47, 0), 'Hips'),
             ('Neck', (0, 1.54, 0), (0, 1.61, 0), 'Spine'), ('Head', tuple(HEAD), (0, 1.84, -.004), 'Neck')]
    for side in (-1, 1):
        pre = 'Left' if side < 0 else 'Right'
        x = side * SHOULDER_X
        bones += [(pre + 'UpperArm', (x, 1.45, 0), (x, 1.14, 0), 'Spine'),
                  (pre + 'LowerArm', (x, 1.14, 0), (x, .835, -.004), pre + 'UpperArm'),
                  (pre + 'Hand', (x, .835, -.004), (x, .795, -.007), pre + 'LowerArm')]
        for i, n in enumerate(['Index', 'Middle', 'Ring', 'Pinky']):
            fx = x + (-side) * (.027 - i * .018)
            bones.append((pre + n, (fx, .766, -.004), (fx, .726, -.016), pre + 'Hand'))
        bones.append((pre + 'Thumb', (x - side * .030, .809, -.016), (x - side * .042, .770, -.040), pre + 'Hand'))
        bones += [(pre + 'UpperLeg', (side * .105, .94, 0), (side * .105, .51, 0), 'Hips'),
                  (pre + 'LowerLeg', (side * .105, .51, 0), (side * .105, .045, -.055), pre + 'UpperLeg'),
                  (pre + 'Foot', (side * .105, .045, -.055), (side * .105, .045, -.17), pre + 'LowerLeg')]
    if extra == 'ears':
        bones += [('EarLeft', (-.056, 1.825, .009), (-.10, 2.14, .025), 'Head'),
                  ('EarRight', (.056, 1.825, .009), (.10, 2.14, .025), 'Head')]
    else:
        for name, head, tail in [('HairFront', (0, 1.84, -.065), (0, 1.68, -.105)), ('HairBack', (0, 1.83, .072), (0, 1.53, .13)),
                                 ('HairLeft', (-.083, 1.79, .012), (-.15, 1.55, .025)),
                                 ('HairRight', (.083, 1.79, .012), (.15, 1.55, .025))]:
            bones.append((name, head, tail, 'Head'))
    return bones


def weights(category, p, finger_y):
    y = p.y
    if category == 'torso':
        hips = 1 - smooth((y - .98) / .20)
        neck = smooth((y - 1.50) / .05)
        values = {'Hips': hips * (1 - neck), 'Spine': (1 - hips) * (1 - neck), 'Neck': neck}
        arm = smooth((abs(p.x) - .165) / .065) * smooth((y - 1.30) / .10)
        if arm > 0:
            side = 'Left' if p.x < 0 else 'Right'
            values = {k: v * (1 - arm * .55) for k, v in values.items()}
            values[side + 'UpperArm'] = arm * .55
        if y < .93:
            side = 'Left' if p.x < 0 else 'Right'
            leg = smooth((.93 - y) / .10) * smooth(abs(p.x) / .09) * .6
            values = {k: v * (1 - leg) for k, v in values.items()}
            values[side + 'UpperLeg'] = values.get(side + 'UpperLeg', 0) + leg
        return values
    if category == 'neck':
        head = smooth((y - 1.58) / .07)
        spine = 1 - smooth((y - 1.48) / .05)
        return {'Spine': spine * (1 - head), 'Neck': (1 - spine) * (1 - head), 'Head': head}
    if category == 'head':
        return {'Head': 1.0}
    if category.startswith('hair:'):
        bone = category[5:]
        amount = .25 + .75 * smooth((1.84 - y) / .20)
        if bone == 'HairFront':
            amount *= .8
        return {'Head': 1 - amount, bone: amount}
    if category.startswith('ear:'):
        bone = category[4:]
        amount = smooth((y - 1.80) / .06)
        return {'Head': 1 - amount, bone: amount}
    if category.startswith('arm_'):
        side = 'Left' if category.endswith('L') else 'Right'
        lower = smooth((1.19 - y) / .10)
        wrist = smooth((.872 - y) / .05)
        shoulder = (1 - smooth((abs(p.x) - .18) / .06)) * smooth((y - 1.37) / .08) * .45
        return {'Spine': shoulder, side + 'UpperArm': (1 - lower) * (1 - shoulder), side + 'LowerArm': lower * (1 - wrist) * (1 - shoulder),
                side + 'Hand': wrist * (1 - shoulder)}
    if category.startswith('hand_'):
        side = 'Left' if category.endswith('L') else 'Right'
        fore = smooth((y - .842) / .03)
        return {side + 'LowerArm': fore, side + 'Hand': 1 - fore}
    if category.startswith('finger_'):
        _, s, name = category.split('_')
        side = 'Left' if s == 'L' else 'Right'
        knuckle = finger_y[name]
        amount = smooth((knuckle + .006 - y) / .022) if name != 'Thumb' else smooth((knuckle + .004 - y) / .03)
        return {side + 'Hand': 1 - amount, side + name: amount}
    if category.startswith('leg_'):
        side = 'Left' if category.endswith('L') else 'Right'
        lower = smooth((.57 - y) / .13)
        hips = smooth((y - .90) / .10) * .45
        foot = smooth((.105 - y) / .05)
        return {'Hips': hips, side + 'UpperLeg': (1 - lower) * (1 - hips), side + 'LowerLeg': lower * (1 - hips) * (1 - foot),
                side + 'Foot': foot * (1 - hips)}
    if category.startswith('foot_'):
        side = 'Left' if category.endswith('L') else 'Right'
        shin = smooth((y - .115) / .06)
        return {side + 'Foot': 1 - shin, side + 'LowerLeg': shin}
    if category.startswith('bone:'):
        return {category[5:]: 1.0}
    raise ValueError(category)


FINGER_Y = {'Index': .766, 'Middle': .766, 'Ring': .766, 'Pinky': .766, 'Thumb': .812}


def to_blender(v):
    return (v[0], -v[2], v[1])


SUBDIV = 1
RES = .62


def subdivide(part, paint_index, paint_list):
    """Catmull-Clark (Blender) por peça, preservando a cor de cada face original."""
    import bpy
    mesh = bpy.data.meshes.new('tmp_' + part.name)
    mesh.from_pydata([tuple(v) for v in part.verts], [], part.faces)
    attr = mesh.attributes.new('paint_id', 'INT', 'FACE')
    for i, paint in enumerate(part.paints):
        key = id(paint)
        if key not in paint_index:
            paint_index[key] = len(paint_list)
            paint_list.append(paint)
        attr.data[i].value = paint_index[key]
    obj = bpy.data.objects.new('tmp_' + part.name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    mod = obj.modifiers.new('sub', 'SUBSURF')
    mod.levels = SUBDIV
    mod.render_levels = SUBDIV
    mod.boundary_smooth = 'PRESERVE_CORNERS'
    mod.use_limit_surface = False
    deps = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(deps)
    m = ev.to_mesh()
    vs = [Vector(v.co) for v in m.vertices]
    ids = m.attributes['paint_id'].data
    fs, ps = [], []
    for poly in m.polygons:
        fs.append(tuple(poly.vertices))
        ps.append(paint_list[ids[poly.index].value])
    ev.to_mesh_clear()
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(mesh)
    return vs, fs, ps


def export(character, kind):
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    arm_data = bpy.data.armatures.new('OmegaHumanoid017')
    rig = bpy.data.objects.new('OmegaRig', arm_data)
    scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    made = {}
    layout = bone_layout(character.extra_bones)
    for name, head, tail, parent in layout:
        b = arm_data.edit_bones.new(name)
        b.head = to_blender(head)
        b.tail = to_blender(tail)
        b.use_deform = True
        if parent:
            b.parent = made[parent]
        made[name] = b
    bpy.ops.object.mode_set(mode='OBJECT')
    bone_names = {b[0] for b in layout}

    verts, faces, colors, params, smooth_flags, vgroups = [], [], [], [], [], []
    paint_index = {}
    paint_list = []
    for part in character.kit.parts:
        if not part.faces:
            continue
        pverts, pfaces, ppaints = part.verts, part.faces, part.paints
        character.kit.levels = 0 if LITE else SUBDIV
        character.kit.subdivide(part)
        pverts, pfaces, ppaints = part.verts, part.faces, part.paints
        offset = len(verts)
        for v in pverts:
            verts.append(to_blender(v))
            w = weights(part.category, v, FINGER_Y)
            w = {k: val for k, val in w.items() if val > 1e-5 and k in bone_names}
            total = sum(w.values())
            if total <= 0:
                raise ValueError((part.name, part.category))
            vgroups.append({k: val / total for k, val in w.items()})
        for f, paint in zip(pfaces, ppaints):
            faces.append(tuple(i + offset for i in f))
            colors.append(paint)
            smooth_flags.append(not part.flat)
    mesh = bpy.data.meshes.new('CharacterSurface')
    mesh.from_pydata(verts, [], faces)
    mesh.validate(clean_customdata=False)
    if len(mesh.polygons) != len(faces):
        raise RuntimeError('face count changed during validation: %d -> %d' % (len(faces), len(mesh.polygons)))
    attr = mesh.color_attributes.new(name='SkinColor', type='FLOAT_COLOR', domain='CORNER')
    uv = mesh.uv_layers.new(name='SurfaceParams')
    for poly, paint in zip(mesh.polygons, colors):
        poly.use_smooth = True
        for li in poly.loop_indices:
            attr.data[li].color = (*paint.color, 1.0)
            uv.data[li].uv = (paint.rough, paint.metal)
    for poly, flag in zip(mesh.polygons, smooth_flags):
        poly.use_smooth = flag
    mesh.color_attributes.active_color = attr
    mesh.color_attributes.render_color_index = mesh.color_attributes.find('SkinColor')
    obj = bpy.data.objects.new('CharacterSurface', mesh)
    scene.collection.objects.link(obj)
    groups = {}
    for i, w in enumerate(vgroups):
        for bone, val in w.items():
            g = groups.get(bone) or obj.vertex_groups.new(name=bone)
            groups[bone] = g
            g.add([i], val, 'REPLACE')
    mat = bpy.data.materials.new('ProjectX_CelVertexSurface')
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get('Principled BSDF')
    vc = mat.node_tree.nodes.new('ShaderNodeVertexColor')
    vc.layer_name = 'SkinColor'
    mat.node_tree.links.new(vc.outputs['Color'], bsdf.inputs['Base Color'])
    mesh.materials.append(mat)
    obj.parent = rig
    mod = obj.modifiers.new('HumanoidSkinning', 'ARMATURE')
    mod.object = rig
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / (kind + ('_lite' if LITE else '') + '.glb')
    kwargs = dict(filepath=str(path), export_format='GLB', export_yup=True, export_cameras=False, export_lights=False,
                  export_apply=False, export_skins=True, export_def_bones=True, export_materials='EXPORT',
                  export_animations=False)
    try:
        bpy.ops.export_scene.gltf(**kwargs, export_vertex_color='ACTIVE')
    except TypeError:
        bpy.ops.export_scene.gltf(**kwargs)
    mixed = sum(1 for w in vgroups if sum(1 for v in w.values() if v > .01) > 1)
    return {'triangles': sum(len(f) - 2 for f in faces), 'vertices': len(verts), 'bones': len(layout),
            'weighted_transition_vertices': mixed, 'surfaces': 1}


# =========================================================================== skins
from characters_017 import SKINS  # noqa: E402


LITE = '--lite' in sys.argv


def main():
    requested = next((a.split('=', 1)[1] for a in sys.argv if a.startswith('--model=')), '')
    selected = [k for k in requested.split(',') if k] or list(SKINS)
    stats_path = OUT / ('skin_stats_lite_019.json' if LITE else 'skin_stats_017.json')
    stats = json.loads(stats_path.read_text()) if stats_path.exists() else {}
    for kind in selected:
        spec = SKINS[kind]()
        ch = Character(spec)
        ch.kit.res = RES
        if LITE:
            ch.kit.levels = 0
        spec['build'](ch)
        stats[kind] = export(ch, kind)
        print('OMEGA_SKIN_017', kind, json.dumps(stats[kind]), flush=True)
    stats_path.write_text(json.dumps(stats, indent=2) + '\n')


if __name__ == '__main__':
    main()
