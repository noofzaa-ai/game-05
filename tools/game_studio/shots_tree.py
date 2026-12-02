"""Round-tree tab screenshots + scripted checks (card switching, plan mode). Fails on JS errors.

    python tools/game_studio/shots_tree.py [--prefix tree_fix_after] [--basic]
"""
import argparse
import json
import sys
from pathlib import Path

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", default="http://127.0.0.1:8793/")
    ap.add_argument("--out", default=str(ROOT / "build" / "catalog_shots"))
    ap.add_argument("--prefix", default="tree_fix_after")
    ap.add_argument("--channel", default="chrome", help="installed browser channel (chrome/msedge) or '' for bundled")
    ap.add_argument("--basic", action="store_true", help="only static shots (for the old version)")
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    errors, report = [], {}
    with sync_playwright() as p:
        browser = p.chromium.launch(channel=a.channel) if a.channel else p.chromium.launch()
        for label, vp in [("desktop", {"width": 1440, "height": 900}), ("phone", {"width": 844, "height": 390})]:
            ctx = browser.new_context(viewport=vp, device_scale_factor=2 if label == "phone" else 1,
                                      is_mobile=label == "phone", has_touch=label == "phone")
            page = ctx.new_page()
            page.on("pageerror", lambda e, l=label: errors.append(f"[{l}] pageerror: {e}"))
            page.on("console", lambda m, l=label: errors.append(f"[{l}] console.{m.type}: {m.text}") if m.type == "error" else None)
            page.goto(a.url + "#tree", wait_until="networkidle")
            page.wait_for_selector("g.nd")
            page.wait_for_timeout(400)
            def shot(name, full=False):
                if label == "phone" and not full:
                    page.evaluate("document.querySelector('.tree-tools').scrollIntoView({block: 'start'}); scrollBy(0, -44)")
                    page.wait_for_timeout(80)
                page.screenshot(path=str(out / f"{a.prefix}_{label}_{name}.png"), full_page=full)
            shot("initial")
            shot("full", True)
            if a.basic:
                page.select_option("#tf-card", "vowkeeper"); page.wait_for_timeout(300)
                shot("card_vowkeeper")
                ctx.close(); continue
            page.click("[data-z='0']"); page.wait_for_timeout(450)
            shot("whole")
            # card switching: each card must visibly change the view
            for cd in ["inkwright", "vowkeeper", "swiftquill", "gravestroke"]:
                page.select_option("#tf-card", cd); page.wait_for_timeout(450)
                report[f"{label}/card {cd}"] = page.evaluate(
                    "({mark: document.querySelector('g.nd.cur-start')?.dataset.id, vp: document.querySelector('.tree-stage .vp').getAttribute('transform'), row: document.querySelector('#tf-costs tr.cur td')?.textContent})")
                shot(f"card_{cd}")
            # plan mode: allocate a far keystone, a notable, then deallocate a middle node
            page.click("#tf-plan")
            page.wait_for_timeout(150)
            page.evaluate("window.__tree.click('heavy_brush')"); page.wait_for_timeout(150)
            r1 = page.evaluate("window.__tree.state()")
            page.evaluate("window.__tree.click('wall_of_mercy')"); page.wait_for_timeout(150)
            r2 = page.evaluate("window.__tree.state()")
            shot("plan_gravestroke")
            report[f"{label}/plan after keystone"] = r1
            report[f"{label}/plan after bastion"] = r2
            # switch card, plan separately, then come back: the first plan must survive
            page.select_option("#tf-card", "inkwright"); page.wait_for_timeout(400)
            page.evaluate("window.__tree.click('crossed_brushes')"); page.wait_for_timeout(150)
            report[f"{label}/plan inkwright"] = page.evaluate("window.__tree.state()")
            shot("plan_inkwright")
            page.select_option("#tf-card", "gravestroke"); page.wait_for_timeout(400)
            r3 = page.evaluate("window.__tree.state()")
            report[f"{label}/plan gravestroke kept"] = r3["used"] == r2["used"]
            # deallocate the first node after the start: everything else drops
            first = page.evaluate("window.__tree.firstStep()")
            page.evaluate(f"window.__tree.click('{first}')"); page.wait_for_timeout(150)
            report[f"{label}/after removing first step"] = page.evaluate("window.__tree.state()")
            page.click("#tf-insight"); page.wait_for_timeout(100)
            report[f"{label}/insight budget"] = page.evaluate("window.__tree.state().budget")
            # real mouse click on a node near the start (plan mode)
            page.click("#tf-zoomcard"); page.wait_for_timeout(300)
            page.click("g.nd[data-id=might_grips_of_weight_m2]", force=True); page.wait_for_timeout(200)
            report[f"{label}/mouse click alloc"] = page.evaluate("window.__tree.state().used")
            shot("plan_click")
            page.click("#tf-reset"); page.wait_for_timeout(100)
            report[f"{label}/after reset"] = page.evaluate("window.__tree.state().used")
            shot("plan_reset_full", True)
            ctx.close()
        browser.close()
    print(json.dumps(report, ensure_ascii=False, indent=1))
    if errors:
        print("JS ERRORS:"); [print(" ", e) for e in errors]
        return 1
    print("no JS errors")
    return 0


if __name__ == "__main__":
    sys.exit(main())
