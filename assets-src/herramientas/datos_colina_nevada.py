"""Genera los DATOS del circuito Colina Nevada (sin Blender).

Salida: mobile/assets/game/tracks/colina_nevada.json
  - centerline: puntos [x, z] (metros, ejes de Three.js: y es arriba) de la línea central, pista cerrada.
  - checkpoints: puertas (segmentos) en orden; la 0 es la META.
La física del juego y el modelo 3D (Blender) usan el MISMO archivo, así no se desfasan.

Uso:  python assets-src/herramientas/datos_colina_nevada.py
"""
import json, math, os, sys

HALF_WIDTH = 7.5        # la pista mide 15 m de ancho
SHOULDER = 4.0          # franja de nieve blanda fuera de la pista (frena)
WALL = HALF_WIDTH + SHOULDER   # a esta distancia del centro están los bordes (montículos)

SCALE = 0.8
CONTROL0 = [(0, 0), (150, 0), (300, -25), (430, 25), (525, 125), (535, 250), (455, 345), (335, 365),
           (240, 310), (160, 335), (85, 425), (-35, 455), (-165, 405), (-235, 295), (-205, 175),
           (-265, 85), (-200, 5)]


CONTROL = [(x * SCALE, z * SCALE) for x, z in CONTROL0]


def catmull_closed(pts, step=3.0):
    n = len(pts); out = []
    for i in range(n):
        p0, p1, p2, p3 = pts[(i - 1) % n], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        seglen = math.dist(p1, p2)
        k = max(2, int(seglen / step))
        for j in range(k):
            t = j / k; t2 = t * t; t3 = t2 * t
            x = 0.5 * ((2 * p1[0]) + (-p0[0] + p2[0]) * t + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2 + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3)
            z = 0.5 * ((2 * p1[1]) + (-p0[1] + p2[1]) * t + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2 + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3)
            out.append((x, z))
    return out


def resample(pts, step):
    """Puntos equidistantes (cada `step` m) sobre la polilínea cerrada."""
    n = len(pts); segs = [math.dist(pts[i], pts[(i + 1) % n]) for i in range(n)]
    total = sum(segs); count = max(8, round(total / step)); ds = total / count
    out = []; i = 0; acc = 0.0
    for k in range(count):
        target = k * ds
        while acc + segs[i] < target - 1e-9:
            acc += segs[i]; i = (i + 1) % n
        f = (target - acc) / segs[i]
        a, b = pts[i], pts[(i + 1) % n]
        out.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
    return out, total


def main():
    raw = catmull_closed(CONTROL)
    cl, length = resample(raw, 3.0)
    n = len(cl)
    # --- comprobaciones de diseño ---
    minr = 1e9
    for i in range(n):
        a, b, c = cl[i - 1], cl[i], cl[(i + 1) % n]
        ab, bc, ac = math.dist(a, b), math.dist(b, c), math.dist(a, c)
        area2 = abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]))
        if area2 > 1e-9: minr = min(minr, ab * bc * ac / (2 * area2))
    sep = 1e9
    for i in range(0, n):
        for j in range(i + 1, n):
            if min(j - i, n - (j - i)) * 3.0 < 100: continue   # solo tramos lejanos entre sí
            sep = min(sep, math.dist(cl[i], cl[j]))
    print(f"largo={length:.0f} m  puntos={n}  radio_minimo={minr:.0f} m  separacion_minima_tramos={sep:.0f} m (debe ser > {2*(WALL+6):.0f})")
    assert sep > 2 * (WALL + 6), "la pista se acerca demasiado a sí misma"

    # --- tangentes y puertas ---
    def tangent(i):
        a, b = cl[(i - 1) % n], cl[(i + 1) % n]
        d = math.dist(a, b); return ((b[0] - a[0]) / d, (b[1] - a[1]) / d)

    def gate(i):
        tx, tz = tangent(i); nx, nz = -tz, tx
        w = WALL + 3
        return {"x1": round(cl[i][0] + nx * w, 3), "z1": round(cl[i][1] + nz * w, 3),
                "x2": round(cl[i][0] - nx * w, 3), "z2": round(cl[i][1] - nz * w, 3),
                "dx": round(tx, 5), "dz": round(tz, 5), "index": i}

    start_i = 0
    gates_idx = [start_i] + [int(n * f) for f in (0.17, 0.34, 0.51, 0.68, 0.85)]  # meta + 5 checkpoints
    tx, tz = tangent(start_i)
    back = 14.0     # el trineo sale 14 m ANTES de la meta
    sx, sz = cl[start_i][0] - tx * back, cl[start_i][1] - tz * back
    data = {
        "id": "colina_nevada", "name": "Colina Nevada", "length": round(length, 1),
        "half_width": HALF_WIDTH, "shoulder": SHOULDER, "wall": WALL,
        "centerline": [[round(x, 3), round(z, 3)] for x, z in cl],
        "start": {"x": round(sx, 3), "z": round(sz, 3), "heading": round(math.atan2(tx, tz), 5)},
        "checkpoints": [gate(i) for i in gates_idx],
    }
    out = os.path.join(os.path.dirname(__file__), "..", "..", "mobile", "assets", "game", "tracks", "colina_nevada.json")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w", encoding="utf-8") as f: json.dump(data, f, separators=(",", ":"))
    print("escrito", os.path.normpath(out))


if __name__ == "__main__":
    main()
