// zorx Game Studio: custom views (renderer ids in sections.json). Read-only.
(function () {
  "use strict";
  const S = window.Studio;
  const esc = (s) => S.esc(s);
  const AX = ["might", "arcana", "spirit", "grace"];
  const AXCOL = { might: "var(--might)", arcana: "var(--arcana)", spirit: "var(--spirit)", grace: "var(--grace)", shared: "var(--shared)" };
  const rad = (d) => (d * Math.PI) / 180;
  const pt = (r, a) => [r * Math.cos(rad(a)), r * Math.sin(rad(a))];
  const f1 = (x) => Math.round(x * 10) / 10;

  // ============================================================ OVERVIEW
  S.views.overview = function (main) {
    const c = S.cat, n = c.counts, ex = c.expected;
    const card = (a) => c.cards.find((x) => x.axis === a.id);
    main.appendChild(S.el(`<p class="lead"><b>เสาหลัก: การเชื่อมต่อสร้างความหลากหลาย</b> ทุกชิ้น (สกิล รูน โหนดต้นไม้ ไอเทม) เขียนว่า <i>"กินอะไร → ให้อะไร"</i> ด้วยคำปิด 35 คำ (ตะขอ / hook) บิลด์คือ <b>วงจร</b>ที่ต่อชิ้นเหล่านี้จนวนกลับมาที่เดิม แต่ละแกนผลิตของที่แกนข้างๆ ใช้ได้ดีที่สุด จึงเกิดบิลด์ข้ามแกนเอง ไม่มีคลาส การ์ดต่างกันแค่ "จุดเริ่ม" บนต้นไม้วงกลม</p>`));

    // ---- diagram
    const W = 980, H = 560, cx = 490, cy = 280, R = 150;
    let svg = `<svg viewBox="0 0 ${W} ${H}" width="100%" role="img" aria-label="ภาพรวมระบบบิลด์" style="max-height:560px;background:rgba(255,255,255,.3);border:1px solid var(--rule);border-radius:6px">`;
    svg += `<defs><marker id="ah" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto"><path d="M0,0 L10,5 L0,10 z" fill="var(--ink-2)"/></marker></defs>`;
    const dirs = { might: -90, arcana: 0, spirit: 90, grace: 180 };
    AX.forEach((a) => {
      const d = dirs[a], [x1, y1] = pt(R, d - 45), [x2, y2] = pt(R, d + 45);
      svg += `<path d="M${cx},${cy} L${cx + x1},${cy + y1} A${R},${R} 0 0 1 ${cx + x2},${cy + y2} Z" fill="${AXCOL[a]}" opacity=".18" stroke="${AXCOL[a]}"/>`;
      const [lx, ly] = pt(R * 0.62, d);
      const ax = c.axes.find((x) => x.id === a);
      svg += `<text x="${cx + lx}" y="${cy + ly - 4}" text-anchor="middle" font-size="15" font-weight="700" fill="${AXCOL[a]}">${ax.name}</text>`;
      svg += `<text x="${cx + lx}" y="${cy + ly + 12}" text-anchor="middle" font-size="11" fill="var(--ink-2)">ค่าแกน ${ax.attr_name}</text>`;
      const [px, py] = pt(R + 22, d), cd = card(ax);
      svg += `<g class="hit" data-go="tree"><circle cx="${cx + px}" cy="${cy + py}" r="15" fill="${AXCOL[a]}"/><text x="${cx + px}" y="${cy + py + 4}" text-anchor="middle" font-size="11" fill="#fff" font-weight="700">${c.cards.indexOf(cd) + 1}</text></g>`;
      const side = a === "arcana" || a === "grace";
      const [tx, ty] = side ? [px, py + 32] : pt(R + 50, d);
      svg += `<text x="${cx + tx}" y="${cy + ty + (a === "might" ? -4 : a === "spirit" ? 10 : 0)}" text-anchor="middle" font-size="12" font-weight="600">${cd.name}</text>`;
    });
    svg += `<circle cx="${cx}" cy="${cy}" r="34" fill="var(--paper)" stroke="var(--ink-2)" stroke-dasharray="3 2"/><text x="${cx}" y="${cy - 2}" text-anchor="middle" font-size="11">Still Pool</text><text x="${cx}" y="${cy + 12}" text-anchor="middle" font-size="10" fill="var(--ink-3)">ศูนย์กลาง</text>`;
    svg += `<text x="${cx}" y="${cy + R + 92}" text-anchor="middle" font-size="12" fill="var(--ink-2)">ต้นไม้วงกลม ${ex.notables ? "543" : ""} จุด · 4 แกน + 6 ลูกผสม/สะพาน · ${n.keystones} คีย์สโตน · แต้ม 57 ที่เลเวล 50</text>`;
    const boxes = [
      { x: 20, y: 30, t: `อาวุธ ${n.weapons}`, s: "ถืออะไรก็ได้ ไม่ล็อกการ์ด\nเปลี่ยน: ท่า + สกิลที่ใช้ได้", go: "weapons", to: [cx - R * 0.8, cy - 60] },
      { x: 20, y: 210, t: `สกิล ${n.skills}`, s: "4 ช่องต่อการ์ด\nกิน 1+ / ให้ 2+ ตะขอ", go: "skills", to: [cx - R - 10, cy] },
      { x: 20, y: 390, t: `รูน ${n.runes}`, s: "ใส่ในสกิล ≤3 ต่อสกิล\nใช้ Ink, เพิ่ม/อ่านตะขอ", go: "runes", to: [cx - R * 0.8, cy + 70] },
      { x: 770, y: 30, t: "ค่าแกน 4 ค่า", s: "Weight · Wit · Heart · Flick\nได้จากโหนดเท่านั้น = กุญแจ", go: "tree", to: [cx + R * 0.8, cy - 60] },
      { x: 770, y: 210, t: `ตะขอ ${n.hooks} คำ`, s: "เหตุการณ์ 13 · สถานะศัตรู 12\nสถานะตัวเอง 6 · ทรัพยากร 4", go: "hooks", to: [cx + R + 10, cy] },
      { x: 770, y: 390, t: "ไอเทม + ความเสียหาย", s: "ATK/PEN vs DEF · MATK/MPEN vs MDEF\nคริตข้าม DEF · ธาตุ 4 + กลาง", go: "damage", to: [cx + R * 0.8, cy + 70] },
    ];
    boxes.forEach((b) => {
      const bw = 190, bh = 74, ex2 = b.x < cx ? b.x + bw : b.x, ey = b.y + bh / 2;
      svg += `<line x1="${ex2}" y1="${ey}" x2="${b.to[0]}" y2="${b.to[1]}" stroke="var(--ink-2)" stroke-width="1.3" marker-end="url(#ah)" opacity=".7"/>`;
      svg += `<g class="hit" data-go="${b.go}"><rect x="${b.x}" y="${b.y}" width="${bw}" height="${bh}" rx="7" fill="#fffaf0" stroke="var(--ink-2)"/>`;
      svg += `<text x="${b.x + 10}" y="${b.y + 22}" font-size="15" font-weight="700">${esc(b.t)}</text>`;
      b.s.split("\n").forEach((l, i) => (svg += `<text x="${b.x + 10}" y="${b.y + 42 + i * 16}" font-size="11.5" fill="var(--ink-2)">${esc(l)}</text>`));
      svg += `</g>`;
    });
    svg += `<text x="${cx}" y="22" text-anchor="middle" font-size="13" fill="var(--ink-2)">การ์ด 4 ใบ = 4 จุดเริ่ม (ตัวเลข) · ไม่มีคลาส ไม่มีเผ่า · ทีม = 3 ใบเท่ากัน</text>`;
    svg += `</svg>`;
    const fig = S.el(`<div>${svg}</div>`);
    fig.querySelectorAll("[data-go]").forEach((g) => g.addEventListener("click", () => S.go(g.dataset.go)));
    main.appendChild(fig);
    main.appendChild(S.el(`<p class="src">กดกล่องหรือจุดเริ่มเพื่อไปแท็บนั้น ตัวเลขในกล่องนับจากข้อมูลที่ดึงมา</p>`));

    // ---- how a build is made
    const steps = [
      ["เลือกการ์ด", "จุดเริ่มบนต้นไม้ (Might N / Arcana E / Spirit S / Grace W) ไม่มีค่าสเตตติดมา"],
      ["ถืออาวุธ", "อาวุธใดก็ได้ 8 แบบ ได้ท่าพื้นฐาน + เปิดสกิลที่ต้องการอาวุธนั้น; อาวุธแบนด์สูงต้องมีค่าแกนถึง"],
      ["ลงแต้มต้นไม้", "57 แต้ม เดินจากจุดเริ่ม ได้ค่าแกน + โหนดเด่นที่เป็น 'สะพาน' ตะขอ; ข้ามแกน = เดินอ้อม เสียแต้ม"],
      ["ใส่สกิล 4 ช่อง", "จากคลังกลาง 50 สกิล แต่ละอันกิน/ให้ตะขอ; 12 อันต้องมีค่าแกน"],
      ["ใส่รูน", "ใช้ Ink (24 ที่ L50) ≤3 ต่อสกิล หมวดละ 1; ระดับ II/III ต้องมีค่าแกน 15/35"],
      ["ไอเทม", "ATK/MATK, PEN/MPEN หรือคริต: ต้องเลือกทาง (PEN หรือ คริต) ไม่ใช่ครึ่งๆ"],
      ["วงจรเกิดเอง", "ชิ้นที่ 'ให้' ตรงกับชิ้นที่ 'กิน' ต่อกันจนวนกลับ = engine (ตัวอย่าง 40 แบบ) AI เล่นจากตะขอเอง"],
    ];
    main.appendChild(S.el(`<h3>บิลด์ประกอบขึ้นอย่างไร (How a build is made)</h3>`));
    main.appendChild(S.el(`<div class="flow">${steps.map((s, i) => `<div class="step"><b><span class="n">${i + 1}</span>${esc(s[0])}</b>${esc(s[1])}</div>`).join("")}</div>`));

    // ---- one worked loop
    const e = c.engines.engines.find((x) => x.id === "E03") || c.engines.engines[0];
    main.appendChild(S.el(`<h3>ตัวอย่างวงจร: ${esc(e.name)} (${esc(S.cardName(e.home))} + ${esc(e.weapon)}, ${esc(e.kind)})</h3>`));
    main.appendChild(S.el(`<div class="card">${S.chain(e.loop)}<p style="margin:6px 0 0">${esc(e.note)}</p><p class="src" style="margin:4px 0 0">สกิล: ${esc(e.skills.join(", "))} · รูน: ${esc(e.runes.join(", "))} · โหนด: ${esc(e.nodes.join(", "))}</p></div>`));

    // ---- cross-axis map
    main.appendChild(S.el(`<h3>แต่ละแกนผลิต / ใช้อะไร (cross-axis map)</h3>`));
    main.appendChild(S.el(`<div class="grid">${c.grammar.cross.map((x) => `<div class="card" style="border-top:4px solid ${AXCOL[x.axis]}"><h4 class="c-${x.axis}">${esc(S.axisName(x.axis))}</h4><div><small>ผลิต</small><br>${S.hooks(x.produces)}</div><div style="margin-top:4px"><small>ใช้ได้ดีที่สุด</small><br>${S.hooks(x.consumes)}</div><p class="src" style="margin:4px 0 0">ป้อนให้: ${esc(x.feeds)}</p></div>`).join("")}</div>`));

    // ---- counts check
    main.appendChild(S.el(`<h3>จำนวน (นับจากข้อมูล เทียบกับเอกสาร)</h3>`));
    main.appendChild(S.el(`<div class="grid">${Object.keys(ex).map((k) => `<div class="card"><div class="big">${n[k]}</div>${esc(k)} <small style="color:${n[k] === ex[k] ? "var(--data)" : "var(--might)"}">${n[k] === ex[k] ? "ตรงกับเอกสาร" : "เอกสารว่า " + ex[k]}</small></div>`).join("")}</div>`));

    // ---- what is real now
    const impl = c.implemented;
    main.appendChild(S.el(`<h3>อะไรอยู่ในเกมแล้ว (data/build, Phase 0)</h3>`));
    main.appendChild(S.el(`<p class="lead">ตอนนี้ <code>data/build/</code> เป็น<b>ของทดสอบ Phase 0</b>: สกิล ${Object.keys(impl.skills.skills).length} อัน, รูน ${Object.keys(impl.runes.runes).length} อัน, ต้นไม้ ${Object.keys(impl.tree.nodes).length} จุด, อาวุธ ${Object.keys(impl.kits.families).length} แบบ, การ์ด ${Object.keys(impl.cards.cards).length} ใบ, สูตรความเสียหาย v2 + ตารางไอเทม/มอนสเตอร์ (ยังไม่ต่อเข้าเกมจริง) ป้าย <span class="st st-data">ในเกม</span> = มีใน data/ แล้ว, <span class="st st-design">แบบ</span> = design only / ยังไม่อยู่ในเกม (มีแค่ในเอกสารออกแบบ)</p>`));

    // ---- planned sections
    const soon = S.reg.sections.filter((s) => s.status === "soon");
    main.appendChild(S.el(`<h3>ส่วนที่จะเพิ่มภายหลัง (coming soon)</h3>`));
    const g = S.el(`<div class="grid">${soon.map((s) => `<div class="card soon" tabindex="0" data-id="${esc(s.id)}"><h4>${esc(s.th)} <small style="font-weight:400;color:var(--ink-3)">${esc(s.en)}</small></h4><div>${(S.get(c, s.dataset) || []).length} แถวในข้อมูลเกมตอนนี้</div><div class="src" style="margin:2px 0 0">${(s.sources || []).map(esc).join(", ")}</div></div>`).join("")}</div>`);
    g.querySelectorAll(".card").forEach((el) => { el.onclick = () => S.go(el.dataset.id); el.onkeydown = (e2) => { if (e2.key === "Enter") S.go(el.dataset.id); }; });
    main.appendChild(g);

    if (c.notes.length) {
      main.appendChild(S.el(`<h3>หมายเหตุการดึงข้อมูล (extraction notes)</h3>`));
      main.appendChild(S.el(`<ul>${c.notes.map((x) => `<li>${esc(x)}</li>`).join("")}</ul>`));
    }
    main.appendChild(S.el(`<details><summary>สรุปภาษาไทยจากเอกสาร (connection grammar)</summary>${S.md(c.grammar.md.summary_th)}</details>`));
  };

  // ============================================================ ROUND TREE
  const ANG = { might: -90, arcana: 0, spirit: 90, grace: 180, runed_steel: -45, slow_ink: 45, wayfarer: 135, hunt: -135 };
  const SPAN = { axis: 28, rim: 17 };
  S.views.tree = function (main, sec, arg) {
    const c = S.cat, T = c.tree;
    main.appendChild(S.el(`<p class="lead">แผนผังระดับภูมิภาค (ไม่ได้วาดครบ 543 จุด): 4 แกน, 4 ลูกผสมขอบนอก, 2 สะพานผ่านศูนย์กลาง, ศูนย์กลาง Still Pool. <b>วงกลมเล็ก</b> = กลุ่มโหนด (cluster), <b>ข้าวหลามตัด</b> = คีย์สโตน, <b>ดาว</b> = Confluence, <b>หมุดเลข</b> = จุดเริ่มของการ์ด กดสิ่งใดก็ได้เพื่อดูรายละเอียด</p>`));
    const wrap = S.el(`<div class="split"><div class="fig"></div><div class="panel" aria-live="polite"><p>กดภูมิภาค กลุ่ม หรือคีย์สโตน</p></div></div>`);
    main.appendChild(wrap);
    const panel = wrap.querySelector(".panel");
    const RO = 330, RI = 160, RC = 72;
    const regOf = (id) => T.regions.find((r) => r.id === id);
    const fill = (r) => r.kind === "axis" ? AXCOL[r.axes[0]] : r.kind === "centre" ? "var(--paper-3)" : `url(#g_${r.id})`;
    let s = `<svg viewBox="-400 -400 800 800" width="100%" style="max-height:78vh;touch-action:manipulation" role="img" aria-label="ต้นไม้วงกลม">`;
    s += "<defs>";
    T.regions.filter((r) => r.axes.length === 2).forEach((r) => {
      s += `<linearGradient id="g_${r.id}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${AXCOL[r.axes[0]]}"/><stop offset="1" stop-color="${AXCOL[r.axes[1]]}"/></linearGradient>`;
    });
    s += "</defs>";
    const wedge = (r0, r1, a0, a1) => {
      const [x0, y0] = pt(r1, a0), [x1, y1] = pt(r1, a1), [x2, y2] = pt(r0, a1), [x3, y3] = pt(r0, a0);
      const big = a1 - a0 > 180 ? 1 : 0;
      return `M${f1(x0)},${f1(y0)} A${r1},${r1} 0 ${big} 1 ${f1(x1)},${f1(y1)} L${f1(x2)},${f1(y2)} A${r0},${r0} 0 ${big} 0 ${f1(x3)},${f1(y3)} Z`;
    };
    const items = []; // markers to place after shapes
    T.regions.forEach((r) => {
      const ks = T.keystones.filter((k) => k.region === r.id);
      if (r.kind === "axis" || r.kind === "rim") {
        const a = ANG[r.id], sp = SPAN[r.kind];
        s += `<path class="hit" data-t="region" data-id="${r.id}" d="${wedge(RI, RO, a - sp, a + sp)}" fill="${fill(r)}" fill-opacity="${r.kind === "axis" ? 0.22 : 0.2}" stroke="${r.kind === "axis" ? AXCOL[r.axes[0]] : "var(--ink-3)"}" stroke-width="1.2"/>`;
        const side = a === 0 || a === 180;
        const [lx, ly] = pt(side ? RO + 6 : RO + 16, a);
        s += `<text x="${f1(lx)}" y="${f1(ly) + (side ? 22 : 4)}" text-anchor="${side ? (a === 0 ? "start" : "end") : "middle"}" font-size="${r.kind === "axis" ? 16 : 12}" font-weight="700" fill="${r.kind === "axis" ? AXCOL[r.axes[0]] : "var(--ink-2)"}" class="hit" data-t="region" data-id="${r.id}">${esc(r.name)}</text>`;
        const nC = r.clusters.length;
        r.clusters.forEach((cl, i) => {
          const t = nC === 1 ? 0 : (i / (nC - 1) - 0.5) * 2;
          const ang = a + t * sp * 0.68;
          const rr = r.kind === "axis" ? (i % 2 ? 268 : 212) : (i % 2 ? 270 : 205);
          items.push({ type: "cluster", region: r, name: cl, p: pt(rr, ang) });
        });
        ks.forEach((k, i) => {
          const t = ks.length === 1 ? 0 : (i / (ks.length - 1) - 0.5) * 2;
          items.push({ type: "keystone", k, p: pt(r.kind === "axis" ? 312 : 314, a + t * sp * 0.62) });
        });
      }
    });
    // bridges: two half-bands in the inner ring
    const bridgeHalves = { bastion: [[-90, "Iron Vigil"], [90, "Holy Shield"]], prism: [[0, "Snarecraft"], [180, "Elemental Arrows"]] };
    ["bastion", "prism"].forEach((bid) => {
      const r = regOf(bid);
      bridgeHalves[bid].forEach(([a, cl], hi) => {
        s += `<path class="hit" data-t="region" data-id="${bid}" d="${wedge(RC, RI - 6, a - 38, a + 38)}" fill="${fill(r)}" fill-opacity=".2" stroke="var(--ink-3)"/>`;
        items.push({ type: "cluster", region: r, name: cl, p: pt((RC + RI) / 2 + 8, a + 14) });
        if (hi === 0) {
          const [lx, ly] = pt((RC + RI) / 2 - 8, a - 22);
          s += `<text x="${f1(lx)}" y="${f1(ly)}" text-anchor="middle" font-size="10.5" font-weight="700" fill="var(--ink-2)" class="hit" data-t="region" data-id="${bid}">${esc(r.name)}</text>`;
        }
      });
      T.keystones.filter((k) => k.region === bid).forEach((k) => items.push({ type: "keystone", k, p: pt((RC + RI) / 2 - 6, bridgeHalves[bid][1][0] - 18) }));
    });
    // centre
    const cr = regOf("still_pool");
    s += `<circle class="hit" data-t="region" data-id="still_pool" r="${RC - 4}" fill="var(--paper-3)" stroke="var(--ink-2)" stroke-dasharray="4 3"/>`;
    s += `<text y="-44" text-anchor="middle" font-size="11" font-weight="700" class="hit" data-t="region" data-id="still_pool">Still Pool</text>`;
    cr.clusters.forEach((cl, i) => items.push({ type: "cluster", region: cr, name: cl, p: pt(34, -90 + 120 * i + 60) }));
    T.keystones.filter((k) => k.region === "still_pool").forEach((k, i) => items.push({ type: "keystone", k, p: pt(46, 90 + 120 * i + 60 - 30) }));
    // connectors (8): small dotted ticks between axis and rim
    AX.forEach((a) => {
      [-1, 1].forEach((sg) => {
        const ang = ANG[a] + sg * (SPAN.axis + (45 - SPAN.axis - SPAN.rim) / 2);
        const [x0, y0] = pt(RI + 30, ang), [x1, y1] = pt(RO - 30, ang);
        s += `<line x1="${f1(x0)}" y1="${f1(y0)}" x2="${f1(x1)}" y2="${f1(y1)}" stroke="var(--ink-3)" stroke-dasharray="2 5" stroke-width="2"><title>connector: 5 travel nodes (0.5 PP each)</title></line>`;
      });
    });
    // markers
    const confl = new Set(T.notables.filter((x) => x.confluence).map((x) => x.region + "|" + x.cluster));
    items.forEach((it) => {
      const [x, y] = it.p.map(f1);
      if (it.type === "cluster") {
        const isConf = confl.has(it.region.id + "|" + it.name);
        const nN = T.notables.filter((x2) => x2.region === it.region.id && x2.cluster === it.name).length;
        s += `<g class="hit" data-t="cluster" data-id="${esc(it.region.id + "|" + it.name)}"><ellipse cx="${x}" cy="${y}" rx="${it.region.kind === "centre" ? 15 : 22}" ry="11" fill="#fffaf0" stroke="var(--ink-2)"/>`;
        s += `<text x="${x}" y="${y + 3.5}" text-anchor="middle" font-size="10" font-weight="700">${nN}</text>`;
        if (isConf) s += `<text x="${x + 18}" y="${y - 6}" font-size="15" fill="var(--grace)" stroke="var(--ink)" stroke-width=".4">★</text>`;
        s += `<text x="${x}" y="${y + 22}" text-anchor="middle" font-size="${it.region.kind === "centre" ? 8.5 : 10}" fill="var(--ink)" paint-order="stroke" stroke="var(--paper)" stroke-width="3">${esc(it.name)}</text></g>`;
      } else {
        const k = it.k;
        s += `<g class="hit" data-t="keystone" data-id="${k.id}"><rect x="${x - 7}" y="${y - 7}" width="14" height="14" transform="rotate(45 ${x} ${y})" fill="var(--ink)" stroke="var(--paper)"/><title>${esc(k.name)}</title></g>`;
      }
    });
    // card starts
    c.cards.forEach((cd, i) => {
      const [x, y] = pt(RI - 2, ANG[cd.axis]).map(f1);
      s += `<g class="hit" data-t="card" data-id="${cd.id}"><circle cx="${x}" cy="${y}" r="13" fill="${AXCOL[cd.axis]}" stroke="var(--paper)" stroke-width="2"/><text x="${x}" y="${y + 4}" text-anchor="middle" font-size="12" fill="#fff" font-weight="700">${i + 1}</text><title>${esc(cd.name)} start</title></g>`;
    });
    s += `</svg>`;
    const fig = wrap.querySelector(".fig");
    fig.innerHTML = s + `<div class="legend"><span>◆ คีย์สโตน (${T.keystones.length})</span><span style="color:var(--grace)">★</span><span>Confluence (${c.counts.confluences})</span><span>⬭ กลุ่ม (ตัวเลข = จำนวนโหนดเด่น) ${c.counts.clusters} กลุ่ม</span><span>┈ connector 8 เส้น</span><span>① จุดเริ่มการ์ด</span></div>` +
      `<p class="src">ตำแหน่งในภาพเป็นแผนผัง ไม่ใช่ตำแหน่งจริงของโหนด ต้นไม้ใน <code>data/build/tree.json</code> ตอนนี้ยังเป็นต้นไม้ทดสอบ 20 จุด ทุกอย่างในแท็บนี้จึงเป็น <span class="st st-design">แบบ</span> (design only / ยังไม่อยู่ในเกม)</p>`;
    fig.querySelectorAll(".hit").forEach((el) => el.addEventListener("click", (e) => { e.stopPropagation(); show(el.dataset.t, el.dataset.id, true); }));

    function costTable(region) {
      return `<h4>ค่าเดินจากจุดเริ่มของแต่ละการ์ด (แต้ม, ประมาณการ)</h4><table><tbody>${c.cards.map((cd) => {
        const x = region.cost[cd.id];
        return `<tr><td><span class="ax ax-${cd.axis}">${esc(cd.name)}</span></td><td class="num"><b>${x.points}</b></td><td>${esc(x.why)}</td></tr>`;
      }).join("")}</tbody></table><p class="src">จาก design_v3 §2.3 (own core 5, adjacent hybrid 10, own bridge 7, centre 11, other bridge 13, adjacent foreign core 17, opposite core 18, far hybrid 22). คีย์สโตนอยู่ลึกกว่าจุดเข้าภูมิภาค (แกนตัวเอง ~12)</p>`;
    }
    function notableRow(nb) {
      return `<div class="card" style="margin:4px 0;padding:6px 8px"><b>${esc(nb.name)}</b>${nb.confluence ? ' <span style="color:var(--grace)">★ Confluence</span>' : ""} <span class="id">${esc(nb.id)} · ${esc(nb.role)}${nb.grip && nb.grip !== "-" ? " · grip " + esc(nb.grip) : ""}</span>
        <div>${S.hooks(nb.consumes)} ${nb.consumes.length || nb.produces.length ? "→" : ""} ${S.hooks(nb.produces)}</div><div style="font-size:12.5px">${esc(nb.effect)}</div></div>`;
    }
    function keystoneBlock(k) {
      return `<div class="card" style="margin:4px 0;padding:6px 8px;border-left:4px solid var(--ink)"><b>◆ ${esc(k.name)}</b> <span class="id">${esc(k.id)}</span>
        <div style="font-size:12.5px"><b>ได้:</b> ${esc(k.text)}</div>${k.price ? `<div style="font-size:12.5px"><b>ราคา:</b> ${esc(k.price)}</div>` : ""}
        <div style="font-size:12.5px"><b>วงจรใหม่:</b> ${esc(k.loop)}</div>
        <div>${k.consumes.length ? "กิน " + S.hooks(k.consumes) : ""} ${k.produces.length ? "→ ให้ " + S.hooks(k.produces) : ""} ${!k.consumes.length && !k.produces.length ? '<small style="color:var(--ink-3)">ไม่มีตะขอในรูป a → b (ดูข้อความ)</small>' : ""}</div></div>`;
    }
    function show(t, id, user) {
      let h = "";
      if (t === "region") {
        const r = regOf(id);
        h += `<h3>${esc(r.name)}</h3><p>${r.axes.map(S.axisChip).join(" ")} · ${esc(r.kind)}</p><p class="src">${esc(r.heading)}</p>`;
        if (r.intro) h += `<p style="font-size:12.5px">${S.md(r.intro)}</p>`;
        h += costTable(r);
        r.clusters.forEach((cl) => { h += `<h4>กลุ่ม ${esc(cl)}</h4>` + T.notables.filter((x) => x.region === r.id && x.cluster === cl).map(notableRow).join(""); });
        const ks = T.keystones.filter((k) => k.region === r.id);
        if (ks.length) h += `<h4>คีย์สโตน</h4>` + ks.map(keystoneBlock).join("");
        if (r.sockets.length) h += `<h4>ช่อง Inkstone</h4><p>${r.sockets.map((x) => `<code>${esc(x.id)}</code> ${esc(x.where)}`).join("<br>")}</p>`;
      } else if (t === "cluster") {
        const [rid, cl] = id.split("|");
        const r = regOf(rid);
        h += `<h3>${esc(cl)}</h3><p>กลุ่มในภูมิภาค <a href="#" data-r="${rid}">${esc(r.name)}</a> ${r.axes.map(S.axisChip).join(" ")}</p>`;
        h += T.notables.filter((x) => x.region === rid && x.cluster === cl).map(notableRow).join("");
        h += costTable(r);
      } else if (t === "keystone") {
        const k = T.keystones.find((x) => x.id === id), r = regOf(k.region);
        h += `<h3>◆ ${esc(k.name)}</h3><p>คีย์สโตนใน <a href="#" data-r="${r.id}">${esc(r.name)}</a> ${r.axes.map(S.axisChip).join(" ")}</p>` + keystoneBlock(k);
        const eng = c.engines.engines.filter((e) => e.nodes.some((nm) => nm.startsWith(k.name)));
        if (eng.length) h += `<h4>ใช้ในวงจร</h4>` + eng.map((e) => `<div><b>${esc(e.id)} ${esc(e.name)}</b> ${S.chain(e.loop)}</div>`).join("");
        h += costTable(r);
      } else if (t === "card") {
        const cd = c.cards.find((x) => x.id === id);
        h += `<h3>${esc(cd.name)}</h3><p>${S.axisChip(cd.axis)} จุดเริ่ม ${esc(cd.start)} · อาวุธตั้งต้น ${esc(cd.default_weapon)}</p><p><i>${esc(cd.flavour)}</i></p><p style="font-size:12.5px">${esc(cd.leads_to)}</p>`;
        h += `<h4>ค่าเดินไปแต่ละภูมิภาค</h4><table><tbody>${T.regions.map((r) => `<tr><td>${esc(r.name)}</td><td class="num">${r.cost[cd.id].points}</td><td>${esc(r.cost[cd.id].why)}</td></tr>`).join("")}</tbody></table>`;
        const home = c.engines.engines.filter((e) => e.home === cd.id);
        h += `<h4>วงจรบ้าน (${home.length})</h4>${home.map((e) => `<div>${esc(e.id)} ${esc(e.name)} · ${esc(e.weapon)}</div>`).join("")}`;
      }
      panel.innerHTML = h;
      panel.querySelectorAll("[data-r]").forEach((a) => a.addEventListener("click", (e) => { e.preventDefault(); show("region", a.dataset.r, true); }));
      panel.scrollTop = 0;
      if (user && window.innerWidth < 900) panel.scrollIntoView({ behavior: "smooth", block: "start" });
    }
    show("region", arg && regOf(arg) ? arg : "might");
    main.appendChild(S.el(`<h3>ขนาดและกติกา</h3>`));
    main.appendChild(S.el(`<div class="tablewrap"><table><thead><tr>${Object.keys(T.size[0]).map((k) => `<th>${esc(k)}</th>`).join("")}</tr></thead><tbody>${T.size.map((r) => `<tr>${Object.values(r).map((v) => `<td>${esc(v.replace(/\*\*/g, ""))}</td>`).join("")}</tr>`).join("")}</tbody></table></div>`));
    main.appendChild(S.el(`<details><summary>ค่าแกนต่อโหนด / กติกาโหนด</summary>${S.md(T.md.rules)}</details>`));
    main.appendChild(S.el(`<details><summary>Inkstones (${T.inkstones.length}) และช่อง ${T.sockets.length} ช่อง</summary><ul>${T.inkstones.map((x) => `<li><b>${esc(x.name)}</b> <code>${esc(x.id)}</code>: ${esc(x.transform)} <i>(${esc(x.example)})</i></li>`).join("")}</ul></details>`));
    main.appendChild(S.el(`<details><summary>รอบแรก (Phase 1 slice ~120 จุด)</summary>${S.md(T.md.slice)}</details>`));
  };

  // ============================================================ HOOKS
  const KIND_TH = { event: "เหตุการณ์ (event)", enemy_state: "สถานะศัตรู (enemy state)", hero_state: "สถานะตัวเอง (hero state)", resource: "ทรัพยากร (resource)" };
  S.views.hooks = function (main, sec, arg) {
    const c = S.cat, hooks = c.grammar.hooks, idx = c.hook_index;
    main.appendChild(S.el(`<p class="lead">ตะขอ ${hooks.length} คำคือภาษาเดียวที่ชิ้นทั้งหมดใช้คุยกัน รูปทรง: ● เหตุการณ์ ◆ สถานะศัตรู ■ สถานะตัวเอง ▼ ทรัพยากร · สีตามแกนที่ผลิตมันเป็นหลัก (เทา = ทุกแกน) กดตะขอเพื่อดูว่าใครผลิต ใครใช้ และวงจรไหนผ่านมัน</p>`));
    const wrap = S.el(`<div class="split"><div class="left"></div><div class="panel" aria-live="polite"></div></div>`);
    main.appendChild(wrap);
    const left = wrap.querySelector(".left"), panel = wrap.querySelector(".panel");
    // graph: hook -> hook when one piece consumes A and produces B
    const edges = new Map();
    const pieces = [];
    c.skills.skills.forEach((p) => pieces.push({ n: p.name, layer: "skill", c: p.consumes, p: p.produces }));
    c.runes.runes.forEach((p) => pieces.push({ n: p.name, layer: "rune", c: p.consumes, p: p.produces }));
    c.tree.notables.concat(c.tree.keystones).forEach((p) => pieces.push({ n: p.name, layer: "tree", c: p.consumes, p: p.produces }));
    pieces.forEach((p) => p.c.forEach((a) => p.p.forEach((b) => { if (a !== b) { const k = a + ">" + b; if (!edges.has(k)) edges.set(k, []); edges.get(k).push(p.n); } })));
    const order = ["event", "enemy_state", "hero_state", "resource"];
    const sorted = hooks.slice().sort((a, b) => order.indexOf(a.kind) - order.indexOf(b.kind));
    const pos = {};
    sorted.forEach((h, i) => { pos[h.id] = pt(250, -90 + (360 * i) / sorted.length); });
    const col = (h) => AXCOL[h.axis] || AXCOL.shared;
    let g = `<svg viewBox="-330 -310 660 620" width="100%" style="max-height:70vh" role="img" aria-label="กราฟตะขอ"><g class="edges">`;
    edges.forEach((names, k) => {
      const [a, b] = k.split(">"), [x1, y1] = pos[a], [x2, y2] = pos[b];
      g += `<path data-a="${a}" data-b="${b}" d="M${f1(x1)},${f1(y1)} Q0,0 ${f1(x2)},${f1(y2)}" fill="none" stroke="${col(S.hook(a))}" stroke-opacity=".16" stroke-width="${Math.min(4, 0.6 + names.length * 0.5)}"><title>${esc(a)} → ${esc(b)}: ${esc(names.join(", "))}</title></path>`;
    });
    g += `</g>`;
    sorted.forEach((h) => {
      const [x, y] = pos[h.id], ang = Math.atan2(y, x) * 180 / Math.PI, [lx, ly] = pt(268, ang);
      const shape = h.kind === "event" ? `<circle cx="${f1(x)}" cy="${f1(y)}" r="7"/>` : h.kind === "enemy_state" ? `<rect x="${f1(x) - 6}" y="${f1(y) - 6}" width="12" height="12" transform="rotate(45 ${f1(x)} ${f1(y)})"/>` : h.kind === "hero_state" ? `<rect x="${f1(x) - 6}" y="${f1(y) - 6}" width="12" height="12"/>` : `<path d="M${f1(x)},${f1(y) + 8} L${f1(x) - 7},${f1(y) - 5} L${f1(x) + 7},${f1(y) - 5} Z"/>`;
      g += `<g class="hit" data-h="${h.id}" fill="${col(h)}">${shape}<text x="${f1(lx)}" y="${f1(ly) + 3}" font-size="11" fill="var(--ink)" text-anchor="${Math.abs(ang) > 90 ? "end" : "start"}">${esc(h.id)}</text></g>`;
    });
    g += `</svg>`;
    left.appendChild(S.el(`<div class="card" style="padding:6px"><h4 style="margin:2px 4px">กราฟการเชื่อม: เส้น A → B = มีชิ้นที่กิน A แล้วให้ B (${edges.size} เส้น)</h4>${g}<p class="src" style="margin:0 4px">กดตะขอในกราฟเพื่อเน้นเส้นเข้า/ออก</p></div>`));
    order.forEach((k) => {
      const list = hooks.filter((h) => h.kind === k);
      left.appendChild(S.el(`<h3>${KIND_TH[k]} · ${list.length}</h3>`));
      left.appendChild(S.el(`<div class="tablewrap"><table><thead><tr><th>ตะขอ</th><th>ความหมาย</th><th>ผลิต</th><th>ใช้</th><th>วงจร</th></tr></thead><tbody>${list.map((h) => `<tr class="row" data-h="${h.id}"><td>${S.hookChip(h.id)}</td><td>${esc(h.desc)}${h.duration ? ` <small>(${esc(h.duration)})</small>` : ""}</td><td class="num">${idx[h.id].producers.length}</td><td class="num">${idx[h.id].consumers.length}</td><td class="num">${idx[h.id].engines.length}</td></tr>`).join("")}</tbody></table></div>`));
    });
    left.appendChild(S.el(`<h3>กฎแปลง / นับเป็น (${c.grammar.conversions.length})</h3>`));
    left.appendChild(S.el(`<div class="tablewrap"><table><thead><tr><th>id</th><th>กฎ</th><th>อยู่ที่</th><th>ทำไมเป็นการเชื่อม</th></tr></thead><tbody>${c.grammar.conversions.map((x) => `<tr><td><code>${esc(x.id)}</code></td><td>${esc(x.rule)}</td><td>${esc(x.where)}</td><td>${esc(x.why)}</td></tr>`).join("")}</tbody></table></div>`));
    left.appendChild(S.el(`<details><summary>ผลตรวจครอบคลุมในเอกสาร (§7, นับด้วยสคริปต์ของ designer)</summary><div class="tablewrap"><table><thead><tr><th>hook</th><th>ผลิต (skill/rune/tree)</th><th>ใช้</th><th>OK</th></tr></thead><tbody>${c.grammar.coverage.map((x) => `<tr><td>${S.hookChip(x.hook)}</td><td>${esc(x.producers)}</td><td>${esc(x.consumers)}</td><td>${esc(x.ok)}</td></tr>`).join("")}</tbody></table></div><p class="src">ตัวเลขในตารางด้านบน (หน้านี้) นับจากคอลัมน์ consumes/produces จริงของแต่ละชิ้น จึงอาจต่างจาก §7 เล็กน้อย: §7 นับคีย์สโตนจากข้อความ และนับ "+fight" แยก</p></details>`));
    left.querySelectorAll("[data-h]").forEach((el) => el.addEventListener("click", (e) => { if (e.target.closest("a")) return; select(el.dataset.h, true); }));

    function list(arr) {
      if (!arr.length) return `<p><small>ไม่มีชิ้นในเนื้อหา (ตัวเกมเองอาจสร้าง: เช่น การโจมตีพื้นฐาน, ศัตรูตี, เริ่มเวฟ)</small></p>`;
      const by = {};
      arr.forEach((p) => (by[p.layer] = by[p.layer] || []).push(p));
      return Object.entries(by).map(([l, ps]) => `<div><small><b>${esc(l)}</b> (${ps.length})</small><br>${ps.map((p) => {
        const ax = String(p.axis || "").split("/")[0];
        return `<span class="tag" style="border-left:3px solid ${AXCOL[ax] || AXCOL.shared}" title="${esc(p.axis)}">${esc(p.name)}</span>`;
      }).join("")}</div>`).join("");
    }
    function select(id, user) {
      const h = S.hook(id), x = idx[id];
      if (!h) return;
      left.querySelectorAll("path[data-a]").forEach((p) => {
        const on = p.dataset.a === id || p.dataset.b === id;
        p.setAttribute("stroke-opacity", on ? ".75" : ".05");
        p.setAttribute("stroke", on ? (p.dataset.a === id ? "var(--ink)" : col(S.hook(p.dataset.a))) : col(S.hook(p.dataset.a)));
      });
      const outs = [...edges.keys()].filter((k) => k.startsWith(id + ">")).map((k) => k.split(">")[1]);
      const ins = [...edges.keys()].filter((k) => k.endsWith(">" + id)).map((k) => k.split(">")[0]);
      let s = `<h3>${S.hookChip(id, true)}</h3><p>${esc(KIND_TH[h.kind])} · แกนหลัก ${h.axis === "shared" ? "ทุกแกน" : S.axisChip(h.axis)}</p><p>${esc(h.desc)}</p>${h.duration ? `<p><small>ระยะเวลา: ${esc(h.duration)}</small></p>` : ""}`;
      s += `<h4>ผลิตโดย (${x.producers.length})</h4>${list(x.producers)}`;
      s += `<h4>ใช้โดย (${x.consumers.length})</h4>${list(x.consumers)}`;
      s += `<h4>ต่อจากตะขอ (มีชิ้นที่กิน X แล้วให้ ${esc(id)})</h4><div>${ins.map((i) => S.hookChip(i)).join("") || "-"}</div>`;
      s += `<h4>ต่อไปยัง (ชิ้นที่กิน ${esc(id)} แล้วให้ Y)</h4><div>${outs.map((i) => S.hookChip(i)).join("") || "-"}</div>`;
      const eng = c.engines.engines.filter((e) => x.engines.includes(e.id));
      s += `<h4>วงจรที่ผ่าน (${eng.length})</h4>${eng.map((e) => `<div style="margin:3px 0"><b>${esc(e.id)} ${esc(e.name)}</b><br>${S.chain(e.loop)}</div>`).join("") || "-"}`;
      if (h.doc_producers || h.doc_consumers || h.doc_readers) {
        s += `<details><summary>ข้อความในเอกสาร</summary>${h.doc_producers ? `<p><b>Main producers:</b> ${esc(h.doc_producers)}</p>` : ""}${h.doc_consumers ? `<p><b>Consumers:</b> ${esc(h.doc_consumers)}</p>` : ""}${h.doc_readers ? `<p><b>Read by:</b> ${esc(h.doc_readers)}</p>` : ""}</details>`;
      }
      panel.innerHTML = s;
      if (location.hash !== "#hooks/" + id) history.replaceState(null, "", "#hooks/" + id);
      if (user && window.innerWidth < 900) panel.scrollIntoView({ behavior: "smooth", block: "start" });
    }
    select(arg && S.hook(arg) ? arg : "stagger");
  };

  // ============================================================ DAMAGE & STATS
  S.views.damage = function (main) {
    const c = S.cat, st = c.stats, rules = st.rules, D = window.ZorxDamage;
    main.appendChild(S.el(`<p class="lead">สูตรเดียวกันทั้งผู้เล่นและมอนสเตอร์ ค่าคงที่มาจาก <code>data/build/rules.json</code> (ข้อมูลจริง) ตัวคำนวณด้านล่างเป็นสำเนา JS ของ <code>logic/build/damage.gd</code> (ไฟล์ <code>js/damage.js</code>)</p>`));
    main.appendChild(S.el(`<div class="formula">ชุดค่า (set):  กายภาพ = ATK × power, PEN vs DEF    |    เวท = MATK × power, MPEN vs MDEF   (1 ครั้งตี = 1 ชุด; สกิล 2 ส่วนตีแยกกัน)
คริต:     โอกาส = ${rules.base_crit_rate} + crit_rate − crit_guard   (ผลลัพธ์ตัดที่ 0..${rules.crit_rate_max}; crit_rate ไม่มีเพดาน)
คู่ A (ไม่คริต): d = (PEN − DEF)/100 ;  d < ${rules.pen_knee} → A = d + 1 ;  ไม่งั้น A = d × ${rules.pen_slope} ${rules.pen_offset < 0 ? "−" : "+"} ${Math.abs(rules.pen_offset)}     (ต่อเนื่องที่จุดหัก)
คู่ A (คริต):   A = (crit_damage − crit_resist)/100   ← ไม่สน DEF/MDEF ;  crit_damage เริ่มที่ ${rules.base_crit_damage}
คู่ B:          1 + (damage_bonus − damage_reduction)/100
คู่ C (ต่อธาตุ): 1 + (element_bonus − (resist − element_pen))/100   ; pen ลด resist ได้ถึง 0 เท่านั้น ; ธาตุกลาง (neutral) = 1
ทุกคู่ต่ำสุด ${rules.pair_floor} (ลดได้มากสุด 80%)   ·   A สูงสุด ×${rules.a_cap} (ทั้งทาง PEN และคริต)
รวม = base × A × B × C  +  max(0, flat_damage − flat_reduction) × B × C   (flat ไม่คูณ A) → ปัดเศษ, ต่ำสุด ${rules.min_damage}</div>`));
    main.appendChild(S.el(`<p class="src">ธาตุ: ${rules.types.map((t) => `<span class="tag">${esc(t)}</span>`).join("")} (กายภาพไม่ใช่ธาตุ ไฟดาบ = กายภาพ+ไฟ, ลูกไฟ = เวท+ไฟ) · ชุดค่าเริ่มต้นเมื่อไม่มีแท็ก attack/spell: ${esc(rules.default_set)}</p>`));

    // ---- calculator
    main.appendChild(S.el(`<h3>เครื่องคิดเลข (Calculator)</h3>`));
    const mons = st.profiles;
    const field = (k, label, v, extra) => `<label>${label}<input type="number" step="any" name="${k}" value="${v}" ${extra || ""}></label>`;
    const form = S.el(`<form class="card" onsubmit="return false">
      <div class="calc">
        <label>ชุดค่า (set)<select name="set"><option value="physical">กายภาพ ATK/PEN vs DEF</option><option value="magic">เวท MATK/MPEN vs MDEF</option></select></label>
        <label>เป้าหมายสำเร็จรูป (data/build/monster_defense.json)<select name="preset"><option value="">กำหนดเอง</option>${mons.map((m) => `<option value="${m.id}">${esc(m.id)} (${esc(m.rank)}, ${esc(m.band)})</option>`).join("")}</select></label>
        ${field("atk", "ATK / MATK", 100)}${field("power", "พลังสกิล (power ×)", 1)}${field("increased", "increased % (บวกรวม)", 0)}${field("more", "more % (คูณ)", 0)}
        ${field("pen", "PEN / MPEN", 50)}${field("def", "DEF / MDEF เป้าหมาย", 100)}
        ${field("crit_rate", "crit_rate (+ฐาน " + rules.base_crit_rate + ")", 0)}${field("crit_damage", "crit_damage (+ฐาน " + rules.base_crit_damage + ")", 0)}
        ${field("crit_guard", "crit_guard เป้าหมาย", 10)}${field("crit_resist", "crit_resist เป้าหมาย", 10)}
        ${field("damage_bonus", "damage_bonus %", 0)}${field("damage_reduction", "damage_reduction % เป้าหมาย", 5)}
        <label>ธาตุ<select name="element">${rules.types.map((t) => `<option>${t}</option>`).join("")}</select></label>
        ${field("element_bonus", "element_bonus %", 0)}${field("element_pen", "element_pen %", 0)}${field("element_resist", "element_resist % (ลบ = อ่อน)", 0)}
        ${field("flat_damage", "flat_damage", 0)}${field("flat_reduction", "flat_reduction", 0)}
        <label>ห้ามคริต (Steady Hand)<select name="cannot_crit"><option value="">ไม่</option><option value="1">ใช่</option></select></label>
      </div><div class="out"></div><p class="src mirror"></p></form>`);
    main.appendChild(form);
    const out = form.querySelector(".out");
    const val = () => { const o = {}; new FormData(form).forEach((v, k) => (o[k] = v)); return o; };
    function applyPreset() {
      const id = form.preset.value; if (!id) return;
      const m = mons.find((x) => x.id === id), set = form.set.value;
      form.def.value = set === "magic" ? m.mdef : m.def;
      form.crit_guard.value = m.crit_guard; form.crit_resist.value = m.crit_resist; form.damage_reduction.value = m.damage_reduction;
      form.element_resist.value = m.element_resist[form.element.value] || 0;
    }
    function calc() {
      const r = D.compute(Object.assign(val(), { cannot_crit: !!form.cannot_crit.value }), rules);
      out.innerHTML = [
        ["ดาเมจไม่คริต", r.normal, `A = ${r.aN.toFixed(3)} (d = ${r.d.toFixed(2)}${r.d >= rules.pen_knee ? ", เลยจุดหัก" : ""})`],
        ["ดาเมจคริต", r.crit, `A = ${r.aC.toFixed(3)} (crit_damage ${r.critDamage})`],
        ["ค่าเฉลี่ยต่อครั้ง", r.expected.toFixed(1), `โอกาสคริต ${r.chance.toFixed(1)}%`],
        ["ฐาน (ก่อนคู่)", r.base.toFixed(1), `B = ${r.b.toFixed(3)} · C = ${r.c.toFixed(3)}`],
        ["ส่วน flat", r.flatPart.toFixed(1), "× B × C, ไม่คูณ A"],
      ].map(([t, v, s]) => `<div><small>${t}</small><b>${v}</b><small>${s}</small></div>`).join("");
    }
    form.addEventListener("input", (e) => { if (["preset", "set", "element"].includes(e.target.name)) applyPreset(); calc(); });
    form.addEventListener("change", (e) => { if (["preset", "set", "element"].includes(e.target.name)) { applyPreset(); calc(); } });
    calc();
    // mirror self-check against the numbers the docs say the GDScript tests produce
    const chk = [
      ["PEN 1000 vs DEF 371, ไม่มีเพดาน → A = 12.08", Math.abs(D.penMultiplier(1000, 371, Object.assign({}, rules, { a_cap: 0 })) - 12.08) < 0.005],
      ["crit_damage 671 vs crit_resist 0, ไม่มีเพดาน → A = 6.71", Math.abs(D.critMultiplier(671, 0, Object.assign({}, rules, { a_cap: 0 })) - 6.71) < 0.005],
      ["Edge Cast ใบดาบ 0.6×ATK100 ×1.25 vs DEF 300 → 15", D.compute({ atk: 100, power: 0.6, more: 25, pen: 0, def: 300, cannot_crit: true }, rules).normal === 15],
      ["Edge Cast Ember Bolt 1.8×MATK100 ×1.25 vs MDEF 300 → 45", D.compute({ atk: 100, power: 1.8, more: 25, pen: 0, def: 300, cannot_crit: true }, rules).normal === 45],
      ["…เดียวกัน vs MDEF 0 → 225", D.compute({ atk: 100, power: 1.8, more: 25, pen: 0, def: 0, cannot_crit: true }, rules).normal === 225],
    ];
    form.querySelector(".mirror").innerHTML = `ตรวจสำเนาสูตรกับตัวเลขทดสอบในเอกสาร: ${chk.map(([t, ok]) => `<span style="color:${ok ? "var(--data)" : "var(--might)"}">${ok ? "✓" : "✗"} ${esc(t)}</span>`).join(" · ")}<br>ไม่รวม: แปลงธาตุ, gain_as, stat_as, หลายธาตุในครั้งเดียว, อาการ (ailment) ตัวคำนวณนี้ใช้ธาตุเดียวต่อครั้งตี`;
    window.__mirrorChecks = chk;

    // ---- item stat tiers (real data)
    const it = st.item_stats;
    main.appendChild(S.el(`<h3>ระดับค่าไอเทม (data/build/item_stats.json, epic กลาง)</h3>`));
    main.appendChild(S.el(`<p class="src">แบนด์ = โซน: ${it.bands.map((b) => `${b.id} ${b.zone} (เลเวลของ ${b.gear_level})`).join(" · ")} · สุ่ม ±${it.roll_spread * 100}% × rarity (${it.rarities.map((r) => `${r.id} ×${r.roll_mul}, ${r.substats} sub`).join(", ")})</p>`));
    main.appendChild(S.el(`<div class="tablewrap"><table><thead><tr><th>ค่า</th><th>กลุ่ม</th><th>ชุด</th><th>main b1</th><th>b2</th><th>b3</th><th>b4</th><th>sub b1</th><th>b2</th><th>b3</th><th>b4</th><th>implicit</th></tr></thead><tbody>${Object.entries(it.stats).map(([k, v]) => `<tr><td><code>${esc(k)}</code>${v.typed ? " <small>(ต่อธาตุ)</small>" : ""}</td><td>${esc(v.group)}</td><td>${esc(v.set)}</td>${v.main.map((x) => `<td class="num">${x}</td>`).join("")}${v.sub.map((x) => `<td class="num">${x}</td>`).join("")}<td>${v.implicit ? esc(v.implicit.join(" / ")) : ""}</td></tr>`).join("")}</tbody></table></div>`));
    main.appendChild(S.el(`<details><summary>ช่องใส่ไอเทมและค่าหลักที่สุ่มได้</summary><ul>${Object.entries(it.slots).filter(([k]) => !k.startsWith("_")).map(([k, v]) => `<li><b>${esc(k)}</b>: ${esc((v.main || []).join(", "))}${v.implicit ? " · implicit " + esc(v.implicit.join("/")) : ""}</li>`).join("")}</ul><p>ไลน์ลูกผสม (rare+): ${esc(it.hybrid.pairs.map((p) => p.join("+")).join(", "))} ×${it.hybrid.factor}</p></details>`));

    // ---- monster profiles (real data, computed like stat_tables.gd profile())
    main.appendChild(S.el(`<h3>ค่าป้องกันมอนสเตอร์ (คำนวณจาก data/build/monster_defense.json)</h3>`));
    main.appendChild(S.el(`<p class="src">โปรไฟล์ = แบนด์ × ตระกูล × ยศ × ตัวเอง (เหมือน <code>stat_tables.gd profile()</code>) · ยังไม่ต่อเข้าเกมจริง (มอนสเตอร์ในเกมยังใช้ data/combat/combat.json)</p>`));
    const favTh = { none: "ไม่มี (บอสเฉลี่ย)", magic: "เวท", pen: "PEN", crit: "คริต", hybrid: "ลูกผสม" };
    main.appendChild(S.el(`<div class="tablewrap"><table><thead><tr><th>มอนสเตอร์</th><th>ยศ</th><th>แบนด์</th><th>DEF</th><th>MDEF</th><th>crit_resist</th><th>crit_guard</th><th>DR %</th><th>status_resist</th><th>ธาตุ (ลบ = อ่อน)</th><th>เหมาะกับบิลด์</th></tr></thead><tbody>${mons.map((m) => `<tr${m.rank === "boss" ? ' style="font-weight:600"' : ""}><td>${esc(m.id)}</td><td>${esc(m.rank)}</td><td>${esc(m.band)}</td><td class="num">${f1(m.def)}</td><td class="num">${f1(m.mdef)}</td><td class="num">${m.crit_resist}</td><td class="num">${m.crit_guard}</td><td class="num">${m.damage_reduction}</td><td class="num">${m.status_resist}</td><td>${Object.entries(m.element_resist).map(([e, v]) => `${e} ${v > 0 ? "+" : ""}${v}`).join(", ")}</td><td>${m.favours ? esc(favTh[m.favours] || m.favours) : ""}</td></tr>`).join("")}</tbody></table></div>`));
    const pairs = Object.entries(st.monster_data.pairs).filter(([k]) => !k.startsWith("_"));
    main.appendChild(S.el(`<p class="src">คู่บอส: ${pairs.map(([k, p]) => `${esc(k)} = ${esc(p.monsters.join(" + "))} → ${esc(favTh[p.favours] || p.favours)}`).join(" · ")}</p>`));

    // ---- balance check (doc)
    main.appendChild(S.el(`<h3>ผลตรวจสมดุล: บอสไหนเข้าทางบิลด์ไหน (ค่าเทียบ PEN ล้วน = 1.00)</h3>`));
    main.appendChild(S.el(`<p class="src">จากเอกสาร stats_items_monsters.md §5 (วัดด้วย tools/balance/build_balance.gd, ล็อกด้วย tests/test_build_balance.gd) ตัวหนา = ผู้ชนะ</p>`));
    const bal = st.balance;
    main.appendChild(S.el(`<div class="tablewrap"><table><thead><tr>${Object.keys(bal[0]).map((k) => `<th>${esc(k)}</th>`).join("")}</tr></thead><tbody>${bal.map((r) => `<tr>${Object.values(r).map((v) => `<td>${S.md(v).replace(/^<div class="md"><p>|<\/p><\/div>$/g, "")}</td>`).join("")}</tr>`).join("")}</tbody></table></div>`));
    main.appendChild(S.el(`<details><summary>คริตต่อแบนด์ vs crit_guard บอส</summary><div class="tablewrap"><table><thead><tr>${Object.keys(st.crit_bands[0]).map((k) => `<th>${esc(k)}</th>`).join("")}</tr></thead><tbody>${st.crit_bands.map((r) => `<tr>${Object.values(r).map((v) => `<td>${esc(v.replace(/\*\*/g, ""))}</td>`).join("")}</tr>`).join("")}</tbody></table></div></details>`));
    main.appendChild(S.el(`<details><summary>มอนสเตอร์ตีผู้เล่น (แทงค์ vs ตัวทำดาเมจ)</summary><div class="tablewrap"><table><thead><tr>${Object.keys(st.monsters_vs_players[0]).map((k) => `<th>${esc(k)}</th>`).join("")}</tr></thead><tbody>${st.monsters_vs_players.map((r) => `<tr>${Object.values(r).map((v) => `<td>${esc(v)}</td>`).join("")}</tr>`).join("")}</tbody></table></div></details>`));
    main.appendChild(S.el(`<details><summary>ค่าแกน 4 ค่าแปลงเป็นค่าสเตต</summary><div class="tablewrap"><table><thead><tr><th>แกน</th><th>ค่าแกน</th><th>ความหมาย</th><th>ต่อแต้ม</th><th>ที่ 100</th></tr></thead><tbody>${c.grammar.attributes.map((a) => `<tr><td>${S.axisChip(a.axis)}</td><td>${esc(a.name)}</td><td>${esc(a.meaning)}</td><td>${esc(a.per_point)}</td><td>${esc(a.at_100)}</td></tr>`).join("")}</tbody></table></div></details>`));
    main.appendChild(S.el(`<details><summary>ข้อความเต็มจากเอกสาร (สูตร, ไอเทม, มอนสเตอร์)</summary>${S.md(st.md.formula)}${S.md(st.md.items)}${S.md(st.md.monsters)}</details>`));
  };

  // ============================================================ DECISIONS
  S.views.decisions = function (main) {
    const d = S.cat.decisions;
    main.appendChild(S.el(`<p class="lead">ที่ Boss ตัดสินแล้ว (ด้านบน) และคำถามที่ยังเปิด (ด้านล่าง) ดึงตรงจากเอกสาร แสดงตามที่เขียนไว้</p>`));
    main.appendChild(S.el(`<h3>Boss ตัดสินแล้ว</h3>`));
    main.appendChild(S.el(`<div class="card">${S.md(d.log)}</div>`));
    main.appendChild(S.el(`<div class="card" style="margin-top:8px">${S.md(d.v31)}</div>`));
    main.appendChild(S.el(`<div class="card" style="margin-top:8px">${S.md(d.damage_v2)}</div>`));
    main.appendChild(S.el(`<div class="card" style="margin-top:8px"><h4>ค่าแกน 4 ค่า (Boss 2026-12-01)</h4>${S.md(d.attributes)}</div>`));
    main.appendChild(S.el(`<h3>คำถามที่ยังเปิด</h3>`));
    main.appendChild(S.el(`<div class="card"><h4>Phase 1 (phase1_plan.md §8) ทุกข้อมีคำแนะนำ</h4>${S.md(d.plan_open.replace(/^#.*\n/, ""))}</div>`));
    main.appendChild(S.el(`<div class="card" style="margin-top:8px"><h4>ความเสียหาย / ไอเทม (stats_items_monsters.md §6) ข้อที่ขีดฆ่า = ตัดสินแล้ว</h4>${S.md(d.stats_open.replace(/^#.*\n/, ""))}</div>`));
    main.appendChild(S.el(`<div class="card" style="margin-top:8px"><h4>design_v3 §12 (บางข้อปิดแล้วใน decision log ด้านบน: D1, D2, D3, D4, D6, D9; D7 รอ)</h4>${S.md(d.v3_open.replace(/^#.*\n/, ""))}</div>`));
    main.appendChild(S.el(`<details><summary>งานโค้ด/ข้อมูลที่ต้องทำ (phase1_plan.md §3)</summary>${S.md(d.plan_changes)}</details>`));
    main.appendChild(S.el(`<details><summary>ขอบเขตรอบแรก (phase1_plan.md §1)</summary>${S.md(d.plan_scope)}</details>`));
    main.appendChild(S.el(`<details><summary>ทุกบรรทัดที่อ้าง "Boss + วันที่" ในเอกสาร 8 ไฟล์ (${d.stamps.length})</summary><ul>${d.stamps.map((s) => `<li><code>${esc(s.doc)}:${s.line}</code> ${esc(s.text)}</li>`).join("")}</ul></details>`));
  };

  // short intros for generic tables
  S.views.skills_intro = (head) => head.appendChild(S.el(`<p class="lead">คลังกลาง 50 สกิล (การ์ดไหนก็ใช้ได้ ถ้าอาวุธตรง) กดแถวเพื่อดูส่วนดาเมจและโน้ต AI · ชุดค่า: physical = ATK/PEN, magic = MATK/MPEN, both = 2 ส่วนคนละชุด, adaptive = ตามอาวุธ (โฟกัสเป็นเวท)</p>`));
  S.views.runes_intro = (head) => head.appendChild(S.el(`<p class="lead">7 หมวด + Legend ใส่ได้ ≤3 ต่อสกิล หมวดละ 1, ใช้ Ink (cap 4 + floor(L×0.4)); ระดับ I ไม่ต้องมีค่าแกน, II = 15, III = 35, Legend = 30+15 สองแกน</p>`));
  S.views.engines_intro = (head) => head.appendChild(S.el(`<p class="lead">40 วงจรบิลด์ตัวอย่าง (ตรวจด้วยสคริปต์ของ designer) วงจร = ตะขอต่อกันจนวนกลับ แต้มเป็นประมาณการจาก Gravestroke / Inkwright / Vowkeeper / Swiftquill (งบ 57 ที่ cap 50)</p>`));
  S.views.weapons_intro = (head) => head.appendChild(S.el(`<p class="lead">อาวุธ 8 แบบ ไม่ล็อกการ์ด แบนด์ 1 ไม่ต้องมีค่าแกน "grip" = โหนดเด่นของแต่ละแกนที่ทำงานกับอาวุธกลุ่มนั้น (Heavy = สองมือ, Close = มือเดียว, Far = ธนู/โฟกัส) ทุกอาวุธมี grip ทุกแกน</p>`));
})();
