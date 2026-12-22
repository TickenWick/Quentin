import * as T from './three.module.min.js';

// ───────── Réglages faciles à modifier ─────────
const V0 = 22, VMAX = 42, VBOOST = 17;        // vitesses (m/s) : départ, maximum, turbo
const GRAV = 30, JUMP = 11.5;                 // gravité et force du saut
const TIME0 = 30, GATE = 14;                  // chrono de départ ; écart entre deux portiques (en secondes de course)
const BONUS0 = 14, BONUS1 = 7;                // secondes gagnées à un portique : au début, puis en difficulté maximale
const FALL = 2, STRONG = 6;                   // secondes perdues en tombant, durée du pneu géant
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
const paint = (w, h, f) => { const c = document.createElement('canvas'); c.width = w; c.height = h; f(c.getContext('2d')); const t = new T.CanvasTexture(c); t.colorSpace = T.SRGBColorSpace; return t; };
scene.background = paint(4, 256, c => { const g = c.createLinearGradient(0, 0, 0, 256); g.addColorStop(0, '#0560d8'); g.addColorStop(.32, '#1c93f0'); g.addColorStop(.5, '#7fdcf8'); c.fillStyle = g; c.fillRect(0, 0, 4, 256); });
scene.fog = new T.Fog(0x2fb0a0, 120, 330);
// Pavés gris et mauves dessinés à la volée
const cobble = paint(512, 512, c => {
  c.fillStyle = '#b9b7b4'; c.fillRect(0, 0, 512, 512);
  const cols = ['#8b8d90', '#7f8386', '#97979a', '#8a7f97', '#7a6f90', '#94808a', '#868a86'];
  for (let y = 0; y < 8; y++) { let x = y % 2 ? -30 : 0; const x0 = x; while (x < x0 + 512) { let w = 50 + Math.random() * 70; if (x0 + 512 - x - w < 45) w = x0 + 512 - x; for (const o of [0, 512]) { c.fillStyle = cols[(y * 5 + Math.round(x)) % 7]; c.beginPath(); c.roundRect(x + o + 4, y * 64 + 4, w - 8, 56, 11); c.fill(); c.fillStyle = '#ffffff1c'; c.beginPath(); c.roundRect(x + o + 8, y * 64 + 7, w - 18, 16, 8); c.fill(); } x += w; } }
  for (const e of [0, 512]) for (let i = 0; i < 4; i++) { c.fillStyle = '#6d62b8d8'; c.beginPath(); c.ellipse(e, i * 128 + 64, 58, 60, 0, 0, 7); c.fill(); }
});
cobble.wrapS = cobble.wrapT = T.RepeatWrapping; cobble.anisotropy = 8;
const cam = new T.PerspectiveCamera(62, 1, 0.1, 900);
scene.add(new T.HemisphereLight(0xffffff, 0x5a8a6a, 2.3));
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
  rust: mat(0xb5552a), plum: mat(0x8a3fa0), teal: mat(0x1c8f86), tree: mat(0x1f8a24), tree2: mat(0x2c9e2a), trunk: mat(0xb0683a),
  stone: mat(0xb9a6c4), glow: new T.MeshBasicMaterial({ color: 0x35f0ff }), road: new T.MeshLambertMaterial({ vertexColors: true, side: T.DoubleSide }), cob: new T.MeshLambertMaterial({ map: cobble, side: T.DoubleSide }),
  tot: mat(0xe0182c), totd: mat(0x9c0f22), wood: mat(0xb8642a), gold: mat(0xffa91a), gold2: mat(0xffc93a), grass: mat(0x3fae2a), earth: mat(0x9a5a3a), lime: mat(0x4fd81e, { emissive: 0x1f7a00 })
};
const box = (w, h, d, m, x = 0, y = 0, z = 0) => { const o = new T.Mesh(new T.BoxGeometry(w, h, d), m); o.position.set(x, y, z); return o; };
const mesh = (g, m, x = 0, y = 0, z = 0) => { const o = new T.Mesh(g, m); o.position.set(x, y, z); return o; };

// Décor lointain qui suit le joueur
const far = new T.Group(); scene.add(far);
const GY = -18;
const ground = mesh(new T.CircleGeometry(700, 40), mat(0x12964a), 0, GY, 0); ground.rotation.x = -Math.PI / 2; far.add(ground);
const spots = paint(256, 128, c => { c.fillStyle = '#ffffff'; c.fillRect(0, 0, 256, 128); c.fillStyle = '#7fb09a'; for (let i = 0; i < 46; i++) { c.beginPath(); c.ellipse(rnd(0, 256), rnd(20, 128), rnd(3, 8), rnd(2, 6), 0, 0, 7); c.fill(); } });
for (let i = 0; i < 26; i++) { // collines rondes
  const a = i / 26 * 6.283, r = rnd(270, 390), k = rnd(38, 72), m = mesh(new T.SphereGeometry(k, 28, 18), new T.MeshLambertMaterial({ color: pick([0x119a50, 0x18a85e, 0x0f8d50]), map: spots, fog: false }), Math.sin(a) * r, GY - 6, Math.cos(a) * r);
  m.scale.y = rnd(.95, 1.75); m.rotation.y = rnd(0, 6); far.add(m);
}
for (let i = 0; i < 16; i++) {
  const a = i / 16 * 6.283 + rnd(0, .3), c = new T.Group();
  for (let k = 0; k < 4; k++) { const p = mesh(new T.SphereGeometry(rnd(9, 17), 18, 12), new T.MeshBasicMaterial({ color: 0xffffff, fog: false }), k * 15 - 22, rnd(-2, 4), 0); p.scale.y = .55; c.add(p); }
  c.position.set(Math.sin(a) * 400, rnd(62, 135), Math.cos(a) * 400); c.rotation.y = a; far.add(c);
}

// ───────── Le pneu ─────────
const tyre = new T.Group(), trickG = new T.Group(), spinG = new T.Group();
{
  const rub = mat(0x34343a), dark = mat(0x232328), hub = mat(0x1787e0), cyan = mat(0x7fe0ee), bolt = mat(0x5a55b0);
  const pts = [[.42, -.5], [.6, -.56], [.78, -.52], [.86, -.38], [.86, .38], [.78, .52], [.6, .56], [.42, .5]].map(p => new T.Vector2(...p));
  spinG.add(new T.Mesh(new T.LatheGeometry(pts, 22), rub));
  for (let i = 0; i < 14; i++) { // pavés de gomme en biais, séparés par de fines rainures
    const a = i / 14 * 6.283, h = new T.Group(), b = box(.07, .98, .33, dark, .865, 0, 0); b.rotation.x = .2; h.add(b); h.rotation.y = -a; spinG.add(h);
  }
  for (const s of [-1, 1]) {
    const dome = mesh(new T.SphereGeometry(.5, 18, 10), cyan, 0, s * .5, 0); dome.scale.y = .42; spinG.add(dome);
    const band = mesh(new T.SphereGeometry(.505, 18, 10), hub, 0, s * .5, 0); band.scale.set(.42, .46, 1); band.rotation.y = .6; spinG.add(band);
    for (let i = 0; i < 4; i++) { const a = i / 4 * 6.283 + .2; spinG.add(mesh(new T.SphereGeometry(.06, 8, 6), bolt, Math.cos(a) * .36, s * .645, Math.sin(a) * .36)); }
  }
  const ax = new T.Group(); ax.rotation.z = Math.PI / 2; ax.add(spinG);
  trickG.add(ax); tyre.add(trickG); scene.add(tyre);
}
const shadow = mesh(new T.CircleGeometry(.7, 20), new T.MeshBasicMaterial({ color: 0x140a24, transparent: true, opacity: .45, depthWrite: false }));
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
const safeCurv = m => gen.yaw > .5 ? -m : gen.yaw < -.5 ? m : pick([-m, m]);
function corner(a, w) { for (let i = 0; i < 3; i++) { gen.w = lerp(gen.w, w, .5); sample(0, a / 3 / DS, gen.w, false); } }
function section() {
  if (headS() > gen.gate) { // portique-horloge
    const v = Math.min(VMAX, V0 + headS() / 130); run(14, {}); add('gate', headS() - 14, 0); items.at(-1).w = gen.w; gen.gate = headS() + v * GATE; return;
  }
  const s0 = headS(), d = clamp(s0 / 3500, 0, 1), v = Math.min(VMAX, V0 + s0 / 130), w = lerp(5.6, 4.1, d);
  const kind = s0 < 70 ? 'droit' : pick(['droit', 'coin', 'coin', 'coin', 'zigzag', 'tremplin', 'tremplin', 'trou', 'dalles', 'etroit', 'mur', 'mur', 'mur']);
  if (kind === 'droit') { run(20, { w, slope: safeSlope(.03) }); fill(s0, headS(), w, d); }
  if (kind === 'coin') { // écrous à la corde : couper l'angle rapporte
    const a = safeCurv(rnd(.45, lerp(.6, .85, d))), m = headS(); corner(a, w + .6);
    for (let i = -1; i < 3; i++) add('bolt', m + 1 + i * 4, -Math.sign(a) * (w - 1.7));
    if (Math.random() < .35 + d * .4) add('totem', m + 9, Math.sign(a) * (w - 1.6));
    run(Math.round(v * .5), { w }); fill(m + 14, headS(), w, d);
  }
  if (kind === 'zigzag') { const a = safeCurv(.5); corner(a, w + .5); run(Math.round(v * .36), { w }); corner(-a, w + .5); run(Math.round(v * .36), { w }); corner(-a * .8, w + .5); const m = headS(); run(16, { w }); fill(m, headS(), w, d); }
  if (kind === 'mur') for (let k = Math.random() < .3 + d * .5 ? 2 : 1; k--;) { // rangée de totems sur toute la largeur : il faut sauter
    run(Math.round(v * .42), { w }); const m = headS(), n = Math.floor(gen.w * 2 / 1.8), hole = Math.random() < .3 - d * .2 ? Math.floor(rnd(0, n)) : -1;
    for (let i = 0; i < n; i++) if (i !== hole) { add('totem', m, (i - (n - 1) / 2) * 1.8); items.at(-1).wall = true; }
    if (Math.random() < .35) add('ring', m + v * .16, 0, 3.4); run(Math.round(v * .42), { w });
  }
  if (kind === 'etroit') { run(26, { w: 2.7 }); const e = headS(); for (let s = s0 + 14; s < e - 6; s += 5) add('bolt', s, 0); add('silver', e - 3, 0); run(6, { w }); }
  if (kind === 'tremplin') {
    run(9, { w }); if (Math.random() < .55) add('boost', headS() - 6, rnd(-1.5, 1.5));
    for (let i = 0; i < 5; i++) sample(.3, 0, gen.w, false);
    const lip = headS(), n = Math.ceil(v * .42 / DS);
    for (let i = 0; i < n; i++) sample(-2.4 / (n * DS), 0, gen.w, i > 0);
    if (Math.random() < .7) add('ring', lip + v * .2, 0, 3.6); else for (let i = 1; i < 6; i++) add(i === 3 ? 'silver' : 'bolt', lip + i * v * .11, 0, 2.6 + Math.sin(i / 6 * 3.14) * 1.7);
    const m = headS(); run(18, { w: w + .6 }); fill(m + 12, headS(), w, d);
  }
  if (kind === 'trou' || kind === 'dalles') for (let k = kind === 'trou' ? 1 : 3; k--;) { // grandes dalles séparées par des vides
    run(9, { w }); const n = Math.ceil(v * (kind === 'trou' ? .36 : .28) / DS), lip = headS();
    add('sign', lip - 14, -w - 1); add('sign', lip - 14, w + 1);
    for (let i = 0; i < n; i++) sample(-.06, 0, gen.w, i > 0);
    if (Math.random() < .5) add('silver', lip + n, 0, 1.8); run(k ? Math.round(v * .5) : 14, { w: w + .4 });
  }
}
function fill(a, b, w, d) {
  for (let s = a + 12; s < b - 6; s += lerp(17, 12, d)) {
    const x = rnd(-w + 1.3, w - 1.3), r = Math.random();
    if (r < .33 + d * .2) add('totem', s, x, 0, Math.random() < d * .7);
    else if (r < .7) for (let i = 0; i < 4; i++) add('bolt', s + i * 2.4, x);
    else if (r < .84) add('pump', s, x);
    else if (r < .95) add('boost', s, x);
  }
}
const G = {
  nut: new T.TorusGeometry(.42, .17, 4, 6), cyl: new T.CylinderGeometry(.32, .32, .9, 12), cap: new T.CylinderGeometry(.13, .13, .3, 8),
  arrow: (() => { const s = new T.Shape(); s.moveTo(-1.1, -.5); s.lineTo(0, .5); s.lineTo(1.1, -.5); s.lineTo(1.1, .1); s.lineTo(0, 1.1); s.lineTo(-1.1, .1); return new T.ShapeGeometry(s); })(),
  tree: new T.IcosahedronGeometry(3, 1), trunk: new T.CylinderGeometry(.55, .85, 5, 7), isle: new T.CylinderGeometry(3.2, 3.2, .7, 9), soil: new T.CylinderGeometry(3, 1.6, 2.4, 9),
  eye: new T.TorusGeometry(.17, .06, 6, 12), pupil: new T.SphereGeometry(.1, 8, 6), ring: new T.TorusGeometry(3, .42, 6, 12), knob: new T.CylinderGeometry(.75, .75, 1, 8)
};
const bakeMat = new T.MeshLambertMaterial({ vertexColors: true, flatShading: true, side: T.DoubleSide });
function bake(g) {
  const p = [], c = [], v = new T.Vector3(), P0 = g.position.clone(), S0 = g.scale.clone(); g.position.set(0, 0, 0); g.scale.setScalar(1); g.updateMatrixWorld(true);
  g.traverse(o => { if (!o.isMesh) return; const q = o.geometry.index ? o.geometry.toNonIndexed() : o.geometry, a = q.attributes.position, k = o.material.color; for (let i = 0; i < a.count; i++) { v.fromBufferAttribute(a, i).applyMatrix4(o.matrixWorld); p.push(v.x, v.y, v.z); c.push(k.r, k.g, k.b); } });
  const q = new T.BufferGeometry(); q.setAttribute('position', new T.Float32BufferAttribute(p, 3)); q.setAttribute('color', new T.Float32BufferAttribute(c, 3)); q.computeVertexNormals();
  const m = new T.Mesh(q, bakeMat); m.position.copy(P0); m.scale.copy(S0); return m;
}
const protos = {};
function make(it) { if (it.type === 'gate') return bake(build.gate(it)); return (protos[it.type] ??= bake(build[it.type](it))).clone(); }
let flowerProto;
function flower() {
  if (!flowerProto) {
    const o = new T.Group(); o.add(mesh(new T.CylinderGeometry(.55, .35, .8, 8), M.totd), mesh(new T.CylinderGeometry(.65, .65, .2, 8), M.tot, 0, .45, 0), box(.12, 1.3, .12, M.tree2, 0, 1.1));
    for (let i = 0; i < 5; i++) { const a = i / 5 * 6.283, q = mesh(new T.SphereGeometry(.42, 8, 6), M.white, Math.sin(a) * .55, 2.2 + Math.cos(a) * .55, 0); q.scale.z = .35; o.add(q); }
    o.add(mesh(new T.SphereGeometry(.34, 8, 6), M.gold2, 0, 2.2, -.1)); flowerProto = bake(o);
  }
  return flowerProto.clone();
}
let treeProtos;
function tree() {
  treeProtos ??= [M.tree, M.tree2].map((m, i) => { const o = new T.Group(), t = mesh(G.tree, m, 0, 7, 0); t.scale.set(1.15, .85, 1.05); t.rotation.y = i; o.add(mesh(G.isle, M.grass), mesh(G.soil, M.earth, 0, -1.5, 0), mesh(G.trunk, M.trunk, 0, 2.6, 0), t); return bake(o); });
  return pick(treeProtos).clone();
}
const build = {
  bolt() { const g = new T.Group(); g.add(new T.Mesh(G.nut, M.gold)); g.position.y = .9; g.scale.setScalar(1.35); return g; },
  silver() { const g = new T.Group(); g.add(new T.Mesh(G.nut, M.steel)); g.position.y = .95; g.scale.setScalar(1.6); return g; },
  pump() { const g = new T.Group(); g.add(new T.Mesh(G.cyl, M.blue), mesh(G.cap, M.steel, 0, .6, 0), box(.7, .14, .14, M.red, 0, .78, 0), box(.67, .22, .67, M.white)); g.scale.setScalar(1.35); g.position.y = 1.1; return g; },
  boost() { const g = new T.Group(); g.add(box(1.5, 1.5, 1.5, M.lime)); for (const y of [-.55, .1]) { const a = mesh(G.arrow, M.white, 0, y + .1, -.77); a.scale.setScalar(.5); a.material.side = T.DoubleSide; g.add(a); } g.position.y = 1; return g; },
  ring() { const g = new T.Group(); g.add(new T.Mesh(G.ring, M.gold)); for (let i = 0; i < 4; i++) { const a = Math.PI / 4 + i * Math.PI / 2, k = mesh(G.knob, M.gold2, Math.cos(a) * 3.5, Math.sin(a) * 3.5, 0); k.rotation.x = Math.PI / 2; g.add(k); } return g; },
  gate(it) {
    const g = new T.Group(), w = it.w + .5;
    for (const s of [-1, 1]) { g.add(box(.45, 7.6, .45, M.wood, s * w, 2.6), mesh(new T.IcosahedronGeometry(.5, 1), M.gold2, s * w, 6.7, 0)); const b = box(w * 1.06, .9, .6, M.wood, s * w * .5, 6.1); b.rotation.z = -s * .13; g.add(b); }
    const c = new T.Group(); c.position.set(0, 6.5, -.45); c.scale.setScalar(1.25);
    for (const [r, m, z] of [[1, M.gold, 0], [.8, M.white, -.1]]) { const d = mesh(new T.CylinderGeometry(r, r, .25, 20), m, 0, 0, z); d.rotation.x = Math.PI / 2; c.add(d); }
    const h1 = box(.12, .6, .08, M.ink, 0, .25, -.27), h2 = box(.45, .12, .08, M.ink, -.18, 0, -.27); c.add(h1, h2); g.add(c); return g;
  },
  sign() { const g = new T.Group(); g.add(box(.25, 2.6, .25, M.wood, 0, 1.3), box(1.5, 1.5, .15, M.yel, 0, 3), box(.22, .7, .2, M.ink, 0, 3.15), box(.22, .22, .2, M.ink, 0, 2.6)); return g; },
  totem() { // totem grimaçant, tourné vers le joueur (−z)
    const g = new T.Group();
    g.add(box(1.75, .5, 1.5, M.tot, 0, .25), box(1.45, 1.75, 1.2, M.tot, 0, 1.3), box(1.6, .3, 1.35, M.totd, 0, 2.25), box(.34, .6, .4, M.totd, 0, 1.4, -.7));
    for (const s of [-1, 1]) {
      g.add(mesh(G.eye, M.white, s * .42, 1.62, -.62), mesh(G.pupil, M.ink, s * .42, 1.62, -.6));
      const b = box(.55, .15, .2, M.totd, s * .38, 1.93, -.64); b.rotation.z = s * .4; g.add(b, box(.24, .24, .1, M.white, s * .55, .92, -.62));
    }
    g.add(box(1.1, .34, .1, M.white, 0, .78, -.62), box(1.1, .05, .04, M.totd, 0, .78, -.68)); for (let i = -2; i < 3; i++) g.add(box(.05, .34, .04, M.totd, i * .21, .78, -.68));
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

const RED = [.78, .16, .14], RED2 = [.56, .07, .08], PINK = [.62, .25, .22], PINK2 = [.42, .14, .13], WOOD = [.36, .14, .06], WOOD2 = [.22, .08, .04], EDGE = [1, .5, .05];
function makeChunk(c) {
  const g = new T.Group(), pos = [], col = [], rp = [], uv = [], i0 = c * CH - base;
  const v = (p, x, y) => [p.x - Math.cos(p.yaw) * x, p.y + y, p.z + Math.sin(p.yaw) * x];
  const quad = (A, B, Cc, D, color) => { pos.push(...A, ...B, ...Cc, ...B, ...D, ...Cc); for (let k = 0; k < 6; k++) col.push(...color); };
  const face = p => { // bout de piste en planches
    quad(v(p, -p.w, .25), v(p, p.w, .25), v(p, -p.w + .6, -1), v(p, p.w - .6, -1), WOOD); quad(v(p, -p.w + .6, -1), v(p, p.w - .6, -1), v(p, -p.w + 1.2, -2.2), v(p, p.w - 1.2, -2.2), WOOD2);
  };
  for (let i = 0; i < CH; i++) {
    const a = path[i0 + i], b = path[i0 + i + 1], n = c * CH + i;
    if (b.gap) { if (!a.gap) face(a); continue; }
    if (a.gap) face(a);
    const edge = path[i0 + i + 2]?.gap, k = edge ? EDGE : (n >> 1) % 2 ? RED : RED2, t1 = (n % 4) / 4, t2 = t1 + .25;
    rp.push(...v(a, -a.w, 0), ...v(a, a.w, 0), ...v(b, -b.w, 0), ...v(a, a.w, 0), ...v(b, b.w, 0), ...v(b, -b.w, 0));
    uv.push(0, t1, 1, t1, 0, t2, 1, t1, 1, t2, 0, t2);
    for (const s of [-1, 1]) {
      quad(v(a, s * a.w, .28), v(a, s * (a.w - .9), .28), v(b, s * b.w, .28), v(b, s * (b.w - .9), .28), k);
      quad(v(a, s * (a.w - .9), .28), v(a, s * (a.w - .9), 0), v(b, s * (b.w - .9), .28), v(b, s * (b.w - .9), 0), RED2);
      quad(v(a, s * a.w, .28), v(a, s * (a.w - .5), -1.7), v(b, s * b.w, .28), v(b, s * (b.w - .5), -1.7), (n >> 1) % 2 ? PINK : PINK2);
    }
  }
  const mk = (p, extra, m) => { const q = new T.BufferGeometry(); q.setAttribute('position', new T.Float32BufferAttribute(p, 3)); q.setAttribute(...extra); q.computeVertexNormals(); g.add(new T.Mesh(q, m)); return q; };
  const geos = [mk(pos, ['color', new T.Float32BufferAttribute(col, 3)], M.road), mk(rp, ['uv', new T.Float32BufferAttribute(uv, 2)], M.cob)];
  for (let i = 0; i < 9; i++) { // arbres sur îlots flottants
    const q = path[i0 + Math.floor(rnd(0, CH))], o = tree(), k = rnd(.8, 1.35), near = i < 4;
    put(o.position, q, pick([-1, 1]) * (near ? rnd(q.w + 5.5, 19) : rnd(20, 70)), q.y - (near ? rnd(1.5, 4) : rnd(3, 11)));
    o.rotation.y = rnd(0, 6); o.scale.setScalar(k); g.add(o);
  }
  if (Math.random() < .5) for (const x of [-1, 1]) for (let i = 0; i < 2; i++) {
    const q = path[i0 + 6 + i * 5], o = flower(); put(o.position, q, x * (q.w + 1.8), q.y + .2); o.rotation.y = q.yaw; o.scale.setScalar(1.15); g.add(o);
  }
  scene.add(g); return { c, g, geo: { dispose() { geos.forEach(q => q.dispose()); } } };
}
function extend() {
  const c0 = Math.max(0, Math.floor(P.s / DS / CH) - 1), c1 = c0 + AHEAD;
  while (base + path.length < (c1 + 1) * CH + 3) section();
  for (let c = (chunks.at(-1)?.c ?? c0 - 1) + 1; c <= c1; c++) chunks.push(makeChunk(c));
  while (chunks[0].c < c0) { const k = chunks.shift(); scene.remove(k.g); k.geo.dispose(); }
  const cut = c0 * CH - base - 4; if (cut > 60) { path.splice(0, cut); base += cut; }
  for (const it of items) if (!it.g && it.s < (c1 + 1) * CH * DS) {
    it.g = new T.Group(); it.body = make(it); it.g.add(it.body); const p = at(it.s);
    put(it.g.position, p, it.x, p.y + it.h); it.g.rotation.set(0, p.yaw, 0); scene.add(it.g);
  }
  items = items.filter(it => { const keep = it.s > P.s - 14 && it.on !== null; if (!keep && it.g) { scene.remove(it.g); if (it.type === 'gate') it.body.geometry.dispose(); } return keep; });
}

// ───────── Partie ─────────
const P = {}; let state = 'menu', steer = 0;
function reset() {
  chunks?.forEach(k => { scene.remove(k.g); k.geo.dispose(); }); items?.forEach(i => i.g && scene.remove(i.g));
  path = []; base = 0; chunks = []; items = []; gen = { x: 0, y: 0, z: 0, yaw: 0, w: 5.4, gate: V0 * GATE };
  path.push({ x: 0, y: 0, z: 0, yaw: 0, w: 5.4, gap: false, curv: 0 });
  Object.assign(P, { s: 16, x: 0, vx: 0, y: 0, vy: 0, v: 14, ground: true, falling: false, time: TIME0, strong: 0, rings: 0, boost: 0, inv: 0, trick: null, pend: 0, combo: 0, slam: false,
    score: 0, bolts: 0, tricks: 0, smashed: 0, spin: 0, lean: 0, wob: 0, dead: 0, airT: 0, roll: 0 });
  steer = 0; run(12); extend(); placeTyre(0); camSnap = true; hudDraw();
}
const NAMES = { flip: 'FLIP', back: 'BACKFLIP', left: 'SPIN', right: 'SPIN' };
function jump() {
  if (state !== 'play' || P.falling || P.dead) return;
  if (P.ground) { P.vy = Math.max(P.vy, 0) + JUMP; P.ground = false; P.airT = 0; toast('JUMP'); beep(240, .16, 'sine', 520); }
}
function trick(k) {
  if (state !== 'play' || P.ground || P.falling || P.trick || P.dead) return;
  P.trick = { k, t: 0 }; beep(420, .2, 'triangle', 900);
}
function slam() { if (state === 'play' && !P.ground && !P.falling && !P.trick) { P.slam = true; P.vy = -26; } }
function hurt(k) { P.v *= k; P.inv = 1.1; P.wob = 1; beep(120, .3, 'sawtooth', 50); }
function rescue() { // remet le pneu sur la piste, contre quelques secondes
  let s = P.s + 4; while (at(s).gap || at(s + 6).gap || at(s - 3).gap) s += DS;
  const p = at(s);
  Object.assign(P, { s, x: 0, vx: 0, y: p.y + 4, vy: 0, ground: false, falling: false, airT: 0, inv: 1.8, trick: null, pend: 0, combo: 0, slam: false, boost: 0, v: V0 * .6, time: Math.max(0, P.time - FALL) });
  toast('Tombé ! −' + FALL + ' s'); beep(300, .5, 'sawtooth', 60);
}
const tmp = new T.Vector3();
function step(dt) {
  if (P.dead) { P.dead += dt; if (P.falling || !P.ground) { P.vy -= GRAV * dt; P.y += P.vy * dt; const q = at(P.s); if (!P.falling && !q.gap && P.y < q.y) { P.y = q.y; P.ground = true; } } else { P.v *= 1 - 3 * dt; P.s += P.v * dt; } if (P.dead > 1.3) finish(); return; }
  P.time -= dt; if (P.time <= 0) { P.time = 0; P.dead = .001; toast('Temps écoulé !'); beep(300, .8, 'sawtooth', 40); return; }
  if (P.time < 5.05 && Math.ceil(P.time) !== P.tick) { P.tick = Math.ceil(P.time); beep(660, .08, 'square', 660, .04); }
  const p0 = at(P.s), target = Math.min(VMAX, V0 + P.s / 130) + (P.boost > 0 ? VBOOST : 0) - (P.ground ? p0.slope * 14 : 0);
  P.v += (target - P.v) * Math.min(1, dt * (P.boost > 0 ? 3 : 1.1));
  P.boost = Math.max(0, P.boost - dt); P.strong = Math.max(0, P.strong - dt); P.inv = Math.max(0, P.inv - dt); P.wob = Math.max(0, P.wob - dt * 1.4);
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
    if (P.falling && P.y < p.y - 9) { rescue(); return; }
  }
  if (P.trick) {
    P.trick.t += dt / .46;
    if (P.trick.t >= 1) { P.combo++; P.tricks++; P.pend += 150 * P.combo; toast(NAMES[P.trick.k] + (P.combo > 1 ? ' ×' + P.combo : '')); P.trick = null; }
  }
  P.score += P.v * dt * .5;
  for (const it of items) {
    if (!it.on || !it.g) continue;
    if (it.moving) { it.x = clamp(it.x0 + Math.sin(P.s / 16 + it.ph) * 2.6, -p.w + 1, p.w - 1); const q = at(it.s); put(it.g.position, q, it.x, q.y); }
    const ds = it.s - P.s; if (ds > 3 || ds < -2) continue;
    const dx = Math.abs(it.x - P.x), dy = P.y - (at(it.s).y + it.h), near = Math.abs(ds) < 1.5;
    if (it.type === 'totem') {
      if (Math.abs(ds) < 1.6 && dx < (it.wall ? 1.3 : 1.65) && Math.abs(dy) < 1.5) {
        if (P.boost > 0 || P.strong > 0 || P.slam) { P.smashed++; P.score += 200; smash(it); toast('Écrabouillé ! +200'); }
        else if (P.inv <= 0) { smash(it); toast('Aïe\u00a0!'); hurt(0); }
      } else if (ds < -1.7 && !it.passed && dx < 1 && dy >= 1.5) { it.passed = true; P.score += 75; toast('Par-dessus ! +75'); }
    } else if (it.type === 'gate') {
      if (ds < 0) { it.on = false; const b = Math.round(lerp(BONUS0, BONUS1, clamp(P.s / 7000, 0, 1))); P.time += b; toast('+' + b + ' secondes'); beep(520, .5, 'triangle', 1560); }
    } else if (it.type === 'ring') {
      if (ds < 0) { it.on = false; if (Math.hypot(P.x - it.x, dy + R) < 2.75) { P.rings++; P.score += 250; P.time += 1; toast('Dans l’anneau\u00a0! +250'); beep(700, .35, 'triangle', 1700); burst(tyre.position, 0xffc93a, 12, 8); } }
    } else if (near && it.type !== 'sign') {
      if (dx < 1.6 && Math.abs(dy) < 2) take(it);
    }
  }
}
function land(p) {
  P.y = p.y; P.ground = true; P.falling = false;
  if (P.trick && P.trick.t < .72) { toast('Figure ratée\u00a0!'); P.pend = 0; hurt(.5); }
  else if (P.pend) { P.score += P.pend; toast('Réception ! +' + P.pend); beep(520, .25, 'square', 1040); }
  if (P.airT > .4) { P.squash = 1; put(tmp, p, P.x, P.y + .1); burst(tmp, 0xd9c9ec, 6, 4); }
  if (P.slam) for (const it of items) if (it.type === 'totem' && it.on && it.g && it.s - P.s > -2 && it.s - P.s < 6 && Math.abs(it.x - P.x) < 3.5) { smash(it); P.smashed++; P.score += 200; toast('Écrabouillé ! +200'); }
  P.trick = null; P.pend = 0; P.combo = 0; P.slam = false;
}
function smash(it) { it.on = null; it.g.visible = false; tmp.copy(it.g.position); tmp.y += 1; burst(tmp, 0xe0182c, 12, 10); burst(tmp, 0xffc81a, 6, 9); beep(90, .3, 'square', 40); }
function take(it) {
  it.on = null; it.g.visible = false; tmp.copy(it.g.position); tmp.y += 1;
  if (it.type === 'bolt') { P.bolts++; P.score += 10; burst(tmp, 0xffc81a, 4, 4); beep(880, .09, 'square', 1200, .04); }
  if (it.type === 'silver') { P.bolts++; P.score += 50; burst(tmp, 0xdfe8f0, 6, 5); toast('+50'); beep(1100, .15, 'square', 1700, .05); }
  if (it.type === 'boost') { P.boost = 2.3; burst(tmp, 0x4fd81e, 10, 7); toast('Turbo\u00a0!'); beep(200, .5, 'sawtooth', 900); }
  if (it.type === 'pump') { P.strong = STRONG; burst(tmp, 0x1f8fe0, 8, 5); toast('Pneu géant\u00a0!'); beep(200, .4, 'sine', 800); }
}
function finish() {
  state = 'end'; const sc = Math.round(P.score), b = store.get('best', 0); if (sc > b) store.set('best', sc);
   $('total').textContent = sc.toLocaleString('fr');
  $('best').textContent = sc > b ? 'Nouveau record\u00a0!' : 'Record : ' + b.toLocaleString('fr');
  $('stats').innerHTML = [['Distance', Math.round(P.s - 16) + ' m'], ['Boulons', P.bolts], ['Figures', P.tricks], ['Anneaux', P.rings], ['Totems écrabouillés', P.smashed]].map(r => `<dt>${r[0]}</dt><dd>${r[1]}</dd>`).join('');
  $('hud').hidden = true; $('end').hidden = false; $('again').focus({ preventScroll: true });
}

// ───────── Affichage ─────────
let camSnap = true, camYaw = 0, time = 0; const camP = new T.Vector3(), look = new T.Vector3();
function placeTyre(dt) {
  const p = at(P.s), big = P.strong > 0 ? 1 + .4 * Math.min(1, P.strong * 2) : 1; P.big = lerp(P.big || 1, big, Math.min(1, dt * 8));
  P.squash = Math.max(0, (P.squash || 0) - dt * 5);
  const sq = 1 - P.squash * .2;
  put(tyre.position, p, P.x, P.y + R * sq * P.big);
  P.lean += (clamp(P.vx * .045, -.6, .6) - P.lean) * Math.min(1, dt * 9);
  tyre.rotation.set(0, p.yaw - P.vx * .025, 0);
  P.spin += P.v * dt / R; spinG.rotation.y = -P.spin;
  trickG.scale.set((1 + (1 - sq) * .8) * P.big, sq * P.big, P.big); trickG.rotation.set(0, 0, P.lean + Math.sin(time * 28) * P.wob * .3);
  if (P.trick) {
    const e = P.trick.t * P.trick.t * (3 - 2 * P.trick.t) * 6.283, k = P.trick.k;
    // un pneu tourne déjà sur lui-même : les saltos se font par le côté, les vrilles à plat
    if (k === 'flip') trickG.rotation.z += e; else if (k === 'back') trickG.rotation.z -= e; else trickG.rotation.y = (k === 'left' ? e : -e) * 2;
  }
  tyre.visible = state !== 'menu' && !(P.inv > 0 && !P.dead && Math.sin(time * 40) > .3);
  shadow.visible = !p.gap && !P.falling && Math.abs(P.x) < p.w && state !== 'menu';
  put(shadow.position, p, P.x, p.y + .13); shadow.rotation.set(-Math.PI / 2 - Math.atan(p.slope), 0, 0); shadow.scale.setScalar(clamp(1.1 - (P.y - p.y) * .12, .3, 1.1));
  if (P.boost > 0 && dt && Math.random() < .8) { tmp.copy(tyre.position); burst(tmp, pick([0x35f0ff, 0xffd21f, 0xffffff]), 1, 3); }
}
function placeCam(dt) {
  const p = at(P.s), tall = cam.aspect < 1, back = tall ? 8.6 : 6.3, up = tall ? 4 : 3.3;
  if (state === 'menu') { // vue d'ensemble derrière le logo
    const q = at(P.s + 40), a = calm ? 0 : Math.sin(time * .25) * 3; cam.position.set(p.x + a, p.y + 6, p.z - 6); cam.lookAt(q.x, q.y + 3, q.z); cam.fov = tall ? 70 : 54; cam.updateProjectionMatrix(); return;
  }
  const k = camSnap ? 1 : 1 - Math.exp(-dt * 7); camYaw = camSnap ? p.yaw : lerp(camYaw, p.yaw, k);
  const lat = P.x * .72, ty = Math.max(P.y, p.y - 3) * .6 + p.y * .4;
  tmp.set(p.x - Math.cos(p.yaw) * lat - Math.sin(camYaw) * back, 0, p.z + Math.sin(p.yaw) * lat - Math.cos(camYaw) * back);
  camP.x = tmp.x; camP.z = tmp.z; camP.y = camSnap ? ty + up : lerp(camP.y, ty + up, k);
  cam.position.copy(camP); if (!calm && P.wob > 0) cam.position.y += Math.sin(time * 50) * P.wob * .15;
  const q = at(P.s + 9); put(look, q, lat * .8, 0); look.y = lerp(p.y, q.y, .6) + (tall ? .9 : .7); cam.lookAt(look);
  const f = (tall ? 70 : 54) + (P.boost > 0 && !calm ? 12 : 0); cam.fov = camSnap ? f : lerp(cam.fov, f, dt * 4 > 1 ? 1 : dt * 4); cam.updateProjectionMatrix(); camSnap = false;
}
let hs = -1, ht = -1;
function hudDraw() {
  const sc = Math.round(P.score); if (sc !== hs) { $('score').textContent = sc.toLocaleString('fr'); hs = sc; }
  $('dist').textContent = Math.max(0, Math.round(P.s - 16)).toLocaleString('fr');
  const t = Math.ceil(P.time); if (t !== ht) { $('time').textContent = ht = t; $('time').className = t <= 5 ? 'num low' : 'num'; }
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
  for (const it of items) if (it.g && 'bolt silver pump'.includes(it.type)) it.body.rotation.y = time * 3 + it.s; else if (it.type === 'totem' && it.g) it.body.rotation.z = Math.sin(time * 9 + it.ph) * .05;
  for (const b of bits) if (b.visible) { const u = b.userData; u.t -= dt; u.v.y -= 16 * dt; b.position.addScaledVector(u.v, dt); b.scale.setScalar(Math.max(.01, u.t * 1.6)); b.rotation.x += dt * 9; if (u.t <= 0) b.visible = false; }
  renderer.render(scene, cam);
}

// ───────── Commandes ─────────
const keys = {}; let mode = store.get('mode', matchMedia('(pointer:coarse)').matches ? 'tilt' : 'touch'), tilt = 0, drag = null;
function readSteer(dt) {
  let t = (keys.ArrowRight || keys.KeyD ? 1 : 0) - (keys.ArrowLeft || keys.KeyA || keys.KeyQ ? 1 : 0);
  if (!t) t = mode === 'tilt' ? tilt : drag ? clamp((drag.x - drag.x0) / 55, -1, 1) : 0;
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
const IOS = /iPhone|iPad|iPod/.test(navigator.userAgent) || typeof window.DeviceMotionEvent?.requestPermission === 'function';
const onTilt = e => {
  const g = e.accelerationIncludingGravity; if (g?.x == null) return; tiltSeen = true;
  const a = (screen.orientation?.angle ?? window.orientation ?? 0) % 360, f = IOS ? 1 : -1;
  const right = (a === 90 ? -g.y : a === 270 || a === -90 ? g.y : a === 180 ? -g.x : g.x) * f / 9.81;
  tilt = Math.abs(right) < .025 ? 0 : clamp(right / .34, -1, 1);
};
let tiltSeen = false, tiltOn = false;
async function askTilt() { // iOS demande l'autorisation, et seulement après un toucher
  try {
    const D = window.DeviceMotionEvent; if (!D) return false;
    if (D.requestPermission && await D.requestPermission() !== 'granted') return false;
    if (!tiltOn) { addEventListener('devicemotion', onTilt); tiltOn = true; }
    await new Promise(r => setTimeout(r, 400)); return tiltSeen;
  } catch { return false; }
}
const HELP = {
  touch: matchMedia('(pointer:coarse)').matches
    ? 'Glisse le doigt pour diriger, touche pour sauter. En l’air, balaie pour faire une figure, vers le bas pour écraser un totem.'
    : 'Flèches pour diriger, espace pour sauter. En l’air : haut, espace ou X pour une figure, bas pour écraser un totem.',
  tilt: 'Penche l’iPhone pour diriger, touche pour sauter. En l’air, balaie pour faire une figure, vers le bas pour écraser un totem.'
};
function showMode(msg) { document.querySelectorAll('[data-m]').forEach(b => b.setAttribute('aria-pressed', b.dataset.m === mode)); $('help').textContent = msg || HELP[mode]; }
document.querySelectorAll('[data-m]').forEach(b => b.onclick = async () => {
  mode = b.dataset.m; showMode();
  if (mode === 'tilt' && !await askTilt()) { mode = 'touch'; showMode('Inclinaison indisponible ici : ouvre le jeu dans Safari et autorise les mouvements. En attendant, tu joues au doigt.'); }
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
for (const t of ['gesturestart', 'dblclick', 'contextmenu']) document.addEventListener(t, e => e.preventDefault());
addEventListener('blur', () => { for (const k in keys) keys[k] = false; });
document.addEventListener('visibilitychange', () => document.hidden && pause());

showMode(); showSnd(); menu(); $('play').disabled = false; $('play').textContent = 'Jouer'; requestAnimationFrame(frame);
if (location.hostname.endsWith('github.io') && 'serviceWorker' in navigator) navigator.serviceWorker.register('sw.js').catch(() => {});
// Accès pour les tests automatiques
window.jeu = { P, step, extend, at, jump, trick, start, get items() { return items; }, get state() { return state; }, get steer() { return steer; }, get calls() { return renderer.info.render.calls; }, set steer(v) { steer = v; } };
