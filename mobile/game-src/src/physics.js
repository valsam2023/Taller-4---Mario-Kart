// Física del trineo y reglas de carrera. SIN Three.js ni DOM: se prueba con Node (npm test).
// Unidades: metros y segundos. Ejes de Three.js: x, z en el suelo; el trineo mira hacia (sin h, cos h).
// Paso de tiempo FIJO (DT): el resultado depende de los pasos, no de los fps.

export const DT = 1 / 120;

export const TUNING = {
  vmax: 30,            // m/s sobre la pista (108 km/h). Tope absoluto de velocidad.
  offTrackVmax: 11,    // m/s en la nieve blanda (fuera de la pista)
  accel: 13,           // m/s² al arrancar (baja al acercarse a vmax)
  brake: 34,           // m/s² frenando
  reverseMax: 6,       // m/s marcha atrás
  coastDrag: 0.4,      // rozamiento constante
  airDrag: 0.0035,     // rozamiento que crece con la velocidad²
  turnRate: 2.1,       // rad/s con el joystick a tope
  turnFalloff: 20,     // a más velocidad, gira menos
  grip: 2.4,           // 1/s: qué tan rápido se "agarra" la nieve (hielo = bajo = desliza)
  gripOff: 4.5,        // agarre en la nieve blanda
  gripBrake: 1.4,      // frenando y girando se desliza más
  offDrag: 18,         // m/s² extra al pasar el tope fuera de pista
  wallRadius: 1.1,     // el trineo choca cuando su centro llega a wall - radio
  wallRestitution: 0.2,
  wallFriction: 3.0,   // 1/s: el roce con el borde frena
  wallImpactLoss: 0.88,
};

const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);

// ---------------------------------------------------------------- Pista
export class Track {
  constructor(data) {
    this.id = data.id;
    this.halfWidth = data.half_width;
    this.shoulder = data.shoulder;
    this.wall = data.wall;
    this.length = data.length;
    const c = data.centerline;
    this.n = c.length;
    this.px = new Float64Array(this.n);
    this.pz = new Float64Array(this.n);
    for (let i = 0; i < this.n; i++) { this.px[i] = c[i][0]; this.pz[i] = c[i][1]; }
    this.segLen = new Float64Array(this.n);
    this.cum = new Float64Array(this.n + 1);
    for (let i = 0; i < this.n; i++) {
      const j = (i + 1) % this.n;
      this.segLen[i] = Math.hypot(this.px[j] - this.px[i], this.pz[j] - this.pz[i]);
      this.cum[i + 1] = this.cum[i] + this.segLen[i];
    }
    this.total = this.cum[this.n];
    this.start = data.start;
    this.gates = data.checkpoints;
    this.gripScale = data.grip_scale ?? 1;        // <1 = toda la pista resbala más (Lago Helado)
    this.ice = data.ice || [];                    // parches de hielo: {from, to, grip} en metros desde la meta
    this.theme = data.theme || null;              // colores y luz (solo los usa el dibujo)
  }

  /** Multiplicador de agarre sobre la pista en el punto s (1 = normal, menor = más hielo). */
  gripAt(s) {
    let g = this.gripScale;
    for (const z of this.ice) if (s >= z.from && s <= z.to) { g = Math.min(g, z.grip); break; }
    return g;
  }

  /** Punto más cercano de la línea central. `hint` = segmento anterior (búsqueda local rápida). */
  query(x, z, hint = -1, out = {}) {
    let lo = 0, hi = this.n - 1, local = false;
    if (hint >= 0) { lo = hint - 14; hi = hint + 14; local = true; }
    let best = Infinity, bi = 0, bt = 0;
    for (let k = lo; k <= hi; k++) {
      const i = ((k % this.n) + this.n) % this.n;
      const j = i + 1 === this.n ? 0 : i + 1;
      const ax = this.px[i], az = this.pz[i];
      const dx = this.px[j] - ax, dz = this.pz[j] - az;
      const l2 = dx * dx + dz * dz;
      let t = l2 > 0 ? ((x - ax) * dx + (z - az) * dz) / l2 : 0;
      t = clamp(t, 0, 1);
      const qx = ax + dx * t - x, qz = az + dz * t - z;
      const d2 = qx * qx + qz * qz;
      if (d2 < best) { best = d2; bi = i; bt = t; }
    }
    if (local && best > 40 * 40) return this.query(x, z, -1, out);
    const j = bi + 1 === this.n ? 0 : bi + 1;
    const dx = this.px[j] - this.px[bi], dz = this.pz[j] - this.pz[bi];
    const l = this.segLen[bi] || 1;
    const tx = dx / l, tz = dz / l;
    const cx = this.px[bi] + dx * bt, cz = this.pz[bi] + dz * bt;
    const nx = -tz, nz = tx; // normal "izquierda" en el plano x-z
    out.seg = bi; out.s = this.cum[bi] + l * bt;
    out.tx = tx; out.tz = tz; out.nx = nx; out.nz = nz;
    out.offset = (x - cx) * nx + (z - cz) * nz; // con signo
    return out;
  }

  /** Punto y tangente de la línea central a la distancia s (m) desde el punto 0. */
  at(s) {
    s = ((s % this.total) + this.total) % this.total;
    let lo = 0, hi = this.n - 1;
    while (lo < hi) { const m = (lo + hi + 1) >> 1; if (this.cum[m] <= s) lo = m; else hi = m - 1; }
    const i = lo, j = (i + 1) % this.n, f = (s - this.cum[i]) / (this.segLen[i] || 1);
    const x = this.px[i] + (this.px[j] - this.px[i]) * f, z = this.pz[i] + (this.pz[j] - this.pz[i]) * f;
    return { x, z, tx: (this.px[j] - this.px[i]) / this.segLen[i], tz: (this.pz[j] - this.pz[i]) / this.segLen[i] };
  }
}

// ---------------------------------------------------------------- Trineo
export class Sled {
  constructor(track, tuning = TUNING) {
    this.track = track; this.t = tuning;
    this.reset();
  }
  reset() {
    const s = this.track.start;
    this.x = s.x; this.z = s.z; this.h = s.heading;
    this.vx = 0; this.vz = 0;
    this.seg = -1; this.offset = 0; this.s = 0;
    this.q = {};
    this.onTrack = true; this.touchingWall = false; this.wallHit = 0; // wallHit: fuerza del último choque
    this.steer = 0;            // dirección suavizada (para animar el trineo)
    this.slip = 0;             // cuánto se desliza de lado (m/s)
    this.refresh();
  }
  refresh() {
    const q = this.track.query(this.x, this.z, this.seg, this.q);
    this.seg = q.seg; this.s = q.s; this.offset = q.offset;
    this.onTrack = Math.abs(q.offset) <= this.track.halfWidth;
  }
  get speed() { return Math.hypot(this.vx, this.vz); }
  get forwardSpeed() { return this.vx * Math.sin(this.h) + this.vz * Math.cos(this.h); }

  /** input: {steer: -1..1 (+ = derecha), throttle: 0..1, brake: 0..1} */
  step(input, dt = DT) {
    const T = this.t;
    const steer = clamp(input.steer || 0, -1, 1), thr = clamp(input.throttle || 0, 0, 1), brk = clamp(input.brake || 0, 0, 1);
    this.steer += (steer - this.steer) * Math.min(1, dt * 12);
    let fx = Math.sin(this.h), fz = Math.cos(this.h);
    let vf = this.vx * fx + this.vz * fz;
    // --- giro: solo si el trineo se mueve; al ir en reversa el giro se invierte
    const mv = clamp(Math.abs(vf) / 5, 0, 1);
    const sp = Math.abs(vf);
    const rate = (T.turnRate / (1 + (sp / T.turnFalloff) ** 2)) * mv * (vf >= 0 ? 1 : -1);
    this.h -= this.steer * rate * dt;           // derecha = el ángulo baja (ver comentario del archivo)
    fx = Math.sin(this.h); fz = Math.cos(this.h);
    const lx = fz, lz = -fx;                      // lado izquierdo del trineo
    vf = this.vx * fx + this.vz * fz;
    let vl = this.vx * lx + this.vz * lz;
    // --- acelerar / frenar
    const cap = this.onTrack ? T.vmax : T.offTrackVmax;
    if (thr > 0 && brk === 0) {
      vf += T.accel * thr * Math.max(0, 1 - Math.max(vf, 0) / cap) * dt;
    }
    if (brk > 0) {
      if (vf > 0.4) vf = Math.max(0, vf - T.brake * brk * dt);
      else vf = Math.max(-T.reverseMax, vf - 7 * brk * dt);
    } else if (thr === 0) {
      const drag = (T.coastDrag + T.airDrag * vf * vf) * dt;
      vf = vf > 0 ? Math.max(0, vf - drag) : Math.min(0, vf + drag);
    }
    if (vf > cap) vf = Math.max(cap, vf - T.offDrag * dt);   // fuera de pista: la nieve blanda frena
    // --- hielo: la velocidad lateral se apaga despacio
    const grip = !this.onTrack ? T.gripOff : (brk > 0 && Math.abs(steer) > 0.2 ? T.gripBrake : T.grip) * this.track.gripAt(this.s);
    vl *= Math.exp(-grip * dt);
    this.slip = vl;
    this.vx = fx * vf + lx * vl; this.vz = fz * vf + lz * vl;
    // tope absoluto
    const sp2 = Math.hypot(this.vx, this.vz);
    if (sp2 > T.vmax) { this.vx *= T.vmax / sp2; this.vz *= T.vmax / sp2; }
    // --- mover
    this.px0 = this.x; this.pz0 = this.z;
    this.x += this.vx * dt; this.z += this.vz * dt;
    this.refresh();
    // --- bordes
    this.wallHit = 0;
    const limit = this.track.wall - T.wallRadius;
    this.touchingWall = Math.abs(this.offset) > limit;
    if (this.touchingWall) {
      const q = this.q, sgn = this.offset > 0 ? 1 : -1;
      const nx = q.nx * sgn, nz = q.nz * sgn;           // normal que apunta hacia afuera
      const over = Math.abs(this.offset) - limit;
      this.x -= nx * over; this.z -= nz * over;
      const vn = this.vx * nx + this.vz * nz;
      if (vn > 0) {
        this.vx -= (1 + T.wallRestitution) * vn * nx; this.vz -= (1 + T.wallRestitution) * vn * nz;
        if (vn > 2) { this.vx *= T.wallImpactLoss; this.vz *= T.wallImpactLoss; this.wallHit = vn; }
      }
      const k = Math.exp(-T.wallFriction * dt);          // el roce con el borde frena
      this.vx *= k; this.vz *= k;
      this.refresh();
    }
  }
}

// ---------------------------------------------------------------- Carrera
function segIntersect(ax, az, bx, bz, cx, cz, dx, dz) {
  // devuelve la fracción f (0..1) sobre a→b donde cruza c→d, o -1
  const r1x = bx - ax, r1z = bz - az, r2x = dx - cx, r2z = dz - cz;
  const den = r1x * r2z - r1z * r2x;
  if (Math.abs(den) < 1e-12) return -1;
  const t = ((cx - ax) * r2z - (cz - az) * r2x) / den;
  const u = ((cx - ax) * r1z - (cz - az) * r1x) / den;
  return t >= 0 && t <= 1 && u >= 0 && u <= 1 ? t : -1;
}

export const COUNTDOWN_MS = 3000;

export class Race {
  constructor(track, { countdownMs = COUNTDOWN_MS, tuning = TUNING } = {}) {
    this.track = track; this.sled = new Sled(track, tuning);
    this.countdownTicks = Math.round(countdownMs / 1000 / DT);
    this.reset();
  }
  reset() {
    this.sled.reset();
    this.phase = 'countdown';   // countdown -> racing -> finished
    this.ticks = 0;             // pasos desde "¡YA!"
    this.cdTicks = 0;
    this.nextGate = 1;          // la puerta 0 es la meta; no cuenta hasta pasar todas las demás
    this.lapMs = null;
    this.splits = [];
  }
  get n() { return this.track.gates.length; }
  get elapsedMs() { return Math.round(this.ticks * DT * 1000); }
  get countdownLeftMs() { return Math.max(0, Math.round((this.countdownTicks - this.cdTicks) * DT * 1000)); }
  /** 0..1 avance en la vuelta (por puertas pasadas + tramo hasta la siguiente) */
  get progress() {
    if (this.phase === 'finished') return 1;
    const t = this.track, tot = t.total, idx = this.nextGate % this.n;
    const sPrev = t.cum[t.gates[idx === 0 ? this.n - 1 : idx - 1].index];
    const sNext = t.cum[t.gates[idx].index];
    const mod = (v) => ((v % tot) + tot) % tot;
    const d = mod(this.sled.s - sPrev), span = mod(sNext - sPrev) || tot;
    const f = d <= span ? d / span : (d - span > (tot - span) / 2 ? 0 : 1);
    return clamp((this.nextGate - 1 + f) / this.n, 0, 1);
  }
  /** ¿va en sentido contrario? */
  get wrongWay() {
    const q = this.sled.q; if (q.tx === undefined) return false;
    const sp = this.sled.speed; if (sp < 4) return false;
    return (this.sled.vx * q.tx + this.sled.vz * q.tz) / sp < -0.5;
  }

  /** Un paso fijo. Devuelve una lista de eventos. */
  step(input) {
    const ev = [];
    if (this.phase === 'finished') return ev;
    if (this.phase === 'countdown') {
      this.cdTicks++;
      if (this.cdTicks >= this.countdownTicks) { this.phase = 'racing'; ev.push({ type: 'go' }); }
      return ev;
    }
    this.ticks++;
    const s = this.sled;
    const x0 = s.x, z0 = s.z;
    s.step(input);
    if (s.wallHit > 0) ev.push({ type: 'wall', strength: s.wallHit });
    // puertas, en orden
    const gates = this.track.gates;
    for (let gi = 0; gi < this.n; gi++) {
      const g = gates[gi];
      const f = segIntersect(x0, z0, s.x, s.z, g.x1, g.z1, g.x2, g.z2);
      if (f < 0) continue;
      if ((s.x - x0) * g.dx + (s.z - z0) * g.dz <= 0) continue;   // sentido contrario: no vale
      const tMs = Math.round((this.ticks - 1 + f) * DT * 1000);
      if (gi === 0 && this.nextGate === this.n) {
        this.phase = 'finished'; this.lapMs = tMs;
        ev.push({ type: 'finish', lapMs: tMs });
        return ev;
      }
      if (gi === this.nextGate && gi !== 0) {
        this.nextGate++; this.splits.push(tMs);
        ev.push({ type: 'checkpoint', index: gi, ms: tMs });
      }
    }
    return ev;
  }
}

// ---------------------------------------------------------------- Paso fijo
/** Convierte el tiempo real de cada cuadro en pasos fijos de DT: el juego es igual a 30, 60 o 120 fps. */
export class FixedStepper {
  constructor(maxFrame = 0.1) { this.acc = 0; this.maxFrame = maxFrame; this.steps = 0; }
  /** Llama a fn() una vez por cada DT acumulado. Devuelve cuántos pasos dio. */
  advance(frameSeconds, fn) {
    this.acc += Math.min(frameSeconds, this.maxFrame);   // un tirón (pausa, segundo plano) no "salta" la carrera
    let n = 0;
    while (this.acc >= DT - 1e-12) { this.acc -= DT; fn(); n++; }
    this.steps += n;
    return n;
  }
}
