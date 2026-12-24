import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { Track, Sled, Race, DT, TUNING, FixedStepper } from '../src/physics.js';
import { driveLap, shortestPathLength } from './bot.js';

const data = JSON.parse(fs.readFileSync(new URL('../../assets/game/tracks/colina_nevada.json', import.meta.url)));
const track = new Track(data);
const approach = (r, ms) => { for (let i = 0; i < ms / 1000 / DT; i++) r.step({}); };

/** Coloca el trineo 3 m antes de la puerta gi y lo lanza a 20 m/s a través de ella. */
function crossGate(race, gi, dir = 1) {
  const g = race.track.gates[gi], s = race.sled;
  const cx = (g.x1 + g.x2) / 2, cz = (g.z1 + g.z2) / 2;
  s.x = cx - g.dx * 3 * dir; s.z = cz - g.dz * 3 * dir;
  s.h = Math.atan2(g.dx * dir, g.dz * dir); s.vx = g.dx * 20 * dir; s.vz = g.dz * 20 * dir;
  s.seg = -1; s.refresh();
  const evs = [];
  for (let i = 0; i < 60; i++) evs.push(...race.step({ throttle: 1 }));
  return evs;
}

test('la pista tiene meta y 5 checkpoints, y la salida está antes de la meta', () => {
  assert.equal(track.gates.length, 6);
  const sled = new Sled(track);
  assert.ok(sled.onTrack);
  assert.ok(track.total > 1500);
});

test('paso fijo: mismo tiempo de juego con 30, 60, 144 fps y con tirones', () => {
  const run = (frames) => {
    const r = new Race(track, { countdownMs: 0 }); const st = new FixedStepper();
    for (const f of frames) st.advance(f, () => r.step({ throttle: 1, steer: 0.1 }));
    return { ticks: st.steps, r };
  };
  const total = 10;
  const mk = (dt) => Array(Math.round(total / dt)).fill(dt);
  const a = run(mk(1 / 30)), b = run(mk(1 / 60)), c = run(mk(1 / 144));
  for (const x of [b, c]) assert.ok(Math.abs(x.ticks - a.ticks) <= 2, `pasos ${x.ticks} vs ${a.ticks}`);
  assert.ok(Math.abs(a.r.sled.x - b.r.sled.x) < 1.5 && Math.abs(a.r.sled.z - b.r.sled.z) < 1.5, 'misma posición');
  // un tirón de 5 s no salta la carrera (se limita a 0.1 s)
  const d = run([5]);
  assert.ok(d.ticks <= Math.ceil(0.1 / DT) + 1);
});

test('el resultado es determinista: misma entrada, mismo tiempo', () => {
  const a = driveLap(track, { corner: 20 }).lapMs, b = driveLap(track, { corner: 20 }).lapMs;
  assert.equal(a, b);
});

test('aceleración: arranca, sube de forma suave y nunca pasa el tope', () => {
  const r = new Race(track, { countdownMs: 0 }); let max = 0;
  for (let i = 0; i < 5 / DT; i++) { r.step({ throttle: 1 }); max = Math.max(max, r.sled.speed); }
  assert.ok(r.sled.speed > 22, `llegó a ${r.sled.speed}`);
  assert.ok(max <= TUNING.vmax + 1e-6);
  const r2 = new Race(track, { countdownMs: 0 });
  for (let i = 0; i < 1 / DT; i++) r2.step({ throttle: 1 });
  assert.ok(r2.sled.speed > 6 && r2.sled.speed < 16, 'en 1 s ya se siente el empuje');
});

test('freno: se detiene y luego retrocede despacio', () => {
  const r = new Race(track, { countdownMs: 0 });
  for (let i = 0; i < 6 / DT; i++) r.step({ throttle: 1 });
  const v0 = r.sled.speed;
  for (let i = 0; i < 1.2 / DT; i++) r.step({ brake: 1 });
  assert.ok(r.sled.speed < v0 * 0.5, 'frena fuerte');
  for (let i = 0; i < 4 / DT; i++) r.step({ brake: 1 });
  assert.ok(r.sled.forwardSpeed < 0 && r.sled.forwardSpeed >= -TUNING.reverseMax - 1e-6);
});

test('hielo: al girar el trineo derrapa y el derrape se apaga solo', () => {
  const r = new Race(track, { countdownMs: 0 });
  for (let i = 0; i < 6 / DT; i++) r.step({ throttle: 1 });
  let slip = 0;
  for (let i = 0; i < 0.8 / DT; i++) { r.step({ throttle: 1, steer: 1 }); slip = Math.max(slip, Math.abs(r.sled.slip)); }
  assert.ok(slip > 1.5, `derrape máximo ${slip}`);
  for (let i = 0; i < 1 / DT; i++) r.step({ throttle: 0, steer: 0 });
  const h = r.sled.h;
  for (let i = 0; i < 1 / DT; i++) r.step({ throttle: 0, steer: 0 });
  assert.ok(Math.abs(r.sled.slip) < slip * 0.15, 'agarra otra vez');
  assert.ok(Math.abs(r.sled.h - h) < 1e-6, 'sin joystick no gira solo');
});

test('derecha = el joystick a la derecha gira a la derecha (la cámara va detrás)', () => {
  const r = new Race(track, { countdownMs: 0 }); const s = r.sled;
  for (let i = 0; i < 3 / DT; i++) r.step({ throttle: 1 });
  const fx = Math.sin(s.h), fz = Math.cos(s.h);
  const rightX = -fz, rightZ = fx;    // derecha vista desde atrás con y arriba
  const x0 = s.x, z0 = s.z;
  for (let i = 0; i < 0.6 / DT; i++) r.step({ throttle: 1, steer: 1 });
  const lat = (s.x - x0) * rightX + (s.z - z0) * rightZ;
  assert.ok(lat > 1, `lateral ${lat}`);
});

test('fuera de la pista va más lento (nieve blanda)', () => {
  const r = new Race(track, { countdownMs: 0 }); const s = r.sled;
  // lo ponemos en la nieve blanda, al lado de la pista, mirando a lo largo de ella
  const p = track.at(300), nx = -p.tz, nz = p.tx, off = track.halfWidth + 2;
  s.x = p.x + nx * off; s.z = p.z + nz * off; s.h = Math.atan2(p.tx, p.tz); s.seg = -1; s.refresh();
  assert.ok(!s.onTrack && Math.abs(s.offset) < track.wall - 1);
  for (let i = 0; i < 3 / DT; i++) { r.step({ throttle: 1 }); if (Math.abs(s.offset) > track.wall - 1.3) break; }
  assert.ok(s.speed <= TUNING.offTrackVmax + 0.5, `velocidad ${s.speed}`);
});

test('los bordes frenan y no se pueden atravesar', () => {
  const r = new Race(track, { countdownMs: 0 }); const s = r.sled;
  const p = track.at(120); const nx = -p.tz, nz = p.tx;
  s.x = p.x; s.z = p.z; s.h = Math.atan2(nx, nz);   // mirando directo al borde
  s.vx = nx * 28; s.vz = nz * 28; s.seg = -1; s.refresh();
  let hit = 0, maxOff = 0;
  for (let i = 0; i < 3 / DT; i++) {
    const ev = r.step({ throttle: 1 });
    hit += ev.filter((e) => e.type === 'wall').length; maxOff = Math.max(maxOff, Math.abs(s.offset));
  }
  assert.ok(hit >= 1, 'choque detectado');
  assert.ok(maxOff <= track.wall, `atravesó el borde: ${maxOff}`);
  assert.ok(s.speed < 12, `debía frenar, va a ${s.speed}`);
});

test('checkpoints: en orden valen y la vuelta termina en la meta', () => {
  const r = new Race(track, { countdownMs: 0 });
  const evs = [];
  for (let gi = 1; gi < track.gates.length; gi++) evs.push(...crossGate(r, gi));
  evs.push(...crossGate(r, 0));
  assert.equal(evs.filter((e) => e.type === 'checkpoint').length, 5);
  assert.equal(evs.filter((e) => e.type === 'finish').length, 1);
  assert.equal(r.phase, 'finished');
});

test('atajo: saltarse un checkpoint no deja terminar la vuelta', () => {
  const r = new Race(track, { countdownMs: 0 });
  crossGate(r, 1); crossGate(r, 3); crossGate(r, 4); crossGate(r, 5);   // falta la 2
  const evs = crossGate(r, 0);
  assert.equal(r.phase, 'racing');
  assert.equal(evs.filter((e) => e.type === 'finish').length, 0);
  assert.equal(r.nextGate, 2);
});

test('cruzar la meta al salir no cuenta como vuelta', () => {
  const r = new Race(track, { countdownMs: 0 });
  assert.equal(crossGate(r, 0).filter((e) => e.type === 'finish').length, 0);
  assert.equal(r.phase, 'racing');
});

test('sentido contrario: cruzar las puertas al revés no vale', () => {
  const r = new Race(track, { countdownMs: 0 });
  for (let gi = track.gates.length - 1; gi >= 1; gi--) crossGate(r, gi, -1);
  assert.equal(r.nextGate, 1);
  const evs = crossGate(r, 0, -1);
  assert.equal(r.phase, 'racing'); assert.equal(evs.filter((e) => e.type === 'finish').length, 0);
});

test('una vez terminada, la vuelta no se cuenta dos veces', () => {
  const r = new Race(track, { countdownMs: 0 }); let fin = 0;
  for (let gi = 1; gi < track.gates.length; gi++) crossGate(r, gi);
  fin += crossGate(r, 0).filter((e) => e.type === 'finish').length;
  fin += crossGate(r, 0).filter((e) => e.type === 'finish').length;
  fin += crossGate(r, 0).filter((e) => e.type === 'finish').length;
  assert.equal(fin, 1);
});

test('cuenta regresiva: el trineo no se mueve y el reloj arranca en 0 al "¡YA!"', () => {
  const r = new Race(track);
  const x0 = r.sled.x;
  for (let i = 0; i < r.countdownTicks - 5; i++) r.step({ throttle: 1, steer: 1 });
  assert.equal(r.phase, 'countdown'); assert.equal(r.sled.x, x0); assert.equal(r.elapsedMs, 0);
  assert.ok(r.countdownLeftMs > 0 && r.countdownLeftMs < 100);
  let went = false;
  for (let i = 0; i < 20 && !went; i++) went = r.step({ throttle: 1 }).some((e) => e.type === 'go');
  assert.ok(went); assert.equal(r.phase, 'racing'); assert.equal(r.elapsedMs, 0);
  r.step({ throttle: 1 });
  assert.ok(r.elapsedMs <= 10);
});

test('vuelta completa con piloto automático: termina, supera 50 s y 40 s', () => {
  const res = driveLap(track, { corner: 20 });
  assert.equal(res.phase, 'finished');
  assert.ok(res.lapMs > 50000, `vuelta ${res.lapMs}`);
  assert.ok(res.maxSpeed <= TUNING.vmax + 1e-6);
});

test('MEJOR VUELTA POSIBLE > 50 s: el camino más corto a la velocidad máxima ya pasa de 50 s', () => {
  const shortest = shortestPathLength(track);                 // dentro de los bordes
  const bound = (shortest * 0.995) / TUNING.vmax;             // 0,5 % de margen por el cálculo numérico
  console.log(`   camino más corto ${shortest.toFixed(0)} m / ${TUNING.vmax} m/s = ${(shortest / TUNING.vmax).toFixed(1)} s (cota ${bound.toFixed(1)} s)`);
  assert.ok(bound > 50, `cota ${bound}`);
  for (const corner of [14, 20, 30, 60]) {
    const r = driveLap(track, { corner });
    console.log(`   piloto automático (curva=${corner}): ${(r.lapMs / 1000).toFixed(2)} s, máx ${(r.maxSpeed * 3.6).toFixed(0)} km/h, choques ${r.wallTicks}`);
    assert.ok(r.lapMs / 1000 >= bound, `más rápido que la cota teórica: ${r.lapMs}`);
  }
});

test('el progreso sube de 0 a 1 en una vuelta', () => {
  let last = -1, ok = true, maxBack = 0;
  const res = driveLap(track, { corner: 20, onStep: (race) => {
    if (race.phase !== 'racing') return;
    const p = race.progress; maxBack = Math.max(maxBack, last - p); last = p;
  } });
  assert.ok(maxBack < 0.2, `retrocede ${maxBack}`);
  assert.equal(res.race.progress, 1);
});

test('physics.js no depende de Three.js ni del navegador', () => {
  const src = fs.readFileSync(new URL('../src/physics.js', import.meta.url), 'utf8');
  assert.ok(!/from\s+['"]three/.test(src) && !/\b(document|window|navigator|WebGL)\b/.test(src));
});
