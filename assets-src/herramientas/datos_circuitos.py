"""Genera los DATOS de los 4 circuitos nuevos (sin Blender). Colina Nevada NO se toca (datos_colina_nevada.py).

Salida: mobile/assets/game/tracks/<id>.json  (línea central, puertas, ancho, hielo, tema de luz/colores)
La física del juego y el modelo 3D (crear_circuito.py, Blender) leen el MISMO archivo.

Uso:  python assets-src/herramientas/datos_circuitos.py
"""
import json, math, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from datos_colina_nevada import resample

TRACKS = {
    "bosque_de_abetos": dict(
        name="Bosque de Abetos", half_width=6.5, shoulder=3.5, grip_scale=1.0,
        radius=(290, 240), shape=lambda t: 1 + 0.22 * math.cos(2 * t + 0.4) + 0.13 * math.sin(3 * t) + 0.05 * math.cos(5 * t),
        gates=(0.16, 0.33, 0.5, 0.67, 0.84), ice=[],
        theme=dict(sky="#F2B27A", fog="#F0B98A", fog_near=120, fog_far=620, hemi_sky="#FFF1DE", hemi_ground="#A9BBD0", hemi=1.55,
                   sun="#FFC48A", sun_i=1.5, sun_pos=[-0.8, 0.35, 0.5], stars=False)),
    "lago_helado": dict(
        name="Lago Helado", half_width=9.0, shoulder=4.5, grip_scale=0.62,
        radius=(310, 280), shape=lambda t: 1 + 0.17 * math.cos(t) + 0.08 * math.cos(2 * t + 1.0),
        gates=(0.15, 0.32, 0.5, 0.68, 0.85), ice=[(0.20, 0.30, 0.55), (0.58, 0.68, 0.55), (0.86, 0.93, 0.55)],
        theme=dict(sky="#B9A6E8", fog="#C9B8F0", fog_near=160, fog_far=780, hemi_sky="#E4DAFF", hemi_ground="#8E86C0", hemi=1.45,
                   sun="#E8DDFF", sun_i=1.5, sun_pos=[0.5, 0.6, -0.6], stars=False)),
    "pueblo_navidad": dict(
        name="Pueblo de Navidad", half_width=6.5, shoulder=3.5, grip_scale=1.0,
        radius=(280, 240), shape=lambda t: 1 + 0.12 * math.sin(6 * t) + 0.14 * math.cos(2 * t),
        gates=(0.16, 0.33, 0.5, 0.67, 0.84), ice=[],
        theme=dict(sky="#0E1A3D", fog="#16264F", fog_near=90, fog_far=520, hemi_sky="#6C86C8", hemi_ground="#2A3558", hemi=1.35,
                   sun="#8FA8FF", sun_i=0.9, sun_pos=[0.3, 0.8, 0.4], stars=True)),
    "cumbre_aurora": dict(
        name="Cumbre de la Aurora", half_width=6.5, shoulder=2.5, grip_scale=1.0,
        radius=(250, 215), shape=lambda t: 1 + 0.21 * math.cos(5 * t) + 0.06 * math.sin(2 * t),
        gates=(0.16, 0.33, 0.5, 0.67, 0.84), ice=[(0.10, 0.20, 0.4), (0.45, 0.55, 0.4), (0.78, 0.88, 0.4)],
        theme=dict(sky="#0B1E3A", fog="#1A3F5E", fog_near=110, fog_far=640, hemi_sky="#7FD4C8", hemi_ground="#2A3F66", hemi=1.3,
                   sun="#A6FFE0", sun_i=0.9, sun_pos=[-0.3, 0.7, 0.5], stars=True)),
}


def build(tid, c):
    hw, sh = c["half_width"], c["shoulder"]; wall = hw + sh
    rx, rz = c["radius"]
    raw = []
    for k in range(1200):
        t = k / 1200 * math.tau
        r = c["shape"](t)
        raw.append((rx * r * math.cos(t), rz * r * math.sin(t)))
    cl, length = resample(raw, 3.0)
    n = len(cl)
    # comprobaciones de diseño
    minr = 1e9
    for i in range(n):
        a, b, d = cl[i - 1], cl[i], cl[(i + 1) % n]
        ab, bc, ac = math.dist(a, b), math.dist(b, d), math.dist(a, d)
        area2 = abs((b[0] - a[0]) * (d[1] - a[1]) - (b[1] - a[1]) * (d[0] - a[0]))
        if area2 > 1e-9: minr = min(minr, ab * bc * ac / (2 * area2))
    sep = min(math.dist(cl[i], cl[j]) for i in range(n) for j in range(i + 1, n) if min(j - i, n - (j - i)) * 3.0 >= 100)
    print(f"{tid:18s} largo={length:6.0f} m puntos={n} radio_min={minr:5.1f} m  separacion={sep:5.1f} m (min {2*(wall+6):.0f})")
    assert minr >= 20, "curva demasiado cerrada"
    assert sep > 2 * (wall + 6), "la pista se acerca demasiado a sí misma"

    def tangent(i):
        a, b = cl[(i - 1) % n], cl[(i + 1) % n]; d = math.dist(a, b); return ((b[0] - a[0]) / d, (b[1] - a[1]) / d)

    def gate(i):
        tx, tz = tangent(i); nx, nz = -tz, tx; w = wall + 3
        return {"x1": round(cl[i][0] + nx * w, 3), "z1": round(cl[i][1] + nz * w, 3), "x2": round(cl[i][0] - nx * w, 3),
                "z2": round(cl[i][1] - nz * w, 3), "dx": round(tx, 5), "dz": round(tz, 5), "index": i}

    gates_idx = [0] + [int(n * f) for f in c["gates"]]
    tx, tz = tangent(0); back = 14.0
    ice = [{"from": round(a * length, 1), "to": round(b * length, 1), "grip": g} for a, b, g in c["ice"]]
    return {
        "id": tid, "name": c["name"], "length": round(length, 1), "half_width": hw, "shoulder": sh, "wall": wall,
        "grip_scale": c["grip_scale"], "ice": ice, "theme": c["theme"],
        "centerline": [[round(x, 3), round(z, 3)] for x, z in cl],
        "start": {"x": round(cl[0][0] - tx * back, 3), "z": round(cl[0][1] - tz * back, 3), "heading": round(math.atan2(tx, tz), 5)},
        "checkpoints": [gate(i) for i in gates_idx],
    }


def main():
    outdir = os.path.join(os.path.dirname(__file__), "..", "..", "mobile", "assets", "game", "tracks")
    for tid, c in TRACKS.items():
        data = build(tid, c)
        with open(os.path.join(outdir, tid + ".json"), "w", encoding="utf-8") as f: json.dump(data, f, separators=(",", ":"))


if __name__ == "__main__":
    main()
