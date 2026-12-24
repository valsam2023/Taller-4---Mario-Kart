"""Crea los 6 competidores de Nieve Veloz a partir del trineo base (assets-src/trineo_base.blend).

Cada competidor = MISMO trineo + piloto con otros colores + un accesorio grande que cambia la silueta
vista DESDE ATRÁS (que es como se ve en el juego). Los colores quedan dentro del .glb.

Se ejecuta sin abrir tu Blender:
  "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" -b --python assets-src/herramientas/crear_competidores.py
Salida: mobile/assets/game/models/trineo_<id>.glb  y  assets-src/competidores/*.blend (uno por piloto)
        docs/capturas-fase6/competidores_*.png (vistas por detrás, para revisar la silueta)
"""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else os.getcwd()
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(ROOT, "assets-src", "trineo_base.blend")
OUT = os.path.join(ROOT, "mobile", "assets", "game", "models")
OUTB = os.path.join(ROOT, "assets-src", "competidores")
SHOTS = os.path.join(ROOT, "docs", "capturas-fase6")
for d in (OUT, OUTB, SHOTS): os.makedirs(d, exist_ok=True)

# id: (carrocería, detalles, traje, accesorio)
PILOTS = {
    "luna":     ("#7FD4F5", "#FFFFFF", "#1F3A7A", "gorro"),
    "pino":     ("#1F6B3A", "#E8B923", "#7A1F2B", "elfo"),
    "chispa":   ("#D8283A", "#FFFFFF", "#1F6B3A", "astas"),
    "bruma":    ("#6B4FBB", "#C9D1D9", "#2B2F4A", "capucha"),
    "turron":   ("#6F4A2F", "#F3E3C3", "#1F6F78", "orejeras"),
    "estrella": ("#F7C531", "#16264A", "#B3242F", "corona"),
}
HEAD = Vector((0.0, 0.44, 1.0))   # centro de la cabeza del piloto en el modelo base (Blender: frente = -Y, atrás = +Y)

def lin(c): return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
def rgb(h):
    h = h.lstrip("#"); return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))

def set_color(m, hexc):
    r, g, b = rgb(hexc)
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (lin(r), lin(g), lin(b), 1.0)
    m.diffuse_color = (lin(r), lin(g), lin(b), 1.0)

def get_mat(name, hexc=None):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name); m.use_nodes = True
        bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Roughness"].default_value = 0.9
        m.use_backface_culling = True
    if hexc: set_color(m, hexc)
    return m

# ---------------------------------------------------------------- formas simples
def bar(bm, p0, p1, r0, r1=None, seg=5):
    """Cilindro/cono entre dos puntos."""
    p0, p1 = Vector(p0), Vector(p1); d = p1 - p0; L = d.length
    rot = Vector((0, 0, 1)).rotation_difference(d).to_matrix().to_4x4()
    m = Matrix.Translation((p0 + p1) / 2) @ rot
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r0, radius2=r0 if r1 is None else r1, depth=L, matrix=m)

def sphere(bm, c, r, seg=7, ring=5):
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=ring, radius=r, matrix=Matrix.Translation(c))

def box(bm, c, size, rot=(0, 0, 0)):
    m = Matrix.Translation(c) @ Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X") @ Matrix.Diagonal((*size, 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)

def star(bm, c, R, r, thick):
    """Estrella de 5 puntas en el plano x-z (se ve de frente desde atrás), con grosor en y."""
    pts = []
    for k in range(10):
        a = math.pi / 2 + k * math.pi / 5; rr = R if k % 2 == 0 else r
        pts.append((c.x + math.cos(a) * rr, c.z + math.sin(a) * rr))
    f = [bm.verts.new((x, c.y - thick / 2, z)) for x, z in pts]
    b = [bm.verts.new((x, c.y + thick / 2, z)) for x, z in pts]
    cf = bm.verts.new((c.x, c.y - thick / 2, c.z)); cb = bm.verts.new((c.x, c.y + thick / 2, c.z))
    for k in range(10):
        j = (k + 1) % 10
        bm.faces.new([cf, f[j], f[k]]); bm.faces.new([cb, b[k], b[j]])     # tapas (frente y atrás)
        bm.faces.new([f[k], f[j], b[j], b[k]])                              # borde
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])

# ---------------------------------------------------------------- accesorios (material, bmesh)
def accessory(kind):
    parts = {}
    def bmf(m):
        if m not in parts: parts[m] = bmesh.new()
        return parts[m]
    h = HEAD
    if kind == "gorro":                       # Luna: gorro clásico con pompón (el del modelo base). Añade bufanda larga al viento.
        bm = bmf("Detalles")
        bar(bm, (0.0, h.y + 0.14, 0.78), (0.10, h.y + 0.55, 0.70), 0.065, 0.04)
        bar(bm, (0.0, h.y + 0.14, 0.78), (-0.10, h.y + 0.50, 0.66), 0.06, 0.04)
    elif kind == "elfo":                      # Don Pino: sombrero de elfo MUY alto y puntiagudo, con campanita dorada
        bar(bmf("Piloto"), (0, h.y, 1.12), (0, h.y + 0.05, 2.25), 0.27, 0.03, seg=8)
        bar(bmf("Detalles"), (0, h.y, 1.16), (0, h.y, 1.24), 0.31, 0.31, seg=8)          # ala del sombrero
        sphere(bmf("Detalles"), Vector((0, h.y + 0.05, 2.28)), 0.1)
    elif kind == "astas":                     # Chispa: astas de reno, anchas
        bm = bmf("Detalles")
        for sx in (1, -1):
            bar(bm, (sx * 0.16, h.y, 1.38), (sx * 0.40, h.y, 1.88), 0.04, 0.03)
            bar(bm, (sx * 0.27, h.y, 1.60), (sx * 0.12, h.y, 1.98), 0.03, 0.02)
            bar(bm, (sx * 0.36, h.y, 1.77), (sx * 0.62, h.y, 1.97), 0.03, 0.02)
        sphere(bmf("Piloto"), Vector((0, h.y - 0.12, 1.86)), 0.0001)   # (sin efecto; mantiene el material en el archivo)
    elif kind == "capucha":                   # Bruma: gran capucha redonda detrás de la cabeza + borde plateado
        bar(bmf("Piloto"), (0, h.y + 0.22, 1.30), (0, h.y + 0.30, 1.30), 0.46, 0.46, seg=12)
        bar(bmf("Detalles"), (0, h.y + 0.14, 1.30), (0, h.y + 0.20, 1.30), 0.53, 0.53, seg=12)   # borde plateado (detrás de la capucha)
    elif kind == "orejeras":                  # Turrón: orejeras enormes + gorro peludo redondo
        bm = bmf("Detalles")
        sphere(bm, Vector((0, h.y, 1.40)), 0.30, seg=8, ring=5)
        for sx in (1, -1):
            sphere(bm, Vector((sx * 0.30, h.y, 1.02)), 0.17, seg=7, ring=5)
            bar(bmf("Piloto"), (sx * 0.20, h.y, 1.30), (sx * 0.30, h.y, 1.10), 0.04, 0.04)
        bar(bmf("Piloto"), (-0.33, h.y, 1.14), (0.33, h.y, 1.14), 0.05, 0.05)
    elif kind == "corona":                    # Estrella: corona dorada con puntas y una estrella grande encima
        bm = bmf("Dorado")
        bar(bm, (0, h.y, 1.13), (0, h.y, 1.30), 0.25, 0.25, seg=10)
        for k in range(6):
            a = k * math.tau / 6
            bar(bm, (math.cos(a) * 0.22, h.y + math.sin(a) * 0.22, 1.30), (math.cos(a) * 0.22, h.y + math.sin(a) * 0.22, 1.58), 0.07, 0.0, seg=4)
        star(bm, Vector((0, h.y, 2.02)), 0.34, 0.14, 0.07)
        bar(bm, (0, h.y, 1.55), (0, h.y, 1.72), 0.04, 0.04)
    return parts

def tris(o): return sum(len(p.vertices) - 2 for p in o.data.polygons)

# ---------------------------------------------------------------- por piloto
CAMERA = None
def render_view(path, pid):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"; sc.display.shading.color_type = "MATERIAL"
    sc.render.resolution_x, sc.render.resolution_y = 520, 520
    sc.render.film_transparent = False
    sc.world = bpy.data.worlds.new("w") if sc.world is None else sc.world
    sc.world.color = (0.80, 0.90, 0.97)
    cam = sc.camera
    cam.location = (0.0, 5.2, 1.45); cam.rotation_euler = (math.radians(86), 0, math.radians(180))
    cam.data.lens = 55
    sc.render.filepath = path; bpy.ops.render.render(write_still=True)

def main():
    for pid, (body, det, suit, kind) in PILOTS.items():
        bpy.ops.wm.open_mainfile(filepath=SRC)
        sc = bpy.context.scene
        for n in ("Suelo_nieve", "Sol"):
            if n in bpy.data.objects: bpy.data.objects[n].hide_render = True
        if "Piloto_Accesorios" not in bpy.data.objects: raise SystemExit("falta el modelo base")
        # colores del piloto
        set_color(bpy.data.materials["Carroceria"], body)
        set_color(bpy.data.materials["Detalles"], det)
        set_color(bpy.data.materials["Piloto"], suit)
        get_mat("Dorado", "#E8B923")
        # accesorio nuevo, dentro del grupo Piloto
        parts = accessory(kind); new = []
        for matname, bm in parts.items():
            me = bpy.data.meshes.new(f"Piloto_{kind}_{matname}"); bm.to_mesh(me); bm.free()
            me.materials.append(get_mat(matname))
            ob = bpy.data.objects.new(f"Piloto_{kind}_{matname}", me); ob.parent = bpy.data.objects["Piloto"]
            sc.collection.objects.link(ob); new.append(ob)
        for ob in new:
            for p in ob.data.polygons: p.use_smooth = False
        # cámara para la revisión
        if sc.camera is None:
            cd = bpy.data.cameras.new("cam"); co = bpy.data.objects.new("cam", cd); sc.collection.objects.link(co); sc.camera = co
        render_view(os.path.join(SHOTS, f"competidor_{pid}_atras.png"), pid)
        # exportar: solo Trineo + Piloto (+ accesorios)
        keep = [o for o in bpy.data.objects if o.type in ("MESH", "EMPTY") and o.name not in ("Suelo_nieve",) and (o.name in ("Trineo", "Piloto") or (o.parent and o.parent.name in ("Trineo", "Piloto")))]
        bpy.ops.object.select_all(action="DESELECT")
        for o in keep: o.select_set(True)
        total = sum(tris(o) for o in keep if o.type == "MESH")
        glb = os.path.join(OUT, f"trineo_{pid}.glb")
        bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_apply=True, export_cameras=False, export_lights=False, export_yup=True)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUTB, f"trineo_{pid}.blend"), copy=True)
        print(f"OK {pid:9s} accesorio={kind:9s} triangulos={total:5d}  {os.path.getsize(glb)//1024} KB  materiales={sorted({m.name for o in keep if o.type=='MESH' for m in o.data.materials})}")

main()
