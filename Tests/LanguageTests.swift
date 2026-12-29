import XCTest

@testable import Isle

final class LanguageTests: XCTestCase {
    func testSystemChoiceAndFormatting() {
        XCTAssertEqual(IsleLanguage.system.resolved(["zh-Hans-CN", "en"]), .chinese)
        XCTAssertEqual(IsleLanguage.system.resolved(["en-GB", "zh-Hans"]), .english)
        XCTAssertEqual(IsleLanguage.system.resolved(["zh_TW"]), .chinese)
        XCTAssertEqual(IsleLanguage.system.resolved(["fr-FR"]), .english)
        XCTAssertEqual(IsleLanguage.english.resolved(["zh"]), .english)
        XCTAssertEqual(IsleLanguage.chinese.resolved(["en"]), .chinese)
        XCTAssertEqual(IsleLanguage.english.render("打开{0}的{1}", ["🌊 {1} %d", "DSM"]), "Open DSM on 🌊 {1} %d")
        XCTAssertEqual(IsleLanguage.chinese.render("打开{0}的{1}", ["🌊 {1} %d", "DSM"]), "打开🌊 {1} %d的DSM")
    }

    func testLocalizedBundles() throws {
        func strings(_ name: String, _ lang: String) throws -> [String: String] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: lang, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            let url = try XCTUnwrap(bundle.url(forResource: name, withExtension: "strings"))
            let bytes = try Data(contentsOf: url)
            return try XCTUnwrap(
                try PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: String])
        }
        for table in ["Localizable", "InfoPlist"] {
            let en = try strings(table, "en")
            let zh = try strings(table, "zh-Hans")
            XCTAssertEqual(Set(en.keys), Set(zh.keys))
            for (key, text) in en {
                XCTAssertNil(text.range(of: #"\p{Han}"#, options: .regularExpression), key)
                XCTAssertFalse(text.isEmpty, key)
                func slots(_ value: String) -> [String] {
                    let s = value as NSString
                    return IsleLanguage.slots.matches(in: value, range: NSRange(location: 0, length: s.length))
                        .map { s.substring(with: $0.range) }.sorted()
                }
                XCTAssertEqual(slots(text), slots(zh[key]!), key)
            }
            if table == "InfoPlist" {
                XCTAssertEqual(en["CFBundleDisplayName"], "Isle")
                XCTAssertEqual(zh["CFBundleDisplayName"], "网屿")
                for key in ["NSFaceIDUsageDescription", "NSLocalNetworkUsageDescription"] {
                    XCTAssertNotEqual(en[key], zh[key])
                }
            }
        }
    }

    @MainActor func testRelabelSampleAndPreserveRealLibrary() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let app = Library(url: url)
        let prior = UserDefaults.standard.string(forKey: IsleLanguage.key)
        defer { UserDefaults.standard.set(prior, forKey: IsleLanguage.key) }
        app.chooseLanguage(.chinese)
        let item = Device(
            name: "港湾 NAS", hardware: .nas, group: "山屋", host: "nas.example",
            vpn: "100.69.100.88", services: [Service(.https, 5001, title: "相册备份")])
        try app.save(item)
        app.changeGroup("山屋")
        let bytes = try Data(contentsOf: url)
        let personal = app.devices
        app.chooseLanguage(.english)
        XCTAssertEqual(app.devices, personal)
        XCTAssertEqual(app.group, "山屋")
        XCTAssertEqual(Library(url: url).language, .english)
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        app.toggleDemo()
        XCTAssertEqual(app.devices.first?.name, "Harbor NAS")
        XCTAssertEqual(app.alerts.first?.device.name, "Cabin NAS")
        app.pin(try XCTUnwrap(app.alerts.first))
        app.changeGroup("Harbor")
        app.switchSite("Cabin")
        let ids = app.devices.map(\.id)
        let states = app.samples
        let paths = app.devices.map(\.target)
        let pins = app.pins.map(\.service.id)
        app.chooseLanguage(.chinese)
        XCTAssertEqual(app.group, "港湾")
        XCTAssertEqual(app.scope.site, "山屋")
        XCTAssertEqual(app.devices.map(\.target), paths)
        XCTAssertEqual(app.samples, states)
        XCTAssertEqual(app.devices.map(\.id), ids)
        XCTAssertEqual(app.pins.map(\.service.id), pins)
        XCTAssertEqual(app.devices.first?.name, "港湾 NAS")
        app.chooseLanguage(.english)
        XCTAssertEqual(app.group, "Harbor")
        XCTAssertEqual(app.scope.site, "Cabin")
        app.toggleDemo()
        XCTAssertEqual(app.devices, personal)
        XCTAssertEqual(app.group, "山屋")
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        XCTAssertEqual(app.devices[0].primary.label, "相册备份")
        XCTAssertEqual(app.devices[0].name, "港湾 NAS")
    }
}
