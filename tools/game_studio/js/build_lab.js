// zorx Game Studio: BUILD LAB view (renderer "build_lab"). Read-only: shows the latest headless fight-sim results
// (tools/balance/build_lab.gd -> build/build_lab/results.json -> extract.py -> build_lab.json). The studio is static,
// so "run a sim" = a ready command line to copy; the page never runs Godot.
(function () {
  "use strict";
  const S = window.Studio;
  const esc = (s) => S.esc(s);
  const PIE = ["#b3261e", "#4b3fa8", "#2f7a3e", "#a8740a", "#5b5348", "#c2185b", "#00838f", "#7b5e2a", "#6a1b9a", "#9e9d24"];
  const f0 = (x) => (x == null || x < 0 ? "-" : Math.round(x).toLocaleString());
  const f2 = (x) => (x == null ? "-" : (+x).toFixed(2));
  const pct = (x) => (x == null ? "-" : Math.round(100 * x) + "%");
  let LAB = null;

  async function load() {
    if (LAB) return LAB;
    LAB = await fetch("build_lab.json", { cache: "no-store" }).then((r) => r.json());
    return LAB;
  }

  function ratioCell(r) {
    const cls = r > 1.5 ? "hi" : r < 0.6 ? "lo" : "";
    return `<td class="num lab-r ${cls}">${f2(r)}</td>`;
  }

  // ---- pie (SVG) of a {label: value} map, top 9 + "other"
  function pie(map, title) {
    const items = Object.entries(map || {}).filter(([, v]) => v > 0).sort((a, b) => b[1] - a[1]);
    const total = items.reduce((s, [, v]) => s + v, 0);
    if (!total) return `<div class="lab-pie"><b>${esc(title)}</b><p class="src">ไม่มีข้อมูล</p></div>`;
    const top = items.slice(0, 9);
    const rest = items.slice(9).reduce((s, [, v]) => s + v, 0);
    if (rest > 0) top.push(["อื่นๆ", rest]);
    let a = -Math.PI / 2, svg = `<svg viewBox="-1.05 -1.05 2.1 2.1" width="150" height="150" role="img" aria-label="${esc(title)}">`;
    top.forEach(([k, v], i) => {
      const da = (v / total) * Math.PI * 2;
      const x1 = Math.cos(a), y1 = Math.sin(a), x2 = Math.cos(a + da), y2 = Math.sin(a + da);
      svg += da >= Math.PI * 2 - 1e-6
        ? `<circle r="1" fill="${PIE[i % PIE.length]}"/>`
        : `<path d="M0,0 L${x1},${y1} A1,1 0 ${da > Math.PI ? 1 : 0} 1 ${x2},${y2} Z" fill="${PIE[i % PIE.length]}" stroke="var(--paper)" stroke-width=".02"><title>${esc(k)} ${Math.round((100 * v) / total)}%</title></path>`;
      a += da;
    });
    svg += "</svg>";
    const leg = top.map(([k, v], i) => `<li><i style="background:${PIE[i % PIE.length]}"></i>${esc(k)} <span>${Math.round((100 * v) / total)}%</span></li>`).join("");
    return `<div class="lab-pie"><b>${esc(title)}</b><div class="lab-pie-row">${svg}<ul>${leg}</ul></div></div>`;
  }

  // damage by source -> by skill (skill ids + dot:skill:x folded into x) and by rune / tree / basic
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
      if (k === "basic") out.basic += v;
      else if (k.startsWith("dot:")) out.DoT += v;
      else if (k.startsWith("rune:")) out.rune += v;
      else if (k.startsWith("tree:")) out.tree += v;
      else out.skill += v;
    }
    return out;
  }

  function cmd(id, scen) {
    const sc = (LAB.scenarios && scen) ? scen : "";
    const zone = sc ? sc.split("_")[0] : "orc";
    const kind = sc ? sc.split("_")[1] : "boss";
    return `godot --headless --path . --script res://tools/balance/build_lab.gd -- --build=${id} --zone=${zone} --kind=${kind} --seeds=10 --out=build/build_lab/one`;
  }

  // ---- drill-down of one build
  function drill(host, id, scen) {
    const rows = LAB.rows.filter((r) => r.id === id);
    if (!rows.length) { host.innerHTML = `<p class="warn">ไม่มีบิลด์ ${esc(id)}</p>`; return; }
    const r = rows.find((x) => x.scenario === scen) || rows.find((x) => x.intended) || rows[0];
    const loop = LAB.loops[id] || [];
    const sk = LAB.skills[id] || [];
    let h = `<h3>${esc(r.name)} <small class="src">${esc(id)} · ${esc(S.cardName(r.card))} · ${esc(r.weapon)} · gear ${esc(r.gear)} · tree ${LAB.trees[id] || "?"} แต้ม</small></h3>`;
    h += `<div class="filters"><label>ฉาก (scenario)<select id="lab-dscen">${rows.map((x) => `<option value="${esc(x.scenario)}" ${x.scenario === r.scenario ? "selected" : ""}>${esc(x.scenario)}${x.intended ? " (ฉากหลัก)" : ""}</option>`).join("")}</select></label></div>`;
    h += `<p>สกิล: ${sk.map((s) => `<span class="tag">${esc(s.id)}${s.runes.length ? " + " + s.runes.map((x) => esc(x.id)).join(", ") : ""}</span>`).join(" ")}</p>`;
    h += `<div class="grid lab-kpi">
      <div class="card"><div class="big">${f0(r.dps)}</div>DPS ฮีโร่บิลด์ (×${f2(r.dps_ratio)} ของมัธยฐานฉาก)</div>
      <div class="card"><div class="big">${r.ttk > 0 ? (+r.ttk).toFixed(1) + " s" : "ไม่ชนะ"}</div>เวลาเคลียร์ (มัธยฐาน) · ชนะ ${pct(r.win_rate)}</div>
      <div class="card"><div class="big">${f0(r.taken)}</div>ดาเมจที่รับ (ต่อไฟต์) · ตาย ${r.deaths}/${r.seeds}</div>
      <div class="card"><div class="big">${pct(r.share)}</div>สัดส่วนดาเมจในทีม 3 คน</div>
    </div>`;
    if (loop.length) {
      h += `<h4>วงจร (loop) ${r.loop_rate > 0 ? `<span class="st st-data">ปิดวงได้ ${pct(r.loop_rate)} ของไฟต์</span>` : `<span class="st st-design">ไม่ปิดวงในฉากนี้</span>`}</h4><div class="chain lab-loop">`;
      loop.forEach((st, i) => {
        const key = `${st.layer}:${st.id}:${st.in}>${st.out}`;
        const n = (r.loop_steps || {})[key] || 0;
        h += `${i ? '<span class="arrow">→</span>' : ""}<span class="lab-step ${n > 0 ? "ok" : "no"}" title="ครั้งต่อไฟต์">${S.hookChip(st.in)} <b>${esc(st.id)}</b> <span class="pc">${esc(st.layer)}</span> ${S.hookChip(st.out)} <span class="n">${(+n).toFixed(1)}</span></span>`;
      });
      h += `<span class="arrow">↺</span></div>`;
    }
    h += `<div class="lab-pies">${pie(bySkill(r.by_source), "ดาเมจตามสกิล / รูน / โหนด")}${pie(byLayer(r.by_source), "ดาเมจตามชั้น (skill / rune / tree / basic / DoT)")}${pie(r.casts, "จำนวนร่าย (casts)")}</div>`;
    // hook flow
    const hooks = Array.from(new Set([...Object.keys(r.produced || {}), ...Object.keys(r.consumed || {})])).sort();
    const mx = Math.max(1, ...hooks.map((k) => Math.max(r.produced[k] || 0, r.consumed[k] || 0)));
    h += `<h4>การไหลของตะขอ (ต่อไฟต์ ทั้งทีม): ผลิต / ใช้</h4><div class="tablewrap"><table class="lab-hooks"><thead><tr><th>ตะขอ</th><th class="num">ผลิต</th><th class="num">ใช้</th><th>แถบ</th></tr></thead><tbody>`;
    hooks.forEach((k) => {
      const p = r.produced[k] || 0, c = r.consumed[k] || 0;
      h += `<tr><td>${S.hookChip(k)}</td><td class="num">${f0(p)}</td><td class="num">${f0(c)}</td><td><span class="bar p" style="width:${(100 * p) / mx}%"></span><span class="bar c" style="width:${(100 * c) / mx}%"></span></td></tr>`;
    });
    h += `</tbody></table></div>`;
    const tr = Object.entries(r.triggers || {});
    h += `<h4>ทริกเกอร์ (ต่อไฟต์)</h4><p>${tr.length ? tr.map(([k, v]) => `<span class="tag">${esc(k)} × ${(+v).toFixed(1)}</span>`).join(" ") : "ไม่มีสกิลทริกเกอร์"} · พลังงานจากการร่ายที่ถูกทริกเกอร์ถูกปฏิเสธ (กฎห้ามต่อโซ่) ${r.trigger_rejected || 0} ครั้งรวม</p>`;
    const links = Object.entries(r.links || {}).sort((a, b) => b[1] - a[1]).slice(0, 40);
    h += `<details><summary>ลิงก์ของชิ้นที่ทำงาน (ชิ้น:กิน&gt;ให้, ครั้งต่อไฟต์) ${links.length} อันดับแรก</summary><p>${links.map(([k, v]) => `<span class="tag">${esc(k)} ${(+v).toFixed(1)}</span>`).join(" ")}</p></details>`;
    const un = (LAB.unmet || {})[`${id}@band${{ goblin: 1, pyramid: 2, orc: 3, grove: 4 }[r.scenario.split("_")[0]]}`] || [];
    if (un.length) h += `<p class="note"><b>ค่าแกน/เงื่อนไขไม่ถึง (ลานฝึก: ยังสู้ได้)</b> ${un.map(esc).join("; ")}</p>`;
    h += `<h4>รันซิมบิลด์นี้เอง</h4><pre class="lab-cmd">${esc(cmd(id, r.scenario))}</pre><button type="button" class="lab-copy">คัดลอกคำสั่ง</button>`;
    host.innerHTML = h;
    host.querySelector("#lab-dscen").onchange = (e) => drill(host, id, e.target.value);
    host.querySelector(".lab-copy").onclick = () => navigator.clipboard && navigator.clipboard.writeText(cmd(id, r.scenario));
  }

  S.views.build_lab = async function (main, sec, arg) {
    try { await load(); } catch (e) {
      main.appendChild(S.el(`<p class="warn">ยังไม่มีผลซิม: รัน <code>godot --headless --path . --script res://tools/balance/build_lab.gd</code> แล้ว <code>python tools/game_studio/extract.py</code></p>`));
      return;
    }
    const L = LAB;
    const nClosed = L.engines.filter((e) => e.closed_intended > 0).length;
    const nAny = L.engines.filter((e) => e.closed_any.length).length;
    main.appendChild(S.el(`<p class="lead"><b>ห้องทดลองบิลด์ (ซิมไม่มีภาพ)</b> ทีม 3 การ์ด (ช่อง 0 = บิลด์ที่ทดสอบ + คู่หูคงที่ 2 คน: กำแพงโล่ Vowkeeper และดาบใหญ่ธรรมดา Gravestroke) สู้คลื่น/บอส 4 โซน ทีละ tick 10 Hz ทุกตะขอ 35 คำผลิตและถูกใช้จริงในซิม ตัวเลขทั้งหมดเป็น placeholder จนกว่า Boss จะเล่น · ${L.fights} ไฟต์ ใน ${(L.runtime_ms / 1000).toFixed(0)} วินาที (${L.seeds} seed ต่อฉาก, ${L.engine_seeds} seed ในฉากหลักของวงจร)</p>`));
    main.appendChild(S.el(`<div class="grid lab-kpi">
      <div class="card"><div class="big">${nClosed} / ${L.engines.length}</div>วงจรที่ปิดวงในฉากหลัก</div>
      <div class="card"><div class="big">${nAny} / ${L.engines.length}</div>วงจรที่ปิดวงได้ในบางฉาก</div>
      <div class="card"><div class="big">${L.outliers.length}</div>ค่าผิดปกติ (DPS &gt;1.5× หรือ &lt;0.6× มัธยฐาน)</div>
      <div class="card"><div class="big">${Object.keys(L.approx.skills).length + Object.keys(L.approx.runes).length + Object.keys(L.approx.nodes).length}</div>ชิ้นที่ซิมแบบประมาณ (ดูรายการท้ายหน้า)</div>
    </div>`));
    // ---- engines table
    main.appendChild(S.el(`<h3>วงจร 40 แบบ: ปิดวงไหม</h3>`));
    const et = S.el(`<div class="tablewrap"><table><thead><tr><th>#</th><th>วงจร</th><th>การ์ด</th><th>อาวุธ</th><th>แกน</th><th>ฉากหลัก</th><th class="num">ปิดวง</th><th class="num">DPS ×มัธยฐาน</th><th class="num">ชนะ</th><th>ขั้นที่ไม่เคยเกิด</th></tr></thead><tbody></tbody></table></div>`);
    L.engines.forEach((e) => {
      const tr = S.el(`<tr class="row" tabindex="0"><td>${esc(e.engine)}</td><td class="nm">${esc(e.name)}</td><td>${esc(S.cardName(e.card))}</td><td>${esc(e.weapon)}</td><td>${(e.axes || []).map(S.axisChip).join("")} <span class="src">${esc(e.axis_kind)}</span></td><td>${esc(e.intended)}</td><td class="num">${e.closed_intended > 0 ? `<span class="st st-data">${pct(e.closed_intended)}</span>` : `<span class="st st-design">0%</span>`}</td>${ratioCell(e.dps_ratio)}<td class="num">${pct(e.win_rate)}</td><td>${(e.never || []).map((x) => `<code>${esc(x)}</code>`).join(" ") || "-"}</td></tr>`);
      tr.onclick = () => S.go(`build_lab/${e.id}`);
      et.querySelector("tbody").appendChild(tr);
    });
    main.appendChild(et);
    // ---- drill-down host
    const dh = S.el(`<div class="panel lab-drill" id="lab-drill"></div>`);
    // ---- 3 x 2 build grid: attack set (physical / magic / hybrid) x item edge (pierce / keen), per scenario
    const sc = [...new Set(L.rows.map((r) => r.scenario))].sort();
    if (L.grid && L.grid.scenarios) {
      const G = L.grid;
      const ATT = [["physical", "กายภาพ physical"], ["magic", "เวท magic"], ["hybrid", "ไฮบริด hybrid"]];
      const EDGE = [["pierce", "เจาะ pierce"], ["keen", "คริ keen"]];
      const cell = (x) => {
        if (!x) return `<td class="num">-</td>`;
        const r = +x.ratio, cls = r >= 1.15 ? "g-hi2" : r > 1.02 ? "g-hi" : r <= 0.85 ? "g-lo2" : r < 0.98 ? "g-lo" : "g-eq";
        const cards = x.by_card ? Object.entries(x.by_card).map(([k, v]) => `${S.cardName(k)} ${f2(v)}`).join(" · ") : "";
        return `<td class="num lab-g ${cls}" title="DPS ${f0(x.dps)}${cards ? " · " + esc(cards) : ""}"><b>${f2(r)}</b> <span class="lab-gw">(${pct(x.win)})</span></td>`;
      };
      const order = Object.keys(G.scenarios).sort((a, b) => (a.startsWith("avg_") ? 0 : 1) - (b.startsWith("avg_") ? 0 : 1) || a.localeCompare(b));
      const tables = order.map((s) => {
        const g = G.scenarios[s];
        const title = s.startsWith("avg_") ? `เฉลี่ยทุกฉาก ${s.slice(4)}${g.of ? ` (${g.of} ฉาก)` : ""}` : s;
        return `<div class="lab-grid${s.startsWith("avg_") ? " avg" : ""}"><h4>${esc(title)}</h4><table><thead><tr><th>โจมตี \\ ขอบ</th>${EDGE.map(([, t]) => `<th class="num">${t}</th>`).join("")}</tr></thead><tbody>
          ${ATT.map(([a, t]) => `<tr><th scope="row">${t}</th>${EDGE.map(([e]) => cell(g.cells[a + "_" + e])).join("")}</tr>`).join("")}
          <tr class="lab-gu"><th scope="row">keen ขาดคริ (under-capped)</th><td class="num src">-</td>${cell(g.undercapped_keen)}</tr></tbody></table></div>`;
      }).join("");
      main.appendChild(S.el(`<section><h3>ตาราง 3×2: แกนโจมตี × ขอบไอเทม (บิลด์อ้างอิงล้วน เฉลี่ย 4 การ์ด, DPS เทียบ ${esc(G.base || "physical_pierce")} = 1.00)</h3>
        <p class="src">ไอเทมแต่ละชิ้นเป็น pierce หรือ keen อย่างใดอย่างหนึ่ง (Boss 2026-12-03) · ตัวเลข = DPS ×ฐาน · (วงเล็บ) = อัตราชนะ · สี: เขียว = สูงกว่า 1.00, แดง = ต่ำกว่า (เข้ม = ห่างเกิน 15%) · ชี้เซลล์ = DPS และค่าต่อการ์ด · ${esc(G.note || "")}</p>
        <div class="lab-grids">${tables}</div></section>`));
    } else if (L.axis) {
      main.appendChild(S.el(`<p class="note">snapshot นี้ยังไม่มีบล็อก grid (รัน build_lab.gd ใหม่แล้ว <code>python tools/game_studio/extract.py --lab</code>)</p>`));
    }
    main.appendChild(S.el(`<h3>ข้ามแกน vs แกนเดียว (วงจรทุกฉาก)</h3>`));
    main.appendChild(S.el(`<div class="tablewrap"><table><thead><tr><th>ชนิด</th><th class="num">แถว</th><th class="num">DPS ×มัธยฐาน</th><th class="num">ชนะเฉลี่ย</th><th class="num">ดาเมจรับ (มัธยฐาน)</th><th class="num">ปิดวงเฉลี่ย</th></tr></thead><tbody>${Object.entries(L.cross).map(([k, x]) => `<tr><td>${esc(k)}</td><td class="num">${x.builds_x_scenarios}</td>${ratioCell(x.median_dps_ratio)}<td class="num">${pct(x.mean_win)}</td><td class="num">${f0(x.median_taken)}</td><td class="num">${pct(x.mean_loop_rate)}</td></tr>`).join("")}</tbody></table></div>`));
    // ---- all builds table, filterable by scenario
    main.appendChild(S.el(`<h3>ทุกบิลด์ × ฉาก</h3>`));
    const flt = S.el(`<div class="filters"><label>ฉาก<select id="lab-scen"><option value="">ทั้งหมด</option>${sc.map((s) => `<option>${esc(s)}</option>`).join("")}</select></label><label>ชนิด<select id="lab-kind"><option value="">ทั้งหมด</option><option value="engine">วงจร</option><option value="reference">อ้างอิงล้วน</option></select></label><label>ค้นหา<input type="search" id="lab-q"></label><span class="count" id="lab-n"></span></div>`);
    main.appendChild(flt);
    const bt = S.el(`<div class="tablewrap"><table><thead><tr><th>บิลด์</th><th>ฉาก</th><th class="num">DPS</th><th class="num">×มัธยฐาน</th><th class="num">เคลียร์ s</th><th class="num">รับดาเมจ</th><th class="num">ชนะ</th><th class="num">ปิดวง</th><th class="num">ทริกเกอร์/ไฟต์</th></tr></thead><tbody></tbody></table></div>`);
    main.appendChild(bt);
    const draw = () => {
      const s = flt.querySelector("#lab-scen").value, k = flt.querySelector("#lab-kind").value, q = flt.querySelector("#lab-q").value.toLowerCase();
      const rows = L.rows.filter((r) => (!s || r.scenario === s) && (!k || r.kind === k) && (!q || (r.id + " " + r.name).toLowerCase().includes(q)));
      flt.querySelector("#lab-n").textContent = `${rows.length} แถว`;
      const tb = bt.querySelector("tbody"); tb.innerHTML = "";
      rows.slice(0, 600).forEach((r) => {
        const trg = Object.values(r.triggers || {}).reduce((a, b) => a + b, 0);
        const tr = S.el(`<tr class="row" tabindex="0"><td><span class="nm">${esc(r.name)}</span><span class="id">${esc(r.id)}</span></td><td>${esc(r.scenario)}${r.intended ? " ★" : ""}</td><td class="num">${f0(r.dps)}</td>${ratioCell(r.dps_ratio)}<td class="num">${r.ttk > 0 ? (+r.ttk).toFixed(1) : "-"}</td><td class="num">${f0(r.taken)}</td><td class="num">${pct(r.win_rate)}</td><td class="num">${r.kind === "engine" ? pct(r.loop_rate) : ""}</td><td class="num">${trg ? trg.toFixed(1) : ""}</td></tr>`);
        tr.onclick = () => S.go(`build_lab/${r.id}~${r.scenario}`);
        tb.appendChild(tr);
      });
    };
    flt.querySelectorAll("select,input").forEach((x) => (x.oninput = draw));
    draw();
    // ---- outliers + hooks + approximations
    main.appendChild(S.el(`<h3>ค่าผิดปกติ (DPS &gt;1.5× หรือ &lt;0.6× มัธยฐานของฉาก) ${L.outliers.length} แถว</h3>`));
    main.appendChild(S.el(`<p>${L.outliers.slice(0, 60).map((o) => `<a class="tag" href="#build_lab/${esc(o.id)}~${esc(o.scenario)}">${esc(o.id)} · ${esc(o.scenario)} · ×${f2(o.ratio)}</a>`).join(" ")}</p>`));
    main.appendChild(S.el(`<h3>ตะขอทั้งหมด: ผลิต / ใช้ (รวมทุกแถว)</h3>`));
    const hk = Object.keys(L.hooks).sort();
    main.appendChild(S.el(`<p>${hk.map((k) => `${S.hookChip(k)} <span class="src">${f0(L.hooks[k].produced)} / ${f0(L.hooks[k].consumed)}</span>`).join(" ")}</p>`));
    const ap = [];
    for (const layer of ["skills", "runes", "nodes"]) for (const [id, x] of Object.entries(L.approx[layer] || {})) ap.push(`<li><b>${esc(layer)} ${esc(id)}</b> (${esc(x.sim)}): ${esc(x.note)}</li>`);
    main.appendChild(S.el(`<details><summary>รายการที่ซิมแบบประมาณ / ยังไม่ซิม (${ap.length})</summary><ul class="lab-approx">${ap.join("")}</ul></details>`));
    main.appendChild(S.el(`<h3>รันซิมเอง</h3>`));
    main.appendChild(S.el(`<p class="src">หน้านี้เป็นไฟล์นิ่ง จึงไม่รัน Godot เอง: คัดลอกคำสั่ง รันที่โฟลเดอร์โปรเจกต์ แล้วรัน <code>python tools/game_studio/extract.py --lab</code> เพื่ออัปเดตหน้านี้ (ทั้งหมดใช้ ~4-5 นาที)</p>`));
    main.appendChild(S.el(`<pre class="lab-cmd">godot --headless --path . --script res://tools/balance/build_lab.gd\n${esc(cmd("e01_shatterline", "orc_boss"))}\npython tools/game_studio/extract.py --lab</pre>`));
    // drill-down from the hash: build_lab/<id>[~scenario]
    if (arg) {
      const [id, scen] = arg.split("~");
      main.insertBefore(dh, main.children[2] || null);
      drill(dh, id, scen);
      dh.scrollIntoView({ block: "start" });
    }
  };
})();
