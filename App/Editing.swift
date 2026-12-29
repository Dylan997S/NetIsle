import SwiftUI

struct CreateFlow: View {
    @Environment(Library.self) private var library
    @State private var newDevice: Device?
    @State private var discovering = false
    @State private var pendingLink = ""
    @State private var linkError = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Button {
                        discovering = true
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "dot.radiowaves.left.and.right").font(.title2).foregroundStyle(
                                Color.sea)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L("发现附近设备")).font(.headline)
                                Text(L("浏览 Bonjour 服务")).font(.caption).foregroundStyle(Color.faint)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(
                                Color.faint)
                        }.padding(17).panelCard()
                    }.buttonStyle(Tactile()).accessibilityIdentifier("add.discover")
                    HStack {
                        Image(systemName: "link").foregroundStyle(Color.faint)
                        TextField(
                            L("粘贴管理网址"), text: $pendingLink, prompt: Text(L("粘贴管理网址")).foregroundStyle(Color.faint)
                        )
                        .keyboardType(.URL).textInputAutocapitalization(.never)
                        .autocorrectionDisabled().onSubmit { withLink() }.accessibilityIdentifier("add.url")
                        Button {
                            withLink()
                        } label: {
                            Image(systemName: "arrow.right.circle.fill").font(.title2).frame(width: 40, height: 44)
                        }.disabled(pendingLink.clean.isEmpty).accessibilityLabel(L("使用网址"))
                    }.padding(.horizontal, 14).padding(.vertical, 5).panelCard(17)
                    if linkError {
                        Text(L("请使用完整地址，如 https://nas.local:5001，去掉账号、密码、参数和片段。")).font(.footnote).foregroundStyle(
                            Color.apricot)
                    }
                    Text(L("按设备类型添加")).font(.headline).padding(.top, 6)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 11), count: 3), spacing: 11)
                    {
                        ForEach(Hardware.allCases) { h in
                            Button {
                                newDevice = Device(
                                    name: "", hardware: h, group: library.group ?? L("家中"), host: "",
                                    services: [h.initial])
                            } label: {
                                VStack(spacing: 7) {
                                    Miniature(kind: h, size: 70)
                                    Text(h.title).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                                        .lineLimit(1).minimumScaleFactor(0.75)
                                }.frame(maxWidth: .infinity).padding(.vertical, 13).panelCard(19)
                            }.buttonStyle(Tactile()).accessibilityIdentifier("add.\(h.rawValue)")
                        }
                    }
                }.padding(.horizontal, 20).padding(.vertical, 10)
            }.pageSurface().navigationTitle(L("添加设备")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("取消")) { library.panel = nil } } }
                .navigationDestination(item: $newDevice) { d in Editor(device: d, creating: true) }
                .navigationDestination(isPresented: $discovering) { DiscoveryView() }
        }
    }
    private func withLink() {
        guard let (address, service) = Host.parseLink(pendingLink) else {
            linkError = true
            return
        }
        linkError = false
        let hardware: Hardware = service.port == 5001 ? .nas : service.port == 8006 ? .server : .other
        newDevice = Device(
            name: "", hardware: hardware, group: library.group ?? L("家中"), host: address, services: [service])
    }
}

struct DiscoveryView: View {
    @StateObject private var ads = Advertisements()
    @Environment(Library.self) private var library
    @Environment(\.scenePhase) private var phase
    @State private var selected: Device?
    @State private var visible = false
    var body: some View {
        ScrollView {
            VStack(spacing: 17) {
                Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 52, weight: .light))
                    .foregroundStyle(Color.sea).padding(.top, 26)
                Text(L("查找同一网络的设备")).font(.title3.bold())
                Text(L("仅列出主动发布网页、SSH、屏幕或文件共享服务的设备。请核对设备身份后再添加。"))
                    .multilineTextAlignment(.center).font(.subheadline).foregroundStyle(Color.faint)
                if let error = ads.error {
                    Text(error).foregroundStyle(Color.apricot).font(.subheadline)
                    Button(L("重新查找")) { ads.start() }
                }
                if ads.items.isEmpty {
                    Text(L("没有找到？请确认已允许本地网络权限，也可以返回后按设备类型手动添加。"))
                        .font(.footnote).foregroundStyle(Color.faint).padding(20).panelCard()
                    Button(L("打开系统设置")) {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    }
                }
                ForEach(ads.items, id: \.self) { s in
                    Button {
                        ads.choose(s)
                    } label: {
                        HStack {
                            Image(systemName: Advertisements.kinds[s.type]?.symbol ?? "network").foregroundStyle(
                                Color.sea)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(s.name).foregroundStyle(.white)
                                Text(Advertisements.kinds[s.type]?.title ?? s.type).font(.caption).foregroundStyle(
                                    Color.faint)
                            }
                            Spacer()
                            if ads.resolving == s {
                                ProgressView()
                            } else {
                                Image(systemName: "chevron.right").foregroundStyle(Color.faint)
                            }
                        }.padding(17).panelCard(18)
                    }.buttonStyle(Tactile())
                }
            }.padding(20)
        }.pageSurface().navigationTitle("Bonjour")
            .onAppear {
                visible = true
                ads.selected = { d in
                    var d = d
                    d.group = library.group ?? L("家中")
                    selected = d
                }
                ads.start()
            }
            .onDisappear {
                visible = false
                ads.stop()
                ads.selected = nil
            }
            .onChange(of: phase) { _, p in
                if p == .background { ads.stop() }
                if p == .active && visible && selected == nil { ads.start() }
            }
            .navigationDestination(item: $selected) { d in Editor(device: d, creating: true) }
    }
}

struct Editor: View {
    @Environment(Library.self) private var library
    @State private var d: Device
    @State private var error: Notice?
    let creating: Bool
    init(device: Device, creating: Bool = false) {
        _d = State(initialValue: device)
        self.creating = creating
    }
    var body: some View {
        Form {
            Section {
                HStack {
                    Miniature(kind: d.hardware, size: 55)
                    Picker(L("设备类型"), selection: $d.hardware) {
                        ForEach(Hardware.allCases) { h in Text(h.title).tag(h) }
                    }
                }
                LabeledContent(L("名称")) {
                    TextField(L("设备名称"), text: $d.name, prompt: Text(L("例如 家中 NAS")).foregroundStyle(Color.faint))
                        .multilineTextAlignment(.trailing).accessibilityIdentifier("edit.name")
                }
                HStack {
                    Text(L("地点"))
                    TextField(L("家中、办公室…"), text: $d.group).multilineTextAlignment(.trailing)
                    Menu {
                        ForEach(Array(Set([L("家中"), L("办公室"), L("工作室")] + library.groups)).sorted(), id: \.self) {
                            g in
                            Button(g) { d.group = g }
                        }
                    } label: {
                        Image(systemName: "chevron.up.chevron.down").frame(width: 26, height: 32)
                    }.accessibilityLabel(L("选择已有地点"))
                }
                Toggle(L("加入常用"), isOn: $d.favorite)
            }.listRowBackground(Color.slate)
            Section {
                TextField(
                    L("IP 或主机名"), text: $d.host, prompt: Text(L("IP 或主机名，如 nas.local")).foregroundStyle(Color.faint)
                )
                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                .accessibilityIdentifier("edit.host")
                if d.hostRole == .tailscale
                    || (!d.host.clean.isEmpty && !Host.isTail(d.host) && !d.host.contains(".")
                        && !d.host.contains(":"))
                {
                    Toggle(
                        L("主地址是 Tailscale 节点或短名称"),
                        isOn: Binding(
                            get: { d.hostRole == .tailscale }, set: { d.hostRole = $0 ? .tailscale : nil }))
                }
                TextField(
                    L("Tailscale 地址"), text: $d.vpn,
                    prompt: Text(L("Tailscale IP 或 MagicDNS（可选）")).foregroundStyle(Color.faint)
                )
                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                .accessibilityIdentifier("edit.vpn")
                if !d.vpn.clean.isEmpty {
                    Picker(L("第二个地址"), selection: Binding(get: { d.alternateRole }, set: { d.vpnRole = $0 })) {
                        ForEach(AddressRole.allCases, id: \.self) { role in Text(role.label).tag(role) }
                    }
                    if d.vpnRole == nil && !Host.isTail(d.vpn) {
                        Text(L("如果填写了短名称或子网地址，请在上方指定类型。")).font(.footnote).foregroundStyle(Color.apricot)
                    }
                    Toggle(L("优先用第二个地址"), isOn: $d.useVPN)
                }
            } header: {
                Text(L("连接路径"))
            } footer: {
                Text(L("可只填一个 Tailscale 主地址。远程优先使用独立节点 IP 或完整 .ts.net 域名。子网路由须已配置，多地重叠网段请用唯一地址。"))
            }.listRowBackground(Color.slate)
            ForEach($d.services) { $service in
                ServiceEditor(
                    service: $service, primary: service.id == d.services.first?.id,
                    tail: d.hasTail || service.tailPort != nil
                ) {
                    let key = service.id
                    d.services.removeAll { $0.id == key }
                }
            }
            if d.services.count < 8 {
                Section {
                    Menu {
                        ForEach(Transport.allCases) { t in
                            Button {
                                d.services.append(Service(t))
                            } label: {
                                Label(t.title, systemImage: t.symbol)
                            }
                        }
                    } label: {
                        Label(L("添加另一个入口"), systemImage: "plus.circle")
                    }.accessibilityIdentifier("edit.more")
                } footer: {
                    Text(L("只填写你有权管理的设备。不要在名称、地址或路径中填写密码或令牌。修改目标后会清除对应的历史记录。"))
                }.listRowBackground(Color.slate)
            }
        }.scrollContentBackground(.hidden).pageSurface().scrollDismissesKeyboard(.interactively)
            .navigationTitle(creating ? L("设备信息") : L("编辑设备")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !creating {
                    ToolbarItem(placement: .cancellationAction) { Button(L("取消")) { library.panel = nil } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("保存")) { store() }.bold().accessibilityIdentifier("edit.save")
                }
            }
            .alert(item: $error) { e in
                Alert(
                    title: Text(L("无法保存")), message: Text(e.localizedDescription),
                    dismissButton: .default(Text(L("好"))))
            }
    }
    func store() {
        do {
            d.standardize()
            try library.save(d)
            InterfaceSounds.shared.play(.saved)
            if library.group != nil { library.changeGroup(d.group) }
            library.panel = nil
            library.message(creating ? L("已添加 {0}", d.name) : L("设备已更新"))
        } catch { self.error = Notice(error.localizedDescription) }
    }
}

struct ServiceEditor: View {
    @Binding var service: Service
    let primary: Bool
    let tail: Bool
    let remove: () -> Void
    @State private var remotePort: String
    @State private var port: String
    init(service: Binding<Service>, primary: Bool, tail: Bool, remove: @escaping () -> Void) {
        _service = service
        self.primary = primary
        self.tail = tail
        _remotePort = State(initialValue: service.wrappedValue.tailPort.map(String.init) ?? "")
        self.remove = remove
        _port = State(initialValue: String(service.wrappedValue.port))
    }
    var body: some View {
        Section {
            Picker(L("协议"), selection: $service.kind) {
                ForEach(Transport.allCases) { k in Text(k.title).tag(k) }
            }.onChange(of: service.kind) { old, new in
                if service.port == old.port || service.port == 0 || !old.isWeb || !new.isWeb {
                    port = String(new.port)
                    service.port = new.port
                }
                if !new.isWeb && new != .smb { service.path = "" }
                if new != .https { service.taskPath = nil }
                if ["DSM", L("管理后台")].contains(service.title) && !new.isWeb { service.title = "" }
            }
            HStack {
                Text(L("端口"))
                TextField("1 – 65535", text: $port).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    .accessibilityIdentifier(primary ? "edit.port" : "extra.port")
                    .onChange(of: port) { _, new in service.port = Int(new) ?? 0 }
            }
            if tail {
                HStack {
                    Text(L("Tailscale 端口"))
                    TextField(L("同上"), text: $remotePort).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("edit.tailPort")
                        .onChange(of: remotePort) { _, value in
                            service.tailPort = value.isEmpty ? nil : (Int(value) ?? 0)
                        }
                }
            }
            Toggle(L("固定到首页"), isOn: Binding(get: { service.pinned == true }, set: { service.pinned = $0 }))
            TextField(
                L("入口名称"), text: $service.title,
                prompt: Text(L("入口名称（默认{0}）", service.kind.title)).foregroundStyle(Color.faint))
            if service.kind.isWeb || service.kind == .smb {
                TextField(
                    L("路径"), text: $service.path, prompt: Text(L("路径（可选，如 /admin）")).foregroundStyle(Color.faint)
                )
                .autocorrectionDisabled().textInputAutocapitalization(.never).keyboardType(.URL)
            }
            if service.kind == .https {
                TextField(
                    L("任务 JSON 路径（可选）"),
                    text: Binding(
                        get: { service.taskPath ?? "" }, set: { service.taskPath = $0.isEmpty ? nil : $0 })
                )
                .autocorrectionDisabled().textInputAutocapitalization(.never).keyboardType(.URL)
            }
            if !primary { Button(L("删除入口"), role: .destructive, action: remove) }
        } header: {
            Text(primary ? L("主入口 · 用于状态检测和快速连接") : L("其他入口"))
        }.listRowBackground(Color.slate)
    }
}

struct Review: View {
    @Environment(Library.self) var library
    var archive: Archive
    @State private var chosen: Set<UUID> = []
    @State private var failure: Notice?
    private var additions: [Device] { archive.changes(to: library.devices) }
    private var defaultIDs: Set<UUID> { Set(archive.additions(to: library.devices).map(\.id)) }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(L("首次导入多地点清单默认使用 Tailscale。相同记录会跳过，更新项需逐台勾选。更新会替换原入口，已改动入口的历史会清除。")).font(.subheadline)
                    HStack {
                        Text(L("已选 {0} · 跳过 {1}", chosen.count, archive.devices.count - additions.count))
                            .foregroundStyle(
                                Color.faint)
                        Spacer()
                        Button(chosen.isEmpty ? L("选中新增") : L("清空选择")) {
                            chosen = chosen.isEmpty ? defaultIDs : []
                        }
                    }
                }.listRowBackground(Color.slate)
                ForEach(additions) { d in
                    Button {
                        if chosen.contains(d.id) { chosen.remove(d.id) } else { chosen.insert(d.id) }
                    } label: {
                        ImportRow(
                            device: d, old: library.devices.first(where: { $0.id == d.id }),
                            selected: chosen.contains(d.id))
                    }
                }.listRowBackground(Color.slate)
            }.scrollContentBackground(.hidden).pageSurface().navigationTitle(L("确认导入"))
                .navigationBarTitleDisplayMode(
                    .inline
                )
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(L("取消")) { library.panel = nil } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L("导入")) {
                            do {
                                try library.merge(
                                    additions.filter { chosen.contains($0.id) }, reviewingUpdates: true)
                            } catch {
                                failure = Notice(error.localizedDescription)
                            }
                        }.disabled(chosen.isEmpty).accessibilityIdentifier("import.commit")
                    }
                }
                .onAppear { chosen = defaultIDs }
                .alert(item: $failure) { e in
                    Alert(
                        title: Text(L("导入失败")), message: Text(e.localizedDescription),
                        dismissButton: .default(Text(L("好"))))
                }
        }
    }
}

private struct ImportRow: View {
    let device: Device
    let old: Device?
    let selected: Bool
    func summary(_ service: Service) -> String {
        let pin = service.pinned == true ? "★ " : ""
        let tail = service.tailPort.map { " · Tailscale \($0)" } ?? ""
        let task = service.taskPath.map { L(" · 任务 ") + $0 } ?? ""
        return pin + service.label + " · " + service.subtitle + tail + task
    }
    var body: some View {
        HStack(alignment: .top) {
            Image(systemName: selected ? "checkmark.circle.fill" : "circle").foregroundStyle(Color.sea)
            VStack(alignment: .leading, spacing: 6) {
                if let old {
                    Text(L("更新 · 原有 {0}", old.name)).foregroundStyle(Color.apricot)
                    let original = [old.host, old.vpn].filter { !$0.isEmpty }.joined(separator: " · ")
                    Text(L("原路径 ") + original)
                    Text(old.services.map(summary).joined(separator: L("、")))
                }
                Text("\(device.group) · \(device.name)").font(.headline).foregroundStyle(.white)
                Text(device.host)
                if !device.vpn.isEmpty {
                    Text("\(device.alternateRole.label) · \(device.vpn)").foregroundStyle(Color.sea)
                }
                ForEach(device.services) { service in Text(summary(service)) }
            }.font(.footnote).foregroundStyle(Color.faint)
        }
    }
}
