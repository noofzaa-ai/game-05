"""Build-plan editor checks + screenshots (desktop + phone landscape). Fails on JS errors.

    python tools/game_studio/shots_plan.py [--channel chrome] [--prefix plan]

Builds a plan (tree nodes, weapon, band, 4 skills, runes, tiers, squad), copies the share code and link, reloads the
page via the link in a fresh browser context (empty storage), checks the plan round-trips, pastes a code, then presses
"Sim this build" (runner result or the copy-the-command fallback). Writes build/catalog_shots/<prefix>_*.png.
"""
import argparse
import json
import sys
sys.stdout.reconfigure(encoding="utf-8")
from pathlib import Path

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", default="http://127.0.0.1:8793/")
    ap.add_argument("--out", default=str(ROOT / "build" / "catalog_shots"))
    ap.add_argument("--prefix", default="plan")
    ap.add_argument("--channel", default="chrome")
    ap.add_argument("--real-sim", action="store_true", help="require a real runner result (runner on 8794 with --plan CLI)")
    ap.add_argument("--no-fake-runner", dest="fake_runner", action="store_false", help="skip the faked-runner results check")
    ap.add_argument("--sim-wait", type=int, default=240000, help="ms to wait for a runner result")
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    errors, report, fails = [], {}, []

    def check(cond, msg):
        if not cond:
            fails.append(msg)

    with sync_playwright() as p:
        browser = p.chromium.launch(channel=a.channel) if a.channel else p.chromium.launch()
        for label, vp in [("desktop", {"width": 1440, "height": 900}), ("phone", {"width": 844, "height": 390})]:
            phone = label == "phone"
            ctx = browser.new_context(viewport=vp, device_scale_factor=2 if phone else 1, is_mobile=phone, has_touch=phone,
                                      permissions=["clipboard-read", "clipboard-write"])
            page = ctx.new_page()
            page.on("pageerror", lambda e, l=label: errors.append(f"[{l}] pageerror: {e}"))
            page.on("console", lambda m, l=label: errors.append(f"[{l}] console.{m.type}: {m.text}")
                    if m.type == "error" and "8794" not in m.text and "ERR_CONNECTION_REFUSED" not in m.text else None)
            page.goto(a.url + "#tree", wait_until="networkidle")
            page.wait_for_selector("#pl .pl-skills")

            def shot(name, sel=None, full=False):
                if sel:
                    page.evaluate(f"document.querySelector('{sel}').scrollIntoView({{block: 'start'}}); scrollBy(0, -50)")
                    page.wait_for_timeout(120)
                page.screenshot(path=str(out / f"{a.prefix}_{label}_{name}.png"), full_page=full)

            # 1. build a plan: card + tree in plan mode
            page.select_option("#tf-card", "inkwright"); page.wait_for_timeout(300)
            page.click("#tf-plan"); page.wait_for_timeout(100)
            for nid in ["deep_well", "shatter_lore", "cold_margin"]:
                page.evaluate(f"window.__tree.click('{nid}')"); page.wait_for_timeout(80)
            page.click("#pl input[name=pl-kit][value=magic]", force=True); page.wait_for_timeout(80)
            page.click("#pl input[name=pl-band][value='3']", force=True); page.wait_for_timeout(80)
            # skills through the real picker (first) and the test hook (rest)
            page.click("#pl .pl-slot.empty .pl-add-skill"); page.wait_for_selector("dialog.pl-dlg[open]")
            page.fill("dialog .pl-q", "frost lance"); page.wait_for_timeout(80)
            shot("skill_picker")
            page.click("dialog [data-pick=frost_lance]"); page.wait_for_timeout(120)
            for sid in ["shatter_word", "hail_well", "ink_veil"]:
                page.evaluate(f"window.__plan.addSkill('{sid}')")
            # rune through the real picker, then tier III via the tier button
            page.click("#pl .pl-add-rune[data-s=frost_lance]"); page.wait_for_selector("dialog.pl-dlg[open]")
            shot("rune_picker")
            page.click("dialog [data-pick=frostbite]"); page.wait_for_timeout(120)
            page.click("#pl .pl-tier[data-s=frost_lance][data-k='0'][data-t='3']"); page.wait_for_timeout(80)
            page.evaluate("window.__plan.addRune('frost_lance', 'on_consume', 2)")
            page.evaluate("window.__plan.addRune('frost_lance', 'fork', 1)")  # fits (projectile)
            page.evaluate("window.__plan.addRune('ink_veil', 'ember_ink', 1)")  # misfit: not damaging -> warning
            page.select_option("#pl .pl-squad[data-i='0']", "partner_wall"); page.wait_for_timeout(80)
            # level: default 50 is left out of the code; 30 goes in right after insight
            check("level" not in page.evaluate("window.__plan.state().plan"), f"{label}: level 50 omitted")
            page.select_option("#pl-level", "30"); page.wait_for_timeout(80)
            keys = list(page.evaluate("window.__plan.state().plan").keys())
            check(keys[:6] == ["v", "card", "weapon_kit", "gear_band", "insight", "level"], f"{label}: level after insight {keys}")
            # edge: auto (omitted) -> keen picked: key right after gear_band; derived text shown in auto
            check(page.is_visible("#pl .pl-edge small"), f"{label}: derived edge shown in auto")
            page.click("#pl input[name=pl-edge][value=keen]", force=True); page.wait_for_timeout(80)
            keys = list(page.evaluate("window.__plan.state().plan").keys())
            check(keys[:6] == ["v", "card", "weapon_kit", "gear_band", "edge", "insight"], f"{label}: edge after gear_band {keys}")
            shot("edge", "#pl .pl-set")
            if phone:  # jump buttons (phone only)
                page.evaluate("scrollTo(0, 0)")
                page.click(".tree-tools .pl-jump"); page.wait_for_timeout(700)
                check(abs(page.evaluate("document.querySelector('#pl').getBoundingClientRect().top")) < 80, f"{label}: jump to plan")
                shot("jump_to_plan")
                page.click("#pl .pl-jump-tree"); page.wait_for_timeout(700)
                check(abs(page.evaluate("document.querySelector('.tree-full').getBoundingClientRect().top")) < 80, f"{label}: jump back to tree")
                shot("jump_tree_btn")
            st = page.evaluate("window.__plan.state()")
            report[f"{label}/built"] = {"code_len": len(st["code"]), "plan": st["plan"], "checks": [c["sev"] + ": " + c["text"] for c in st["checks"]]}
            check(len(st["plan"]["skills"]) == 4, f"{label}: 4 skills")
            check(len(st["plan"]["nodes"]) >= 5, f"{label}: tree nodes in plan")
            check(st["plan"]["weapon_kit"] == "magic" and st["plan"]["gear_band"] == 3, f"{label}: kit/band")
            check(any("Ember Ink" in c["text"] for c in st["checks"]), f"{label}: misfit rune reported")
            shot("editor", "#pl")
            shot("skills", "#pl .pl-skills")
            shot("checks", "#pl .pl-checks")
            # 2. share: copy code + link
            page.click("#pl-copy-code"); page.wait_for_timeout(100)
            clip = page.evaluate("navigator.clipboard.readText()")
            check(clip == st["code"], f"{label}: copied code == state code")
            page.click("#pl-copy-link"); page.wait_for_timeout(100)
            link = page.evaluate("navigator.clipboard.readText()")
            check(link.endswith("#plan=" + st["code"]), f"{label}: link carries the code")
            shot("share", "#pl .pl-top")
            # decode round trip in JS
            rt = page.evaluate(f"window.__plan.decode({json.dumps(st['code'])}).plan")
            check(rt == st["plan"], f"{label}: JS decode(encode(plan)) round-trips")
            bad = page.evaluate("[window.__plan.decode('zb1.@@@').error, window.__plan.decode('xx').error, window.__plan.decode('zb1.' + btoa('{\"v\":2}')).error]")
            check(all(bad), f"{label}: bad codes rejected {bad}")
            # 3. reload via link in a fresh context (no localStorage)
            ctx2 = browser.new_context(viewport=vp, device_scale_factor=2 if phone else 1, is_mobile=phone, has_touch=phone)
            p2 = ctx2.new_page()
            p2.on("pageerror", lambda e, l=label: errors.append(f"[{l}/link] pageerror: {e}"))
            p2.goto(link, wait_until="networkidle")
            p2.wait_for_selector("#pl .pl-skills")
            p2.wait_for_timeout(500)
            st2 = p2.evaluate("window.__plan.state()")
            report[f"{label}/link reload"] = {"same_plan": st2["plan"] == st["plan"], "name": st2["name"], "hash": p2.evaluate("location.hash"),
                                             "tree": p2.evaluate("window.__tree.state()")}
            check(st2["plan"] == st["plan"], f"{label}: link reload restores the same plan")
            p2.screenshot(path=str(out / f"{a.prefix}_{label}_link_reload.png"))
            p2.evaluate("document.querySelector('#pl').scrollIntoView({block: 'start'})"); p2.wait_for_timeout(100)
            p2.screenshot(path=str(out / f"{a.prefix}_{label}_link_reload_plan.png"))
            ctx2.close()
            # 4. paste import (makes a 2nd saved plan) + compare
            page.click("#pl-paste"); page.wait_for_selector("dialog.pl-dlg[open]")
            page.fill("dialog textarea", "zb1.broken!"); page.click("dialog .pl-do-import"); page.wait_for_timeout(80)
            check(page.is_visible("dialog .pl-paste-err"), f"{label}: paste error shown")
            shot("paste_error")
            page.fill("dialog textarea", link); page.click("dialog .pl-do-import"); page.wait_for_timeout(300)
            st3 = page.evaluate("window.__plan.state()")
            check(st3["saved"] >= 2, f"{label}: paste created a saved plan")
            # change the copy so the comparison differs
            page.click("#pl input[name=pl-kit][value=longbow]", force=True); page.wait_for_timeout(80)
            first_id = page.evaluate("document.querySelector('.pl-open').dataset.id")
            page.select_option("#pl-compare", first_id); page.wait_for_timeout(80)
            page.select_option("#pl-zone", "goblin"); page.wait_for_timeout(80)
            page.select_option("#pl-seeds", "1"); page.wait_for_timeout(80)
            # 5. sim (runner) or fallback
            page.click("#pl-sim")
            try:
                page.wait_for_function("(() => { const r = window.__plan.results(); return r && (r.fallback || r.runs.every(x => !x.pending && !x.running)); })()", timeout=a.sim_wait)
            except Exception as e:  # noqa: BLE001
                fails.append(f"{label}: sim did not finish: {e}")
            res = page.evaluate("window.__plan.results()")
            if a.real_sim:
                runs = (res or {}).get("runs", [])
                check(res and not res.get("fallback") and runs and all((r.get("result") or {}).get("rows") for r in runs),
                      f"{label}: REAL runner sim rendered rows {[(r.get('name'), (r.get('error') or '')[:200]) for r in runs]}")
                check(page.is_visible("#pl-simout .pl-kpi"), f"{label}: real sim KPI block visible")
            report[f"{label}/sim"] = {"fallback": bool(res and res.get("fallback")), "runner": page.evaluate("window.__plan.state().runner"),
                                     "runs": [{"name": r.get("name"), "error": (r.get("error") or "")[:300], "has_result": bool(r.get("result")),
                                               "rows": [(x.get("scenario"), x.get("win_rate"), x.get("ttk"), round(x.get("dps") or 0), x.get("gear")) for x in (r.get("result") or {}).get("rows", [])],
                                               "issues": (r.get("result") or {}).get("issues", [])[:8], "code_back": (r.get("result") or {}).get("code") == r.get("code")}
                                              for r in (res or {}).get("runs", [])]}
            shot("sim", "#pl .pl-sim")
            # 6. results UI against a fake runner (real build_lab rows) when the real one cannot sim yet
            if a.fake_runner and (not res or res.get("fallback")):
                rep = json.loads((ROOT / "build" / "build_lab" / "results.json").read_text(encoding="utf-8"))
                def fake(route, req, rep=rep):
                    if req.method == "OPTIONS":
                        return route.fulfill(status=204, headers={"Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "Content-Type"})
                    if req.url.endswith("/health"):
                        return route.fulfill(json={"ok": True, "plan_cli": True, "godot": True, "busy": False}, headers={"Access-Control-Allow-Origin": "*"})
                    body = json.loads(req.post_data or "{}")
                    bid = "e01_shatterline" if body.get("code", "").endswith(st["code"][-8:]) else "e02_cold_eye_archer"
                    rows = [r for r in rep["rows"] if r["id"] == bid and (not body.get("zone") or r["scenario"].startswith(body["zone"]))]
                    return route.fulfill(json={"ok": True, "result": {"rows": rows, "unmet": {"%s@band1" % bid: ["fake runner: rows of %s" % bid]}}},
                                         headers={"Access-Control-Allow-Origin": "*"})
                page.route("http://127.0.0.1:8794/**", fake)
                page.select_option("#pl-zone", "*"); page.wait_for_timeout(80)
                page.click("#pl-sim")
                page.wait_for_function("(() => { const r = window.__plan.results(); return r && !r.fallback && r.runs.every(x => !x.pending && !x.running); })()", timeout=20000)
                res2 = page.evaluate("window.__plan.results()")
                report[f"{label}/sim fake runner"] = [{"name": r.get("name"), "rows": len((r.get("result") or {}).get("rows", [])), "error": r.get("error")} for r in res2["runs"]]
                check(all((r.get("result") or {}).get("rows") for r in res2["runs"]), f"{label}: fake runner results shown")
                shot("sim_results", "#pl .pl-sim")
                page.click("#pl-simout tr[data-scen='orc_boss']"); page.wait_for_timeout(100)
                shot("sim_results_orc", "#pl-simout .pl-kpi")
            shot("full", None, True)
            ctx.close()
        browser.close()
    print(json.dumps(report, ensure_ascii=False, indent=1))
    if fails:
        print("FAILED CHECKS:"); [print(" ", f) for f in fails]
    if errors:
        print("JS ERRORS:"); [print(" ", e) for e in errors]
    if not errors and not fails:
        print("all plan checks passed, no JS errors")
    return 1 if errors or fails else 0


if __name__ == "__main__":
    sys.exit(main())
