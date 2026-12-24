// Piloto automático (persecución de puntos) para pruebas y para medir la vuelta con simulación.
import { Race, DT, TUNING } from '../src/physics.js';

/** Conduce una vuelta completa. Devuelve {lapMs, maxSpeed, wallTicks, offTicks, ticks, log}. */
export function driveLap(track, { lookahead = 14, lookGain = 0.9, corner = 20, maxMs = 400000, tuning = TUNING, aggression = 1, onStep } = {}) {
  const race = new Race(track, { tuning });
  const s = race.sled;
  let maxSpeed = 0, wallTicks = 0, offTicks = 0, ticks = 0;
  const limitTicks = Math.round(maxMs / 1000 / DT) + race.countdownTicks;
  const n = track.n;
  while (race.phase !== 'finished' && ticks < limitTicks) {
    ticks++;
    const sp = s.speed;
    const look = lookahead + lookGain * sp;
    const tgt = track.at(s.s + look);
    const dx = tgt.x - s.x, dz = tgt.z - s.z;
    const want = Math.atan2(dx, dz);
    let err = want - s.h;
    while (err > Math.PI) err -= 2 * Math.PI;
    while (err < -Math.PI) err += 2 * Math.PI;
    const steer = Math.max(-1, Math.min(1, -err * 2.2));   // derecha (+) baja el ángulo
    // curvatura más adelante -> velocidad objetivo
    let kmax = 0;
    for (let d = 10; d <= 70; d += 10) {
      const a = track.at(s.s + d), b = track.at(s.s + d + 10);
      const c = Math.abs(Math.atan2(a.tx * b.tz - a.tz * b.tx, a.tx * b.tx + a.tz * b.tz)) / 10;
      kmax = Math.max(kmax, c);
    }
    const vTarget = Math.min(TUNING.vmax, Math.sqrt(corner * aggression / Math.max(kmax, 1e-4)) * 1.0);
    const throttle = sp < vTarget ? 1 : 0;
    const brake = sp > vTarget * 1.12 ? 1 : 0;
    const ev = race.step({ steer, throttle, brake });
    if (race.phase === 'racing' || race.phase === 'finished') {
      maxSpeed = Math.max(maxSpeed, s.speed);
      if (s.touchingWall) wallTicks++;
      if (!s.onTrack) offTicks++;
    }
    if (onStep) onStep(race, ev);
  }
  return { lapMs: race.lapMs, maxSpeed, wallTicks, offTicks, ticks, phase: race.phase, race };
}

/** Largo del camino MÁS CORTO posible dentro de los bordes (cota inferior para cualquier trineo). */
export function shortestPathLength(track, limit = track.wall) {
  const n = track.n;
  const nx = new Float64Array(n), nz = new Float64Array(n), d = new Float64Array(n);
  for (let i = 0; i < n; i++) {
    const a = (i - 1 + n) % n, b = (i + 1) % n;
    let tx = track.px[b] - track.px[a], tz = track.pz[b] - track.pz[a];
    const l = Math.hypot(tx, tz); tx /= l; tz /= l; nx[i] = -tz; nz[i] = tx;
  }
  const pos = (i, off) => [track.px[i] + nx[i] * off, track.pz[i] + nz[i] * off];
  for (let it = 0; it < 30000; it++) {
    let moved = 0;
    for (let i = 0; i < n; i++) {
      const [ax, az] = pos((i - 1 + n) % n, d[(i - 1 + n) % n]);
      const [bx, bz] = pos((i + 1) % n, d[(i + 1) % n]);
      const mx = (ax + bx) / 2 - track.px[i], mz = (az + bz) / 2 - track.pz[i];
      const nd = Math.max(-limit, Math.min(limit, mx * nx[i] + mz * nz[i]));
      moved = Math.max(moved, Math.abs(nd - d[i])); d[i] = nd;
    }
    if (moved < 1e-7) break;
  }
  let len = 0;
  for (let i = 0; i < n; i++) {
    const [ax, az] = pos(i, d[i]); const j = (i + 1) % n; const [bx, bz] = pos(j, d[j]);
    len += Math.hypot(bx - ax, bz - az);
  }
  return len;
}
