// zorx Game Studio: Icons gallery. Read-only view of the build-system icon review set (img/icons, copied by
// tools/ui/studio_icons.py). Toggles: backdrop (dark / paper), size (48 / 128), rune tier (I / II / III overlay).
(function () {
  "use strict";
  const S = window.Studio;
  const esc = (s) => S.esc(s);

  S.views.icons = function (main) {
    const st = (S.state.icons = S.state.icons || { bg: "dark", px: 128, tier: 1, kind: "all" });
    const info = S.cat.icons || {};
    const skills = S.cat.skills.skills, runes = S.cat.runes.runes;
    const have = (r) => r.icon && !r.icon.missing;
    main.appendChild(S.el(`<div class="note"><b>review · ยังไม่อนุมัติเข้าเกม</b> ไอคอนชุดนี้เป็นงานตรวจของ UX (กรอบวาดด้วยโค้ด, ภาพกลางสร้างด้วยเครื่องมือภาพ) ยังไม่ได้นำเข้า <code>art/</code> ·
      มีไอคอนแล้ว ${skills.filter(have).length}/${skills.length} สกิล, ${runes.filter(have).length}/${runes.length} รูน ·
      ขนาดไฟล์ในหน้านี้ ${Math.round((info.bytes || 0) / 1024)} KB · ที่ 48 px ไม่แสดงตราอาวุธ (ดูใน tooltip ภายหลัง) · สไตล์: <code>docs/design/skill_system/icon_style.md</code></div>`));
    const bar = S.el(`<div class="filters icon-bar">
      <label>พื้นหลัง <select data-k="bg"><option value="dark">มืด (dark)</option><option value="paper">กระดาษ (paper)</option></select></label>
      <label>ขนาด <select data-k="px"><option value="48">48 px (มือถือ)</option><option value="128">128 px</option></select></label>
      <label>ระดับรูน <select data-k="tier"><option value="1">I</option><option value="2">II</option><option value="3">III</option></select></label>
      <label>แสดง <select data-k="kind"><option value="all">ทั้งหมด</option><option value="skills">สกิล</option><option value="runes">รูน</option><option value="missing">ที่ยังไม่มีไอคอน</option></select></label>
    </div>`);
    bar.querySelectorAll("select").forEach((sel) => {
      sel.value = String(st[sel.dataset.k]);
      sel.onchange = () => { const k = sel.dataset.k; st[k] = k === "px" || k === "tier" ? +sel.value : sel.value; draw(); };
    });
    main.appendChild(bar);
    // colour legend (Boss 2026-12-02 scheme; values from S.cat.icons.palette, written by tools/ui/studio_icons.py)
    const pal = info.palette || {};
    const chip = (e) => `<span class="lg-chip"><i style="background:${esc(e.hex)}"></i><b>${esc(e.th)}</b> <span>${esc(e.en)} · <code>${esc(e.hex)}</code></span></span>`;
    if (pal.elements) {
      main.appendChild(S.el(`<div class="icon-legend">
        <div><h4>ธาตุ (สกิล + รูนธาตุ) · Elements</h4>${pal.elements.map(chip).join("")}</div>
        <div><h4>หมวดรูน · Rune categories</h4>${pal.categories.map(chip).join("")}</div>
        <div><h4>รูปกรอบ · Frame shapes</h4><p class="lg-note">สกิล: กายภาพ = สี่เหลี่ยมมุมมน · เวท = วงกลม · สองชุด = สี่เหลี่ยมมนมาก · ไม่มีดาเมจ (ฮีล/บัฟ/เคลื่อนที่) = หกเหลี่ยม<br>
        รูน: Shape = ข้าวหลามตัด · Element = วงกลม · Power = สี่เหลี่ยม · Tempo = หกเหลี่ยมแบน · Affliction = สามเหลี่ยม · Ward = โล่ · Trigger = แปดเหลี่ยม · Legend = ดาว 8 แฉก (ไม่มีระดับ)<br>
        ระดับรูน I/II/III = จุด 1/2/3 ใต้กรอบ (+ หมุดขอบที่ II, มงกุฎทองที่ III) · ตราอาวุธมุมขวาล่างเฉพาะ 128 px ขึ้นไป</p></div>
      </div>`));
    }
    const host = document.createElement("div");
    main.appendChild(host);

    function tierOverlay(r) {
      if (!have(r) || r.legend || r.group === "legend") return "";
      const fr = (info.tiers || {})[r.icon.frame];
      const src = fr && fr[String(st.tier)] && fr[String(st.tier)][String(st.px)];
      return src ? `<img class="icon tier" loading="eager" width="${st.px}" height="${st.px}" src="${esc(src)}" alt="">` : "";
    }
    function cell(r, kind) {
      const tierless = kind === "runes" && (r.legend || r.group === "legend");
      return `<a class="icell" href="#${kind}" title="${esc(r.id)}${have(r) ? "" : " · ยังไม่มีไอคอน"}">
        <span class="istack" style="width:${st.px}px;height:${st.px}px">${S.iconImg(r.icon, st.px, r.name, true)}${kind === "runes" ? tierOverlay(r) : ""}</span>
        <span class="iname">${esc(r.name)}</span>
        <span class="imeta">${esc(r.icon ? r.icon.frame || "" : "")}${tierless ? " · ไม่มีระดับ" : ""}${have(r) ? "" : " · ยังไม่มี"}</span></a>`;
    }
    function block(title, rows, kind) {
      if (!rows.length) return "";
      return `<h3>${esc(title)} (${rows.length})</h3><div class="igrid">${rows.map((r) => cell(r, kind)).join("")}</div>`;
    }
    function draw() {
      host.className = "icon-gallery bg-" + st.bg + " px-" + st.px;
      const pick = (rows) => st.kind === "missing" ? rows.filter((r) => !have(r)) : rows;
      let html = "";
      if (st.kind !== "runes") html += block("สกิล · Skills", pick(skills), "skills");
      if (st.kind !== "skills") html += block("รูน · Runes" + (st.kind === "missing" ? "" : ` (ระดับ ${"I".repeat(st.tier)})`), pick(runes), "runes");
      host.innerHTML = html || `<p>ไม่มีรายการ</p>`;
    }
    draw();
  };
})();
