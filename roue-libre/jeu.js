import * as T from './three.module.min.js';

// ───────── Réglages faciles à modifier ─────────
const V0 = 22, VMAX = 42, VBOOST = 17;        // vitesses (m/s) : départ, maximum, turbo
const GRAV = 30, JUMP = 11.5;                 // gravité et force du saut
const LEAK = 1.1;                             // pression perdue par seconde
const HIT = 34, PUMP = 30;                    // dégâts d'une épave, gain d'une pompe
const R = 0.9, DS = 2, CH = 20, AHEAD = 9;    // rayon du pneu, pas de la piste, longueur d'un tronçon, tronçons visibles

const $ = id => document.getElementById(id);
const clamp = (v, a, b) => Math.max(a, Math.min(b, v)), lerp = (a, b, t) => a + (b - a) * t;
const rnd = (a, b) => a + Math.random() * (b - a), pick = a => a[Math.floor(Math.random() * a.length)];
const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
const store = {
  get(k, d) { try { return JSON.parse(localStorage.getItem('rouelibre.' + k)) ?? d; } catch { return d; } },
  set(k, v) { try { localStorage.setItem('rouelibre.' + k, JSON.stringify(v)); } catch { /* stockage indisponible */ } }
};

// ───────── Scène ─────────
const renderer = new T.WebGLRenderer({ canvas: $('c'), antialias: true });
renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
const scene = new T.Scene();
const SKY = 0x8fdcf0;
scene.background = new T.Color(SKY);
scene.fog = new T.Fog(SKY, 110, 300);
const cam = new T.PerspectiveCamera(62, 1, 0.1, 900);
scene.add(new T.HemisphereLight(0xffffff, 0x7a5a9a, 2));
const sun = new T.DirectionalLight(0xfff0c8, 2.4);
sun.position.set(-4, 9, -5); scene.add(sun);
function resize() {
  renderer.setSize(innerWidth, innerHeight, false);
  cam.aspect = innerWidth / innerHeight; cam.updateProjectionMatrix();
}
addEventListener('resize', resize); resize();

const mat = (color, o) => new T.MeshLambertMaterial({ color, flatShading: true, ...o });
const M = {
  ink: mat(0x2a1840), white: mat(0xffffff), red: mat(0xf0342c), yel: mat(0xffc81a), blue: mat(0x1f8fe0), steel: mat(0xc9d2dc),
  rust: mat(0xb5552a), plum: mat(0x8a3fa0), teal: mat(0x1c8f86), tree: mat(0x2f8a4c), tree2: mat(0x53a83d), trunk: mat(0x6b4630),
  stone: mat(0xb9a6c4), glow: new T.MeshBasicMaterial({ color: 0x35f0ff }), road: new T.MeshLambertMaterial({ vertexColors: true, side: T.DoubleSide })
};
const box = (w, h, d, m, x = 0, y = 0, z = 0) => { const o = new T.Mesh(new T.BoxGeometry(w, h, d), m); o.position.set(x, y, z); return o; };
const mesh = (g, m, x = 0, y = 0, z = 0) => { const o = new T.Mesh(g, m); o.position.set(x, y, z); return o; };

// Décor lointain qui suit le joueur
const far = new T.Group(); scene.add(far);
const GY = -18;
const ground = mesh(new T.CircleGeometry(700, 40), mat(0x7cbf4b), 0, GY, 0); ground.rotation.x = -Math.PI / 2; far.add(ground);
for (let i = 0; i < 26; i++) {
  const a = i / 26 * 6.283, r = rnd(330, 420), h = rnd(50, 120);
  far.add(mesh(new T.ConeGeometry(rnd(70, 120), h, 7), new T.MeshBasicMaterial({ color: pick([0x9a86cf, 0xab93d6, 0x8a9fd8]), fog: false }), Math.sin(a) * r, GY + h / 2 - 4, Math.cos(a) * r));
}
for (let i = 0; i < 16; i++) {
  const a = i / 16 * 6.283 + rnd(0, .3), c = new T.Group();
  for (let k = 0; k < 4; k++) { const p = mesh(new T.IcosahedronGeometry(rnd(9, 17), 1), new T.MeshBasicMaterial({ color: 0xffffff, fog: false }), k * 15 - 22, rnd(-2, 4), 0); p.scale.y = .55; c.add(p); }
  c.position.set(Math.sin(a) * 310, rnd(80, 150), Math.cos(a) * 310); c.rotation.y = a; far.add(c);
}

// ───────── Le pneu ─────────
const tyre = new T.Group(), trickG = new T.Group(), spinG = new T.Group();
{
  const rub = new T.MeshPhongMaterial({ color: 0x2b2833, shininess: 30, specular: 0x666677 });
  const pts = [[.5, -.3], [.62, -.37], [.76, -.36], [.85, -.27], [.87, 0], [.85, .27], [.76, .36], [.62, .37], [.5, .3]].map(p => new T.Vector2(...p));
  spinG.add(new T.Mesh(new T.LatheGeometry(pts, 40), rub));
  for (let i = 0; i < 26; i++) for (const s of [-1, 1]) {
    const a = (i + (s > 0 ? .5 : 0)) / 26 * 6.283, b = box(.09, .27, .13, rub, Math.cos(a) * .87, s * .17, Math.sin(a) * .87);
    b.rotation.set(0, -a, 0); spinG.add(b);
  }
  for (const s of [-1, 1]) {
    const ring = mesh(new T.TorusGeometry(.69, .035, 8, 40), M.yel, 0, s * .365, 0); ring.rotation.x = Math.PI / 2; spinG.add(ring);
    spinG.add(mesh(new T.CylinderGeometry(.15, .15, .08, 12), M.red, 0, s * .2, 0));
    for (let i = 0; i < 5; i++) { const a = i / 5 * 6.283, b = box(.42, .07, .15, M.steel, Math.cos(a) * .3, s * .17, Math.sin(a) * .3); b.rotation.y = -a; spinG.add(b); }
  }
  spinG.add(mesh(new T.CylinderGeometry(.52, .52, .5, 30, 1, true), new T.MeshPhongMaterial({ color: 0xdfe6ee, side: T.DoubleSide, shininess: 80 })));
  const ax = new T.Group(); ax.rotation.z = Math.PI / 2; ax.add(spinG);
  trickG.add(ax); tyre.add(trickG); scene.add(tyre);
}
const shadow = mesh(new T.CircleGeometry(.55, 20), new T.MeshBasicMaterial({ color: 0x140a24, transparent: true, opacity: .45, depthWrite: false }));
scene.add(shadow);
// Traînée du turbo et éclats
const bits = [];
for (let i = 0; i < 70; i++) { const b = mesh(new T.BoxGeometry(.2, .2, .2), new T.MeshBasicMaterial()); b.visible = false; b.userData = { v: new T.Vector3(), t: 0 }; scene.add(b); bits.push(b); }
let bi = 0;
function burst(pos, color, n = 10, f = 7) {
  for (let i = 0; i < n; i++) {
    const b = bits[bi = (bi + 1) % bits.length]; b.position.copy(pos); b.material.color.set(color); b.visible = true; b.userData.t = .7;
    b.userData.v.set(rnd(-f, f), rnd(1, f), rnd(-f, f));
  }
}

// ───────── Piste ─────────
let path, base, gen, chunks, items;
function sample(slope, curv, w, gap) {
  const g = gen;
  g.yaw += curv * DS; g.x += Math.sin(g.yaw) * DS; g.z += Math.cos(g.yaw) * DS; g.y += slope * DS;
  path.push({ x: g.x, y: g.y, z: g.z, yaw: g.yaw, w, gap, curv });
}
const headS = () => (base + path.length - 1) * DS;
function run(n, o = {}) { // tronçon lissé
  for (let i = 0; i < n; i++) {
    const k = Math.sin(Math.min(1, Math.min(i + 1, n - i) / 5) * Math.PI / 2);
    gen.w = lerp(gen.w, o.w ?? 5, .2);
    sample((o.slope ?? 0) * k, (o.curv ?? 0) * k, gen.w, false);
  }
}
const safeSlope = m => gen.y > 7 ? -m : gen.y < -3 ? m : pick([-m, m]);
const safeCurv = m => gen.yaw > .45 ? -m : gen.yaw < -.45 ? m : pick([-m, m]);
function section() {
  const s0 = headS(), d = clamp(s0 / 3500, 0, 1), v = Math.min(VMAX, V0 + s0 / 130);
  const w = lerp(5.4, 3.7, d);
  const kind = s0 < 90 ? 'droit' : pick(['droit', 'virage', 'virage', 'virage', 'bosse', 'tremplin', 'tremplin', 'trou', 'chicane', 'etroit']);
  if (kind === 'droit') { run(18, { w, slope: safeSlope(.04) }); fill(s0, headS(), w, d); }
  if (kind === 'virage') {
    const c = safeCurv(rnd(.014, lerp(.02, .029, d)));
    run(Math.round(rnd(.6, .95) / Math.abs(c) / DS), { w: w + .5, curv: c, slope: safeSlope(rnd(0, .05)) });
    // boulons à la corde : couper le virage rapporte
    const e = headS(); for (let s = s0 + 16; s < e - 10; s += 5) add('bolt', s, Math.sign(c) * -(w - 1.4));
    if (Math.random() < .3 + d * .5) add('wreck', (s0 + e) / 2, Math.sign(c) * rnd(.5, 2));
  }
  if (kind === 'chicane') {
    const c = safeCurv(.024); run(16, { w, curv: c }); run(28, { w, curv: -c }); run(14, { w, curv: c }); fill(s0 + 10, headS(), w, d * .6);
  }
  if (kind === 'bosse') { const h = rnd(.14, .22); run(9, { w, slope: h }); run(11, { w, slope: -h }); run(9, { w, slope: h * .8 }); run(11, { w, slope: -h * .8 }); fill(headS() - 26, headS(), w, d); }
  if (kind === 'etroit') { run(26, { w: 2.3 }); const e = headS(); for (let s = s0 + 14; s < e - 6; s += 5) add('bolt', s, Math.sin(s / 9) * 1); run(6, { w }); }
  if (kind === 'tremplin') {
    run(9, { w }); if (Math.random() < .55) add('boost', headS() - 6, rnd(-1.5, 1.5));
    for (let i = 0; i < 5; i++) sample(.3, 0, gen.w, false);
    const lip = headS(), n = Math.ceil(v * .42 / DS);
    for (let i = 0; i < n; i++) sample(-2.4 / (n * DS), 0, gen.w, i > 0);
    for (let i = 1; i < 6; i++) add('bolt', lip + i * v * .11, 0, 2.6 + Math.sin(i / 6 * 3.14) * 1.7);
    run(16, { w: w + 1 });
  }
  if (kind === 'trou') {
    run(9, { w }); const n = Math.ceil(v * .36 / DS), lip = headS();
    add('sign', lip - 14, -w - 1); add('sign', lip - 14, w + 1);
    for (let i = 0; i < n; i++) sample(-.03, 0, gen.w, i > 0);
    run(15, { w: w + 1 });
  }
  if (Math.random() < .3 && kind !== 'droit') { const a = headS(); run(12, { w }); fill(a, headS(), w, d); }
}
function fill(a, b, w, d) {
  for (let s = a + 12; s < b - 6; s += lerp(17, 12, d)) {
    const x = rnd(-w + 1.3, w - 1.3), r = Math.random();
    if (r < .33 + d * .2) add('wreck', s, x, 0, Math.random() < d * .7);
    else if (r < .7) for (let i = 0; i < 4; i++) add('bolt', s + i * 2.4, x);
    else if (r < .84) add('pump', s, x);
    else if (r < .95) add('boost', s, x);
    else if (r < .97 && s > 500) add('spare', s, x);
  }
}
const G = {
  nut: new T.TorusGeometry(.42, .17, 4, 6), cyl: new T.CylinderGeometry(.32, .32, .9, 12), cap: new T.CylinderGeometry(.13, .13, .3, 8),
  arrow: (() => { const s = new T.Shape(); s.moveTo(-1.1, -.5); s.lineTo(0, .5); s.lineTo(1.1, -.5); s.lineTo(1.1, .1); s.lineTo(0, 1.1); s.lineTo(-1.1, .1); return new T.ShapeGeometry(s); })(),
  torus: new T.TorusGeometry(.55, .24, 8, 18), tree: new T.ConeGeometry(3, 9, 7), trunk: new T.CylinderGeometry(.5, .6, 3, 6), eye: new T.SphereGeometry(.27, 10, 8), pupil: new T.SphereGeometry(.12, 8, 6)
};
const build = {
  bolt() { const g = new T.Group(); g.add(new T.Mesh(G.nut, M.yel)); g.position.y = .9; return g; },
  pump() { const g = new T.Group(); g.add(new T.Mesh(G.cyl, M.blue), mesh(G.cap, M.steel, 0, .6, 0), box(.7, .14, .14, M.red, 0, .78, 0), box(.67, .22, .67, M.white)); g.scale.setScalar(1.35); g.position.y = 1.1; return g; },
  spare() { const g = new T.Group(); g.add(new T.Mesh(G.torus, M.red), box(.8, .2, .2, M.white), box(.2, .8, .2, M.white)); g.scale.setScalar(1.2); g.position.y = 1.2; return g; },
  boost() { const g = new T.Group(); for (let i = 0; i < 3; i++) { const a = mesh(G.arrow, M.glow, 0, .06, i * 1.3 - 1.3); a.rotation.x = Math.PI / 2; a.material.side = T.DoubleSide; g.add(a); } return g; },
  sign() { const g = new T.Group(); g.add(box(.2, 2.6, .2, M.steel, 0, 1.3), box(1.5, 1.5, .15, M.yel, 0, 3), box(.22, .7, .2, M.ink, 0, 3.15), box(.22, .22, .2, M.ink, 0, 2.6)); return g; },
  wreck() { // épave grincheuse, tournée vers le joueur (−z)
    const g = new T.Group(), c = pick([M.rust, M.plum, M.teal]);
    g.add(box(2.1, .95, 1.9, c, 0, .85), box(1.6, .65, 1.2, c, .08, 1.6, .2), box(1.35, .42, .1, M.ink, .08, 1.62, -.42));
    g.children[1].rotation.z = .09;
    for (const s of [-1, 1]) {
      g.add(mesh(G.eye, M.white, s * .62, 1.12, -.95), mesh(G.pupil, M.red, s * .56, 1.1, -1.17));
      const brow = box(.7, .16, .22, M.ink, s * .6, 1.42, -1.02); brow.rotation.z = s * .42; g.add(brow);
      g.add(box(.3, .6, .6, M.ink, s * 1.05, .3, -.5), box(.3, .6, .6, M.ink, s * 1.05, .3, .6));
    }
    g.add(box(1.5, .4, .1, M.ink, 0, .62, -.96)); for (let i = 0; i < 5; i++) { const t = box(.17, .2, .1, M.white, i * .29 - .58, .7 - (i % 2) * .15, -1.0); g.add(t); }
    return g;
  }
};
function add(type, s, x, h = 0, moving = false) { items.push({ type, s, x, x0: x, h, moving, ph: rnd(0, 6), g: null, on: true }); }

const at = s => {
  const f = s / DS - base, i = clamp(Math.floor(f), 0, path.length - 2), t = clamp(f - i, 0, 1), a = path[i], b = path[i + 1];
  return { x: lerp(a.x, b.x, t), y: lerp(a.y, b.y, t), z: lerp(a.z, b.z, t), yaw: lerp(a.yaw, b.yaw, t), w: lerp(a.w, b.w, t), curv: b.curv, slope: (b.y - a.y) / DS, gap: b.gap };
};
// (s, écart latéral vers la droite, hauteur) → position dans le monde
const put = (o, p, x, y) => o.set(p.x - Math.cos(p.yaw) * x, y, p.z + Math.sin(p.yaw) * x);

const C1 = [.13, .1, .2], C2 = [.105, .08, .165], CR = [.85, .05, .04], CW = [1, 1, 1], CY = [1, .82, .12], CS = [.35, .2, .5];
function makeChunk(c) {
  const g = new T.Group(), pos = [], col = [], i0 = c * CH - base;
  const quad = (a, b, x1, x2, ya, yb, color, z1 = ya, z2 = yb) => {
    const v = (p, x, y) => [p.x - Math.cos(p.yaw) * x, p.y + y, p.z + Math.sin(p.yaw) * x];
    const A = v(a, x1(a), ya), B = v(a, x2(a), z1), Cc = v(b, x1(b), yb), D = v(b, x2(b), z2);
    pos.push(...A, ...B, ...Cc, ...B, ...D, ...Cc); for (let k = 0; k < 6; k++) col.push(...color);
  };
  for (let i = 0; i < CH; i++) {
    const a = path[i0 + i], b = path[i0 + i + 1], n = c * CH + i; if (b.gap) continue;
    const edge = path[i0 + i + 2]?.gap && !b.gap;
    quad(a, b, p => -p.w + .5, p => p.w - .5, 0, 0, edge ? CY : (n >> 1) % 2 ? C1 : C2);
    const k = (n >> 1) % 2 ? CR : CW;
    quad(a, b, p => -p.w, p => -p.w + .5, .1, .1, k); quad(a, b, p => p.w - .5, p => p.w, .1, .1, k);
    if (n % 4 < 2 && !edge) quad(a, b, () => -.1, () => .1, .02, .02, CW);
    quad(a, b, p => -p.w, p => -p.w, .1, .1, CS, -1.3, -1.3); quad(a, b, p => p.w, p => p.w, .1, .1, CS, -1.3, -1.3);
  }
  const geo = new T.BufferGeometry();
  geo.setAttribute('position', new T.Float32BufferAttribute(pos, 3)); geo.setAttribute('color', new T.Float32BufferAttribute(col, 3)); geo.computeVertexNormals();
  g.add(new T.Mesh(geo, M.road));
  const p = path[i0 + 4]; if (!p.gap) { const h = p.y - 1.2 - GY, q = box(1.8, h, 1.8, M.stone, p.x, GY + h / 2, p.z); q.rotation.y = p.yaw; g.add(q); }
  for (let i = 0; i < 9; i++) {
    const q = path[i0 + Math.floor(rnd(0, CH))], o = new T.Group(), k = rnd(.7, 1.5); put(o.position, q, pick([-1, 1]) * rnd(13, 80), GY);
    o.add(mesh(G.trunk, M.trunk, 0, 1, 0), mesh(G.tree, pick([M.tree, M.tree2]), 0, 6, 0)); o.scale.setScalar(k); g.add(o);
  }
  if (Math.random() < .4) { // petite maison
    const o = new T.Group(); put(o.position, path[i0 + 10], pick([-1, 1]) * rnd(18, 45), GY); o.rotation.y = rnd(0, 3);
    const roof = mesh(new T.ConeGeometry(6, 4, 4), M.red, 0, 7, 0); roof.rotation.y = Math.PI / 4; o.add(box(8, 5, 8, M.white, 0, 2.5), roof, box(1.6, 3, .3, M.ink, 0, 1.5, 4)); g.add(o);
  }
  scene.add(g); return { c, g, geo };
}
function extend() {
  const c0 = Math.max(0, Math.floor(P.s / DS / CH) - 1), c1 = c0 + AHEAD;
  while (base + path.length < (c1 + 1) * CH + 3) section();
  for (let c = (chunks.at(-1)?.c ?? c0 - 1) + 1; c <= c1; c++) chunks.push(makeChunk(c));
  while (chunks[0].c < c0) { const k = chunks.shift(); scene.remove(k.g); k.geo.dispose(); }
  const cut = c0 * CH - base - 4; if (cut > 60) { path.splice(0, cut); base += cut; }
  for (const it of items) if (!it.g && it.s < (c1 + 1) * CH * DS) {
    it.g = new T.Group(); it.body = build[it.type](); it.g.add(it.body); const p = at(it.s);
    put(it.g.position, p, it.x, p.y + it.h); it.g.rotation.set(0, p.yaw, 0); if (it.type === 'boost') it.body.rotation.x = -Math.atan(p.slope); scene.add(it.g);
  }
  items = items.filter(it => { const keep = it.s > P.s - 14 && it.on !== null; if (!keep && it.g) { scene.remove(it.g); it.g.traverse(o => { if (o.geometry && !Object.values(G).includes(o.geometry)) o.geometry.dispose(); }); } return keep; });
}

// ───────── Partie ─────────
const P = {}; let state = 'menu', steer = 0;
function reset() {
  chunks?.forEach(k => { scene.remove(k.g); k.geo.dispose(); }); items?.forEach(i => i.g && scene.remove(i.g));
  path = []; base = 0; chunks = []; items = []; gen = { x: 0, y: 0, z: 0, yaw: 0, w: 5.4 };
  path.push({ x: 0, y: 0, z: 0, yaw: 0, w: 5.4, gap: false, curv: 0 });
  Object.assign(P, { s: 16, x: 0, vx: 0, y: 0, vy: 0, v: 14, ground: true, falling: false, air: 100, spare: 0, boost: 0, inv: 0, trick: null, pend: 0, combo: 0, slam: false,
    score: 0, bolts: 0, tricks: 0, wrecks: 0, spin: 0, lean: 0, wob: 0, dead: 0, airT: 0, roll: 0 });
  steer = 0; run(12); extend(); placeTyre(0); camSnap = true; hudDraw();
}
const NAMES = { flip: 'Salto avant', back: 'Salto arrière', left: 'Vrille gauche', right: 'Vrille droite' };
function jump() {
  if (state !== 'play' || P.falling || P.dead) return;
  if (P.ground) { P.vy = Math.max(P.vy, 0) + JUMP; P.ground = false; P.airT = 0; beep(240, .16, 'sine', 520); }
}
function trick(k) {
  if (state !== 'play' || P.ground || P.falling || P.trick || P.dead) return;
  P.trick = { k, t: 0 }; beep(420, .2, 'triangle', 900);
}
function slam() { if (state === 'play' && !P.ground && !P.falling && !P.trick) { P.slam = true; P.vy = -26; } }
function hurt(n, why) {
  P.air -= n; P.inv = 1.1; P.wob = 1; beep(120, .3, 'sawtooth', 50);
  if (P.air <= 0) { P.air = 0; die(why); }
}
function die(why) {
  if (P.dead) return; P.why = why;
  if (P.spare > 0) { P.spare--; rescue(); return; }
  P.dead = .001; beep(300, .8, 'sawtooth', 40);
}
function rescue() { // la roue de secours remet sur la piste
  let s = P.s; while (at(s).gap || at(s + 8).gap) s += DS;
  const p = at(s + 4);
  Object.assign(P, { s: s + 4, x: 0, vx: 0, y: p.y + 4, vy: 0, ground: false, falling: false, air: Math.max(P.air, 70), inv: 2.5, trick: null, pend: 0, combo: 0, slam: false, v: V0 });
  toast('Roue de secours\u00a0!'); beep(300, .4, 'square', 900);
}
const tmp = new T.Vector3();
function step(dt) {
  if (P.dead) { P.dead += dt; if (P.falling || !P.ground) { P.vy -= GRAV * dt; P.y += P.vy * dt; P.s += P.v * dt * .5; } else { P.v *= 1 - 3 * dt; P.s += P.v * dt; } if (P.dead > 1.2) finish(); return; }
  const p0 = at(P.s), target = Math.min(VMAX, V0 + P.s / 130) + (P.boost > 0 ? VBOOST : 0) - (P.ground ? p0.slope * 14 : 0);
  P.v += (target - P.v) * Math.min(1, dt * (P.boost > 0 ? 3 : 1.1));
  P.boost = Math.max(0, P.boost - dt); P.inv = Math.max(0, P.inv - dt); P.wob = Math.max(0, P.wob - dt * 1.4);
  // latéral : direction + force centrifuge (plus on va vite, plus le pneu part vers l'extérieur)
  const grip = P.ground ? 1 : .45;
  P.vx += (steer * 62 * grip + (P.ground ? p0.curv * Math.min(P.v * P.v, 1700) * .55 : 0) - P.vx * 4.6 * grip) * dt;
  P.x += P.vx * dt; P.s += P.v * dt;
  const p = at(P.s), over = Math.abs(P.x) > p.w + .15 || p.gap;
  if (P.ground) {
    const fall = P.vy = p0.slope * P.v;
    if (over) { P.ground = false; P.airT = 0; }
    else if (P.y + (fall - GRAV * dt) * dt > p.y + .06 && p.slope < p0.slope - .015) { P.y += fall * dt; P.ground = false; P.airT = 0; }
    else P.y = p.y;
  } else {
    P.airT += dt; P.vy -= GRAV * dt; P.y += P.vy * dt;
    if (!P.falling && P.y <= p.y) {
      if (over || P.y < p.y - 1.4) { if (P.y < p.y - 1.4 || !p.gap) P.falling = true; }
      else land(p);
    }
    if (P.falling && P.y < p.y - 9) { die('Tombé de la piste\u00a0!'); if (!P.dead) return; }
  }
  if (P.trick) {
    P.trick.t += dt / .46;
    if (P.trick.t >= 1) { P.combo++; P.tricks++; P.pend += 150 * P.combo; toast(NAMES[P.trick.k] + (P.combo > 1 ? ' ×' + P.combo : '')); P.trick = null; }
  }
  P.air -= LEAK * dt; if (P.air <= 0) { P.air = 0; die('À plat\u00a0!'); }
  P.score += P.v * dt;
  for (const it of items) {
    if (!it.on || !it.g) continue;
    if (it.moving) { it.x = clamp(it.x0 + Math.sin(P.s / 16 + it.ph) * 2.6, -p.w + 1, p.w - 1); const q = at(it.s); put(it.g.position, q, it.x, q.y); }
    const ds = it.s - P.s; if (ds > 3 || ds < -2) continue;
    const dx = Math.abs(it.x - P.x), dy = P.y - (at(it.s).y + it.h), near = Math.abs(ds) < 1.5;
    if (it.type === 'wreck') {
      if (Math.abs(ds) < 1.6 && dx < 1.65 && Math.abs(dy) < 1.7) {
        if (P.boost > 0 || P.slam) { P.wrecks++; P.score += 200; smash(it); toast('Écrabouillé ! +200'); }
        else if (P.inv <= 0) { smash(it); P.v *= .45; toast('Aïe\u00a0!'); hurt(HIT, 'Crevé par une épave\u00a0!'); if (P.dead) return; }
      } else if (ds < -1.7 && !it.passed && dx < 1.6 && dy >= 1.7) { it.passed = true; P.score += 75; toast('Par-dessus ! +75'); }
    } else if (near && it.type !== 'sign') {
      if (it.type === 'boost') { if (dx < 1.6 && dy < .7) { it.on = false; P.boost = 2.3; toast('Turbo\u00a0!'); beep(200, .5, 'sawtooth', 900); } }
      else if (dx < 1.5 && Math.abs(dy) < 2) take(it);
    }
  }
}
function land(p) {
  P.y = p.y; P.ground = true; P.falling = false;
  if (P.trick && P.trick.t < .72) { toast('Figure ratée\u00a0!'); P.pend = 0; hurt(16, 'Figure ratée\u00a0!'); }
  else if (P.pend) { P.score += P.pend; toast('Réception ! +' + P.pend); beep(520, .25, 'square', 1040); }
  if (P.airT > .4) { P.squash = 1; put(tmp, p, P.x, P.y + .1); burst(tmp, 0xd9c9ec, 6, 4); }
  if (P.slam) for (const it of items) if (it.type === 'wreck' && it.on && it.g && it.s - P.s > -2 && it.s - P.s < 6 && Math.abs(it.x - P.x) < 3.5) { smash(it); P.wrecks++; P.score += 200; toast('Écrabouillé ! +200'); }
  P.trick = null; P.pend = 0; P.combo = 0; P.slam = false;
}
function smash(it) { it.on = null; it.g.visible = false; tmp.copy(it.g.position); tmp.y += 1; burst(tmp, 0xb5552a, 12, 10); burst(tmp, 0xffc81a, 6, 9); beep(90, .3, 'square', 40); }
function take(it) {
  it.on = null; it.g.visible = false; tmp.copy(it.g.position); tmp.y += 1;
  if (it.type === 'bolt') { P.bolts++; P.score += 10; burst(tmp, 0xffc81a, 4, 4); beep(880, .09, 'square', 1200, .04); }
  if (it.type === 'pump') { P.air = Math.min(100, P.air + PUMP); burst(tmp, 0x1f8fe0, 8, 5); toast('Regonflé\u00a0!'); beep(300, .25, 'sine', 800); }
  if (it.type === 'spare') { P.spare = Math.min(2, P.spare + 1); toast('Roue de secours en stock'); beep(440, .4, 'triangle', 1320); }
}
function finish() {
  state = 'end'; const sc = Math.round(P.score), b = store.get('best', 0); if (sc > b) store.set('best', sc);
  $('why').textContent = P.why; $('total').textContent = sc.toLocaleString('fr');
  $('best').textContent = sc > b ? 'Nouveau record\u00a0!' : 'Record : ' + b.toLocaleString('fr');
  $('stats').innerHTML = [['Distance', Math.round(P.s - 16) + ' m'], ['Boulons', P.bolts], ['Figures', P.tricks], ['Épaves écrabouillées', P.wrecks]].map(r => `<dt>${r[0]}</dt><dd>${r[1]}</dd>`).join('');
  $('hud').hidden = true; $('end').hidden = false; $('again').focus({ preventScroll: true });
}

// ───────── Affichage ─────────
let camSnap = true, camYaw = 0, time = 0; const camP = new T.Vector3(), look = new T.Vector3();
function placeTyre(dt) {
  const p = at(P.s), flat = 1 - P.air / 100;
  P.squash = Math.max(0, (P.squash || 0) - dt * 5);
  const sq = 1 - flat * .13 - P.squash * .2;
  put(tyre.position, p, P.x, P.y + R * sq);
  P.lean += (clamp(P.vx * .045, -.6, .6) - P.lean) * Math.min(1, dt * 9);
  tyre.rotation.set(0, p.yaw - P.vx * .025, 0);
  P.spin += P.v * dt / R; spinG.rotation.y = -P.spin;
  trickG.scale.set(1 + (1 - sq) * .8, sq, 1); trickG.rotation.set(0, 0, P.lean + Math.sin(time * 28) * P.wob * .3);
  if (P.trick) {
    const e = P.trick.t * P.trick.t * (3 - 2 * P.trick.t) * 6.283, k = P.trick.k;
    // un pneu tourne déjà sur lui-même : les saltos se font par le côté, les vrilles à plat
    if (k === 'flip') trickG.rotation.z += e; else if (k === 'back') trickG.rotation.z -= e; else trickG.rotation.y = (k === 'left' ? e : -e) * 2;
  }
  tyre.visible = !(P.inv > 0 && !P.dead && Math.sin(time * 40) > .3);
  shadow.visible = !p.gap && !P.falling && Math.abs(P.x) < p.w && state !== 'menu';
  put(shadow.position, p, P.x, p.y + .13); shadow.rotation.set(-Math.PI / 2 - Math.atan(p.slope), 0, 0); shadow.scale.setScalar(clamp(1.1 - (P.y - p.y) * .12, .3, 1.1));
  if (P.boost > 0 && dt && Math.random() < .8) { tmp.copy(tyre.position); burst(tmp, pick([0x35f0ff, 0xffd21f, 0xffffff]), 1, 3); }
}
function placeCam(dt) {
  const p = at(P.s), tall = cam.aspect < 1, back = tall ? 9.2 : 7.6;
  if (state === 'menu') { // présentation : on tourne autour du pneu
    const a = calm ? 2.15 : 2.15 + Math.sin(time * .35) * .3; cam.position.set(p.x + Math.sin(a) * 4.4, p.y + 1.7, p.z + Math.cos(a) * (tall ? 6 : 4.4));
    cam.lookAt(p.x, p.y + (tall ? .1 : .75), p.z); cam.fov = tall ? 56 : 50; cam.updateProjectionMatrix(); return;
  }
  const k = camSnap ? 1 : 1 - Math.exp(-dt * 7); camYaw = camSnap ? p.yaw : lerp(camYaw, p.yaw, k);
  const lat = P.x * .72, ty = Math.max(P.y, p.y - 3) * .6 + p.y * .4;
  tmp.set(p.x - Math.cos(p.yaw) * lat - Math.sin(camYaw) * back, 0, p.z + Math.sin(p.yaw) * lat - Math.cos(camYaw) * back);
  camP.x = tmp.x; camP.z = tmp.z; camP.y = camSnap ? ty + 4.3 : lerp(camP.y, ty + 4.3, k);
  cam.position.copy(camP); if (!calm && P.wob > 0) cam.position.y += Math.sin(time * 50) * P.wob * .15;
  const q = at(P.s + 11); put(look, q, lat * .8, 0); look.y = lerp(p.y, q.y, .6) + .9; cam.lookAt(look);
  const f = (tall ? 70 : 58) + (P.boost > 0 && !calm ? 12 : 0); cam.fov = camSnap ? f : lerp(cam.fov, f, dt * 4 > 1 ? 1 : dt * 4); cam.updateProjectionMatrix(); camSnap = false;
}
let hs = -1;
function hudDraw() {
  const sc = Math.round(P.score); if (sc !== hs) { $('score').textContent = sc.toLocaleString('fr'); hs = sc; }
  $('dist').textContent = Math.max(0, Math.round(P.s - 16)) + ' m';
  $('air').firstElementChild.firstElementChild.style.width = P.air + '%'; $('air').className = P.air < 35 ? 'low' : '';
  $('spare').textContent = 'Pression' + (P.spare ? ' · secours × ' + P.spare : '');
}
let toastT; function toast(t) { const e = $('toast'); e.textContent = t; e.classList.add('on'); clearTimeout(toastT); toastT = setTimeout(() => e.classList.remove('on'), 750); }

let last = performance.now();
function frame(now) {
  requestAnimationFrame(frame);
  let dt = Math.min(.05, (now - last) / 1000); last = now;
  if (state === 'pause') return;
  time += dt;
  if (state === 'play') { readSteer(dt); const n = Math.ceil(dt / .009); for (let i = 0; i < n && state === 'play'; i++) step(dt / n); extend(); hudDraw(); }
  if (state === 'end') dt = 0;
  placeTyre(state === 'menu' ? 0 : dt);
  if (state === 'menu') spinG.rotation.y = calm ? 0 : -time * 3;
  placeCam(dt); far.position.set(tyre.position.x, 0, tyre.position.z);
  for (const it of items) if (it.g && 'bolt pump spare'.includes(it.type)) it.body.rotation.y = time * 3 + it.s; else if (it.type === 'wreck' && it.g) it.body.rotation.z = Math.sin(time * 9 + it.ph) * .05;
  for (const b of bits) if (b.visible) { const u = b.userData; u.t -= dt; u.v.y -= 16 * dt; b.position.addScaledVector(u.v, dt); b.scale.setScalar(Math.max(.01, u.t * 1.6)); b.rotation.x += dt * 9; if (u.t <= 0) b.visible = false; }
  renderer.render(scene, cam);
}

// ───────── Commandes ─────────
const keys = {}; let mode = store.get('mode', 'touch'), tilt = 0, drag = null;
function readSteer(dt) {
  let t = (keys.ArrowRight || keys.KeyD ? 1 : 0) - (keys.ArrowLeft || keys.KeyA || keys.KeyQ ? 1 : 0);
  if (!t) t = mode === 'tilt' ? clamp(tilt / 22, -1, 1) : drag ? clamp((drag.x - drag.x0) / 55, -1, 1) : 0;
  steer += (t - steer) * Math.min(1, dt * 14);
}
addEventListener('keydown', e => {
  if (e.target.closest?.('button') && (e.code === 'Space' || e.code === 'Enter')) return;
  if (/^(Arrow|Space)/.test(e.code)) e.preventDefault(); if (e.repeat) return; keys[e.code] = true;
  if (e.code === 'Space') P.ground ? jump() : trick(steer < 0 ? 'left' : 'right');
  if (e.code === 'ArrowUp' || e.code === 'KeyW' || e.code === 'KeyZ') P.ground ? jump() : trick('flip');
  if (e.code === 'ArrowDown' || e.code === 'KeyS') slam();
  if (e.code === 'KeyX' || e.code === 'KeyE') trick('back');
  if (e.code === 'Escape' || e.code === 'KeyP') state === 'play' ? pause() : state === 'pause' && resume();
});
addEventListener('keyup', e => { keys[e.code] = false; });
const cv = $('c');
// Un doigt : glisser = diriger, toucher = sauter, geste rapide en l'air = figure. Un 2e doigt peut sauter aussi.
const ptr = new Map();
cv.addEventListener('pointerdown', e => {
  if (state !== 'play') return; try { cv.setPointerCapture(e.pointerId); } catch { /* déjà relâché */ }
  const q = { x: e.clientX, y: e.clientY, x0: e.clientX, y0: e.clientY, t: e.timeStamp, sx: e.clientX, sy: e.clientY, st: e.timeStamp, done: false };
  ptr.set(e.pointerId, q); if (!drag) drag = q; else jump();
});
cv.addEventListener('pointermove', e => {
  const q = ptr.get(e.pointerId); if (!q) return; q.x = e.clientX; q.y = e.clientY;
  if (Math.abs(q.x - q.x0) > 75) q.x0 = q.x - Math.sign(q.x - q.x0) * 75; // le centre suit le doigt
  if (e.timeStamp - q.st > 160) { q.sx = q.x; q.sy = q.y; q.st = e.timeStamp; q.done = false; }
  const dx = q.x - q.sx, dy = q.y - q.sy; if (q.done || Math.hypot(dx, dy) < 38) return;
  if (P.ground) { if (dy < -38 && -dy > Math.abs(dx)) { q.done = true; jump(); } }
  else { q.done = true; if (Math.abs(dx) > Math.abs(dy)) trick(dx < 0 ? 'left' : 'right'); else dy < 0 ? trick('flip') : slam(); }
});
const up = e => {
  const q = ptr.get(e.pointerId); if (!q) return; ptr.delete(e.pointerId);
  if (e.type === 'pointerup' && drag === q && e.timeStamp - q.t < 220 && Math.hypot(q.x - q.sx, q.y - q.sy) < 14 && !q.done) jump();
  if (drag === q) drag = ptr.values().next().value ?? null;
};
cv.addEventListener('pointerup', up); cv.addEventListener('pointercancel', up);
const onTilt = e => {
  if (e.gamma == null) return; tiltSeen = true;
  const a = screen.orientation?.angle ?? window.orientation ?? 0;
  tilt = a === 90 ? e.beta : a === 270 || a === -90 ? -e.beta : e.gamma;
};
let tiltSeen = false, tiltOn = false;
async function askTilt() {
  try {
    const D = window.DeviceOrientationEvent; if (!D) return false;
    if (D.requestPermission && await D.requestPermission() !== 'granted') return false;
    if (!tiltOn) { addEventListener('deviceorientation', onTilt); tiltOn = true; }
    await new Promise(r => setTimeout(r, 500)); return tiltSeen;
  } catch { return false; }
}
const HELP = {
  touch: matchMedia('(pointer:coarse)').matches
    ? 'Glisse le doigt pour diriger, touche pour sauter. En l’air, balaie pour faire une figure, vers le bas pour écraser une épave.'
    : 'Flèches pour diriger, espace pour sauter. En l’air : haut, espace ou X pour une figure, bas pour écraser une épave.',
  tilt: 'Penche le téléphone pour diriger, touche pour sauter. En l’air, balaie pour faire une figure, vers le bas pour écraser une épave.'
};
function showMode(msg) { document.querySelectorAll('[data-m]').forEach(b => b.setAttribute('aria-pressed', b.dataset.m === mode)); $('help').textContent = msg || HELP[mode]; }
document.querySelectorAll('[data-m]').forEach(b => b.onclick = async () => {
  mode = b.dataset.m; showMode();
  if (mode === 'tilt' && !await askTilt()) { mode = 'touch'; showMode('Inclinaison indisponible ici : il faut un téléphone et le site ouvert directement dans le navigateur. Tu joues au doigt.'); }
  store.set('mode', mode);
});

// ───────── Son ─────────
let ac, sound = store.get('sound', true);
function beep(f, d, type, f2 = f, vol = .07) {
  if (!sound || !ac) return; const o = ac.createOscillator(), g = ac.createGain(), t = ac.currentTime;
  o.type = type; o.frequency.setValueAtTime(f, t); o.frequency.exponentialRampToValueAtTime(f2, t + d); g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(.0001, t + d);
  o.connect(g).connect(ac.destination); o.start(t); o.stop(t + d);
}
const showSnd = () => { $('snd').textContent = 'Son : ' + (sound ? 'oui' : 'non'); };
$('snd').onclick = () => { sound = !sound; store.set('sound', sound); showSnd(); };

// ───────── Écrans ─────────
async function start() {
  try { ac ??= new AudioContext(); ac.resume(); } catch { /* pas de son */ }
  if (mode === 'tilt' && !tiltSeen && !await askTilt()) { mode = 'touch'; showMode(); toast('Commandes au doigt'); }
  document.activeElement?.blur(); ptr.clear(); drag = null; reset(); $('menu').hidden = $('end').hidden = $('stop').hidden = true; $('hud').hidden = false; state = 'play';
}
function pause() { if (state !== 'play') return; state = 'pause'; $('stop').hidden = false; }
function resume() { ptr.clear(); drag = null; $('stop').hidden = true; state = 'play'; document.activeElement?.blur(); }
function menu() { reset(); state = 'menu'; $('hud').hidden = $('end').hidden = $('stop').hidden = true; $('menu').hidden = false; }
$('play').onclick = $('again').onclick = start; $('pause').onclick = pause; $('resume').onclick = resume; $('quit').onclick = $('home').onclick = menu;
addEventListener('blur', () => { for (const k in keys) keys[k] = false; });
document.addEventListener('visibilitychange', () => document.hidden && pause());

showMode(); showSnd(); menu(); $('play').disabled = false; $('play').textContent = 'Jouer'; requestAnimationFrame(frame);
if (location.hostname.endsWith('github.io') && 'serviceWorker' in navigator) navigator.serviceWorker.register('sw.js').catch(() => {});
// Accès pour les tests automatiques
window.jeu = { P, step, extend, at, jump, trick, start, get items() { return items; }, get state() { return state; }, set steer(v) { steer = v; } };
