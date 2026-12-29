"""Optional browser tests. Needs Python Playwright with Chromium or ISLE_CHROMIUM.
Uses a disposable browser profile and loopback host. Does not check or contact user devices.
"""
import json
import os
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path
from playwright.sync_api import sync_playwright

BASE = Path(__file__).resolve().parents[1]


@contextmanager
def console(directory):
    start = """
    const s=require('./server.cjs').create({directory:process.argv[1]});
    s.listen(0, '127.0.0.1',()=>console.log(s.address().port));"""
    proc = subprocess.Popen(["node", "-e", start, str(directory)], cwd=BASE / "Web", stdout=subprocess.PIPE, text=True)
    try:
        yield "http://127.0.0.1:" + str(int(proc.stdout.readline()))
    finally:
        proc.terminate()
        proc.wait(timeout=5)


def tap(page, action, ident=None, area=""):
    match = "" if ident is None else '[data-id="' + ident + '"]'
    page.locator(f"{area} [data-do={action}]{match}".strip()).first.click()


def check(page, lang):
    assert page.locator("html").get_attribute("lang") == lang
    assert page.title() == ("NetIsle · My Network" if lang == "en" else "网屿 · 网络管理")


def welcome(page, code):
    page.locator(".welcome").wait_for()
    tap(page, "language", area=".welcome")
    tap(page, "language-select", code)
    check(page, code)


def change(page, code):
    tap(page, "settings")
    tap(page, "language", area="#sheet")
    tap(page, "language-select", code)
    assert page.locator("#sheet-title").inner_text() == ("Settings & data" if code == "en" else "设置与清单")
    tap(page, "close", area=".sheet-top")
    check(page, code)


def demo(page, code):
    def hero():
        return page.locator(".hero-count strong").inner_text()
    page.locator(".hero-count").wait_for()
    check(page, code)
    assert hero() == "17"
    if code == "zh-Hans":
        change(page, "en")
    assert "Cabin NAS" in page.locator(".attention").inner_text()
    tap(page, "detail", area=".attention")
    tap(page, "pin", area=".services")
    tap(page, "close", area=".sheet-top")
    assert page.locator(".quick-list .quick").count() == 5
    ids = page.locator(".quick-list .quick").evaluate_all("items => items.map(x => x.dataset.id)")
    tap(page, "path", area=".hero-content")
    tap(page, "site", "Cabin")
    assert hero() == "11"
    tap(page, "scope", "Harbor")
    assert hero() == "7"
    change(page, "zh-Hans")
    assert "山屋 · 本地" in page.locator(".route-pill").inner_text()
    assert "港湾" in page.locator(".heading").inner_text() and hero() == "7"
    tap(page, "scope")
    assert hero() == "11"
    change(page, "en")
    assert "Cabin · Local" in page.locator(".route-pill").inner_text()
    tap(page, "path", area=".hero-content")
    tap(page, "site", "")
    assert hero() == "17"
    assert ids == page.locator(".quick-list .quick").evaluate_all("items => items.map(x => x.dataset.id)")
    tap(page, "tasks")
    assert "Photo backup" in page.inner_text("#sheet") and "VM snapshot" in page.inner_text("#sheet")
    tap(page, "close", area=".sheet-top")
    tap(page, "language", area=".brand-row")
    tap(page, "language-select", "zh-Hans")
    tap(page, "tasks")
    assert "相册备份" in page.inner_text("#sheet") and "虚拟机快照" in page.inner_text("#sheet")
    tap(page, "close", area=".sheet-top")
    change(page, "en")
    assert page.evaluate("localStorage.getItem('isle.language')") == "en"


def imported(page, path):
    # User names deliberately match the sample labels. No device is contacted.
    fixture = {"version": 2, "devices": [{
        "id": "00000000-0000-4000-8000-000000000001", "name":"港湾 NAS", "group":"山屋",
        "favorite": True, "hardware": "nas", "host": "nas.example", "vpn": "100.64.10.4", "useVPN":True,
        "services": [{"id":"00000000-0000-4000-8000-000000000002", "title":"相册备份", "kind":"https",
                      "path":"/admin", "port":5001, "pinned":True}]}]}
    page.set_input_files("#importer", {"name":"Library.json", "mimeType":"application/json",
                                       "buffer":json.dumps(fixture).encode()})
    tap(page, "import-now")
    page.locator(".hero-count").wait_for()
    before = path.read_bytes()
    for code in ("zh-Hans","en"):
        change(page, code)
        for title in ("港湾 NAS","山屋","相册备份"):
            assert title in page.inner_text("body"), title
        assert path.read_bytes() == before
    tap(page, "settings")
    tap(page, "export", area="#sheet")
    with page.expect_download() as saved:
        tap(page, "download")
    assert saved.value.suggested_filename == "NetIsle-Devices.json"
    result = json.loads(saved.value.path().read_bytes())
    assert result["devices"][0]["name"] == "港湾 NAS"
    assert result["devices"][0]["services"][0]["title"] == "相册备份"
    assert "language" not in result
    page.reload()
    page.locator(".hero-count").wait_for()
    check(page, "en")
    assert "港湾 NAS" in page.inner_text("body")


def run():
    with tempfile.TemporaryDirectory(prefix="NetIsle-Languages-") as tmp, sync_playwright() as p:
        tmp = Path(tmp)
        preview = tmp / "NetIsle.html"
        subprocess.run([sys.executable, BASE/"Tools/web-preview.py", preview],check=True)
        browser = p.chromium.launch(executable_path=os.environ.get("ISLE_CHROMIUM"))
        errors = []
        def new_page(locale):
            context = browser.new_context(locale=locale, viewport={"width":1440,"height":980},reduced_motion="reduce")
            page = context.new_page()
            page.set_default_timeout(5000)
            page.on("pageerror",lambda exc:errors.append(str(exc)))
            return page
        for loc,expected in [("en-GB","en"),("zh-CN","zh-Hans"),("fr-FR","en")]:
            page = new_page(loc)
            requests = []
            page.on("request",lambda req:requests.append(req.url) if req.url.startswith("http") else None)
            page.goto(preview.as_uri())
            demo(page, expected)
            page.reload()
            page.locator(".hero-count").wait_for()
            check(page,"en")
            assert not requests
            assert not errors,errors
            page.context.close()
            print(loc, "offline, pin, filter, overlapping paths, tasks and persistence passed")
        with console(tmp/"mock") as address:
            page = new_page("zh-CN")
            paths = []
            page.on("request",lambda r:paths.append(r.url))
            page.goto(address)
            welcome(page,"en")
            page.reload()
            page.locator(".welcome").wait_for()
            check(page,"en")
            tap(page,"demo")
            demo(page, "en")
            tap(page,"demo")
            page.locator(".welcome").wait_for()
            imported(page,tmp/"mock/library.json")
            assert not [u for u in paths if u.startswith("http") and not u.startswith(address+"/")]
            assert not any("/api/check" in u or "/api/task" in u for u in paths)
            assert not errors,errors
            page.context.close()
            print("Console, welcome, manual language, export and byte-identical personal library passed")
        browser.close()


if __name__ == "__main__":
    run()
