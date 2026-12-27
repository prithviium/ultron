// Sun Wukong, the Monkey King, who is Ultron on your screen. This page only draws him: where he goes and why is decided in
// Wukong.swift, which talks to `W` at the bottom. One unit is SCALE points; his feet stand FOOT points above the lower edge.
import * as THREE from 'three';
import { RoomEnvironment } from './RoomEnvironment.js';
import { mergeVertices, mergeGeometries } from './BufferGeometryUtils.js';

const SCALE = 24, FOOT = 28, HAIR = .30, THICK = 1.75; // he is small: fewer, thicker hairs look the same and cost a third
const V = THREE.Vector3, C = (h) => new THREE.Color(h), TAU = Math.PI * 2;
const { lerp, clamp, smoothstep } = THREE.MathUtils;
const ease = (dt, speed) => 1 - Math.exp(-dt * speed);
const rnd = (() => { let s = 7; return () => { s = (s * 16807) % 2147483647; return s / 2147483647; }; })();

const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
renderer.toneMapping = THREE.NeutralToneMapping;
renderer.shadowMap.enabled = true;
document.body.prepend(renderer.domElement);
const scene = new THREE.Scene(), camera = new THREE.PerspectiveCamera(24, 1, .1, 80);
scene.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), .03).texture;
scene.environmentIntensity = .55;
const sun = new THREE.DirectionalLight('#fff0d8', 2.6);
sun.position.set(3.5, 7, 6); sun.castShadow = true; sun.shadow.mapSize.set(1024, 1024);
sun.shadow.bias = -.0004; sun.shadow.normalBias = .025; sun.shadow.radius = 5;
Object.assign(sun.shadow.camera, { left: -4, right: 4, top: 6, bottom: -2 });
const rim = new THREE.DirectionalLight('#ffd9a0', 2.4); rim.position.set(-5, 4, -5);
scene.add(sun, rim, new THREE.HemisphereLight('#eaf3f2', '#7a5a44', .9));


// ---------- materials ----------
const solid = (color, o = {}) => new THREE.MeshStandardMaterial({ color, roughness: .75, ...o });
const paint = (w, h, draw) => { const c = document.createElement('canvas'); c.width = w; c.height = h; draw(c.getContext('2d')); const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8; return t; };
const gold = solid('#ffb02e', { metalness: 1, roughness: .27 });
const oldGold = solid('#dd8420', { metalness: 1, roughness: .4 });
const red = solid('#b81f18', { roughness: .8, side: THREE.DoubleSide });
const skin = solid('#c98258', { roughness: .62 });
const cloth = solid('#22314e', { roughness: .9 });
const leather = solid('#1b1a22', { roughness: .55 });
const scales = paint(256, 256, (g) => { // rows of overlapping scales
  g.fillStyle = '#5b3408'; g.fillRect(0, 0, 256, 256);
  for (let row = -1; row < 9; row++) for (let i = -1; i < 9; i++) {
    const x = i * 32 + (row % 2 ? 16 : 0), y = row * 32, s = g.createRadialGradient(x + 16, y + 8, 2, x + 16, y + 14, 24);
    s.addColorStop(0, '#ffe7a4'); s.addColorStop(.7, '#e0a235'); s.addColorStop(1, '#6b3e0a');
    g.fillStyle = s; g.beginPath(); g.arc(x + 16, y + 10, 17, 0, Math.PI); g.lineTo(x - 1, y - 8); g.lineTo(x + 33, y - 8); g.fill();
  }
});
scales.wrapS = scales.wrapT = THREE.RepeatWrapping; scales.repeat.set(5, 3.2); scales.flipY = false;
const mail = solid('#ffd29a', { map: scales, bumpMap: scales, bumpScale: 3, metalness: .85, roughness: .38 });

// ---------- fur: real strands, lit like the surface they grow from ----------
const time = { value: 0 }, furs = [];
const FUR_PAINT = ['#include <color_fragment>', 'diffuseColor.rgb = vTint * mix(.34, 1.22, smoothstep(0., .9, vV));'];
function furMaterial(uniforms, width) {
  const m = new THREE.MeshStandardMaterial({ roughness: .8, envMapIntensity: .8 });
  m.onBeforeCompile = (s) => {
    Object.assign(s.uniforms, uniforms, { width: { value: width } });
    s.vertexShader = `attribute vec3 aRoot, aN, aLay, aTint; attribute float aLen; uniform vec3 drag; uniform float width; varying vec3 vTint; varying float vV;\n` + s.vertexShader
      .replace('#include <beginnormal_vertex>', 'vec3 objectNormal = normalize(aN + aLay*.25);')
      .replace('#include <begin_vertex>', `
        float v = position.y; mat3 toLocal = transpose(mat3(modelMatrix)); vV = v; vTint = aTint;
        vec3 fall = toLocal * (drag + vec3(0., -.22, 0.)), hair = aRoot + aLen*(aLay*v + fall*v*v);
        vec3 along = normalize(aLay + 2.*fall*v), look = toLocal * (cameraPosition - (modelMatrix*vec4(hair, 1.)).xyz);
        vec3 transformed = hair + normalize(cross(along, look)) * position.x * width * (1. - .8*v);`);
    s.fragmentShader = 'varying vec3 vTint; varying float vV;\n' + s.fragmentShader.replace(...FUR_PAINT);
  };
  m.customProgramCacheKey = () => 'fur';
  return m;
}
/** Grow `count` hairs on a mesh. `grow(p, n)` returns null for bare spots, else { len, lay, tint }. */
function fur(mesh, count, grow, width = .02) {
  count *= HAIR; width *= THICK;
  const geo = mesh.geometry.index ? mesh.geometry.toNonIndexed() : mesh.geometry, P = geo.attributes.position, areas = [];
  const a = new V(), b = new V(), c = new V(), p = new V(), n = new V();
  let total = 0;
  for (let i = 0; i < P.count; i += 3) { a.fromBufferAttribute(P, i); b.fromBufferAttribute(P, i + 1).sub(a); c.fromBufferAttribute(P, i + 2).sub(a); total += b.cross(c).length(); areas.push(total); }
  const out = { aRoot: [], aN: [], aLay: [], aTint: [], aLen: [] }, N = geo.attributes.normal;
  for (let k = 0; k < count; k++) {
    const want = rnd() * total; let lo = 0, hi = areas.length - 1;
    while (lo < hi) { const mid = (lo + hi) >> 1; if (areas[mid] < want) lo = mid + 1; else hi = mid; }
    let u = rnd(), w = rnd(); if (u + w > 1) { u = 1 - u; w = 1 - w; }
    const blend = (attr, t) => t.set(0, 0, 0).addScaledVector(a.fromBufferAttribute(attr, lo * 3), 1 - u - w).addScaledVector(b.fromBufferAttribute(attr, lo * 3 + 1), u).addScaledVector(c.fromBufferAttribute(attr, lo * 3 + 2), w);
    blend(P, p); blend(N, n).normalize();
    const g = grow(p, n);
    if (!g) continue;
    g.lay.add(a.set(rnd() - .5, rnd() - .5, rnd() - .5).multiplyScalar(.32)).normalize();
    const shade = .82 + rnd() * .36;
    out.aRoot.push(p.x, p.y, p.z); out.aN.push(n.x, n.y, n.z); out.aLay.push(g.lay.x, g.lay.y, g.lay.z);
    out.aTint.push(g.tint.r * shade, g.tint.g * shade, g.tint.b * shade); out.aLen.push(g.len * (.7 + rnd() * .5));
  }
  const strip = new THREE.PlaneGeometry(1, 1, 1, 4).translate(0, .5, 0), hair = new THREE.InstancedBufferGeometry();
  hair.index = strip.index; hair.setAttribute('position', strip.attributes.position);
  for (const k in out) hair.setAttribute(k, new THREE.InstancedBufferAttribute(new Float32Array(out[k]), k === 'aLen' ? 1 : 3));
  const f = { drag: { value: new V() }, was: null, at: new V(), mesh };
  const coat = new THREE.Mesh(hair, furMaterial({ drag: f.drag }, width));
  coat.frustumCulled = false; coat.receiveShadow = true;
  mesh.add(coat); furs.push(f);
  return coat;
}
const COAT = C('#a85a1d'), DEEP = C('#7a3a12'), PALE = C('#f4c779'), CREAM = C('#ffe6b4');
/** Hair combed along `way`, lying close to the skin. */
const comb = (n, way, lift) => way.clone().addScaledVector(n, -way.dot(n)).normalize().addScaledVector(n, lift);
const limbFur = (len, from, to) => (p, n) => p.y < from && p.y > to ? null : ({ len, lay: comb(n, new V(0, -1, -.15), .42), tint: COAT.clone().lerp(PALE, .12 + .25 * rnd()) });

// ---------- parts ----------
const joint = (parent, x = 0, y = 0, z = 0, order = 'YXZ') => { const g = new THREE.Group(); g.position.set(x, y, z); g.rotation.order = order; parent.add(g); return g; };
const part = (parent, geometry, material, x = 0, y = 0, z = 0) => { const m = new THREE.Mesh(geometry, material); m.position.set(x, y, z); m.castShadow = m.receiveShadow = true; parent.add(m); return m; };
const ball = (rx, ry = rx, rz = rx, w = 18, h = 12) => new THREE.SphereGeometry(1, w, h).scale(rx, ry, rz);
const ring = (r, t, sx = 1, sz = 1) => new THREE.TorusGeometry(r, t, 6, 32).rotateX(Math.PI / 2).scale(sx, 1, sz);
const turned = (points, depth = 1, from = 0, sweep = TAU) => new THREE.LatheGeometry(new THREE.SplineCurve(points.map(([r, y]) => new THREE.Vector2(r, y))).getPoints(14), 28, from, sweep).scale(1, 1, depth);

const turn = new THREE.Group(); // the viewer can turn him
scene.add(turn);
const body = joint(turn, 0, 1.17), hips = body;
const chest = joint(hips, 0, .14), head = joint(chest, 0, .93);

// torso: golden mail, a round mirror over the heart, red scarf and sash
part(chest, turned([[.40, -.22], [.44, -.05], [.49, .15], [.55, .42], [.53, .62], [.38, .8], [.2, .88]], .84), mail);
part(chest, new THREE.CylinderGeometry(.19, .21, .06, 48).rotateX(Math.PI / 2), gold, 0, .37, .465).rotation.x = -.05;
part(chest, new THREE.TorusGeometry(.135, .02, 12, 48), red, 0, .37, .50);
part(chest, ball(.085, .085, .03), oldGold, 0, .37, .495);
part(chest, ring(.33, .135, 1.12, 1), red, 0, .80, .01).rotation.x = .10;
part(chest, ring(.36, .085, 1.12, 1), red, 0, .70, .04).rotation.set(.22, 0, .07);
part(hips, turned([[.43, .02], [.475, .06], [.485, .13], [.475, .2], [.43, .24]], .88), red);
part(hips, ring(.478, .018, 1, .88), gold, 0, .035); part(hips, ring(.478, .018, 1, .88), gold, 0, .225);
part(hips, ball(.115, .095, .08), red, .1, .13, .42);

// tiger skin, one half on each thigh so he can sit and jump in it
const TIGER = C('#e8821e'), INK = C('#1d0f0a'), BELLY = C('#ffd9a0');
const tigerSkin = solid('#a4500f', { side: THREE.DoubleSide });

const arms = {}, legs = {}, lids = {}, brows = {}, eyes = {}, ears = {};
for (const [k, s] of [['R', -1], ['L', 1]]) { // his own right and left
  // ----- arm -----
  const shoulder = joint(chest, s * .5, .62, 0), elbow = joint(shoulder, 0, -.48), wrist = joint(elbow, 0, -.45);
  fur(part(shoulder, new THREE.CapsuleGeometry(.135, .42, 5, 14).translate(0, -.24, 0), solid('#6b3412')), 2600, limbFur(.15, 9, -.1));
  fur(part(elbow, new THREE.CapsuleGeometry(.12, .34, 5, 14).translate(0, -.2, 0), solid('#6b3412')), 1900, limbFur(.13, -.09, -.40));
  for (const [r, y, tilt] of [[.27, .02, .35], [.235, -.1, .22]]) { // two plates on the shoulder
    const pad = part(shoulder, new THREE.SphereGeometry(r, 40, 20, 0, TAU, 0, Math.PI * .5).scale(1, .85, 1.02), y > 0 ? gold : oldGold, s * .02, y, 0);
    pad.rotation.z = -s * tilt; part(pad, ring(r, .022, 1, 1.02), y > 0 ? red : gold);
  }
  part(elbow, turned([[.15, -.40], [.172, -.36], [.158, -.26], [.176, -.14], [.166, -.10]]), oldGold);
  part(elbow, ring(.170, .02), gold, 0, -.37); part(elbow, ring(.174, .02), gold, 0, -.12); part(elbow, ring(.163, .03), red, 0, -.25);
  part(wrist, ball(.075, .135, .125), skin, 0, -.09);
  const fingers = [];
  for (const thumb of [false, true]) { // three fingers bend about one line, so they are one piece; and a thumb
    const base = thumb ? joint(wrist, -s * .03, -.07, .10) : joint(wrist, 0, -.18), row = thumb ? [0] : [-.078, 0, .078];
    if (thumb) base.rotation.x = -.75;
    const curl = joint(base), tip = joint(curl, 0, -.1);
    for (const z of row) { part(curl, new THREE.CapsuleGeometry(.041, .08, 3, 8).translate(0, -.05, z), skin); part(tip, new THREE.CapsuleGeometry(.038, .055, 3, 8).translate(0, -.035, z), skin); }
    fingers.push([curl, tip, thumb ? .7 : 1]);
  }
  arms[k] = { s, shoulder, elbow, wrist, fingers };

  // ----- leg -----
  const thigh = joint(hips, s * .23, 0), knee = joint(thigh, 0, -.48), ankle = joint(knee, 0, -.44);
  part(thigh, new THREE.CapsuleGeometry(.19, .34, 10, 32).translate(0, -.24, 0), cloth);
  part(knee, turned([[.02, .17], [.16, .12], [.205, -.02], [.2, -.14], [.15, -.22]]), cloth);
  part(knee, turned([[.17, -.12], [.16, -.2], [.135, -.36], [.145, -.48]]), leather);
  part(knee, ring(.170, .028), gold, 0, -.125);
  const foot = ball(.155, .115, .3, 40, 28), F = foot.attributes.position;
  for (let i = 0; i < F.count; i++) { const z = F.getZ(i); if (z > .05) F.setY(i, F.getY(i) + (z - .05) ** 2 * 2.1); F.setX(i, F.getX(i) * (1 + z * .35)); }
  foot.computeVertexNormals();
  part(ankle, foot, leather, 0, -.09, .09);
  part(ankle, foot.clone().scale(1.07, .42, 1.05), solid('#efe6d2'), 0, -.172, .09);
  part(ankle, new THREE.TorusGeometry(.055, .017, 10, 28, 4.6).rotateY(Math.PI / 2 * s), gold, s * .152, -.06, .1); // cloud curls: he walks on them
  part(ankle, new THREE.TorusGeometry(.036, .015, 10, 28, 4.6).rotateY(Math.PI / 2 * s), gold, s * .15, -.085, .0);
  const flap = joint(hips, s * .23, .02);
  const half = part(flap, turned([[.455, .1], [.52, -.05], [.60, -.24], [.67, -.42]], .9, s > 0 ? -.12 : Math.PI - .12, Math.PI + .24).translate(-s * .23, 0, 0), tigerSkin);
  fur(half, 5200, (p, n) => {
    const a = Math.atan2(p.x + s * .23, p.z), stripe = Math.sin(p.y * 27 + Math.sin(a * 6) * 1.5 + a * 2.2) - .28 - .35 * Math.sin(a * 9 + p.y * 7);
    return { len: .10, lay: comb(n, new V(0, -1, 0), .30), tint: stripe > 0 ? INK.clone() : TIGER.clone().lerp(BELLY, clamp(-p.y * 1.7 - .05, 0, .75)) };
  }, .021);
  legs[k] = { s, thigh, knee, ankle, flap };
}

// ----- head: one sculpted form; the face is bare, the rest is fur -----
const HX = .95, HY = .88, HZ = .84, skull = joint(head, 0, .74, .04);
const mound = (x, y, cx, cy, rx, ry, p = 1) => Math.exp(-((((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2) ** p));
const relief = (x, y) => { const ax = Math.abs(x);
  return .43 * mound(x, y, 0, -.38, .45, .29, 1.6) + .05 * mound(x, y, 0, -.19, .15, .08) + .10 * mound(ax, y, .30, .33, .26, .10)
    - .09 * mound(ax, y, .31, .07, .22, .18) + .06 * mound(ax, y, .5, -.18, .2, .16) - .03 * mound(ax, y, .055, -.20, .03, .025); };
const faceZ = (x, y) => { const nz = Math.sqrt(Math.max(0, 1 - (x / HX) ** 2 - (y / HY) ** 2)); return HZ * nz + relief(x, y) * smoothstep(nz, 0, .4); };
/** Below 1 the face is bare: a heart, two lobes round the eyes and one round the muzzle. */
const heart = (x, y) => { const e = (cx, cy, rx, ry) => Math.hypot((Math.abs(x) - cx) / rx, (y - cy) / ry); return Math.min(e(.29, .09, .36, .34), e(0, -.37, .52, .39), e(.2, -.15, .42, .3)); };
let skullGeo = new THREE.IcosahedronGeometry(1, 26); skullGeo.deleteAttribute('uv'); skullGeo.deleteAttribute('normal'); skullGeo = mergeVertices(skullGeo);
{
  const P = skullGeo.attributes.position, tint = [], bare = C('#e39a6a'), muzzle = C('#f4bf90'), rouge = C('#c23a24'), root = C('#6b3412');
  for (let i = 0; i < P.count; i++) {
    const nz = P.getZ(i), x = P.getX(i) * HX, y = P.getY(i) * HY;
    P.setXYZ(i, x, y, nz > 0 ? HZ * nz + relief(x, y) * smoothstep(nz, 0, .4) : nz * HZ);
    const c = root.clone();
    if (nz > .1) {
      const face = bare.clone().lerp(muzzle, mound(x, y, 0, -.38, .5, .32, 1.6)).lerp(rouge, .72 * mound(Math.abs(x), y, .36, .13, .27, .25, 1.4));
      c.lerp(face, 1 - smoothstep(heart(x, y), .97, 1.05));
    }
    tint.push(c.r, c.g, c.b);
  }
  skullGeo.setAttribute('color', new THREE.Float32BufferAttribute(tint, 3));
  skullGeo.computeVertexNormals();
}
const skullMesh = part(skull, skullGeo, solid('#ffffff', { vertexColors: true, roughness: .6 }));
fur(skullMesh, 21000, (p, n) => {
  const h = p.z > 0 ? heart(p.x, p.y) : 9;
  if (h < .98) return null;
  const ax = Math.abs(p.x), near = 1 - smoothstep(h, 1, 1.3), mane = mound(ax, p.y, .85, -.28, .32, .42), crown = smoothstep(p.y, .6, .85) * (1 - smoothstep(ax, .25, .6)), band = mound(p.y, 0, .5, 0, .09, 1);
  const way = new V(p.x * 1.1, p.y * .9 + .12 - mane * .5 + crown, -.55 + crown * .2);
  if (p.z < 0) way.y += p.z * 1.3 * (1 - crown);
  return { len: (.16 + mane * .26 + crown * .24) * (1 - .45 * band) * (1 - .3 * near), lay: comb(n, way, .42 + mane * .15 + crown * .5 - band * .2),
    tint: COAT.clone().lerp(DEEP, smoothstep(p.y, .2, .9) * .5).lerp(PALE, Math.max(near * .95, mane * .55 * rnd())) };
}, .022);

// eyes: fire and gold, as the story says
const iris = (glow) => paint(1024, 512, (g) => {
  g.fillStyle = glow ? '#000' : '#fff1dc'; g.fillRect(0, 0, 1024, 512);
  const R = 118, s = g.createRadialGradient(256, 256, 30, 256, 256, R);
  for (const [at, c] of glow ? [[0, '#ff9a20'], [.3, '#ff3a08'], [.8, '#c40a04'], [1, '#300000']] : [[0, '#ffb01e'], [.24, '#f03c08'], [.42, '#dc0a04'], [.82, '#a00205'], [1, '#2a0104']]) s.addColorStop(at, c);
  g.fillStyle = s; g.beginPath(); g.arc(256, 256, R, 0, TAU); g.fill();
  g.globalAlpha = .28; g.lineWidth = 2; g.strokeStyle = glow ? '#ffb040' : '#ffd070';
  for (let i = 0; i < 70; i++) { const a = i / 70 * TAU, r = 70 + rnd() * 38; g.beginPath(); g.moveTo(256 + Math.cos(a) * 46, 256 + Math.sin(a) * 46); g.lineTo(256 + Math.cos(a) * r, 256 + Math.sin(a) * r); g.stroke(); }
  g.globalAlpha = 1; g.fillStyle = '#080204'; g.beginPath(); g.arc(256, 256, 45, 0, TAU); g.fill();
});
const eyeSkin = new THREE.MeshPhysicalMaterial({ map: iris(false), emissiveMap: iris(true), color: '#a8a8a8', emissive: '#ffffff', emissiveIntensity: .26, roughness: .3, clearcoat: 1, clearcoatRoughness: .05, envMapIntensity: .25 });
const lidSkin = solid('#b9452c', { roughness: .6, side: THREE.DoubleSide });
const R = .205;
for (const [k, s] of [['R', -1], ['L', 1]]) {
  const socket = joint(skull, s * .315, .07, faceZ(.315, .07) - .085);
  socket.rotation.y = s * .10;
  eyes[k] = part(socket, new THREE.SphereGeometry(R, 48, 36), eyeSkin); eyes[k].castShadow = false;
  const glint = part(socket, ball(.03), new THREE.MeshBasicMaterial({ color: '#ffffff' }), .058, .05, R * .93); glint.castShadow = false;
  const slant = joint(socket), upper = joint(slant), lower = joint(slant);
  const dome = new THREE.SphereGeometry(R * 1.07, 40, 20, 0, TAU, 0, Math.PI / 2);
  part(upper, dome, lidSkin); part(upper, ring(R * 1.07, .014), solid('#4a130d')); part(lower, dome.clone().rotateX(Math.PI), lidSkin);
  lids[k] = { s, slant, upper, lower, glint };
  const brow = joint(skull, s * .33, .335, faceZ(.33, .335) + .012);
  fur(part(brow, ball(.2, .035, .045), solid('#8a4413')), 900, (p, n) => ({ len: .13 + Math.max(0, p.x * s) * .75, lay: comb(n, new V(s, .32, .05), .30), tint: CREAM.clone().lerp(PALE, rnd() * .7) }), .02);
  brows[k] = { s, brow, y: .335 };
  const ear = joint(skull, s * 1.0, .02, -.06); ear.rotation.set(0, s * .42, -s * .12);
  const shell = part(ear, ball(.29, .32, .10), solid('#7a3f1a'), s * .08);
  fur(shell, 1500, (p, n) => p.z > .015 && Math.hypot(p.x / .29, p.y / .32) < .84 ? null : { len: .12, lay: comb(n, new V(p.x, p.y, -.12), .45), tint: COAT.clone().lerp(PALE, .35 * rnd()) });
  part(ear, ball(.215, .245, .05), solid('#e08a68', { roughness: .65 }), s * .08, 0, .065);
  part(ear, ball(.12, .15, .03), solid('#a84a35'), s * .055, -.01, .105);
  ears[k] = { s, ear };
}
for (const s of [-1, 1]) part(skull, ball(.026, .018, .02), solid('#4a1a10'), s * .055, -.205, faceZ(.055, -.205) + .004).castShadow = false;

// mouth: a surface redrawn on the muzzle whenever it moves
const MU = 24, mouthPart = (color, rows) => {
  const g = new THREE.PlaneGeometry(1, 1, MU, rows), m = part(skull, g, solid(color, { side: THREE.DoubleSide, roughness: .5 })); m.castShadow = false; m.frustumCulled = false; return m; };
const mouth = mouthPart('#4b0d10', 6), teeth = mouthPart('#fff6e2', 2), tongue = mouthPart('#d9483f', 3);
const fangs = [-1, 1].map((s) => { const f = part(skull, new THREE.ConeGeometry(.028, .085, 16).rotateX(Math.PI), solid('#fff6e2', { roughness: .3 })); f.userData.s = s; f.castShadow = false; return f; });
function drawMouth(smile, open, width) {
  const top = (u) => -.40 + smile * .13 * u * u - .012 * Math.exp(-u * u * 30), depth = (u) => (.012 + open * .24) * Math.pow(Math.max(0, 1 - u * u), .6) + .003;
  const lay = (m, rows, y, lift) => { const P = m.geometry.attributes.position; let i = 0;
    for (let r = 0; r <= rows; r++) for (let c = 0; c <= MU; c++, i++) { const u = c / MU * 2 - 1, x = u * width, yy = y(u, r / rows); P.setXYZ(i, x, yy, faceZ(x, yy) + lift); }
    P.needsUpdate = true; m.geometry.computeVertexNormals(); };
  lay(mouth, 6, (u, v) => top(u) - depth(u) * v, .006);
  lay(teeth, 2, (u, v) => top(u) - Math.min(depth(u) * .4, open * .16) * v, .010);
  lay(tongue, 3, (u, v) => top(u) - depth(u) * (1 - .42 * v * Math.max(0, 1 - u * u * 1.7)), .009);
  teeth.visible = tongue.visible = open > .08;
  for (const f of fangs) { const u = f.userData.s * .6, x = u * width; f.position.set(x, top(u) - .036, faceZ(x, top(u) - .03) + .016); f.scale.setScalar(.75 + open * .5); }
}

// the golden band that never comes off, its ends curling up over the brow
{
  const pts = [], curl = (s) => { const out = []; for (let i = 0; i <= 26; i++) { const t = i / 26, r = lerp(.20, .035, t ** .8), a = -2.05 - t * 8.2; out.push(new V(s * (.165 + Math.cos(a) * r), .665 + Math.sin(a) * r, .865 - t * .02)); } return out; };
  pts.push(...curl(1).reverse());
  for (let i = 1; i < 40; i++) { const a = .16 + (TAU - .32) * i / 40, d = (1 - Math.cos(a)) / 2; pts.push(new V(Math.sin(a) * .85, .47 + .1 * d, Math.cos(a) * (.80 - .02 * d) + .02)); }
  pts.push(...curl(-1));
  part(skull, new THREE.TubeGeometry(new THREE.CatmullRomCurve3(pts, false, 'centripetal'), 200, .043, 7), gold);
  part(skull, ball(.06, .075, .045), new THREE.MeshPhysicalMaterial({ color: '#c40f12', roughness: .1, clearcoat: 1, emissive: '#5a0000' }), 0, .50, .90);
  part(skull, new THREE.TorusGeometry(.066, .016, 12, 40).scale(1, 1.2, 1), gold, 0, .50, .89);
}

// ----- his staff: it weighs as much as it is told to -----
const STAFF = 3.75, staff = joint(turn);
{
  const words = paint(128, 2048, (g) => {
    const s = g.createLinearGradient(0, 0, 128, 0); s.addColorStop(0, '#3a0b0c'); s.addColorStop(.5, '#5b1213'); s.addColorStop(1, '#3a0b0c'); g.fillStyle = s; g.fillRect(0, 0, 128, 2048);
    g.fillStyle = '#ffcf5a'; g.font = '600 74px "Kaiti SC", "STKaiti", "Songti SC", serif'; g.textAlign = 'center'; g.textBaseline = 'middle';
    for (const x of [32, 96]) [...'如意金箍棒'].forEach((c, i) => { g.save(); g.translate(x, 330 + i * 130); g.scale(.8, 1); g.fillText(c, 0, 0); g.restore(); });
  });
  part(staff, new THREE.CylinderGeometry(.062, .062, STAFF, 32), solid('#ffffff', { map: words, roughness: .3, metalness: .25 }), 0, STAFF / 2);
  for (const e of [0, 1]) {
    const y = e ? STAFF - .24 : .24, d = e ? 1 : -1;
    part(staff, new THREE.CylinderGeometry(.088, .088, .48, 36), gold, 0, y);
    for (const o of [-.24, -.13, .2]) part(staff, ring(.092, .02), gold, 0, y + o * d);
    part(staff, ball(.088, .045, .088), gold, 0, y + .24 * d);
  }
}

// ---------- soft things: tail, plumes and scarf trail behind every move ----------
const LINKS = 12, chains = [];
const CHAIN = `uniform vec3 nodes[${LINKS}]; uniform vec3 axis;
  vec3 node(int i){ return nodes[clamp(i, 0, ${LINKS - 1})]; }
  vec3 along(float t){ float f = clamp(t, 0., .9999)*${LINKS - 1}.; int i = int(f); f -= float(i); vec3 a = node(i-1), b = node(i), c = node(i+1), d = node(i+2);
    return .5*((2.*b) + (c - a)*f + (2.*a - 5.*b + 4.*c - d)*f*f + (3.*b - a - 3.*c + d)*f*f*f); }
  void frame(float t, out vec3 P, out vec3 T, out vec3 B, out vec3 M){ P = along(t); T = normalize(along(min(t + .02, 1.)) - along(max(t - .02, 0.)) + 1e-5); B = normalize(axis - T*dot(axis, T) + 1e-5); M = cross(T, B); }`;
function chain(parent, rest, stiff = [240, 55], across = new V(1, 0, 0)) {
  const c = { parent, rest, stiff, across, nodes: Array.from({ length: LINKS }, () => new V()), vel: Array.from({ length: LINKS }, () => new V()), axis: new V(1, 0, 0), ready: false };
  c.uniforms = { nodes: { value: c.nodes }, axis: { value: c.axis } };
  chains.push(c);
  return c;
}
/** Strands along a chain; `grow(t)` gives { angle, len, lean, tint, radius }. */
function chainFur(c, count, grow, width) {
  count = Math.round(count * HAIR); width *= THICK;
  const strip = new THREE.PlaneGeometry(1, 1, 1, 4).translate(0, .5, 0), g = new THREE.InstancedBufferGeometry(), a = new Float32Array(count * 4), b = new Float32Array(count * 4);
  for (let i = 0; i < count; i++) { const t = (i + rnd()) / count, s = grow(t), k = .82 + rnd() * .36; a.set([t, s.angle, s.len * (.75 + rnd() * .45), s.radius], i * 4); b.set([s.tint.r * k, s.tint.g * k, s.tint.b * k, s.lean], i * 4); }
  g.index = strip.index; g.setAttribute('position', strip.attributes.position);
  g.setAttribute('aHair', new THREE.InstancedBufferAttribute(a, 4)); g.setAttribute('aTint', new THREE.InstancedBufferAttribute(b, 4));
  const m = new THREE.MeshStandardMaterial({ roughness: .75 });
  m.onBeforeCompile = (s) => {
    Object.assign(s.uniforms, c.uniforms, { width: { value: width } });
    s.vertexShader = `attribute vec4 aHair, aTint; uniform float width; varying vec3 vTint; varying float vV;\n${CHAIN}\n` + s.vertexShader
      .replace('#include <beginnormal_vertex>', 'vec3 P, T, B, M; frame(aHair.x, P, T, B, M); vec3 away = B*cos(aHair.y) + M*sin(aHair.y); vec3 objectNormal = normalize(away + M*.25);')
      .replace('#include <begin_vertex>', `float v = position.y; vV = v; vTint = aTint.rgb; vec3 way = normalize(away*(1. - aTint.w) + T*aTint.w), hair = P + away*aHair.w + way*aHair.z*v + vec3(0., -.15, 0.)*aHair.z*v*v;
        vec3 transformed = hair + normalize(cross(way, cameraPosition - hair)) * position.x * width * (1. - .75*v);`);
    s.fragmentShader = 'varying vec3 vTint; varying float vV;\n' + s.fragmentShader.replace(...FUR_PAINT);
  };
  m.customProgramCacheKey = () => 'chainfur';
  const mesh = new THREE.Mesh(g, m); mesh.frustumCulled = false; mesh.receiveShadow = true; scene.add(mesh);
}
function ribbon(c, wide, end) {
  const m = solid('#c4231a', { side: THREE.DoubleSide, roughness: .8 });
  m.onBeforeCompile = (s) => {
    Object.assign(s.uniforms, c.uniforms, { time, wide: { value: new THREE.Vector2(wide, end) } });
    s.vertexShader = `uniform float time; uniform vec2 wide; varying vec2 vAt;\n${CHAIN}\n` + s.vertexShader
      .replace('#include <beginnormal_vertex>', `vec3 P, T, B, M; vAt = position.xy; frame(vAt.y, P, T, B, M); float fold = vAt.x*9. + vAt.y*5. - time*2.2; vec3 objectNormal = -normalize(M - B*cos(fold)*.45);`)
      .replace('#include <begin_vertex>', 'vec3 transformed = P + B*vAt.x*mix(wide.x, wide.y, vAt.y) + M*sin(fold)*.035*smoothstep(0., .3, vAt.y);');
    s.fragmentShader = 'varying vec2 vAt;\n' + s.fragmentShader.replace('#include <color_fragment>', 'if (abs(vAt.x) > .43 || vAt.y > .955) diffuseColor.rgb = vec3(.75, .36, .04);');
  };
  m.customProgramCacheKey = () => 'ribbon';
  const mesh = new THREE.Mesh(new THREE.PlaneGeometry(1, 1, 10, 40).translate(0, .5, 0), m); mesh.frustumCulled = false; mesh.receiveShadow = true; scene.add(mesh);
}
const tail = chain(hips, (t, time_, o) => o.set(Math.sin(t * 2.6 + time_ * .9) * .5 * t + .75 * t, -.05 - .55 * Math.sin(t * 3.0) * (1 - t) + 1.35 * t * t, -.40 - 1.05 * Math.sin(t * 2.3)), [260, 45]);
chainFur(tail, 6500, (t) => ({ angle: rnd() * TAU, len: .13 + .13 * smoothstep(t, .75, .95), lean: .55, radius: .055 * (1 - t * .55), tint: COAT.clone().lerp(t > .86 ? CREAM : PALE, t > .86 ? .8 : .22 * rnd()) }), .024);
for (const s of [-1, 1]) {
  const plume = chain(skull, (t, time_, o) => o.set(s * (.30 + .75 * t + .06 * Math.sin(time_ * 1.3 + s) * t), .60 + 1.42 * Math.sin(t * 2.05), .06 - 1.5 * t * t), [420, 60]);
  chainFur(plume, 3000, (t) => { const side = rnd() < .5 ? 0 : Math.PI, band = Math.sin(t * 62) > .25;
    return { angle: side + (rnd() - .5) * .5, len: .17 * Math.sin(Math.min(1, t * 5) * Math.PI / 2) * (1 - .72 * t * t), lean: .72, radius: 0, tint: t > .93 ? C('#c4231a') : band ? C('#3a1408') : C('#d98a2b').lerp(CREAM, .25 * rnd()) }; }, .013);
  part(skull, new THREE.ConeGeometry(.075, .2, 24).rotateX(-.1), gold, s * .30, .68, .1);
  ribbon(chain(chest, (t, time_, o) => o.set(s * (.13 + .26 * t) + .1 * Math.sin(time_ * 1.2 + t * 3 + s) * t, .74 - 1.32 * t, -.42 - .42 * Math.sin(t * 2) + .07 * Math.sin(time_ * 1.9 + t * 4 + s * 2) * t), [200, 34]), .24, .42);
}
ribbon(chain(hips, (t, time_, o) => o.set(.1 + .07 * t + .03 * Math.sin(time_ * 1.5 + t * 2) * t, .10 - .72 * t, .46 + .27 * Math.sin(t * 1.9)), [260, 60]), .13, .19);

const wind = new V(); // how fast he is going, in units a second
function moveChains(dt, t) {
  const want = new V(), step = new V(), q = new THREE.Quaternion();
  for (const c of chains) {
    c.axis.copy(c.across).applyQuaternion(c.parent.getWorldQuaternion(q));
    let before = null; const lens = [];
    for (let i = 0; i < LINKS; i++) { c.rest(i / (LINKS - 1), t, want); if (before) lens.push(want.distanceTo(before)); before = want.clone(); }
    for (let i = 0; i < LINKS; i++) {
      const u = i / (LINKS - 1), p = c.nodes[i], v = c.vel[i];
      c.rest(u, t, want); c.parent.localToWorld(want);
      if (!i || !c.ready) { p.copy(want); v.set(0, 0, 0); continue; }
      const k = lerp(c.stiff[0], c.stiff[1], u), was = step.copy(p.addScaledVector(wind, -dt * .55 * u)).clone();
      v.addScaledVector(want.sub(p), k * dt).multiplyScalar(Math.exp(-dt * Math.sqrt(k) * 1.15)); p.addScaledVector(v, dt);
      step.subVectors(p, c.nodes[i - 1]).normalize(); p.copy(c.nodes[i - 1]).addScaledVector(step, lens[i - 1]); // it bends, it does not stretch
      if (p.y < .07 && !pose.off) p.y = .07;
      if (dt) v.subVectors(p, was).divideScalar(dt).clampLength(0, 60);
    }
    c.ready = true;
  }
  for (const f of furs) { // fur lags behind the body
    f.mesh.getWorldPosition(want);
    if (f.was && dt) f.drag.value.lerp(step.subVectors(f.was, want).multiplyScalar(.10 / dt).addScaledVector(wind, -.03).clampLength(0, .9), ease(dt, 12));
    (f.was ??= new V()).copy(want);
  }
}

// ---------- poses: only numbers, so any two can be blended ----------
// arms: [forward, out, twist, elbow, elbow in, hand curl]; legs: [forward, out, twist, knee, roll, ankle]
const BASE = {
  y: 1.17, lean: 0, tip: 0, spin: 0, chestX: 0, chestY: 0, chestZ: 0, headX: 0, headY: 0, headZ: 0, ground: 1,
  R0: -.45, R1: .62, R2: .75, R3: -1.2, R4: 0, R5: 1.25, L0: .12, L1: .72, L2: .1, L3: -.35, L4: 1.55, L5: 1.1,
  r0: -.05, r1: .17, r2: .3, r3: .08, r4: 0, r5: -.03, l0: -.05, l1: .17, l2: .3, l3: .08, l4: 0, l5: -.03,
  staffX: 0, staffZ: .05, grip: 1.6, planted: 1, skirt: 0, lid: .42, slant: .2, brow: .0, browTilt: .2, smile: .9, open: 0, wide: .30, perk: 0, busy: 0, talk: 0, walk: 0, aim: 0, off: 0, dance: 0, twirl: 0, wave: 0, dizzy: 0, doze: 0,
};
const SIT = { y: .36, skirt: 1, chestX: .06, R0: -.55, R1: .6, R2: .7, R3: -1.0, L0: -.48, L1: .42, L2: .15, L3: -.62, L4: .1, L5: .55, r0: -1.42, l0: -1.42, r1: 0, l1: 0, r2: .95, l2: .95, r3: 2.15, l3: 2.0, r4: 1.25, l4: 1.25, r5: .4, l5: .4 };
const POSES = {
  Standing: {},
  Walking: { walk: 1, planted: 0, grip: 1.7, staffX: .5, staffZ: .55, R0: -.35, R3: -1.35, L0: 0, L1: .22, L3: -.5, L4: 0, L5: .7, r1: .08, l1: .08, r2: .1, l2: .1 },
  Landing: { y: .80, lean: .30, headX: -.2, R0: -.7, L0: -.6, L1: .7, L3: -.7, L4: 0, L5: .2, r0: -1.15, l0: -1.15, r1: .3, l1: .3, r3: 1.9, l3: 1.9, r5: -.55, l5: -.55, skirt: .4, lid: .7 },
  Pointing: { aim: 1, planted: 0, chestY: -.12, headZ: .05, L0: .12, L1: .72, L2: .1, L3: -.35, L4: 1.55, lid: .8, slant: .12, browTilt: .1, smile: 1.2, open: .25, perk: .4 },
  Sleeping: { ...SIT, headX: .38, headZ: .22, chestX: .16, lid: -1, slant: 0, browTilt: 0, smile: .5, doze: 1 },
  Meditating: { ...SIT, y: 1.15, off: 1, ground: 0, R3: -.95, L0: -.7, L3: -1.0, lid: -1, slant: 0, browTilt: .02, smile: .8, planted: 0, staffX: 0, staffZ: 1.45, grip: 1.9 },
  Waving: { L0: -.25, L1: 2.05, L2: .2, L3: -.55, L4: 0, L5: .03, lid: .85, slant: .05, smile: 1.3, open: .5, wave: 1, headZ: -.10 },
  Thinking: { L0: -.95, L1: .95, L2: .75, L3: -2.25, L4: 0, L5: .7, headZ: .20, headX: -.08, lid: .6, slant: .02, brow: .05, browTilt: .16, smile: .15, wide: .2 },
  Dancing: { dance: 1, L0: -.6, L1: 1.2, L3: -1.1, L4: 0, L5: .1, planted: 0, grip: 1.8, staffZ: .9, R1: 1.2, R3: -.8, lid: .5, smile: 1.4, open: .5 },
  Twirling: { twirl: 1, R0: -1.35, R1: .55, R2: .5, R3: -.45, planted: 0, grip: 1.87, lid: .6, slant: .3, browTilt: .3, smile: 1.2 },
  Angry: { lean: .10, L0: .12, L1: .85, L2: .1, L3: -.4, L4: 1.7, lid: .6, slant: .42, browTilt: .5, smile: -.9, open: .35, wide: .24, perk: -.6 },
  Dizzy: { dizzy: 1, lean: .06, L1: .6, L3: -.6, L4: 0, L5: .1, lid: .35, slant: -.12, browTilt: -.2, smile: -.4, open: .3, wide: .18, perk: -1 },
  Listening: { lean: .10, headX: -.05, headZ: .17, L0: -.75, L1: 1.15, L2: .55, L3: -2.05, L4: 0, L5: .25, lid: .95, slant: .04, brow: .05, browTilt: .02, smile: .7, perk: 1 },
  Working: { chestX: .10, headX: .20, R0: -.62, R1: .5, R2: .15, R3: -1.25, L0: -.62, L1: .25, L2: -.30, L3: -1.25, L4: 0, L5: .55, planted: 0, grip: 1.3, staffX: .2, staffZ: .30, lid: .45, slant: .24, browTilt: .26, smile: .6, busy: 1 },
  Answering: { chestX: -.04, L0: -.62, L1: .52, L2: .45, L3: -1.15, L4: 0, L5: .10, lid: .75, slant: .1, browTilt: .1, smile: 1.1, talk: 1 },
  Asking: { lean: .04, headZ: -.17, L0: -.55, L1: .62, L2: .35, L3: -2.0, L4: 0, L5: .02, lid: 1, slant: -.08, brow: .07, browTilt: -.14, smile: .5, open: .22, wide: .22, perk: .6 },
  Sitting: { ...SIT, lid: .3, slant: .06, browTilt: .08, smile: 1, wide: .27 },
  Jumping: { off: 1, y: 1.25, lean: .12, tip: .10, chestX: .15, chestY: .3, headX: -.12, headZ: .1, ground: 0, R0: -.25, R1: 1.95, R2: .25, R3: -.35, R5: 1.25, L0: -1.0, L1: .65, L2: .5, L3: -.55, L4: 0, L5: .05,
    r0: -1.35, r1: .18, r3: 1.7, r5: .45, l0: .35, l1: .25, l3: 1.25, l5: .7, staffX: .35, staffZ: .72, grip: 1.75, planted: 0, lid: .75, slant: .26, browTilt: .32, smile: 1.15, open: .95, wide: .33 },
  Grabbed: { off: 1, y: 1.17, lean: .1, chestX: .22, headX: -.16, ground: 0, R0: -.42, R1: .5, R2: .2, R3: -.5, R5: 1.25, L0: -.55, L1: .55, L2: .2, L3: -.75, L4: 0, L5: .25,
    r0: -.62, r1: .16, r3: .95, r5: .55, l0: -.35, l1: .2, l3: .7, l5: .6, staffX: .55, staffZ: .5, grip: 2.4, planted: 0, lid: 1, slant: -.16, brow: .07, browTilt: -.22, smile: -.35, open: .42, wide: .17 },
};
const z = document.getElementById('z'); let dozing = false;
const pose = { ...BASE };
let goal = { ...BASE }, clock = 0, stride = 0, facing = 0, flipping = null, target = null, cloudy = 0, blink = 0, nextBlink = 2, shownMouth = '';
const pointer = new THREE.Vector2(), gaze = new THREE.Vector2();
function take(k) { goal = { ...BASE, ...POSES[k] }; dozing = k === 'Sleeping'; if (!dozing) z.style.opacity = 0; }

const aimAt = new V(), aimed = new THREE.Quaternion(), Y = new V(0, 1, 0), hand = new V(), grip = new THREE.Quaternion(), upV = new V();
function step(dt) {
  clock += dt; time.value = clock;
  const t = clock, p = pose;
  for (const k in goal) p[k] = lerp(p[k], goal[k], ease(dt, 7));
  const breath = Math.sin(t * 1.9), air = 1 - p.ground, sway = Math.sin(t * .8), nod = p.talk * Math.sin(t * 5.1) * Math.sin(t * 1.7);
  stride += dt * 9.5; const step1 = Math.sin(stride), beat = Math.sin(t * 7.5);
  if (flipping) { flipping.t += dt; if (flipping.t >= flipping.of) flipping = null; }
  const roll = flipping ? -flipping.way * TAU * smoothstep(flipping.t / flipping.of, 0, 1) : 0, swing = clamp(-wind.x * .022, -.7, .7) * p.off * (goal.R5 && !flipping ? 1 : 0);
  body.position.set(p.dance * .10 * beat, p.y + p.walk * .06 * Math.abs(step1) + p.dance * .07 * Math.abs(beat) + cloudy * .05 * Math.sin(t * 2.2) + breath * .008 * p.ground + air * Math.sin(t * 2.1) * .07, 0);
  body.rotation.set(p.lean + air * .05 * Math.sin(t * 1.7), p.spin, p.tip + air * .06 * Math.sin(t * 1.4) + roll + swing + p.dance * .10 * beat + p.dizzy * .10 * Math.sin(t * 5));
  turn.rotation.y = lerp(turn.rotation.y, facing, ease(dt, 9));
  chest.rotation.set(p.chestX + breath * .014, p.chestY + sway * .02 + p.walk * .12 * step1, p.chestZ - p.dance * .14 * beat); chest.scale.setScalar(1 + breath * .008);
  gaze.lerp(pointer, ease(dt, 6));
  const mirror = turn.scale.x, yaw = mirror * clamp(gaze.x * .9 - turn.rotation.y, -.65, .65) * (1 - p.doze), pitch = clamp(-gaze.y * .45, -.4, .35) * (1 - p.busy) + .22 * p.busy;
  head.rotation.set(p.headX + pitch * .55 - breath * .012 + nod * .06, p.headY + yaw * .6 * (1 - p.busy * .7), p.headZ + sway * .018 + nod * .04 + p.dance * .12 * beat + p.dizzy * .22 * Math.sin(t * 4.2));
  for (const k of ['R', 'L']) {
    const a = arms[k], s = a.s, left = k === 'L' ? 1 : 0, tap = p.busy * Math.sin(t * 11 + s * 1.6), wave = left * p.talk, stepping = p.walk * step1 * s;
    a.shoulder.rotation.set(p[k + 0] + breath * .02 + wave * .16 * Math.sin(t * 2.7), s * (p[k + 2] + wave * .22 * Math.sin(t * 2.1)), s * (p[k + 1] + breath * .012 + left * p.wave * .28 * Math.sin(t * 9)));
    a.shoulder.rotation.x += left * stepping * -.5;
    a.elbow.rotation.set(p[k + 3] + tap * .10 + wave * .22 * Math.sin(t * 3.3), 0, -s * p[k + 4]);
    a.fingers.forEach(([curl, tip, by], i) => { const f = -s * (p[k + 5] * by + left * p.busy * .3 * Math.sin(t * 13 + i * 1.7)); curl.rotation.z = f; tip.rotation.z = f * 1.05; });
    const l = legs[k], f = k.toLowerCase(), kick = air * (1 - p.skirt) * .16 * Math.sin(t * 2.6 + s) + stepping * .62;
    l.thigh.rotation.set(p[f + 0] + kick, s * p[f + 2], s * p[f + 1]);
    l.knee.rotation.set(p[f + 3] - (kick - stepping * .62) + p.walk * .85 * Math.max(0, -Math.cos(stride) * s), s * p[f + 4], 0); l.ankle.rotation.x = p[f + 5];
    l.flap.rotation.set(p[f + 0] * lerp(.62, .10, p.skirt), s * p[f + 2] * .35 * (1 - p.skirt), s * p[f + 1] * .6);
    l.flap.scale.set(1 + .26 * p.skirt, 1 - .28 * p.skirt, 1 + .30 * p.skirt);
    // face
    const e = lids[k], shut = Math.max(blink, 0), wide = p.lid < 0 ? lerp(-.05, .62, -p.lid) : lerp(-.05, -.80, clamp(p.lid, 0, 1));
    e.slant.rotation.z = s * p.slant; e.upper.rotation.x = lerp(wide, .62, shut); e.lower.rotation.x = lerp(.62 + .15 * p.lid, .42, shut);
    e.glint.visible = shut < .3 && p.lid > -.2;
    eyes[k].rotation.set(pitch * .75 + p.dizzy * .35 * Math.sin(t * 9), yaw * .75 - s * .06 + p.dizzy * .35 * Math.cos(t * 9), 0);
    brows[k].brow.rotation.z = s * p.browTilt; brows[k].brow.position.y = brows[k].y + p.brow;
    ears[k].ear.scale.setScalar(1 + .12 * p.perk);
    ears[k].ear.rotation.z = -s * (.12 - .22 * p.perk + .10 * Math.max(0, Math.sin(t * 1.1 + s * 2)) ** 12);
  }
  if (t > nextBlink) { blink = 1; nextBlink = t + 1.8 + rnd() * 3.5; }
  blink = Math.max(0, blink - dt * 7);
  const said = clamp(p.open + p.talk * (.32 + .34 * Math.sin(t * 9.3) * Math.sin(t * 4.1 + 1)), 0, 1), key = [p.smile, said, p.wide].map((x) => x.toFixed(3)).join();
  if (key !== shownMouth) { drawMouth(p.smile, said, p.wide); shownMouth = key; }
  // the staff passes through his right hand
  turn.updateMatrixWorld(true);
  const r = arms.R;
  if (p.aim > .02 && target) { // the arm goes towards it first, the staff does the rest
    turn.worldToLocal(aimAt.copy(target)); turn.worldToLocal(r.shoulder.getWorldPosition(hand)); const out = clamp(Math.atan2(hand.x - aimAt.x, hand.y - aimAt.y), .35, 2.5);
    r.shoulder.rotation.set(lerp(r.shoulder.rotation.x, -.25, p.aim), 0, -lerp(-r.shoulder.rotation.z, out, p.aim)); r.elbow.rotation.x = lerp(r.elbow.rotation.x, -.30, p.aim); turn.updateMatrixWorld(true);
  }
  turn.worldToLocal(r.wrist.localToWorld(hand.set(-r.s * .085, -.17, 0)));
  staff.rotation.set(p.staffX + p.busy * .10 * Math.sin(t * 5), 0, p.staffZ + p.busy * .14 * Math.sin(t * 7) + p.twirl * t * 13, 'XYZ'); grip.setFromEuler(staff.rotation); upV.set(0, 1, 0).applyQuaternion(grip);
  staff.position.copy(hand).addScaledVector(upV, -lerp(p.grip, (hand.y - .03) / Math.max(.4, upV.y), p.planted));
  staff.scale.y = 1;
  if (p.aim > .02 && target) { // it grows as long as it has to: that is what this staff is known for
    upV.subVectors(aimAt, hand); const far = upV.length() - .10 * Math.abs(Math.sin(t * 5.5)), long = Math.max(1, (far + .45) / STAFF);
    grip.slerp(aimed.setFromUnitVectors(Y, upV.normalize()), p.aim); staff.quaternion.copy(grip); staff.scale.y = lerp(1, long, p.aim); upV.set(0, 1, 0).applyQuaternion(grip);
    staff.position.lerp(aimAt.copy(hand).addScaledVector(upV, -(STAFF * long - far)), p.aim);
  }
  cloud.scale.setScalar(Math.max(.001, cloudy)); cloud.visible = cloudy > .02; cloud.position.y = -.30 + .05 * Math.sin(t * 2.2); puffs.forEach((m, i) => { m.position.x = m.userData.x + .05 * Math.sin(t * 1.3 + i * 1.7); });
  blob.material.opacity = .30 * (1 - cloudy) * (1 - p.off); blob.scale.set(1 + .5 * p.skirt, 1, 1);
  turn.updateMatrixWorld(true);
  for (let n = Math.ceil(dt / .034) || 1, i = 0; i < n; i++) moveChains(dt / n, t); // few pictures a second must not make the tail stiff
}

// ---------- his cloud, and the small shadow under his feet ----------
const cloud = new THREE.Group(), puffs = [[0, 0, .1, .62], [-.62, -.02, .05, .46], [.62, -.02, .05, .48], [-1.08, -.05, 0, .30], [1.10, -.04, 0, .31], [-.30, .02, .42, .42], [.34, .02, .42, .40], [.0, -.05, -.4, .5]].map(([x, y, z, r]) => {
  const m = new THREE.Mesh(new THREE.SphereGeometry(r, 18, 12).scale(1, .55, .9), solid('#fff4e6', { roughness: 1, emissive: '#e8a98a', emissiveIntensity: .22 })); m.position.set(x, y - .1, z); m.userData.x = x; m.receiveShadow = true; cloud.add(m); return m; });
scene.add(cloud);
const blob = new THREE.Mesh(new THREE.PlaneGeometry(2.3, 1.1).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ transparent: true, depthWrite: false, map: paint(128, 64, (g) => { const s = g.createRadialGradient(64, 32, 2, 64, 32, 32); s.addColorStop(0, '#000'); s.addColorStop(1, 'rgba(0,0,0,0)'); g.setTransform(2, 0, 0, 1, -64, 0); g.fillStyle = s; g.fillRect(0, 0, 128, 64); }) }));
blob.position.y = .01; scene.add(blob);

// ---------- pieces that never move against each other become one: far fewer things to draw ----------
{
  const moving = new Set([...Object.values(eyes), ...Object.values(lids).map((l) => l.glint), mouth, teeth, tongue, ...fangs]), hairy = (m) => m.geometry.isInstancedBufferGeometry;
  const metal = solid('#ffffff', { vertexColors: true, metalness: 1, roughness: .32, side: THREE.DoubleSide }), matte = solid('#ffffff', { vertexColors: true, roughness: .74, side: THREE.DoubleSide });
  const plain = (m) => m.isMeshStandardMaterial && !m.isMeshPhysicalMaterial && !m.map && !m.vertexColors, same = (m) => plain(m) ? (m.metalness > .5 ? metal : matte) : m;
  const dyed = (g, m) => { if (plain(m)) { const n = g.attributes.position.count, c = new Float32Array(n * 3); for (let i = 0; i < n; i++) c.set([m.color.r, m.color.g, m.color.b], i * 3); g.setAttribute('color', new THREE.BufferAttribute(c, 3)); } return g; };
  const groups = []; turn.traverse((g) => { if (g.isGroup) groups.push(g); });
  for (const g of groups) {
    const sets = new Map(), gather = (node, at) => { for (const m of [...node.children]) if (m.isMesh && !hairy(m) && !moving.has(m) && !m.children.some(hairy)) {
      m.updateMatrix(); const to = at.clone().multiply(m.matrix), k = same(m.material); gather(m, to); sets.set(k, [...sets.get(k) ?? [], dyed(m.geometry.clone().applyMatrix4(to), m.material)]); node.remove(m); } };
    gather(g, new THREE.Matrix4());
    for (const [material, all] of sets) { const m = new THREE.Mesh(all.length > 1 ? mergeGeometries(all.some((x) => !x.index) ? all.map((x) => x.index ? x.toNonIndexed() : x) : all) : all[0], material); m.castShadow = m.receiveShadow = true; g.add(m); }
  }
  renderer.shadowMap.autoUpdate = false; // refreshed in draw()
}

// ---------- one point here is one point on your screen ----------
let far = 1, middle = 0, wantCloud = 0, fps = 30, sayFor = 0;
function resize() {
  renderer.setSize(innerWidth, innerHeight); const high = innerHeight / SCALE;
  far = high / 2 / Math.tan(THREE.MathUtils.degToRad(12)); middle = high / 2 - FOOT / SCALE;
  camera.aspect = innerWidth / innerHeight; camera.position.set(0, middle, far); camera.lookAt(0, middle, 0); camera.updateProjectionMatrix();
}
addEventListener('resize', resize);
let shaded = -1;
const draw = () => { if (clock - shaded > .16 || clock < shaded) { shaded = clock; renderer.shadowMap.needsUpdate = true; } renderer.render(scene, camera); };
let last = performance.now();
function frame(now) {
  const dt = clamp((now - last) / 1000, 0, .2); last = now;
  cloudy = lerp(cloudy, wantCloud, ease(dt, 9)); step(dt); draw(); loop();
  if (dozing) { const k = clock / 2.6 % 1; z.style.opacity = Math.min(1, k * 4, (1 - k) * 2); z.style.transform = `translate(${16 * k}px, ${-34 * k}px) scale(${1 + .4 * k})`; }
}
let waiting = 0;
function loop() { clearTimeout(waiting); if (fps > 0) waiting = setTimeout(() => frame(performance.now()), Math.max(1, 1000 / fps - (performance.now() - last))); } // no display link: it would tick sixty times a second for eighteen pictures
const words = document.getElementById('say');
window.W = {
  pose: (k) => take(k),
  /** Which way he looks: -1 left, 0 to you, 1 right. */
  face: (a) => { facing = a; },
  mirror: (on) => { turn.scale.x = on ? -1 : 1; chains.forEach((c) => { c.ready = false; }); },
  /** Where the tip of the staff goes, in points from his feet, right and up. */
  aim: (x, y) => { const z = .7, k = 1 - z / far; target = new V(x / SCALE * k, middle + (y / SCALE - middle) * k, z); },
  cloud: (on) => { wantCloud = on ? 1 : 0; },
  flip: (way, seconds) => { flipping = { way, of: seconds, t: 0 }; },
  /** Every moment: his speed in points a second, and where your cursor is from his head. */
  move: (vx, vy, gx, gy) => { wind.set(vx / SCALE, vy / SCALE, 0).clampLength(0, 70); pointer.set(clamp(gx, -1, 1), clamp(gy, -1, 1)); },
  fps: (n) => { const slept = fps === 0; fps = n; if (!n && dozing) { z.style.opacity = .9; z.style.transform = 'translate(6px, -12px)'; } if (slept && n) { last = performance.now(); loop(); } },
  say: (text, seconds) => { words.textContent = text; words.className = text ? 'on' : ''; clearTimeout(sayFor); sayFor = setTimeout(() => { words.className = ''; }, seconds * 1000); },
  settle: (s) => { for (let i = 0; i < s * 60; i++) { cloudy = lerp(cloudy, wantCloud, ease(1 / 60, 9)); step(1 / 60); } draw(); }, // for looking at him from outside
};
resize(); take('Standing'); step(0); draw(); loop();
window.webkit?.messageHandlers?.wukong?.postMessage('ready');
