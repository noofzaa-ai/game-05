// zorx Game Studio: the full round tree (data/build/tree.json, 543 nodes). Read-only.
// Zoom (wheel / pinch / buttons), pan (drag), click a node -> details, pick a card -> its shortest path to the node
// is highlighted (other starts are walls, as logic/build/tree.gd), colour by axis or by type.
(function () {
  "use strict";
  const S = window.Studio;
  const esc = (s) => S.esc(s);
  const AXCOL = { might: "#b3261e", arcana: "#4b3fa8", spirit: "#2f7a3e", grace: "#a8740a" };
  const KINDCOL = { start: "#221c16", small: "#9c8b70", travel: "#c9b897", notable: "#1d4ed8", confluence: "#c026d3",
    keystone: "#221c16", socket: "#0f766e" };
  const KIND_TH = { start: "จุดเริ่มการ์ด", small: "โหนดเล็ก", travel: "ทางเดิน (connector)", notable: "โหนดเด่น",
    confluence: "Confluence", keystone: "คีย์สโตน", socket: "ช่อง Inkstone" };
  const RADIUS = { start: 13, small: 4.2, travel: 3.4, notable: 8.5, confluence: 10, keystone: 11, socket: 7 };
  const CARD_START = { gravestroke: "start_might", inkwright: "start_arcana", vowkeeper: "start_spirit", swiftquill: "start_grace" };

  function mix(a, b) {
    const pa = [1, 3, 5].map((i) => parseInt(a.slice(i, i + 2), 16)), pb = [1, 3, 5].map((i) => parseInt(b.slice(i, i + 2), 16));
    return "#" + pa.map((v, i) => Math.round((v + pb[i]) / 2).toString(16).padStart(2, "0")).join("");
  }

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
      if (n.k === "start" || n.k === "keystone") return n.k === "start" ? AXCOL[ax[0]] : "#221c16";
      if (ax.length === 1) return AXCOL[ax[0]];
      if (ax.length === 2) return mix(AXCOL[ax[0]], AXCOL[ax[1]]);
      return "#6b6257";
    };
    const counts = R.counts;
    main.appendChild(S.el(`<p class="lead">ต้นไม้เต็ม <b>${R.nodes.length} จุด</b> จาก <code>data/build/tree.json</code> (สร้างด้วย <code>tools/build_tree/gen_tree.py</code>): โหนดเล็ก ${counts.small}, ทางเดิน ${counts.travel}, โหนดเด่น ${counts.notable}, Confluence ${counts.confluence}, คีย์สโตน ${counts.keystone}, ช่อง Inkstone ${counts.socket}, จุดเริ่ม ${counts.start} · เลื่อนลาก = แพน, ล้อเมาส์/สองนิ้ว = ซูม, กดโหนด = รายละเอียด + เส้นทางสั้นสุดจากการ์ดที่เลือก</p>`));
    const wrap = S.el(`<div class="split tree-full">
      <div class="fig">
        <div class="tree-tools">
          <label>การ์ด <select id="tf-card">${c.cards.map((cd) => `<option value="${cd.id}">${esc(cd.name)}</option>`).join("")}</select></label>
          <label>สี <select id="tf-col"><option value="axis">ตามแกน</option><option value="kind">ตามชนิด</option></select></label>
          <label>ค้นหา <input id="tf-q" type="search" placeholder="ชื่อ/ตะขอ" size="10"></label>
          <button type="button" data-z="1.4">＋</button><button type="button" data-z="0.7">－</button><button type="button" data-z="0">⤢</button>
        </div>
        <div class="tree-stage"></div>
        <div class="legend" id="tf-legend"></div>
      </div>
      <div class="panel" aria-live="polite"><p>กดโหนดบนต้นไม้</p></div></div>`);
    main.appendChild(wrap);
    const stage = wrap.querySelector(".tree-stage"), panel = wrap.querySelector(".panel");
    const selCard = wrap.querySelector("#tf-card"), selCol = wrap.querySelector("#tf-col"), q = wrap.querySelector("#tf-q");

    // ---- svg
    const xs = R.nodes.map((n) => n.x), ys = R.nodes.map((n) => n.y);
    const pad = 40, minX = Math.min(...xs) - pad, minY = Math.min(...ys) - pad;
    const W = Math.max(...xs) + pad - minX, H = Math.max(...ys) + pad - minY;
    let s = `<svg viewBox="${minX} ${minY} ${W} ${H}" width="100%" height="100%" role="img" aria-label="ต้นไม้วงกลมเต็ม 543 จุด" style="touch-action:none;display:block">`;
    s += `<g class="vp">`;
    // region labels
    const regC = {};
    R.nodes.forEach((n) => { (regC[n.r] = regC[n.r] || []).push(n); });
    s += `<g class="edges">` + R.edges.map(([a, b]) => {
      const A = byId[a], B = byId[b];
      return `<line data-e="${a}|${b}" x1="${A.x}" y1="${A.y}" x2="${B.x}" y2="${B.y}"/>`;
    }).join("") + `</g>`;
    s += `<g class="nodes">`;
    R.nodes.forEach((n) => {
      const r = RADIUS[n.k] || 4;
      const shape = n.k === "keystone" ? `<rect x="${n.x - r * 0.75}" y="${n.y - r * 0.75}" width="${r * 1.5}" height="${r * 1.5}" transform="rotate(45 ${n.x} ${n.y})"/>`
        : n.k === "socket" ? `<circle cx="${n.x}" cy="${n.y}" r="${r}" class="ring"/>`
        : `<circle cx="${n.x}" cy="${n.y}" r="${r}"/>`;
      s += `<g class="nd k-${n.k}" data-id="${n.id}" tabindex="-1">${shape}<title>${esc(n.n)}</title></g>`;
    });
    s += `</g><g class="labels">`;
    R.nodes.forEach((n) => {
      if (["notable", "confluence", "keystone", "start"].includes(n.k)) {
        s += `<text class="lb lb-${n.k}" x="${n.x}" y="${n.y + (RADIUS[n.k] || 4) + 9}" text-anchor="middle">${esc(n.n)}</text>`;
      }
    });
    Object.entries(R.regions).forEach(([rid, rg]) => {
      if (rg.kind === "connector" || !regC[rid]) return;
      // bridges cross the centre: label one spine half (its 3rd node) instead of the centroid
      const ns = rg.kind === "bridge" ? regC[rid].filter((n) => /_s3$/.test(n.id)).slice(0, 1) : regC[rid], cx = ns.reduce((a, n) => a + n.x, 0) / ns.length, cy = ns.reduce((a, n) => a + n.y, 0) / ns.length;
      s += `<text class="rg" x="${cx}" y="${rg.kind === "centre" ? cy - 175 : cy}" text-anchor="middle">${esc(rg.name)}</text>`;
    });
    s += `</g></g></svg>`;
    stage.innerHTML = s;
    const svg = stage.querySelector("svg"), vp = svg.querySelector(".vp");
    const nodeEl = {};
    svg.querySelectorAll("g.nd").forEach((g) => (nodeEl[g.dataset.id] = g));
    const edgeEl = {};
    svg.querySelectorAll("line[data-e]").forEach((l) => { edgeEl[l.dataset.e] = l; const [a, b] = l.dataset.e.split("|"); edgeEl[b + "|" + a] = l; });

    function paint() {
      const mode = selCol.value;
      R.nodes.forEach((n) => {
        const g = nodeEl[n.id], col = mode === "axis" ? colAxis(n) : KINDCOL[n.k];
        g.firstElementChild.setAttribute("fill", n.k === "socket" ? "#fffaf0" : col);
        g.firstElementChild.setAttribute("stroke", n.k === "socket" ? col : "#fffaf0");
      });
      const lg = mode === "axis"
        ? Object.entries(AXCOL).map(([a, col]) => `<span><i style="background:${col}"></i>${esc(S.axisName(a))}</span>`).join("") + `<span><i style="background:#6b6257"></i>ศูนย์กลาง</span><span>สีผสม = ลูกผสม/สะพาน</span>`
        : Object.entries(KINDCOL).map(([k, col]) => `<span><i style="background:${col}"></i>${KIND_TH[k]} (${counts[k] || 0})</span>`).join("");
      wrap.querySelector("#tf-legend").innerHTML = lg + `<span>◆ คีย์สโตน ○ ช่อง Inkstone ● โหนดเด่น · เส้นหนา = เส้นทางสั้นสุด</span>`;
    }

    // ---- shortest path (BFS, other starts are walls) like logic/build/tree.gd
    function bfs(start) {
      const dist = { [start]: 0 }, par = { [start]: null }, qu = [start];
      while (qu.length) {
        const cur = qu.shift();
        for (const nb of adj[cur]) {
          if (nb in dist || byId[nb].k === "start") continue;
          dist[nb] = dist[cur] + 1; par[nb] = cur; qu.push(nb);
        }
      }
      return { dist, par };
    }
    let cache = {};
    const bfsOf = (card) => (cache[card] = cache[card] || bfs(CARD_START[card]));
    let selected = null;
    function highlight(id) {
      svg.querySelectorAll(".on").forEach((e) => e.classList.remove("on"));
      svg.querySelectorAll(".sel").forEach((e) => e.classList.remove("sel"));
      if (!id) return null;
      nodeEl[id].classList.add("sel");
      const b = bfsOf(selCard.value);
      if (!(id in b.dist)) return null;
      const path = [];
      let cur = id;
      while (cur) { path.push(cur); nodeEl[cur].classList.add("on"); const p = b.par[cur]; if (p) edgeEl[cur + "|" + p].classList.add("on"); cur = p; }
      return path.reverse();
    }

    function attrLine(at) {
      return Object.entries(at || {}).map(([a, v]) => `+${v} ${a[0].toUpperCase() + a.slice(1)}`).join(", ");
    }
    function show(id) {
      selected = id;
      const n = byId[id];
      const path = highlight(id);
      const cardName = c.cards.find((x) => x.id === selCard.value).name;
      const ax = axesOf(n);
      let h = `<h3>${n.k === "keystone" ? "◆ " : ""}${esc(n.n)}</h3><p><span class="id">${esc(n.id)}</span> · ${esc(KIND_TH[n.k] || n.k)}${n.ro ? " · " + esc(n.ro) : ""} ${ax.length < 4 ? ax.map(S.axisChip).join(" ") : ""}</p>`;
      h += `<p style="font-size:12.5px">ภูมิภาค <b>${esc((R.regions[n.r] || {}).name || n.r)}</b>${n.cl ? " · กลุ่ม " + esc(n.cl) : ""}</p>`;
      if (n.at) h += `<p><b>ค่าแกน:</b> ${esc(attrLine(n.at))}${n.ch ? ` <small>(หรือเลือก +${n.ch.value} ของ ${n.ch.from.join("/")} อย่างเดียว)</small>` : ""}</p>`;
      if (n.m && n.m.length) h += `<p><b>ค่า:</b><br>${n.m.map(esc).join("<br>")}</p>`;
      if (n.tx) h += `<p style="font-size:12.5px">${esc(n.tx)}</p>`;
      if (n.pr) h += `<p style="font-size:12.5px"><b>ราคา:</b> ${esc(n.pr)}</p>`;
      if (n.lp) h += `<p style="font-size:12.5px"><b>วงจรใหม่:</b> ${esc(n.lp)}</p>`;
      if ((n.c && n.c.length) || (n.p && n.p.length)) h += `<p>กิน ${S.hooks(n.c)} → ให้ ${S.hooks(n.p)}</p>`;
      if (n.rq) h += `<p style="font-size:12.5px"><b>ต้องมีแต้ม:</b> ${Object.entries(n.rq).map(([a, v]) => `${v} ใน ${S.axisName(a)}`).join(" + ")}</p>`;
      if (n.w) h += `<p style="font-size:12.5px"><b>อาวุธ:</b> ${n.w.map(esc).join(", ")}${n.g ? " (grip " + esc(n.g) + ")" : ""}</p>`;
      if (n.rad) h += `<p style="font-size:12.5px"><b>รัศมี 3 ขั้น:</b> ${n.rad.length} โหนด</p>`;
      if (path) {
        const at = {};
        path.forEach((pid) => Object.entries(byId[pid].at || {}).forEach(([a, v]) => (at[a] = (at[a] || 0) + v)));
        const kinds = {};
        path.slice(1).forEach((pid) => (kinds[byId[pid].k] = (kinds[byId[pid].k] || 0) + 1));
        h += `<h4>เส้นทางสั้นสุดจาก ${esc(cardName)}: <b>${path.length - 1}</b> แต้ม</h4><p style="font-size:12px">${Object.entries(kinds).map(([k, v]) => `${KIND_TH[k] || k} ${v}`).join(", ")} · ได้ค่าแกน ${esc(attrLine(at)) || "-"}</p>`;
        h += `<details><summary>รายการโหนดบนเส้นทาง</summary><ol style="font-size:12px;padding-left:18px">${path.slice(1).map((pid) => `<li><a href="#" data-n="${pid}">${esc(byId[pid].n)}</a></li>`).join("")}</ol></details>`;
      } else {
        h += `<p>ไปไม่ถึงจาก ${esc(cardName)}</p>`;
      }
      h += `<h4>เชื่อมกับ</h4><p style="font-size:12.5px">${adj[id].map((nb) => `<a href="#" data-n="${nb}">${esc(byId[nb].n)}</a>`).join(" · ")}</p>`;
      panel.innerHTML = h;
      panel.querySelectorAll("[data-n]").forEach((a) => a.addEventListener("click", (e) => { e.preventDefault(); show(a.dataset.n); }));
      panel.scrollTop = 0;
    }

    // ---- zoom / pan (viewBox-free: transform the viewport group)
    let k = 1, tx = 0, ty = 0;
    const apply = () => vp.setAttribute("transform", `translate(${tx} ${ty}) scale(${k})`) || svg.classList.toggle("zoomed", k > 1.8);
    const toSvg = (cx, cy) => { const p = svg.createSVGPoint(); p.x = cx; p.y = cy; return p.matrixTransform(svg.getScreenCTM().inverse()); };
    function zoomAt(f, px, py) {
      const nk = Math.max(0.6, Math.min(12, k * f));
      tx = px - (px - tx) * (nk / k); ty = py - (py - ty) * (nk / k); k = nk; apply();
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
        if (Math.abs(dx) + Math.abs(dy) > 1.5 || moved) { moved = true; tx += dx; ty += dy; apply(); }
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
    svg.addEventListener("click", (e) => {
      if (moved) return;
      const g = e.target.closest("g.nd");
      if (g) show(g.dataset.id);
    });
    wrap.querySelectorAll("[data-z]").forEach((b) => b.addEventListener("click", () => {
      const f = parseFloat(b.dataset.z);
      if (f === 0) { k = 1; tx = 0; ty = 0; apply(); return; }
      zoomAt(f, minX + W / 2, minY + H / 2);
    }));
    selCol.addEventListener("change", paint);
    selCard.addEventListener("change", () => { if (selected) show(selected); });
    q.addEventListener("input", () => {
      const t = q.value.trim().toLowerCase();
      R.nodes.forEach((n) => nodeEl[n.id].classList.toggle("hit", !!t && (n.n.toLowerCase().includes(t) || n.id.includes(t) || (n.c || []).concat(n.p || []).includes(t))));
      svg.classList.toggle("searching", !!t);
    });
    paint();

    // ---- measured path-cost table (real graph)
    const regs = Object.entries(R.regions).filter(([, r]) => r.kind !== "connector");
    main.appendChild(S.el(`<h3>ค่าเดินจริงบนกราฟ (แต้มจากจุดเริ่มถึงโหนดเด่นแรกของแต่ละภูมิภาค)</h3>`));
    main.appendChild(S.el(`<div class="tablewrap"><table><thead><tr><th>การ์ด</th>${regs.map(([, r]) => `<th>${esc(r.name)}</th>`).join("")}</tr></thead><tbody>${
      Object.entries(R.path_costs).map(([card, row]) => `<tr><td>${esc((c.cards.find((x) => x.id === card) || {}).name || card)}</td>${regs.map(([rid]) => `<td class="num" title="เข้า ${row[rid].entry} / โหนดเด่น ${row[rid].notable} / คีย์สโตน ${row[rid].keystone}">${row[rid].notable}</td>`).join("")}</tr>`).join("")
    }</tbody></table></div><p class="src">วัดด้วย BFS บน data/build/tree.json (จุดเริ่มอื่นเป็นกำแพง) แถบออกแบบ: แกนตัวเอง ~5, ลูกผสมข้างบ้าน ~10, ศูนย์กลาง ~11, แกนตรงข้าม ~18, ลูกผสมไกล ~22 (±2) ล็อกด้วย tests/test_build_tree.gd</p>`));
    main.appendChild(S.el(`<details><summary>Inkstones (${c.tree.inkstones.length}) และช่อง ${counts.socket} ช่อง</summary><ul>${c.tree.inkstones.map((x) => `<li><b>${esc(x.name)}</b> <code>${esc(x.id)}</code>: ${esc(x.transform)} <i>(${esc(x.example)})</i></li>`).join("")}</ul></details>`));
    main.appendChild(S.el(`<details><summary>ค่าแกนต่อโหนด / กติกาโหนด (เอกสาร)</summary>${S.md(c.tree.md.rules)}</details>`));
    const start = arg && byId[arg] ? arg : "start_might";
    show(start);
  };
})();
