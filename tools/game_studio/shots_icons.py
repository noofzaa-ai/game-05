"""Screenshots of the icon parts of the Game Studio (Skills, Runes, Icons) and a JS-error check.

    python tools/game_studio/shots_icons.py [--url http://127.0.0.1:8793/] [--channel chrome]
Writes build/catalog_shots/icons_*.png (gitignored). Needs playwright (see README.md).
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
    ap.add_argument("--channel", default=None)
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
            page.on("requestfailed", lambda r, l=label: errors.append(f"[{l}] request failed: {r.url}"))
            page.on("response", lambda r, l=label: errors.append(f"[{l}] HTTP {r.status}: {r.url}") if r.status >= 400 else None)
            page.goto(a.url + "?v=icons", wait_until="networkidle")
            page.wait_for_selector("nav.tabs button")

            def shot(name, full=True):
                page.wait_for_timeout(500)
                page.wait_for_load_state("networkidle")
                page.screenshot(path=str(out / f"icons_{label}_{name}.png"), full_page=full and label == "desktop")

            for sec in ("skills", "runes"):
                page.evaluate(f"location.hash = '{sec}'")
                page.wait_for_timeout(300)
                report[f"{label}/{sec}/icons_in_table"] = page.evaluate("document.querySelectorAll('#main td img.icon').length")
                report[f"{label}/{sec}/placeholders"] = page.evaluate("document.querySelectorAll('#main td .icon-ph').length")
                shot(sec, full=False)
                # open the first row that has an icon: detail panel with the 128 px icon
                page.evaluate("(() => { const img = document.querySelector('#main td img.icon'); if (img) img.closest('tr').click(); })()")
                shot(sec + "_detail", full=False)
            page.evaluate("location.hash = 'icons'")
            page.wait_for_timeout(300)
            report[f"{label}/icons/cells"] = page.evaluate("document.querySelectorAll('.icell').length")
            report[f"{label}/icons/broken_images"] = page.evaluate(
                "[...document.querySelectorAll('.icon-gallery img')].filter(i => i.complete && i.naturalWidth === 0).length")
            shot("gallery_dark_128")
            sel = "#main .icon-bar select"
            page.select_option(f"{sel}[data-k=bg]", "paper")
            page.select_option(f"{sel}[data-k=px]", "48")
            shot("gallery_paper_48")
            page.select_option(f"{sel}[data-k=bg]", "dark")
            page.select_option(f"{sel}[data-k=px]", "128")
            page.select_option(f"{sel}[data-k=kind]", "runes")
            page.select_option(f"{sel}[data-k=tier]", "3")
            shot("gallery_runes_tier3")
            report[f"{label}/hscroll"] = page.evaluate(
                "document.documentElement.scrollWidth > document.documentElement.clientWidth")
            ctx.close()
        browser.close()
    print(json.dumps(report, ensure_ascii=False, indent=1))
    if errors:
        print("JS / network ERRORS:")
        for e in errors:
            print(" ", e)
        return 1
    print("no JS errors")
    return 0


if __name__ == "__main__":
    sys.exit(main())
