"""OmegaX 0.2.1 — modelos novos (do zero) das armas antigas e das facas (Blender).

Uso: /opt/bpyenv/bin/python tools/rebirth/build_weapons_021.py
Saída: art/weapons_021/<rifle|smg|shotgun|sniper|heavy|knife_classic|knife_circuit|knife_solstice>.glb

As 4 armas da 0.1.9 (dmr, tactical_shotgun, compact_smg) não mudam.

Contrato com scripts/simple_gun.gd (o jogo continua mirando/recarregando igual):
  * cada objeto vira uma peça: nome "Peça__chave_material" (ex.: "Receiver__body");
  * a origem do objeto é o pivô da peça (o carregador e o ferrolho se movem na recarga);
  * empunhadura no ponto da mão (0, -0.055, 0.02); apoio sob o guarda-mão;
  * cano no eixo y = 0.09, entrando 0.095 m no receptor; mesma boca (_muzzle_offset);
  * linha de mira livre em x = 0 na altura da mira (0.19; heavy 0.205; sniper 0.225);
  * toda peça é um sólido fechado (sem furos), normais para fora, < 3000 triângulos por arma.
Coordenadas do jogo: Y para cima, -Z para a frente.
"""
import bpy  # noqa: F401
import bmesh
import math
import os
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "art", "weapons_021")
MUZZLE = {"rifle": -0.62, "smg": -0.40, "shotgun": -0.76, "sniper": -0.94, "heavy": -0.73}
BARREL = {"rifle": (0.023, 0.016), "smg": (0.023, 0.016), "shotgun": (0.032, 0.025),
          "sniper": (0.029, 0.016), "heavy": (0.027, 0.016)}
AXIS_Y = 0.09


def V(x, y, z):
    """Jogo (Y cima, -Z frente) -> Blender (Z cima); export_yup desfaz a troca."""
    return Vector((x, -z, y))


class Shell:
    """Um sólido fechado montado em um bmesh próprio (coordenadas relativas ao pivô)."""

    def __init__(self):
        self.bm = bmesh.new()

    def vert(self, x, y, z):
        return self.bm.verts.new(V(x, y, z))

    def face(self, verts):
        return self.bm.faces.new(verts)

    def bevel(self, amount, segments=1):
        if amount <= 0:
            return
        self.bm.verts.ensure_lookup_table()
        bmesh.ops.bevel(self.bm, geom=list(self.bm.edges), offset=amount, offset_type="OFFSET",
                        segments=segments, profile=0.5, affect="EDGES", clamp_overlap=True)


def prism(profile, x0, x1, bevel=0.0, segments=1, offset=(0.0, 0.0, 0.0)):
    """Perfil lateral (y, z) extrudado na largura x — silhueta própria de cada peça."""
    s = Shell()
    ox, oy, oz = offset
    left = [s.vert(x0 + ox, y + oy, z + oz) for y, z in profile]
    right = [s.vert(x1 + ox, y + oy, z + oz) for y, z in profile]
    s.face(left)
    s.face(list(reversed(right)))
    n = len(profile)
    for i in range(n):
        j = (i + 1) % n
        s.face([left[j], left[i], right[i], right[j]])
    bmesh.ops.recalc_face_normals(s.bm, faces=s.bm.faces)
    s.bevel(bevel, segments)
    return s


def box(size, at=(0, 0, 0), bevel=0.0, segments=1):
    sx, sy, sz = size
    hy, hz = sy / 2, sz / 2
    profile = [(-hy, -hz), (hy, -hz), (hy, hz), (-hy, hz)]
    return prism(profile, -sx / 2, sx / 2, min(bevel, min(size) * 0.45), segments, at)


def _ring(center, u, v, hw, hh, sides, power, phase=0.0):
    pts = []
    for k in range(sides):
        a = phase + k * math.tau / sides
        c, s_ = math.cos(a), math.sin(a)
        e = 2.0 / power
        cx = math.copysign(abs(c) ** e, c) * hw
        cy = math.copysign(abs(s_) ** e, s_) * hh
        pts.append(center + u * cx + v * cy)
    return pts


def loft(sections, sides=12, power=2.0, phase=0.0, cap=True):
    """Seções (centro, meia-largura x, meia-altura) ao longo de uma linha qualquer."""
    s = Shell()
    centers = [Vector(c) for c, _, _ in sections]
    rings = []
    for i, (c, hw, hh) in enumerate(sections):
        center = Vector(c)
        t = (centers[min(i + 1, len(centers) - 1)] - centers[max(i - 1, 0)]).normalized()
        # Peça deitada no eixo X (pinos, tambor): a seção gira para o plano Y-Z.
        u = Vector((1, 0, 0)) if abs(t.x) < 0.9 else Vector((0, 1, 0))
        v = t.cross(u).normalized()
        rings.append([s.vert(*p) for p in _ring(center, u, v, hw, hh, sides, power, phase)])
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            m = (k + 1) % sides
            s.face([a[k], a[m], b[m], b[k]])
    if cap:
        for ring, end in ((rings[0], centers[0]), (rings[-1], centers[-1])):
            hub = s.vert(*end)
            for k in range(sides):
                s.face([ring[k], ring[(k + 1) % sides], hub])
    bmesh.ops.recalc_face_normals(s.bm, faces=s.bm.faces)
    return s


def zloft(stations, cy=0.0, cx=0.0, sides=12, power=2.0, phase=0.0):
    """Atalho: seções (z, meia-largura, meia-altura) ao longo de -Z."""
    return loft([((cx, cy, z), hw, hh) for z, hw, hh in stations], sides, power, phase)


def tube(z0, z1, outer, inner, cy=0.0, sides=14, stations=None):
    """Tubo vazado ao longo de Z (cano, luneta): paredes fechadas, miolo aberto."""
    s = Shell()
    rows = stations or [(z0, outer, inner), (z1, outer, inner)]
    outs, ins = [], []
    for z, ro, ri in rows:
        outs.append([s.vert(math.cos(a) * ro, cy + math.sin(a) * ro, z) for a in
                     [k * math.tau / sides for k in range(sides)]])
        ins.append([s.vert(math.cos(a) * ri, cy + math.sin(a) * ri, z) for a in
                    [k * math.tau / sides for k in range(sides)]])
    for i in range(len(rows) - 1):
        for k in range(sides):
            m = (k + 1) % sides
            s.face([outs[i][k], outs[i][m], outs[i + 1][m], outs[i + 1][k]])
            s.face([ins[i][k], ins[i + 1][k], ins[i + 1][m], ins[i][m]])
    for o, n_ in ((outs[0], ins[0]), (outs[-1], ins[-1])):
        for k in range(sides):
            m = (k + 1) % sides
            s.face([o[k], n_[k], n_[m], o[m]])
    bmesh.ops.recalc_face_normals(s.bm, faces=s.bm.faces)
    return s


def torus(center, major, minor, sides=16, ring=6):
    s = Shell()
    cx, cy, cz = center
    grid = []
    for i in range(sides):
        a = i * math.tau / sides
        row = []
        for j in range(ring):
            b = j * math.tau / ring
            r = major + minor * math.cos(b)
            row.append(s.vert(cx + math.cos(a) * r, cy + math.sin(a) * r, cz + minor * math.sin(b)))
        grid.append(row)
    for i in range(sides):
        for j in range(ring):
            s.face([grid[i][j], grid[(i + 1) % sides][j], grid[(i + 1) % sides][(j + 1) % ring],
                    grid[i][(j + 1) % ring]])
    bmesh.ops.recalc_face_normals(s.bm, faces=s.bm.faces)
    return s


def cylinder(z0, z1, radius, cx=0.0, cy=0.0, sides=10):
    return zloft([(z0, radius, radius), (z1, radius, radius)], cy, cx, sides)


def xcylinder(x0, x1, radius, cy, cz, sides=10):
    """Cilindro deitado no eixo X (pinos, eixos)."""
    return loft([((x0, cy, cz), radius, radius), ((x1, cy, cz), radius, radius)], sides)


def ycylinder(y0, y1, radius, cx, cz, sides=10):
    return loft([((cx, y0, cz), radius, radius), ((cx, y1, cz), radius, radius)], sides)


class Weapon:
    def __init__(self, name):
        self.name = name
        self.parts = []  # (nome, chave, pivô, [shells])

    def add(self, label, key, shells, pivot=(0.0, 0.0, 0.0)):
        if not isinstance(shells, list):
            shells = [shells]
        self.parts.append((label, key, pivot, shells))

    def detail(self, label, key, shells):
        self.add("Detail" + label, key, shells)

    def export(self):
        scene = bpy.context.scene
        for o in list(scene.collection.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        total = 0
        report = []
        objects = []
        for label, key, pivot, shells in self.parts:
            bm = bmesh.new()
            for shell in shells:
                tmp = bpy.data.meshes.new("tmp")
                shell.bm.to_mesh(tmp)
                bm.from_mesh(tmp)
                bpy.data.meshes.remove(tmp)
                shell.bm.free()
            p = V(*pivot)
            for v in bm.verts:
                v.co -= p
            bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="BEAUTY", ngon_method="BEAUTY")
            bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-6)
            bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="BEAUTY", ngon_method="BEAUTY")
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            open_edges = sum(1 for e in bm.edges if len(e.link_faces) != 2)
            tiny = sum(1 for f in bm.faces if f.calc_area() < 1e-10)
            mesh = bpy.data.meshes.new(label)
            bm.to_mesh(mesh)
            bm.free()
            for poly in mesh.polygons:
                poly.use_smooth = True
            try:
                mesh.set_sharp_from_angle(angle=math.radians(38))
            except Exception:  # Blender sem o operador: sombreamento plano.
                for poly in mesh.polygons:
                    poly.use_smooth = False
            obj = bpy.data.objects.new(label + "__" + key, mesh)
            obj.location = p
            scene.collection.objects.link(obj)
            objects.append(obj)
            tris = len(mesh.polygons)
            total += tris
            report.append((label, key, tris, open_edges, tiny))
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        os.makedirs(OUT, exist_ok=True)
        path = os.path.join(OUT, self.name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                                  export_texcoords=False, export_normals=True, export_tangents=False,
                                  export_materials="NONE", export_yup=True, export_apply=False)
        bad = [r for r in report if r[3] or r[4]]
        print("WEAPON021", self.name, "parts", len(report), "tris", total, "problems", bad)
        return total


# ----------------------------------------------------------------------------------------
# Peças comuns: cano/encaixe/freio (eixo fixo) e mira.

def barrel_train(w, wid, front, socket_radius=0.049, brake_radius=0.041, brake_shape="ring"):
    outer, bore = BARREL[wid]
    muzzle = MUZZLE[wid]
    start = front + 0.095
    w.add("Barrel", "metal", tube(muzzle + 0.004, start, outer, bore, AXIS_Y, 14))
    w.add("BarrelSocket", "metal", tube(front - 0.10, front + 0.08, socket_radius, bore, AXIS_Y, 14,
                                        [(front - 0.10, socket_radius * 0.82, bore),
                                         (front - 0.06, socket_radius, bore),
                                         (front + 0.08, socket_radius, bore)]))
    if brake_shape == "ring":
        rows = [(muzzle, brake_radius * 0.92, bore), (muzzle + 0.012, brake_radius, bore),
                (muzzle + 0.033, brake_radius, bore), (muzzle + 0.045, brake_radius * 0.86, bore)]
    else:  # compensador escalonado
        rows = [(muzzle, brake_radius, bore), (muzzle + 0.02, brake_radius, bore),
                (muzzle + 0.021, brake_radius * 0.82, bore), (muzzle + 0.045, brake_radius * 0.82, bore)]
    w.add("MuzzleBrake", "steel", tube(muzzle, muzzle + 0.045, brake_radius, bore, AXIS_Y, 14, rows))
    return muzzle


def iron_sights(w, sight, rear_z, front_z, key="metal"):
    """Alça em U (dois postes) e massa de mira na linha de mira, sem fechar o canal."""
    for side in (-1.0, 1.0):
        w.add("RearSight%s" % ("-1.0" if side < 0 else "1.0"), key,
              box((0.016, 0.034, 0.026), (side * 0.031, sight - 0.004, rear_z), 0.004))
    # Hotfix 0.2.1: um pé desce da base até o cano (antes a massa de mira flutuava).
    base_bottom = sight - 0.057
    foot = base_bottom - AXIS_Y + 0.006
    w.add("FrontSight", key, [box((0.012, 0.052, 0.022), (0.0, sight - 0.014, front_z), 0.003),
                              box((0.05, 0.018, 0.03), (0.0, sight - 0.048, front_z), 0.004),
                              box((0.026, foot, 0.022), (0.0, AXIS_Y + foot * 0.5, front_z), 0.004)])
    w.detail("RearBase", key, box((0.094, 0.022, 0.05), (0.0, sight - 0.03, rear_z), 0.005))


# ----------------------------------------------------------------------------------------

def rifle():
    """AR-X Vanguarda: receptor anguloso, guarda-mão octogonal, coronha em cunha."""
    w = Weapon("rifle")
    front = -0.245
    receiver = [(0.150, front), (0.150, -0.02), (0.138, 0.050), (0.112, 0.072), (0.020, 0.072),
                (0.000, 0.030), (0.000, -0.055), (-0.040, -0.065), (-0.040, -0.190),
                (0.012, -0.205), (0.022, front)]
    w.add("Receiver", "body", prism(receiver, -0.068, 0.068, 0.011, 2))
    w.add("Grip", "rubber", loft([((0, -0.004, -0.002), 0.029, 0.034), ((0, -0.060, 0.012), 0.031, 0.038),
                                  ((0, -0.120, 0.030), 0.030, 0.036), ((0, -0.150, 0.036), 0.026, 0.030)],
                                 12, 3.0), (0, -0.065, 0.0))
    stock = [(0.135, 0.06), (0.135, 0.11), (0.118, 0.180), (-0.045, 0.180), (-0.030, 0.150),
             (0.040, 0.095), (0.030, 0.06)]
    w.add("Stock", "body", prism(stock, -0.046, 0.046, 0.010, 2), (0, 0.055, 0.13))
    w.add("StockPad", "rubber", prism([(0.14, 0.176), (0.14, 0.198), (-0.05, 0.198), (-0.05, 0.176)],
                                      -0.05, 0.05, 0.008), (0, 0.045, 0.187))
    w.add("Handguard", "body", zloft([(-0.235, 0.047, 0.066), (-0.25, 0.052, 0.072), (-0.47, 0.050, 0.070),
                                      (-0.505, 0.040, 0.058)], 0.068, 0.0, 8, 2.0, math.pi / 8),
          (0, 0.068, -0.37))
    muzzle = barrel_train(w, "rifle", front, brake_shape="step")
    # Carregador curvo com ranhuras de pegada.
    mag = [((0, -0.010, -0.128), 0.032, 0.046), ((0, -0.080, -0.120), 0.033, 0.047),
           ((0, -0.150, -0.096), 0.032, 0.046), ((0, -0.205, -0.066), 0.031, 0.044)]
    w.add("Magazine", "metal", loft(mag, 12, 5.0), (0, -0.095, -0.125))
    w.add("Bolt", "steel", [box((0.030, 0.018, 0.034), (0.086, 0.118, -0.07), 0.006),
                            xcylinder(0.06, 0.075, 0.008, 0.118, -0.07, 8)], (0.086, 0.118, -0.07))
    iron_sights(w, 0.19, 0.0, muzzle + 0.09)
    # Trilho superior baixo, abaixo da linha de mira.
    w.detail("Rail", "metal", [box((0.034, 0.010, 0.016), (0.0, 0.154, z), 0.002) for z in
                               (-0.215, -0.185, -0.155, -0.125, -0.095, -0.065, -0.035)])
    w.detail("GasBlock", "metal", [box((0.05, 0.05, 0.04), (0, 0.104, -0.535), 0.008)])
    w.detail("Glow", "glow", [box((0.006, 0.012, 0.20), (s * 0.069, 0.095, -0.115), 0.003) for s in (-1, 1)] +
             [box((0.006, 0.010, 0.18), (s * 0.052, 0.075, -0.37), 0.003) for s in (-1, 1)])
    w.detail("Pins", "steel", [xcylinder(-0.072, 0.072, 0.007, 0.03, z, 8) for z in (-0.17, -0.02)])
    w.detail("Trigger", "steel", [box((0.014, 0.040, 0.014), (0, -0.045, -0.045), 0.003),
                                  prism([(-0.008, -0.088), (-0.008, -0.005), (-0.016, -0.005), (-0.016, -0.088)],
                                        -0.012, 0.012, 0.003)])
    w.detail("GuardVents", "rubber", [box((0.008, 0.026, 0.05), (s * 0.05, 0.086, z), 0.003)
                                      for s in (-1, 1) for z in (-0.30, -0.37, -0.44)])
    w.detail("MagRibs", "steel", [box((0.068, 0.006, 0.010), (0, -0.04 - n * 0.04, -0.12 + n * 0.012), 0.002)
                                  for n in range(4)])
    # Hotfix 0.2.1: janela de ejeção, alavanca de manejo e argolas de bandoleira.
    w.detail("EjectPort", "metal", [box((0.006, 0.032, 0.07), (0.068, 0.105, -0.09), 0.003)])
    w.detail("Charging", "steel", [box((0.05, 0.012, 0.02), (0.0, 0.142, 0.040), 0.004),
                                   box((0.018, 0.016, 0.02), (0.03, 0.142, 0.040), 0.004)])
    w.detail("Sling", "steel", [torus((0.05, 0.03, 0.10), 0.014, 0.004, 8, 4)])
    return w.export()


def smg():
    """Vespa: corpo alto que avança sobre o cano, carregador reto e coronha de arame."""
    w = Weapon("smg")
    front = -0.215
    receiver = [(0.150, front), (0.158, -0.10), (0.150, 0.030), (0.120, 0.045), (0.000, 0.045),
                (0.000, -0.040), (-0.025, -0.055), (-0.025, -0.150), (0.010, -0.175), (0.025, front)]
    w.add("Receiver", "smg", prism(receiver, -0.059, 0.059, 0.012, 2))
    w.add("Grip", "rubber", loft([((0, -0.004, -0.004), 0.027, 0.032), ((0, -0.070, 0.010), 0.029, 0.035),
                                  ((0, -0.138, 0.028), 0.026, 0.031)], 12, 3.0), (0, -0.065, 0.0))
    # Coronha de arame: dois trilhos fechados + soleira.
    rods = [loft([((s * 0.03, 0.11, 0.04), 0.008, 0.008), ((s * 0.03, 0.10, 0.17), 0.008, 0.008)], 8)
            for s in (-1, 1)]
    rods.append(loft([((0, 0.03, 0.04), 0.008, 0.008), ((0, 0.065, 0.17), 0.008, 0.008)], 8))
    w.add("Stock", "smg", rods, (0, 0.08, 0.10))
    w.add("StockPad", "rubber", prism([(0.125, 0.165), (0.125, 0.19), (0.04, 0.19), (0.04, 0.165)],
                                      -0.042, 0.042, 0.008), (0, 0.085, 0.18))
    w.add("Handguard", "smg", zloft([(-0.205, 0.046, 0.058), (-0.28, 0.046, 0.058), (-0.33, 0.038, 0.048)],
                                    0.072, 0.0, 12, 4.0), (0, 0.072, -0.27))
    muzzle = barrel_train(w, "smg", front)
    w.add("Magazine", "metal", loft([((0, -0.005, -0.118), 0.024, 0.030), ((0, -0.230, -0.108), 0.024, 0.030)],
                                    10, 5.0), (0, -0.095, -0.12))
    w.add("Bolt", "steel", [box((0.026, 0.016, 0.03), (-0.076, 0.13, -0.06), 0.005)], (-0.076, 0.13, -0.06))
    iron_sights(w, 0.19, -0.005, muzzle + 0.07)
    w.detail("Glow", "glow", [box((0.006, 0.014, 0.16), (s * 0.06, 0.12, -0.08), 0.003) for s in (-1, 1)])
    w.detail("Vents", "rubber", [box((0.008, 0.02, 0.024), (s * 0.047, 0.075, z), 0.003)
                                 for s in (-1, 1) for z in (-0.235, -0.27, -0.305)])
    w.detail("Trigger", "steel", [box((0.014, 0.038, 0.014), (0, -0.04, -0.03), 0.003),
                                  prism([(-0.006, -0.075), (-0.006, -0.005), (-0.014, -0.005), (-0.014, -0.075)],
                                        -0.011, 0.011, 0.003)])
    w.detail("Hinge", "steel", [xcylinder(-0.04, 0.04, 0.012, 0.095, 0.05, 10)])
    w.detail("EjectPort", "metal", [box((0.006, 0.03, 0.06), (0.059, 0.115, -0.10), 0.003)])
    w.detail("TopRail", "metal", [box((0.03, 0.008, 0.012), (0.0, 0.156, z), 0.002) for z in (-0.16, -0.13, -0.10, -0.07, -0.04)])
    return w.export()


def shotgun():
    """Trovão: pump com sulcos, tubo de cartuchos, coronha com descanso de bochecha."""
    w = Weapon("shotgun")
    front = -0.235
    receiver = [(0.150, front), (0.152, 0.020), (0.130, 0.065), (0.025, 0.065), (0.005, 0.030),
                (0.005, -0.060), (-0.010, -0.090), (0.000, -0.160), (0.020, front)]
    w.add("Receiver", "shotgun", prism(receiver, -0.071, 0.071, 0.013, 2))
    w.add("Grip", "grip", loft([((0, 0.000, -0.004), 0.030, 0.035), ((0, -0.070, 0.016), 0.032, 0.038),
                                ((0, -0.140, 0.040), 0.028, 0.032)], 12, 2.6), (0, -0.065, 0.0))
    stock = [(0.140, 0.060), (0.120, 0.185), (-0.070, 0.185), (-0.040, 0.140), (0.020, 0.080), (0.010, 0.060)]
    w.add("Stock", "shotgun", prism(stock, -0.048, 0.048, 0.012, 2), (0, 0.05, 0.15))
    w.add("StockPad", "rubber", prism([(0.125, 0.181), (0.125, 0.203), (-0.075, 0.203), (-0.075, 0.181)],
                                      -0.052, 0.052, 0.008), (0, 0.03, 0.192))
    # Pump: anéis em relevo para a mão de apoio (move na recarga).
    stations = []
    for n in range(7):
        z0 = -0.17 - n * 0.032
        stations += [(z0, 0.047, 0.044), (z0 - 0.012, 0.052, 0.049), (z0 - 0.020, 0.052, 0.049),
                     (z0 - 0.032, 0.047, 0.044)]
    clean = []
    for st in stations:
        if not clean or abs(clean[-1][0] - st[0]) > 1e-6:
            clean.append(st)
    w.add("Handguard", "grip", zloft(clean, 0.035, 0.0, 12, 2.4), (0, 0.035, -0.28))
    muzzle = barrel_train(w, "shotgun", front, socket_radius=0.052, brake_radius=0.045)
    w.add("ShellTube", "metal", [cylinder(-0.67, -0.20, 0.024, 0.0, 0.022, 12),
                                 cylinder(-0.70, -0.67, 0.027, 0.0, 0.022, 12)])
    w.add("Bolt", "steel", [box((0.03, 0.02, 0.05), (0.082, 0.10, -0.08), 0.006)], (0.082, 0.10, -0.08))
    iron_sights(w, 0.19, -0.01, muzzle + 0.06)
    w.detail("Shells", "brass", [ycylinder(0.040, 0.105, 0.012, -0.079, z, 10) for z in (-0.10, -0.135, -0.17)])
    w.detail("ShellCaps", "accent_red", [ycylinder(0.105, 0.112, 0.0125, -0.079, z, 10) for z in (-0.10, -0.135, -0.17)])
    w.detail("Carrier", "metal", [box((0.012, 0.09, 0.12), (-0.075, 0.075, -0.135), 0.004)])
    w.detail("Glow", "glow", [box((0.006, 0.012, 0.22), (0.072, 0.11, -0.09), 0.003)])
    w.detail("Trigger", "steel", [box((0.014, 0.04, 0.014), (0, -0.045, -0.045), 0.003),
                                  prism([(-0.006, -0.09), (-0.006, -0.005), (-0.014, -0.005), (-0.014, -0.09)],
                                        -0.011, 0.011, 0.003)])
    w.detail("Bead", "steel", [box((0.012, 0.012, 0.012), (0, 0.128, muzzle + 0.04), 0.004)])
    w.detail("EjectPort", "metal", [box((0.006, 0.034, 0.08), (0.071, 0.11, -0.12), 0.003)])
    w.detail("Sling", "steel", [torus((0.0, 0.0, -0.62), 0.014, 0.004, 8, 4)])
    return w.export()


def sniper():
    """Falcão: coronha com descanso de polegar, cano canelado e luneta de campainhas."""
    w = Weapon("sniper")
    front = -0.245
    receiver = [(0.150, front), (0.150, 0.045), (0.120, 0.072), (0.020, 0.072), (0.002, 0.035),
                (0.002, -0.050), (-0.035, -0.070), (-0.035, -0.180), (0.015, -0.20), (0.022, front)]
    w.add("Receiver", "sniper", prism(receiver, -0.068, 0.068, 0.012, 2))
    w.add("Grip", "rubber", loft([((0, -0.004, -0.004), 0.029, 0.034), ((0, -0.075, 0.016), 0.031, 0.037),
                                  ((0, -0.142, 0.036), 0.027, 0.031)], 12, 3.0), (0, -0.065, 0.0))
    stock = [(0.140, 0.07), (0.135, 0.12), (0.150, 0.185), (-0.060, 0.185), (-0.060, 0.160),
             (0.020, 0.140), (0.010, 0.115), (-0.010, 0.090), (0.020, 0.07)]
    w.add("Stock", "sniper", prism(stock, -0.044, 0.044, 0.012, 2), (0, 0.05, 0.18))
    w.add("StockPad", "rubber", prism([(0.155, 0.181), (0.155, 0.203), (-0.065, 0.203), (-0.065, 0.181)],
                                      -0.048, 0.048, 0.008), (0, 0.045, 0.192))
    w.add("Handguard", "rubber", zloft([(-0.23, 0.050, 0.048), (-0.26, 0.054, 0.052), (-0.48, 0.050, 0.048),
                                        (-0.52, 0.040, 0.040)], 0.055, 0.0, 12, 3.2), (0, 0.055, -0.37))
    muzzle = barrel_train(w, "sniper", front, brake_radius=0.037, brake_shape="step")
    w.add("Magazine", "metal", prism([(0.0, -0.18), (0.0, -0.07), (-0.11, -0.075), (-0.11, -0.17)],
                                     -0.035, 0.035, 0.008), (0, -0.095, -0.125))
    w.add("Bolt", "steel", [xcylinder(0.06, 0.105, 0.008, 0.11, -0.03, 8),
                            loft([((0.1, 0.11, -0.03), 0.018, 0.018), ((0.13, 0.11, -0.03), 0.018, 0.018)], 10)],
          (0.08, 0.11, -0.03))
    # Luneta vazada (o centro fica livre para a mira).
    sy = 0.225
    w.add("ScopeTube", "metal", tube(-0.38, 0.04, 0.047, 0.039, sy, 18,
                                     [(-0.38, 0.062, 0.050), (-0.33, 0.062, 0.050), (-0.29, 0.047, 0.039),
                                      (-0.02, 0.047, 0.039), (0.01, 0.055, 0.044), (0.04, 0.055, 0.044)]))
    w.add("ScopeRail", "metal", box((0.05, 0.06, 0.25), (0, 0.16, -0.115), 0.008))
    for z in (-0.25, -0.06):
        w.add("ScopeRing%s" % z, "metal", torus((0.0, sy, z), 0.054, 0.010, 18, 6))
    w.detail("ScopeTurret", "steel", [ycylinder(0.27, 0.30, 0.018, 0.0, -0.15, 12),
                                      xcylinder(0.047, 0.075, 0.016, sy, -0.15, 12)])
    w.detail("Flutes", "steel", [box((0.006, 0.006, 0.26), (math.cos(a) * 0.029, AXIS_Y + math.sin(a) * 0.029, -0.65), 0.002)
                                 for a in (0.5, 1.6, 2.6)])
    w.detail("Bipod", "steel", [loft([((s * 0.05, 0.03, -0.49), 0.009, 0.009), ((s * 0.05, 0.03, -0.72), 0.008, 0.008)], 8)
                                for s in (-1, 1)])
    w.detail("Glow", "glow", [box((0.006, 0.012, 0.22), (s * 0.069, 0.1, -0.11), 0.003) for s in (-1, 1)])
    w.detail("Trigger", "steel", [box((0.014, 0.04, 0.014), (0, -0.045, -0.04), 0.003),
                                  prism([(-0.006, -0.085), (-0.006, -0.005), (-0.014, -0.005), (-0.014, -0.085)],
                                        -0.011, 0.011, 0.003)])
    w.detail("EjectPort", "metal", [box((0.006, 0.03, 0.08), (0.068, 0.11, -0.08), 0.003)])
    w.detail("ScopeCaps", "rubber", [tube(-0.40, -0.38, 0.064, 0.050, sy, 12), tube(0.04, 0.06, 0.057, 0.044, sy, 12)])
    return w.export()


def heavy():
    """Colosso: carregador de tambor, capa de calor e alça superior acima da mira."""
    w = Weapon("heavy")
    front = -0.265
    receiver = [(0.168, front), (0.172, 0.050), (0.140, 0.090), (0.020, 0.090), (-0.020, 0.050),
                (-0.020, -0.060), (-0.050, -0.080), (-0.050, -0.200), (-0.010, -0.225), (0.000, front)]
    w.add("Receiver", "heavy", prism(receiver, -0.094, 0.094, 0.014, 2))
    w.add("Grip", "rubber", loft([((0, -0.010, -0.004), 0.031, 0.036), ((0, -0.075, 0.014), 0.033, 0.039),
                                  ((0, -0.145, 0.036), 0.029, 0.033)], 12, 3.0), (0, -0.065, 0.0))
    stock = [(0.150, 0.085), (0.140, 0.185), (-0.060, 0.185), (-0.060, 0.160), (0.000, 0.115), (0.010, 0.085)]
    w.add("Stock", "heavy", prism(stock, -0.055, 0.055, 0.013, 2), (0, 0.05, 0.16))
    w.add("StockPad", "rubber", prism([(0.155, 0.181), (0.155, 0.203), (-0.065, 0.203), (-0.065, 0.181)],
                                      -0.058, 0.058, 0.008), (0, 0.045, 0.192))
    # Capa de calor (guarda-mão) larga em volta do cano.
    w.add("Handguard", "heavy", zloft([(-0.255, 0.070, 0.062), (-0.30, 0.074, 0.066), (-0.52, 0.070, 0.060),
                                       (-0.56, 0.058, 0.050)], 0.07, 0.0, 10, 2.6), (0, 0.07, -0.40))
    muzzle = barrel_train(w, "heavy", front, socket_radius=0.055, brake_radius=0.043)
    # Tambor deitado sob o receptor (gira no próprio pivô durante a recarga).
    drum = loft([((-0.065, -0.115, -0.13), 0.085, 0.085), ((0.065, -0.115, -0.13), 0.085, 0.085)], 18)
    neck = box((0.06, 0.06, 0.07), (0, -0.04, -0.13), 0.008)
    w.add("Magazine", "heavy", [drum, neck], (0, -0.095, -0.125))
    w.add("Bolt", "steel", [box((0.03, 0.022, 0.04), (0.11, 0.12, -0.09), 0.006)], (0.11, 0.12, -0.09))
    w.add("FeedCover", "heavy", prism([(0.175, -0.20), (0.175, 0.03), (0.190, 0.01), (0.190, -0.18)],
                                      -0.08, 0.08, 0.006), (0, 0.18, -0.085))
    # Alça de transporte acima da mira, apoiada nas laterais (canal livre).
    w.add("TopHandle", "rubber", [box((0.14, 0.024, 0.16), (0, 0.262, -0.10), 0.008)])
    # Hotfix 0.2.1: as pernas descem até a tampa (antes paravam 1,7 cm acima e a alça flutuava).
    w.detail("HandleLegs", "metal", [box((0.018, 0.074, 0.022), (s * 0.06, 0.223, z), 0.004)
                                     for s in (-1, 1) for z in (-0.165, -0.035)])
    w.detail("CoverRail", "metal", [box((0.05, 0.008, 0.014), (0.0, 0.192, z), 0.002) for z in (-0.17, -0.13, -0.09, -0.05, -0.01)])
    w.detail("Charging", "steel", [box((0.03, 0.018, 0.026), (0.104, 0.13, -0.19), 0.005)])
    w.detail("Sling", "steel", [torus((0.06, 0.05, 0.14), 0.016, 0.004, 8, 4)])
    iron_sights(w, 0.205, 0.04, muzzle + 0.1)
    w.detail("Ammo", "brass", [xcylinder(-0.012, 0.012, 0.011, 0.02 - n * 0.026, -0.12, 8) for n in range(3)])
    w.detail("Holes", "rubber", [ycylinder(0.128, 0.135, 0.012, 0.0, z, 8) for z in (-0.32, -0.38, -0.44, -0.50)] +
             [xcylinder(s * 0.069, s * 0.075, 0.012, 0.07, z, 8) for s in (-1, 1) for z in (-0.34, -0.42, -0.50)])
    w.detail("Glow", "glow", [box((0.006, 0.016, 0.26), (s * 0.095, 0.11, -0.10), 0.003) for s in (-1, 1)] +
             [xcylinder(-0.067, 0.067, 0.02, -0.115, -0.13, 18)])
    w.detail("Trigger", "steel", [box((0.014, 0.04, 0.014), (0, -0.05, -0.04), 0.003)])
    w.detail("Bipod", "steel", [loft([((s * 0.06, 0.02, -0.56), 0.01, 0.01), ((s * 0.07, -0.06, -0.62), 0.009, 0.009)], 8)
                                for s in (-1, 1)])
    return w.export()


# ----------------------------------------------------------------------------------------
# Facas: cada visual é uma faca inteira diferente (não mais enfeites sobre a mesma lâmina).

def blade_loft(points, sides=4):
    """Lâmina: losango (fio dos dois lados) ao longo de uma linha que afina até a ponta."""
    return loft(points, sides, 1.0, 0.0)


def knife_classic():
    """Corte Omega: tantō de ponta angulada, cabo com sulcos e pomo."""
    w = Weapon("knife_classic")
    w.add("Grip", "grip", zloft([(0.12, 0.024, 0.026), (0.09, 0.028, 0.032), (0.05, 0.025, 0.029),
                                 (0.01, 0.029, 0.033), (-0.04, 0.026, 0.030), (-0.06, 0.024, 0.028)],
                                0.0, 0.0, 10, 2.6), (0, 0, 0.035))
    w.add("Guard", "metal", prism([(-0.022, -0.07), (0.022, -0.07), (0.030, -0.058), (-0.030, -0.058)],
                                  -0.055, 0.055, 0.006), (0, 0, -0.065))
    blade = [((0, 0.002, -0.07), 0.007, 0.020), ((0, 0.004, -0.15), 0.006, 0.026),
             ((0, 0.006, -0.30), 0.005, 0.026), ((0, 0.012, -0.355), 0.004, 0.018),
             ((0, 0.020, -0.40), 0.001, 0.004)]
    w.add("Blade", "blade", blade_loft(blade, 4), (0, 0, -0.08))
    w.detail("Wrap", "rubber", [zloft([(z, 0.030, 0.034), (z - 0.01, 0.030, 0.034)], 0, 0, 10, 2.6)
                                for z in (0.065, 0.03, -0.005)])
    w.detail("Pommel", "steel", [zloft([(0.118, 0.028, 0.030), (0.14, 0.022, 0.024), (0.15, 0.012, 0.014)],
                                       0, 0, 10, 2.0)])
    w.detail("Fuller", "melee_accent", [box((0.0154, 0.006, 0.16), (0, 0.008, -0.20), 0.002)])
    return w.export()


def knife_circuit():
    """Garra Neon: lâmina curva tipo garra, anel no pomo e fio que brilha."""
    w = Weapon("knife_circuit")
    w.add("Grip", "grip", zloft([(0.11, 0.022, 0.026), (0.06, 0.026, 0.031), (0.0, 0.024, 0.029),
                                 (-0.05, 0.026, 0.030)], 0.0, 0.0, 10, 3.0), (0, 0, 0.035))
    w.add("Guard", "metal", prism([(-0.03, -0.068), (0.03, -0.068), (0.026, -0.05), (-0.026, -0.05)],
                                  -0.04, 0.04, 0.006), (0, 0, -0.06))
    pts = []
    for n in range(9):
        t = n / 8.0
        z = -0.06 - 0.30 * t
        y = -0.012 - 0.09 * t * t
        hh = 0.026 * (1.0 - t) + 0.003
        hw = 0.0065 * (1.0 - t) + 0.0012
        pts.append(((0, y, z), hw, hh))
    w.add("Blade", "blade", blade_loft(pts, 4), (0, -0.03, -0.20))
    w.add("Ring", "melee_accent", torus((0.0, 0.0, 0.16), 0.032, 0.008, 16, 6), (0, 0, 0.16))
    edge = []
    for n in range(8):
        t = n / 8.0
        edge.append(((0, -0.012 - 0.09 * t * t + 0.023 * (1 - t), -0.07 - 0.28 * t), 0.008 * (1 - t) + 0.002, 0.004))
    w.detail("Edge", "melee_accent", [loft(edge, 4, 1.0)])
    w.detail("Pommel", "steel", [zloft([(0.10, 0.024, 0.028), (0.125, 0.012, 0.014)], 0, 0, 10, 2.0)])
    w.detail("Grooves", "rubber", [zloft([(z, 0.028, 0.032), (z - 0.008, 0.028, 0.032)], 0, 0, 10, 3.0)
                                   for z in (0.05, 0.02, -0.01, -0.04)])
    return w.export()


def knife_solstice():
    """Aurora: punhal de dois gumes, guarda em meia-lua e gema no pomo."""
    w = Weapon("knife_solstice")
    w.add("Grip", "grip", zloft([(0.12, 0.022, 0.024), (0.08, 0.026, 0.028), (0.03, 0.022, 0.024),
                                 (-0.02, 0.026, 0.028), (-0.055, 0.024, 0.026)], 0.0, 0.0, 12, 2.0), (0, 0, 0.035))
    crescent = []
    for n in range(9):
        t = n / 8.0
        x = -0.085 + 0.17 * t
        y = 0.03 * (1 - (2 * t - 1) ** 2) - 0.01
        crescent.append(((x, y, -0.066), 0.012, 0.010))
    w.add("Guard", "melee_accent", loft(crescent, 8, 2.0), (0, 0, -0.066))
    blade = [((0, 0, -0.072), 0.007, 0.028), ((0, 0, -0.13), 0.0065, 0.022), ((0, 0, -0.22), 0.006, 0.026),
             ((0, 0, -0.33), 0.004, 0.016), ((0, 0, -0.41), 0.0008, 0.002)]
    w.add("Blade", "blade", blade_loft(blade, 4), (0, 0, -0.08))
    w.detail("Gem", "melee_accent", [loft([((0, 0, 0.12), 0.002, 0.002), ((0, 0, 0.14), 0.018, 0.018),
                                           ((0, 0, 0.16), 0.002, 0.002)], 6, 2.0)])
    w.detail("Bands", "steel", [zloft([(z, 0.029, 0.031), (z - 0.008, 0.029, 0.031)], 0, 0, 12, 2.0)
                                for z in (0.10, 0.055, 0.01)])
    w.detail("Spine", "steel", [box((0.0132, 0.004, 0.14), (0, 0, -0.18), 0.0015)])
    return w.export()


def main():
    totals = {}
    for build in (rifle, smg, shotgun, sniper, heavy, knife_classic, knife_circuit, knife_solstice):
        totals[build.__name__] = build()
    print("WEAPON021_TOTALS", totals)


if __name__ == "__main__":
    main()
