// Nieve Veloz - juego 3D. Three.js dibuja; la física está en physics.js (sin Three.js).
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { Track, Race, DT, FixedStepper } from './physics.js';
import { Controls } from './controls.js';

const $ = (id) => document.getElementById(id);
const q = new URLSearchParams(location.search);
const CFG = {
  track: q.get('track') || 'colina_nevada',
  pilot: q.get('pilot') || 'luna',
  body: '#' + (q.get('body') || '7FD4F5'),
  details: '#' + (q.get('details') || 'FFFFFF'),
  suit: '#' + (q.get('suit') || '1F3A7A'),
  best: q.get('best') ? parseInt(q.get('best'), 10) : null,
  tel: q.get('tel') === '1',
  showFps: q.get('fps') === '1',
  pr: q.get('pr') ? parseFloat(q.get('pr')) : null,      // resolución fija (pruebas)
  aa: q.get('aa') !== '0',
  hud: q.get('hud') !== '0',                               // pruebas: ocultar el HUD HTML
  empty: q.get('empty') === '1',                           // pruebas: no dibujar la escena (línea base)
};

/** Mensaje hacia Flutter (canal "NV"); en un navegador de escritorio solo se escribe en la consola. */
function post(obj) {
  const s = JSON.stringify(obj);
  if (window.NV && window.NV.postMessage) window.NV.postMessage(s); else console.log('NV>', s);
}
const fmt = (ms) => {
  const m = Math.floor(ms / 60000), s = Math.floor((ms % 60000) / 1000), t = Math.floor(ms % 1000);
  return `${m}:${String(s).padStart(2, '0')}.${String(t).padStart(3, '0')}`;
};

// ------------------------------------------------------------------ Three.js
const canvas = $('view');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: CFG.aa, powerPreference: 'high-performance' });
let pixelRatio = CFG.pr || Math.min(window.devicePixelRatio || 1, 1.5);
renderer.setPixelRatio(pixelRatio);
const SKY = 0xBFE3F5;
const scene = new THREE.Scene();
scene.background = new THREE.Color(SKY);
scene.fog = new THREE.Fog(SKY, 260, 980);
const emptyScene = new THREE.Scene(); emptyScene.background = new THREE.Color(0x335577);
const camera = new THREE.PerspectiveCamera(64, 1, 0.3, 1600);
const hemi = new THREE.HemisphereLight(0xFFFFFF, 0xB5CCE0, 1.55); scene.add(hemi);
const sun = new THREE.DirectionalLight(0xFFF4DD, 1.9); sun.position.set(-0.45, 0.85, 0.55); scene.add(sun);
let stars = null;

/** Luz y colores propios de cada circuito (vienen en el JSON de la pista; Colina Nevada usa los de arriba). */
function applyTheme(th) {
  if (!th) return;
  scene.background = new THREE.Color(th.sky); scene.fog = new THREE.Fog(th.fog, th.fog_near, th.fog_far);
  hemi.color.set(th.hemi_sky); hemi.groundColor.set(th.hemi_ground); hemi.intensity = th.hemi;
  sun.color.set(th.sun); sun.intensity = th.sun_i; sun.position.set(...th.sun_pos);
  if (th.stars) {
    const N = 420, pos = new Float32Array(N * 3);
    for (let i = 0; i < N; i++) {
      const a = Math.random() * Math.PI * 2, e = Math.acos(1 - Math.random() * 0.92);   // solo hemisferio de arriba
      pos[i * 3] = Math.sin(e) * Math.cos(a) * 1200; pos[i * 3 + 1] = Math.cos(e) * 1200; pos[i * 3 + 2] = Math.sin(e) * Math.sin(a) * 1200;
    }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
    stars = new THREE.Points(g, new THREE.PointsMaterial({ color: 0xFFFFFF, size: 3.2, sizeAttenuation: false, fog: false, depthWrite: false }));
    stars.frustumCulled = false; scene.add(stars);
  }
}

function resize() {
  const w = innerWidth, h = innerHeight;
  renderer.setPixelRatio(pixelRatio); renderer.setSize(w, h, false);
  camera.aspect = w / h; camera.updateProjectionMatrix();
}
addEventListener('resize', resize); resize();

/** Materiales Lambert (más baratos que los PBR) conservando color y brillo propio. */
function lighten(root) {
  root.traverse((o) => {
    if (!o.isMesh) return;
    const m = o.material;
    const n = new THREE.MeshLambertMaterial({ color: m.color, emissive: m.emissive || new THREE.Color(0), emissiveIntensity: m.emissiveIntensity ?? 1 });
    n.name = m.name; o.material = n; o.matrixAutoUpdate = false; o.updateMatrix();
    if (n.name.startsWith('Aurora')) { n.fog = false; n.side = THREE.DoubleSide; n.transparent = true; n.opacity = 0.62; n.depthWrite = false; o.renderOrder = -1; }   // cortinas de luz del cielo
  });
}

// ------------------------------------------------------------------ estado
let track = null, race = null, stepper = null, controls = null;
let sledGroup = null, sledPivot = null, shadow = null, flakes = null;
let runId = '', runCounter = 0, finishSent = false, bestMs = CFG.best;
let prev = { x: 0, z: 0, h: 0 };
const cam = { x: 0, z: 0, h: 0, fov: 64, shake: 0 };
let centerTimer = 0;

function setCenter(text, cls = '', ms = 0) {
  const c = $('center'); c.textContent = text; c.className = cls;
  clearTimeout(centerTimer); if (ms) centerTimer = setTimeout(() => { c.textContent = ''; }, ms);
}
function toast(text) {
  const t = $('toast'); t.textContent = text; t.style.opacity = '1';
  clearTimeout(toast._t); toast._t = setTimeout(() => (t.style.opacity = '0'), 1700);
}

function recolorSled(root) {
  root.traverse((o) => {
    if (!o.isMesh) return;
    const nm = o.material.name;
    if (nm === 'Carroceria') o.material.color.set(CFG.body);
    else if (nm === 'Detalles') o.material.color.set(CFG.details);
    else if (nm === 'Piloto') o.material.color.set(CFG.suit);
    // Patines (plata) y Piel se quedan como vienen del modelo
  });
}

function makeFlakes() {
  const N = 220, pos = new Float32Array(N * 3);
  for (let i = 0; i < N; i++) { pos[i * 3] = (Math.random() - 0.5) * 80; pos[i * 3 + 1] = Math.random() * 30; pos[i * 3 + 2] = (Math.random() - 0.5) * 80; }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  const p = new THREE.Points(g, new THREE.PointsMaterial({ color: 0xFFFFFF, size: 0.35, sizeAttenuation: true, transparent: true, opacity: 0.9, fog: false }));
  p.frustumCulled = false; return p;
}
function updateFlakes(dt, cx, cz) {
  const a = flakes.geometry.attributes.position, arr = a.array;
  for (let i = 0; i < arr.length; i += 3) {
    arr[i + 1] -= (2.2 + (i % 7) * 0.12) * dt; arr[i] += Math.sin((arr[i + 1] + i) * 0.7) * 0.4 * dt;
    if (arr[i + 1] < 0) arr[i + 1] += 30;
    // envolver alrededor de la cámara
    if (arr[i] - cx > 40) arr[i] -= 80; else if (arr[i] - cx < -40) arr[i] += 80;
    if (arr[i + 2] - cz > 40) arr[i + 2] -= 80; else if (arr[i + 2] - cz < -40) arr[i + 2] += 80;
  }
  a.needsUpdate = true;
}

// ------------------------------------------------------------------ HUD
function buildTicks() {
  const t = $('track'); t.querySelectorAll('.tick').forEach((e) => e.remove());
  const n = track.gates.length;
  for (let k = 1; k < n; k++) { const d = document.createElement('div'); d.className = 'tick'; d.style.left = `calc(${(k / n) * 100}% - 1px)`; t.appendChild(d); }
}
const hudCache = {};
function hudSet(id, text) { if (hudCache[id] !== text) { hudCache[id] = text; $(id).textContent = text; } }
let hudTimeAt = 0;
function updateHud(now) {
  if (race.phase === 'finished' || now - hudTimeAt >= 50) { hudTimeAt = now; hudSet('time', fmt(race.phase === 'finished' ? race.lapMs : race.elapsedMs)); }  // el reloj se refresca a 20 Hz
  hudSet('speed', String(Math.round(race.sled.speed * 3.6)));
  hudSet('best', bestMs ? fmt(bestMs) : '--');
  const passed = race.nextGate - 1, n = track.gates.length - 1;
  hudSet('cpText', race.phase === 'finished' ? '¡META!' : passed >= n ? 'META' : `PUNTO ${passed}/${n}`);
  const w = (race.progress * 100).toFixed(1) + '%';
  if (hudCache.bar !== w) { hudCache.bar = w; $('bar').style.width = w; }
  if (race.phase === 'countdown') {
    const left = race.countdownLeftMs, n3 = Math.ceil(left / 1000);
    setCenter(String(Math.max(1, n3)), '');
  } else if (race.phase === 'racing' && race.wrongWay) setCenter('¡SENTIDO CONTRARIO!', 'small warn');
  else if (race.phase === 'racing' && $('center').className.includes('warn')) setCenter('');
}

// ------------------------------------------------------------------ carrera
function startRace() {
  runId = `${Date.now().toString(36)}-${++runCounter}`; finishSent = false;
  race = new Race(track); stepper = new FixedStepper();
  prev = { x: race.sled.x, z: race.sled.z, h: race.sled.h };
  cam.h = race.sled.h; cam.x = race.sled.x - Math.sin(cam.h) * 9; cam.z = race.sled.z - Math.cos(cam.h) * 9;
  hudCache.bar = null; setCenter('3'); $('toast').style.opacity = '0';
  post({ type: 'started', run: runId });
}
window.nvRestart = startRace;

function onEvent(e) {
  if (e.type === 'go') setCenter('¡YA!', '', 800);
  else if (e.type === 'checkpoint') toast(`Punto ${e.index}/${track.gates.length - 1} · ${fmt(e.ms)}`);
  else if (e.type === 'wall') cam.shake = Math.min(0.6, 0.1 + e.strength * 0.02);
  else if (e.type === 'finish') {
    setCenter('¡META!', 'small', 0);
    if (!finishSent) {
      finishSent = true;
      if (!bestMs || e.lapMs < bestMs) bestMs = e.lapMs;
      post({ type: 'finish', run: runId, lap_ms: e.lapMs, splits: race.splits, fps_avg: fpsStats.avg, fps_min: fpsStats.min });
    }
  }
}

// ------------------------------------------------------------------ bucle
const fpsStats = { avg: 0, min: 0, frames: 0, acc: 0, minDt: 0, lastPost: 0, renderMs: 0, frameMs: 0 };
let lastT = 0, telT = 0;
function frame(tms) {
  requestAnimationFrame(frame);
  const f0 = performance.now();
  const dt = lastT ? Math.min((tms - lastT) / 1000, 0.1) : 0; lastT = tms;
  if (!race) return;
  const input = controls.read();
  prev.x = race.sled.x; prev.z = race.sled.z; prev.h = race.sled.h;
  stepper.advance(dt, () => {
    prev.x = race.sled.x; prev.z = race.sled.z; prev.h = race.sled.h;
    if (race.phase === 'finished') race.sled.step({ throttle: 0, brake: 0, steer: 0 });   // sigue deslizando tras la meta
    else for (const e of race.step(input)) onEvent(e);
  });
  const a = Math.min(1, stepper.acc / DT), s = race.sled;
  const x = prev.x + (s.x - prev.x) * a, z = prev.z + (s.z - prev.z) * a, h = prev.h + (s.h - prev.h) * a;
  // trineo
  const bob = Math.sin(tms * 0.02) * 0.02 * Math.min(1, s.speed / 15);
  sledGroup.position.set(x, bob, z); sledGroup.rotation.y = h;
  sledPivot.rotation.z = THREE.MathUtils.lerp(sledPivot.rotation.z, -s.steer * Math.min(1, s.speed / 18) * 0.16 - s.slip * 0.012, Math.min(1, dt * 10));
  shadow.position.set(x, 0.07, z); shadow.rotation.z = -h;
  // cámara suave detrás del trineo
  const kh = 1 - Math.exp(-dt * 5.5);
  let dh = h - cam.h; dh = Math.atan2(Math.sin(dh), Math.cos(dh)); cam.h += dh * kh;
  const dist = 9 + Math.min(4, s.speed * 0.07), height = 3.9 + Math.min(1.2, s.speed * 0.03);
  const tx = x - Math.sin(cam.h) * dist, tz = z - Math.cos(cam.h) * dist, kp = 1 - Math.exp(-dt * 9);
  cam.x += (tx - cam.x) * kp; cam.z += (tz - cam.z) * kp;
  cam.shake *= Math.exp(-dt * 7);
  const sh = cam.shake;
  camera.position.set(cam.x + (Math.random() - 0.5) * sh, height + (Math.random() - 0.5) * sh * 0.6, cam.z + (Math.random() - 0.5) * sh);
  camera.lookAt(x + Math.sin(cam.h) * 7, 1.3, z + Math.cos(cam.h) * 7);
  const fovT = 62 + Math.min(1, s.speed / 30) * 15; cam.fov += (fovT - cam.fov) * Math.min(1, dt * 3);
  if (Math.abs(camera.fov - cam.fov) > 0.05) { camera.fov = cam.fov; camera.updateProjectionMatrix(); }
  updateFlakes(dt, camera.position.x, camera.position.z);
  if (stars) stars.position.copy(camera.position);
  updateHud(tms);
  const r0 = performance.now();
  renderer.render(CFG.empty ? emptyScene : scene, camera);
  fpsStats.renderMs += performance.now() - r0; fpsStats.frameMs += performance.now() - f0;
  // fps y calidad adaptable
  if (dt > 0) {
    fpsStats.frames++; fpsStats.acc += dt; fpsStats.minDt = Math.max(fpsStats.minDt, dt);
    if (fpsStats.acc >= 2) {
      fpsStats.avg = Math.round((fpsStats.frames / fpsStats.acc) * 10) / 10; fpsStats.min = Math.round((1 / fpsStats.minDt) * 10) / 10;
      if (CFG.showFps) { $('fps').style.display = 'block'; $('fps').textContent = `${fpsStats.avg} fps (min ${fpsStats.min}) · res ${pixelRatio} · js ${(fpsStats.frameMs / fpsStats.frames).toFixed(1)} ms`; }
      if (race.phase === 'racing') post({ type: 'fps', avg: fpsStats.avg, min: fpsStats.min, pr: pixelRatio, js_ms: +(fpsStats.frameMs / fpsStats.frames).toFixed(2), render_ms: +(fpsStats.renderMs / fpsStats.frames).toFixed(2), tris: renderer.info.render.triangles, calls: renderer.info.render.calls });
      // calidad adaptable: solo baja la resolución si van DOS ventanas seguidas por debajo de 38 fps
      fpsStats.low = fpsStats.avg < 38 ? (fpsStats.low || 0) + 1 : 0;
      if (!CFG.pr && fpsStats.low >= 2 && pixelRatio > 0.75) { pixelRatio -= 0.25; fpsStats.low = 0; resize(); }
      fpsStats.frames = 0; fpsStats.acc = 0; fpsStats.minDt = 0; fpsStats.renderMs = 0; fpsStats.frameMs = 0;
    }
  }
  if (CFG.tel && tms - telT > 50) {
    telT = tms;
    post({ type: 'tel', t: race.elapsedMs, ph: race.phase, x: +s.x.toFixed(2), z: +s.z.toFixed(2), h: +s.h.toFixed(4), v: +s.speed.toFixed(2), s: +s.s.toFixed(1), off: +s.offset.toFixed(2), g: race.nextGate });
  }
}

// ------------------------------------------------------------------ arranque
async function init() {
  try {
    if (!CFG.hud) $('hud').style.display = 'none';
    $('loadMsg').textContent = 'Cargando pista…';
    const loader = new GLTFLoader();
    const [trackData, trackGltf, sledGltf] = await Promise.all([
      fetch(`tracks/${CFG.track}.json`).then((r) => { if (!r.ok) throw new Error('pista ' + r.status); return r.json(); }),
      loader.loadAsync(`models/${CFG.track}.glb`),
      // cada competidor tiene su propio trineo (colores y silueta dentro del .glb); si falta, se usa el base recoloreado
      loader.loadAsync(`models/trineo_${CFG.pilot}.glb`).catch(() => loader.loadAsync('models/trineo_base.glb').then((g) => { g.recolor = true; return g; })),
    ]);
    track = new Track(trackData);
    applyTheme(track.theme);
    lighten(trackGltf.scene); scene.add(trackGltf.scene);
    sledGroup = new THREE.Group(); sledPivot = new THREE.Group();
    lighten(sledGltf.scene); if (sledGltf.recolor) recolorSled(sledGltf.scene); sledPivot.add(sledGltf.scene); sledGroup.add(sledPivot); scene.add(sledGroup);
    shadow = new THREE.Mesh(new THREE.CircleGeometry(1.5, 14), new THREE.MeshBasicMaterial({ color: 0x1B2A44, transparent: true, opacity: 0.28, depthWrite: false }));
    shadow.rotation.x = -Math.PI / 2; shadow.scale.set(0.85, 1.5, 1); scene.add(shadow);
    flakes = makeFlakes(); scene.add(flakes);
    if (CFG.tel) addEventListener('pointerdown', (e) => post({ type: 'touch', x: Math.round(e.clientX * devicePixelRatio), y: Math.round(e.clientY * devicePixelRatio), id: e.pointerId }), true);
    controls = new Controls({ joyZone: $('joyZone'), joyBase: $('joyBase'), joyKnob: $('joyKnob'), gasBtn: $('gasBtn'), brakeBtn: $('brakeBtn') });
    $('exitBtn').addEventListener('click', () => post({ type: 'exit' }));
    buildTicks();
    $('loading').style.display = 'none';
    startRace();
    // 2 cuadros para que el motor compile los shaders antes de la cuenta regresiva
    requestAnimationFrame(frame);
    post({ type: 'ready' });
    if (CFG.tel) {
      const r = (el) => { const b = el.getBoundingClientRect(), d = devicePixelRatio; return { cx: (b.left + b.width / 2) * d, cy: (b.top + b.height / 2) * d, w: b.width * d, h: b.height * d }; };
      post({ type: 'layout', dpr: devicePixelRatio, w: innerWidth * devicePixelRatio, h: innerHeight * devicePixelRatio, joy: r($('joyBase')), gas: r($('gasBtn')), brake: r($('brakeBtn')), exit: r($('exitBtn')) });
    }
  } catch (e) {
    $('loadMsg').textContent = 'No se pudo cargar el juego: ' + e.message;
    post({ type: 'error', message: String(e && e.message || e) });
  }
}
init();
