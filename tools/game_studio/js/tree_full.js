// zorx Game Studio: the full round tree (data/build/tree.json, 543 nodes). Read-only viewer + planner (no data writes).
// Pick a card -> its start is marked, the view flies to its axis and its path-cost row lights up.
// Inspect mode: click a node -> details + shortest path from the card (other starts are walls, as logic/build/tree.gd).
// Plan mode: click a node -> allocate along the shortest connected path from what is already allocated; click an
// allocated node -> remove it and every node no longer connected to the start. One plan per card (kept in this browser).
(function () {
  "use strict";
  const S = window.Studio;
  const esc = (s) => S.esc(s);
  const AXCOL = { might: "#b3261e", arcana: "#4b3fa8", spirit: "#2f7a3e", grace: "#a8740a" };
  const KINDCOL = { start: "#221c16", small: "#9c8b70", travel: "#c9b897", notable: "#1d4ed8", confluence: "#c026d3",
    keystone: "#221c16", socket: "#0f766e" };
  const KIND_TH = { start: "จุดเริ่มการ์ด", small: "โหนดเล็ก", travel: "ทางเดิน", notable: "โหนดเด่น",
    confluence: "Confluence", keystone: "คีย์สโตน", socket: "ช่อง Inkstone" };
  const RADIUS = { start: 15, small: 6, travel: 4.5, notable: 11, confluence: 13, keystone: 14, socket: 9.5 };
  const CARD_START = { gravestroke: "start_might", inkwright: "start_arcana", vowkeeper: "start_spirit", swiftquill: "start_grace" };
  const ATTR_ORDER = [["weight", "might"], ["wit", "arcana"], ["heart", "spirit"], ["flick", "grace"]];
  const OPPOSITE = { might: "spirit", spirit: "might", arcana: "grace", grace: "arcana" };
  const BUDGET = 57, BUDGET_INSIGHT = 73;
  const LS_KEY = "zorx_studio_tree_plans_v1";

  function mix(a, b) {
    const pa = [1, 3, 5].map((i) => parseInt(a.slice(i, i + 2), 16)), pb = [1, 3, 5].map((i) => parseInt(b.slice(i, i + 2), 16));
    return "#" + pa.map((v, i) => Math.round((v + pb[i]) / 2).toString(16).padStart(2, "0")).join("");
  }
  // a node shape (used on the map and in the legend)
  function shapeSvg(kind, x, y, r) {
    if (kind === "keystone") return `<rect x="${x - r * 0.72}" y="${y - r * 0.72}" width="${r * 1.44}" height="${r * 1.44}" transform="rotate(45 ${x} ${y})"/>`;
    if (kind === "socket") return `<circle cx="${x}" cy="${y}" r="${r}" class="ring"/>`;
    if (kind === "confluence") {
      const pts = [0, 1, 2, 3, 4, 5].map((i) => { const a = Math.PI / 3 * i + Math.PI / 6; return `${(x + r * Math.cos(a)).toFixed(1)},${(y + r * Math.sin(a)).toFixed(1)}`; }).join(" ");
      return `<polygon points="${pts}"/>`;
    }
    return `<circle cx="${x}" cy="${y}" r="${r}"/>`;
  }
  const loadPlans = () => { try { return JSON.parse(localStorage.getItem(LS_KEY) || "{}") || {}; } catch (e) { return {}; } };
  const savePlans = (p) => { try { localStorage.setItem(LS_KEY, JSON.stringify(p)); } catch (e) { /* private mode: plans live for this visit */ } };

  S.views.tree = function (main, sec, arg) {
    const c = S.cat, R = c.tree.real;
    const byId = {};
    R.nodes.forEach((n) => (byId[n.id] = n));
    const adj = {};
    R.nodes.forEach((n) => (adj[n.id] = []));
    R.edges.forEach(([a, b]) => { adj[a].push(b); adj[b].push(a); });
    Object.values(adj).forEach((l) => l.sort());
    const axesOf = (n) => n.ax ? [n.ax] : (n.axs || (R.regions[n.r] || {}).axes || []);
    const colAxis = (n) => {
      const ax = axesOf(n);
      if (n.k === "keystone") return "#221c16";
      if (ax.length === 1) return AXCOL[ax[0]];
      if (ax.length === 2) return mix(AXCOL[ax[0]], AXCOL[ax[1]]);
      return "#6b6257";
    };
    const axisInfo = (id) => c.axes.find((a) => a.id === id) || { id, name: id, th: "", attr_name: "" };
    const cardAxis = (card) => (c.cards.find((x) => x.id === card) || {}).axis || byId[CARD_START[card]].ax;
    const counts = R.counts;
    // deep link "#plan=zb1...." (app.js routes it here): the plan editor (js/plan.js) imports it
    const planArg = arg && /^plan=/.test(arg) ? arg.slice(5) : null;
    if (planArg) arg = null;

    main.appendChild(S.el(`<p class="lead">ต้นไม้เต็ม <b>${R.nodes.length} จุด</b> · ${R.edges.length} เส้น จาก <code>data/build/tree.json</code>. เลือกการ์ด = ดูจุดเริ่ม + ค่าเดิน · <b>โหมดวางแผน</b> = กดโหนดเพื่อลงแต้มตามเส้นทางสั้นสุด · ลาก = แพน, ล้อเมาส์/สองนิ้ว = ซูม</p>`));
    const wrap = S.el(`<div class="tree-full">
      <div class="tree-tools">
        <label class="tf-cardpick">การ์ด <select id="tf-card">${c.cards.map((cd) => `<option value="${cd.id}">${esc(cd.name)} · ${esc(axisInfo(cd.axis).th)}</option>`).join("")}</select></label>
        <button type="button" id="tf-plan" class="tf-toggle" aria-pressed="false">✎ โหมดวางแผน</button>
        <label>สี <select id="tf-col"><option value="axis">ตามแกน</option><option value="kind">ตามชนิด</option></select></label>
        <label>ค้นหา <input id="tf-q" type="search" placeholder="ชื่อ/ตะขอ" size="9"></label>
        <span class="tf-zoom"><button type="button" data-z="1.4" title="ซูมเข้า">＋</button><button type="button" data-z="0.7" title="ซูมออก">－</button><button type="button" id="tf-zoomcard" title="ไปที่การ์ด">◎</button><button type="button" data-z="0" title="ดูทั้งต้น">⤢</button></span>
      </div>
      <div class="tree-body">
        <div class="tree-stage"><div class="tf-hud" hidden></div><div class="tf-hover" hidden></div></div>
        <div class="panel tf-panel" aria-live="polite"></div>
      </div>
      <div class="legend tf-legend" id="tf-legend"></div>
    </div>`);
    main.appendChild(wrap);
    const planHost = S.el(`<section class="pl" id="pl" aria-label="build plan"></section>`);
    main.appendChild(planHost);
    const stage = wrap.querySelector(".tree-stage"), panel = wrap.querySelector(".tf-panel"), hoverBox = wrap.querySelector(".tf-hover"), hud = wrap.querySelector(".tf-hud");
    const selCard = wrap.querySelector("#tf-card"), selCol = wrap.querySelector("#tf-col"), q = wrap.querySelector("#tf-q");
    const planBtn = wrap.querySelector("#tf-plan");

    // ---- svg
    const xs = R.nodes.map((n) => n.x), ys = R.nodes.map((n) => n.y);
    const pad = 70, minX = Math.min(...xs) - pad, minY = Math.min(...ys) - pad;
    const W = Math.max(...xs) + pad - minX, H = Math.max(...ys) + pad - minY;
    const regC = {};
    R.nodes.forEach((n) => { (regC[n.r] = regC[n.r] || []).push(n); });
    const centroid = (ns) => [ns.reduce((a, n) => a + n.x, 0) / ns.length, ns.reduce((a, n) => a + n.y, 0) / ns.length];
    const regCentre = {};
    Object.keys(regC).forEach((rid) => (regCentre[rid] = centroid(regC[rid])));

    let s = `<svg viewBox="${minX} ${minY} ${W} ${H}" width="100%" height="100%" role="img" aria-label="ต้นไม้วงกลมเต็ม ${R.nodes.length} จุด" style="touch-action:none;display:block">`;
    s += `<defs>${Object.entries(AXCOL).map(([a, col]) => `<radialGradient id="tf-g-${a}"><stop offset="0" stop-color="${col}" stop-opacity=".9"/><stop offset="1" stop-color="${col}" stop-opacity="0"/></radialGradient>`).join("")}</defs>`;
    s += `<g class="vp">`;
    // axis tints (the chosen card's axis gets stronger)
    s += `<g class="tints">` + Object.keys(AXCOL).map((a) => { const [x, y] = regCentre[a]; return `<circle data-ax="${a}" cx="${x}" cy="${y}" r="330" fill="url(#tf-g-${a})"/>`; }).join("") + `</g>`;
    s += `<g class="edges">` + R.edges.map(([a, b]) => {
      const A = byId[a], B = byId[b];
      return `<line data-e="${a}|${b}" x1="${A.x}" y1="${A.y}" x2="${B.x}" y2="${B.y}"/>`;
    }).join("") + `</g>`;
    // start markers sit under the start node
    s += `<g class="starts">` + c.cards.map((cd) => { const n = byId[CARD_START[cd.id]]; return `<circle class="smark" data-card="${cd.id}" cx="${n.x}" cy="${n.y}" r="34" stroke="${AXCOL[cd.axis]}"/>`; }).join("") + `</g>`;
    s += `<g class="nodes">`;
    R.nodes.forEach((n) => {
      s += `<g class="nd k-${n.k}" data-id="${n.id}">${shapeSvg(n.k, n.x, n.y, RADIUS[n.k] || 5)}<title>${esc(n.n)} (${esc(KIND_TH[n.k] || n.k)})</title></g>`;
    });
    s += `</g><g class="labels">`;
    R.nodes.forEach((n) => {
      if (n.k === "start") return;
      // Still Pool keystones sit close together in the middle: label them sideways, away from the centre line
      if (n.k === "keystone" && n.r === "still_pool") {
        const side = n.x < 0 ? -1 : 1;
        s += `<text class="lb lb-${n.k}" x="${n.x + side * 18}" y="${n.y}" dy=".35em" text-anchor="${side < 0 ? "end" : "start"}">${esc(n.n)}</text>`;
        return;
      }
      s += `<text class="lb lb-${n.k}" x="${n.x}" y="${n.y + (RADIUS[n.k] || 5) + 2}" dy=".9em" text-anchor="middle">${esc(n.n)}</text>`;
    });
    Object.entries(R.regions).forEach(([rid, rg]) => {
      if (rg.kind === "connector" || !regC[rid]) return;
      // bridges cross the centre: label the side wheel of one half (its 5 ring nodes) instead of the centroid
      const ns = rg.kind === "bridge" ? regC[rid].filter((n) => /_m\d$/.test(n.id)).slice(0, 5) : regC[rid];
      let [cx, cy] = centroid(ns.length ? ns : regC[rid]);
      let anchor = "middle";
      if (rg.kind === "bridge") { // beside its wheel, on the side away from the bridge keystone/notables
        const ks = regC[rid].filter((n) => n.k !== "small");
        const [kx, ky] = centroid(ks.filter((n) => Math.hypot(n.x - cx, n.y - cy) < 90).concat([{ x: cx, y: cy + 1 }]));
        const d = Math.hypot(cx - kx, cy - ky) || 1;
        cx += ((cx - kx) / d) * 58; cy += ((cy - ky) / d) * 58;
      }
      if (rg.kind === "centre") cy -= 92; // above the pool keystones, below the north start's Threshold
      if (rg.kind === "axis") { // starts sit on the inner ring: the axis name sits on its spoke, past the Threshold hub
        const st = byId[CARD_START[rg.card]] || R.nodes.find((n) => n.k === "start" && n.ax === ax[0]);
        const d = Math.hypot(st.x, st.y) || 1;
        cx = st.x + (st.x / d) * 150; cy = st.y + (st.y / d) * 150;
        if (Math.abs(st.y) < 1) { cy += 34; anchor = st.x > 0 ? "start" : "end"; cx += (st.x > 0 ? 1 : -1) * 6; } // E/W: under the spoke
      }
      const ax = rg.axes || [], col = ax.length === 1 ? AXCOL[ax[0]] : ax.length === 2 ? mix(AXCOL[ax[0]], AXCOL[ax[1]]) : "#4a3f33";
      const sub = rg.kind === "axis" ? axisInfo(ax[0]).th : rg.kind === "centre" ? "ศูนย์กลาง" : ax.map((a) => axisInfo(a).th).join("+");
      s += `<text class="rg rg-${rg.kind}" x="${cx}" y="${cy}" dy="${rg.kind === "axis" ? ".35em" : 0}" text-anchor="${anchor}" fill="${col}">${esc(rg.name)}<tspan class="rg-sub" dx=".4em">${esc(sub)}</tspan></text>`;
    });
    // card labels beside each start (always visible). Starts sit on the inner ring; the bridge spine curls round
    // one side of the start (toward +angle), so the label goes on the other side (-angle tangent).
    c.cards.forEach((cd) => {
      const n = byId[CARD_START[cd.id]], ai = axisInfo(cd.axis);
      const out = Math.hypot(n.x, n.y) || 1, ox = n.x / out, oy = n.y / out;
      const tx_ = oy, ty_ = -ox; // -angle tangent (screen y points down)
      const vertical = Math.abs(ty_) > 0.5;
      const lx = n.x + tx_ * (vertical ? 0 : 44), ly = n.y + ty_ * (vertical ? 58 : 0) + (vertical && ty_ > 0 ? 6 : -6);
      const anchor = vertical ? "middle" : tx_ > 0 ? "start" : "end";
      s += `<text class="clb" data-card="${cd.id}" x="${lx}" y="${ly}" text-anchor="${anchor}" fill="${AXCOL[cd.axis]}">${esc(cd.name)}<tspan x="${lx}" dy="1.15em" class="clb-sub">${esc(ai.th)} · ${esc(ai.attr_name)}</tspan></text>`;
    });
    s += `</g></g></svg>`;
    stage.insertAdjacentHTML("beforeend", s);
    const svg = stage.querySelector("svg"), vp = svg.querySelector(".vp");
    const nodeEl = {};
    svg.querySelectorAll("g.nd").forEach((g) => (nodeEl[g.dataset.id] = g));
    const edgeEl = {};
    svg.querySelectorAll("line[data-e]").forEach((l) => { edgeEl[l.dataset.e] = l; const [a, b] = l.dataset.e.split("|"); edgeEl[b + "|" + a] = l; });
    const lines = [...svg.querySelectorAll("line[data-e]")];

    function paint() {
      const mode = selCol.value;
      R.nodes.forEach((n) => {
        const g = nodeEl[n.id], col = mode === "axis" ? colAxis(n) : KINDCOL[n.k];
        g.firstElementChild.setAttribute("fill", n.k === "socket" ? "#fffaf0" : col);
        g.firstElementChild.setAttribute("stroke", n.k === "socket" ? col : "#fffaf0");
      });
      const sw = (k, col) => `<svg width="22" height="22" viewBox="-11 -11 22 22" aria-hidden="true"><g fill="${k === "socket" ? "#fffaf0" : col}" stroke="${k === "socket" ? col : "#fffaf0"}" stroke-width="${k === "socket" ? 2.5 : 1}">${shapeSvg(k, 0, 0, Math.min(9, Math.max(3.5, RADIUS[k] * 0.62)))}</g></svg>`;
      const kinds = ["start", "small", "travel", "notable", "confluence", "keystone", "socket"];
      const shapes = kinds.map((k) => `<span>${sw(k, mode === "axis" ? (k === "keystone" || k === "start" ? "#221c16" : "#7a6b58") : KINDCOL[k])}${KIND_TH[k]} <small>${counts[k] || 0}</small></span>`).join("");
      const cols = mode === "axis"
        ? Object.entries(AXCOL).map(([a, col]) => `<span><i style="background:${col}"></i>${esc(axisInfo(a).name)} ${esc(axisInfo(a).th)}</span>`).join("") + `<span><i style="background:#6b6257"></i>ศูนย์กลาง</span><span><i style="background:linear-gradient(90deg,${AXCOL.might} 50%,${AXCOL.arcana} 50%)"></i>สีผสม = ลูกผสม/สะพาน</span>`
        : "";
      wrap.querySelector("#tf-legend").innerHTML = `<div>${shapes}</div><div>${cols}<span><b class="lg-path"></b>เส้นทางสั้นสุด</span><span><b class="lg-al"></b>ลงแต้มแล้ว (โหมดวางแผน)</span><span><b class="lg-pv"></b>ตัวอย่างเมื่อชี้</span></div>`;
    }

    // ---- graph search (other starts are walls) like logic/build/tree.gd
    function bfsFrom(sources) {
      const dist = {}, par = {}, qu = [];
      sources.forEach((id) => { dist[id] = 0; par[id] = null; qu.push(id); });
      for (let i = 0; i < qu.length; i++) {
        const cur = qu[i];
        for (const nb of adj[cur]) {
          if (nb in dist || byId[nb].k === "start") continue;
          dist[nb] = dist[cur] + 1; par[nb] = cur; qu.push(nb);
        }
      }
      return { dist, par };
    }
    const cache = {};
    const bfsOf = (card) => (cache[card] = cache[card] || bfsFrom([CARD_START[card]]));
    const pathFrom = (b, id) => { if (!(id in b.dist)) return null; const p = []; for (let cur = id; cur; cur = b.par[cur]) p.push(cur); return p.reverse(); };

    // ---- state
    const plans = loadPlans();
    let card = selCard.value, planning = false, insight = false, selected = null, hoverId = null;
    const history = {};
    const planOf = (cd) => {
      const ids = (plans[cd] || []).filter((id) => byId[id] && byId[id].k !== "start");
      const set = new Set([CARD_START[cd], ...ids]);
      return connectedPart(set, CARD_START[cd]); // drop anything stale (tree regenerated since)
    };
    const storePlan = (cd, set) => { plans[cd] = [...set].filter((id) => id !== CARD_START[cd]); savePlans(plans); };
    let plan = null, planBfs = null;
    const budget = () => (insight ? BUDGET_INSIGHT : BUDGET);
    const used = () => plan.size - 1;

    function connectedPart(set, start) {
      const seen = new Set([start]), qu = [start];
      for (let i = 0; i < qu.length; i++) for (const nb of adj[qu[i]]) if (set.has(nb) && !seen.has(nb)) { seen.add(nb); qu.push(nb); }
      return seen;
    }
    plan = planOf(card);
    function toggleAlloc(id) {
      const n = byId[id];
      if (n.k === "start") return;
      (history[card] = history[card] || []).push([...plan]);
      if (plan.has(id)) {
        const rest = new Set(plan); rest.delete(id);
        plan = connectedPart(rest, CARD_START[card]);
      } else {
        const b = planBfs || (planBfs = bfsFrom([...plan]));
        const p = pathFrom(b, id);
        if (!p) { history[card].pop(); return; }
        p.forEach((x) => plan.add(x));
      }
      planBfs = null;
      storePlan(card, plan);
    }

    // ---- drawing state classes
    function clearCls(cls) { svg.querySelectorAll("." + cls).forEach((e) => e.classList.remove(cls)); }
    function markPath(path, cls) {
      if (!path) return;
      path.forEach((id, i) => { nodeEl[id].classList.add(cls); if (i) edgeEl[id + "|" + path[i - 1]].classList.add(cls); });
    }
    function drawPlan() {
      clearCls("al");
      svg.classList.toggle("planning", planning);
      if (!planning) return;
      plan.forEach((id) => nodeEl[id].classList.add("al"));
      lines.forEach((l) => { const [a, b] = l.dataset.e.split("|"); if (plan.has(a) && plan.has(b)) l.classList.add("al"); });
    }
    function drawSelection() {
      clearCls("on"); clearCls("sel");
      if (!selected) return null;
      nodeEl[selected].classList.add("sel");
      if (planning) return null;
      const p = pathFrom(bfsOf(card), selected);
      markPath(p, "on");
      return p;
    }
    function drawCard() {
      const ax = cardAxis(card);
      svg.querySelectorAll(".tints circle").forEach((t) => t.classList.toggle("cur", t.dataset.ax === ax));
      svg.querySelectorAll(".smark, .clb").forEach((m) => m.classList.toggle("cur", m.dataset.card === card));
      clearCls("cur-start");
      nodeEl[CARD_START[card]].classList.add("cur-start");
      document.querySelectorAll("#tf-costs tr[data-card]").forEach((tr) => tr.classList.toggle("cur", tr.dataset.card === card));
    }

    // ---- panel
    const attrLine = (at) => Object.entries(at || {}).map(([a, v]) => `+${v} ${a[0].toUpperCase() + a.slice(1)}`).join(", ");
    const link = (id) => `<a href="#" data-n="${id}">${esc(byId[id].n)}</a>`;
    function costsHtml() {
      const ax = cardAxis(card), row = R.path_costs[card] || {};
      const rims = Object.entries(R.regions).filter(([, r]) => r.kind === "rim"), bridges = Object.entries(R.regions).filter(([, r]) => r.kind === "bridge");
      const v = (rid) => (row[rid] || {}).notable;
      const near = rims.filter(([, r]) => r.axes.includes(ax)), far = rims.filter(([, r]) => !r.axes.includes(ax));
      const ownB = bridges.filter(([, r]) => r.axes.includes(ax)), otherB = bridges.filter(([, r]) => !r.axes.includes(ax));
      const sides = Object.keys(AXCOL).filter((a) => a !== ax && a !== OPPOSITE[ax]);
      const cell = (label, list) => `<tr><td>${label}</td><td>${list.map(([rid, r]) => `${esc(r.name)} <b>${v(rid)}</b>`).join(" · ")}</td></tr>`;
      return `<table class="tf-mini"><tbody>
        ${cell("แกนตัวเอง", [[ax, R.regions[ax]]])}
        ${cell("ลูกผสมข้างบ้าน", near)}
        ${cell("สะพานตัวเอง", ownB)}
        ${cell("ศูนย์กลาง", [["still_pool", R.regions.still_pool]])}
        ${cell("แกนข้าง", sides.map((a) => [a, R.regions[a]]))}
        ${cell("แกนตรงข้าม", [[OPPOSITE[ax], R.regions[OPPOSITE[ax]]]])}
        ${cell("สะพานอื่น", otherB)}
        ${cell("ลูกผสมไกล", far)}
      </tbody></table><p class="src">แต้มจากจุดเริ่มถึงโหนดเด่นแรกของภูมิภาค (BFS บนกราฟจริง)</p>`;
    }
    function axisPoints() { // as logic/build/tree.gd axis_points_of
      const out = {};
      plan.forEach((id) => {
        const n = byId[id];
        if (n.k === "start") return;
        if (n.ax) out[n.ax] = (out[n.ax] || 0) + 1;
        else { const ax = axesOf(n); if (ax.length === 2) ax.forEach((a) => (out[a] = (out[a] || 0) + 0.5)); }
      });
      return out;
    }
    function planHtml() {
      const at = {};
      plan.forEach((id) => Object.entries(byId[id].at || {}).forEach(([a, v]) => (at[a] = (at[a] || 0) + v)));
      const u = used(), b = budget(), over = u > b;
      const maxAt = Math.max(60, ...Object.values(at));
      const ap = axisPoints();
      const byKind = (k) => [...plan].filter((id) => byId[id].k === k);
      const list = (k, title) => {
        const l = byKind(k);
        if (!l.length) return "";
        return `<h4>${title} (${l.length})</h4><p class="tf-list">${l.map((id) => {
          const n = byId[id], bad = n.rq && Object.entries(n.rq).some(([a, v]) => (ap[a] || 0) < v);
          return `${link(id)}${bad ? ` <span class="tf-warn" title="ต้องมีแต้ม ${Object.entries(n.rq).map(([a, v]) => `${v} ใน ${axisInfo(a).name}`).join(" + ")}">ยังไม่ถึงเงื่อนไข</span>` : ""}`;
        }).join(" · ")}</p>`;
      };
      return `<div class="tf-plan">
        <div class="tf-points${over ? " over" : ""}"><span><b>${u}</b> / ${b} แต้ม ${over ? `<span class="tf-warn">เกิน ${u - b}</span>` : `<small>เหลือ ${b - u}</small>`}</span>
          <span class="tf-bar"><i style="width:${Math.min(100, (u / b) * 100)}%"></i></span></div>
        <label class="tf-ins"><input type="checkbox" id="tf-insight"${insight ? " checked" : ""}> Insight (งบ ${BUDGET_INSIGHT} แต้ม)</label>
        <div class="tf-attrs">${ATTR_ORDER.map(([a, ax]) => `<div><span>${a[0].toUpperCase() + a.slice(1)}</span><span class="tf-bar"><i style="width:${((at[a] || 0) / maxAt) * 100}%;background:${AXCOL[ax]}"></i></span><b>${at[a] || 0}</b></div>`).join("")}</div>
        <p class="src">แต้มต่อแกน (เงื่อนไข Confluence): ${Object.keys(AXCOL).map((a) => `${axisInfo(a).name} ${ap[a] || 0}`).join(" · ")}</p>
        ${list("keystone", "◆ คีย์สโตน")}${list("confluence", "⬢ Confluence")}${list("notable", "● โหนดเด่น")}${list("socket", "○ ช่อง Inkstone")}
        ${u === 0 ? `<p class="tf-empty">ยังไม่ได้ลงแต้ม: กดโหนดบนต้นไม้ ระบบจะเดินเส้นทางสั้นสุดจาก ${esc(S.cardName(card))} ให้ · กดโหนดที่ลงแล้วเพื่อเอาออก</p>` : ""}
        <div class="tf-btns"><button type="button" id="tf-undo"${(history[card] || []).length ? "" : " disabled"}>↶ ย้อน</button><button type="button" id="tf-reset"${u ? "" : " disabled"}>รีเซ็ตแผนการ์ดนี้</button></div>
      </div>`;
    }
    function nodeHtml(id, path) {
      const n = byId[id], ax = axesOf(n);
      let h = `<h3>${n.k === "keystone" ? "◆ " : ""}${esc(n.n)}</h3><p><span class="id">${esc(n.id)}</span> · ${esc(KIND_TH[n.k] || n.k)}${n.ro ? " · " + esc(n.ro) : ""} ${ax.length < 4 ? ax.map(S.axisChip).join(" ") : ""}</p>`;
      h += `<p style="font-size:12.5px">ภูมิภาค <b>${esc((R.regions[n.r] || {}).name || n.r)}</b>${n.cl ? " · กลุ่ม " + esc(n.cl) : ""}</p>`;
      if (n.at) h += `<p><b>ค่าแกน:</b> ${esc(attrLine(n.at))}${n.ch ? ` <small>(หรือเลือก +${n.ch.value} ของ ${n.ch.from.join("/")} อย่างเดียว)</small>` : ""}</p>`;
      if (n.m && n.m.length) h += `<p><b>ค่า:</b><br>${n.m.map(esc).join("<br>")}</p>`;
      if (n.tx) h += `<p style="font-size:12.5px">${esc(n.tx)}</p>`;
      if (n.pr) h += `<p style="font-size:12.5px"><b>ราคา:</b> ${esc(n.pr)}</p>`;
      if (n.lp) h += `<p style="font-size:12.5px"><b>วงจรใหม่:</b> ${esc(n.lp)}</p>`;
      if ((n.c && n.c.length) || (n.p && n.p.length)) h += `<p>กิน ${S.hooks(n.c)} → ให้ ${S.hooks(n.p)}</p>`;
      if (n.rq) h += `<p style="font-size:12.5px"><b>ต้องมีแต้ม:</b> ${Object.entries(n.rq).map(([a, v]) => `${v} ใน ${esc(axisInfo(a).name)}`).join(" + ")}</p>`;
      if (n.w) h += `<p style="font-size:12.5px"><b>อาวุธ:</b> ${n.w.map(esc).join(", ")}${n.g ? " (grip " + esc(n.g) + ")" : ""}</p>`;
      if (n.rad) h += `<p style="font-size:12.5px"><b>รัศมี 3 ขั้น:</b> ${n.rad.length} โหนด</p>`;
      const cardName = S.cardName(card);
      if (n.k === "start") {
        const other = Object.keys(CARD_START).find((x) => CARD_START[x] === n.id);
        h += other === card ? `<p>จุดเริ่มของ ${esc(cardName)} (ฟรี 0 แต้ม)</p>` : `<p>จุดเริ่มของ ${esc(S.cardName(other))}: การ์ดอื่นเดินผ่านไม่ได้ (เป็นกำแพง)</p>`;
      } else if (planning) {
        if (plan.has(id)) h += `<p><b>ลงแต้มแล้ว</b> · กดอีกครั้งบนต้นไม้เพื่อเอาออก (โหนดที่ขาดจากจุดเริ่มจะถูกเอาออกด้วย)</p>`;
      } else if (path) {
        const at = {};
        path.forEach((pid) => Object.entries(byId[pid].at || {}).forEach(([a, v]) => (at[a] = (at[a] || 0) + v)));
        const kinds = {};
        path.slice(1).forEach((pid) => (kinds[byId[pid].k] = (kinds[byId[pid].k] || 0) + 1));
        h += `<h4>เส้นทางสั้นสุดจาก ${esc(cardName)}: <b>${path.length - 1}</b> แต้ม</h4><p style="font-size:12px">${Object.entries(kinds).map(([k, v]) => `${KIND_TH[k] || k} ${v}`).join(", ")} · ได้ค่าแกน ${esc(attrLine(at)) || "-"}</p>`;
        h += `<details><summary>รายการโหนดบนเส้นทาง</summary><ol style="font-size:12px;padding-left:18px">${path.slice(1).map((pid) => `<li>${link(pid)}</li>`).join("")}</ol></details>`;
      } else {
        h += `<p>ไปไม่ถึงจาก ${esc(cardName)}</p>`;
      }
      h += `<h4>เชื่อมกับ</h4><p style="font-size:12.5px">${adj[id].map(link).join(" · ")}</p>`;
      return h;
    }
    function renderPanel(path) {
      const cd = c.cards.find((x) => x.id === card), ai = axisInfo(cd.axis);
      let h = `<div class="tf-cardhead" style="--cc:${AXCOL[cd.axis]}"><b>${esc(cd.name)}</b> <span class="ax ax-${cd.axis}">${esc(ai.name)} ${esc(ai.th)}</span><br><small>ค่า ${esc(ai.attr_name)} · เริ่มที่ ${esc(byId[CARD_START[card]].n)}</small></div>`;
      if (planning) h += planHtml();
      else h += `<details class="tf-costs-d" open><summary>ค่าเดินจากการ์ดนี้ (แต้ม)</summary>${costsHtml()}</details>`;
      h += `<div class="tf-node">${selected ? nodeHtml(selected, path) : (planning ? "" : `<p class="tf-empty">กดโหนดบนต้นไม้เพื่อดูรายละเอียดและเส้นทางสั้นสุด · หรือกด ✎ โหมดวางแผน</p>`)}</div>`;
      if (planning) h += `<details class="tf-costs-d"><summary>ค่าเดินจากการ์ดนี้ (แต้ม)</summary>${costsHtml()}</details>`;
      panel.innerHTML = h;
      panel.querySelectorAll("[data-n]").forEach((a) => a.addEventListener("click", (e) => { e.preventDefault(); select(a.dataset.n, true); }));
      const ins = panel.querySelector("#tf-insight");
      if (ins) ins.addEventListener("change", () => { insight = ins.checked; refresh(); });
      const undo = panel.querySelector("#tf-undo");
      if (undo) undo.addEventListener("click", () => { const h0 = (history[card] || []).pop(); if (h0) { plan = new Set(h0); planBfs = null; storePlan(card, plan); refresh(); } });
      const rs = panel.querySelector("#tf-reset");
      if (rs) rs.addEventListener("click", () => { (history[card] = history[card] || []).push([...plan]); plan = new Set([CARD_START[card]]); planBfs = null; storePlan(card, plan); refresh(); });
    }
    function drawHud() {
      hud.hidden = !planning;
      if (!planning) return;
      const at = {};
      plan.forEach((id) => Object.entries(byId[id].at || {}).forEach(([a, v]) => (at[a] = (at[a] || 0) + v)));
      const u = used(), b = budget();
      hud.innerHTML = `<b class="${u > b ? "over" : ""}">${u}/${b}</b> ${ATTR_ORDER.map(([a, ax]) => `<span style="color:${AXCOL[ax]}">${a[0].toUpperCase() + a.slice(1, 3)} ${at[a] || 0}</span>`).join(" ")}`;
    }
    const listeners = [];
    function refresh() {
      drawHud();
      drawCard();
      drawPlan();
      renderPanel(drawSelection());
      listeners.forEach((f) => f());
    }

    // ---- zoom / pan (transform the viewport group); labels keep a readable screen size via --inv
    let k = 1, tx = 0, ty = 0, anim = 0;
    const base = () => { const m = svg.getScreenCTM(); return m && m.a ? m.a : 1; };
    const apply = () => {
      vp.setAttribute("transform", `translate(${tx} ${ty}) scale(${k})`);
      const sc = base() * k; // screen px per tree unit
      vp.style.setProperty("--inv", (1 / sc).toFixed(4));
      svg.classList.toggle("zs", sc < 0.5);
      svg.classList.toggle("z1", sc >= 0.75);
      svg.classList.toggle("z2", sc >= 1.25);
      svg.classList.toggle("z3", sc >= 2.4);
    };
    const toSvg = (cx, cy) => { const p = svg.createSVGPoint(); p.x = cx; p.y = cy; return p.matrixTransform(svg.getScreenCTM().inverse()); };
    function zoomAt(f, px, py) {
      cancelAnimationFrame(anim);
      const nk = Math.max(0.6, Math.min(14, k * f));
      tx = px - (px - tx) * (nk / k); ty = py - (py - ty) * (nk / k); k = nk; apply();
    }
    function flyTo(nk, ntx, nty, ms) {
      cancelAnimationFrame(anim);
      if (!ms) { k = nk; tx = ntx; ty = nty; apply(); return; }
      const k0 = k, x0 = tx, y0 = ty, t0 = performance.now();
      const step = (t) => {
        const u = Math.min(1, (t - t0) / ms), e = u < 0.5 ? 2 * u * u : 1 - Math.pow(-2 * u + 2, 2) / 2;
        k = k0 + (nk - k0) * e; tx = x0 + (ntx - x0) * e; ty = y0 + (nty - y0) * e; apply();
        if (u < 1) anim = requestAnimationFrame(step);
      };
      anim = requestAnimationFrame(step);
    }
    function focusCard(ms) {
      // frame the card's start and its own axis region (~700 tree units across)
      const ax = cardAxis(card), st = byId[CARD_START[card]], [rx, ry] = regCentre[ax];
      const fx = (st.x * 0.4 + rx * 0.6), fy = (st.y * 0.4 + ry * 0.6);
      const rect = svg.getBoundingClientRect(), want = Math.min(rect.width, rect.height) / 700;
      const nk = Math.max(1, want / base());
      flyTo(nk, minX + W / 2 - nk * fx, minY + H / 2 - nk * fy, ms);
    }
    svg.addEventListener("wheel", (e) => { e.preventDefault(); const p = toSvg(e.clientX, e.clientY); zoomAt(e.deltaY < 0 ? 1.2 : 1 / 1.2, p.x, p.y); }, { passive: false });
    const ptrs = new Map();
    let moved = false, pinch0 = 0;
    svg.addEventListener("pointerdown", (e) => { ptrs.set(e.pointerId, toSvg(e.clientX, e.clientY)); moved = false; if (ptrs.size === 2) { const [a, b] = [...ptrs.values()]; pinch0 = Math.hypot(a.x - b.x, a.y - b.y); } });
    svg.addEventListener("pointermove", (e) => {
      if (!ptrs.has(e.pointerId)) return;
      const p = toSvg(e.clientX, e.clientY), prev = ptrs.get(e.pointerId);
      if (ptrs.size === 1) {
        const dx = p.x - prev.x, dy = p.y - prev.y;
        if (Math.abs(dx) + Math.abs(dy) > 1.5 || moved) { moved = true; cancelAnimationFrame(anim); tx += dx; ty += dy; apply(); }
        ptrs.set(e.pointerId, toSvg(e.clientX, e.clientY));
      } else if (ptrs.size === 2) {
        ptrs.set(e.pointerId, p);
        const [a, b] = [...ptrs.values()], d = Math.hypot(a.x - b.x, a.y - b.y);
        if (pinch0 > 0) zoomAt(d / pinch0, (a.x + b.x) / 2, (a.y + b.y) / 2);
        pinch0 = d; moved = true;
      }
    });
    const up = (e) => { ptrs.delete(e.pointerId); if (ptrs.size < 2) pinch0 = 0; };
    svg.addEventListener("pointerup", up);
    svg.addEventListener("pointercancel", up);

    // ---- hover preview (plan mode: the path that a click would add / what a click would remove)
    function clearHover() { clearCls("pv"); hoverBox.hidden = true; hoverId = null; }
    svg.addEventListener("pointerover", (e) => {
      const g = e.target.closest("g.nd");
      if (!g || ptrs.size) return;
      const id = g.dataset.id;
      if (id === hoverId) return;
      clearHover(); hoverId = id;
      const n = byId[id];
      let txt = `<b>${esc(n.n)}</b> <small>${esc(KIND_TH[n.k] || n.k)}</small>`;
      if (n.k === "start") {
        const other = Object.keys(CARD_START).find((x) => CARD_START[x] === id);
        if (other !== card) txt += ` · กดเพื่อเปลี่ยนเป็น ${esc(S.cardName(other))}`;
      } else if (planning) {
        if (plan.has(id)) {
          const rest = new Set(plan); rest.delete(id);
          txt += ` · กดเพื่อเอาออก (−${plan.size - connectedPart(rest, CARD_START[card]).size} แต้ม)`;
        } else {
          const b = planBfs || (planBfs = bfsFrom([...plan]));
          const p = pathFrom(b, id);
          if (p) { markPath(p, "pv"); const add = p.length - 1; txt += ` · <b>+${add}</b> แต้ม → ${used() + add}/${budget()}`; }
          else txt += " · ไปไม่ถึง";
        }
      } else {
        const d = bfsOf(card).dist[id];
        if (d != null) txt += ` · ${d} แต้มจาก ${esc(S.cardName(card))}`;
      }
      hoverBox.innerHTML = txt; hoverBox.hidden = false;
    });
    svg.addEventListener("pointerleave", clearHover);

    function select(id, fromPanel) {
      selected = id;
      refresh();
      if (fromPanel) { // keep the picked node in view
        const n = byId[id], rect = svg.getBoundingClientRect(), m = svg.getScreenCTM();
        const sx = (n.x * k + tx) * m.a + m.e, sy = (n.y * k + ty) * m.d + m.f;
        if (sx < rect.left || sx > rect.right || sy < rect.top || sy > rect.bottom) flyTo(k, minX + W / 2 - k * n.x, minY + H / 2 - k * n.y, 300);
      }
      panel.scrollTop = 0;
    }
    function clickNode(id) {
      const n = byId[id];
      if (n.k === "start") {
        const cd = Object.keys(CARD_START).find((x) => CARD_START[x] === id);
        if (cd !== card) { setCard(cd); return; }
        select(id); return;
      }
      if (planning) { toggleAlloc(id); clearHover(); }
      select(id);
    }
    svg.addEventListener("click", (e) => {
      if (moved) return;
      const g = e.target.closest("g.nd");
      if (g) { clickNode(g.dataset.id); return; }
      const m = e.target.closest(".smark, .clb");
      if (m) setCard(m.dataset.card);
    });

    function setCard(cd, ms) {
      if (cd !== card) { card = cd; plan = planOf(card); planBfs = null; }
      if (selCard.value !== cd) selCard.value = cd;
      if (selected && byId[selected].k === "start") selected = null;
      refresh();
      focusCard(ms == null ? 450 : ms);
    }
    wrap.querySelectorAll("[data-z]").forEach((b) => b.addEventListener("click", () => {
      const f = parseFloat(b.dataset.z);
      if (f === 0) { flyTo(1, 0, 0, 300); return; }
      zoomAt(f, minX + W / 2, minY + H / 2);
    }));
    wrap.querySelector("#tf-zoomcard").addEventListener("click", () => focusCard(350));
    selCol.addEventListener("change", paint);
    selCard.addEventListener("change", () => setCard(selCard.value));
    planBtn.addEventListener("click", () => { setPlanning(!planning); refresh(); });
    q.addEventListener("input", () => {
      const t = q.value.trim().toLowerCase();
      R.nodes.forEach((n) => nodeEl[n.id].classList.toggle("hit", !!t && (n.n.toLowerCase().includes(t) || n.id.includes(t) || (n.c || []).concat(n.p || []).includes(t))));
      svg.classList.toggle("searching", !!t);
    });
    const onResize = () => { if (!svg.isConnected) { window.removeEventListener("resize", onResize); return; } apply(); };
    window.addEventListener("resize", onResize);
    paint();

    // ---- measured path-cost table (real graph); the chosen card's row is highlighted, a row click picks the card
    const regs = Object.entries(R.regions).filter(([, r]) => r.kind !== "connector");
    main.appendChild(S.el(`<h3>ค่าเดินจริงบนกราฟ (แต้มจากจุดเริ่มถึงโหนดเด่นแรกของแต่ละภูมิภาค)</h3>`));
    main.appendChild(S.el(`<div class="tablewrap"><table id="tf-costs"><thead><tr><th>การ์ด</th>${regs.map(([, r]) => `<th>${esc(r.name)}</th>`).join("")}</tr></thead><tbody>${
      Object.entries(R.path_costs).map(([cd, row]) => `<tr data-card="${cd}"><td>${esc(S.cardName(cd))}</td>${regs.map(([rid]) => `<td class="num" title="เข้า ${row[rid].entry} / โหนดเด่น ${row[rid].notable} / คีย์สโตน ${row[rid].keystone}">${row[rid].notable}</td>`).join("")}</tr>`).join("")
    }</tbody></table></div><p class="src">วัดด้วย BFS บน data/build/tree.json (จุดเริ่มอื่นเป็นกำแพง) แถบออกแบบ: แกนตัวเอง ~5, ลูกผสมข้างบ้าน ~10, ศูนย์กลาง ~11, แกนตรงข้าม ~18, ลูกผสมไกล ~22 (±2) ล็อกด้วย tests/test_build_tree.gd · กดแถว = เลือกการ์ด</p>`));
    main.querySelectorAll("#tf-costs tr[data-card]").forEach((tr) => tr.addEventListener("click", () => { setCard(tr.dataset.card); stage.scrollIntoView({ block: "nearest", behavior: "smooth" }); }));
    main.appendChild(S.el(`<details><summary>Inkstones (${c.tree.inkstones.length}) และช่อง ${counts.socket} ช่อง</summary><ul>${c.tree.inkstones.map((x) => `<li><b>${esc(x.name)}</b> <code>${esc(x.id)}</code>: ${esc(x.transform)} <i>(${esc(x.example)})</i></li>`).join("")}</ul></details>`));
    main.appendChild(S.el(`<details><summary>ค่าแกนต่อโหนด / กติกาโหนด (เอกสาร)</summary>${S.md(c.tree.md.rules)}</details>`));

    // test hook for tools/game_studio/shots_tree.py
    window.__tree = {
      click: (id) => { if (!byId[id]) return false; clickNode(id); return true; },
      firstStep: () => [...plan].find((id) => adj[CARD_START[card]].includes(id)) || null,
      state: () => {
        const at = {};
        plan.forEach((id) => Object.entries(byId[id].at || {}).forEach(([a, v]) => (at[a] = (at[a] || 0) + v)));
        return { card, planning, used: used(), budget: budget(), attrs: at, connected: connectedPart(plan, CARD_START[card]).size === plan.size,
          keystones: [...plan].filter((id) => byId[id].k === "keystone"), selected };
      },
    };

    // API for the plan editor (js/plan.js): the tree part of a build plan is this view's per-card allocation
    function setPlanning(on) {
      planning = !!on;
      planBtn.setAttribute("aria-pressed", String(planning));
      planBtn.classList.toggle("on", planning);
      clearHover();
    }
    S.treeApi = {
      card: () => card,
      start: (cd) => CARD_START[cd || card],
      nodes: () => [...plan].filter((id) => id !== CARD_START[card]).sort(),
      used: () => used(),
      budget: () => budget(),
      insight: () => insight,
      attrs: () => { const at = {}; plan.forEach((id) => Object.entries(byId[id].at || {}).forEach(([a, v]) => (at[a] = (at[a] || 0) + v))); return at; },
      node: (id) => byId[id],
      setInsight: (v) => { if (insight !== !!v) { insight = !!v; refresh(); } },
      setCard: (cd) => { if (CARD_START[cd]) setCard(cd); },
      // replace a card's allocation; unknown / other-start / disconnected ids are dropped (returned)
      load: (cd, ids, ins, showPlan) => {
        if (!CARD_START[cd]) return { dropped: ids || [] };
        const want = (ids || []).map(String);
        const ok = want.filter((id) => byId[id] && byId[id].k !== "start");
        const set = connectedPart(new Set([CARD_START[cd], ...ok]), CARD_START[cd]);
        const dropped = want.filter((id) => id !== CARD_START[cd] && !set.has(id));
        (history[cd] = history[cd] || []).push([...(cd === card ? plan : planOf(cd))]);
        storePlan(cd, set);
        if (ins != null) insight = !!ins;
        if (showPlan) setPlanning(true);
        if (cd !== card) setCard(cd); else { plan = planOf(card); planBfs = null; refresh(); }
        return { dropped };
      },
      setPlanning: (on) => { setPlanning(on); refresh(); },
      onChange: (fn) => listeners.push(fn),
    };
    if (S.planEditor) S.planEditor(planHost, S.treeApi, planArg);

    // initial: arg = a node id (deep link) or a card id
    if (arg && CARD_START[arg]) { card = arg; plan = planOf(card); selCard.value = card; }
    if (arg && byId[arg]) selected = arg;
    refresh();
    requestAnimationFrame(() => focusCard(0));
  };
})();
