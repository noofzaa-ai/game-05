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
  } else if(brush==2){ float r=length(p); float a=atan(p.y,p.x);
    float flowg=texture2D(ink_tex,uv*1.3+vec2(time*0.06,time*0.025)).r;
    float draw_on=ease_out(pr/0.35); float ang=fract(a/6.2831853+0.5);
    float on=smoothstep(0.,0.03,draw_on*1.05-ang); float rim=texture2D(ink_tex,uv).a*on;
    float front=mix(0.08,0.86,pr*pr*(3.-2.*pr));
    float fill=smoothstep(front+0.03,front-0.03,r+(flowg-0.5)*0.12)*(0.45+0.4*flowg);
    float tick_a=abs(fract(a/6.2831853*8.)-0.5)*2.;
    float ticks=smoothstep(0.16,0.05,tick_a)*smoothstep(0.58,0.62,r)*smoothstep(0.74,0.7,r)*smoothstep(0.2,0.45,pr);
    float d=max(max(rim,ticks*0.9),fill*0.55); float hot=smoothstep(0.8,1.,pr);
    o=paint(d,0.18,flowg,mix(color,accent,hot*0.5+fill*0.15),hot*max(rim,ticks));
    o.a*=max(max(rim,ticks),0.35+0.65*hot);
  } else if(brush==7){ vec2 q=rot(p,seed*3.14159265*0.5-0.7);
    float along=q.x*0.5+0.5; float drawn_to=ease_out(pr/0.18); float vis=step(along,drawn_to);
    float u=clamp((drawn_to-along)/max(drawn_to,0.05),0.,1.);
    float d=texture2D(ink_tex,vec2(clamp(1.-u,0.,1.)*0.9+0.05,q.y*1.6*0.5+0.5)).g*vis;
    d*=smoothstep(1.,0.82,abs(q.x))*smoothstep(0.62,0.3,abs(q.y))*smoothstep(1.,0.85,length(p));
    o=paint(d,threshold(1.,0.2,g),g,color,(1.-smoothstep(0.,0.3,pr))*smoothstep(0.5,0.9,d));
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
const BRUSH = { splash: 0, enso: 1, sigil: 2, glyph: 4, comet: 5, cut: 7 };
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

// ---------- composer (approximate mirror of client/vfx/ink_recipe.gd) ----------
// Each skill: a shape from R.shapes + its base element. Runes come from R.modifiers:
//   count/fan  -> more copies (fork), scale -> bigger (wide_stroke), ring2 -> a second delayed ring (aftershock),
//   element    -> tint + status marker (ember/frost/storm/blight ink).
const SKILLS = {
  frost_lance: { name: "Frost Lance", shape: "projectile", element: "frost", weight: "skill", marker: "chill",
    states: [[], ["fork"], ["fork", "ember_ink"]] },
  hail_well: { name: "Hail Well", shape: "ground_zone", element: "frost", weight: "skill", marker: "chill",
    states: [[], ["aftershock"], ["aftershock", "blight_ink"]] },
  wide_reap: { name: "Wide Reap", shape: "slash", element: "neutral", weight: "basic", marker: null,
    states: [[], ["wide_stroke"], ["wide_stroke", "frost_ink"]] },
};
const EL_TH = { neutral: "ไม่มีธาตุ", fire: "ไฟ", frost: "น้ำแข็ง", storm: "สายฟ้า", blight: "พิษ", heal: "ฮีล" };
let skillId = "frost_lance";

function compose(sk, runes) {
  let element = sk.element, count = 1, fan = 0, marker = sk.marker, scale = 1, ring2 = null;
  const lines = [];
  for (const id of runes) {
    const m = R.modifiers[id];
    if (!m) continue;
    if (m.count) { count = m.count; fan = m.fan || 0; lines.push(`${id}: แตก ${m.count} ลูก มุมกว้าง ${fan}°`); }
    if (m.scale) { scale *= m.scale; lines.push(`${id}: ขนาด ×${m.scale}`); }
    if (m.ring2) { ring2 = m.ring2; lines.push(`${id}: วงที่สองตามมา ${m.ring2.delay} วิ ใหญ่ ×${m.ring2.scale}`); }
    if (m.element) { element = m.element; marker = m.marker || null; lines.push(`${id}: เปลี่ยนเป็นธาตุ${EL_TH[element]} · ติดสถานะ ${marker}`); }
  }
  return { element, count, fan, marker, scale, ring2, lines };
}

let state = 0, speed = 1, playing = true, t = 0;
const live = [];
const CYCLE = { projectile: 2.2, ground_zone: 3.0, slash: 1.6 };
const FLIGHT = 0.55;
function clearLive() { for (const o of live) { scene.remove(o.mesh); o.mesh.geometry.dispose(); o.mesh.material.dispose(); } live.length = 0; }
// face: "camera" (billboard) or "ground" (lies flat)
function spawn(brush, el, pos, size, seconds, delay, opts = {}) {
  const mesh = makeQuad(brush, el, opts);
  mesh.position.copy(pos);
  mesh.scale.setScalar(size);
  mesh.visible = false;
  live.push({ mesh, start: delay, seconds, brush, face: opts.face || "camera" });
  return mesh;
}
const avg = (v) => (Array.isArray(v) ? (v[0] + v[1]) / 2 : v || 0.6);
function marker(c, at, delay) {
  if (!c.marker) return;
  const mk = R.markers[c.marker];
  spawn("glyph", R.elements[mk.element], at.clone().add(new THREE.Vector3(0, 1.7, 0.2)), mk.size * 1.4, 1.2, delay, { glyph: R.glyphs.indexOf(c.marker) });
}

function castOnce() {
  clearLive();
  const sk = SKILLS[skillId];
  const c = compose(sk, sk.states[state]);
  const el = R.elements[c.element];
  const shape = R.shapes[sk.shape];
  const s = R.weights[sk.weight].size * c.scale;
  if (sk.shape === "projectile") {
    const origin = new THREE.Vector3(-4.1, 0.9, 0);
    const targets = c.count === 1 ? [dummies[1]] : dummies;
    for (const d of targets) {
      const to = new THREE.Vector3(d.position.x, 0.9, d.position.z);
      const comet = spawn("comet", el, origin, 1, FLIGHT, 0.1);
      comet.userData = { from: origin.clone(), to, len: shape.flight.length * s, wid: shape.flight.width * s };
      const hitAt = 0.1 + FLIGHT;
      for (const L of shape.layers) if (L.brush) spawn(L.brush, el, to.clone().add(new THREE.Vector3(0, 0.2, 0.4)), avg(L.size) * s, L.seconds, hitAt, { ink: L.ink });
      marker(c, to, hitAt + 0.15);
    }
  } else if (sk.shape === "ground_zone") {
    const centre = new THREE.Vector3(2.9, 0.03, 0);
    const tele = shape.beats.telegraph;  // the sigil draws itself on over the wind-up, then the zone lands
    spawn("sigil", el, centre, 3.6 * s, tele, 0.1, { face: "ground", ink: 0.8 });
    const hitAt = 0.1 + tele;
    const land = (at, k) => {
      for (const L of shape.layers) if (L.brush) spawn(L.brush, el, centre.clone().setY(0.04 + 0.01 * k), avg(L.size) * s * (k ? c.ring2.scale : 1), L.seconds, at, { face: "ground", ink: L.ink });
    };
    land(hitAt, 0);
    if (c.ring2) land(hitAt + c.ring2.delay, 1);
    for (const d of dummies) marker(c, d.position.clone(), hitAt + 0.1);
  } else {  // slash: a cut mark + splash on the target in front of the hero
    const tgt = dummies[1];
    hero.position.set(1.7, 0, 0);
    const at = new THREE.Vector3(tgt.position.x, 0.9, tgt.position.z + 0.35);
    const hitAt = 0.25;
    for (const L of shape.layers) if (L.brush) spawn(L.brush, el, at, avg(L.size) * s, L.seconds, hitAt + (L.beat === "payload" ? 0.05 : 0), { ink: L.ink, tone: L.color === "light" && c.element !== "neutral" ? "main" : (L.color === "light" ? "dark" : "main") });
    if (c.scale > 1) for (const d of [dummies[0], dummies[2]]) spawn("cut", el, new THREE.Vector3(d.position.x, 0.9, d.position.z + 0.35), 1.2 * s, 0.32, hitAt + 0.04, { ink: 0.9, tone: c.element === "neutral" ? "dark" : "main" });
    const hit = c.scale > 1 ? dummies : [tgt];
    for (const d of hit) marker(c, d.position.clone(), hitAt + 0.1);
  }
  if (sk.shape !== "slash") hero.position.set(-4.5, 0, 0);
  const sum = [`สกิล: ${sk.name} (${sk.shape} · ระดับ ${sk.weight})`, `ธาตุ: ${EL_TH[c.element]}`, ...c.lines];
  if (c.marker) sum.push(`โดนแล้วติดอักษรสถานะ: ${c.marker}`);
  if (!sk.states[state].length) sum.push("ไม่ใส่รูน");
  document.getElementById("summary").textContent = sum.join("\n");
  document.querySelector("header h1").textContent = `VFX Preview · ${sk.name}`;
  const btns = document.querySelectorAll("#runes button");
  sk.states.forEach((st, i) => { btns[i].textContent = st.length ? st.map((x) => x.replace(/_/g, " ")).join(" + ") : "ไม่ใส่รูน"; });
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
const GROUND_Q = new THREE.Quaternion().setFromEuler(new THREE.Euler(-Math.PI / 2, 0, 0));
castOnce();
function frame() {
  const dt = clock.getDelta() * (playing ? speed : 0);
  loopT += dt; t += dt;
  if (loopT > CYCLE[SKILLS[skillId].shape]) { loopT = 0; castOnce(); }
  for (const o of live) {
    const pr = (loopT - o.start) / o.seconds;
    o.mesh.visible = pr >= 0 && pr <= 1;
    if (!o.mesh.visible) continue;
    const u = o.mesh.material.uniforms;
    u.progress.value = pr; u.time.value = t;
    if (o.brush === "comet") {
      const { from, to, len, wid } = o.mesh.userData;
      const dir = to.clone().sub(from).normalize();
      o.mesh.position.copy(from.clone().lerp(to, Math.min(pr, 1))).add(dir.clone().multiplyScalar(-len * 0.5));
      o.mesh.scale.set(wid, len, 1);
      o.mesh.lookAt(o.mesh.position.clone().add(new THREE.Vector3(0, 1, 0.35)));
      o.mesh.rotateZ(-Math.atan2(dir.z, dir.x) - Math.PI / 2);
    } else if (o.face === "ground") {
      o.mesh.quaternion.copy(GROUND_Q);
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
for (const b of document.querySelectorAll("#skills button")) b.onclick = () => {
  document.querySelectorAll("#skills button").forEach((x) => x.classList.remove("on"));
  b.classList.add("on"); skillId = b.dataset.skill; state = 0;
  document.querySelectorAll("#runes button").forEach((x, i) => x.classList.toggle("on", i === 0));
  loopT = 0; castOnce();
};
document.getElementById("play").onclick = (e) => { playing = !playing; e.target.textContent = playing ? "⏸ หยุด" : "▶ เล่น"; e.target.classList.toggle("on", playing); };
for (const b of document.querySelectorAll(".spd")) b.onclick = () => {
  document.querySelectorAll(".spd").forEach((x) => x.classList.remove("on")); b.classList.add("on"); speed = +b.dataset.speed;
};
window.__vfx = {
  setSkill: (k) => { skillId = k; state = 0; loopT = 0; castOnce(); },
  setState: (s) => { state = s; loopT = 0; castOnce(); }, seek: (s) => { loopT = s; }, pause: () => { playing = false; },
};
