import fs from 'node:fs';
import { Track } from '../src/physics.js';
import { driveLap, shortestPathLength } from './bot.js';
const track = new Track(JSON.parse(fs.readFileSync(new URL('../../assets/game/tracks/colina_nevada.json', import.meta.url))));
const L = shortestPathLength(track);
console.log('largo central', track.total.toFixed(0), 'camino mas corto', L.toFixed(0), 'cota inferior s', (L/30).toFixed(1));
for (const corner of [14, 20, 30]) {
  const r = driveLap(track, { corner });
  console.log('corner', corner, 'lap', r.lapMs, 'max', r.maxSpeed.toFixed(1), 'pared ticks', r.wallTicks, 'fuera', r.offTicks, r.phase);
}
