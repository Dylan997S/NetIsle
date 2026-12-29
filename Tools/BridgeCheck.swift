import Foundation

// Exercises the app's exact archive decoder and routing logic on the Mac, without network I/O.
@main
struct BridgeCheck {
    static func main() throws {
        guard CommandLine.arguments.count == 3 else { throw Notice("Provide an input library and a new output path. 请输入待验证清单与新输出路径。") }
        let input = URL(fileURLWithPath: CommandLine.arguments[1])
        let output = URL(fileURLWithPath: CommandLine.arguments[2])
        let archive = try Archive.read(Data(contentsOf: input))
        var saved = SavedData(devices: archive.devices)
        try saved.migrate()
        let scope = NetworkScope(devices: saved.devices, site: saved.localSite)
        let held = saved.devices.filter { scope.blocked($0) != nil }
        let encoded = try Archive(devices: saved.devices).encoded()
        try encoded.write(to: output, options: .withoutOverwriting)
        print(
            "Devices \(saved.devices.count), services \(saved.devices.flatMap(\.services).count), pinned \(saved.devices.flatMap(\.services).filter{$0.pinned == true}.count), paused \(held.count)."
        )
    }
}
