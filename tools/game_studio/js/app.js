// zorx Game Studio: app shell. Loads sections.json (the registry) + catalog.json (extract.py output), builds one tab
// per live section and a "coming soon" tile per planned one. Read-only: nothing here writes data.
(function () {
  "use strict";
  const S = (window.Studio = { cat: null, reg: null, views: {}, state: {} });

  // ------------------------------------------------------------ helpers
  const esc = (s) => String(s == null ? "" : s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  S.esc = esc;
  S.get = (o, path) => path.split(".").reduce((a, k) => (a == null ? a : a[k]), o);
  S.el = (html) => { const t = document.createElement("template"); t.innerHTML = html.trim(); return t.content.firstElementChild; };
  S.axisName = (id) => (S.cat.axes.find((a) => a.id === id) || { name: id }).name;
  S.axisOfAttr = { Weight: "might", Wit: "arcana", Heart: "spirit", Flick: "grace" };
  S.cardName = (id) => (S.cat.cards.find((c) => c.id === id) || { name: id }).name;
  S.hook = (id) => S.hookMap[id];
  S.axisChip = (id) => id ? `<span class="ax ax-${esc(id)}">${esc(S.axisName(id))}</span>` : "";
  S.statusChip = (st) => st === "data"
    ? `<span class="st st-data" title="อยู่ใน data/ ของเกมแล้ว (Phase 0)">ในเกม</span>`
    : `<span class="st st-design" title="design only / ยังไม่อยู่ในเกม: มีแค่ในเอกสารออกแบบ">แบบ</span>`;
  S.hookChip = (id, sel) => {
    const h = S.hook(id);
    if (!h) return `<span class="tag">${esc(id)}</span>`;
    const ax = h.axis && h.axis !== "shared" ? h.axis : "shared";
    const col = ax === "shared" ? "var(--shared)" : `var(--${ax})`;
    return `<a class="hk k-${h.kind}${sel ? " sel" : ""}" style="color:${col}" href="#hooks/${esc(id)}" title="${esc(h.kind)}: ${esc(h.desc)}"><span>${esc(id)}</span></a>`;
  };
  S.hooks = (arr) => (arr || []).map((h) => S.hookChip(h)).join("");
  // build-system icons (review copies in img/icons; missing ones draw a placeholder frame in CSS)
  S.iconImg = (ic, px, name, eager) => {
    if (!ic) return "";
    if (ic.missing || !ic.files || !ic.files[String(px)]) {
      return `<span class="icon-ph fr-${esc(ic.frame || "attack")}" style="--px:${px}px" title="ยังไม่มีไอคอน (placeholder)"><i></i></span>`;
    }
    return `<img class="icon" width="${px}" height="${px}" loading="${eager ? "eager" : "lazy"}" src="${esc(ic.files[String(px)])}" alt="${esc(name || "")}">`;
  };
  S.iconNote = (ic) => ic && !ic.missing
    ? `<span class="st st-review" title="ไอคอนชุดตรวจ ยังไม่อนุมัติเข้าเกม">review · ยังไม่อนุมัติเข้าเกม</span>`
    : `<span class="st st-design">ยังไม่มีไอคอน</span>`;
  S.tags = (arr) => (arr || []).map((t) => `<span class="tag">${esc(t)}</span>`).join("");

  // tiny markdown (headings, tables, fenced code, lists, quotes, paragraphs; **bold**, `code`)
  S.md = function (src) {
    if (!src) return "";
    const inline = (s) => esc(s).replace(/`([^`]+)`/g, (m, c) => S.hookMap[c] ? S.hookChip(c) : `<code>${c}</code>`)
      .replace(/\*\*(.+?)\*\*/g, "<b>$1</b>").replace(/~~(.+?)~~/g, "<s>$1</s>");
    const lines = src.split(/\r?\n/);
    let out = "", i = 0;
    while (i < lines.length) {
      const l = lines[i];
      if (/^```/.test(l)) {
        let j = i + 1, buf = [];
        while (j < lines.length && !/^```/.test(lines[j])) buf.push(lines[j++]);
        out += `<pre>${esc(buf.join("\n"))}</pre>`; i = j + 1; continue;
      }
      let m = l.match(/^(#{1,6})\s+(.*)/);
      if (m) { const lv = Math.min(6, m[1].length + 1); out += `<h${lv}>${inline(m[2])}</h${lv}>`; i++; continue; }
      if (/^\|/.test(l) && i + 1 < lines.length && /^\|[\s\-:|]+\|\s*$/.test(lines[i + 1])) {
        const row = (s) => s.trim().replace(/^\||\|$/g, "").split("|").map((c) => c.trim());
        const head = row(l); let j = i + 2, body = "";
        while (j < lines.length && /^\|/.test(lines[j])) body += "<tr>" + row(lines[j++]).map((c) => `<td>${inline(c)}</td>`).join("") + "</tr>";
        out += `<div class="tablewrap"><table><thead><tr>${head.map((h) => `<th>${inline(h)}</th>`).join("")}</tr></thead><tbody>${body}</tbody></table></div>`;
        i = j; continue;
      }
      if (/^\s*([-*]|\d+\.)\s+/.test(l)) {
        const ordered = /^\s*\d+\./.test(l); let j = i, items = [];
        while (j < lines.length && (/^\s*([-*]|\d+\.)\s+/.test(lines[j]) || (/^\s{2,}\S/.test(lines[j]) && items.length))) {
          if (/^\s*([-*]|\d+\.)\s+/.test(lines[j])) items.push(lines[j].replace(/^\s*([-*]|\d+\.)\s+/, ""));
          else items[items.length - 1] += " " + lines[j].trim();
          j++;
        }
        out += (ordered ? "<ol>" : "<ul>") + items.map((x) => `<li>${inline(x)}</li>`).join("") + (ordered ? "</ol>" : "</ul>");
        i = j; continue;
      }
      if (/^>\s?/.test(l)) {
        let j = i, buf = [];
        while (j < lines.length && /^>\s?/.test(lines[j])) buf.push(lines[j++].replace(/^>\s?/, ""));
        out += `<blockquote class="note">${inline(buf.join(" "))}</blockquote>`; i = j; continue;
      }
      if (!l.trim() || /^---+$/.test(l.trim())) { i++; continue; }
      let j = i, buf = [];
      while (j < lines.length && lines[j].trim() && !/^(#|\||```|>|\s*([-*]|\d+\.)\s)/.test(lines[j])) buf.push(lines[j++]);
      if (!buf.length) { buf.push(lines[j++]); }
      out += `<p>${inline(buf.join(" "))}</p>`; i = j;
    }
    return `<div class="md">${out}</div>`;
  };

  // ------------------------------------------------------------ generic table (registry-driven)
  function fmtCell(col, v, row) {
    switch (col.type) {
      case "id": return `<span class="nm">${esc(v)}</span><span class="id">${esc(row.id || "")}</span>`;
      case "status": return S.statusChip(v);
      case "hooks": return S.hooks(v);
      case "tags": return S.tags(Array.isArray(v) ? v : v ? [v] : []);
      case "attr": return v ? `<span class="ax ax-${esc(v.axis)}">${esc(v.attr)} ${esc(v.value)}</span>` : "-";
      case "axisattr": return v ? `<span class="ax ax-${esc(S.axisOfAttr[v] || "shared")}">${esc(v)}</span>` : "-";
      case "axiscell": return v ? `<span class="c-${esc(col.axis)}">${esc(v)}</span>` : "-";
      case "axes": return (v || []).map(S.axisChip).join(" ");
      case "card": return `<span class="ax ax-${esc((S.cat.cards.find((c) => c.id === v) || {}).axis)}">${esc(S.cardName(v))}</span>`;
      case "bool": return v ? "ใช่" : "";
      case "num": return v == null ? "" : esc(v);
      case "costs": return Array.isArray(v) ? v.map((x, i) => `<span class="c-${["might", "arcana", "spirit", "grace"][i]}">${x}</span>`).join(" / ") : "";
      case "chain": return S.chain(v);
      case "json": return `<code>${esc(JSON.stringify(v))}</code>`;
      case "icon": return S.iconImg(v, 48, row.name);
      default: return Array.isArray(v) ? esc(v.join(", ")) : typeof v === "object" && v ? `<code>${esc(JSON.stringify(v))}</code>` : esc(v == null ? "" : v);
    }
  }
  S.chain = (steps) => `<span class="chain">${(steps || []).map((s, i) =>
    (i === 0 ? S.hookChip(s.in) : "") + `<span class="arrow">→</span><span class="pc">${esc(s.piece)}</span><span class="arrow">→</span>` + S.hookChip(s.out)
  ).join("")}<span class="arrow" title="loop closes">↺</span></span>`;

  function filterValues(rows, key) {
    const set = new Map();
    rows.forEach((r) => {
      let v = S.get(r, key);
      (Array.isArray(v) ? v : [v]).forEach((x) => { if (x !== undefined && x !== null && x !== "") set.set(String(x), (set.get(String(x)) || 0) + 1); });
    });
    return [...set.entries()].sort((a, b) => a[0].localeCompare(b[0], undefined, { numeric: true }));
  }
  function autoColumns(rows) {
    const keys = [];
    rows.slice(0, 40).forEach((r) => Object.keys(r).forEach((k) => { if (!keys.includes(k)) keys.push(k); }));
    return keys.slice(0, 12).map((k) => ({ key: k, th: k, type: k === "id" ? "text" : "auto" }));
  }

  S.renderTable = function (host, sec, rows, opts) {
    opts = opts || {};
    const cols = sec.columns || autoColumns(rows);
    const filters = sec.filters || (sec.auto_columns ? [{ key: "_search", th: "ค้นหา", type: "search" }] : []);
    const st = (S.state[sec.id] = S.state[sec.id] || { f: {}, sort: null, open: {} });
    host.innerHTML = `<div class="filters"></div><div class="tablewrap"><table><thead><tr>${cols.map((c, i) => `<th data-i="${i}" tabindex="0">${esc(c.th)}</th>`).join("")}</tr></thead><tbody></tbody></table></div>`;
    const fbox = host.querySelector(".filters");
    filters.forEach((f) => {
      if (f.type === "search") {
        const lab = S.el(`<label>${esc(f.th)}<input type="search" placeholder="ชื่อ, id, ข้อความ..." value="${esc(st.f._search || "")}"></label>`);
        lab.querySelector("input").addEventListener("input", (e) => { st.f._search = e.target.value; draw(); });
        fbox.appendChild(lab);
      } else {
        const vals = filterValues(rows, f.key);
        const lab = S.el(`<label>${esc(f.th)}<select><option value="">ทั้งหมด</option>${vals.map(([v, n]) => `<option value="${esc(v)}">${esc(v === "true" ? "ใช่" : v === "false" ? "ไม่" : v)} (${n})</option>`).join("")}</select></label>`);
        const sel = lab.querySelector("select"); sel.value = st.f[f.key] || "";
        sel.addEventListener("change", (e) => { st.f[f.key] = e.target.value; draw(); });
        fbox.appendChild(lab);
      }
    });
    if (filters.length) {
      const reset = S.el(`<button type="button">ล้างตัวกรอง</button>`);
      reset.onclick = () => { st.f = {}; S.renderTable(host, sec, rows, opts); };
      fbox.appendChild(reset);
    }
    const count = S.el(`<span class="count"></span>`); fbox.appendChild(count);
    host.querySelectorAll("th").forEach((th) => {
      const go = () => { const i = +th.dataset.i; st.sort = st.sort && st.sort.i === i ? { i, dir: -st.sort.dir } : { i, dir: 1 }; draw(); };
      th.onclick = go; th.onkeydown = (e) => { if (e.key === "Enter") go(); };
    });
    const tb = host.querySelector("tbody");
    function match(r) {
      for (const [k, v] of Object.entries(st.f)) {
        if (!v) continue;
        if (k === "_search") { if (!JSON.stringify(r).toLowerCase().includes(v.toLowerCase())) return false; continue; }
        const x = S.get(r, k);
        if (Array.isArray(x) ? !x.map(String).includes(v) : String(x) !== v) return false;
      }
      return true;
    }
    function draw() {
      let list = rows.filter(match);
      if (st.sort) {
        const c = cols[st.sort.i];
        list = list.slice().sort((a, b) => {
          const x = S.get(a, c.key), y = S.get(b, c.key);
          const nx = +x, ny = +y;
          const r = !isNaN(nx) && !isNaN(ny) && x !== "" && y !== "" ? nx - ny : JSON.stringify(x ?? "").localeCompare(JSON.stringify(y ?? ""), undefined, { numeric: true });
          return r * st.sort.dir;
        });
      }
      count.textContent = `แสดง ${list.length} / ${rows.length}`;
      let html = "", lastGroup = null;
      list.forEach((r, idx) => {
        if (sec.group_by && !st.sort) {
          const g = S.get(r, sec.group_by);
          if (g !== lastGroup) { const n = list.filter((x) => S.get(x, sec.group_by) === g).length; html += `<tr class="grp"><td colspan="${cols.length}">${esc(g)} (${n})</td></tr>`; lastGroup = g; }
        }
        const key = r.id || idx;
        html += `<tr class="row" data-k="${esc(key)}">${cols.map((c) => `<td class="${c.type === "num" ? "num" : ""}">${fmtCell(c, S.get(r, c.key), r)}</td>`).join("")}</tr>`;
        if (st.open[key]) html += `<tr class="detail"><td colspan="${cols.length}">${detail(r)}</td></tr>`;
      });
      tb.innerHTML = html || `<tr><td colspan="${cols.length}">ไม่มีแถวที่ตรงตัวกรอง</td></tr>`;
      tb.querySelectorAll("tr.row").forEach((tr) => tr.addEventListener("click", (e) => {
        if (e.target.closest("a")) return;
        st.open[tr.dataset.k] = !st.open[tr.dataset.k]; draw();
      }));
    }
    function detail(r) {
      const keys = sec.detail || Object.keys(r);
      const big = r.icon ? `<div class="icon-detail">${S.iconImg(r.icon, 128, r.name)}${S.iconNote(r.icon)}</div>` : "";
      return big + `<dl class="kv">${keys.map((k) => {
        const v = S.get(r, k);
        if (v === undefined || v === null || v === "" || (Array.isArray(v) && !v.length)) return "";
        let s = Array.isArray(v) ? (k === "skills_usable" ? S.tags(v) : esc(v.join(", "))) : typeof v === "object" ? `<code>${esc(JSON.stringify(v))}</code>` : esc(v === true ? "ใช่" : v === false ? "ไม่" : v);
        return `<dt>${esc(k)}</dt><dd>${s}</dd>`;
      }).join("")}</dl>`;
    }
    draw();
  };

  // ------------------------------------------------------------ shell
  function sourceLine(sec) {
    return `<p class="src">แหล่งข้อมูล (data first, then docs): ${(sec.sources || []).map((s) => `<code>${esc(s)}</code>`).join(" · ")}</p>`;
  }
  S.sourceLine = sourceLine;

  function renderSection(sec, arg) {
    const main = document.getElementById("main");
    main.innerHTML = "";
    const head = S.el(`<div><h2>${esc(sec.th)} <small style="color:var(--ink-3);font-weight:400">${esc(sec.en)}</small></h2>${sourceLine(sec)}</div>`);
    main.appendChild(head);
    if (sec.status === "soon") {
      const rows = S.get(S.cat, sec.dataset) || [];
      main.appendChild(S.el(`<div class="note"><b>เร็วๆ นี้ (coming soon)</b> ส่วนนี้ยังไม่ได้ออกแบบหน้าจอ ด้านล่างคือข้อมูลจริงในเกมตอนนี้ (${rows.length} แถว) แบบอ่านอย่างเดียว ยังไม่ผูกกับระบบบิลด์ใหม่</div>`));
      const host = document.createElement("div"); main.appendChild(host);
      S.renderTable(host, sec, rows);
      return;
    }
    if (sec.renderer === "table") {
      const rows = S.get(S.cat, sec.dataset) || [];
      const host = document.createElement("div"); main.appendChild(host);
      if (S.views[sec.id + "_intro"]) S.views[sec.id + "_intro"](head);
      S.renderTable(host, sec, rows);
      if (sec.extra) {
        const ex = S.get(S.cat, sec.extra.dataset) || [];
        if (ex.length) {
          main.appendChild(S.el(`<h3>${esc(sec.extra.th)} <small style="color:var(--ink-3);font-weight:400">${esc(sec.extra.en)}</small></h3>`));
          main.appendChild(S.el(`<p class="src">ของทดสอบ Phase 0 ที่ใช้ทดลองโค้ด <code>logic/build/</code> เท่านั้น ไม่ใช่เนื้อหาเกม</p>`));
          const h2 = document.createElement("div"); main.appendChild(h2);
          S.renderTable(h2, { id: sec.id + "_extra", auto_columns: true }, ex);
        }
      }
      return;
    }
    const fn = S.views[sec.renderer];
    if (fn) fn(main, sec, arg); else main.appendChild(S.el(`<p class="warn">no renderer: ${esc(sec.renderer)}</p>`));
  }

  function route() {
    const h = decodeURIComponent(location.hash.replace(/^#/, "")) || "overview";
    const [id, arg] = h.split("/");
    const sec = S.reg.sections.find((s) => s.id === id) || S.reg.sections[0];
    document.querySelectorAll("nav.tabs button").forEach((b) => b.setAttribute("aria-selected", b.dataset.id === sec.id ? "true" : "false"));
    const btn = document.querySelector(`nav.tabs button[data-id="${sec.id}"]`);
    if (btn && btn.scrollIntoView) btn.scrollIntoView({ block: "nearest", inline: "nearest" });
    renderSection(sec, arg);
    document.title = `zorx Game Studio · ${sec.en}`;
  }
  S.go = (hash) => { if (location.hash === "#" + hash) route(); else location.hash = hash; };

  async function boot() {
    try {
      const [reg, cat] = await Promise.all([
        fetch("sections.json", { cache: "no-store" }).then((r) => r.json()),
        fetch("catalog.json", { cache: "no-store" }).then((r) => r.json()),
      ]);
      S.reg = reg; S.cat = cat;
      S.hookMap = Object.fromEntries(cat.grammar.hooks.map((h) => [h.id, h]));
      const nav = document.getElementById("tabs");
      reg.sections.forEach((s) => {
        const b = S.el(`<button type="button" role="tab" data-id="${esc(s.id)}" class="${s.status === "soon" ? "soon" : ""}">${esc(s.th)}<small>${esc(s.en)}</small></button>`);
        b.onclick = () => S.go(s.id);
        nav.appendChild(b);
      });
      const c = cat.counts;
      document.getElementById("meta").textContent =
        `สกิล ${c.skills} · รูน ${c.runes} · ตะขอ ${c.hooks} · วงจร ${c.engines} · คีย์สโตน ${c.keystones} · อ่านอย่างเดียว · สร้างจาก extract.py`;
      window.addEventListener("hashchange", route);
      route();
    } catch (e) {
      document.getElementById("main").innerHTML = `<p class="warn">โหลดข้อมูลไม่ได้: ${esc(e.message)}. เปิดผ่าน http server (ดู README.md) และรัน <code>python tools/game_studio/extract.py</code> ก่อน</p>`;
      throw e;
    }
  }
  document.addEventListener("DOMContentLoaded", boot);
})();
