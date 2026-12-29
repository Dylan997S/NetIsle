import SwiftUI

struct Activity: View {
    @Environment(Library.self) private var library
    @State private var screen = 0
    private var failures: Bool { screen == 2 }
    @State private var expanded = false
    private var rows: [(sample: Sample, device: Device)] {
        let lookup = Dictionary(uniqueKeysWithValues: library.current.map { ($0.id, $0) })
        return library.samples.compactMap { s in
            guard let d = lookup[s.device], !failures || s.outcome != .reachable,
                let service = d.services.first(where: { $0.id == s.service }), d.matches(s, service: service)
            else { return nil }
            return (s, d)
        }
    }
    var body: some View {
        let entries = rows
        ScrollView {
            VStack(alignment: .leading, spacing: 19) {
                HStack {
                    Text(L("动态")).font(.largeTitle.bold())
                    Spacer()
                    Button {
                        library.panel = .group
                    } label: {
                        HStack(spacing: 5) {
                            Text(library.group ?? L("全部地点"))
                            Image(systemName: "chevron.down").font(.caption.bold())
                        }
                        .font(.subheadline).foregroundStyle(Color.faint)
                    }
                }
                if !library.samples.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Image(systemName: "waveform.path.ecg").foregroundStyle(Color.sea)
                            Text(L("主入口记录")).font(.headline)
                            Spacer()
                            if library.demo { Pill(title: L("演示"), color: .lilac) }
                        }
                        ForEach(library.current.prefix(expanded ? library.current.count : 5)) { item in
                            NavigationLink(value: item.id) {
                                HStack(spacing: 8) {
                                    Text(item.name).font(.subheadline.weight(.medium)).lineLimit(1)
                                        .minimumScaleFactor(0.78).frame(
                                            width: library.language.resolved() == .english ? 114 : 102,
                                            alignment: .leading)
                                    SampleStrip(results: library.history(item))
                                    Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                                        .foregroundStyle(Color.faint)
                                }.frame(minHeight: 27)
                            }.buttonStyle(Tactile())
                        }
                        if library.current.count > 5 {
                            Button(expanded ? L("收起") : L("展开全部 {0} 台", library.current.count)) {
                                expanded.toggle()
                            }
                            .font(.footnote.weight(.medium)).frame(maxWidth: .infinity)
                        }
                        HStack(spacing: 6) {
                            LightDot(color: .sea)
                            Text(L("可达"))
                            LightDot(color: .apricot)
                            Text(L("异常"))
                            Spacer()
                            Text(L("近 20 次 · 最新在右")).lineLimit(2).multilineTextAlignment(.trailing)
                                .minimumScaleFactor(0.87)
                        }.font(.caption).foregroundStyle(Color.faint)
                    }.padding(17).panelCard()
                }
                Picker(L("动态类型"), selection: $screen) {
                    Text(L("事件")).tag(0)
                    Text(L("全部记录")).tag(1)
                    Text(L("仅异常")).tag(2)
                }.pickerStyle(.segmented)
                if screen == 0 {
                    let incidents = library.episodes
                    if incidents.isEmpty {
                        ContentUnavailableView(
                            L("当前路径暂无异常事件"), systemImage: "checkmark.circle",
                            description: Text(L("连续失败会归成一条记录，恢复时标明时间。"))
                        )
                    } else {
                        ForEach(incidents.prefix(100)) { incident in
                            NavigationLink(value: incident.entry.device.id) {
                                IncidentRow(event: incident)
                            }.buttonStyle(Tactile())
                        }
                    }
                } else if entries.isEmpty {
                    ContentUnavailableView {
                        Label(failures ? L("暂无异常记录") : L("还没有检测记录"), systemImage: "waveform.path.ecg")
                    } description: {
                        Text(L("检测当前路径的服务后，这里会显示每次结果。"))
                    } actions: {
                        Button(L("开始检测")) { library.refresh(library.current) }.disabled(!library.checking.isEmpty)
                    }.padding(.vertical, 38)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(entries.prefix(200), id: \.sample.id) { row in
                            let s = row.sample
                            NavigationLink(value: row.device.id) {
                                HStack(spacing: 13) {
                                    LightDot(color: s.outcome.color, size: 8)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(
                                            row.device.name + " · "
                                                + (row.device.services.first { $0.id == s.service }?.label ?? "")
                                        ).font(.headline).lineLimit(1)
                                        Text(s.target).font(.system(.caption, design: .monospaced)).foregroundStyle(
                                            Color.faint
                                        ).lineLimit(1).truncationMode(.middle)
                                    }
                                    Spacer(minLength: 0)
                                    VStack(alignment: .trailing, spacing: 5) {
                                        Text(s.ms.map { "\($0) ms" } ?? s.outcome.title).font(
                                            .subheadline.weight(.medium)
                                        ).fixedNumber().foregroundStyle(s.outcome.color)
                                        Text(
                                            s.date,
                                            format: .dateTime.month(.twoDigits).day(.twoDigits).hour().minute()
                                                .second()
                                        ).font(.caption2).foregroundStyle(Color.faint)
                                    }
                                }.padding(.vertical, 15)
                            }.buttonStyle(Tactile())
                            Divider()
                        }
                        if entries.count > 200 {
                            Text(L("显示最新 200 条记录")).font(.footnote).foregroundStyle(Color.faint).padding()
                        }
                    }.padding(.horizontal, 15).panelCard()
                }
            }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 30)
        }.refreshable { await library.pullRefresh() }.pageSurface().toolbar(.hidden, for: .navigationBar)
    }
}

struct IncidentRow: View {
    @Environment(Library.self) var library
    let event: Episode
    var body: some View {
        let e = event.entry
        let restored = event.recovery != nil
        let recent = library.status(e.device, e.service)?.id == event.last.id
        let color: Color = restored ? .sea : recent ? .apricot : .faint
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: restored ? "checkmark.circle" : "exclamationmark.triangle")
                .font(.title3).foregroundStyle(color).padding(.top, 2)
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(e.device.name + " · " + e.service.label).font(.headline).lineLimit(2)
                    Spacer(minLength: 0)
                    Text(restored ? L("已恢复") : recent ? event.last.outcome.title : L("历史")).font(.caption.bold())
                        .foregroundStyle(color)
                }
                Text(L("{0} · {1} · 连续 {2} 次异常", e.device.group, e.device.pathLabel, event.count))
                    .font(.subheadline).foregroundStyle(Color.faint)
                HStack(spacing: 5) {
                    Text(event.first.date, format: .dateTime.month(.twoDigits).day(.twoDigits).hour().minute())
                    if let end = event.recovery {
                        Image(systemName: "arrow.right")
                        Text(end.date, format: .dateTime.hour().minute())
                    }
                }.font(.caption).foregroundStyle(Color.faint)
            }.multilineTextAlignment(.leading)
        }.padding(17).panelCard()
    }
}

struct SampleStrip: View {
    let results: [Sample]
    var body: some View {
        HStack(spacing: 3) {
            ForEach((0..<20).reversed(), id: \.self) { i in
                Capsule().fill(i < results.count ? results[i].outcome.color : Color.raised).frame(height: 17)
            }
        }.accessibilityLabel(
            L(
                "最近 {0} 次中有 {1} 次可达", min(20, results.count),
                results.prefix(20).filter { $0.outcome == .reachable }.count))
    }
}

struct Settings: View {
    @Environment(Library.self) var library
    @AppStorage("privateLock") private var lock = false
    @AppStorage(InterfaceSounds.preference) private var soundsEnabled = true
    @AppStorage("shore") private var mood = Shore.harbor
    @State private var clearing = false
    @State private var confirmExport = false
    @State private var confirmAuto = false
    @State private var pending = 0
    var body: some View {
        @Bindable var library = library
        Form {
            Section {
                HStack(spacing: 15) {
                    Brand(size: 40)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L("网屿  NetIsle")).font(.title3.bold())
                        Text(L("版本 2.2.0 · 仅本机存储")).font(.footnote).foregroundStyle(Color.faint)
                    }
                }.padding(.vertical, 8)
                LanguagePicker()
                Toggle(
                    isOn: Binding(
                        get: { soundsEnabled },
                        set: { value in
                            soundsEnabled = value
                            if value { InterfaceSounds.shared.play(.route) } else { InterfaceSounds.shared.stop() }
                        })
                ) {
                    Label(L("操作音效"), systemImage: soundsEnabled ? "speaker.wave.1" : "speaker.slash")
                }
                .accessibilityIdentifier("settings.sounds")
                .accessibilityHint(L("切换连接路径、保存设备和固定入口时播放轻声提示。"))
                Button(library.demo ? L("退出演示") : L("体验演示网络")) { library.toggleDemo() }
            }.listRowBackground(Color.slate)
            Section {
                Picker(L("海岛背景"), selection: $mood) {
                    ForEach(Shore.allCases) { shore in Text(shore.title).tag(shore) }
                }.pickerStyle(.segmented).accessibilityIdentifier("mood")
                Image(mood.name(library.now)).resizable().aspectRatio(3.36, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous)).accessibilityHidden(true)
            } header: {
                Text(L("海岛背景"))
            }.listRowBackground(Color.slate)
            Section {
                Button {
                    library.panel = .routes
                } label: {
                    HStack {
                        Label(L("连接路径"), systemImage: "arrow.triangle.branch")
                        Spacer()
                        Text(library.siteLabel)
                    }
                }
                Picker(
                    L("前台自动检测"),
                    selection: Binding(
                        get: { library.interval },
                        set: { n in
                            if n == 0 {
                                library.interval = 0
                            } else {
                                pending = n
                                confirmAuto = true
                            }
                        })
                ) {
                    Text(L("关闭")).tag(0)
                    Text(L("每 30 秒")).tag(30)
                    Text(L("每分钟")).tag(60)
                    Text(L("每 2 分钟")).tag(120)
                }
                Toggle(isOn: Binding(get: { lock }, set: { library.authenticate(changeTo: $0) })) {
                    Label(L("离开时锁定"), systemImage: "lock")
                }.disabled(library.authenticating)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                } label: {
                    Label(L("本地网络权限"), systemImage: "gear")
                }
            } header: {
                Text(L("检测与隐私"))
            } footer: {
                Text(L("检测仅与当前查看的地点中已添加的设备建立 TCP 连接。结果 3 分钟后标为待刷新。离开 App 后停止检测。"))
            }.disabled(library.demo).listRowBackground(Color.slate)
            Section {
                Button {
                    library.importing = true
                } label: {
                    Label(L("导入设备清单"), systemImage: "square.and.arrow.down")
                }
                Button {
                    confirmExport = true
                } label: {
                    Label(L("导出设备清单"), systemImage: "square.and.arrow.up")
                }
                Button(role: .destructive) {
                    clearing = true
                } label: {
                    Label(L("清空检测记录"), systemImage: "trash")
                }
                .disabled(
                    library.samples.isEmpty && library.visits.isEmpty
                        && !library.taskEntries.contains(where: { library.brief($0) != nil }))
            } header: {
                Text(L("数据"))
            } footer: {
                Text(L("每条路径的每个服务最多保留 48 次结果，全库最多 6000 条。导出的清单可在网页端导入，含地址和固定入口，不含历史记录。"))
            }.disabled(library.demo).listRowBackground(Color.slate)
            Section {
                NavigationLink(L("使用帮助")) { Help() }.listRowBackground(Color.slate)
            }
        }.navigationTitle(L("设置")).scrollContentBackground(.hidden).pageSurface()
            .alert(L("清空检测、任务快照和最近记录？"), isPresented: $clearing) {
                Button(L("取消"), role: .cancel) {}
                Button(L("清空"), role: .destructive) { library.eraseHistory() }
            } message: {
                Text(L("设备及其入口会保留。"))
            }
            .alert(L("导出明文清单？"), isPresented: $confirmExport) {
                Button(L("取消"), role: .cancel) {}
                Button(L("继续")) { library.export() }
            } message: {
                Text(L("文件包含你的网络地址，请保存在可信位置。"))
            }
            .alert(L("启用前台自动检测？"), isPresented: $confirmAuto) {
                Button(L("取消"), role: .cancel) {}
                Button(L("启用")) {
                    library.lastAutomatic = Date()
                    library.interval = pending
                }
            } message: {
                Text(L("在前台每 {0} 秒检查当前查看的地点的主入口，包括以后添加的设备。请只在可信网络使用。", pending))
            }
    }
}

struct Help: View {
    var body: some View {
        List {
            Section(L("添加与连接")) {
                Text(L("轻点右上角 +，可按设备类型添加、粘贴管理网址，或选择通过 Bonjour 主动发布的服务。"))
                Text(L("只填写自己管理的设备。保存前检查地址和端口，尤其是从文件导入的清单。"))
                Text(L("轻点首页「地图」比较各地点。常用卡片的箭头打开主入口。服务右侧菜单可固定入口。"))
                Text(L("网页由系统浏览器打开。SSH、RDP、VNC 和 SMB 需要兼容客户端。也可以在入口右侧菜单复制地址或 SSH 命令。"))
                Text(L("访问 SMB 时若没有兼容客户端，请复制地址，再到「文件」的「浏览」页轻点右上方菜单，选择「连接服务器」。"))
            }.listRowBackground(Color.slate)
            Section(L("状态如何判断")) {
                Text(L("示意图每页最多 5 台设备，左右滑动可以翻页。连线用于展示分组，不代表实际物理线路。轻点首页的状态数字可筛选对应设备。"))
                Text(L("轻点「检测」或下拉刷新。可达表示 TCP 建连成功，连接异常可能与端口、权限或网络有关。耗时包括必要的名称解析。"))
                Text(L("点首页路径标签选择所在地点。本地点使用局域网地址，其他地点使用 Tailscale。离开时切回外出模式。网屿不会启动 VPN，使用前请确认系统中的 Tailscale 已连接。"))
            }.listRowBackground(Color.slate)
            Section(L("跨地点与网页端")) {
                Text(L("多地设备建议用独立的 Tailscale IP 或完整 MagicDNS 名称。子网路由需要自行配置，重叠子网应填写独立地址。"))
                Text(L("网址与端口可分别设置。切换路径后只显示该路径的历史。Tailscale 标签表示使用的目标地址，不代表隧道或设备在线。"))
                Text(L("把导出的 JSON 文件交给电脑，通过网页端「导入」核对清单。两个端的当前地点、检测和打开记录各自保留。"))
            }.listRowBackground(Color.slate)
            Section(L("只读任务")) {
                Text(L("可在 HTTPS 服务中填写任务 JSON 路径。设备应在同一个地址和端口提供快照。打开详情后手动读取，旧结果会标成历史。详情见工程使用说明。"))
            }.listRowBackground(Color.slate)
            Section(L("数据与隐私")) {
                Text(L("清单保存在本机，卸载前请先导出。网屿不保存登录凭据。浏览器或第三方客户端可能使用各自的登录记录。"))
                Text(L("演示使用独立的示例数据，不会连接示例设备。"))
            }.listRowBackground(Color.slate)
        }.navigationTitle(L("使用帮助")).navigationBarTitleDisplayMode(.inline).scrollContentBackground(.hidden)
            .pageSurface()
    }
}
