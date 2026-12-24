"""Construye uno de los 4 circuitos nuevos en Blender y lo exporta como .glb (decorado propio por circuito).

Se ejecuta SIN abrir Blender (no toca tu sesión ni tus escenas abiertas):
  "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" -b --python assets-src/herramientas/crear_circuito.py -- bosque_de_abetos
  (ids: bosque_de_abetos, lago_helado, pueblo_navidad, cumbre_aurora). Colina Nevada se hace con crear_colina_nevada.py (no se toca).

Entrada : mobile/assets/game/tracks/<id>.json  (la MISMA línea central que usa la física)
Salida  : assets-src/<id>.blend  y  mobile/assets/game/models/<id>.glb
Coordenadas: el juego usa (x, y arriba, z) como Three.js. En Blender el punto (x, z) del juego es (x, -z) y la altura es Z.
Todo es low-poly con caras planas; los objetos se agrupan por material (pocas llamadas de dibujo).
"""
import bpy, bmesh, json, math, os, random, sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else os.getcwd()
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
TID = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "bosque_de_abetos"
TRACK = os.path.join(ROOT, "mobile", "assets", "game", "tracks", TID + ".json")
OUT_GLB = os.path.join(ROOT, "mobile", "assets", "game", "models", TID + ".glb")
OUT_BLEND = os.path.join(ROOT, "assets-src", TID + ".blend")

data = json.load(open(TRACK, encoding="utf-8"))
CL = data["centerline"]; N = len(CL)
HW, WALL = data["half_width"], data["wall"]
GATES = data["checkpoints"]
rng = random.Random({"bosque_de_abetos": 11, "lago_helado": 22, "pueblo_navidad": 33, "cumbre_aurora": 44}[TID])
ICE = data.get("ice", [])
LENGTH = data["length"]

# Parámetros de decorado por circuito (cuántas casas/árboles/etc. y a qué distancia de la pista)
CFG = {
  "bosque_de_abetos": dict(houses=3, house_d=(30, 80), trees=330, tree_d=(2.5, 70), tree_gap=6.0, gifts=0, hills=10, mount=14, mr=(520, 650), mh=(90, 150),
      palette={"Suelo_Nieve": "#E6D5C8", "Pista_Hielo": "#B2D9F2", "Nieve_Blanda": "#F6E8DC", "Nieve": "#FFF4EA", "Abeto": "#1B5A3C", "Montana": "#8D7F9C"}),
  "lago_helado": dict(houses=0, house_d=(30, 80), trees=70, tree_d=(40, 110), tree_gap=14.0, gifts=0, hills=6, mount=16, mr=(600, 720), mh=(110, 190),
      palette={"Suelo_Nieve": "#D2E0F6", "Pista_Hielo": "#76B2E4", "Nieve_Blanda": "#EDF1FF", "Nieve": "#F6F8FF", "Montana": "#8A7FC2"}),
  "pueblo_navidad": dict(houses=34, house_d=(14, 46), trees=60, tree_d=(30, 90), tree_gap=12.0, gifts=0, hills=6, mount=12, mr=(520, 650), mh=(90, 150),
      palette={"Suelo_Nieve": "#CFDBF0", "Pista_Hielo": "#8EC4EA", "Montana": "#6F83B0"}),
  "cumbre_aurora": dict(houses=0, house_d=(30, 80), trees=40, tree_d=(30, 70), tree_gap=14.0, gifts=0, hills=0, mount=22, mr=(430, 560), mh=(120, 230),
      palette={"Suelo_Nieve": "#D2E2EF", "Pista_Hielo": "#79A5C9", "Nieve_Blanda": "#EAF2F9", "Montana": "#5E7191"}),
}[TID]

# ------------------------------------------------------------------ materiales
def lin(c):  # sRGB (0..1) -> lineal
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

def hexcol(h):
    h = h.lstrip("#"); return tuple(lin(int(h[i:i + 2], 16) / 255) for i in (0, 2, 4)) + (1.0,)

MATS = {}
def mat(name, hexc, emit=False):
    if name in MATS: return MATS[name]
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = hexcol(hexc)
    b.inputs["Roughness"].default_value = 0.9
    if emit:
        b.inputs["Emission Color"].default_value = hexcol(hexc); b.inputs["Emission Strength"].default_value = 1.0
    m.use_backface_culling = True
    MATS[name] = m; return m

PALETTE = {
    "Suelo_Nieve": "#D9E8F2", "Pista_Hielo": "#8CCBEA", "Nieve_Blanda": "#F3F8FC", "Nieve": "#FFFFFF",
    "Borde_Rojo": "#D8283A", "Borde_Blanco": "#FFFFFF", "Raya": "#F4FAFF", "Meta_Negro": "#1B1F2A",
    "Abeto": "#1F6B45", "Tronco": "#5B3A24", "Casa_Roja": "#B83A3A", "Casa_Crema": "#E8D5A8",
    "Techo": "#F2F7FB", "Montana": "#7F95AD", "Dorado": "#E8B923",
}
PALETTE.update(CFG["palette"]); PALETTE.update({"Roca": "#6E7A92", "Tronco_Caido": "#6A4630", "Hielo_Claro": "#D6F1FF", "Grieta": "#5F86B8", "Poste_Negro": "#2B2F3A"})
EMIT = {"Luz_Amarilla": "#FFD54A", "Luz_Roja": "#FF4A4A", "Luz_Verde": "#4AE08A", "Ventana": "#FFD27A", "Farola": "#FFE8A0",
        "Aurora_Verde": "#3DFFA8", "Aurora_Violeta": "#9B5CFF"}

# ------------------------------------------------------------------ geometría por material
BMS = {}
def bm_of(name):
    if name not in BMS:
        BMS[name] = bmesh.new()
    return BMS[name]

def P(x, z, h=0.0):            # punto del juego (x, z, altura) -> Blender
    return Vector((x, -z, h))

def add_poly(name, pts, up=None, out_from=None):
    """Cara con la normal hacia `up` (vector) o alejándose de `out_from` (punto)."""
    bm = bm_of(name)
    n = Vector((0, 0, 0))
    for i in range(len(pts)):
        a, b = pts[i], pts[(i + 1) % len(pts)]
        n += Vector(((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y)))
    if up is not None: ref = up
    else:
        c = sum(pts, Vector()) / len(pts); ref = c - out_from
    if n.dot(ref) < 0: pts = pts[::-1]
    try:
        bm.faces.new([bm.verts.new(p) for p in pts])
    except ValueError:
        pass

def add_cone(name, base, radius1, radius2, depth, seg=8, rot=0.0, caps=False):
    bm = bm_of(name)
    m = Matrix.Translation(base + Vector((0, 0, depth / 2))) @ Matrix.Rotation(rot, 4, "Z")
    bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=seg, radius1=radius1, radius2=radius2, depth=depth, matrix=m)

def add_box(name, center, size, rot=0.0):
    bm = bm_of(name)
    m = Matrix.Translation(center) @ Matrix.Rotation(rot, 4, "Z") @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)

def add_sphere(name, center, r, seg=6, ring=4):
    bm = bm_of(name)
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=ring, radius=r, matrix=Matrix.Translation(center))

def tangent(i):
    a, b = CL[(i - 1) % N], CL[(i + 1) % N]
    d = math.hypot(b[0] - a[0], b[1] - a[1]); return (b[0] - a[0]) / d, (b[1] - a[1]) / d

def at(i, off, h=0.0):
    """Punto a `off` metros del centro (izq. +) del punto i de la línea central."""
    tx, tz = tangent(i); nx, nz = -tz, tx
    return P(CL[i][0] + nx * off, CL[i][1] + nz * off, h)

UP = Vector((0, 0, 1))

# ------------------------------------------------------------------ suelo
G = 1500
add_poly("Suelo_Nieve", [Vector((-G + 100, -G, -0.12)), Vector((G + 100, -G, -0.12)), Vector((G + 100, G, -0.12)), Vector((-G + 100, G, -0.12))], up=UP)

# ------------------------------------------------------------------ pista, nieve blanda, rayas y bordes
def ribbon(name, off0, off1, h, idx=range(N), step=1):
    ids = list(idx)
    for k in range(0, len(ids), step):
        i, j = ids[k], ids[(k + step) % len(ids)] if k + step < len(ids) else ids[0]
        add_poly(name, [at(i, off0, h), at(j, off0, h), at(j, off1, h), at(i, off1, h)], up=UP)

ribbon("Pista_Hielo", -HW, HW, 0.0)
ribbon("Nieve_Blanda", HW, WALL - 0.9, 0.005); ribbon("Nieve_Blanda", -(WALL - 0.9), -HW, 0.005)
# bordes de la pista: bloques rojos y blancos alternados (como bastones de caramelo)
for i in range(0, N, 2):
    j = (i + 2) % N
    nm = "Borde_Rojo" if (i // 2) % 2 == 0 else "Borde_Blanco"
    for sgn in (1, -1):
        add_poly(nm, [at(i, sgn * HW, 0.02), at(j, sgn * HW, 0.02), at(j, sgn * (HW + 0.9), 0.02), at(i, sgn * (HW + 0.9), 0.02)], up=UP)
# rayas discontinuas del centro (dan sensación de velocidad)
for i in range(0, N, 6):
    j = (i + 2) % N
    add_poly("Raya", [at(i, -0.25, 0.025), at(j, -0.25, 0.025), at(j, 0.25, 0.025), at(i, 0.25, 0.025)], up=UP)

# montículos de nieve en los bordes (el "muro" físico está en WALL - 1.1)
prof = [(WALL - 1.5, 0.0), (WALL - 0.8, 0.75), (WALL, 1.35), (WALL + 0.9, 0.75), (WALL + 1.8, 0.0)]
for sgn in (1, -1):
    for i in range(0, N, 2):
        j = (i + 2) % N
        for k in range(len(prof) - 1):
            (o0, h0), (o1, h1) = prof[k], prof[k + 1]
            add_poly("Nieve", [at(i, sgn * o0, h0), at(j, sgn * o0, h0), at(j, sgn * o1, h1), at(i, sgn * o1, h1)], up=UP)

# ------------------------------------------------------------------ postes con luces y banderas de checkpoint
LUCES = ["Luz_Amarilla", "Luz_Roja", "Luz_Verde"]
for k, i in enumerate(range(0, N, 8)):
    for sgn in (1, -1):
        base = at(i, sgn * (WALL + 0.1), 1.2)
        add_cone("Borde_Rojo", base, 0.12, 0.12, 2.4, seg=5)
        add_sphere(LUCES[(k + (0 if sgn > 0 else 1)) % 3], base + Vector((0, 0, 2.55)), 0.28)
for g in GATES[1:]:
    i = g["index"]
    for sgn in (1, -1):
        base = at(i, sgn * (WALL + 0.1), 1.2)
        add_cone("Borde_Blanco", base, 0.15, 0.15, 5.2, seg=5)
        c = base + Vector((0, 0, 4.6))
        add_box("Luz_Verde", c, (0.12, 2.6, 1.3), rot=0)   # bandera (se orienta abajo)
# ------------------------------------------------------------------ meta: arco y línea a cuadros
gi = GATES[0]["index"]; tx, tz = tangent(gi)
yaw = math.atan2(-tz, tx) * 0 + math.atan2(tz, tx) * -1   # giro en Blender (Y invertida)
for sgn in (1, -1):
    add_cone("Borde_Rojo", at(gi, sgn * (HW + 1.6), 0.0), 0.35, 0.35, 7.2, seg=6)
c_top = at(gi, 0, 6.7)
add_box("Borde_Rojo", c_top, (0.6, 2 * (HW + 1.6) + 0.8, 1.5), rot=yaw)
for side in (1, -1):
    for ci in range(14):
        for ri in range(2):
            off = -(HW + 1.2) + (ci + 0.5) * (2 * (HW + 1.2) / 14)
            nm = "Borde_Blanco" if (ci + ri) % 2 == 0 else "Meta_Negro"
            ctr = at(gi, off, 6.7 + (ri - 0.5) * 0.7) + Vector((tx, -tz, 0)) * (0.33 * side)
            add_box(nm, ctr, (0.08, (2 * (HW + 1.2) / 14), 0.7), rot=yaw)
for ci in range(10):
    for ri in range(2):
        a = -HW + ci * (2 * HW / 10); b = a + 2 * HW / 10
        s0 = ri * 1.5 - 1.5
        nm = "Borde_Blanco" if (ci + ri) % 2 == 0 else "Meta_Negro"
        def q(off, s): return P(CL[gi][0] + (-tz) * off + tx * s, CL[gi][1] + tx * off + tz * s, 0.035)
        add_poly(nm, [q(a, s0), q(b, s0), q(b, s0 + 1.5), q(a, s0 + 1.5)], up=UP)

# ------------------------------------------------------------------ utilidades de colocación
def dist_track(x, z):
    return min(math.hypot(x - c[0], z - c[1]) for c in CL)

xs = [c[0] for c in CL]; zs = [c[1] for c in CL]
CX, CZ = (min(xs) + max(xs)) / 2, (min(zs) + max(zs)) / 2

def nearest_idx(x, z):
    return min(range(N), key=lambda i: math.hypot(x - CL[i][0], z - CL[i][1]))

# ------------------------------------------------------------------ casas
houses = []
tries = 0
while len(houses) < CFG["houses"] and tries < 6000:
    tries += 1
    x = rng.uniform(min(xs) - 120, max(xs) + 120); z = rng.uniform(min(zs) - 120, max(zs) + 120)
    d = dist_track(x, z)
    if not (WALL + CFG["house_d"][0] < d < WALL + CFG["house_d"][1]): continue
    if any(math.hypot(x - hx, z - hz) < (22 if TID == "pueblo_navidad" else 38) for hx, hz in houses): continue
    houses.append((x, z))
for hx, hz in houses:
    i = nearest_idx(hx, hz); face = math.atan2(-(CL[i][1] - hz), CL[i][0] - hx)  # hacia la pista (Blender)
    w, d, h = rng.uniform(7, 10), rng.uniform(6, 8), rng.uniform(4.2, 5.5)
    wall = "Casa_Roja" if rng.random() < 0.5 else "Casa_Crema"
    base = P(hx, hz, 0)
    R = Matrix.Rotation(face, 4, "Z")
    # paredes (la fachada con ventanas mira al eje +X local)
    add_box(wall, base + Vector((0, 0, h / 2)), (w, d, h), rot=face)
    # techo a dos aguas (prisma) con nieve
    def L(x_, y_, z_): return base + (R @ Vector((x_, y_, z_)))
    ov = 0.9; rh = 3.0
    A, B, C, D = L(-w / 2 - ov, -d / 2 - ov, h), L(w / 2 + ov, -d / 2 - ov, h), L(w / 2 + ov, d / 2 + ov, h), L(-w / 2 - ov, d / 2 + ov, h)
    E, F = L(0, -d / 2 - ov, h + rh), L(0, d / 2 + ov, h + rh)
    ctr = L(0, 0, h + rh / 2)
    add_poly("Techo", [A, E, F, D], out_from=ctr); add_poly("Techo", [B, C, F, E], out_from=ctr)
    add_poly("Techo", [A, B, E], out_from=ctr); add_poly("Techo", [D, F, C], out_from=ctr)
    add_poly("Techo", [A, D, C, B], out_from=ctr + Vector((0, 0, 20)))
    add_box("Casa_Crema" if wall == "Casa_Roja" else "Casa_Roja", L(-w / 4, d / 4, h + rh + 0.3), (0.9, 0.9, 2.2), rot=face)  # chimenea
    # ventanas y puerta en la fachada que mira a la pista (+X local)
    for wy in (-d / 4, d / 4):
        add_box("Ventana", L(w / 2 + 0.03, wy, h * 0.58), (0.06, 1.3, 1.3), rot=face)
    add_box("Tronco", L(w / 2 + 0.03, 0, 1.1), (0.08, 1.2, 2.2), rot=face)
    # arbolito con luces junto a la casa
    add_cone("Abeto", L(w / 2 + 3, d / 2 + 1.5, 0), 1.5, 0.05, 4.2, seg=7)
    add_sphere("Luz_Roja", L(w / 2 + 3, d / 2 + 1.5, 4.3), 0.3)

# ------------------------------------------------------------------ abetos
trees = []
tries = 0
while len(trees) < CFG["trees"] and tries < 40000:
    tries += 1
    x = rng.uniform(min(xs) - 150, max(xs) + 150); z = rng.uniform(min(zs) - 150, max(zs) + 150)
    d = dist_track(x, z)
    if not (WALL + CFG["tree_d"][0] < d < WALL + CFG["tree_d"][1]): continue
    if any(math.hypot(x - hx, z - hz) < 14 for hx, hz in houses): continue
    if any(math.hypot(x - tx_, z - tz_) < CFG["tree_gap"] for tx_, tz_ in trees): continue
    trees.append((x, z))
for k, (x, z) in enumerate(trees):
    s = rng.uniform(0.8, 1.7); base = P(x, z, 0)
    add_cone("Tronco", base, 0.35 * s, 0.3 * s, 1.5 * s, seg=6)
    for L_, (r, hh, y0) in enumerate([(2.6, 2.6, 1.2), (2.0, 2.4, 2.9), (1.35, 2.2, 4.5)]):
        add_cone("Abeto", base + Vector((0, 0, y0 * s)), r * s, 0.05, hh * s, seg=8, rot=rng.uniform(0, 1))
    if k % 5 == 0:                      # luces de Navidad en algunos abetos
        add_sphere(LUCES[k % 3], base + Vector((0.9 * s, 0.4 * s, 2.4 * s)), 0.22)
        add_sphere(LUCES[(k + 1) % 3], base + Vector((-0.5 * s, 0.8 * s, 3.6 * s)), 0.22)
    add_cone("Nieve", base + Vector((0, 0, 6.15 * s)), 0.55 * s, 0.05, 0.9 * s, seg=8)   # punta nevada

# ------------------------------------------------------------------ regalos gigantes
gifts = []
tries = 0
while len(gifts) < CFG["gifts"] and tries < 8000:
    tries += 1
    x = rng.uniform(min(xs) - 60, max(xs) + 60); z = rng.uniform(min(zs) - 60, max(zs) + 60)
    d = dist_track(x, z)
    if not (WALL + 5 < d < WALL + 16): continue
    if any(math.hypot(x - hx, z - hz) < 22 for hx, hz in gifts + houses): continue
    gifts.append((x, z))
for k, (x, z) in enumerate(gifts):
    s = rng.uniform(2.6, 4.2); r = rng.uniform(0, 3.14)
    nm = "Borde_Rojo" if k % 2 == 0 else "Abeto"
    add_box(nm, P(x, z, s / 2), (s, s, s), rot=r)
    add_box("Dorado", P(x, z, s / 2), (s * 1.02, s * 0.22, s * 1.02), rot=r)
    add_box("Dorado", P(x, z, s / 2), (s * 0.22, s * 1.02, s * 1.02), rot=r)
    add_box("Dorado", P(x, z, s + 0.3), (s * 0.55, s * 0.28, 0.6), rot=r + 0.6)

# ------------------------------------------------------------------ colinas suaves (montículos grandes y bajos)
hills = []
tries = 0
while len(hills) < CFG["hills"] and tries < 8000:
    tries += 1
    x = rng.uniform(min(xs) - 220, max(xs) + 220); z = rng.uniform(min(zs) - 220, max(zs) + 220)
    r = rng.uniform(35, 70); d = dist_track(x, z)
    if d < WALL + r * 0.9 + 8: continue
    if any(math.hypot(x - hx, z - hz) < (r + hr) * 0.8 for hx, hz, hr in hills): continue
    hills.append((x, z, r))
for x, z, r in hills:
    bm = bm_of("Nieve")
    m = Matrix.Translation(P(x, z, -r * 0.1)) @ Matrix.Diagonal((r, r, r * 0.33, 1.0))
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0, matrix=m)

# ------------------------------------------------------------------ montañas lejanas
for k in range(CFG["mount"]):
    a = (k / CFG["mount"]) * math.tau + rng.uniform(-0.1, 0.1)
    R = rng.uniform(*CFG["mr"])
    x, z = CX + math.cos(a) * R, CZ + math.sin(a) * R
    r = rng.uniform(CFG["mh"][0] * 1.1, CFG["mh"][1] * 0.95); hgt = rng.uniform(*CFG["mh"])
    base = P(x, z, -1)
    bm = bm_of("Montana")
    ret = bmesh.ops.create_cone(bm, cap_ends=False, segments=7, radius1=r, radius2=0.0, depth=hgt, matrix=Matrix.Translation(base + Vector((0, 0, hgt / 2))) @ Matrix.Rotation(rng.uniform(0, 3), 4, "Z"))
    for v in ret["verts"]:
        if v.co.z - base.z < hgt * 0.9:
            v.co.x += rng.uniform(-r * 0.08, r * 0.08); v.co.y += rng.uniform(-r * 0.08, r * 0.08)
    add_cone("Nieve", base + Vector((0, 0, hgt * 0.62)), r * 0.40, 0.0, hgt * 0.38 + 0.4, seg=7, rot=0)

# ------------------------------------------------------------------ decorado propio de cada circuito
def idx_of(s_m):
    return int(max(0, min(N - 1, s_m / LENGTH * N)))

def rock(x, z, s, name="Roca"):
    bm = bm_of(name)
    m = Matrix.Translation(P(x, z, s * 0.25)) @ Matrix.Rotation(rng.uniform(0, 6), 4, "Z") @ Matrix.Diagonal((s * rng.uniform(0.9, 1.4), s * rng.uniform(0.8, 1.2), s * 0.75, 1.0))
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0, matrix=m)

# parches de hielo VISIBLES sobre la pista (donde la física resbala más): Lago Helado y Cumbre
for z_ in ICE:
    i0, i1 = idx_of(z_["from"]), idx_of(z_["to"])
    for i in range(i0, i1):
        j = i + 1
        add_poly("Hielo_Claro", [at(i, -HW, 0.03), at(j, -HW, 0.03), at(j, HW, 0.03), at(i, HW, 0.03)], up=UP)
    for i in range(i0, i1, 6):      # copitos de escarcha en las orillas del parche, para verlo de lejos
        add_poly("Raya", [at(i, -HW + 0.4, 0.04), at(i + 2, -HW + 0.4, 0.04), at(i + 2, -HW + 1.6, 0.04), at(i, -HW + 1.6, 0.04)], up=UP)

if TID == "bosque_de_abetos":
    # guirnaldas de luces cálidas sobre la pista (arcos de bolitas entre dos postes) y troncos caídos en las orillas
    for k, i in enumerate(range(10, N - 6, 26)):
        a, b = at(i, -(WALL - 0.9), 0.0), at(i, WALL - 0.9, 0.0)
        for sgn in (1, -1):
            add_cone("Tronco", at(i, sgn * (WALL - 0.9), 0.0), 0.2, 0.2, 7.0, seg=5)
        for t in range(1, 12):
            f = t / 12; sag = 1.6 * math.sin(math.pi * f)
            p = a.lerp(b, f); p.z = 6.6 - sag
            add_sphere(LUCES[(k + t) % 3] if t % 3 == 0 else "Luz_Amarilla", p, 0.2, seg=4, ring=3)
    for k, i in enumerate(range(5, N, 19)):
        sgn = 1 if k % 2 == 0 else -1
        a = at(i, sgn * (WALL + 1.0), 0.5); b = at(i + 3, sgn * (WALL + 2.4), 0.5)
        bm = bm_of("Tronco_Caido"); d = b - a
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=6, radius1=0.55, radius2=0.5, depth=d.length * 1.6,
                              matrix=Matrix.Translation((a + b) / 2) @ Vector((0, 0, 1)).rotation_difference(d + Vector((0, 0, 0.02))).to_matrix().to_4x4())

if TID in ("lago_helado", "cumbre_aurora"):
    n_r = 70 if TID == "lago_helado" else 90
    for k in range(n_r):
        i = rng.randrange(N); sgn = rng.choice((-1, 1)); p = at(i, sgn * (WALL + rng.uniform(2.5, 16)), 0)
        rock(p.x, -p.y, rng.uniform(1.2, 3.8) if TID == "lago_helado" else rng.uniform(1.5, 5.0))

if TID == "lago_helado":
    # grietas decorativas en el hielo del lago (cintas finas y oscuras cerca de la pista)
    for k in range(34):
        i = rng.randrange(N); sgn = rng.choice((-1, 1)); off = sgn * rng.uniform(WALL + 6, WALL + 60)
        p = at(i, off, 0.01); ang = rng.uniform(0, math.tau); pts = [p]
        for _ in range(4):
            ang += rng.uniform(-0.8, 0.8); q = pts[-1] + Vector((math.cos(ang), math.sin(ang), 0)) * rng.uniform(6, 14); pts.append(q)
        for a_, b_ in zip(pts, pts[1:]):
            d = (b_ - a_).normalized(); nrm = Vector((-d.y, d.x, 0)) * 0.22
            add_poly("Grieta", [a_ - nrm, b_ - nrm, b_ + nrm, a_ + nrm], up=UP)

if TID == "pueblo_navidad":
    # farolas a lo largo de la pista y regalos gigantes como barreras junto a los bordes
    for k, i in enumerate(range(4, N, 14)):
        sgn = 1 if k % 2 == 0 else -1
        base = at(i, sgn * (WALL + 1.4), 0.0)
        add_cone("Poste_Negro", base, 0.14, 0.14, 4.6, seg=5)
        add_sphere("Farola", base + Vector((0, 0, 4.8)), 0.45, seg=6, ring=4)
    for k, i in enumerate(range(9, N, 22)):
        sgn = 1 if k % 2 == 0 else -1
        c = at(i, sgn * (WALL + 3.2), 0.0); s_ = rng.uniform(3.0, 4.4); r = rng.uniform(0, 3.14)
        nm = ("Borde_Rojo", "Abeto", "Casa_Crema")[k % 3]
        add_box(nm, c + Vector((0, 0, s_ / 2)), (s_, s_, s_), rot=r)
        add_box("Dorado", c + Vector((0, 0, s_ / 2)), (s_ * 1.02, s_ * 0.22, s_ * 1.02), rot=r)
        add_box("Dorado", c + Vector((0, 0, s_ / 2)), (s_ * 0.22, s_ * 1.02, s_ * 1.02), rot=r)
        add_box("Dorado", c + Vector((0, 0, s_ + 0.3)), (s_ * 0.55, s_ * 0.28, 0.6), rot=r + 0.6)

if TID == "cumbre_aurora":
    # picos cercanos y altos que cierran el valle, y la AURORA: cortinas luminosas en el cielo
    for k in range(10):
        i = rng.randrange(N); sgn = rng.choice((-1, 1)); p = at(i, sgn * (WALL + rng.uniform(40, 110)), -1)
        r_ = rng.uniform(28, 55); h_ = rng.uniform(50, 105)
        bm = bm_of("Montana")
        bmesh.ops.create_cone(bm, cap_ends=False, segments=6, radius1=r_, radius2=0.0, depth=h_, matrix=Matrix.Translation(p + Vector((0, 0, h_ / 2))) @ Matrix.Rotation(rng.uniform(0, 3), 4, "Z"))
        add_cone("Nieve", p + Vector((0, 0, h_ * 0.6)), r_ * 0.42, 0.0, h_ * 0.4 + 0.3, seg=6)
    for c_i, (mat_n, a0, span, rad, h0) in enumerate([("Aurora_Verde", 0.2, 2.2, 520, 230), ("Aurora_Violeta", 0.9, 2.0, 560, 270), ("Aurora_Verde", 1.8, 1.8, 600, 250)]):
        segs = 26
        for sgi in range(segs):
            t0 = a0 + span * sgi / segs; t1 = a0 + span * (sgi + 1) / segs
            w0 = 55 + 25 * math.sin(sgi * 0.7 + c_i); hh0 = h0 + 40 * math.sin(sgi * 0.5 + c_i * 2)
            hh1 = h0 + 40 * math.sin((sgi + 1) * 0.5 + c_i * 2)
            def v(t, hz): return Vector((CX + math.cos(t) * rad, -(CZ + math.sin(t) * rad), hz))
            add_poly(mat_n, [v(t0, hh0), v(t1, hh1), v(t1, hh1 + w0), v(t0, hh0 + w0)], up=UP)

# ------------------------------------------------------------------ crear objetos
bpy.ops.wm.read_factory_settings(use_empty=True)
for m in list(bpy.data.materials): bpy.data.materials.remove(m)
MATS.clear()
for k, v in PALETTE.items(): mat(k, v)
for k, v in EMIT.items(): mat(k, v, emit=True)
sc = bpy.context.scene
total = 0
for name, bm in BMS.items():
    bm.normal_update()
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob)
    me.materials.append(mat(name, PALETTE.get(name, EMIT.get(name, "#FF00FF"))))
    me.update()
    tris = sum(len(p.vertices) - 2 for p in me.polygons); total += tris
    print(f"  {name:14s} {tris:6d} triangulos")
print("TOTAL triangulos:", total, " objetos:", len(BMS), " materiales:", len(MATS))
bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format="GLB", export_apply=True, export_cameras=False, export_lights=False, export_yup=True)
print("GLB:", OUT_GLB, os.path.getsize(OUT_GLB) // 1024, "KB")
