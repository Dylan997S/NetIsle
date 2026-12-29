import SwiftUI
import UniformTypeIdentifiers

@main
struct NetIsleApp: App {
    @State private var library: Library
    @Environment(\.scenePhase) private var phase
    init() {
        #if DEBUG && targetEnvironment(simulator)
            let arguments = ProcessInfo.processInfo.arguments
            let fake = arguments.contains("-isolated")
            if fake && arguments.contains("-resetLanguage") {
                UserDefaults.standard.removeObject(forKey: NetIsleLanguage.key)
            }
            let instance = Library(inMemory: fake)
            if fake {
                instance.interval = 0
                if arguments.contains("-example") { instance.toggleDemo() }
                if arguments.contains("-activity") { instance.tab = .activity }
                if arguments.contains("-devices") { instance.tab = .devices }
                if arguments.contains("-create") { instance.panel = .create }
                if arguments.contains("-review") {
                    var test = [
                        Device(
                            name: "Lab Box", hardware: .server, group: L("实验室"), host: "127.0.0.1",
                            vpn: "localhost",
                            services: [Service(.http, 61967), Service(.ssh, 61968)]),
                        Device(
                            name: "Local NAS", hardware: .nas, group: L("实验室"), host: "127.0.0.1",
                            services: [Service(.https, 61969)]),
                    ]
                    if arguments.contains("-routeFixture") {
                        test[0].vpn = "100.64.10.3"
                        test[1].group = L("山屋")
                    }
                    let file = FileManager.default.temporaryDirectory.appendingPathComponent("test.json")
                    do {
                        try Archive(devices: test).encoded().write(to: file)
                        instance.importFile(file)
                        try FileManager.default.removeItem(at: file)
                    } catch {
                        instance.notice = Notice(error.localizedDescription)
                    }
                }
            }
            _library = State(initialValue: instance)
        #else
            _library = State(initialValue: Library())
        #endif
    }
    var body: some Scene {
        WindowGroup {
            ZStack {
                Color.ink.ignoresSafeArea()
                if library.locked {
                    VStack(spacing: 24) {
                        Brand(size: 65)
                        Text(L("网屿已锁定")).font(.title.bold())
                        Button {
                            library.authenticate()
                        } label: {
                            Label(L("验证身份"), systemImage: "lock.open")
                        }
                        .buttonStyle(ActionStyle()).disabled(library.authenticating)
                    }.padding(48)
                } else {
                    Root().id(library.language)
                }
                if phase != .active && library.lockEnabled {
                    Color.ink.ignoresSafeArea().overlay(Brand(size: 58))
                }
            }.environment(library).tint(.sea).preferredColorScheme(.dark)
                .environment(\.locale, library.language.locale)
                .onChange(of: phase, initial: true) { _, new in
                    library.active = new == .active
                    if new != .active { InterfaceSounds.shared.stop() }
                    if new == .background {
                        library.leaveForeground()
                        if library.lockEnabled {
                            library.panel = nil
                            library.importing = false
                            library.exporting = false
                            library.locked = true
                        }
                    } else if new == .active {
                        library.returnToForeground()
                        library.tick()
                    }
                }
        }
    }
}

struct Root: View {
    @Environment(Library.self) var library
    var body: some View {
        @Bindable var library = library
        Group {
            if library.loadFailed {
                ContentUnavailableView(
                    L("无法读取本机清单"), systemImage: "lock.doc", description: Text(L("已保护原文件。请解锁手机并重新打开网屿。")))
            } else if library.devices.isEmpty {
                Welcome()
            } else {
                TabView(selection: $library.tab) {
                    nav { Home() }.tabItem { Label(L("概览"), systemImage: "square.grid.2x2.fill") }.tag(Tab.home)
                    nav { Devices() }.tabItem { Label(L("设备"), systemImage: "desktopcomputer") }.tag(Tab.devices)
                    nav { Activity() }.tabItem { Label(L("动态"), systemImage: "waveform.path.ecg") }.tag(
                        Tab.activity)
                    nav { Settings() }.tabItem { Label(L("设置"), systemImage: "gearshape.fill") }.tag(Tab.settings)
                }.id(library.demo)
            }
        }.overlay(alignment: .bottom) {
            if let toast = library.toast {
                Text(toast).font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(.ultraThickMaterial, in: Capsule()).padding(.horizontal, 16).padding(.bottom, 89)
                    .allowsHitTesting(false).transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }.animation(.easeOut(duration: 0.19), value: library.toast)
            .sheet(item: $library.panel) { p in
                panel(p).preferredColorScheme(.dark).tint(.sea)
                    .environment(\.locale, library.language.locale)
            }
            .fileImporter(isPresented: $library.importing, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url): library.importFile(url)
                case .failure(let e): library.notice = Notice(e.localizedDescription)
                }
            }
            .fileExporter(
                isPresented: $library.exporting, document: library.exported, contentType: .json,
                defaultFilename: L("网屿设备清单")
            ) { result in
                if case .failure(let e) = result { library.notice = Notice(e.localizedDescription) }
                if case .success = result { library.message(L("设备清单已导出")) }
                library.exported = nil
            }
            .alert(item: $library.notice) { e in
                Alert(
                    title: Text(L("网屿")), message: Text(e.localizedDescription),
                    dismissButton: .default(Text(L("好"))))
            }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(5))
                    if !Task.isCancelled && library.active { library.tick() }
                }
            }
    }
    func nav<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            content().navigationDestination(for: UUID.self) { id in DeviceDetail(id: id) }
        }
    }
    @ViewBuilder func panel(_ p: Panel) -> some View {
        switch p {
        case .create:
            if library.demo {
                InfoPanel(
                    symbol: "square.stack.3d.up", title: L("添加自己的设备"), detail: L("退出演示后，原有设备清单会恢复。"),
                    action: L("退出演示并添加")
                ) {
                    library.toggleDemo()
                }
            } else {
                CreateFlow()
            }
        case .edit(let d): NavigationStack { Editor(device: d) }
        case .review(let archive): Review(archive: archive)
        case .group: GroupPicker()
        case .routes: RoutePicker()
        case .tasks: TaskList()
        case .confirmTask(let e):
            InfoPanel(
                symbol: "doc.text.magnifyingglass", title: L("读取任务摘要？"),
                detail:
                    L(
                        "{0} · {1} · {2}\n{3}\n\n只读取此 HTTPS 地址的一份 JSON，不会提交登录信息。", e.device.group, e.device.name,
                        e.device.pathLabel, e.taskURL?.absoluteString ?? ""),
                action: L("仅本次读取")
            ) {
                library.panel = nil
                library.readBrief(e)
            }
        case .handoff(let e):
            InfoPanel(
                symbol: e.service.kind.symbol, title: L("演示 · 打开{0}", e.service.label),
                detail:
                    L(
                        "{0} · {1} · {2}\n{3}\n\n演示仅显示目标，不连接设备。", e.device.group, e.device.name, e.device.pathLabel,
                        e.target),
                action: L("知道了")
            ) {
                library.panel = nil
            }
        case .confirmHTTP(let entry, let url):
            InfoPanel(
                symbol: "lock.open", title: L("此连接未加密"), detail: url.absoluteString + L("\n仅在可信网络继续，避免输入敏感信息。"),
                action: L("在浏览器中打开")
            ) {
                library.panel = nil
                library.handoff(entry, link: url)
            }
        case .fallback(let s, let host):
            InfoPanel(
                symbol: s.kind.symbol, title: L("没有可用的客户端"),
                detail: s.copyTarget(host) + "\n"
                    + (s.kind == .smb
                        ? L("请在「文件」的浏览菜单选择「连接服务器」。") : L("复制后粘贴到支持 {0} 的客户端。", s.kind.rawValue.uppercased())),
                action: s.kind == .ssh ? L("复制命令") : L("复制地址")
            ) {
                library.panel = nil
                library.copy(s.copyTarget(host))
            }
        }
    }
}

struct InfoPanel: View {
    @Environment(Library.self) var library
    let symbol: String
    let title: String
    let detail: String
    let action: String
    let perform: () -> Void
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: symbol).font(.largeTitle).foregroundStyle(Color.sea)
                Text(title).font(.title2.bold())
                Text(detail).font(.subheadline).foregroundStyle(Color.faint).multilineTextAlignment(.center)
                    .textSelection(.enabled)
                Button(action, action: perform).buttonStyle(ActionStyle())
                Button(L("取消")) { library.panel = nil }.frame(minHeight: 44)
            }.padding(29)
        }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }
}
