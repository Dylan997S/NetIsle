"""Check both message catalogues without a network connection. Run on macOS with Python 3.9+."""
import ast
import json
import re
import subprocess
from pathlib import Path

BASE = Path(__file__).resolve().parents[1]
APP = BASE / "App"
WEB = BASE / "Web"


def swift_table(locale, name):
    path = APP / (locale + ".lproj") / (name + ".strings")
    return json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", str(path)]))


def literal_keys(source, wrapper):
    # Translation calls have static literal keys. Dynamic values are format arguments.
    tokens = re.compile(r"\b" + wrapper + r"""\(\s*("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')""")
    return {ast.literal_eval(raw) for raw in tokens.findall(source)}


def slots(label):
    return sorted(re.findall(r"\{[0-9]+\}", label))


def verify(table, used, kind):
    missing = used - set(table)
    assert not missing, f"{kind} missing keys {sorted(missing)}"
    for key, value in table.items():
        assert value and not re.search(r"[一-鿿]", value), (kind, key)
        assert slots(key) == slots(value), (kind, key, value)
    print(f"{kind} · {len(table)} messages · all literal keys and placeholders checked")


def main():
    zh = swift_table("zh-Hans", "Localizable")
    en = swift_table("en", "Localizable")
    assert set(zh) == set(en)
    assert all(k == v for k, v in zh.items())
    source = "\n".join(p.read_text() for p in sorted(APP.glob("*.swift")))
    verify(en, literal_keys(source, "L") | {"全部", "常用", "可达", "异常", "待检测"}, "SwiftUI")
    for lang, title in (("zh-Hans", "网屿"), ("en", "NetIsle")):
        info = swift_table(lang, "InfoPlist")
        assert info["CFBundleDisplayName"] == title
        for key in ("NSLocalNetworkUsageDescription", "NSFaceIDUsageDescription"):
            assert info[key] and bool(re.search(r"[一-鿿]", info[key])) == (lang == "zh-Hans")
    web_text = (WEB / "i18n.js").read_text()
    # Ask the shipped module for the actual keys and rendered values.
    code = """const text = require('./i18n.js');
    process.stdout.write(JSON.stringify(Object.fromEntries(text.keys().map(k=>[k,text.format('en',k)]))));"""
    web = json.loads(subprocess.check_output(["node", "-e", code], cwd=WEB))
    source = "\n".join((WEB / name).read_text() for name in ["app.js", "core.js", "server.cjs"])
    verify(web, literal_keys(source + web_text, "tr"), "Web")
    core = ["港湾", "工作室", "山屋", "概览", "设备", "设置", "动态", "网络地图", "连接路径",
            "港湾 NAS", "山屋 NAS", "港湾路由", "山屋网关", "服务器", "虚拟机快照", "相册备份", "任务摘要"]
    assert not [k for k in core if web[k] != en[k]]
    print("Shared site, feature and sample names agree. Both permission strings are present.")


if __name__ == "__main__":
    main()
