"""Piloto automático de PRUEBA para el emulador: conduce una vuelta con TOQUES REALES (gRPC del emulador):
 dedo 0 = joystick (izquierda), dedo 1 = ACELERAR, dedo 2 = FRENAR, a la vez.
Lee la telemetría que el juego escribe en logcat (solo en el APK de depuración con NV_TEL=true)."""
import json, math, re, subprocess, sys, time, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import emutouch

import os, pathlib
ADB = os.environ.get("ADB", "adb")  # por defecto, el adb del PATH
REPO = pathlib.Path(__file__).resolve().parents[2]
TRACK = str(REPO / "mobile" / "assets" / "game" / "tracks" / (os.environ.get("TRACK_ID", "colina_nevada") + ".json"))   # TRACK_ID=lago_helado ...
CORNER = float(sys.argv[1]) if len(sys.argv) > 1 else 20.0
ROT = int(sys.argv[2]) if len(sys.argv) > 2 else 3

tr = json.load(open(TRACK)); C = tr["centerline"]; N = len(C)
cum = [0.0]
for i in range(N): cum.append(cum[-1] + math.dist(C[i], C[(i + 1) % N]))
TOT = cum[-1]
def at(s):
    s %= TOT; lo, hi = 0, N - 1
    while lo < hi:
        m = (lo + hi + 1) // 2
        if cum[m] <= s: lo = m
        else: hi = m - 1
    i = lo; j = (i + 1) % N; f = (s - cum[i]) / max(1e-9, cum[i + 1] - cum[i])
    return (C[i][0] + (C[j][0] - C[i][0]) * f, C[i][1] + (C[j][1] - C[i][1]) * f,
            (C[j][0] - C[i][0]) / (cum[i + 1] - cum[i]), (C[j][1] - C[i][1]) / (cum[i + 1] - cum[i]))
def curvature(s):
    k = 0
    for d in range(10, 80, 10):
        a, b = at(s + d), at(s + d + 10)
        k = max(k, abs(math.atan2(a[2] * b[3] - a[3] * b[2], a[2] * b[2] + a[3] * b[3])) / 10)
    return k

layout = None; fingers = None; gas = brake = False; last = None; n_tel = 0; t0 = time.time(); steer_log = []; done = False
def lines():
    """Lee logcat; si el puente adb se corta, lo reabre (solo líneas nuevas)."""
    first = True
    while True:
        cmd = [ADB, "logcat", "-v", "brief"] + (["-d"] if first else ["-T", "1"]) + ["-s", "flutter:I"]
        pr = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, encoding="utf-8", errors="replace")
        for ln in pr.stdout: yield ln
        pr.wait(); first = False
        if done: return
        print("(logcat se cortó; reabriendo)"); time.sleep(0.5)
def steer_to_dx(steer, R):
    a = abs(steer)
    if a < 1e-3: return 0.0
    a = 0.07 + 0.93 * a ** (1 / 1.25)
    return math.copysign(a * R * 0.85, steer)
try:
    for line in lines():
        if "NV_LAYOUT" in line and layout is None:
            layout = json.loads(line[line.index("{"):])
            fingers = emutouch.Fingers(emutouch.Screen(int(layout["w"]), int(layout["h"]), ROT))
            print("layout", {k: layout[k] for k in ("dpr", "w", "h")}, "joy", layout["joy"]); continue
        if "NV_TEL" not in line or fingers is None: continue
        m = json.loads(line[line.index("{"):]); n_tel += 1; last = m
        if m["ph"] == "finished":
            print(f"META: t={m['t']} ms (tiempo del juego)"); done = True; break
        if m["ph"] != "racing": continue
        if time.time() - t0 > 240: print("tiempo agotado"); done = True; break
        s, v, h = m["s"], m["v"], m["h"]
        tgt = at(s + 13 + 0.9 * v + 0.35 * v)       # un poco más lejos para compensar el retraso de los toques
        err = math.atan2(tgt[0] - m["x"], tgt[1] - m["z"]) - h
        err = math.atan2(math.sin(err), math.cos(err))
        steer = max(-1.0, min(1.0, -err * 2.0))
        steer_log.append(steer)
        R = layout["joy"]["w"] / 2
        jx = layout["joy"]["cx"] + steer_to_dx(steer, R); jy = layout["joy"]["cy"]
        fingers.move(0, jx, jy)
        vt = min(30.0, math.sqrt(CORNER / max(curvature(s), 1e-4)))
        want_gas = v < vt; want_brake = v > vt * 1.12
        if want_gas and not gas: fingers.move(1, layout["gas"]["cx"], layout["gas"]["cy"]); gas = True
        if not want_gas and gas: fingers.up(1); gas = False
        if want_brake and not brake: fingers.move(2, layout["brake"]["cx"], layout["brake"]["cy"]); brake = True
        if not want_brake and brake: fingers.up(2); brake = False
        if n_tel % 100 == 0: print(f"t={m['t']/1000:.1f}s v={v:.1f} off={m['off']} gate={m['g']} steer={steer:+.2f}")
finally:
    if fingers: fingers.release_all()
print("telemetrías:", n_tel, "último:", last)
