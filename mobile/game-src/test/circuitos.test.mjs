// Pruebas de los 5 circuitos con la MISMA física del juego (sin Three.js).
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import crypto from 'node:crypto';
import { Track, Sled, Race, DT, TUNING } from '../src/physics.js';
import { driveLap, shortestPathLength } from './bot.js';

const IDS = ['colina_nevada', 'bosque_de_abetos', 'lago_helado', 'pueblo_navidad', 'cumbre_aurora'];
const load = (id) => JSON.parse(fs.readFileSync(new URL(`../../assets/game/tracks/${id}.json`, import.meta.url)));
const out = [];

for (const id of IDS) {
  const data = load(id), track = new Track(data);

  test(`${id}: meta + 5 checkpoints, salida antes de la meta, pista cerrada`, () => {
    assert.equal(track.gates.length, 6);
    const c = data.centerline, a = c[0], b = c[c.length - 1];
    assert.ok(Math.hypot(a[0] - b[0], a[1] - b[1]) < 4, 'el último punto debe estar pegado al primero (pista cerrada)');
    assert.ok(Math.hypot(data.start.x - a[0], data.start.z - a[1]) > 10, 'sale ANTES de la meta');
  });

  test(`${id}: la MEJOR vuelta posible (camino más corto a la velocidad máxima) pasa de 50 s`, () => {
    const shortest = shortestPathLength(track);
    const bestPossible = (shortest / TUNING.vmax) * 1000;
    out.push(`${id}: largo ${data.length} m, camino más corto ${shortest.toFixed(0)} m -> mínimo posible ${(bestPossible / 1000).toFixed(1)} s`);
    assert.ok(bestPossible * 0.995 > 50000, `${id}: ${bestPossible} ms`);
  });

  test(`${id}: vuelta completa sin atajos con el piloto automático (termina, > 50 s, cruza las 5 puertas en orden)`, () => {
    const r = driveLap(track);
    assert.equal(r.phase, 'finished', `${id} no terminó`);
    assert.ok(r.lapMs > 50000, `${id}: ${r.lapMs}`);
    assert.equal(r.race.splits.length, 5);
    for (let i = 1; i < 5; i++) assert.ok(r.race.splits[i] > r.race.splits[i - 1]);
    out.push(`${id}: vuelta del piloto automático ${(r.lapMs / 1000).toFixed(1)} s, golpes en borde ${r.wallTicks}, fuera de pista ${r.offTicks}`);
  });

  test(`${id}: atajo y sentido contrario no valen`, () => {
    // saltarse un checkpoint: llegar a la meta sin pasar por la puerta 2 no termina la vuelta
    const race = new Race(track); race.phase = 'racing';
    const cross = (gi, dir = 1) => {
      const g = race.track.gates[gi], s = race.sled, cx = (g.x1 + g.x2) / 2, cz = (g.z1 + g.z2) / 2;
      s.x = cx - g.dx * 3 * dir; s.z = cz - g.dz * 3 * dir; s.h = Math.atan2(g.dx * dir, g.dz * dir);
      s.vx = g.dx * 20 * dir; s.vz = g.dz * 20 * dir; s.seg = -1; s.refresh();
      const ev = []; for (let i = 0; i < 60; i++) ev.push(...race.step({ throttle: 1 })); return ev;
    };
    cross(1); cross(3); cross(4); cross(5);                 // se salta la 2
    assert.equal(cross(0).some((e) => e.type === 'finish'), false);
    assert.equal(race.phase, 'racing');
    const r2 = new Race(track); r2.phase = 'racing';
    r2.nextGate = 1;
    const g = r2.track.gates[1], s = r2.sled, cx = (g.x1 + g.x2) / 2, cz = (g.z1 + g.z2) / 2;
    s.x = cx + g.dx * 3; s.z = cz + g.dz * 3; s.h = Math.atan2(-g.dx, -g.dz); s.vx = -g.dx * 20; s.vz = -g.dz * 20; s.seg = -1; s.refresh();
    for (let i = 0; i < 60; i++) r2.step({ throttle: 1 });
    assert.equal(r2.nextGate, 1, 'cruzar al revés no avanza');
  });

  test(`${id}: los bordes encierran la pista (el trineo no puede salir) y el hielo no rompe la física`, () => {
    const s = new Sled(track); s.vx = 0; s.vz = 0;
    for (let i = 0; i < 120 * 20; i++) s.step({ throttle: 1, steer: 1 });   // 20 s girando a fondo
    assert.ok(Math.abs(s.offset) <= track.wall + 0.01, `offset ${s.offset}`);
    assert.ok(Number.isFinite(s.x) && Number.isFinite(s.speed));
  });
}

test('Lago Helado y Cumbre: el hielo hace que el trineo resbale MÁS que en Colina Nevada', () => {
  const slip = (id, s0) => {
    const tr = new Track(load(id)); const s = new Sled(tr);
    const p = tr.at(s0); s.x = p.x; s.z = p.z; s.h = Math.atan2(p.tx, p.tz); s.vx = p.tx * 22; s.vz = p.tz * 22; s.seg = -1; s.refresh();
    let max = 0;
    for (let i = 0; i < 120; i++) { s.step({ throttle: 1, steer: i < 30 ? 0 : 0.8 }); max = Math.max(max, Math.abs(s.slip)); }
    return max;
  };
  const base = slip('colina_nevada', 120);
  const lago = slip('lago_helado', 100);                           // todo el lago resbala
  const t = load('cumbre_aurora'), cumbreIce = slip('cumbre_aurora', (t.ice[0].from + t.ice[0].to) / 2);
  assert.ok(lago > base * 1.2, `lago ${lago} vs colina ${base}`);
  assert.ok(cumbreIce > base * 1.2, `cumbre en hielo ${cumbreIce} vs colina ${base}`);
  assert.equal(new Track(load('colina_nevada')).gripAt(500), 1, 'Colina Nevada no tiene hielo');
});

test('el trazado de Colina Nevada no cambió (huella del archivo)', () => {
  const h = crypto.createHash('sha256').update(JSON.stringify(load('colina_nevada').centerline)).digest('hex').slice(0, 16);
  assert.equal(h, 'b9fdfb2507c8455e');   // huella tomada de la fase 5 (aprobada)
});

test('resumen de circuitos', () => { console.log('\n' + out.join('\n')); });
