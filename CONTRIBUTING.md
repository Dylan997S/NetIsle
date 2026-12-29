# Contributing to NetIsle

Changes to the library format, path selection or language strings usually affect both clients. Please describe the scenario and provide a small regression test using fictional names. The shared format is intentionally portable. Keep credentials, live hostnames, account IDs and exports out of fixtures.

## Web

Run from the repository root with Node.js 22+ and Python 3.9+. The cross-client language check also requires macOS for `plutil`.

```sh
node --test Web/tests.test.cjs
python3 Tools/check-languages.py
python3 Tools/web-preview.py Build/NetIsle-Showcase.html system --showcase
```

Open the generated HTML locally. The `--showcase` option restricts the file to sample data. Without the flag the generated offline app can store a private inventory under browser storage. Distribute only the showcase build for public demos.

For optional browser checks, use an environment with Python Playwright and its Chromium browser installed. The tests also accept an executable path in `ISLE_CHROMIUM`. They create disposable profiles, sample libraries and temporary loopback servers.

```sh
python3 Tools/check-browser-languages.py
python3 Tools/check-demo.py
```

## iPhone

Open `NetIsle.xcodeproj` with a configured Xcode and a compatible simulator. The minimum iOS version is 17. The checked-in project can be opened directly. After adding or removing source files, regenerate with XcodeGen from `project.yml` and review the diff. Keep signing choices local.

```sh
Tools/build build
Tools/build test
```

The helper respects `DEVELOPER_DIR`. To choose an existing simulator, pass its identifier in `ISLE_SIM`. No physical phone or provisioning profile is required to run the simulator build. Confirm local-network permissions, external client handoff and hardware mute behavior on a device before relying on them.

## Before sharing

1. Update English and Simplified Chinese together. Check text at narrow widths. Keep personal labels unchanged.
2. Test a missing path, two sites sharing a LAN address and a device with mixed service outcomes. Do not test against someone else's network.
3. Keep demo interactions offline. Confirm that refreshes and background activity produce no sounds. Preserve the mute preference.
4. Stage only the intended files. Run `git diff --cached --check` and `python3 Tools/check-release.py`. The latter reads the Git index and rejects common private file types and signing metadata. Review text and media yourself as well.
5. Read [Security and privacy](SECURITY.md) before posting reports or captures. Contributions are offered under the project's [MIT license](LICENSE).

## 中文速览

两端共用清单格式。修改路径、导入或语言逻辑时，请补充虚构数据用例并核对两端行为。上方命令分别验证网页、语言、离线演示、浏览器和 iPhone 模拟器。分享前检查暂存文件和实际画面。请勿提交签名配置、真实地址、清单、日志或个人资料。
