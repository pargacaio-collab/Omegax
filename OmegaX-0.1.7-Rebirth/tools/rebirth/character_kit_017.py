"""Omega X 0.1.7 Rebirth: biblioteca de geometria para personagens estilizados.

Coordenadas do jogo: X direita, Y cima, -Z frente, metros. Tudo é gerado em
Python puro (mathutils) e só no final vira uma malha Blender. Cada peça tem uma
categoria de esqueleto (para os pesos) e cor por face (cores nítidas por canto).
"""
import math
import bpy  # noqa: F401  (carrega mathutils no modo módulo)
from mathutils import Vector, geometry
from mathutils.bvhtree import BVHTree

FRONT = Vector((0, 0, -1))
UP = Vector((0, 1, 0))
RIGHT = Vector((1, 0, 0))


def srgb(hex_color):
    hex_color = hex_color.lstrip('#')
    rgb = [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in rgb)


def smooth(value):
    value = max(0.0, min(1.0, value))
    return value * value * (3 - 2 * value)


def lerp(a, b, t):
    return a + (b - a) * t


class Paint:
    """Cor de face: hex + rugosidade + metal."""
    __slots__ = ('color', 'rough', 'metal')

    def __init__(self, hex_color, rough=.85, metal=0.0):
        c = srgb(hex_color) if isinstance(hex_color, str) else hex_color
        # pretos absolutos viram silhuetas chapadas no jogo: piso de ~#1C1C1C
        self.color = tuple(v * .90 + .026 for v in c)
        self.rough = rough
        self.metal = metal


class Part:
    def __init__(self, name, category, flat=False, subdiv=True):
        self.name = name
        self.category = category
        self.flat = flat
        self.subdiv = subdiv
        self.verts = []
        self.faces = []
        self.paints = []

    def vert(self, p):
        self.verts.append(Vector(p))
        return len(self.verts) - 1

    def face(self, indices, paint):
        self.faces.append(tuple(indices))
        self.paints.append(paint)

    def triangles(self):
        return sum(len(f) - 2 for f in self.faces)

    def bvh(self):
        return BVHTree.FromPolygons([tuple(v) for v in self.verts], self.faces, all_triangles=False)


class Kit:
    def __init__(self):
        self.parts = []

    res = 1.0

    def part(self, name, category, flat=False, subdiv=True):
        p = Part(name, category, flat, subdiv)
        self.parts.append(p)
        return p

    def triangles(self):
        return sum(p.triangles() for p in self.parts)

    # ------------------------------------------------------------------ splines
    @staticmethod
    def catmull(points, steps):
        pts = [Vector(p) for p in points]
        if len(pts) < 2 or steps <= 1:
            return pts, [i / max(1, len(pts) - 1) for i in range(len(pts))]
        out, params = [], []
        n = len(pts) - 1
        for i in range(n):
            a = pts[max(0, i - 1)]
            b = pts[i]
            c = pts[i + 1]
            d = pts[min(n, i + 2)]
            for k in range(steps):
                t = k / steps
                out.append(.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (-a + 3 * b - 3 * c + d) * t * t * t))
                params.append((i + t) / n)
        out.append(pts[-1])
        params.append(1.0)
        return out, params

    @staticmethod
    def interp_values(values, params):
        """Interpola valores de controle (lista por anel) nos parâmetros da spline."""
        n = len(values) - 1
        result = []
        for t in params:
            x = t * n
            i = min(n - 1, int(x))
            f = x - i
            a, b = values[i], values[i + 1]
            if isinstance(a, (tuple, list)):
                result.append(tuple(lerp(a[j], b[j], smooth(f) * .5 + f * .5) for j in range(len(a))))
            else:
                result.append(lerp(a, b, smooth(f) * .5 + f * .5))
        return result

    # ------------------------------------------------------------------ loft
    def loft(self, part, rings, sides=20, steps=3, paint=None, cap_start=False, cap_end=False,
             front_ref=FRONT, right_ref=RIGHT, theta_range=None, shape=None, twist=0.0):
        """rings: lista de dicts {c:(x,y,z), rx, rf, rb, e(opcional)}.
        rx = meia largura lateral, rf = frente, rb = costas.
        paint: Paint fixo ou função (u, theta, pos) -> Paint (u ao longo, theta 0=frente, +pi/2=direita).
        shape: função (u, theta) -> multiplicador de raio (dobras, músculos).
        theta_range: (a, b) para casca aberta (ex.: jaqueta aberta)."""
        centers, params = self.catmull([r['c'] for r in rings], steps)
        rx = self.interp_values([r['rx'] for r in rings], params)
        rf = self.interp_values([r.get('rf', r['rx']) for r in rings], params)
        rb = self.interp_values([r.get('rb', r.get('rf', r['rx'])) for r in rings], params)
        ex = self.interp_values([r.get('e', 2.0) for r in rings], params)
        dz = self.interp_values([r.get('dz', 0.0) for r in rings], params)
        closed = theta_range is None
        sides = max(5, int(round(sides * self.res)))
        count = sides if closed else sides + 1
        a0, a1 = (0.0, math.tau) if closed else theta_range
        base = len(part.verts)
        rows = []
        prev_f = None
        for i, c in enumerate(centers):
            if i == 0:
                t = centers[1] - centers[0]
            elif i == len(centers) - 1:
                t = centers[-1] - centers[-2]
            else:
                t = centers[i + 1] - centers[i - 1]
            t.normalize()
            f = Vector(front_ref) - t * Vector(front_ref).dot(t)
            if f.length < 1e-4:
                f = (prev_f if prev_f is not None else Vector(right_ref).cross(t))
            f.normalize()
            prev_f = f
            r = f.cross(t).normalized()
            if r.dot(Vector(right_ref)) < 0:
                r = -r
            row = []
            for k in range(count):
                theta = a0 + (a1 - a0) * k / (count if closed else count - 1) + twist * params[i]
                cs, sn = math.cos(theta), math.sin(theta)
                e = ex[i]
                pc = math.copysign(abs(cs) ** (2 / e), cs)
                ps = math.copysign(abs(sn) ** (2 / e), sn)
                depth = rf[i] if pc >= 0 else rb[i]
                m = shape(params[i], theta) if shape else 1.0
                p = c + f * (pc * depth * m) + r * (ps * rx[i] * m) + Vector((0, 0, dz[i]))
                row.append(part.vert(p))
            rows.append(row)
        for i in range(len(rows) - 1):
            for k in range(count if closed else count - 1):
                k2 = (k + 1) % count
                quad = (rows[i][k], rows[i][k2], rows[i + 1][k2], rows[i + 1][k])
                u = (params[i] + params[i + 1]) * .5
                theta = a0 + (a1 - a0) * (k + .5) / (count if closed else count - 1)
                pos = sum((part.verts[q] for q in quad), Vector()) / 4
                part.face(quad, paint(u, theta, pos) if callable(paint) else paint)
        if closed:
            for cap, row, u, sign in ((cap_start, rows[0], 0.0, -1), (cap_end, rows[-1], 1.0, 1)):
                if cap is False or cap is None:
                    continue
                center = sum((part.verts[q] for q in row), Vector()) / len(row)
                axis = (centers[-1] - centers[-2]) if sign > 0 else (centers[0] - centers[1])
                radius = sum(((part.verts[q] - center).length for q in row)) / len(row)
                bulge = radius * .55 if cap is True else float(cap)
                tip = part.vert(center + axis.normalized() * bulge)
                for k in range(count):
                    tri = (row[k], row[(k + 1) % count], tip)
                    theta = a0 + (a1 - a0) * (k + .5) / count
                    pos = (part.verts[row[k]] + part.verts[tip]) * .5
                    part.face(tri if sign > 0 else tri[::-1], paint(u, theta, pos) if callable(paint) else paint)
        self._orient(part, base, centers)
        return rows

    def _orient(self, part, base, centers):
        """Garante normais para fora, face a face, em relação ao eixo mais próximo."""
        for fi, f in enumerate(part.faces):
            if f[0] < base or len(f) < 3:
                continue
            a, b, c = (part.verts[f[0]], part.verts[f[1]], part.verts[f[2]])
            n = (b - a).cross(c - a)
            if len(f) == 4:
                n += (c - a).cross(part.verts[f[3]] - a)
            center = sum((part.verts[q] for q in f), Vector()) / len(f)
            nearest = min(centers, key=lambda q: (q - center).length_squared)
            if n.dot(center - nearest) < 0:
                part.faces[fi] = f[::-1]

    def tube(self, part, points, radii, sides=8, steps=3, paint=None, flatten=1.0, front_ref=FRONT,
             right_ref=RIGHT, cap_start=True, cap_end=True, shape=None, e=2.0):
        if not isinstance(radii, (list, tuple)):
            radii = [radii] * len(points)
        rings = [{'c': p, 'rx': r, 'rf': r * flatten, 'rb': r * flatten, 'e': e} for p, r in zip(points, radii)]
        return self.loft(part, rings, sides, steps, paint, cap_start, cap_end, front_ref, right_ref, shape=shape)

    # ------------------------------------------------------------------ sólidos
    def blob(self, part, center, radii, paint, rows=10, cols=16, rotation=None, deform=None, e=2.0, e_vert=2.0):
        """Elipsoide (superelipsoide com e<2 fica mais quadrado). deform(p_local)->p_local."""
        center = Vector(center)
        rows = max(4, int(round(rows * self.res)))
        cols = max(6, int(round(cols * self.res)))
        base = len(part.verts)
        grid = []
        for i in range(rows + 1):
            phi = math.pi * i / rows
            cy = math.cos(phi)
            sy = math.sin(phi)
            py = math.copysign(abs(cy) ** (2 / e_vert), cy)
            pr = abs(sy) ** (2 / e_vert)
            row = []
            if i in (0, rows):
                local = Vector((0, py * radii[1], 0))
                if deform:
                    local = deform(local)
                if rotation:
                    local = rotation @ local
                row = [part.vert(center + local)] * cols
            else:
                for k in range(cols):
                    th = math.tau * k / cols
                    cx = math.copysign(abs(math.sin(th)) ** (2 / e), math.sin(th))
                    cz = math.copysign(abs(math.cos(th)) ** (2 / e), math.cos(th))
                    local = Vector((cx * pr * radii[0], py * radii[1], -cz * pr * radii[2]))
                    if deform:
                        local = deform(local)
                    if rotation:
                        local = rotation @ local
                    row.append(part.vert(center + local))
            grid.append(row)
        for i in range(rows):
            for k in range(cols):
                k2 = (k + 1) % cols
                if i == 0:
                    idx = (grid[0][0], grid[1][k2], grid[1][k])
                elif i == rows - 1:
                    idx = (grid[i][k], grid[i][k2], grid[rows][0])
                else:
                    idx = (grid[i][k], grid[i][k2], grid[i + 1][k2], grid[i + 1][k])
                pos = sum((part.verts[q] for q in idx), Vector()) / len(idx)
                part.face(idx, paint(pos - center) if callable(paint) else paint)
        self._orient(part, base, [center])
        return grid

    def box(self, part, center, size, paint, rotation=None, bevel_e=5.0, rows=6, cols=12):
        """Caixa arredondada (superelipsoide)."""
        return self.blob(part, center, (size[0] / 2, size[1] / 2, size[2] / 2), paint, rows, cols, rotation, e=bevel_e, e_vert=bevel_e)

    def prism(self, part, outline, depth, origin, axis_u, axis_v, paint, flat_side=None):
        """Placa extrudada de contorno 2D (ex.: fivela, cartão, emblema sólido)."""
        origin, axis_u, axis_v = Vector(origin), Vector(axis_u), Vector(axis_v)
        normal = axis_u.cross(axis_v).normalized()
        tris = geometry.tessellate_polygon([[Vector((u, v, 0)) for u, v in outline]])
        front = [part.vert(origin + axis_u * u + axis_v * v + normal * depth * .5) for u, v in outline]
        back = [part.vert(origin + axis_u * u + axis_v * v - normal * depth * .5) for u, v in outline]
        for a, b, c in tris:
            part.face((front[a], front[b], front[c]), paint)
            part.face((back[c], back[b], back[a]), flat_side or paint)
        n = len(outline)
        for i in range(n):
            j = (i + 1) % n
            part.face((front[i], back[i], back[j], front[j]), flat_side or paint)

    # ------------------------------------------------------------------ decalques
    levels = 1

    def subdivide(self, part):
        """Catmull-Clark (Blender) na própria peça, preservando a cor de cada face."""
        if not part.subdiv or self.levels <= 0 or not part.faces:
            return
        import bpy
        paints = []
        index = {}
        mesh = bpy.data.meshes.new('tmp_' + part.name)
        mesh.from_pydata([tuple(v) for v in part.verts], [], part.faces)
        attr = mesh.attributes.new('paint_id', 'INT', 'FACE')
        for i, paint in enumerate(part.paints):
            if id(paint) not in index:
                index[id(paint)] = len(paints)
                paints.append(paint)
            attr.data[i].value = index[id(paint)]
        obj = bpy.data.objects.new('tmp_' + part.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        mod = obj.modifiers.new('sub', 'SUBSURF')
        mod.levels = self.levels
        mod.render_levels = self.levels
        mod.boundary_smooth = 'PRESERVE_CORNERS'
        deps = bpy.context.evaluated_depsgraph_get()
        ev = obj.evaluated_get(deps)
        m = ev.to_mesh()
        ids = m.attributes['paint_id'].data
        part.verts = [Vector(v.co) for v in m.vertices]
        part.faces = [tuple(poly.vertices) for poly in m.polygons]
        part.paints = [paints[ids[poly.index].value] for poly in m.polygons]
        ev.to_mesh_clear()
        bpy.data.objects.remove(obj)
        bpy.data.meshes.remove(mesh)
        part.subdiv = False

    def decal(self, part, targets, outline, origin, axis_u, axis_v, direction, offset, paint, subdiv=2, max_dist=.25):
        """Projeta um contorno 2D sobre as peças-alvo (raycast) e cria uma película colada.
        outline: [(u,v)] em metros. direction: sentido do raio (em direção à superfície)."""
        if isinstance(targets, Part):
            targets = [targets]
        for t in targets:
            if t is not part:
                self.subdivide(t)
        trees = [t.bvh() if not hasattr(t, '_bvh_cache') else t._bvh_cache for t in targets]
        origin, axis_u, axis_v, direction = Vector(origin), Vector(axis_u), Vector(axis_v), Vector(direction).normalized()
        if len(outline) < 3:
            return 0
        tris = geometry.tessellate_polygon([[Vector((u, v, 0)) for u, v in outline]])
        triangles = [(Vector(outline[a]), Vector(outline[b]), Vector(outline[c])) for a, b, c in tris]
        for _ in range(subdiv):
            nxt = []
            for a, b, c in triangles:
                ab, bc, ca = (a + b) / 2, (b + c) / 2, (c + a) / 2
                nxt += [(a, ab, ca), (ab, b, bc), (ca, bc, c), (ab, bc, ca)]
            triangles = nxt
        cache = {}
        made = 0

        def project(uv):
            key = (round(uv.x, 6), round(uv.y, 6))
            if key in cache:
                return cache[key]
            start = origin + axis_u * uv.x + axis_v * uv.y - direction * max_dist
            best = None
            for tree in trees:
                hit = tree.ray_cast(start, direction, max_dist * 2)
                if hit[0] is not None and (best is None or hit[3] < best[3]):
                    best = hit
            if best is None:
                cache[key] = None
                return None
            normal = best[1]
            if normal.dot(direction) > 0:
                normal = -normal
            cache[key] = part.vert(best[0] + normal * offset)
            return cache[key]

        for a, b, c in triangles:
            ids = [project(Vector((p.x, p.y))) for p in (a, b, c)]
            if None in ids:
                continue
            pa, pb, pc = (part.verts[i] for i in ids)
            n = (pb - pa).cross(pc - pa)
            part.face(ids if n.dot(direction) < 0 else ids[::-1], paint)
            made += 1
        return made


# ---------------------------------------------------------------------- formas 2D
def circle(r, n=20, cx=0.0, cy=0.0, ry=None):
    ry = r if ry is None else ry
    return [(cx + math.cos(math.tau * i / n) * r, cy + math.sin(math.tau * i / n) * ry) for i in range(n)]


def almond(width, height, n=24, tilt=0.0, lower=.55, cx=0.0, cy=0.0, outer_lift=0.0):
    """Olho em amêndoa: arco superior alto, inferior mais raso. outer_lift ergue o canto externo (+u)."""
    pts = []
    for i in range(n):
        t = math.tau * i / n
        u = math.cos(t) * width / 2
        v = math.sin(t) * height / 2
        if v < 0:
            v *= lower
        v += outer_lift * (u / (width / 2)) * height * .5
        v += tilt * u
        pts.append((cx + u, cy + v))
    return pts


def band(path, widths):
    """Faixa 2D ao longo de uma polilinha (sobrancelha, cílio, listra)."""
    if not isinstance(widths, (list, tuple)):
        widths = [widths] * len(path)
    path = [Vector(p) for p in path]
    left, right = [], []
    for i, p in enumerate(path):
        d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        n = Vector((-d.y, d.x))
        left.append(p + n * widths[i] / 2)
        right.append(p - n * widths[i] / 2)
    return [(p.x, p.y) for p in left + right[::-1]]


def clip_convex(subject, clip):
    """Sutherland–Hodgman: recorta polígono por um polígono convexo (ambos CCW)."""
    def inside(p, a, b):
        return (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]) >= 0

    def inter(p, q, a, b):
        x1, y1, x2, y2 = p[0], p[1], q[0], q[1]
        x3, y3, x4, y4 = a[0], a[1], b[0], b[1]
        den = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
        if abs(den) < 1e-12:
            return q
        t = ((x1 - x3) * (y3 - y4) - (y1 - y3) * (x3 - x4)) / den
        return (x1 + t * (x2 - x1), y1 + t * (y2 - y1))

    output = list(subject)
    for i in range(len(clip)):
        a, b = clip[i], clip[(i + 1) % len(clip)]
        current, output = output, []
        if not current:
            break
        for j in range(len(current)):
            p, q = current[j], current[(j + 1) % len(current)]
            if inside(q, a, b):
                if not inside(p, a, b):
                    output.append(inter(p, q, a, b))
                output.append(q)
            elif inside(p, a, b):
                output.append(inter(p, q, a, b))
    return output


def mirror_u(outline):
    return [(-u, v) for u, v in reversed(outline)]


def star(points, r_out, r_in, cx=0.0, cy=0.0, rot=math.pi / 2):
    out = []
    for i in range(points * 2):
        r = r_out if i % 2 == 0 else r_in
        a = rot + math.pi * i / points
        out.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return out


def heart(size, cx=0.0, cy=0.0, n=28):
    pts = []
    for i in range(n):
        t = math.tau * i / n
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((cx + x * size / 32, cy + y * size / 32))
    return pts


# ---------------------------------------------------------------------- paleta e corpos
_paints = {}


def P(hex_color, rough=.85, metal=0.0):
    key = (hex_color, rough, metal)
    if key not in _paints:
        _paints[key] = Paint(hex_color, rough, metal)
    return _paints[key]


MALE = dict(shoulder=.205, chest=.188, chest_f=.124, back=.112, waist=.150, waist_f=.102, hip=.162, hip_f=.102,
            hip_b=.114, delt=.054, bicep=.047, elbow=.039, forearm=.043, wrist=.031, thigh=.090, knee=.061,
            calf=.063, ankle=.041, neck=.052, bust=0.0, head=1.12)
FEMALE = dict(MALE, shoulder=.178, chest=.160, chest_f=.112, back=.098, waist=.120, waist_f=.088, hip=.168, hip_f=.100,
              hip_b=.122, delt=.050, bicep=.040, elbow=.034, forearm=.037, wrist=.027, thigh=.086, knee=.056,
              calf=.058, ankle=.037, neck=.043, bust=.030)
SLIM = dict(MALE, shoulder=.186, chest=.165, chest_f=.108, back=.100, waist=.128, waist_f=.090, hip=.150, delt=.052,
            bicep=.041, elbow=.036, forearm=.038, wrist=.029, thigh=.080, calf=.057, neck=.046)


