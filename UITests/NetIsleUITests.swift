import Network
import XCTest

final class NetIsleUITests: XCTestCase {
    var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-isolated", "-resetLanguage", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
        ]
    }
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    private func tap(_ e: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(e.waitForExistence(timeout: 5), file: file, line: line)
        e.tap()
    }
    func testWelcomeAndNavigation() {
        app.launch()
        XCTAssertTrue(app.buttons["first.demo"].waitForExistence(timeout: 6))
        capture("01-welcome")
        tap(app.buttons["first.demo"])
        let card = app.buttons["card.港湾 NAS"]
        XCTAssertTrue(card.waitForExistence(timeout: 6))
        capture("02-home")
        tap(card)
        XCTAssertTrue(app.staticTexts["连接入口"].waitForExistence(timeout: 5))
        capture("03-detail")
        app.swipeUp()
        capture("04-history")
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.tabBars.buttons["设备"])
        capture("05-devices")
        tap(app.buttons["异常"])
        XCTAssertTrue(app.staticTexts["山屋 NAS"].exists)
        XCTAssertFalse(app.staticTexts["港湾 NAS"].exists)
        tap(app.tabBars.buttons["动态"])
        capture("06-activity")
        tap(app.tabBars.buttons["设置"])
        capture("07-settings")
        tap(app.buttons["退出演示"])
        tap(app.buttons["first.add"])
        XCTAssertTrue(app.buttons["add.nas"].waitForExistence(timeout: 5))
        capture("08-add")
        tap(app.buttons["add.nas"])
        XCTAssertTrue(app.textFields["edit.name"].waitForExistence(timeout: 5))
        capture("09-form")
    }
    func testCreateCheckEditRemove() {
        app.launch()
        tap(app.buttons["first.add"])
        tap(app.buttons["add.nas"])
        tap(app.buttons["edit.save"])
        XCTAssertTrue(app.alerts["无法保存"].waitForExistence(timeout: 3))
        tap(app.alerts.buttons.firstMatch)
        let name = app.textFields["edit.name"]
        tap(name)
        name.typeText("Atlas")
        let host = app.textFields["edit.host"]
        tap(host)
        host.typeText("127.0.0.1")
        tap(app.buttons["edit.save"])
        tap(app.buttons["check.all"])
        let card = app.buttons["card.Atlas"]
        tap(card)
        tap(app.buttons["detail.edit"])
        let title = app.textFields["edit.name"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("2")
        // The insertion point can be at either end on right-aligned iOS fields.
        let updated = title.value as? String ?? ""
        XCTAssertEqual(updated.count, 6)
        XCTAssertEqual(updated.replacingOccurrences(of: "2", with: ""), "Atlas")
        tap(app.buttons["edit.save"])
        XCTAssertTrue(app.staticTexts[updated].waitForExistence(timeout: 4))
        app.swipeUp()
        tap(app.buttons["移除设备"])
        tap(app.alerts.buttons["移除"])
        XCTAssertTrue(app.buttons["first.add"].waitForExistence(timeout: 5))
    }

    func testImportAndServiceChoices() {
        app.launchArguments += ["-review"]
        app.launch()
        let confirm = app.buttons["import.commit"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 6))
        capture("10-review")
        tap(confirm)
        tap(app.buttons["card.Lab Box"])
        tap(app.buttons["service.http"])
        XCTAssertTrue(app.staticTexts["此连接未加密"].waitForExistence(timeout: 4))
        tap(app.buttons["取消"])
        tap(app.buttons["SSH 终端更多操作"])
        tap(app.buttons["检测此入口"])
        let checked = app.buttons.matching(
            NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "service.ssh", "被拒绝")
        ).firstMatch
        XCTAssertTrue(checked.waitForExistence(timeout: 6) || app.staticTexts["被拒绝"].exists)
        capture("11-secondary")
        tap(app.segmentedControls.buttons["备用 / VPN"])
        XCTAssertTrue(app.staticTexts["localhost"].waitForExistence(timeout: 3))
    }
    func testMultiSite() {
        app.launchArguments += ["-example"]
        app.launch()
        tap(app.buttons["incident.alternative"])
        XCTAssertTrue(app.staticTexts["演示 · 打开DSM"].waitForExistence(timeout: 4))
        capture("14-handoff")
        tap(app.buttons["知道了"])
        tap(app.buttons["incident.first"])
        XCTAssertTrue(app.buttons["service.ssh"].waitForExistence(timeout: 4))
        capture("15-problem")
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.buttons["network.path"])
        XCTAssertTrue(app.buttons["site.山屋"].waitForExistence(timeout: 4))
        capture("16-location")
        tap(app.buttons["network.compare"])
        XCTAssertTrue(app.navigationBars["地址对照"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["100.64.10.4:5001"].waitForExistence(timeout: 4))
        capture("21-addresses")
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.buttons["site.山屋"])
        XCTAssertTrue(app.buttons["health.待检测"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["incident.first"].exists)
        tap(app.buttons["network.path"])
        tap(app.buttons["site.away"])
        XCTAssertTrue(app.buttons["incident.first"].waitForExistence(timeout: 4))
        tap(app.buttons["swap.quick"])
        XCTAssertTrue(app.staticTexts["已固定"].waitForExistence(timeout: 4) || app.buttons["已固定"].exists)
        tap(app.buttons["network.map"])
        XCTAssertTrue(app.navigationBars["网络地图"].waitForExistence(timeout: 4))
        capture("17-network-map")
    }
    func testRepairMissingTailAddress() {
        app.launchArguments += ["-review", "-routeFixture"]
        app.launch()
        tap(app.buttons["import.commit"])
        tap(app.buttons["network.path"])
        tap(app.buttons["network.compare"])
        XCTAssertTrue(app.staticTexts["1 / 2 台有外出路径"].waitForExistence(timeout: 4))
        capture("22-held")
        tap(app.buttons["编辑Local NAS的路径"])
        let address = app.textFields["edit.vpn"]
        tap(address)
        address.typeText("100.90.7.11")
        tap(app.buttons["edit.save"])
        tap(app.buttons["network.path"])
        tap(app.buttons["network.compare"])
        XCTAssertTrue(app.staticTexts["2 / 2 台有外出路径"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["100.90.7.11:61969"].exists)
        capture("23-repaired")
    }

    func testTaskAndTheme() {
        app.launchArguments += ["-example"]
        app.launch()
        tap(app.buttons["quick.tasks"])
        XCTAssertTrue(app.staticTexts["虚拟机快照"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["相册备份"].exists)
        capture("18-tasks")
        tap(app.buttons["完成"])
        tap(app.tabBars.buttons["设置"])
        tap(app.segmentedControls.buttons["极光"])
        tap(app.tabBars.buttons["概览"])
        XCTAssertTrue(app.buttons["incident.first"].waitForExistence(timeout: 4))
        capture("19-aurora")
        tap(app.tabBars.buttons["设置"])
        tap(app.segmentedControls.buttons["晨雾"])
        tap(app.tabBars.buttons["概览"])
        XCTAssertTrue(app.buttons["incident.first"].waitForExistence(timeout: 4))
        capture("20-morning")
        tap(app.tabBars.buttons["设置"])
        tap(app.segmentedControls.buttons["暮色"])
    }

    #if targetEnvironment(simulator)
        func testHandoffAndRecent() throws {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: 61967)
            let listener = try NWListener(using: parameters)
            let q = DispatchQueue(label: "isle.local-ui")
            let ready = expectation(description: "local web page")
            listener.stateUpdateHandler = { state in if case .ready = state { ready.fulfill() } }
            listener.newConnectionHandler = { connection in
                connection.start(queue: q)
                connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { data, _, _, _ in
                    guard let data, data.starts(with: Data("GET / ".utf8)) else {
                        connection.cancel()
                        return
                    }
                    let page =
                        "<html><meta name='viewport' content='width=device-width'><title>NetIsle Check</title><h1>NetIsle local handoff</h1></html>"
                    let content =
                        "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: \(page.utf8.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
                        + page
                    connection.send(
                        content: Data(content.utf8), completion: .contentProcessed { _ in connection.cancel() })
                }
            }
            listener.start(queue: q)
            defer { listener.cancel() }
            wait(for: [ready], timeout: 4)
            app.launchArguments += ["-review"]
            app.launch()
            tap(app.buttons["import.commit"])
            tap(app.buttons["check.all"])
            tap(app.buttons["打开Lab Box的HTTP"])
            XCTAssertTrue(app.staticTexts["此连接未加密"].waitForExistence(timeout: 4))
            tap(app.buttons["在浏览器中打开"])
            let browser = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
            XCTAssertTrue(browser.wait(for: .runningForeground, timeout: 12))
            XCTAssertTrue(browser.staticTexts["NetIsle local handoff"].waitForExistence(timeout: 12))
            app.activate()
            XCTAssertTrue(app.buttons["quick.Lab Box.http"].waitForExistence(timeout: 6))
            tap(app.buttons["card.Lab Box"])
            tap(app.buttons["service.ssh"])
            XCTAssertTrue(app.staticTexts["没有可用的客户端"].waitForExistence(timeout: 6))
            tap(app.buttons["复制命令"])
            XCTAssertTrue(app.staticTexts["已复制，2 分钟后失效"].waitForExistence(timeout: 3))
        }
    #endif
    func testSummaryFilterAndGroups() {
        app.launchArguments += ["-example"]
        app.launch()
        tap(app.buttons["health.可达"])
        tap(app.buttons["异常"])
        XCTAssertTrue(app.staticTexts["山屋 NAS"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["港湾 NAS"].exists)
        tap(app.tabBars.buttons["概览"])
        tap(app.buttons["groups"])
        tap(app.staticTexts["工作室"].firstMatch)
        XCTAssertTrue(app.buttons["card.Pixel Tower"].waitForExistence(timeout: 4))
        capture("12-focus")
    }
}

extension NetIsleUITests {
    func testEnglishTour() {
        app.launchArguments = ["-isolated", "-resetLanguage", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.buttons["first.demo"].waitForExistence(timeout: 7))
        XCTAssertTrue(app.buttons["first.demo"].label.contains("demo"))
        capture("en-01-welcome")
        tap(app.buttons["first.demo"])
        XCTAssertTrue(app.buttons["card.Harbor NAS"].waitForExistence(timeout: 5))
        capture("en-02-home")
        tap(app.buttons["incident.alternative"])
        XCTAssertTrue(app.staticTexts["Demo · Open DSM"].waitForExistence(timeout: 4))
        capture("en-03-handoff")
        tap(app.buttons["Got it"])
        tap(app.buttons["incident.first"])
        XCTAssertTrue(app.buttons["service.ssh"].waitForExistence(timeout: 4))
        capture("en-04-issue")
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.buttons["network.path"])
        XCTAssertTrue(app.buttons["site.Cabin"].waitForExistence(timeout: 4))
        capture("en-05-paths")
        tap(app.buttons["network.compare"])
        XCTAssertTrue(app.navigationBars["Compare addresses"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["100.64.10.4:5001"].waitForExistence(timeout: 4))
        capture("en-06-compare")
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.buttons["site.Cabin"])
        XCTAssertTrue(app.buttons["health.待检测"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["incident.first"].exists)
        capture("en-07-local")
        tap(app.buttons["network.path"])
        tap(app.buttons["site.away"])
        tap(app.buttons["network.map"])
        XCTAssertTrue(app.navigationBars["Network map"].waitForExistence(timeout: 4))
        capture("en-08-map")
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.buttons["quick.tasks"])
        XCTAssertTrue(app.staticTexts["VM snapshot"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["Photo backup"].exists)
        capture("en-09-tasks")
        tap(app.buttons["Done"])
        tap(app.tabBars.buttons["Devices"])
        capture("en-10-devices")
        tap(app.buttons["Issues"])
        XCTAssertTrue(app.staticTexts["Cabin NAS"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.staticTexts["Harbor NAS"].exists)
        tap(app.tabBars.buttons["Activity"])
        capture("en-11-activity")
        tap(app.tabBars.buttons["Settings"])
        capture("en-12-settings")
        tap(app.segmentedControls.buttons["Aurora"])
        tap(app.tabBars.buttons["Overview"])
        XCTAssertTrue(app.buttons["incident.first"].waitForExistence(timeout: 4))
        capture("en-13-aurora")
        tap(app.tabBars.buttons["Settings"])
        tap(app.segmentedControls.buttons["Dusk"])
        tap(app.buttons["Exit demo"])
        tap(app.buttons["first.add"])
        XCTAssertTrue(app.buttons["add.nas"].waitForExistence(timeout: 4))
        capture("en-14-add")
        tap(app.buttons["add.nas"])
        XCTAssertTrue(app.textFields["edit.name"].waitForExistence(timeout: 4))
        capture("en-15-editor")
    }

    func testSoundsCanBeMutedAndStayMuted() {
        app.launchArguments += ["-example"]
        app.launch()
        tap(app.tabBars.buttons["设置"])
        let toggle = app.switches["settings.sounds"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        func setSounds(_ on: Bool) {
            let value = on ? "1" : "0"
            if toggle.value as? String != value {
                toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
            }
            let expected = NSPredicate(format: "value == %@", value)
            let expectation = XCTNSPredicateExpectation(predicate: expected, object: toggle)
            XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 3), .completed)
        }
        setSounds(true)
        setSounds(false)
        capture("sounds-muted")
        app.terminate()
        app.launch()
        tap(app.tabBars.buttons["设置"])
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
        setSounds(true)
        capture("sounds-enabled")
    }

    func testSwitchAndPersist() {
        app.launch()
        tap(app.buttons["isle.language"])
        tap(app.buttons["language.en"])
        XCTAssertTrue(app.buttons["first.demo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["first.demo"].label.contains("demo"))
        app.terminate()
        app.launchArguments.removeAll { $0 == "-resetLanguage" }
        app.launch()
        tap(app.buttons["first.demo"])
        XCTAssertTrue(app.buttons["card.Harbor NAS"].waitForExistence(timeout: 5))
        tap(app.tabBars.buttons["Settings"])
        tap(app.buttons["isle.language"])
        capture("en-16-languages")
        tap(app.buttons["language.zh-Hans"])
        tap(app.tabBars.buttons["概览"])
        XCTAssertTrue(app.buttons["card.港湾 NAS"].waitForExistence(timeout: 5))
        tap(app.tabBars.buttons["设置"])
        tap(app.buttons["isle.language"])
        tap(app.buttons["language.system"])
        tap(app.tabBars.buttons["概览"])
        XCTAssertTrue(app.buttons["card.港湾 NAS"].waitForExistence(timeout: 5))
    }
}
