"""OmegaX 0.2.0 — árvores místicas corrompidas da Floresta Corrompida (Blender).

Uso: /opt/bpyenv/bin/python tools/rebirth/build_corrupted_trees_020.py
Saída: art/models/trees/corrupted_<tree|mother>_<hi|near|far>.glb

Inspiradas na figueira de cura do próprio jogo (tronco torcido com raízes-
contraforte), porém maiores, retorcidas, com veias e frutos que brilham em roxo.

Contrato com art/corrupted_tree_020.gdshader:
  UV0.x = 0 madeira / 0.5 brilho (veias, frutos, cristais) / 1 folhagem
  UV0.y = gradiente de altura (0 base .. 1 topo)
  UV1   = coordenadas de textura (casca/folhagem)
O glTF inverte V na exportação; por isso gravamos 1 - v nos dois canais.
"""
import bpy  # noqa: F401  (precisa vir antes de mathutils)
import bmesh
import math
import os
import random
from mathutils import Vector, noise

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "art", "models", "trees")
WOOD, GLOW, LEAF = 0.0, 0.5, 1.0


def V(x, y, z):
    """Coordenadas do jogo (Y para cima, -Z frente) -> Blender (Z para cima)."""
    return Vector((x, -z, y))


class Builder:
    def __init__(self, name, top):
        self.bm = bmesh.new()
        self.uv0 = self.bm.loops.layers.uv.new("Material")
        self.uv1 = self.bm.loops.layers.uv.new("Texture")
        self.name = name
        self.top = top

    def face(self, verts, kind, uvs):
        try:
            f = self.bm.faces.new(verts)
        except ValueError:
            return None
        f.smooth = True
        for loop, uv in zip(f.loops, uvs):
            loop[self.uv0].uv = (kind, 0.0)
            loop[self.uv1].uv = (uv[0], 1.0 - uv[1])
        return f

    def tube(self, points, radii, sides, kind=WOOD, flare=0.0, twist=0.0, uv_scale=1.0, cap=False):
        """Tronco, galho, raiz ou cipó: anéis ao longo de uma polilinha."""
        rings = []
        up_prev = Vector((1, 0, 0))
        length = 0.0
        for i, p in enumerate(points):
            d = (points[i + 1] - p).normalized() if i + 1 < len(points) else (p - points[i - 1]).normalized()
            if i > 0:
                length += (p - points[i - 1]).length
            side = d.cross(up_prev)
            if side.length < 1e-4:
                side = d.cross(Vector((0, 1, 0)))
            side.normalize()
            up = side.cross(d).normalized()
            up_prev = up
            ring = []
            for s in range(sides):
                a = s / sides * math.tau + twist * i
                r = radii[i]
                if flare > 0 and i <= 1:
                    r *= 1.0 + flare * (1.0 if i == 0 else 0.4) * max(0.0, math.sin(a * 4 + 0.7)) ** 2
                if kind == WOOD:
                    # Casca nodosa: sulcos fundos que lembram a figueira.
                    r *= 1.0 + 0.11 * noise.noise(Vector((p.x * 1.7 + math.cos(a) * 1.3, p.y * 1.7 + math.sin(a) * 1.3, p.z * 0.9)))
                    r *= 1.0 - 0.07 * max(0.0, math.sin(a * 7 + p.z * 0.8)) ** 4
                ring.append(self.bm.verts.new(p + (side * math.cos(a) + up * math.sin(a)) * r))
            rings.append((ring, length))
        self.bm.verts.index_update()
        for i in range(len(rings) - 1):
            (a, la), (b, lb) = rings[i], rings[i + 1]
            for s in range(sides):
                t = s + 1
                u0, u1 = s / sides * 2.0, t / sides * 2.0
                self.face([a[s], a[t % sides], b[t % sides], b[s]], kind,
                          [(u0, la * 0.45 * uv_scale), (u1, la * 0.45 * uv_scale), (u1, lb * 0.45 * uv_scale), (u0, lb * 0.45 * uv_scale)])
        if cap:
            ring, _ = rings[-1]
            tip = self.bm.verts.new(points[-1] + (points[-1] - points[-2]).normalized() * radii[-1] * 1.2)
            for s in range(sides):
                self.face([ring[s], ring[(s + 1) % sides], tip], kind, [(0, 0), (1, 0), (0.5, 1)])

    def clump(self, center, size, subdiv, seed, flatten=0.5, lump=0.34, spikes=0.0, kind=LEAF):
        """Copa: icosfera deformada por ruído; 'spikes' arrepia a silhueta (folhas secas em ponta)."""
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=1.0)
        off = Vector((seed * 3.17, seed * 1.71, seed * 2.33))
        mapping = {}
        for v in tmp.verts:
            d = v.co.normalized()
            n = noise.noise(d * 1.7 + off) * 0.6 + noise.noise(d * 3.9 + off * 1.3) * 0.4
            r = 1.0 + lump * n
            if spikes > 0:
                r += spikes * max(0.0, noise.noise(d * 7.0 + off * 0.7)) ** 1.5
            p = Vector((d.x * size.x, d.y * size.y, d.z * size.z)) * r
            if p.z < 0:
                p.z *= flatten
            mapping[v] = self.bm.verts.new(center + p)
        self.bm.verts.index_update()
        for f in tmp.faces:
            vs = [mapping[v] for v in f.verts]
            uvs = []
            for v in f.verts:
                d = v.co.normalized()
                uvs.append((math.atan2(d.y, d.x) / math.tau * 3.0 + 0.5, (d.z * 0.5 + 0.5) * 1.6))
            us = [u for u, _ in uvs]
            if max(us) - min(us) > 1.5:
                uvs = [(u + 3.0 if u < 1.5 else u, w) for u, w in uvs]
            self.face(vs, kind, uvs)
        tmp.free()

    def crystal(self, base, direction, length, radius, sides=5, seed=0):
        """Cristal de corrupção: prisma pontudo que brilha."""
        d = direction.normalized()
        rnd = random.Random(seed)
        side = d.cross(Vector((0, 0, 1)))
        if side.length < 1e-3:
            side = d.cross(Vector((1, 0, 0)))
        side.normalize()
        up = side.cross(d).normalized()
        low, high = [], []
        for s in range(sides):
            a = s / sides * math.tau + rnd.random() * 0.3
            off = side * math.cos(a) + up * math.sin(a)
            low.append(self.bm.verts.new(base + off * radius))
            high.append(self.bm.verts.new(base + d * length * 0.72 + off * radius * 0.82))
        tip = self.bm.verts.new(base + d * length)
        self.bm.verts.index_update()
        for s in range(sides):
            t = (s + 1) % sides
            self.face([low[s], low[t], high[t], high[s]], GLOW, [(0, 0), (1, 0), (1, 1), (0, 1)])
            self.face([high[s], high[t], tip], GLOW, [(0, 0), (1, 0), (0.5, 1)])

    def orb(self, center, radius, subdiv=1):
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=radius)
        mapping = {v: self.bm.verts.new(center + v.co) for v in tmp.verts}
        self.bm.verts.index_update()
        for f in tmp.faces:
            self.face([mapping[v] for v in f.verts], GLOW, [(0, 0), (1, 0), (0.5, 1)][:len(f.verts)])
        tmp.free()

    def finish(self, path):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=1e-5)
        self.bm.normal_update()
        for f in self.bm.faces:
            for loop in f.loops:
                kind = loop[self.uv0].uv.x
                co, n = loop.vert.co, loop.vert.normal
                grad = max(0.0, min(1.0, co.z / self.top))
                if kind > 0.75:
                    # Faces de baixo das copas ficam mais escuras: oclusão pintada.
                    grad = max(0.0, min(1.0, grad * (0.80 + 0.20 * n.z) - 0.08 * max(0.0, -n.z)))
                loop[self.uv0].uv = (kind, 1.0 - grad)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for poly in mesh.polygons:
            poly.use_smooth = True
        obj = bpy.data.objects.new(self.name, mesh)
        scene = bpy.context.scene
        for o in list(scene.collection.objects):
            scene.collection.objects.unlink(o)
        scene.collection.objects.link(obj)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                                  export_texcoords=True, export_normals=True, export_tangents=False,
                                  export_materials="NONE", export_yup=True, export_apply=False)
        tris = sum(len(p.vertices) - 2 for p in mesh.polygons)
        print("CORRUPTED", os.path.basename(path), "tris", tris)
        return tris


def bent(a, b, bend, steps, wobble=0.0, seed=0):
    """Curva torta entre a e b: arco + ondulação (galhos retorcidos)."""
    pts = []
    for i in range(steps + 1):
        t = i / steps
        p = a.lerp(b, t) + bend * math.sin(t * math.pi)
        if wobble and 0 < i < steps:
            p += Vector((noise.noise(Vector((t * 3.1, seed, 0.3))), noise.noise(Vector((seed, t * 3.1, 1.7))), 0)) * wobble
        pts.append(p)
    return pts


def taper(n, start, end, power=1.0):
    return [start + (end - start) * (i / (n - 1)) ** power for i in range(n)]


def twisted_trunk(height, base, top, lean, turns, steps):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        a = t * turns * math.tau
        sway = 0.22 * base * math.sin(t * math.pi * 1.4)
        pts.append(V(math.cos(a) * sway + lean.x * t * t, -0.3 + height * t, math.sin(a) * sway + lean.y * t * t))
    return pts, taper(steps + 1, base, top, 0.85)


def build(kind, lod):
    """kind 'tree' (~11 m, para as árvores da floresta) ou 'mother' (~24 m, centro)."""
    mother = kind == "mother"
    far = lod == "far"
    hi = lod == "hi"
    s = 2.15 if mother else 1.0
    top = 24.0 if mother else 11.5
    b = Builder("corrupted_" + kind, top)
    rnd = random.Random(2020 if mother else 77)
    sides = 5 if far else (16 if mother and hi else (13 if mother else (11 if hi else 9)))
    steps = 3 if far else 9
    trunk, radii = twisted_trunk(6.0 * s, 0.56 * s, 0.24 * s, Vector((0.35 * s, -0.25 * s)), 0.55, steps)
    b.tube(trunk, radii, sides, flare=0.0 if far else 0.75, twist=0.12)
    crown = trunk[-1]
    # Raízes-contraforte (como a figueira), mergulhando no chão.
    if not far:
        roots = 9 if mother else 5
        for n in range(roots):
            a = n / roots * math.tau + rnd.random() * 0.4
            reach = (3.4 if mother else 1.6) * (0.8 + 0.4 * rnd.random())
            start = V(math.cos(a) * 0.25 * s, 1.5 * s, math.sin(a) * 0.25 * s)
            mid = V(math.cos(a) * reach * 0.55, 0.55 * s, math.sin(a) * reach * 0.55)
            end = V(math.cos(a) * reach, -0.45, math.sin(a) * reach)
            pts = bent(start, end, (mid - start.lerp(end, 0.5)) * 0.9, 5)
            b.tube(pts, taper(6, 0.34 * s, 0.06 * s, 0.8), 6 if not mother else 8)
    # Galhos retorcidos abrindo em leque, com a ponta virando para cima.
    # Modelo distante leve: o orçamento da vista aérea do mapa inteiro é limitado.
    branches = (4 if mother else 3) if far else (7 if mother else 5)
    tips = []
    for n in range(branches):
        a = n / branches * math.tau + 0.4 + rnd.random() * 0.35
        h = 0.62 + 0.30 * (n % 3) / 2.0
        start = trunk[int(steps * h)]
        reach = (7.8 if mother else 3.4) * (0.85 + 0.3 * rnd.random())
        rise = (5.5 if mother else 2.7) * (0.8 + 0.4 * rnd.random())
        end = start + Vector((math.cos(a) * reach, math.sin(a) * reach, rise))
        pts = bent(start, end, Vector((0, 0, -0.9 * s)), 2 if far else 6, 0.0 if far else 0.35 * s, seed=n)
        b.tube(pts, taper(len(pts), 0.26 * s, 0.07 * s, 0.9), 4 if far else 7, twist=0.2)
        tips.append((end, a))
        # Ramo secundário torto.
        if not far:
            sub_start = pts[len(pts) // 2]
            sub_end = sub_start + Vector((math.cos(a + 0.9) * reach * 0.45, math.sin(a + 0.9) * reach * 0.45, rise * 0.55))
            sub = bent(sub_start, sub_end, Vector((0, 0, -0.4 * s)), 4, 0.2 * s, seed=n + 40)
            b.tube(sub, taper(5, 0.12 * s, 0.035 * s), 5)
            tips.append((sub_end, a + 0.9))
    # Copas violeta, esparsas e espinhosas (árvore doente, não um tufo redondo).
    leaf_sub = 1 if far else (3 if hi else 2)
    for i, (tip, a) in enumerate(tips):
        size = Vector((1.35, 1.35, 1.0)) * s * (0.85 + 0.3 * rnd.random())
        b.clump(tip + Vector((0, 0, 0.3 * s)), size, leaf_sub, seed=i + (60 if mother else 7),
                lump=0.3, spikes=0.0 if far else 0.85)
    b.clump(crown + Vector((0, 0, 1.6 * s)), Vector((2.1, 2.1, 1.7)) * s, leaf_sub, seed=99, lump=0.3, spikes=0.0 if far else 0.5)
    if far:
        return b
    # Veias de luz subindo em espiral pelo tronco (pouco acima da casca).
    for v in range(3 if mother else 2):
        pts = []
        for i in range(11):
            t = i / 10
            r = (radii[0] + (radii[-1] - radii[0]) * t ** 0.85) * 1.03
            a = v * math.tau / (3 if mother else 2) + t * 2.6
            base = trunk[0].lerp(trunk[-1], t)
            pts.append(Vector((base.x + math.cos(a) * r, base.y + math.sin(a) * r, 0.25 + t * 5.6 * s)))
        b.tube(pts, [0.055 * s] * 11, 4, kind=GLOW)
    # Cipós pendurados que brilham e frutos-orbes (como os frutos da figueira).
    for i, (tip, a) in enumerate(tips):
        if i % 2 == 0:
            hang = (2.4 if mother else 1.5) * (0.8 + 0.4 * rnd.random())
            top_p = tip + Vector((0, 0, -0.4 * s))
            pts = [top_p + Vector((math.sin(k * 1.3) * 0.12, math.cos(k * 1.1) * 0.12, -hang * k / 4)) for k in range(5)]
            b.tube(pts, taper(5, 0.05 * s, 0.025 * s), 4, kind=GLOW, cap=True)
            b.orb(pts[-1] + Vector((0, 0, -0.18 * s)), 0.2 * s, 2 if hi else 1)
        else:
            b.orb(tip + Vector((0.3, 0.2, -1.0 * s)), 0.24 * s, 1)
    # Cristais de corrupção brotando entre as raízes.
    for n in range(7 if mother else 3):
        a = n / (7 if mother else 3) * math.tau + 0.9
        r = (2.4 if mother else 1.0) * (0.9 + 0.3 * rnd.random())
        base = V(math.cos(a) * r, -0.25, math.sin(a) * r)
        direction = Vector((math.cos(a) * 0.45, math.sin(a) * 0.45, 1.0))
        b.crystal(base, direction, (1.9 if mother else 0.95) * (0.8 + 0.4 * rnd.random()), 0.22 * s, 5, seed=n)
    return b


def main():
    os.makedirs(OUT, exist_ok=True)
    stats = {}
    for kind in ["tree", "mother"]:
        for lod in ["hi", "near", "far"]:
            stats[f"{kind}_{lod}"] = build(kind, lod).finish(os.path.join(OUT, f"corrupted_{kind}_{lod}.glb"))
    print(stats)


if __name__ == "__main__":
    main()
