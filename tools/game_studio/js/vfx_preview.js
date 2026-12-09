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
uniform float ink; uniform float opacity; uniform float progress; uniform float seed; uniform float glyph; uniform float time;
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
  } else if(brush==8){ float ang=atan(p.y,p.x); float spoke=abs(fract(ang*1.59154943+seed*0.17)-0.5)*2.;
    float rad=length(p); float grow=ease_out(pr/0.16); float reach=mix(0.96,0.30,spoke*spoke);
    float valley=abs(fract(ang*1.59154943+0.5+seed*0.17)-0.5)*2.;
    reach=max(reach,mix(0.58,0.26,valley)*0.9);
    float tooth=texture2D(ink_tex,vec2(fract(ang*1.3+seed),0.41)).r;
    reach*=(0.86+0.22*tooth)*mix(0.42,1.,grow);
    float d=smoothstep(reach,reach-0.07,rad); d=max(d,smoothstep(0.42,0.1,rad)*grow);
    o=paint(d,threshold(1.,0.1,g),g,color,smoothstep(0.22,0.,rad)*(1.-smoothstep(0.,0.2,pr)));
    float outer=smoothstep(reach-0.22,reach-0.02,rad)*step(0.2,d);
    o.rgb=mix(o.rgb,ink_color,outer*0.9);
  } else { float u=uv.y; float v=p.x;
    float wob=(texture2D(ink_tex,vec2(u*0.7-time*1.3,0.3+seed*0.1)).r-0.5)*0.25*u;
    float d=texture2D(ink_tex,vec2(clamp(u*0.92+0.04,0.,1.),(v+wob)*0.5+0.5)).g;
    float head=smoothstep(0.42,0.18,length(vec2(v*0.9,(u-0.1)*3.4)));
    d=max(d,head); float flick=texture2D(ink_tex,vec2(u*2.-time*2.4,v*0.5+0.5+seed)).r;
    d*=0.75+0.5*flick*smoothstep(0.1,0.5,u)+0.25*(1.-smoothstep(0.1,0.5,u));
    o=paint(d,0.2+smoothstep(0.85,1.,pr)*0.8,flick,color,head);
  }
  o.a*=opacity; if(o.a<=0.01) discard; gl_FragColor=vec4(o.rgb,o.a);
}`;
const VERT = `varying vec2 vUv; void main(){ vUv=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }`;
const BRUSH = { splash: 0, enso: 1, sigil: 2, wash: 2, glyph: 4, comet: 5, pillar: 5, cut: 7, star: 8 };
const hex = (h) => new THREE.Color(h);
function makeQuad(brush, el, opts = {}) {
  const m = new THREE.ShaderMaterial({
    vertexShader: VERT, fragmentShader: FRAG, transparent: true, depthWrite: false, side: THREE.DoubleSide,
    uniforms: {
      ink_tex: { value: inkTex }, glyph_tex: { value: glyphTex }, brush: { value: BRUSH[brush] },
      color: { value: hex(el[opts.tone || "main"]) }, accent: { value: hex(el.light) }, ink_color: { value: hex(R.palette.ink) },
      ink: { value: opts.ink ?? 0.7 }, opacity: { value: 1 }, progress: { value: 0 }, seed: { value: Math.random() }, glyph: { value: opts.glyph ?? 0 }, time: { value: 0 },
    },
  });
  const q = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), m);
  scene.add(q);
  return q;
}

// ---------- composer (mirror of client/vfx/ink_recipe.gd compose(); every skill in data/vfx/ink_recipes.json) ----------
const PLAN = await fetch("plan_data.json").then((r) => r.json()).catch(() => ({ skills: {}, runes: {} }));
const EL_TH = { neutral: "ไม่มีธาตุ", fire: "ไฟ", frost: "น้ำแข็ง", storm: "สายฟ้า", blight: "พิษ", heal: "ฮีล" };
const RUNE_ORDER = ["shape", "element", "power", "tempo", "affliction", "ward", "trigger"];
const TWIN_OF = { fire: "frost", frost: "storm", storm: "blight", blight: "fire", neutral: "fire", heal: "frost" };
const SKILL_IDS = Object.keys(R.recipes).filter((k) => !k.startsWith("_") && (PLAN.skills || {})[k]);
const PRESETS = { frost_lance: [[], ["fork"], ["fork", "ember_ink"]], hail_well: [[], ["aftershock"], ["aftershock", "blight_ink"]], wide_reap: [[], ["wide_stroke"], ["wide_stroke", "frost_ink"]] };
let skillId = "frost_lance";
let runes = [];
const light = (c) => new THREE.Color(c).lerp(new THREE.Color(0.95, 0.91, 0.82), 0.55);
const dark = (c) => new THREE.Color(c).multiplyScalar(0.32);

function orderRunes(ids) {
  return ids.filter((r) => R.modifiers[r]).sort((a, b) => RUNE_ORDER.indexOf(R.modifiers[a].category) - RUNE_ORDER.indexOf(R.modifiers[b].category)).slice(0, 3);
}
function compose(id, rs) {
  const rec = R.recipes[id], shape = R.shapes[rec.shape];
  const c = { element: rec.element, weight: rec.weight, scale: rec.scale || 1, count: rec.count || 1, fan: rec.fan || 0, hops: rec.hops || 0, back: false,
    markers: [...(rec.markers || [])], extra: [], ring2: null, echo: null, trigger: false, place: shape.place || "zone", pulses: shape.pulses || [1, 0], lines: [] };
  for (const r of orderRunes(rs)) {
    const m = R.modifiers[r]; const bits = [];
    if (m.element) { c.element = m.element; bits.push(`ขอบเป็นธาตุ${EL_TH[m.element]}`); }
    if (m.marker && !c.markers.includes(m.marker)) { c.markers.push(m.marker); bits.push(`ติดสถานะ ${m.marker}`); }
    if (m.scale && m.scale !== 1) { c.scale *= m.scale; bits.push(`ขนาด ×${m.scale}`); }
    if (m.count) { c.count = Math.max(c.count, m.count); c.fan = m.fan || 0; bits.push(`แตก ${m.count} ลูก`); }
    if (m.hops) { c.hops = Math.max(c.hops, m.hops); bits.push(`กระโดดต่อ ${m.hops} ตัว`); }
    if (m.back) { c.back = true; bits.push("บินกลับ"); }
    if (m.add) { c.extra.push(...m.add); bits.push(`+${m.add.length} ลายเส้น`); }
    if (m.ring2) { c.ring2 = m.ring2; bits.push("วงที่สองตามมา"); }
    if (m.echo) { c.echo = m.echo; bits.push(`ซ้ำอีกครั้งหลัง ${m.echo.delay} วิ`); }
    if (m.trigger) { c.trigger = true; bits.push("ตราม่วงบนตัวเมื่อทำงาน"); }
    if (m.weight_up) { const o = ["basic", "skill", "ult", "boss"]; c.weight = o[Math.min(o.indexOf(c.weight) + 1, 3)]; bits.push("หนักขึ้นหนึ่งขั้น"); }
    c.lines.push(`${(PLAN.runes[r] || {}).name || r}: ${bits.join(", ") || "-"}`);
  }
  // The skill keeps its pigment. An element rune only edges the stroke.
  const bodyEl = (c.element !== rec.element && R.elements[rec.element]) ? rec.element : c.element;
  const own = rec.tint && c.element === rec.element;
  const main = own ? rec.tint : R.elements[bodyEl].main;
  const edge = (c.element !== bodyEl && R.elements[c.element]) ? R.elements[c.element].main
    : (own ? "#" + light(main).getHexString() : R.elements[bodyEl].light);
  c.tones = { main, light: edge, dark: own ? "#" + dark(main).getHexString() : R.elements[bodyEl].dark,
    twin: R.elements[TWIN_OF[c.element] || "fire"].main };
  return c;
}
const colorOf = (name, c) => c.tones[name] || R.palette[name] || (R.elements[name] || {}).main || (String(name).startsWith("#") ? name : c.tones.main);

let speed = 1, playing = true, t = 0;
const live = [];
function clearLive() { for (const o of live) { scene.remove(o.mesh); o.mesh.geometry.dispose(); o.mesh.material.dispose(); } live.length = 0; }
function spawn(brush, tone, pos, size, seconds, delay, opts = {}) {
  const mesh = makeQuad(brush, { main: tone, light: opts.accent || ("#" + light(tone).getHexString()) }, opts);
  mesh.position.copy(pos);
  mesh.scale.setScalar(size);
  mesh.visible = false;
  if (opts.opacity !== undefined) mesh.material.uniforms.opacity.value = opts.opacity;
  live.push({ mesh, start: delay, seconds, brush, face: opts.face || "camera" });
  return mesh;
}
const avg = (v) => (Array.isArray(v) ? (v[0] + v[1]) / 2 : v || 0.6);
const V = (x, y, z) => new THREE.Vector3(x, y, z);
function beatStarts(shape, weight) {
  const w = R.weights[weight], hold = 1 + 0.5 * (w.hold || 0); let t0 = 0; const st = {};
  for (const b of ["anticipation", "telegraph", "impact", "payload", "fade"]) { st[b] = t0; t0 += (shape.beats[b] || 0) * (b === "impact" ? hold : 1); }
  return st;
}
// One composed hit (brush layers; the web skips bursts and swing trails) at a feet / chest point.
function hitAt(c, shape, feet, chest, delay, k = 1) {
  const st = beatStarts(shape, c.weight), s = R.weights[c.weight].size * c.scale * k;
  const layers = [...shape.layers, ...c.extra].filter((L) => L.brush && L.beat !== "anticipation");
  const put = (L, extra, opacity) => {
    const at = L.at === "feet" ? feet.clone() : (L.at === "caster" ? hero.position.clone().add(V(0, 1, 0)) : chest.clone());
    if (L.offset) at.add(V(...L.offset));
    const ground = L.billboard === "ground";
    if (ground) at.y = 0.03 + Math.random() * 0.01; else at.z += 0.35;
    const size = (Array.isArray(L.size) ? L.size[1] : avg(L.size)) * s;
    const d = delay + Math.max(0, st[L.beat || "impact"] - st.impact) + (L.after || 0) + extra;
    spawn(L.brush, colorOf(L.color || "main", c), at, size, L.seconds, d, { face: ground ? "ground" : "camera", ink: L.ink, opacity, accent: c.tones.light });
    return { L, at, size, d };
  };
  const placed = layers.map((L) => put(L, 0, L.opacity ?? 1));
  if (c.ring2) {
    const e = placed.find((p) => p.L.brush === "enso" && p.L.billboard === "ground");
    if (e) spawn("enso", colorOf(e.L.color || "main", c), e.at, e.size * c.ring2.scale, e.L.seconds, e.d + c.ring2.delay, { face: "ground", ink: e.L.ink });
  }
  if (c.echo) for (const p of placed) spawn(p.L.brush, colorOf(p.L.color || "main", c), p.at, p.size, p.L.seconds, p.d + c.echo.delay, { face: p.L.billboard === "ground" ? "ground" : "camera", ink: p.L.ink, opacity: c.echo.opacity });
  if (c.trigger) spawn("enso", "#5050b4", hero.position.clone().add(V(0, 1.9, 0.3)), 0.9, 0.36, delay);
}
function mark(c, d, delay) {
  if (!c.markers.length) return;
  const mk = R.markers[c.markers[c.markers.length - 1]];
  spawn("glyph", mk.tint || R.elements[mk.element].main, d.position.clone().add(V(0, 1.7, 0.2)), mk.size * 1.4, 1.2, delay, { glyph: R.glyphs.indexOf(mk.glyph) });
}
function telegraph(c, shape, centre) {
  if (!shape.telegraph || !(shape.beats.telegraph > 0)) return 0;
  spawn(shape.telegraph.brush === "wash" ? "sigil" : (shape.telegraph.brush || "sigil"), colorOf(shape.telegraph.color || "main", c), centre, 3.6 * R.weights[c.weight].size * c.scale, shape.beats.telegraph + 0.1, 0.1, { face: "ground", ink: 0.8 });
  return 0.1 + shape.beats.telegraph;
}
function comet(c, from, to, start) {
  const shape = R.shapes[R.recipes[skillId].shape], s = R.weights[c.weight].size;
  const flight = 0.18 + from.distanceTo(to) / 11;
  const m = spawn("comet", c.tones.main, from, 1, flight, start, { accent: c.tones.light });
  m.userData = { from: from.clone(), to: to.clone(), len: ((shape.flight || {}).length || 1.6) * s, wid: ((shape.flight || {}).width || 0.55) * s };
  return start + flight;
}
let cycle = 2.2;
function castOnce() {
  clearLive();
  const rec = R.recipes[skillId], shape = R.shapes[rec.shape], c = compose(skillId, runes);
  const tgt = dummies[1], home = V(-4.5, 0, 0);
  hero.position.copy(home);
  const chestOf = (d) => V(d.position.x, 0.9, d.position.z);
  const n = dummies.length;
  let end = 0;
  if (c.place === "shot") {
    const origin = V(-4.1, 0.9, 0);
    const first = c.count === 1 ? [1] : [...Array(Math.min(c.count, 5)).keys()].map((i) => i % n);
    for (const i of first) {
      let at = comet(c, origin, chestOf(dummies[i]), 0.1);
      hitAt(c, shape, dummies[i].position.clone(), chestOf(dummies[i]), at); mark(c, dummies[i], at + 0.15);
      let cur = i;
      for (let h = 0; h < c.hops; h++) {
        const nx = (cur + 1) % n;
        at = comet(c, chestOf(dummies[cur]), chestOf(dummies[nx]), at);
        hitAt(c, shape, dummies[nx].position.clone(), chestOf(dummies[nx]), at); mark(c, dummies[nx], at + 0.15); cur = nx;
      }
      if (c.back) at = comet(c, chestOf(dummies[cur]), origin, at);
      end = Math.max(end, at);
    }
  } else if (c.place === "melee" || c.place === "dash") {
    hero.position.set(tgt.position.x - 1.5, 0, 0);
    if (c.place === "dash") {
      const m = spawn("comet", c.tones.main, V(0, 0.5, 0), 1, 0.3, 0.05);
      m.userData = { from: V(tgt.position.x - 4.8, 0.5, 0), to: V(tgt.position.x - 1.2, 0.5, 0), len: 3.2, wid: 0.9 };
    }
    const hit = c.scale > 1.2 ? dummies : [tgt];
    for (const d of hit) { hitAt(c, shape, d.position.clone(), chestOf(d), 0.25); mark(c, d, 0.35); }
    end = 0.6;
  } else if (c.place === "caster" || c.place === "leap") {
    hero.position.set(tgt.position.x - (c.place === "leap" ? 1.0 : 1.3), 0, 0);
    const [k, gap] = c.pulses;
    for (let i = 0; i < k; i++) hitAt(c, shape, hero.position.clone().add(V(c.place === "leap" ? 0.6 : 0, 0, 0)), hero.position.clone().add(V(0, 1, 0)), 0.2 + i * gap);
    for (const d of dummies) mark(c, d, 0.3);
    end = 0.6 + (k - 1) * gap;
  } else if (c.place === "ally") {
    hitAt(c, shape, home.clone(), home.clone().add(V(0, 1.1, 0)), 0.15);
    end = 0.8;
  } else {
    const land = telegraph(c, shape, V(2.9, 0.03, 0)) || 0.1;
    for (const d of dummies) { hitAt(c, shape, d.position.clone(), chestOf(d), land); mark(c, d, land + 0.1); }
    end = land + 0.4;
  }
  cycle = end + 1.4;
  const sk = PLAN.skills[skillId] || { name: skillId };
  const sum = [`สกิล: ${sk.name} (${rec.shape.replace(/_/g, " ")} · ระดับ ${c.weight})`, `ธาตุ: ${EL_TH[c.element]}`, ...c.lines];
  if (c.markers.length) sum.push(`โดนแล้วติดอักษรสถานะ: ${c.markers.join(", ")}`);
  if (!runes.length) sum.push("ไม่ใส่รูน");
  document.getElementById("summary").textContent = sum.join("\n");
  document.querySelector("header h1").textContent = `VFX Preview · ${sk.name}`;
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
function frame() {
  const dt = clock.getDelta() * (playing ? speed : 0);
  loopT += dt; t += dt;
  if (loopT > cycle) { loopT = 0; castOnce(); }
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

// ---------- UI: every skill; any 3 runes the skill can take, grouped by category ----------
const skSel = document.getElementById("skill"), runeBox = document.getElementById("runes"), presetBox = document.getElementById("presets");
const fits = (r, id) => {
  const need = (PLAN.runes[r] || {}).needs_any, sk = PLAN.skills[id] || {}, tags = sk.tags || [];
  return !need || !need.length || need.some((x) => tags.includes(x) || (x === "damaging" && sk.damaging) || (sk.els || []).includes(x));
};
skSel.innerHTML = SKILL_IDS.map((k) => `<option value="${k}">${(PLAN.skills[k] || {}).name || k}</option>`).join("");
function drawRunes() {
  const cats = {};
  for (const r of Object.keys(R.modifiers).filter((k) => !k.startsWith("_") && fits(k, skillId))) (cats[R.modifiers[r].category] ||= []).push(r);
  runeBox.innerHTML = RUNE_ORDER.filter((c) => cats[c]).map((c) => `<div class="cat">${c}</div>` + cats[c].map((r) => `<button data-rune="${r}" class="${runes.includes(r) ? "on" : ""}">${(PLAN.runes[r] || {}).name || r}</button>`).join("")).join("");
  for (const b of runeBox.querySelectorAll("button")) b.onclick = () => {
    const r = b.dataset.rune;
    runes = runes.includes(r) ? runes.filter((x) => x !== r) : [...runes, r].slice(-3);
    drawRunes(); loopT = 0; castOnce();
  };
  const ps = PRESETS[skillId] || [];
  presetBox.innerHTML = ps.map((p, i) => `<button data-p="${i}">${p.length ? p.map((x) => (PLAN.runes[x] || {}).name || x).join(" + ") : "ไม่ใส่รูน"}</button>`).join("") || `<button data-p="-1">ล้างรูน</button>`;
  for (const b of presetBox.querySelectorAll("button")) b.onclick = () => { runes = +b.dataset.p < 0 ? [] : [...ps[+b.dataset.p]]; drawRunes(); loopT = 0; castOnce(); };
}
function pick(id, rs = []) { skillId = id; runes = rs; skSel.value = id; drawRunes(); loopT = 0; castOnce(); }
skSel.onchange = () => pick(skSel.value);
try {
  const q = new URLSearchParams(location.search);
  if (q.get("skill") && R.recipes[q.get("skill")]) skillId = q.get("skill");
  if (q.get("runes")) runes = q.get("runes").split(",").filter((r) => R.modifiers[r]);
} catch (e) { /* (no query) */ }
pick(skillId, runes);
document.getElementById("play").onclick = (e) => { playing = !playing; e.target.textContent = playing ? "⏸ หยุด" : "▶ เล่น"; e.target.classList.toggle("on", playing); };
for (const b of document.querySelectorAll(".spd")) b.onclick = () => {
  document.querySelectorAll(".spd").forEach((x) => x.classList.remove("on")); b.classList.add("on"); speed = +b.dataset.speed;
};
window.__vfx = {
  pick, setSkill: (k) => pick(k, []), setState: (i) => pick(skillId, [...((PRESETS[skillId] || [])[i] || [])]),
  seek: (x) => { loopT = x; }, pause: () => { playing = false; }, skills: SKILL_IDS,
};
