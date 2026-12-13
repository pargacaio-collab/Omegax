"""OmegaX 0.1.7 REBIRTH — árvores estilizadas (cartoon BR) geradas no Blender.

Uso: /opt/bpyenv/bin/python tools/rebirth/build_trees_017.py
Saída: art/models/trees/tree_<oak|pine|birch>_<near|far>.glb

Contrato com art/tree.gdshader:
  UV0.x = 1 folhagem / 0 madeira; UV0.y = gradiente de cor (0 base .. 1 topo)
  UV1   = coordenadas de textura (casca/folhagem)
O glTF inverte V na exportação; por isso gravamos 1 - v nos dois canais.
"""
import bpy  # noqa: F401  (precisa vir antes de mathutils)
import bmesh
import math
import os
import random
from mathutils import Vector, Matrix, noise

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "art", "models", "trees")
TOP = 9.0


class Builder:
    def __init__(self, name):
        self.bm = bmesh.new()
        self.uv0 = self.bm.loops.layers.uv.new("Material")
        self.uv1 = self.bm.loops.layers.uv.new("Texture")
        self.name = name

    def face(self, verts, leaf, uvs):
        try:
            f = self.bm.faces.new(verts)
        except ValueError:
            return None
        f.smooth = True
        for loop, uv in zip(f.loops, uvs):
            co = loop.vert.co
            n = loop.vert.normal if loop.vert.normal.length > 0 else Vector((0, 1, 0))
            grad = max(0.0, min(1.0, co.z / TOP))
            if leaf:
                # Faces de baixo dos tufos ficam mais escuras: oclusão pintada.
                grad = max(0.0, min(1.0, grad * (0.78 + 0.22 * max(-1.0, min(1.0, n.z))) - 0.06 * max(0.0, -n.z)))
            loop[self.uv0].uv = (1.0 if leaf else 0.0, 1.0 - grad)
            loop[self.uv1].uv = (uv[0], 1.0 - uv[1])
        return f

    # ---------------------------------------------------------------- madeira
    def tube(self, points, radii, sides, flare=0.0, uv_scale=1.0):
        """Tronco/galho: anéis ao longo de uma polilinha (Blender: Z para cima)."""
        rings = []
        up_prev = Vector((1, 0, 0))
        length = 0.0
        for i, p in enumerate(points):
            if i + 1 < len(points):
                d = (points[i + 1] - p).normalized()
            else:
                d = (p - points[i - 1]).normalized()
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
                a = s / sides * math.tau
                r = radii[i]
                if flare > 0 and i == 0:
                    r *= 1.0 + flare * max(0.0, math.sin(a * 5 + 0.4)) ** 2
                elif flare > 0 and i == 1:
                    r *= 1.0 + flare * 0.35 * max(0.0, math.sin(a * 5 + 0.4)) ** 2
                # Casca levemente irregular.
                r *= 1.0 + 0.06 * noise.noise(Vector((p.x * 2.1 + math.cos(a), p.y * 2.1 + math.sin(a), p.z * 1.3)))
                ring.append(self.bm.verts.new(p + (side * math.cos(a) + up * math.sin(a)) * r))
            rings.append((ring, length))
        self.bm.verts.index_update()
        for i in range(len(rings) - 1):
            (a, la), (b, lb) = rings[i], rings[i + 1]
            for s in range(sides):
                t = s + 1
                u0, u1 = s / sides * 2.0, t / sides * 2.0
                self.face([a[s], a[t % sides], b[t % sides], b[s]], False,
                          [(u0, la * 0.5 * uv_scale), (u1, la * 0.5 * uv_scale), (u1, lb * 0.5 * uv_scale), (u0, lb * 0.5 * uv_scale)])

    # ---------------------------------------------------------------- folhagem
    def clump(self, center, size, subdiv, seed, flatten=0.55, lump=0.22):
        """Tufo de folhas: icosfera deformada por ruído e achatada embaixo."""
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=1.0)
        off = Vector((seed * 3.17, seed * 1.71, seed * 2.33))
        mapping = {}
        for v in tmp.verts:
            d = v.co.normalized()
            n = noise.noise(d * 1.6 + off) * 0.65 + noise.noise(d * 3.4 + off * 1.3) * 0.35
            r = 1.0 + lump * n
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
            # Costura do atan2: mantém o triângulo contínuo.
            us = [u for u, _ in uvs]
            if max(us) - min(us) > 1.5:
                uvs = [(u + 3.0 if u < 1.5 else u, w) for u, w in uvs]
            self.face(vs, True, uvs)
        tmp.free()

    def pine_tier(self, base_z, radius, height, tips, droop, seed, lowres=False):
        """Saia de pinheiro: estrela serrilhada com pontas caídas e face inferior."""
        rnd = random.Random(seed)
        apex = self.bm.verts.new(Vector((0, 0, base_z + height)))
        under = self.bm.verts.new(Vector((0, 0, base_z + height * 0.22)))
        n = tips * 2
        rim, mid = [], []
        twist = rnd.random() * math.tau
        for i in range(n):
            a = twist + i / n * math.tau
            tip = i % 2 == 0
            r = radius * (1.0 if tip else 0.70) * (0.92 + 0.16 * rnd.random())
            z = base_z - (droop if tip else droop * 0.35)
            rim.append(self.bm.verts.new(Vector((math.cos(a) * r, math.sin(a) * r, z))))
            if not lowres:
                rm = r * 0.55
                zm = base_z + height * 0.42 - (droop * 0.25 if tip else 0.0)
                mid.append(self.bm.verts.new(Vector((math.cos(a) * rm, math.sin(a) * rm, zm))))
        self.bm.verts.index_update()
        for i in range(n):
            j = (i + 1) % n
            u0, u1 = i / n * 4.0, (i + 1) / n * 4.0
            if lowres:
                self.face([apex, rim[i], rim[j]], True, [((u0 + u1) * 0.5, 1.4), (u0, 0.0), (u1, 0.0)])
            else:
                self.face([apex, mid[i], mid[j]], True, [((u0 + u1) * 0.5, 1.4), (u0, 0.7), (u1, 0.7)])
                self.face([mid[i], rim[i], rim[j], mid[j]], True, [(u0, 0.7), (u0, 0.0), (u1, 0.0), (u1, 0.7)])
            # Face inferior (levemente côncava) para não ver o vazio por baixo.
            self.face([rim[j], rim[i], under], True, [(u1, 0.0), (u0, 0.0), ((u0 + u1) * 0.5, 0.5)])

    def finish(self, path):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=1e-5)
        self.bm.normal_update()
        # Recalcula UV0.y com as normais finais (sombra pintada dos tufos).
        for f in self.bm.faces:
            for loop in f.loops:
                leaf = loop[self.uv0].uv.x > 0.5
                co, n = loop.vert.co, loop.vert.normal
                grad = max(0.0, min(1.0, co.z / TOP))
                if leaf:
                    grad = max(0.0, min(1.0, grad * (0.80 + 0.20 * n.z) - 0.07 * max(0.0, -n.z)))
                loop[self.uv0].uv = (1.0 if leaf else 0.0, 1.0 - grad)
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
        print("TREE", os.path.basename(path), "tris", tris)
        return tris


def V(x, y, z):
    """Coordenadas do jogo (Y para cima, -Z frente) -> Blender (Z para cima)."""
    return Vector((x, -z, y))


def curve(a, b, bend, steps):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        p = a.lerp(b, t)
        p += bend * math.sin(t * math.pi)
        pts.append(p)
    return pts


def build_oak(lod):
    far = lod == "far"
    b = Builder("tree_oak")
    sides = 6 if far else 11
    trunk = [V(0, -0.25, 0), V(0.02, 0.35, 0), V(0.08, 1.4, 0.02), V(0.16, 2.5, 0.0), V(0.24, 3.5, -0.05), V(0.28, 4.3, -0.06)]
    radii = [0.55, 0.46, 0.38, 0.33, 0.27, 0.20]
    if far:
        trunk, radii = [trunk[0], trunk[2], trunk[5]], [0.5, 0.36, 0.2]
    b.tube(trunk, radii, sides, flare=0.0 if far else 0.55)
    crowns = [
        (V(0.1, 5.5, 0.0), Vector((2.5, 2.3, 1.95))),
        (V(-1.65, 4.9, 0.35), Vector((1.75, 1.7, 1.45))),
        (V(1.7, 5.1, -0.3), Vector((1.8, 1.75, 1.5))),
        (V(-0.6, 5.2, -1.6), Vector((1.7, 1.6, 1.45))),
        (V(0.8, 5.0, 1.55), Vector((1.75, 1.65, 1.45))),
        (V(0.3, 7.0, 0.1), Vector((1.75, 1.7, 1.5))),
        (V(-1.1, 6.4, 0.9), Vector((1.3, 1.3, 1.2))),
        (V(1.3, 6.5, -1.0), Vector((1.35, 1.3, 1.2))),
    ]
    if not far:
        for target in [V(-1.4, 4.6, 0.3), V(1.5, 4.8, -0.25), V(-0.5, 4.9, -1.35), V(0.7, 4.7, 1.3)]:
            start = V(0.2, 3.1, 0)
            b.tube(curve(start, target, V(0, 0.35, 0), 4), [0.2, 0.16, 0.12, 0.09, 0.06], 6)
    for i, (c, s) in enumerate(crowns if not far else crowns[:6]):
        b.clump(c, s, 1 if lod == "far" else (3 if lod == "hi" else 2), seed=i + 1, lump=0.16 if far else 0.24)
    return b


def build_pine(lod):
    far = lod == "far"
    b = Builder("tree_pine")
    trunk = [V(0, -0.22, 0), V(0.03, 1.2, 0), V(0.08, 3.0, 0), V(0.14, 5.5, 0), V(0.16, 7.4, 0)]
    radii = [0.42, 0.33, 0.26, 0.17, 0.08]
    if far:
        trunk, radii = [trunk[0], trunk[2], trunk[4]], [0.38, 0.25, 0.08]
    b.tube(trunk, radii, 5 if far else 9, flare=0.0 if far else 0.4)
    tiers = [(2.3, 2.75, 2.4, 9, 0.55), (3.5, 2.35, 2.2, 9, 0.5), (4.6, 1.95, 2.0, 8, 0.45),
             (5.6, 1.55, 1.8, 8, 0.38), (6.55, 1.15, 1.6, 7, 0.3), (7.4, 0.75, 1.55, 6, 0.2)]
    if far:
        tiers = [tiers[0], tiers[2], tiers[4], tiers[5]]
    for i, (z, r, h, tips, droop) in enumerate(tiers):
        b.pine_tier(z, r, h, tips, droop, seed=11 + i, lowres=far)
    return b


def build_birch(lod):
    far = lod == "far"
    b = Builder("tree_birch")
    trunk = [V(0, -0.22, 0), V(0.05, 1.5, 0.02), V(0.15, 3.2, 0.08), V(0.22, 4.8, 0.14), V(0.2, 6.2, 0.12)]
    radii = [0.32, 0.26, 0.21, 0.16, 0.10]
    if far:
        trunk, radii = [trunk[0], trunk[2], trunk[4]], [0.3, 0.2, 0.1]
    b.tube(trunk, radii, 5 if far else 9, flare=0.0 if far else 0.3, uv_scale=1.6)
    if not far:
        b.tube(curve(V(0.15, 3.9, 0.1), V(-1.05, 5.5, 0.4), V(0, 0.2, 0), 3), [0.13, 0.10, 0.07, 0.05], 6, uv_scale=1.6)
        b.tube(curve(V(0.18, 4.4, 0.1), V(1.0, 6.2, -0.3), V(0, 0.2, 0), 3), [0.12, 0.09, 0.06, 0.04], 6, uv_scale=1.6)
    crowns = [
        (V(0.25, 7.2, 0.05), Vector((1.6, 1.45, 2.4))),
        (V(-1.05, 5.9, 0.35), Vector((1.35, 1.25, 1.6))),
        (V(1.1, 6.3, -0.25), Vector((1.3, 1.2, 1.7))),
        (V(0.1, 5.6, -1.0), Vector((1.2, 1.15, 1.4))),
        (V(0.3, 8.6, 0.0), Vector((1.0, 0.95, 1.2))),
    ]
    for i, (c, s) in enumerate(crowns if not far else crowns[:3]):
        b.clump(c, s, 1 if lod == "far" else (3 if lod == "hi" else 2), seed=31 + i, lump=0.15 if far else 0.22)
    return b


def main():
    os.makedirs(OUT, exist_ok=True)
    stats = {}
    for kind, fn in [("oak", build_oak), ("pine", build_pine), ("birch", build_birch)]:
        for lod in ["hi", "near", "far"]:
            builder = fn(lod)
            stats[f"{kind}_{lod}"] = builder.finish(os.path.join(OUT, f"tree_{kind}_{lod}.glb"))
    print(stats)


if __name__ == "__main__":
    main()
