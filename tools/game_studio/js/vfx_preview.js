// Web VFX preview (Frost Lance). Mirrors, approximately, client/vfx/ink_brush.gdshader (brushes splash/enso/glyph/comet,
// paint() + threshold() + dry dissolve) and client/vfx/ink_recipe.gd (shape "projectile": comet flight, enso + splash
// impact, mote burst; rune modifiers fork = count/fan, *_ink = element tint + status marker). Reads the same
// data/vfx/ink_recipes.json and the same art/vfx/ink atlases (copied into img/vfx/).
import * as THREE from "three";

const R = await (await fetch("img/vfx/ink_recipes.json")).json();
const view = document.getElementById("view");
const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
view.appendChild(renderer.domElement);
const scene = new THREE.Scene();
scene.background = new THREE.Color(R.palette.paper);
const camera = new THREE.PerspectiveCamera(40, 16 / 9, 0.1, 100);
camera.position.set(0, 11, 9);  // steep fight camera, looking at the board centre
camera.lookAt(0, 0, 0);

const loader = new THREE.TextureLoader();
const inkTex = loader.load("img/vfx/ink_atlas.png");
inkTex.wrapS = inkTex.wrapT = THREE.RepeatWrapping;
const glyphTex = loader.load("img/vfx/glyphs.png");
for (const t of [inkTex, glyphTex]) { t.colorSpace = THREE.NoColorSpace; t.generateMipmaps = true; }
glyphTex.flipY = false;  // Godot UV: v = 0 at the top of the atlas

// ---------- ground + stand-ins ----------
const ground = new THREE.Mesh(new THREE.PlaneGeometry(16, 9), new THREE.MeshBasicMaterial({ color: 0xe9dcc0 }));
ground.rotation.x = -Math.PI / 2;
scene.add(ground);
function standIn(color, h) {
  const g = new THREE.Group();
  const body = new THREE.Mesh(new THREE.CapsuleGeometry(0.32, h - 0.64, 4, 10), new THREE.MeshBasicMaterial({ color }));
  body.position.y = h / 2;
  const rim = new THREE.Mesh(new THREE.CapsuleGeometry(0.36, h - 0.64, 4, 10), new THREE.MeshBasicMaterial({ color: 0x1a1612, side: THREE.BackSide }));
  rim.position.y = h / 2;
  g.add(rim, body);
  scene.add(g);
  return g;
}
const hero = standIn(0x6e665c, 1.35);
hero.position.set(-4.5, 0, 0);
const dummies = [[2.5, -1.6], [3.2, 0], [2.5, 1.6]].map(([x, z]) => { const d = standIn(0xb8a888, 1.4); d.position.set(x, 0, z); return d; });

// ---------- ink brush material (mirror of ink_brush.gdshader, brushes 0 splash, 1 enso, 4 glyph, 5 comet) ----------
const FRAG = `
precision highp float;
uniform sampler2D ink_tex; uniform sampler2D glyph_tex;
uniform int brush; uniform vec3 color; uniform vec3 accent; uniform vec3 ink_color;
uniform float ink; uniform float progress; uniform float seed; uniform float glyph; uniform float time;
varying vec2 vUv;
float ease_out(float x){ float c=clamp(x,0.,1.); return 1.-(1.-c)*(1.-c)*(1.-c); }
vec2 rot(vec2 p,float a){ float c=cos(a),s=sin(a); return vec2(p.x*c-p.y*s,p.x*s+p.y*c); }
vec4 paint(float d,float t,float g,vec3 body,float hi){
  float band=0.05; float cover=smoothstep(t,t+0.035,d); if(cover<=0.) return vec4(0.);
  float rim=cover*(1.-smoothstep(t+0.035,t+0.035+band*2.2,d));
  vec3 pen=mix(body*0.3,ink_color,0.6); vec3 col=body*(0.86+0.26*g);
  col=mix(col,accent,clamp(hi,0.,1.)); col=mix(col,pen,rim*ink);
  return vec4(col,cover*mix(0.9,1.,rim));
}
float threshold(float grow,float floor_t,float g){
  float t=mix(1.02,floor_t,grow); float dry=smoothstep(0.62,1.,progress);
  return mix(t,1.05,dry)+(g-0.5)*0.22*dry;
}
void main(){
  vec2 uv=vUv; vec2 p=uv*2.-1.; float pr=clamp(progress,0.,1.);
  float g=texture2D(ink_tex,uv*1.7+vec2(seed*0.37,seed*0.61)).r; vec4 o=vec4(0.);
  if(brush==0){ vec2 q=rot(p,seed*6.2831853)*0.5+0.5;
    float d=(q.x<0.||q.x>1.||q.y<0.||q.y>1.)?0.:texture2D(ink_tex,q).b;
    o=paint(d,threshold(ease_out(pr/0.3),0.06,g),g,color,smoothstep(0.55,0.95,d)*(1.-smoothstep(0.,0.45,pr)));
  } else if(brush==1){ float grow=ease_out(pr/0.45); vec2 q=rot(p,seed*6.2831853)/mix(0.55,1.,grow);
    float ang=fract(atan(q.y,q.x)/6.2831853+0.5); float on=smoothstep(0.,0.04,ease_out(pr/0.25)*1.06-ang);
    vec2 s=q*0.5+0.5; float d=(s.x<0.||s.x>1.||s.y<0.||s.y>1.)?0.:texture2D(ink_tex,s).a*on;
    o=paint(d,threshold(1.,0.22,g),g,color,(1.-smoothstep(0.,0.3,pr))*0.6);
  } else if(brush==4){ float pop=1.+0.35*sin(clamp(pr/0.22,0.,1.)*3.14159265)*(1.-step(1.,pr/0.22));
    vec2 pg=vec2(uv.x,1.-uv.y)*2.-1.; vec2 q=(pg/max(pop*ease_out(pr/0.12),0.05))*0.5+0.5; float cell=floor(glyph+0.5);
    vec2 gi=vec2(mod(cell,4.),floor(cell/4.));
    vec4 gs=(q.x<0.||q.x>1.||q.y<0.||q.y>1.)?vec4(0.):texture2D(glyph_tex,(q*0.96+0.02+gi)/4.);
    float d=max(gs.r,gs.g); float t=threshold(1.,0.25,g); float cover=smoothstep(t,t+0.05,d);
    vec3 pen=mix(color*0.25,ink_color,0.7); vec3 col=mix(pen,color*(0.9+0.2*g),smoothstep(0.35,0.6,gs.r));
    o=vec4(col,cover);
  } else { float u=uv.y; float v=p.x;
    float wob=(texture2D(ink_tex,vec2(u*0.7-time*1.3,0.3+seed*0.1)).r-0.5)*0.25*u;
    float d=texture2D(ink_tex,vec2(clamp(u*0.92+0.04,0.,1.),(v+wob)*0.5+0.5)).g;
    float head=smoothstep(0.42,0.18,length(vec2(v*0.9,(u-0.1)*3.4)));
    d=max(d,head); float flick=texture2D(ink_tex,vec2(u*2.-time*2.4,v*0.5+0.5+seed)).r;
    d*=0.75+0.5*flick*smoothstep(0.1,0.5,u)+0.25*(1.-smoothstep(0.1,0.5,u));
    o=paint(d,0.2+smoothstep(0.85,1.,pr)*0.8,flick,color,head);
  }
  if(o.a<=0.01) discard; gl_FragColor=vec4(o.rgb,o.a);
}`;
const VERT = `varying vec2 vUv; void main(){ vUv=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }`;
const BRUSH = { splash: 0, enso: 1, glyph: 4, comet: 5 };
const hex = (h) => new THREE.Color(h);
function makeQuad(brush, el, opts = {}) {
  const m = new THREE.ShaderMaterial({
    vertexShader: VERT, fragmentShader: FRAG, transparent: true, depthWrite: false, side: THREE.DoubleSide,
    uniforms: {
      ink_tex: { value: inkTex }, glyph_tex: { value: glyphTex }, brush: { value: BRUSH[brush] },
      color: { value: hex(el[opts.tone || "main"]) }, accent: { value: hex(el.light) }, ink_color: { value: hex(R.palette.ink) },
      ink: { value: opts.ink ?? 0.7 }, progress: { value: 0 }, seed: { value: Math.random() }, glyph: { value: opts.glyph ?? 0 }, time: { value: 0 },
    },
  });
  const q = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), m);
  scene.add(q);
  return q;
}

// ---------- composer (mirror of ink_recipe.gd for shape "projectile") ----------
const shape = R.shapes.projectile;
const weight = R.weights.skill;
const STATES = [
  { runes: [], label: "ไม่ใส่รูน" },
  { runes: ["fork"], label: "Fork" },
  { runes: ["fork", "ember_ink"], label: "Fork + Ember Ink" },
];
function compose(runes) {
  let element = "frost", count = 1, fan = 0, marker = null;
  const lines = [];
  for (const id of runes) {
    const m = R.modifiers[id];
    if (!m) continue;
    if (m.count) { count = m.count; fan = m.fan || 0; lines.push(`${id}: แตก ${m.count} ลูก มุมกว้าง ${fan}°`); }
    if (m.element) { element = m.element; marker = m.marker || null; lines.push(`${id}: เปลี่ยนเป็นธาตุ${element === "fire" ? "ไฟ" : element} · ติดสถานะ ${marker}`); }
  }
  if (!marker && element === "frost") marker = "chill";
  return { element, count, fan, marker, lines };
}

let state = 0, speed = 1, playing = true, t = 0;
const live = [];
const CYCLE = 2.2, FLIGHT = 0.55;  // seconds: cast loop and projectile flight
function clearLive() { for (const o of live) { scene.remove(o.mesh); o.mesh.geometry.dispose(); o.mesh.material.dispose(); } live.length = 0; }
function spawn(brush, el, pos, size, seconds, delay, opts = {}) {
  const mesh = makeQuad(brush, el, opts);
  mesh.position.copy(pos);
  mesh.scale.setScalar(size);
  mesh.visible = false;
  live.push({ mesh, start: delay, seconds, brush, opts });
  return mesh;
}
function castOnce() {
  clearLive();
  const c = compose(STATES[state].runes);
  const el = R.elements[c.element];
  const origin = new THREE.Vector3(-4.1, 0.9, 0);
  const s = weight.size;
  const targets = c.count === 1 ? [dummies[1]] : dummies;
  targets.forEach((d, i) => {
    const to = new THREE.Vector3(d.position.x, 0.9, d.position.z);
    const comet = spawn("comet", el, origin, 1, FLIGHT, 0.1);
    comet.userData = { from: origin.clone(), to, len: shape.flight.length * s, wid: shape.flight.width * s };
    const hitAt = 0.1 + FLIGHT;
    for (const L of shape.layers) {
      const size = (L.size ? (L.size[0] + L.size[1]) / 2 : L.size || 0.6) * s;
      if (L.brush === "enso" || L.brush === "splash") spawn(L.brush, el, to.clone().add(new THREE.Vector3(0, 0.2, 0.4)), size, L.seconds, hitAt + (L.beat === "payload" ? 0.05 : 0), { ink: L.ink });
    }
    if (c.marker) {
      const gi = R.glyphs.indexOf(c.marker);
      const mk = R.markers[c.marker];
      spawn("glyph", R.elements[mk.element], to.clone().add(new THREE.Vector3(0, 1.7, 0.2)), mk.size * 1.4, 1.2, hitAt + 0.15, { glyph: gi });
    }
  });
  const sum = [`สกิล: Frost Lance (ลูกยิง · ระดับ skill)`, `ธาตุ: ${c.element}`, `จำนวนลูก: ${c.count}`, ...c.lines];
  if (c.marker) sum.push(`โดนแล้วติดอักษรสถานะ: ${c.marker}`);
  document.getElementById("summary").textContent = sum.join("\n");
}

function resize() {
  const w = view.clientWidth, h = view.clientHeight;
  renderer.setSize(w, h, false);
  camera.aspect = w / h; camera.updateProjectionMatrix();
}
addEventListener("resize", resize);
resize();

const clock = new THREE.Clock();
let loopT = 0;
castOnce();
function frame() {
  const dt = clock.getDelta() * (playing ? speed : 0);
  loopT += dt; t += dt;
  if (loopT > CYCLE) { loopT = 0; castOnce(); }
  for (const o of live) {
    const local = loopT - o.start;
    const pr = local / o.seconds;
    o.mesh.visible = pr >= 0 && pr <= 1;
    if (!o.mesh.visible) continue;
    const u = o.mesh.material.uniforms;
    u.progress.value = pr; u.time.value = t;
    if (o.brush === "comet") {
      const { from, to, len, wid } = o.mesh.userData;
      const pos = from.clone().lerp(to, Math.min(pr, 1));
      o.mesh.position.copy(pos);
      const dir = to.clone().sub(from).normalize();
      // lay the comet along its flight in the ground plane, head (uv.y 0) leading, then tilt toward the camera
      o.mesh.scale.set(wid, len, 1);
      o.mesh.position.add(dir.clone().multiplyScalar(-len * 0.5));
      o.mesh.lookAt(o.mesh.position.clone().add(new THREE.Vector3(0, 1, 0.35)));
      const ang = Math.atan2(dir.z, dir.x);
      o.mesh.rotateZ(-ang - Math.PI / 2);
    } else {
      o.mesh.quaternion.copy(camera.quaternion);
    }
  }
  renderer.render(scene, camera);
  requestAnimationFrame(frame);
}
frame();

for (const b of document.querySelectorAll("#runes button")) b.onclick = () => {
  document.querySelectorAll("#runes button").forEach((x) => x.classList.remove("on"));
  b.classList.add("on"); state = +b.dataset.state; loopT = 0; castOnce();
};
document.getElementById("play").onclick = (e) => { playing = !playing; e.target.textContent = playing ? "⏸ หยุด" : "▶ เล่น"; e.target.classList.toggle("on", playing); };
for (const b of document.querySelectorAll(".spd")) b.onclick = () => {
  document.querySelectorAll(".spd").forEach((x) => x.classList.remove("on")); b.classList.add("on"); speed = +b.dataset.speed;
};
window.__vfx = { setState: (s) => { state = s; loopT = 0; castOnce(); }, seek: (s) => { loopT = s; }, pause: () => { playing = false; } };
