// zorx Game Studio: BUILD PLAN editor, share codes and the "sim this build" panel (below the round tree, js/tree_full.js).
// A plan = card + weapon kit + gear band + Insight + tree nodes (the tree view's per-card allocation) + 4 skills + runes
// per skill + optional squad/scenario. Share code = "zb1." + base64url(minified JSON) (docs/design/skill_system/
// build_plan_format.md; GDScript codec logic/build/build_plan.gd). The checks here only PREVIEW what
// logic/build/sim/sim_content.gd compile_hero() reports; the fight sim is authoritative.
// Data: plan_data.json (python tools/game_studio/plan_data.py). Sim: tools/game_studio/runner.py on 127.0.0.1:8794.
(function () {
  "use strict";
  const S = window.Studio;
  const esc = (s) => S.esc(s);
  const RUNNER = "http://127.0.0.1:8794";
  const LS_KEY = "zorx_studio_build_plans_v1";
  const PREFIX = "zb1.";
  const MAX_CODE = 12000;
  const PIE = ["#b3261e", "#4b3fa8", "#2f7a3e", "#a8740a", "#5b5348", "#c2185b", "#00838f", "#7b5e2a", "#6a1b9a", "#9e9d24"];
  const ATTR_NAME = { weight: "Weight", wit: "Wit", heart: "Heart", flick: "Flick" };
  const ATTR_AXIS = { weight: "might", wit: "arcana", heart: "spirit", flick: "grace" };
  const ROMAN = ["", "I", "II", "III"];
  // all player-facing text in one place (Thai UI, English game terms)
  const T = {
    title: "แผนบิลด์ (Build plan)",
    lead: "ต้นไม้ด้านบน = ส่วน tree ของแผน (โหมดวางแผน) · ด้านล่าง = อาวุธ, เกียร์, สกิล 4 ช่อง, รูน, ทีม · แชร์เป็นโค้ด/ลิงก์ แล้วกดซิม",
    saved: "แผนที่บันทึก (ในเบราว์เซอร์นี้)", name: "ชื่อแผน", newPlan: "+ แผนใหม่", dup: "ทำสำเนา", del: "ลบ", open: "เปิด",
    delAsk: (n) => `ลบแผน "${n}" ?`, fromPreset: "เริ่มจากบิลด์ใน Build Lab", fromPresetPh: "เลือกบิลด์...",
    share: "แชร์", copyCode: "คัดลอกโค้ด", copyLink: "คัดลอกลิงก์", paste: "วางโค้ด", copied: "คัดลอกแล้ว", copyFail: "คัดลอกไม่ได้: เลือกข้อความในช่องแล้วคัดลอกเอง",
    pasteTitle: "วางโค้ดแชร์หรือลิงก์", pastePh: "zb1.… หรือ http://127.0.0.1:8793/#plan=zb1.…", importBtn: "นำเข้าเป็นแผนใหม่", cancel: "ยกเลิก",
    importedAs: (n) => `นำเข้าแล้วเป็น "${n}"`, sharedName: "แผนที่แชร์มา",
    weapon: "อาวุธ (kit)", phase2: "Phase 2", phase2Tip: "อาวุธ Phase 2: ยังเป็นแบบ (ไม่มีโมเดล/ท่า) ซิมใช้แท็ก kit ตามเอกสาร",
    band: "แถบเกียร์ (gear band)", bandZone: (z) => `≈ โซน ${z}`, level: "เลเวลการ์ด", levelTip: "ช่องรูน 1 (L1) / 2 (L10) / 3 (L22) · Tier II L12 · Tier III L28 · Ink 4 + floor(L×0.4). อยู่ในโค้ดแชร์ (level, ค่าเริ่ม 50)",
    insight: "Insight (งบ 73)", scenario: "ฉากที่ตั้งใจ (ไม่บังคับ)", none: "ไม่ระบุ",
    points: "แต้มต้นไม้", attrs: "ค่าแกน", ink: "Ink", inkOver: (n) => `เกิน ${n}`,
    skills: "สกิล 4 ช่อง", addSkill: "+ เลือกสกิล", change: "เปลี่ยน", remove: "เอาออก", emptySlot: "ช่องว่าง",
    addRune: "+ รูน", lockedSocket: (l) => `ปลดที่ L${l}`, tier: "ขั้น", worksAt: (t) => `ทำงานที่ขั้น ${ROMAN[t]}`,
    pickSkill: "เลือกสกิล", pickRune: (s) => `เลือกรูนให้ ${s}`, search: "ค้นหา", showAll: "แสดงที่ใช้ไม่ได้ด้วย",
    usable: "ใช้ได้", attrUnmet: "ค่าแกนยังไม่ถึง (ลานฝึก: ซิมยังให้ใช้ แต่รายงาน)", blocked: "ใช้ไม่ได้",
    squad: "ทีม (คู่หู 2 คน)", squadTip: "ว่าง = คู่หูมาตรฐาน 2 คนของ Build Lab · เลือก preset, บิลด์ใน Build Lab หรือแผนที่บันทึกไว้",
    squadDefault: "มาตรฐาน (Build Lab)", grpPartners: "คู่หู preset", grpBuilds: "บิลด์ Build Lab", grpPlans: "แผนที่บันทึก",
    checks: "ตรวจแผน", checksTag: "preview — the sim is authoritative", allOk: "ไม่พบปัญหา (ตามกฎที่หน้าเว็บรู้)",
    sim: "ซิมบิลด์นี้", simBtn: "▶ ซิมบิลด์นี้", simBoth: "▶ ซิมทั้งสองแผน", compareWith: "เทียบกับแผน", noCompare: "ไม่เทียบ",
    zone: "โซน", kind: "แบบ", seeds: "จำนวนไฟต์ (seeds)", allScen: "ทุกฉาก (นาน)",
    runnerOk: "runner พร้อม", runnerOff: "runner ไม่ได้เปิด", runnerNoCli: "runner เปิดแล้ว แต่ build_lab.gd ยังไม่รับ --plan",
    running: (n) => `กำลังซิม ${n}… (ซิมจริงในเครื่อง อาจใช้เวลาหลายสิบวินาที)`,
    fallbackHead: "ซิมจากหน้าเว็บไม่ได้ตอนนี้ ทำแบบนี้แทน:",
    fallback1: "เปิด runner (ครั้งเดียว ทิ้งหน้าต่างไว้) แล้วกดซิมใหม่:", fallback2: "หรือรันคำสั่งนี้เองที่ root ของ repo:",
    fallback3: "แล้วเปิดผลด้วยปุ่มนี้:", openResults: "เปิด results.json", copyCmd: "คัดลอกคำสั่ง",
    win: "ชนะ", ttk: "เวลาเคลียร์", taken: "ดาเมจที่รับ/ไฟต์", dps: "DPS", deaths: "ตาย", noWin: "ไม่ชนะ",
    pieSkill: "ดาเมจตามสกิล / รูน / โหนด", pieLayer: "ดาเมจตามชั้น", hooks: "ตะขอที่ทำงาน (ต่อไฟต์)", produced: "ผลิต", consumed: "ใช้",
    triggers: "ทริกเกอร์", loop: "ขั้นของวงจร", issues: "ปัญหาที่ซิมรายงาน", noIssues: "ซิมไม่รายงานปัญหา", noData: "ไม่มีข้อมูล",
    edge: "ขอบเกียร์ (edge)", edgePierce: "เจาะ pierce", edgeKeen: "คริ keen", edgeAuto: "auto",
    edgeRule: "ไอเทมแต่ละชิ้นเป็น pierce (PEN/MPEN) หรือ keen (คริ) อย่างใดอย่างหนึ่ง ไม่มีทั้งสองอย่าง ฮีโร่จึงมีขอบเดียว",
    edgeDerived: (e, why) => `auto = ${e} (${why})`, attackAxis: "แกนโจมตี",
    scenRow: "ฉาก", toPlan: "ไปที่แผนบิลด์", toTree: "กลับไปต้นไม้", resultOf: (n) => `ผลซิม: ${n}`,
  };

  // ------------------------------------------------------------ codec (mirror of logic/build/build_plan.gd)
  const b64u = (str) => {
    const bytes = new TextEncoder().encode(str);
    let bin = "";
    bytes.forEach((b) => (bin += String.fromCharCode(b)));
    return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  };
  const unb64u = (s) => {
    s = s.replace(/-/g, "+").replace(/_/g, "/");
    while (s.length % 4) s += "=";
    const bin = atob(s);
    return new TextDecoder("utf-8", { fatal: true }).decode(Uint8Array.from(bin, (c) => c.charCodeAt(0)));
  };
  // canonical v1 object: fixed key order, sorted unique nodes, runes only for chosen skills, empty optionals dropped
  function canon(p) {
    const o = { v: 1, card: String(p.card || ""), weapon_kit: String(p.weapon_kit || ""), gear_band: Math.max(1, Math.min(4, p.gear_band | 0 || 1)) };
    if (p.edge === "pierce" || p.edge === "keen") o.edge = p.edge; // optional, right after gear_band; omitted = derived by the sim
    o.insight = !!p.insight;
    const lv = Math.max(1, Math.min(50, p.level | 0 || 50));
    if (lv !== 50) o.level = lv; // optional, right after insight; omitted at the default 50 so older codes stay identical
    o.nodes = [...new Set((p.nodes || []).map(String))].sort();
    o.skills = (p.skills || []).map(String).slice(0, 4);
    o.runes = {};
    o.skills.forEach((sid) => {
      const l = (p.runes || {})[sid];
      if (l && l.length) o.runes[sid] = l.map((r) => ({ id: String(r.id), tier: Math.max(1, Math.min(3, r.tier | 0 || 1)) }));
    });
    if (p.squad && p.squad.length) o.squad = p.squad.filter(Boolean).map(String).slice(0, 2);
    if (o.squad && !o.squad.length) delete o.squad;
    if (p.scenario) o.scenario = String(p.scenario);
    return o;
  }
  const encode = (p) => PREFIX + b64u(JSON.stringify(canon(p)));
  // accepts a bare code, "#plan=..." or a full link; returns {plan} or {error}
  function decode(text) {
    let s = String(text || "").trim();
    const m = s.match(/plan=([^&\s]+)/);
    if (m) s = decodeURIComponent(m[1]);
    if (!s.startsWith(PREFIX)) return { error: "โค้ดต้องขึ้นต้นด้วย zb1." };
    if (s.length > MAX_CODE) return { error: "โค้ดยาวเกินไป" };
    const body = s.slice(PREFIX.length);
    if (!/^[A-Za-z0-9_-]+={0,2}$/.test(body)) return { error: "มีอักขระที่ไม่ใช่ base64url" };
    let o;
    try { o = JSON.parse(unb64u(body.replace(/=+$/, ""))); } catch (e) { return { error: "ถอดโค้ดไม่ได้ (" + e.message + ")" }; }
    if (!o || typeof o !== "object" || Array.isArray(o)) return { error: "ไม่ใช่ออบเจกต์แผน" };
    if (o.v !== 1) return { error: "เวอร์ชันแผน " + o.v + " (หน้าเว็บนี้รู้จักแค่ v1)" };
    const isStrList = (a) => Array.isArray(a) && a.every((x) => typeof x === "string");
    if (typeof o.card !== "string" || typeof o.weapon_kit !== "string") return { error: "ไม่มี card / weapon_kit" };
    if (!Number.isInteger(o.gear_band) || o.gear_band < 1 || o.gear_band > 4) return { error: "gear_band ต้องเป็น 1-4" };
    if (o.edge != null && o.edge !== "pierce" && o.edge !== "keen") return { error: "edge ต้องเป็น pierce หรือ keen" };
    if (typeof o.insight !== "boolean") return { error: "insight ต้องเป็น true/false" };
    if (o.level != null && (!Number.isInteger(o.level) || o.level < 1 || o.level > 50)) return { error: "level ต้องเป็น 1-50" };
    if (!isStrList(o.nodes) || !isStrList(o.skills) || o.skills.length > 4) return { error: "nodes / skills ไม่ถูกรูปแบบ" };
    if (!o.runes || typeof o.runes !== "object" || Array.isArray(o.runes)) return { error: "runes ต้องเป็นออบเจกต์" };
    for (const [k, l] of Object.entries(o.runes)) {
      if (!Array.isArray(l) || !l.every((r) => r && typeof r.id === "string" && Number.isInteger(r.tier) && r.tier >= 1 && r.tier <= 3)) return { error: "runes." + k + " ไม่ถูกรูปแบบ" };
    }
    if (o.squad != null && !isStrList(o.squad)) return { error: "squad ไม่ถูกรูปแบบ" };
    if (o.scenario != null && typeof o.scenario !== "string") return { error: "scenario ไม่ถูกรูปแบบ" };
    return { plan: canon(o) };
  }
  S.planCodec = { encode, decode, canon };

  // ------------------------------------------------------------ storage
  const loadStore = () => { try { const o = JSON.parse(localStorage.getItem(LS_KEY) || "null"); if (o && Array.isArray(o.plans)) return o; } catch (e) { /* ignore */ } return { plans: [], cur: null }; };
  const saveStore = (st) => { try { localStorage.setItem(LS_KEY, JSON.stringify(st)); } catch (e) { /* private mode: plans live for this visit */ } };
  const uid = () => "p" + Date.now().toString(36) + Math.random().toString(36).slice(2, 6);

  // ------------------------------------------------------------ helpers
  const f0 = (x) => (x == null || x < 0 ? "-" : Math.round(x).toLocaleString());
  const pct = (x) => (x == null ? "-" : Math.round(100 * x) + "%");
  const tierVal = (v, t) => (Array.isArray(v) ? v[Math.max(0, Math.min(v.length - 1, t - 1))] : v);
  function pie(map, title) {
    const items = Object.entries(map || {}).filter(([, v]) => v > 0).sort((a, b) => b[1] - a[1]);
    const total = items.reduce((s, [, v]) => s + v, 0);
    if (!total) return `<div class="pl-pie"><b>${esc(title)}</b><p class="src">${T.noData}</p></div>`;
    const top = items.slice(0, 8);
    const rest = items.slice(8).reduce((s, [, v]) => s + v, 0);
    if (rest > 0) top.push(["อื่นๆ", rest]);
    let a = -Math.PI / 2, svg = `<svg viewBox="-1.05 -1.05 2.1 2.1" width="120" height="120" role="img" aria-label="${esc(title)}">`;
    top.forEach(([k, v], i) => {
      const da = (v / total) * Math.PI * 2;
      svg += da >= Math.PI * 2 - 1e-6 ? `<circle r="1" fill="${PIE[i % PIE.length]}"/>`
        : `<path d="M0,0 L${Math.cos(a)},${Math.sin(a)} A1,1 0 ${da > Math.PI ? 1 : 0} 1 ${Math.cos(a + da)},${Math.sin(a + da)} Z" fill="${PIE[i % PIE.length]}" stroke="#fffaf0" stroke-width=".02"><title>${esc(k)} ${Math.round((100 * v) / total)}%</title></path>`;
      a += da;
    });
    svg += "</svg>";
    return `<div class="pl-pie"><b>${esc(title)}</b><div class="pl-pie-row">${svg}<ul>${top.map(([k, v], i) => `<li><i style="background:${PIE[i % PIE.length]}"></i>${esc(k)} <span>${Math.round((100 * v) / total)}%</span></li>`).join("")}</ul></div></div>`;
  }
  function bySkill(src) {
    const out = {};
    for (const [k, v] of Object.entries(src || {})) {
      let key = k;
      if (k.startsWith("dot:")) key = k.replace(/^dot:(skill:|rune:|tree:)?/, "") + " (DoT)";
      else if (k.startsWith("rune:")) key = "rune " + k.slice(5);
      else if (k.startsWith("tree:")) key = "tree " + k.slice(5);
      out[key] = (out[key] || 0) + v;
    }
    return out;
  }
  function byLayer(src) {
    const out = { skill: 0, rune: 0, tree: 0, basic: 0, DoT: 0 };
    for (const [k, v] of Object.entries(src || {})) {
      if (k === "basic") out.basic += v; else if (k.startsWith("dot:")) out.DoT += v;
      else if (k.startsWith("rune:")) out.rune += v; else if (k.startsWith("tree:")) out.tree += v; else out.skill += v;
    }
    return out;
  }
  async function copyText(txt, btn) {
    let ok = false;
    try { if (navigator.clipboard) { await navigator.clipboard.writeText(txt); ok = true; } } catch (e) { ok = false; }
    if (btn) {
      const old = btn.dataset.label || btn.textContent;
      btn.dataset.label = old;
      btn.textContent = ok ? "✓ " + T.copied : T.copyFail;
      setTimeout(() => { btn.textContent = old; }, 1600);
    }
    return ok;
  }

  // ------------------------------------------------------------ the editor
  S.planEditor = async function (host, api, planArg) {
    host.innerHTML = `<p class="src">กำลังโหลดข้อมูลแผน...</p>`;
    let D;
    try { D = S.planData || (S.planData = await fetch("plan_data.json", { cache: "no-store" }).then((r) => r.json())); } catch (e) {
      host.innerHTML = `<p class="warn">โหลด plan_data.json ไม่ได้: รัน <code>python tools/game_studio/plan_data.py</code></p>`;
      return;
    }
    const c = S.cat;
    const skillRow = Object.fromEntries(c.skills.skills.map((s) => [s.id, s]));
    const runeRow = Object.fromEntries(c.runes.runes.map((r) => [r.id, r]));
    const weaponRow = Object.fromEntries(c.weapons.map((w) => [w.id, w]));
    const cardRow = Object.fromEntries(c.cards.map((x) => [x.id, x]));
    const KITS = Object.keys(D.kits);
    const bandZone = {};
    Object.values(D.scenarios).forEach((s) => (bandZone[s.band + 1] = s.zone));
    const zones = [...new Set(Object.values(D.scenarios).map((s) => s.zone))];
    const store = loadStore();
    const lvOf = (e) => e.plan.level || 50;
    store.plans.forEach((e) => { if (e.level && e.level !== 50 && !e.plan.level) e.plan.level = e.level; delete e.level; e.plan = canon(e.plan); });
    let ui = { compare: "", zone: "", kind: "boss", seeds: 5, showAll: false, results: null, busy: false, status: null };
    const cur = () => store.plans.find((p) => p.id === store.cur);
    const defaultWeapon = (card) => ({ greatsword: "greatsword", magic: "magic", blade: "blade", longbow: "longbow" })[(cardRow[card] || {}).default_weapon] ||
      ((D.presets && Object.values(D.presets).find((b) => b.card === card)) || {}).weapon || "greatsword";
    function newEntry(name, plan, level) {
      const e = { id: uid(), name, updated: Date.now(), plan: canon(Object.assign({}, plan, level && !plan.level ? { level } : {})) };
      store.plans.push(e); store.cur = e.id; saveStore(store);
      return e;
    }
    function treeSnapshot() { return { card: api.card(), nodes: api.nodes(), insight: api.insight() }; }
    function touch() { const e = cur(); if (e) { e.updated = Date.now(); e.plan = canon(e.plan); saveStore(store); } }
    // bring the tree view to the entry's card / nodes / Insight
    function pushToTree(e, showPlan) {
      const r = api.load(e.plan.card, e.plan.nodes, e.plan.insight, showPlan);
      return r.dropped || [];
    }

    // ---------- derived numbers (mirror of sim_content.gd)
    function attrsOf(nodes) {
      const at = {};
      nodes.forEach((id) => { const n = api.node(id); if (n) Object.entries(n.at || {}).forEach(([a, v]) => (at[a] = (at[a] || 0) + v)); });
      return at;
    }
    function flagsOf(nodes) {
      const fl = {}; let ink = 0;
      nodes.forEach((id) => { const n = D.nodes[id]; if (!n) return; ink += n.ink || 0; Object.assign(fl, n.flags || {}); });
      return { flags: fl, treeInk: ink };
    }
    // mirror of logic/build/build_plan.gd edge_of / attack_of
    function edgeOf(p) {
      if (p.edge === "pierce" || p.edge === "keen") return { edge: p.edge, why: "เลือกเอง" };
      const hit = p.nodes.find((id) => D.edge.crit_nodes.includes(id));
      return hit ? { edge: "keen", why: `มีโหนดสายคริ ${(api.node(hit) || {}).n || hit}` } : { edge: "pierce", why: "ไม่มีโหนดสายคริ" };
    }
    function attackOf(p) {
      if (D.edge.focus_kits.includes(p.weapon_kit)) return "magic";
      return p.nodes.some((id) => D.edge.hybrid_nodes.includes(id)) ? "hybrid" : "physical";
    }
    const socketsAt = (lv) => D.rules.sockets_by_level.reduce((n, [l, k]) => (lv >= l ? k : n), 0);
    const tierCapAt = (lv) => (lv >= D.rules.tier_level["3"] ? 3 : lv >= D.rules.tier_level["2"] ? 2 : 1);
    const inkCapAt = (lv) => D.rules.ink_base + Math.floor(lv * D.rules.ink_per_level);
    function runeTier(r, attrs, flags, want) { // sim_content.gd rune_tier
      if (r.legend) return 1;
      const have = (attrs[r.attr] || 0) + (flags.rune_req_less || 0);
      const t = have >= 35 ? 3 : have >= 15 ? 2 : 1;
      return Math.min(t, Math.max(1, want));
    }
    function fits(r, tags, kit) { // sim_content.gd _rune_fits
      if (r.needs_kit && !kit.includes(r.needs_kit)) return { hard: true, why: `ต้องถืออาวุธ ${r.needs_kit}` };
      const any = r.needs_any || [];
      if (any.length && !any.some((t) => tags.includes(t))) return { why: `ต้องมีแท็กอย่างน้อยหนึ่ง: ${any.join(", ")}` };
      for (const t of r.needs_all || []) if (!tags.includes(t)) return { why: `ต้องมีแท็ก ${t}` };
      for (const t of r.needs_none || []) if (tags.includes(t)) return { why: `ใส่บนสกิล ${t} ไม่ได้` };
      return null;
    }
    const stageKey = (rid) => { const r = D.runes[rid]; return r ? D.rules.rune_stage[r.category] * 10 + D.rules.rune_categories.indexOf(r.category) : 99; };
    // one skill with runes -> resolved tags + per-rune fit/tier (compile_skill)
    function compileSkill(sid, kit, list, attrs, flags) {
      const d = D.skills[sid];
      const out = { tags: [], runes: {}, errors: [], warns: [] };
      if (!d) { out.errors.push(`ไม่รู้จักสกิล ${sid}`); return out; }
      const focus = kit.includes("focus");
      let tags = d.tags.slice();
      if (d.requires === "weapon") {
        if (focus) { tags = tags.filter((t) => t !== "attack"); ["spell", "projectile"].forEach((t) => tags.includes(t) || tags.push(t)); }
        else if (kit.includes("bow") && !tags.includes("projectile")) tags.push("projectile");
        else if (kit.includes("melee") && !tags.includes("melee")) tags.push("melee");
      }
      if (d.damaging) tags.push("damaging");
      const conv = {};
      let prism = false;
      const resolve = () => {
        const els = new Set(d.damaging ? d.els : []);
        if (prism) ["fire", "frost", "storm"].forEach((e) => els.add(e));
        Object.entries(conv).forEach(([to, v]) => { if (v > 0) { els.add(to); if (v >= 1) els.delete("neutral"); } });
        tags = tags.filter((t) => !D.rules.types.includes(t));
        D.rules.types.forEach((t) => els.has(t) && tags.push(t));
      };
      resolve();
      const sorted = (list || []).filter((r) => D.runes[r.id]).slice().sort((a, b) => stageKey(a.id) - stageKey(b.id) || (a.id < b.id ? -1 : 1));
      (list || []).filter((r) => !D.runes[r.id]).forEach((r) => out.errors.push(`${d.name}: ไม่รู้จักรูน ${r.id}`));
      const seen = {};
      sorted.forEach((r) => {
        const rd = D.runes[r.id];
        const info = { id: r.id, want: r.tier, tier: runeTier(rd, attrs, flags, r.tier), fit: null };
        out.runes[r.id] = info;
        if (seen[rd.category]) { info.dup = true; out.errors.push(`${d.name}: รูนหมวด ${rd.category} ซ้ำ (หมวดละ 1)`); return; }
        seen[rd.category] = true;
        const f = fits(rd, tags, kit);
        info.fit = f;
        // build_plan_format.md 3: for a plan, a kit or tag misfit is an error and the rune is NOT socketed
        if (f) { out.errors.push(`${d.name}: ${rd.name} ${f.hard ? f.why : "ไม่เข้ากับสกิล (" + f.why + ")"} ซิมไม่ใส่รูนนี้`); return; }
        (rd.add_tags || []).forEach((t) => tags.includes(t) || tags.push(t));
        if (rd.convert && !rd.no_convert) conv[rd.convert] = (conv[rd.convert] || 0) + tierVal(rd.convert_value, info.tier);
        if (r.id === "prism") prism = true;
        resolve();
      });
      out.tags = tags;
      return out;
    }
    function validate(e) {
      const p = e.plan, lv = lvOf(e), items = [];
      const add = (sev, text) => items.push({ sev, text });
      const kit = D.kits[p.weapon_kit] || [];
      const attrs = attrsOf(p.nodes), { flags, treeInk } = flagsOf(p.nodes);
      const eff = Object.assign({}, attrs);
      if (flags.weight_as_heart) eff.heart = Math.max(eff.heart || 0, eff.weight || 0);
      const used = p.nodes.length, budget = p.insight ? D.rules.points_insight : D.rules.points;
      if (!cardRow[p.card]) add("error", `ไม่รู้จักการ์ด ${p.card}`);
      const unknown = p.nodes.filter((id) => !api.node(id));
      if (unknown.length) add("error", `โหนดที่ไม่มีในต้นไม้: ${unknown.slice(0, 6).join(", ")}${unknown.length > 6 ? "…" : ""}`);
      if (used > budget) add("error", `ต้นไม้ใช้ ${used} แต้ม เกินงบ ${budget}`);
      else if (used > D.rules.points) add("warn", `Insight: ใช้ ${used} แต้ม แต่ซิมตรวจต้นไม้ที่ ${D.rules.points} แต้ม (tree.json points_at_cap) อาจถูกปฏิเสธ`);
      if (!D.kits[p.weapon_kit]) add("error", `ไม่รู้จักอาวุธ ${p.weapon_kit}`);
      else if (!D.weapons_now.includes(p.weapon_kit)) add("info", `${(weaponRow[p.weapon_kit] || {}).name || p.weapon_kit}: อาวุธ Phase 2 (แบบเท่านั้น) ซิมใช้แท็ก ${kit.join(", ")}`);
      const wreq = ((D.weapon_req[p.weapon_kit] || {})["band" + p.gear_band]) || {};
      Object.entries(wreq).forEach(([a, v]) => { if ((eff[a] || 0) < v) add("warn", `อาวุธ ${p.weapon_kit} แถบ ${p.gear_band} ต้องมี ${ATTR_NAME[a]} ${v} (มี ${eff[a] || 0}) ลานฝึก: ยังสู้ได้`); });
      const maxSkills = flags.max_skills || D.rules.max_skills;
      if (!p.skills.length) add("warn", "ยังไม่มีสกิล: ฮีโร่จะตีธรรมดาอย่างเดียว");
      if (p.skills.length > maxSkills) add("error", `สกิล ${p.skills.length} ช่อง (สูงสุด ${maxSkills}${flags.max_skills ? " เพราะ Single Stroke" : ""})`);
      const dups = p.skills.filter((s, i) => p.skills.indexOf(s) !== i);
      if (dups.length) add("error", `สกิลซ้ำ: ${dups.join(", ")}`);
      const sockets = socketsAt(lv) + (flags.extra_rune ? 1 : 0), maxR = D.rules.max_runes + (flags.extra_rune ? 1 : 0), tcap = tierCapAt(lv);
      let ink = 0, legends = 0;
      const per = {};
      p.skills.forEach((sid) => {
        const d = D.skills[sid];
        const list = p.runes[sid] || [];
        const cs = compileSkill(sid, kit, list, eff, flags);
        per[sid] = cs;
        cs.errors.forEach((t) => add("error", t));
        cs.warns.forEach((t) => add("warn", t));
        if (!d) return;
        if (!(d.requires === "none" || d.requires === "weapon" || kit.includes(d.requires))) add("error", `${d.name} ต้องถืออาวุธ ${d.requires} (kit ${kit.join(", ")})`);
        Object.entries(d.attr_req || {}).forEach(([a, v]) => { if ((eff[a] || 0) < v) add("warn", `${d.name} ต้องมี ${ATTR_NAME[a]} ${v} (มี ${eff[a] || 0}) ลานฝึก: ซิมยังให้ใช้`); });
        if (list.length > maxR) add("error", `${d.name}: รูน ${list.length} อัน (สูงสุด ${maxR})`);
        else if (list.length > sockets) add("warn", `${d.name}: รูน ${list.length} อัน แต่เลเวล ${lv} มี ${sockets} ช่อง`);
        list.forEach((r) => {
          const rd = D.runes[r.id];
          if (!rd) return;
          ink += rd.ink || 1;
          const info = cs.runes[r.id] || {};
          if (rd.legend) {
            legends++;
            [[rd.attr, D.rules.legend_attr[0]], [rd.attr2, D.rules.legend_attr[1]]].forEach(([a, v]) => { if ((eff[a] || 0) < v) add("warn", `Legend ${rd.name} ต้องมี ${ATTR_NAME[a]} ${v} (มี ${eff[a] || 0})`); });
          } else {
            if (r.tier > tcap) add("warn", `${rd.name} ขั้น ${ROMAN[r.tier]} ปลดที่เลเวล ${D.rules.tier_level[String(r.tier)]} (ตั้งไว้ L${lv})`);
            if (info.tier < r.tier) add("warn", `${rd.name} บน ${d.name} ทำงานที่ขั้น ${ROMAN[info.tier]} (ขอ ${ROMAN[r.tier]}: ${ATTR_NAME[rd.attr]} ${(eff[rd.attr] || 0)}${flags.rune_req_less ? " +" + flags.rune_req_less + " Deep Well" : ""})`);
          }
        });
      });
      const inkCap = inkCapAt(lv) + treeInk;
      if (ink > inkCap) add("warn", `Ink ${ink} เกินเพดาน ${inkCap} (ซิมรายงาน ink > cap)`);
      if (legends > 1) add("warn", `Legend ${legends} อัน: Legend เป็นของหายากต่อทีม (1 อันต่อทีม)`);
      const approx = [];
      p.skills.forEach((sid) => { const d = D.skills[sid]; if (d && d.sim !== "full") approx.push(d.name); (p.runes[sid] || []).forEach((r) => { const rd = D.runes[r.id]; if (rd && rd.sim !== "full") approx.push(rd.name); }); });
      if (approx.length) add("info", `ซิมจำลองแบบประมาณ (approx/pending): ${[...new Set(approx)].join(", ")}`);
      (p.squad || []).forEach((sq) => { if (!squadLabel(sq)) add("warn", `คู่หูที่ไม่รู้จัก: ${sq.slice(0, 24)}`); });
      if (p.scenario && !D.scenarios[p.scenario]) add("warn", `ไม่รู้จักฉาก ${p.scenario}`);
      const ed = edgeOf(p);
      add("info", `เกียร์ขอบ ${ed.edge}${p.edge ? "" : " (auto: " + ed.why + ")"} · แกนโจมตี ${attackOf(p)}`);
      return { items, attrs, eff, flags, ink, inkCap, sockets, maxR, tcap, per, used, budget, kit };
    }
    function squadLabel(sq) {
      if (sq.startsWith(PREFIX)) { const r = decode(sq); return r.plan ? `แผน: ${S.cardName(r.plan.card)} · ${r.plan.weapon_kit} · ${r.plan.skills.length} สกิล` : null; }
      const part = D.partners.find((x) => x.id === sq);
      if (part) return part.name;
      const b = D.presets[sq];
      return b ? `${b.name} (Build Lab)` : null;
    }

    const tools = document.querySelector(".tree-tools");
    if (tools && !tools.querySelector(".pl-jump")) {
      const jb = S.el(`<button type="button" class="pl-jump" title="${T.toPlan}">↓ ${T.toPlan}</button>`);
      jb.addEventListener("click", () => host.scrollIntoView({ block: "start", behavior: "smooth" }));
      tools.insertBefore(jb, tools.querySelector(".tf-zoom"));
    }
    // ---------- initial plan: link > saved current > the tree's state
    let flash = "";
    if (planArg) {
      const r = decode(planArg);
      if (r.plan) {
        const code = encode(r.plan);
        const same = store.plans.find((p) => encode(p.plan) === code);
        const e = same || newEntry(T.sharedName + " " + new Date().toLocaleString(), r.plan, 50);
        store.cur = e.id; saveStore(store);
        const dropped = pushToTree(e, true);
        e.plan.nodes = api.nodes(); touch();
        flash = T.importedAs(e.name) + (dropped.length ? ` · ตัดโหนดที่ต่อไม่ถึง ${dropped.length} จุด` : "");
      } else flash = "โค้ดในลิงก์ใช้ไม่ได้: " + r.error;
      try { history.replaceState(null, "", location.pathname + location.search + "#tree"); } catch (e) { /* ignore */ }
    } else if (cur()) {
      pushToTree(cur(), false);
      cur().plan.nodes = api.nodes(); touch();
    } else {
      const t = treeSnapshot();
      newEntry("แผน 1", { v: 1, card: t.card, weapon_kit: defaultWeapon(t.card), gear_band: 1, insight: t.insight, nodes: t.nodes, skills: [], runes: {} }, 50);
    }
    // the tree drives card / nodes / Insight of the current plan
    let lastSig = "";
    api.onChange(() => {
      const e = cur(); if (!e) return;
      const t = treeSnapshot();
      const sig = t.card + "|" + t.insight + "|" + t.nodes.join(",");
      if (sig === lastSig) return;
      lastSig = sig;
      Object.assign(e.plan, t); touch(); render();
    });

    // ---------- render
    const dlg = document.createElement("dialog");
    dlg.className = "pl-dlg";
    document.body.appendChild(dlg);
    function render() {
      const e = cur();
      if (!e) return;
      const p = e.plan, v = validate(e);
      lastSig = p.card + "|" + p.insight + "|" + p.nodes.join(",");
      const code = encode(p);
      const link = location.origin + location.pathname + "#plan=" + code;
      const cd = cardRow[p.card] || {};
      const attrBars = ["weight", "wit", "heart", "flick"].map((a) => `<span class="pl-attr c-${ATTR_AXIS[a]}"><b>${v.attrs[a] || 0}</b> ${ATTR_NAME[a]}</span>`).join("");
      let h = `<h3>${T.title} <button type="button" class="pl-jump-tree" title="${T.toTree}">↑ ${T.toTree}</button></h3><p class="lead">${T.lead}</p>`;
      if (flash) h += `<p class="note pl-flash" role="status">${esc(flash)}</p>`;
      // saved plans + share
      h += `<div class="pl-top">
        <div class="pl-box pl-saved"><h4>${T.saved}</h4>
          <label class="pl-name">${T.name} <input id="pl-name" value="${esc(e.name)}" maxlength="60"></label>
          <ul class="pl-list">${store.plans.map((x) => `<li class="${x.id === e.id ? "cur" : ""}"><button type="button" class="pl-open" data-id="${x.id}" ${x.id === e.id ? 'aria-current="true"' : ""}><b>${esc(x.name)}</b> <small>${esc(S.cardName(x.plan.card))} · ${esc(x.plan.weapon_kit)} · ${x.plan.skills.length} สกิล</small></button><button type="button" class="pl-dupl" data-id="${x.id}" title="${T.dup}">⧉</button><button type="button" class="pl-del" data-id="${x.id}" title="${T.del}">✕</button></li>`).join("")}</ul>
          <div class="pl-row"><button type="button" id="pl-new">${T.newPlan}</button>
          <label>${T.fromPreset} <select id="pl-preset"><option value="">${T.fromPresetPh}</option>${Object.entries(D.presets).map(([id, b]) => `<option value="${id}">${esc(b.name)} · ${esc(S.cardName(b.card))} · ${esc(b.weapon)}</option>`).join("")}</select></label></div>
        </div>
        <div class="pl-box pl-share"><h4>${T.share}</h4>
          <input id="pl-code" class="pl-code" readonly value="${esc(code)}" aria-label="share code">
          <div class="pl-row"><button type="button" id="pl-copy-code">${T.copyCode}</button><button type="button" id="pl-copy-link">${T.copyLink}</button><button type="button" id="pl-paste">${T.paste}</button></div>
          <p class="src">${code.length} ตัวอักษร · ลิงก์เปิดแผนนี้ในเบราว์เซอร์ไหนก็ได้ที่เปิด studio ไว้ (<code>#plan=…</code>)</p>
        </div>
      </div>`;
      // build settings
      h += `<div class="pl-box pl-set">
        <div class="pl-cardline" style="--cc:var(--${cd.axis || "shared"})"><b>${esc(S.cardName(p.card))}</b> <span class="src">การ์ด = การ์ดที่เลือกบนต้นไม้ด้านบน</span></div>
        <fieldset class="pl-kits"><legend>${T.weapon}</legend>${KITS.map((k) => {
          const w = weaponRow[k] || { name: k, th: "" }, later = !D.weapons_now.includes(k);
          return `<label class="pl-kit${p.weapon_kit === k ? " on" : ""}${later ? " later" : ""}" title="${later ? esc(T.phase2Tip) : ""}"><input type="radio" name="pl-kit" value="${k}"${p.weapon_kit === k ? " checked" : ""}><span>${esc(w.name)}<small>${esc(w.th)} · ${esc((D.kits[k] || []).join(", "))}</small></span>${later ? `<em>${T.phase2}</em>` : ""}</label>`;
        }).join("")}</fieldset>
        <div class="pl-row pl-nums">
          <fieldset class="pl-band"><legend>${T.band}</legend>${[1, 2, 3, 4].map((b) => `<label class="${p.gear_band === b ? "on" : ""}"><input type="radio" name="pl-band" value="${b}"${p.gear_band === b ? " checked" : ""}>${b}</label>`).join("")}<small>${esc(T.bandZone(bandZone[p.gear_band] || "?"))}</small></fieldset>
          <fieldset class="pl-band pl-edge"><legend>${T.edge}</legend>${[["pierce", T.edgePierce], ["keen", T.edgeKeen], ["", T.edgeAuto]].map(([k, lab]) => `<label class="${(p.edge || "") === k ? "on" : ""}"><input type="radio" name="pl-edge" value="${k}"${(p.edge || "") === k ? " checked" : ""}>${esc(lab)}</label>`).join("")}<small>${p.edge ? "" : esc(T.edgeDerived(edgeOf(p).edge, edgeOf(p).why))}</small></fieldset>
          <label title="${esc(T.levelTip)}">${T.level} <select id="pl-level">${Array.from({ length: 50 }, (_, i) => i + 1).map((l) => `<option${l === lvOf(e) ? " selected" : ""}>${l}</option>`).join("")}</select></label>
          <label class="pl-chk"><input type="checkbox" id="pl-insight"${p.insight ? " checked" : ""}> ${T.insight}</label>
          <label>${T.scenario} <select id="pl-scen"><option value="">${T.none}</option>${Object.keys(D.scenarios).map((s) => `<option${p.scenario === s ? " selected" : ""}>${s}</option>`).join("")}</select></label>
        </div>
        <p class="src pl-edge-rule">${T.edgeRule} · ${T.attackAxis}: <b>${attackOf(p)}</b> (อาวุธ focus = magic, โหนดไฮบริด = hybrid)</p>
        <div class="pl-meters">
          <div><span>${T.points}</span><b class="${v.used > v.budget ? "over" : ""}">${v.used}/${v.budget}</b><span class="tf-bar"><i style="width:${Math.min(100, (100 * v.used) / v.budget)}%"></i></span></div>
          <div><span>${T.ink}</span><b class="${v.ink > v.inkCap ? "over" : ""}">${v.ink}/${v.inkCap}</b><span class="tf-bar pl-ink${v.ink > v.inkCap ? " over" : ""}"><i style="width:${Math.min(100, (100 * v.ink) / Math.max(1, v.inkCap))}%"></i></span>${v.ink > v.inkCap ? `<span class="tf-warn">${T.inkOver(v.ink - v.inkCap)}</span>` : ""}</div>
          <div class="pl-attrs"><span>${T.attrs}</span>${attrBars}</div>
        </div>
      </div>`;
      // skills
      h += `<div class="pl-box"><h4>${T.skills} <small class="src">ช่องรูน ${v.sockets} · ขั้นสูงสุด ${ROMAN[v.tcap]} (L${lvOf(e)})</small></h4><div class="pl-skills">`;
      const maxSkills = v.flags.max_skills || D.rules.max_skills;
      for (let i = 0; i < 4; i++) {
        const sid = p.skills[i];
        if (i >= maxSkills && !sid) { h += `<div class="pl-slot locked"><p class="src">Single Stroke: 3 สกิล</p></div>`; continue; }
        if (!sid) { h += `<div class="pl-slot empty"><button type="button" class="pl-add-skill" data-i="${i}">${T.addSkill}</button><span class="src">${T.emptySlot} ${i + 1}</span></div>`; continue; }
        const d = D.skills[sid] || { name: sid, tags: [], requires: "?" }, row = skillRow[sid] || {};
        const cs = v.per[sid] || { tags: [], runes: {} };
        const list = p.runes[sid] || [];
        const bad = !(d.requires === "none" || d.requires === "weapon" || v.kit.includes(d.requires));
        const attrBad = Object.entries(d.attr_req || {}).filter(([a, n]) => (v.eff[a] || 0) < n);
        h += `<div class="pl-slot${bad ? " bad" : ""}"><div class="pl-sk-head">${S.iconImg(row.icon, 48, d.name, true)}<div><b>${esc(d.name)}</b><small>${esc(sid)} · ต้องถือ ${esc(d.requires)} · cd ${d.cd ?? "?"} s</small>
          ${bad ? `<span class="tf-warn">อาวุธไม่ตรง</span>` : ""}${attrBad.map(([a, n]) => `<span class="tf-warn">${ATTR_NAME[a]} ${n}</span>`).join("")}</div>
          <span class="pl-sk-btns"><button type="button" class="pl-add-skill" data-i="${i}" title="${T.change}">⇄</button><button type="button" class="pl-rm-skill" data-i="${i}" title="${T.remove}">✕</button></span></div>
          <p class="pl-tags">${cs.tags.map((t) => `<span class="tag">${esc(t)}</span>`).join("")}</p><div class="pl-sockets">`;
        const nSock = Math.max(v.sockets, list.length);
        for (let k = 0; k < Math.max(3 + (v.flags.extra_rune ? 1 : 0), list.length); k++) {
          const r = list[k];
          if (r) {
            const rd = D.runes[r.id] || { name: r.id, category: "?", ink: 1 }, info = cs.runes[r.id] || {};
            const misfit = info.fit || info.dup;
            const tierBtns = rd.legend ? `<span class="src">Legend · ${ATTR_NAME[rd.attr]} ${D.rules.legend_attr[0]} + ${ATTR_NAME[rd.attr2]} ${D.rules.legend_attr[1]}</span>`
              : [1, 2, 3].map((t) => {
                const need = t === 1 ? 0 : D.rules.tier_attr[String(t)], have = (v.eff[rd.attr] || 0) + (v.flags.rune_req_less || 0);
                const ok = have >= need && t <= v.tcap;
                return `<button type="button" class="pl-tier${r.tier === t ? " on" : ""}${ok ? "" : " no"}" data-s="${sid}" data-k="${k}" data-t="${t}" aria-pressed="${r.tier === t}" title="${t === 1 ? "ไม่มีเงื่อนไข" : `${need} ${ATTR_NAME[rd.attr]} (มี ${have}) · L${D.rules.tier_level[String(t)]}`}">${ROMAN[t]}</button>`;
              }).join("");
            h += `<div class="pl-rune${misfit ? " bad" : ""}${k >= v.sockets ? " over" : ""}">${S.iconImg((runeRow[r.id] || {}).icon, 48, rd.name, true)}<div><b>${esc(rd.name)}</b><small>${esc(rd.category)} · ${rd.ink} Ink · ${ATTR_NAME[rd.attr] || ""}</small>
              <span class="pl-tiers" role="group" aria-label="${T.tier}">${tierBtns}</span>${!rd.legend && info.tier < r.tier ? `<span class="tf-warn">${T.worksAt(info.tier)}</span>` : ""}${misfit ? `<span class="tf-warn">${esc(info.dup ? "หมวดซ้ำ" : info.fit.why)}</span>` : ""}</div>
              <button type="button" class="pl-rm-rune" data-s="${sid}" data-k="${k}" title="${T.remove}">✕</button></div>`;
          } else if (k < nSock) {
            h += `<button type="button" class="pl-add-rune" data-s="${sid}">${T.addRune}</button>`;
          } else {
            const unlock = D.rules.sockets_by_level.find(([, n]) => n === k + 1);
            h += `<span class="pl-sock-locked">${unlock ? T.lockedSocket(unlock[0]) : "—"}</span>`;
          }
        }
        h += `</div></div>`;
      }
      h += `</div></div>`;
      // squad + checks
      const sq = p.squad || [];
      const optList = (val) => `<option value="">${T.squadDefault}</option><optgroup label="${T.grpPartners}">${D.partners.map((x) => `<option value="${x.id}"${val === x.id ? " selected" : ""}>${esc(x.name)}</option>`).join("")}</optgroup>
        <optgroup label="${T.grpBuilds}">${Object.entries(D.presets).map(([id, b]) => `<option value="${id}"${val === id ? " selected" : ""}>${esc(b.name)}</option>`).join("")}</optgroup>
        <optgroup label="${T.grpPlans}">${store.plans.filter((x) => x.id !== e.id).map((x) => { const cc = encode(Object.assign({}, x.plan, { squad: [] })); return `<option value="${esc(cc)}"${val === cc ? " selected" : ""}>${esc(x.name)}</option>`; }).join("")}</optgroup>
        ${val && !squadLabelInList(val, e) ? `<option value="${esc(val)}" selected>${esc(squadLabel(val) || val.slice(0, 20))}</option>` : ""}`;
      h += `<div class="pl-two"><div class="pl-box"><h4>${T.squad}</h4><p class="src">${T.squadTip}</p>
          ${[0, 1].map((i) => `<label class="pl-sq">คู่หู ${i + 1} <select class="pl-squad" data-i="${i}">${optList(sq[i] || "")}</select></label>`).join("")}</div>
        <div class="pl-box pl-checks"><h4>${T.checks} <span class="st st-design">${T.checksTag}</span></h4>
          ${v.items.length ? `<ul>${v.items.map((it) => `<li class="sev-${it.sev}"><span class="pl-sev">${it.sev === "error" ? "✕ ผิด" : it.sev === "warn" ? "! เตือน" : "i"}</span> ${esc(it.text)}</li>`).join("")}</ul>` : `<p>✓ ${T.allOk}</p>`}
        </div></div>`;
      // sim
      const zone = ui.zone || (D.scenarios[p.scenario] || {}).zone || bandZone[p.gear_band] || "orc";
      const kind = ui.zone ? ui.kind : ((D.scenarios[p.scenario] || {}).kind || ui.kind);
      const st = ui.status;
      h += `<div class="pl-box pl-sim"><h4>${T.sim} <span class="pl-runner ${st && st.ok ? (st.plan_cli ? "ok" : "half") : "off"}">${st && st.ok ? (st.plan_cli ? T.runnerOk : T.runnerNoCli) : T.runnerOff}</span></h4>
        <div class="pl-row">
          <label>${T.zone} <select id="pl-zone">${zones.map((z) => `<option${z === zone ? " selected" : ""}>${z}</option>`).join("")}<option value="*"${zone === "*" ? " selected" : ""}>${T.allScen}</option></select></label>
          <label>${T.kind} <select id="pl-kind"${zone === "*" ? " disabled" : ""}>${["boss", "wave"].map((k) => `<option${k === kind ? " selected" : ""}>${k}</option>`).join("")}</select></label>
          <label>${T.seeds} <select id="pl-seeds">${[1, 3, 5, 10, 20].map((n) => `<option${n === ui.seeds ? " selected" : ""}>${n}</option>`).join("")}</select></label>
          <label>${T.compareWith} <select id="pl-compare"><option value="">${T.noCompare}</option>${store.plans.filter((x) => x.id !== e.id).map((x) => `<option value="${x.id}"${ui.compare === x.id ? " selected" : ""}>${esc(x.name)}</option>`).join("")}</select></label>
          <button type="button" id="pl-sim" class="pl-primary"${ui.busy ? " disabled" : ""}>${ui.compare ? T.simBoth : T.simBtn}</button>
        </div>
        <div id="pl-simout" aria-live="polite"></div></div>`;
      host.innerHTML = h;
      wire(e, v, { zone, kind });
      drawResults();
    }
    function squadLabelInList(val, e) {
      return D.partners.some((x) => x.id === val) || !!D.presets[val] || store.plans.some((x) => x.id !== e.id && encode(Object.assign({}, x.plan, { squad: [] })) === val);
    }

    // ---------- pickers
    function openPicker(title, rowsHtml, onPick, withSearch) {
      dlg.innerHTML = `<form method="dialog" class="pl-dlg-in"><div class="pl-dlg-head"><b>${esc(title)}</b><button value="x" aria-label="${T.cancel}">✕</button></div>
        ${withSearch ? `<div class="pl-row"><input type="search" class="pl-q" placeholder="${T.search}" aria-label="${T.search}"><label class="pl-chk"><input type="checkbox" class="pl-all"${ui.showAll ? " checked" : ""}> ${T.showAll}</label></div>` : ""}
        <div class="pl-dlg-list">${rowsHtml()}</div></form>`;
      const list = dlg.querySelector(".pl-dlg-list"), q = dlg.querySelector(".pl-q");
      const bind = () => list.querySelectorAll("[data-pick]").forEach((b) => b.addEventListener("click", (ev) => { ev.preventDefault(); dlg.close(); onPick(b.dataset.pick); }));
      const filter = () => { const t = (q ? q.value : "").trim().toLowerCase(); list.querySelectorAll("[data-q]").forEach((x) => (x.hidden = !!t && !x.dataset.q.includes(t))); };
      bind();
      if (q) q.addEventListener("input", filter);
      const all = dlg.querySelector(".pl-all");
      if (all) all.addEventListener("change", () => { ui.showAll = all.checked; list.innerHTML = rowsHtml(); bind(); filter(); });
      if (dlg.showModal) dlg.showModal(); else dlg.setAttribute("open", "");
      if (q) q.focus();
    }
    function pickSkill(e, v, idx) {
      const p = e.plan;
      const rows = () => {
        const groups = { ok: [], attr: [], no: [] };
        Object.entries(D.skills).forEach(([sid, d]) => {
          if (p.skills.includes(sid) && p.skills[idx] !== sid) return;
          const weaponOk = d.requires === "none" || d.requires === "weapon" || v.kit.includes(d.requires);
          const attrMiss = Object.entries(d.attr_req || {}).filter(([a, n]) => (v.eff[a] || 0) < n);
          const g = !weaponOk ? "no" : attrMiss.length ? "attr" : "ok";
          const why = !weaponOk ? `ต้องถือ ${d.requires} (ถืออยู่: ${v.kit.join(", ")})` : attrMiss.map(([a, n]) => `ต้องมี ${ATTR_NAME[a]} ${n} (มี ${v.eff[a] || 0})`).join(", ");
          const row = skillRow[sid] || {};
          groups[g].push(`<button type="button" class="pl-opt${g !== "ok" ? " dim" : ""}" ${g === "no" ? "disabled" : `data-pick="${sid}"`} data-q="${esc((d.name + " " + sid + " " + d.tags.join(" ")).toLowerCase())}">${S.iconImg(row.icon, 48, d.name)}<span><b>${esc(d.name)}</b> <small>${esc(d.requires)} · cd ${d.cd} · ${esc(d.tags.join(", "))}</small>${why ? `<em>${esc(why)}</em>` : ""}</span></button>`);
        });
        return `<h5>${T.usable} (${groups.ok.length})</h5>${groups.ok.join("")}<h5>${T.attrUnmet} (${groups.attr.length})</h5>${groups.attr.join("")}${ui.showAll ? `<h5>${T.blocked} (${groups.no.length})</h5>${groups.no.join("")}` : ""}`;
      };
      openPicker(T.pickSkill, rows, (sid) => {
        const old = p.skills[idx];
        if (old && old !== sid) delete p.runes[old];
        if (idx < p.skills.length) p.skills[idx] = sid; else p.skills.push(sid);
        touch(); render();
      }, true);
    }
    function pickRune(e, v, sid) {
      const p = e.plan, list = p.runes[sid] || [], d = D.skills[sid];
      const legendElsewhere = p.skills.some((s) => (p.runes[s] || []).some((r) => (D.runes[r.id] || {}).legend));
      const rows = () => {
        const ok = [], no = [];
        Object.entries(D.runes).forEach(([rid, rd]) => {
          if (list.some((r) => r.id === rid)) return;
          let why = "";
          if (list.some((r) => (D.runes[r.id] || {}).category === rd.category)) why = `มีรูนหมวด ${rd.category} แล้ว (หมวดละ 1)`;
          else if (rd.legend && legendElsewhere) why = "มี Legend แล้ว (1 อันต่อทีม)";
          else {
            const cs = compileSkill(sid, v.kit, list.concat([{ id: rid, tier: 1 }]), v.eff, v.flags);
            const info = cs.runes[rid];
            if (info && info.fit) why = info.fit.why;
          }
          const row = runeRow[rid] || {};
          const html = `<button type="button" class="pl-opt${why ? " dim" : ""}" ${why ? "disabled" : `data-pick="${rid}"`} data-q="${esc((rd.name + " " + rid + " " + rd.category).toLowerCase())}">${S.iconImg(row.icon, 48, rd.name)}<span><b>${esc(rd.name)}</b> <small>${esc(rd.category)} · ${rd.ink} Ink · ${ATTR_NAME[rd.attr] || ""}${rd.legend ? " · Legend" : ""} · ${esc(row.effect || "")}</small>${why ? `<em>${esc(why)}</em>` : ""}</span></button>`;
          (why ? no : ok).push(html);
        });
        return `<h5>${T.usable} (${ok.length})</h5>${ok.join("")}${ui.showAll ? `<h5>${T.blocked} (${no.length})</h5>${no.join("")}` : `<p class="src">ซ่อน ${no.length} รูนที่ใส่สกิลนี้ไม่ได้</p>`}`;
      };
      openPicker(T.pickRune(d ? d.name : sid), rows, (rid) => {
        const rd = D.runes[rid];
        // default tier: the highest the hero meets and the level allows
        const t = rd.legend ? 1 : Math.min(v.tcap, runeTier(rd, v.eff, v.flags, 3));
        (p.runes[sid] = p.runes[sid] || []).push({ id: rid, tier: t });
        touch(); render();
      }, true);
    }
    function pastePicker() {
      dlg.innerHTML = `<form method="dialog" class="pl-dlg-in"><div class="pl-dlg-head"><b>${T.pasteTitle}</b><button value="x" aria-label="${T.cancel}">✕</button></div>
        <textarea class="pl-paste" rows="4" placeholder="${esc(T.pastePh)}"></textarea><p class="pl-paste-err warn" hidden></p>
        <div class="pl-row"><button type="button" class="pl-primary pl-do-import">${T.importBtn}</button><button value="x">${T.cancel}</button></div></form>`;
      const ta = dlg.querySelector("textarea"), err = dlg.querySelector(".pl-paste-err");
      dlg.querySelector(".pl-do-import").addEventListener("click", () => {
        const r = decode(ta.value);
        if (!r.plan) { err.hidden = false; err.textContent = r.error; return; }
        dlg.close();
        importPlan(r.plan);
      });
      if (dlg.showModal) dlg.showModal(); else dlg.setAttribute("open", "");
      ta.focus();
    }
    function importPlan(plan, name) {
      const e = newEntry(name || T.sharedName + " " + (store.plans.length + 1), plan, 50);
      const dropped = pushToTree(e, true);
      e.plan.nodes = api.nodes(); touch();
      flash = T.importedAs(e.name) + (dropped.length ? ` · ตัดโหนดที่ต่อไม่ถึง ${dropped.length} จุด` : "");
      ui.results = null;
      render();
    }

    // ---------- events
    function wire(e, v, simSel) {
      const p = e.plan, $ = (s) => host.querySelector(s), $$ = (s) => host.querySelectorAll(s);
      $(".pl-jump-tree").addEventListener("click", () => document.querySelector(".tree-full").scrollIntoView({ block: "start", behavior: "smooth" }));
      $("#pl-name").addEventListener("change", (ev) => { e.name = ev.target.value.trim() || e.name; touch(); render(); });
      $$(".pl-open").forEach((b) => b.addEventListener("click", () => {
        if (b.dataset.id === store.cur) return;
        store.cur = b.dataset.id; saveStore(store); flash = ""; ui.results = null;
        const ce = cur(); pushToTree(ce, true); ce.plan.nodes = api.nodes(); touch(); render();
      }));
      $$(".pl-dupl").forEach((b) => b.addEventListener("click", () => {
        const src = store.plans.find((x) => x.id === b.dataset.id);
        const ne = newEntry(src.name + " (สำเนา)", JSON.parse(JSON.stringify(src.plan)));
        pushToTree(ne, true); flash = ""; render();
      }));
      $$(".pl-del").forEach((b) => b.addEventListener("click", () => {
        const x = store.plans.find((y) => y.id === b.dataset.id);
        if (!confirm(T.delAsk(x.name))) return;
        store.plans = store.plans.filter((y) => y.id !== x.id);
        if (!store.plans.length) { const t = treeSnapshot(); newEntry("แผน 1", { v: 1, card: t.card, weapon_kit: defaultWeapon(t.card), gear_band: 1, insight: t.insight, nodes: t.nodes, skills: [], runes: {} }, 50); }
        if (!cur()) store.cur = store.plans[0].id;
        if (ui.compare === x.id) ui.compare = "";
        saveStore(store); pushToTree(cur(), true); render();
      }));
      $("#pl-new").addEventListener("click", () => {
        const t = treeSnapshot();
        newEntry("แผน " + (store.plans.length + 1), { v: 1, card: t.card, weapon_kit: defaultWeapon(t.card), gear_band: 1, insight: false, nodes: [], skills: [], runes: {} }, 50);
        pushToTree(cur(), true); flash = ""; ui.results = null; render();
      });
      $("#pl-preset").addEventListener("change", (ev) => {
        const b = D.presets[ev.target.value];
        if (!b) return;
        const runes = {};
        b.skills.forEach((s) => { if (s.runes.length) runes[s.id] = s.runes.map((r) => ({ id: r.id, tier: r.tier || 3 })); });
        const band = b.scenario && D.scenarios[b.scenario] ? D.scenarios[b.scenario].band + 1 : 1;
        const edge = String(b.gear).startsWith("keen") ? "keen" : b.gear === "pierce" ? "pierce" : undefined;
        importPlan({ v: 1, card: b.card, weapon_kit: b.weapon, gear_band: band, edge, insight: false, nodes: b.tree, skills: b.skills.map((s) => s.id), runes, scenario: b.scenario || undefined }, b.name);
      });
      $("#pl-copy-code").addEventListener("click", (ev) => { const code = encode(p); $("#pl-code").select(); copyText(code, ev.currentTarget); });
      $("#pl-copy-link").addEventListener("click", (ev) => copyText(location.origin + location.pathname + "#plan=" + encode(p), ev.currentTarget));
      $("#pl-paste").addEventListener("click", pastePicker);
      $("#pl-code").addEventListener("focus", (ev) => ev.target.select());
      $$("input[name=pl-kit]").forEach((r) => r.addEventListener("change", () => { p.weapon_kit = r.value; touch(); render(); }));
      $$("input[name=pl-edge]").forEach((r) => r.addEventListener("change", () => { p.edge = r.value || undefined; touch(); render(); }));
      $$("input[name=pl-band]").forEach((r) => r.addEventListener("change", () => { p.gear_band = +r.value; ui.zone = ""; touch(); render(); }));
      $("#pl-level").addEventListener("change", (ev) => { p.level = +ev.target.value; touch(); render(); });
      $("#pl-insight").addEventListener("change", (ev) => { p.insight = ev.target.checked; touch(); api.setInsight(p.insight); render(); });
      $("#pl-scen").addEventListener("change", (ev) => { p.scenario = ev.target.value || undefined; ui.zone = ""; touch(); render(); });
      $$(".pl-add-skill").forEach((b) => b.addEventListener("click", () => pickSkill(e, v, +b.dataset.i)));
      $$(".pl-rm-skill").forEach((b) => b.addEventListener("click", () => { const sid = p.skills[+b.dataset.i]; p.skills.splice(+b.dataset.i, 1); delete p.runes[sid]; touch(); render(); }));
      $$(".pl-add-rune").forEach((b) => b.addEventListener("click", () => pickRune(e, v, b.dataset.s)));
      $$(".pl-rm-rune").forEach((b) => b.addEventListener("click", () => { const l = p.runes[b.dataset.s]; l.splice(+b.dataset.k, 1); if (!l.length) delete p.runes[b.dataset.s]; touch(); render(); }));
      $$(".pl-tier").forEach((b) => b.addEventListener("click", () => { p.runes[b.dataset.s][+b.dataset.k].tier = +b.dataset.t; touch(); render(); }));
      $$(".pl-squad").forEach((s) => s.addEventListener("change", () => {
        const sq = (p.squad || []).slice(); sq[+s.dataset.i] = s.value; p.squad = sq.filter(Boolean); touch(); render();
      }));
      $("#pl-zone").addEventListener("change", (ev) => { ui.zone = ev.target.value; ui.kind = $("#pl-kind").value; render(); });
      $("#pl-kind").addEventListener("change", (ev) => { ui.zone = $("#pl-zone").value; ui.kind = ev.target.value; render(); });
      $("#pl-seeds").addEventListener("change", (ev) => { ui.seeds = +ev.target.value; });
      $("#pl-compare").addEventListener("change", (ev) => { ui.compare = ev.target.value; render(); });
      $("#pl-sim").addEventListener("click", () => simulate(e, simSel));
    }

    // ---------- sim
    async function health() {
      try {
        const ac = new AbortController(), t = setTimeout(() => ac.abort(), 1500);
        const r = await fetch(RUNNER + "/health", { signal: ac.signal, cache: "no-store" });
        clearTimeout(t);
        return await r.json();
      } catch (e) { return null; }
    }
    const simArgs = (sel) => sel.zone === "*" ? { seeds: ui.seeds } : { zone: sel.zone, kind: sel.kind, seeds: ui.seeds };
    const cmdOf = (code, sel) => `godot --headless --path . --script res://tools/balance/build_lab.gd -- --plan=${code}${sel.zone === "*" ? "" : ` --zone=${sel.zone} --kind=${sel.kind}`} --seeds=${ui.seeds} --out=build/build_lab/plan`;
    async function simulate(e, sel) {
      const runs = [e].concat(ui.compare ? [store.plans.find((x) => x.id === ui.compare)].filter(Boolean) : []);
      ui.status = await health();
      if (!ui.status || !ui.status.ok || !ui.status.plan_cli) { ui.results = { fallback: true, runs: runs.map((x) => ({ name: x.name, code: encode(x.plan), cmd: cmdOf(encode(x.plan), sel) })) }; render(); return; }
      ui.busy = true;
      ui.results = { runs: runs.map((x) => ({ name: x.name, code: encode(x.plan), pending: true })) };
      render();
      for (const r of ui.results.runs) {
        r.running = true; drawResults();
        try {
          const res = await fetch(RUNNER + "/sim", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(Object.assign({ code: r.code }, simArgs(sel))) });
          const j = await res.json().catch(() => ({ error: "runner ตอบไม่ใช่ JSON" }));
          if (!res.ok || j.error) r.error = (j.error || "HTTP " + res.status) + (j.stderr_tail ? "\n" + j.stderr_tail : "");
          else r.result = j.result;
        } catch (err) { r.error = "ติดต่อ runner ไม่ได้: " + err.message; }
        r.pending = false; r.running = false; drawResults();
      }
      ui.busy = false;
      const b = host.querySelector("#pl-sim"); if (b) b.disabled = false;
    }
    // the CLI writes the build_lab.gd report: {rows: [...per scenario], unmet, errors?...}; read it leniently
    function rowsOf(res) {
      if (!res) return [];
      if (Array.isArray(res.rows)) { // a full lab report may hold several builds: keep the plan's (or the first) build
        const id = (res.rows.find((r) => /^plan/.test(r.id || "")) || res.rows[0] || {}).id;
        return res.rows.filter((r) => r.id === id);
      }
      if (res.row) return [res.row];
      if (res.dps != null) return [res];
      return [];
    }
    function issuesOf(res, rows) {
      const out = [];
      const take = (x) => { if (!x) return; if (typeof x === "string") out.push(x); else if (Array.isArray(x)) x.forEach(take); else if (typeof x === "object") Object.values(x).forEach(take); };
      if (res) ["issues", "validation", "errors", "compile_errors", "unmet"].forEach((k) => take(res[k]));
      rows.forEach((r) => take(r.unmet));
      return [...new Set(out)];
    }
    function resultHtml(run) {
      if (run.pending || run.running) return `<p class="src">${run.running ? T.running(esc(run.name)) : "รอคิว…"}</p>`;
      if (run.error) return `<p class="warn"><b>ซิมไม่สำเร็จ</b></p><pre class="lab-cmd">${esc(run.error)}</pre>`;
      const rows = rowsOf(run.result);
      const issues = issuesOf(run.result, rows);
      if (!rows.length) return `<p class="warn">ผลไม่มีแถว (rows)</p><details><summary>JSON</summary><pre class="lab-cmd">${esc(JSON.stringify(run.result).slice(0, 4000))}</pre></details>`;
      const pick = rows.find((r) => r.scenario === run.scen) || rows[0];
      let h = rows.length > 1 ? `<div class="tablewrap"><table class="pl-scen-t"><thead><tr><th>${T.scenRow}</th><th class="num">${T.win}</th><th class="num">${T.ttk}</th><th class="num">${T.taken}</th><th class="num">${T.dps}</th></tr></thead><tbody>${rows.map((r) => `<tr class="${r === pick ? "cur" : ""}" data-scen="${esc(r.scenario)}"><td>${esc(r.scenario)}</td><td class="num">${pct(r.win_rate)}</td><td class="num">${r.ttk > 0 ? (+r.ttk).toFixed(1) + " s" : T.noWin}</td><td class="num">${f0(r.taken)}</td><td class="num">${f0(r.dps)}</td></tr>`).join("")}</tbody></table></div>` : "";
      h += `<p class="src">${T.scenRow} <b>${esc(pick.scenario || "?")}</b> · ${pick.seeds || "?"} ไฟต์</p>
        <div class="pl-kpi"><div><b>${pct(pick.win_rate)}</b>${T.win}</div><div><b>${pick.ttk > 0 ? (+pick.ttk).toFixed(1) + " s" : T.noWin}</b>${T.ttk}</div>
        <div><b>${f0(pick.taken)}</b>${T.taken} · ${T.deaths} ${pick.deaths ?? "-"}/${pick.seeds ?? "-"}</div><div><b>${f0(pick.dps)}</b>${T.dps}${pick.share != null ? ` · ${pct(pick.share)} ของทีม` : ""}</div></div>
        <div class="pl-pies">${pie(bySkill(pick.by_source), T.pieSkill)}${pie(byLayer(pick.by_source), T.pieLayer)}</div>`;
      const hooks = [...new Set([...Object.keys(pick.produced || {}), ...Object.keys(pick.consumed || {})])].sort((a, b) => ((pick.produced || {})[b] || 0) - ((pick.produced || {})[a] || 0));
      if (hooks.length) h += `<h5>${T.hooks}</h5><p class="pl-hooks">${hooks.slice(0, 18).map((k) => `<span class="pl-hk">${S.hookChip(k)} <small>${T.produced} ${f0((pick.produced || {})[k])} · ${T.consumed} ${f0((pick.consumed || {})[k])}</small></span>`).join("")}</p>`;
      const tr = Object.entries(pick.triggers || {});
      if (tr.length) h += `<h5>${T.triggers}</h5><p>${tr.map(([k, n]) => `<span class="tag">${esc(k)} × ${(+n).toFixed(1)}</span>`).join(" ")}</p>`;
      const ls = Object.entries(pick.loop_steps || {});
      if (ls.length) h += `<h5>${T.loop}${pick.loop_rate != null ? ` · ปิดวง ${pct(pick.loop_rate)}` : ""}</h5><p>${ls.map(([k, n]) => `<span class="tag ${n > 0 ? "" : "pl-no"}">${esc(k)} ${(+n).toFixed(1)}</span>`).join(" ")}</p>`;
      h += `<h5>${T.issues}</h5>${issues.length ? `<ul class="pl-issues">${issues.map((x) => `<li>${esc(x)}</li>`).join("")}</ul>` : `<p class="src">${T.noIssues}</p>`}`;
      return h;
    }
    function drawResults() {
      const out = host.querySelector("#pl-simout");
      if (!out) return;
      const R = ui.results;
      if (!R) { out.innerHTML = ""; return; }
      if (R.fallback) {
        const st = ui.status;
        out.innerHTML = `<div class="note pl-fallback"><b>${T.fallbackHead}</b>${st && st.ok && !st.plan_cli ? `<p>${T.runnerNoCli} (combat-designer กำลังเพิ่ม <code>--plan=</code>) ระหว่างนี้คัดลอกคำสั่งไว้ได้</p>` : ""}
          <ol><li>${T.fallback1}<pre class="lab-cmd">python tools/game_studio/runner.py</pre></li>
          <li>${T.fallback2}${R.runs.map((r, i) => `<div class="pl-cmd"><small>${esc(r.name)}</small><pre class="lab-cmd">${esc(r.cmd)}</pre><button type="button" class="pl-copy-cmd" data-i="${i}">${T.copyCmd}</button></div>`).join("")}</li>
          <li>${T.fallback3} <label class="pl-file"><input type="file" accept=".json,application/json" id="pl-file"> ${T.openResults}</label> <small>(build/build_lab/plan/results.json)</small></li></ol></div>`;
        out.querySelectorAll(".pl-copy-cmd").forEach((b) => b.addEventListener("click", () => copyText(R.runs[+b.dataset.i].cmd, b)));
        out.querySelector("#pl-file").addEventListener("change", async (ev) => {
          const f = ev.target.files[0]; if (!f) return;
          try { const j = JSON.parse(await f.text()); ui.results = { runs: [{ name: f.name, result: j }] }; } catch (err) { ui.results = { runs: [{ name: f.name, error: "อ่าน JSON ไม่ได้: " + err.message }] }; }
          drawResults();
        });
        return;
      }
      out.innerHTML = `<div class="pl-results${R.runs.length > 1 ? " two" : ""}">${R.runs.map((r, i) => `<div class="pl-res" data-i="${i}"><h4>${esc(T.resultOf(r.name))}</h4>${resultHtml(r)}</div>`).join("")}</div>`;
      out.querySelectorAll(".pl-res").forEach((col) => col.querySelectorAll("tr[data-scen]").forEach((tr) => tr.addEventListener("click", () => {
        R.runs.forEach((r) => (r.scen = tr.dataset.scen)); drawResults();
      })));
    }

    // test hook for tools/game_studio/shots_plan.py
    window.__plan = {
      state: () => { const e = cur(); return { name: e.name, plan: canon(e.plan), code: encode(e.plan), level: lvOf(e), checks: validate(e).items, saved: store.plans.length, runner: ui.status }; },
      decode, encode,
      addSkill: (sid) => { const e = cur(); if (e.plan.skills.length < 4 && !e.plan.skills.includes(sid)) e.plan.skills.push(sid); touch(); render(); },
      addRune: (sid, rid, tier) => { const e = cur(); (e.plan.runes[sid] = e.plan.runes[sid] || []).push({ id: rid, tier: tier || 1 }); touch(); render(); },
      results: () => ui.results,
    };
    health().then((h) => { ui.status = h; render(); });
    render();
  };

  // "#plan=zb1...." links: route them to the tree tab (plan editor imports the code). Runs before app.js's listener.
  const fixHash = () => {
    if (/^#plan=/.test(location.hash)) {
      try { history.replaceState(null, "", location.pathname + location.search + "#tree/" + location.hash.slice(1)); } catch (e) { /* ignore */ }
    }
  };
  fixHash();
  window.addEventListener("hashchange", fixHash);
})();
