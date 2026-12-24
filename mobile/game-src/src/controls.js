// Controles: joystick virtual (izquierda), ACELERAR y FRENAR (derecha), todos a la vez (multitoque).
// Teclado como apoyo para probar en una computadora.
const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);

export class Controls {
  constructor({ joyZone, joyBase, joyKnob, gasBtn, brakeBtn }) {
    this.joyZone = joyZone; this.joyBase = joyBase; this.joyKnob = joyKnob;
    this.touchSteer = 0; this.gas = false; this.brake = false;
    this.keys = new Set();
    this._joyPointer = null;
    this._bindJoystick();
    this._bindButton(gasBtn, (v) => (this.gas = v));
    this._bindButton(brakeBtn, (v) => (this.brake = v));
    addEventListener('keydown', (e) => this.keys.add(e.code));
    addEventListener('keyup', (e) => this.keys.delete(e.code));
    addEventListener('blur', () => this.releaseAll());
  }
  releaseAll() { this.keys.clear(); this.gas = this.brake = false; this._setSteer(0, 0); this._joyPointer = null; }

  _setSteer(dx, dy) {
    const R = this.joyBase.clientWidth / 2;
    let x = dx / (R * 0.85), len = Math.hypot(dx, dy);
    if (len > R) { dx *= R / len; dy *= R / len; }
    // zona muerta pequeña y curva suave: movimientos finos al centro, giro completo al borde
    x = clamp(x, -1, 1);
    const dead = 0.07, a = Math.abs(x);
    this.touchSteer = a < dead ? 0 : Math.sign(x) * Math.pow((a - dead) / (1 - dead), 1.25);
    this.joyKnob.style.transform = `translate(${dx}px, ${dy}px)`;
  }
  _bindJoystick() {
    const z = this.joyZone;
    const upd = (e) => {
      const r = this.joyBase.getBoundingClientRect();
      this._setSteer(e.clientX - (r.left + r.width / 2), e.clientY - (r.top + r.height / 2));
    };
    z.addEventListener('pointerdown', (e) => { if (this._joyPointer !== null) return; this._joyPointer = e.pointerId; z.setPointerCapture(e.pointerId); upd(e); e.preventDefault(); });
    z.addEventListener('pointermove', (e) => { if (e.pointerId === this._joyPointer) { upd(e); e.preventDefault(); } });
    const end = (e) => { if (e.pointerId === this._joyPointer) { this._joyPointer = null; this._setSteer(0, 0); } };
    z.addEventListener('pointerup', end); z.addEventListener('pointercancel', end); z.addEventListener('lostpointercapture', end);
  }
  _bindButton(el, set) {
    let id = null;
    el.addEventListener('pointerdown', (e) => { if (id !== null) return; id = e.pointerId; el.setPointerCapture(e.pointerId); el.classList.add('on'); set(true); e.preventDefault(); });
    const end = (e) => { if (e.pointerId === id) { id = null; el.classList.remove('on'); set(false); } };
    el.addEventListener('pointerup', end); el.addEventListener('pointercancel', end); el.addEventListener('lostpointercapture', end);
  }
  /** Entrada para la física en este instante. */
  read() {
    const k = this.keys;
    const kx = (k.has('ArrowRight') || k.has('KeyD') ? 1 : 0) - (k.has('ArrowLeft') || k.has('KeyA') ? 1 : 0);
    return {
      steer: Math.abs(this.touchSteer) > 0 ? this.touchSteer : kx,
      throttle: this.gas || k.has('ArrowUp') || k.has('KeyW') ? 1 : 0,
      brake: this.brake || k.has('ArrowDown') || k.has('KeyS') || k.has('Space') ? 1 : 0,
    };
  }
}
