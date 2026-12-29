import Foundation

/// This preference is per installation. It never enters a device archive or the route model.
enum NetIsleLanguage: String, CaseIterable, Identifiable {
    case system
    case english = "en"
    case chinese = "zh-Hans"
    static let key = "IsleLanguage"

    var id: Self { self }
    var title: String {
        switch self {
        case .system: L("跟随系统")
        case .english: "English"
        case .chinese: "简体中文"
        }
    }
    static var stored: Self {
        Self(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system
    }
    func resolved(_ preferred: [String] = Locale.preferredLanguages) -> Self {
        guard self == .system else { return self }
        for code in preferred {
            switch code.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first {
            case "zh": return .chinese
            case "en": return .english
            default: continue
            }
        }
        return .english
    }
    var locale: Locale {
        let language = resolved()
        let current = Locale.autoupdatingCurrent
        if current.language.languageCode == (language == .english ? "en" : "zh")
            && !(language == .chinese && current.language.script == "Hant")
        {
            return current
        }
        let region = current.region?.identifier ?? (language == .english ? "US" : "CN")
        return Locale(identifier: language.rawValue + "-" + region)
    }
    static let englishBundle: Bundle? = Bundle.main.path(forResource: "en", ofType: "lproj").flatMap(
        Bundle.init(path:))
    static let slots = try! NSRegularExpression(pattern: #"\{([0-9]+)\}"#)

    func render(_ key: String, _ values: [Any]) -> String {
        let format =
            resolved() == .english
            ? Self.englishBundle?.localizedString(forKey: key, value: key, table: nil) ?? key : key
        guard !values.isEmpty else { return format }
        // Substitute in the original string only. User names can contain "%@" or "{1}".
        let source = format as NSString
        let result = NSMutableString(string: format)
        for match in Self.slots.matches(in: format, range: NSRange(location: 0, length: source.length)).reversed() {
            if let index = Int(source.substring(with: match.range(at: 1))), values.indices.contains(index) {
                result.replaceCharacters(in: match.range, with: String(describing: values[index]))
            }
        }
        return result as String
    }
}

/// Only pass static interface text or a known UI key here. User data goes in the arguments.
func L(_ key: String, _ values: Any...) -> String {
    NetIsleLanguage.stored.render(key, values)
}

func siteSummary(_ sites: Int, _ devices: Int) -> String {
    if NetIsleLanguage.stored.resolved() == .english {
        let siteText = sites == 1 ? L("1 个地点") : L("{0} 个地点", sites)
        let deviceText = devices == 1 ? L("1 台设备") : L("{0} 台设备", devices)
        return siteText + "   ·   " + deviceText
    }
    return L("{0} 个地点   ·   {1} 台设备", sites, devices)
}
