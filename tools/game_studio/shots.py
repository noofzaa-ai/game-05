"""Screenshot every Game Studio section (desktop + phone landscape) and fail on JS errors.

    python tools/game_studio/shots.py [--url http://127.0.0.1:8793/] [--out build/catalog_shots]
Needs: pip install playwright && playwright install chromium (or a local Chrome/Edge; see --channel).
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
    ap.add_argument("--channel", default=None, help="chrome / msedge to use an installed browser")
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    reg = json.loads((Path(__file__).parent / "sections.json").read_text(encoding="utf-8"))
    errors = []
    report = {}
    with sync_playwright() as p:
        browser = p.chromium.launch(channel=a.channel) if a.channel else p.chromium.launch()
        for label, vp in [("desktop", {"width": 1440, "height": 900}), ("phone", {"width": 844, "height": 390})]:
            ctx = browser.new_context(viewport=vp, device_scale_factor=2 if label == "phone" else 1,
                                      is_mobile=label == "phone", has_touch=label == "phone")
            page = ctx.new_page()
            page.on("pageerror", lambda e, l=label: errors.append(f"[{l}] pageerror: {e}"))
            page.on("console", lambda m, l=label: errors.append(f"[{l}] console.{m.type}: {m.text}") if m.type == "error" else None)
            page.goto(a.url, wait_until="networkidle")
            page.wait_for_selector("nav.tabs button")
            for s in reg["sections"]:
                page.evaluate(f"location.hash = '{s['id']}'")
                page.wait_for_timeout(350)
                f = out / f"{label}_{s['id']}.png"
                page.screenshot(path=str(f), full_page=(label == "desktop"))
                rows = page.evaluate("document.querySelectorAll('#main tr.row').length")
                report[f"{label}/{s['id']}"] = rows
                # phone: also a full-page shot so the bottom of long tabs can be checked
                if label == "phone" and s["id"] in ("tree", "hooks", "damage"):
                    page.screenshot(path=str(out / f"{label}_{s['id']}_full.png"), full_page=True)
            if label == "desktop":
                # interactions: tree keystone + hook select
                page.evaluate("location.hash = 'tree'"); page.wait_for_timeout(300)
                page.select_option("#tf-card", "swiftquill")
                page.click("g.nd[data-id=edge_conduit]", force=True)
                page.wait_for_timeout(200)
                page.screenshot(path=str(out / "desktop_tree_keystone.png"), full_page=False)
                page.evaluate("location.hash = 'hooks/grit'"); page.wait_for_timeout(300)
                page.screenshot(path=str(out / "desktop_hooks_grit.png"), full_page=False)
                page.evaluate("location.hash = 'skills'"); page.wait_for_timeout(300)
                page.select_option("#main .filters select >> nth=0", "two_hand")
                page.wait_for_timeout(150)
                report["filter skills requires=two_hand"] = page.evaluate("document.querySelectorAll('#main tr.row').length")
                page.evaluate("location.hash = 'damage'"); page.wait_for_timeout(300)
                report["mirror_checks"] = page.evaluate("window.__mirrorChecks.map(c => c[1])")
                report["page_counts"] = page.evaluate("document.getElementById('meta').textContent")
                page.evaluate("location.hash = 'runes'"); page.wait_for_timeout(300)
                report["rune_groups"] = page.evaluate("[...document.querySelectorAll('#main tr.grp td')].map(t => t.textContent)")
                page.evaluate("location.hash = 'hooks'"); page.wait_for_timeout(300)
                report["hook_table_rows"] = page.evaluate("document.querySelectorAll('#main tr.row[data-h]').length")
                page.evaluate("location.hash = 'tree'"); page.wait_for_timeout(300)
                report["tree_nodes_drawn"] = page.evaluate("document.querySelectorAll('g.nd').length")
                report["tree_edges_drawn"] = page.evaluate("document.querySelectorAll('.tree-stage line').length")
                report["tree_keystones"] = page.evaluate("document.querySelectorAll('g.nd.k-keystone').length")
                report["phone_hscroll"] = None
            else:
                report["phone_hscroll"] = page.evaluate("document.documentElement.scrollWidth > document.documentElement.clientWidth")
            ctx.close()
        browser.close()
    print(json.dumps(report, ensure_ascii=False, indent=1))
    print("shots in", out)
    if errors:
        print("JS ERRORS:")
        for e in errors:
            print(" ", e)
        return 1
    print("no JS errors")
    return 0


if __name__ == "__main__":
    sys.exit(main())
