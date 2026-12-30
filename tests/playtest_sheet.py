"""Run after tools/windows/playtest.mjs. No external URL, real user profile, or clipboard."""
from pathlib import Path
import sys
from playwright.sync_api import sync_playwright

build = Path(__file__).resolve().parents[1] / "build"
bundle = sys.argv[1] if len(sys.argv) > 1 else "Windows"
sheet = (build / bundle / "テストチェックリスト.html").as_uri()
with sync_playwright() as pw:
    browser = pw.chromium.launch(headless=True, args=["--disable-gpu"])
    page = browser.new_page(viewport={"width": 1280, "height": 838}, accept_downloads=True)
    issues = []
    page.on("pageerror", lambda err: issues.append(str(err)))
    page.on("request", lambda r: issues.append(r.url) if r.url.startswith("http") else None)
    page.goto(sheet)
    assert page.locator("article").count() == 19
    page.screenshot(path=build / "Playtest-pc.png")
    page.locator("select").first.select_option(label="気になる")
    page.locator("textarea").first.fill("タイミング確認のメモ")
    page.locator("select").nth(1).select_option(label="OK")
    page.reload()
    assert "2 / 19" in page.locator("#count").inner_text()
    page.locator("#filter").click()
    assert page.locator("article:visible").count() == 17
    page.locator("#filter").click()
    assert page.locator("article:visible").count() == 1
    page.set_viewport_size({"width": 375, "height": 800})
    page.screenshot(path=build / "Playtest-mobile.png")
    assert page.locator("body").evaluate("(e) => e.scrollWidth <= 375")
    with page.expect_download() as dl:
        page.locator("#export").click()
    text = dl.value.path().read_text("utf-8-sig")
    assert "[気になる]" in text and "タイミング確認のメモ" in text and "[OK]" in text
    page.on("dialog", lambda d: d.accept())
    page.locator("#reset").click()
    assert "0 / 19" in page.locator("#count").inner_text()
    assert not issues, issues
    browser.close()
    print("Offline checklist passed. Desktop, mobile, persistence, filters, export, reset.")
