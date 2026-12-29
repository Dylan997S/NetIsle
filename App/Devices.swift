import SwiftUI

struct Devices: View {
    @Environment(Library.self) var library
    private var filter: String { library.deviceFilter }
    private var search: String { library.deviceSearch }
    private var type: Hardware? { library.deviceType }
    var filtered: [Device] {
        library.current.filter { d in
            let status = library.tally([d])
            let matches: Bool =
                switch filter {
                case "可达": status.ok > 0
                case "异常": status.trouble > 0
                case "待检测": status.waiting + status.held > 0
                case "常用": d.favorite
                default: true
                }
            let text =
                ([d.name, d.group, d.host, d.vpn, d.hardware.title, d.pathLabel, d.hasTail ? "Tailscale" : ""]
                + d.services.map { $0.label + " " + $0.subtitle }).joined(separator: " ")
            return matches && (type == nil || type == d.hardware)
                && (search.clean.isEmpty || text.localizedCaseInsensitiveContains(search.clean))
        }
    }
    var body: some View {
        @Bindable var library = library
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(L("设备")).font(.largeTitle.bold()).fixedSize()
                    Text("\(filtered.count)").font(.headline).foregroundStyle(Color.faint).fixedNumber()
                    Spacer()
                    Button {
                        library.panel = .group
                    } label: {
                        HStack(spacing: 5) {
                            Text(library.group ?? L("全部地点")).lineLimit(1)
                            Image(systemName: "chevron.down").font(.caption.bold())
                        }.font(.subheadline).foregroundStyle(Color.faint).frame(minHeight: 44)
                    }
                    Button {
                        library.panel = .create
                    } label: {
                        Image(systemName: "plus").navIcon(L("添加设备"))
                    }
                    .buttonStyle(Tactile())
                }
                HStack {
                    Image(systemName: "magnifyingglass")
                    TextField(
                        L("名称、IP 或服务"), text: $library.deviceSearch,
                        prompt: Text(L("名称、IP 或服务")).foregroundStyle(Color.faint)
                    )
                    .textInputAutocapitalization(.never).autocorrectionDisabled().foregroundStyle(.white)
                    .accessibilityIdentifier("devices.search")
                    if !search.isEmpty {
                        Button {
                            library.deviceSearch = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }.accessibilityLabel(L("清除"))
                    }
                    Menu {
                        Button(L("所有类型")) { library.deviceType = nil }
                        ForEach(Hardware.allCases) { h in
                            Button {
                                library.deviceType = h
                            } label: {
                                if h == type { Label(h.title, systemImage: "checkmark") } else { Text(h.title) }
                            }
                        }
                    } label: {
                        Image(
                            systemName: type == nil
                                ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill"
                        )
                        .font(.title3).frame(width: 32, height: 42).foregroundStyle(
                            type == nil ? Color.faint : Color.sea)
                    }.accessibilityLabel(L("设备类型"))
                }.padding(.horizontal, 13).padding(.vertical, 3).foregroundStyle(Color.faint).panelCard(16)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if let type {
                            Button {
                                library.deviceType = nil
                            } label: {
                                Pill(title: type.title + " ×", color: .lilac)
                            }
                        }
                        ForEach(["全部", "常用", "可达", "异常", "待检测"], id: \.self) { f in
                            Button {
                                library.deviceFilter = f
                            } label: {
                                Text(L(f)).font(.subheadline.weight(.medium)).foregroundStyle(
                                    f == filter ? Color.ink : Color.faint
                                )
                                .padding(.horizontal, 15).padding(.vertical, 9).background(
                                    f == filter ? Color.sea : Color.slate, in: Capsule())
                            }.buttonStyle(Tactile())
                        }
                    }
                }
                if filtered.isEmpty {
                    ContentUnavailableView {
                        Label(L("没有匹配的设备"), systemImage: "magnifyingglass")
                    } actions: {
                        Button(L("清除筛选")) { library.resetSearch() }
                    }.padding(.vertical, 35)
                } else {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(library.groups, id: \.self) { g in
                            let rows = filtered.filter { $0.group == g }
                            if !rows.isEmpty {
                                Text(g).font(.subheadline.weight(.medium)).foregroundStyle(Color.faint).padding(
                                    .top, 6)
                                ForEach(rows) { item in
                                    HStack(spacing: 0) {
                                        DeviceLink(id: item.id) {
                                            HStack(spacing: 12) {
                                                Miniature(kind: item.hardware, size: 56)
                                                VStack(alignment: .leading, spacing: 5) {
                                                    Text(item.name).font(.headline).lineLimit(1)
                                                    Text(item.pathLabel + " · " + item.address).font(
                                                        .system(.caption, design: .monospaced)
                                                    )
                                                    .foregroundStyle(Color.faint)
                                                    .lineLimit(1).truncationMode(.middle)
                                                    StateText(device: item, detailed: true)
                                                }
                                                Spacer(minLength: 0)
                                            }.padding(.leading, 13).padding(.vertical, 14)
                                        }.buttonStyle(Tactile())
                                        Button {
                                            library.open(item)
                                        } label: {
                                            Image(systemName: item.primary.kind.symbol).navIcon(
                                                L("打开{0}", item.primary.label))
                                        }.buttonStyle(Tactile()).padding(.horizontal, 13)
                                    }.panelCard(20).contextMenu { DeviceMenu(item: item) }
                                }
                            }
                        }
                    }
                }
                if library.demo { Text(L("演示模式 · 使用示例地址，连接已停用")).font(.footnote).foregroundStyle(Color.lilac) }
            }.padding(.horizontal, 19).padding(.top, 10).padding(.bottom, 30)
        }.scrollDismissesKeyboard(.interactively).refreshable { await library.pullRefresh() }
            .pageSurface().toolbar(.hidden, for: .navigationBar)
    }
}

struct DeviceDetail: View {
    let id: UUID
    @Environment(Library.self) var library
    @Environment(\.dismiss) var dismiss
    @State private var deleting = false
    @State private var displayed: UUID?
    var item: Device? { library.devices.first { $0.id == id } }
    var body: some View {
        ScrollView {
            if let d = item {
                let result = library.tally([d])
                VStack(spacing: 0) {
                    ZStack {
                        Matrix(color: d.hardware.color)
                        HardwareStage(kind: d.hardware, color: library.tint(d), size: 134)
                    }.frame(height: 172)
                    Text(d.name).font(.title.bold()).multilineTextAlignment(.center).padding(.horizontal)
                    HStack(spacing: 7) {
                        Text(d.group).lineLimit(1)
                        Text("·")
                        Text(L("{0}/{1} 服务可达", result.ok, result.total))
                        if result.trouble > 0 { Text(L("· {0} 异常", result.trouble)).foregroundStyle(Color.apricot) }
                    }.font(.subheadline).foregroundStyle(Color.faint).padding(.top, 6)
                    VStack(spacing: 14) {
                        if library.demo { Pill(title: L("演示模式 · 连接已停用"), color: .lilac) }
                        PathCard(d: d)
                        SectionLabel(L("连接入口")) {
                            Button {
                                if library.checking.contains(id) { library.stop() } else { library.refresh([d]) }
                            } label: {
                                Label(
                                    library.checking.contains(id) ? L("停止") : L("检测全部"),
                                    systemImage: library.checking.contains(id) ? "stop" : "arrow.clockwise"
                                )
                                .foregroundStyle(Color.sea).frame(minHeight: 42)
                            }.disabled(!library.checking.isEmpty && !library.checking.contains(id))
                        }
                        VStack(spacing: 0) {
                            ForEach(d.services) { s in
                                if s.id != d.primary.id { Divider().padding(.leading, 65) }
                                EntryRow(entry: Entry(device: d, service: s), displayed: $displayed)
                            }
                        }.panelCard(20)
                        Text(L("轻点服务打开，点右侧 ••• 固定到首页或查看历史。可达仅表示 TCP 建连成功。"))
                            .font(.footnote).foregroundStyle(Color.faint).frame(
                                maxWidth: .infinity, alignment: .leading)
                        let service = d.services.first { $0.id == displayed } ?? d.primary
                        ForEach(d.services.filter { $0.taskPath != nil }) { s in
                            BriefCard(entry: Entry(device: d, service: s))
                        }
                        SectionLabel(L("连接记录")) {
                            Menu {
                                ForEach(d.services) { s in
                                    Button(s.label) { displayed = s.id }
                                }
                            } label: {
                                HStack {
                                    Text(service.label)
                                    Image(systemName: "chevron.down").font(.caption)
                                }
                                .frame(minHeight: 44).foregroundStyle(Color.sea)
                            }
                        }
                        HistoryCard(item: d, service: service)
                        if !library.demo {
                            Button(L("移除设备"), role: .destructive) { deleting = true }.padding(.top, 20)
                        }
                    }.padding(.top, 22).padding(.horizontal, 19)
                }.padding(.bottom, 44)
            }
        }.pageSurface().navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
            .toolbar {
                if let item, !library.demo {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            library.toggleFavorite(item)
                        } label: {
                            Image(systemName: item.favorite ? "star.fill" : "star").foregroundStyle(
                                item.favorite ? Color.sea : .white)
                        }.accessibilityLabel(item.favorite ? L("移出常用") : L("加入常用"))
                        Button(L("编辑")) { library.panel = .edit(item) }.accessibilityIdentifier("detail.edit")
                    }
                }
            }
            .alert(L("从清单中移除设备？"), isPresented: $deleting) {
                Button(L("取消"), role: .cancel) {}
                Button(L("移除"), role: .destructive) {
                    guard let item else { return }
                    do {
                        try library.remove(item)
                        dismiss()
                    } catch { library.notice = Notice(error.localizedDescription) }
                }
            } message: {
                Text(L("此设备在网屿中的检测记录也会删除。设备本身不会受影响。"))
            }
    }
}

struct HistoryCard: View {
    let item: Device
    let service: Service
    @Environment(Library.self) var library
    var body: some View {
        let history = library.history(item, service)
        let latest = history.first
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text(item.target(for: service)).font(.system(.footnote, design: .monospaced)).foregroundStyle(
                    Color.faint)
                Spacer()
                if let latest { Text(latest.date, style: .time).font(.caption).foregroundStyle(Color.faint) }
            }
            if let latest {
                HStack(alignment: .firstTextBaseline) {
                    Text(latest.outcome.title).font(.headline).foregroundStyle(latest.outcome.color)
                    if let ms = latest.ms { Text("\(ms) ms").font(.title2.bold()).fixedNumber() }
                    Spacer()
                    if library.status(item, service) == nil {
                        Text(L("历史结果")).font(.caption).foregroundStyle(Color.apricot)
                    }
                }
                if history.count > 1 { HistoryGraph(samples: history) }
                let ok = history.filter { $0.outcome == .reachable }.count
                HStack {
                    Text(L("最近 {0} 次 · {1} 次可达", history.count, ok))
                    Spacer()
                    Text(L("TCP 建连耗时"))
                }.font(.caption).foregroundStyle(Color.faint)
                Text(latest.outcome.hint).font(.footnote).foregroundStyle(Color.faint)
            } else {
                Label(L("尚未检测该路径下的这个入口"), systemImage: "waveform.path.ecg").font(.subheadline)
            }
        }.padding(17).panelCard(20)
    }
}

struct HistoryGraph: View {
    let samples: [Sample]
    var body: some View {
        Canvas { ctx, size in
            let highest = CGFloat(samples.compactMap(\.ms).max() ?? 1)
            let step = size.width / CGFloat(max(24, samples.count))
            for (index, s) in samples.enumerated() {
                let h = s.ms.map { max(4, size.height * CGFloat($0) / max(1, highest)) } ?? 6
                let x = size.width - step * CGFloat(index + 1)
                ctx.fill(
                    Path(
                        roundedRect: CGRect(x: x, y: size.height - h, width: max(1, step * 0.65), height: h),
                        cornerRadius: 3),
                    with: .linearGradient(
                        Gradient(colors: [s.outcome.color, s.outcome.color.opacity(0.38)]),
                        startPoint: CGPoint(x: x, y: size.height - h), endPoint: CGPoint(x: x, y: size.height)))
            }
        }.frame(height: 53).accessibilityHidden(true)
    }
}
