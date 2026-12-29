import SwiftUI

enum Shore: String, CaseIterable, Identifiable {
    case harbor, morning, aurora, automatic
    var id: String { rawValue }
    var title: String {
        switch self {
        case .morning: L("晨雾")
        case .harbor: L("暮色")
        case .aurora: L("极光")
        case .automatic: L("随时间")
        }
    }
    func name(_ date: Date) -> String {
        if self != .automatic { return rawValue }
        switch Calendar.current.component(.hour, from: date) {
        case 6..<16: return "morning"
        case 16..<21: return "harbor"
        default: return "aurora"
        }
    }
}
struct Harbor: View {
    @AppStorage("shore") private var mood = Shore.harbor
    @Environment(\.accessibilityReduceMotion) var reduce
    @Environment(\.scenePhase) var phase
    @Environment(Library.self) var library
    var focus = 0.8
    var body: some View {
        GeometryReader { p in
            let drop: CGFloat = p.size.height < 385 ? 78 : 0
            let width = max(p.size.width, (p.size.height - drop) * 3.36)
            let name = mood.name(library.now)
            Image(name).resizable().frame(width: width, height: width / 3.36)
                .overlay {
                    TimelineView(
                        .animation(
                            minimumInterval: 1.0 / 12.0,
                            paused: reduce || phase != .active || name == "morning"
                                || ProcessInfo.processInfo.isLowPowerModeEnabled)
                    ) { time in
                        let strength =
                            (reduce || name == "morning")
                            ? 0 : 0.23 + 0.20 * cos(time.date.timeIntervalSinceReferenceDate * 1.65)
                        RadialGradient(
                            colors: [Color(hex: 0xFFF6BF), Color.apricot.opacity(0.3), .clear], center: .center,
                            startRadius: 1, endRadius: width * 0.035
                        )
                        .frame(width: width * 0.083, height: width * 0.083).opacity(strength).blendMode(.screen)
                        .position(x: width * 0.8, y: width / 3.36 * 0.272)
                    }
                }
                .mask(
                    LinearGradient(
                        stops: [.init(color: .clear, location: 0), .init(color: .white, location: 0.20)],
                        startPoint: .top, endPoint: .bottom)
                )
                .position(x: p.size.width * focus - width * 0.30, y: (p.size.height + drop) * 0.5)
                .background(
                    LinearGradient(
                        colors: [Color(hex: 0x0E172D), Color(hex: 0x25304C)], startPoint: .top, endPoint: .bottom)
                )
                .overlay(
                    LinearGradient(
                        colors: [.ink.opacity(0.63), .ink.opacity(0.22), .clear], startPoint: .leading,
                        endPoint: .trailing)
                )
                .overlay(
                    LinearGradient(
                        stops: [
                            .init(color: .ink.opacity(0.07), location: 0), .init(color: .clear, location: 0.66),
                            .init(color: .ink, location: 1),
                        ], startPoint: .top, endPoint: .bottom))
        }.clipped().accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct Welcome: View {
    @Environment(Library.self) var library
    var body: some View {
        GeometryReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 9) {
                        Brand(size: 30)
                        Text(L("网屿")).font(.title2.bold())
                        if library.language.resolved() == .chinese {
                            Text("NETISLE").tracking(1.7).font(.caption.bold()).foregroundStyle(Color.faint)
                        }
                        Pill(title: "2.2", color: .sea)
                        Spacer()
                        LanguagePicker(compact: true)
                    }.padding(.top, 12)
                    Spacer(minLength: 165)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("每个地点，\n都在手边。")).font(.system(size: 39, weight: .bold)).lineSpacing(2)
                        Text(L("在家直连，外出用 Tailscale。\n随时查看服务状态，回到上次的入口。"))
                            .font(.subheadline).lineSpacing(5).foregroundStyle(Color.faint)
                    }
                    Spacer(minLength: 32)
                    VStack(spacing: 12) {
                        Button {
                            library.panel = .create
                        } label: {
                            Label(L("添加第一台设备"), systemImage: "plus")
                        }
                        .buttonStyle(ActionStyle()).accessibilityIdentifier("first.add")
                        Button {
                            library.importing = true
                        } label: {
                            Label(L("导入设备清单"), systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(ActionStyle(secondary: true)).accessibilityIdentifier("first.import")
                        Button {
                            library.toggleDemo()
                        } label: {
                            HStack(spacing: 5) {
                                Text(L("先体验演示网络"))
                                Image(systemName: "chevron.right").font(.caption.bold())
                            }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                        }.foregroundStyle(Color.sea).accessibilityIdentifier("first.demo")
                    }.padding(.bottom, 16)
                }.padding(.horizontal, 26).frame(minHeight: proxy.size.height)
            }.scrollBounceBehavior(.basedOnSize)
        }.background(alignment: .top) { Harbor(focus: 0.726).frame(height: 430).ignoresSafeArea() }.pageSurface()
    }
}

struct Home: View {
    @Environment(Library.self) var library
    @Environment(\.dynamicTypeSize) var type
    @Environment(\.accessibilityReduceMotion) var reduce
    @State var recents = false
    @State var showMap = false
    private var featured: [Device] {
        let pinned = library.current.filter(\.favorite)
        return pinned.isEmpty ? library.current : pinned
    }
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                heading
                status
                IssueShelf().padding(.horizontal, 18)
                if !library.pins.isEmpty || !library.recent.isEmpty {
                    quick.padding(.top, 13)
                } else if !library.taskEntries.isEmpty {
                    Button {
                        library.panel = .tasks
                    } label: {
                        Label(L("查看任务摘要"), systemImage: "square.stack.3d.up")
                    }
                    .frame(minHeight: 44).padding(.horizontal, 22)
                }
                devices
            }.padding(.bottom, 25)
        }.background(alignment: .top) {
            Harbor(focus: 0.795).frame(height: 333).ignoresSafeArea(edges: .top)
        }
        .refreshable { await library.pullRefresh() }.pageSurface()
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showMap) { Atlas() }
        .onChange(of: library.group) { _, _ in recents = false }
    }
    private var heading: some View {
        HStack(spacing: 8) {
            Button {
                library.panel = .group
            } label: {
                HStack(spacing: 6) {
                    if !type.isAccessibilitySize { Brand(size: 28) }
                    Text(library.group ?? L("我的网络")).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.72)
                    Image(systemName: "chevron.down").font(.caption.bold()).opacity(0.76)
                }.frame(minHeight: 44)
            }.buttonStyle(Tactile()).accessibilityIdentifier("groups")
            Spacer(minLength: 0)
            if library.demo {
                Button {
                    library.toggleDemo()
                } label: {
                    Text(L("演示 ×")).font(.caption.bold()).fixedSize().padding(.horizontal, 9).padding(.vertical, 5)
                        .background(.black.opacity(0.34), in: Capsule()).frame(minHeight: 44)
                }.buttonStyle(Tactile()).accessibilityLabel(L("退出演示")).accessibilityIdentifier("demo.exit")
            }
            Button {
                if library.checking.isEmpty { library.refresh(library.current) } else { library.stop() }
            } label: {
                Image(systemName: library.checking.isEmpty ? "arrow.clockwise" : "stop.fill")
                    .navIcon(library.checking.isEmpty ? L("检测全部入口") : L("停止检测"))
                    .background(.ultraThinMaterial, in: Circle())
            }.buttonStyle(Tactile()).accessibilityIdentifier("check.all")
            Button {
                library.panel = .create
            } label: {
                Image(systemName: "plus").navIcon(L("添加设备")).background(.ultraThinMaterial, in: Circle())
            }.buttonStyle(Tactile()).accessibilityIdentifier("home.add")
        }.padding(.horizontal, 19).padding(.top, 6)
    }
    private var status: some View {
        let summary = library.tally(library.current)
        let places = Set(library.current.map(\.group)).count
        let untested = summary.ok + summary.trouble == 0
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                library.showDevices(untested ? "待检测" : "可达")
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .lastTextBaseline, spacing: 7) {
                        Text("\(untested ? summary.total : summary.ok)").font(
                            .system(size: 50, weight: .semibold, design: .rounded)
                        ).contentTransition(.numericText())
                        if !untested {
                            Text("/ \(summary.total)").font(.system(size: 25, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                        Text(
                            untested
                                ? (summary.total == 1 && library.language.resolved() == .english
                                    ? L("个服务 · 未检测") : L("个服务 · 状态未知")) : L("服务可达")
                        ).font(.subheadline.weight(.medium))
                    }.lineLimit(1).minimumScaleFactor(0.66)
                    Text(siteSummary(places, library.current.count))
                        .font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.82))
                }.shadow(color: .black.opacity(0.4), radius: 5, y: 1)
            }.buttonStyle(Tactile()).accessibilityIdentifier(untested ? "health.未知" : "health.可达")
            HStack {
                Button {
                    library.panel = .routes
                } label: {
                    HStack(spacing: 7) {
                        MeshMark(size: 17)
                        Text(library.siteLabel).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption2.bold()).opacity(0.7)
                    }.padding(.horizontal, 13).padding(.vertical, 8).background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.7)).frame(minHeight: 44)
                }.buttonStyle(Tactile()).accessibilityIdentifier("network.path")
                Spacer()
                Button {
                    showMap = true
                } label: {
                    Label(L("地图"), systemImage: "map").font(.caption.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 8).background(
                            .ultraThinMaterial, in: Capsule()
                        ).frame(minHeight: 44)
                }.buttonStyle(Tactile()).accessibilityIdentifier("network.map")
            }.padding(.top, 6)
        }.padding(.horizontal, 23).padding(.top, 21).padding(.bottom, 13)
    }
    private var quick: some View {
        let useRecents = (recents && !library.recent.isEmpty) || library.pins.isEmpty
        let rows = useRecents ? library.recent : library.pins
        return VStack(alignment: .leading, spacing: 9) {
            SectionLabel(useRecents ? L("最近打开") : L("快捷入口")) {
                HStack(spacing: 14) {
                    if !library.taskEntries.isEmpty {
                        Button {
                            library.panel = .tasks
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "square.stack.3d.up")
                                Text(L("任务"))
                            }.frame(minHeight: 44)
                        }.buttonStyle(Tactile()).accessibilityIdentifier("quick.tasks")
                    }
                    if !library.recent.isEmpty && !library.pins.isEmpty {
                        Button {
                            withAnimation(reduce ? nil : .easeInOut(duration: 0.24)) { recents.toggle() }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: useRecents ? "pin" : "clock.arrow.circlepath")
                                Text(useRecents ? L("已固定") : L("最近打开"))
                            }.frame(minHeight: 44)
                        }.buttonStyle(Tactile()).accessibilityIdentifier("swap.quick")
                    }
                }.dynamicTypeSize(...DynamicTypeSize.xLarge)
            }.padding(.horizontal, 22)
            if type.isAccessibilitySize {
                ForEach(rows) { e in QuickTile(entry: e, wide: true).padding(.horizontal, 18) }
            } else {
                GeometryReader { proxy in
                    let w = (proxy.size.width - 36) / 4
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 0) { ForEach(rows) { e in QuickTile(entry: e).frame(width: w) } }.padding(
                            .horizontal, 18)
                    }
                }.frame(height: 96).id(useRecents)
            }
        }
    }
    private var devices: some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionLabel(library.current.contains(where: \.favorite) ? L("常用设备") : L("我的设备")) {
                Button {
                    library.showDevices()
                } label: {
                    HStack(spacing: 5) {
                        Text(L("全部 {0}", library.current.count))
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }.frame(minHeight: 44)
                }.buttonStyle(Tactile())
            }.padding(.horizontal, 22)
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: 12),
                    count: type.isAccessibilitySize || featured.count == 1 ? 1 : 2), spacing: 12
            ) {
                ForEach(featured) { d in FavoriteCard(item: d) }
            }.padding(.horizontal, 18)
            if let s = library.entries(library.current).compactMap({ library.last($0.device, $0.service) }).max(
                by: { $0.date < $1.date })
            {
                HStack {
                    Image(systemName: "clock")
                    Text(library.demo ? L("演示记录") : L("最近检测"))
                    Text(s.date, style: .time)
                }
                .font(.caption).foregroundStyle(Color.faint).frame(maxWidth: .infinity).padding(.top, 14)
            }
        }.padding(.top, 11)
    }
}

extension Library {
    func pullRefresh() async {
        refresh(current)
        while !checking.isEmpty && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(140)) }
    }
}

struct QuickTile: View {
    @Environment(Library.self) var library
    let entry: Entry
    var wide = false
    var body: some View {
        let e = entry
        let color: Color =
            switch e.service.kind {
            case .https, .http: e.device.hardware == .server ? .apricot : .azure
            case .smb, .ssh: .sea
            case .rdp, .vnc: .lilac
            }
        let icon =
            e.service.kind.isWeb
            ? (e.device.hardware == .server ? "cube" : "square.grid.2x2") : e.service.kind.symbol
        Button {
            library.open(e.device, e.service)
        } label: {
            let layout = wide ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 7))
            layout {
                Image(systemName: icon).font(.system(size: 21, weight: .medium)).foregroundStyle(color)
                    .frame(width: 49, height: 49).background(
                        LinearGradient(
                            colors: [color.opacity(0.20), color.opacity(0.07)], startPoint: .topLeading,
                            endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 16)
                    )
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(color.opacity(0.19), lineWidth: 0.75))
                VStack(alignment: wide ? .leading : .center, spacing: 2) {
                    Text(
                        !wide && library.language.resolved() == .english && e.service.title.isEmpty
                            ? e.service.kind.rawValue.uppercased() : e.service.label
                    ).font(.subheadline.weight(.medium)).lineLimit(wide ? 2 : 1)
                        .minimumScaleFactor(0.72)
                    Text(e.device.name).font(.caption2).foregroundStyle(Color.faint).lineLimit(1)
                        .minimumScaleFactor(0.76)
                }
            }
        }.buttonStyle(Tactile()).accessibilityIdentifier("quick." + e.device.name + "." + e.service.kind.rawValue)
            .contextMenu {
                Button {
                    library.pin(e)
                } label: {
                    Label(e.service.pinned == true ? L("取消固定") : L("固定入口"), systemImage: "pin")
                }
                Button {
                    library.copy(e.device.resolved(e.service).copyTarget(e.device.address))
                } label: {
                    Label(L("复制入口"), systemImage: "doc.on.doc")
                }
            }
    }
}

struct IssueShelf: View {
    @Environment(Library.self) var library
    @Environment(\.dynamicTypeSize) var type
    var body: some View {
        let summary = library.tally(library.current)
        let alerts = library.alerts
        VStack(spacing: 8) {
            if let e = alerts.first, let sample = library.status(e.device, e.service) {
                let alternative = library.alternative(e)
                let layout =
                    type.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 9)) : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    DeviceLink(id: e.device.id) {
                        HStack(spacing: 11) {
                            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 18))
                                .foregroundStyle(Color.apricot)
                                .frame(width: 36, height: 36).background(Color.apricot.opacity(0.12), in: Circle())
                            VStack(alignment: .leading, spacing: 4) {
                                if library.language.resolved() == .english {
                                    Text(e.device.name).font(.subheadline.bold()).lineLimit(2)
                                    Text(
                                        "\(e.service.kind.rawValue.uppercased()) \(sample.outcome == .dns ? sample.outcome.title : sample.outcome.title.lowercased()) · \(e.device.pathLabel)"
                                    )
                                    .font(.caption).foregroundStyle(Color.faint).lineLimit(2).minimumScaleFactor(
                                        0.83)
                                    if let alternative {
                                        Label(L("{0} 仍可达", alternative.label), systemImage: "checkmark.circle")
                                            .font(.caption.weight(.medium)).foregroundStyle(Color.sea).lineLimit(2)
                                    }
                                } else {
                                    Text(
                                        "\(e.device.name) · \(e.service.kind.rawValue.uppercased()) \(sample.outcome.title)"
                                    )
                                    .font(.subheadline.bold()).lineLimit(2).minimumScaleFactor(0.8)
                                    Text(
                                        e.device.pathLabel
                                            + (alternative.map { L(" · {0} 仍可达", $0.label) } ?? L(" · 查看详情"))
                                    )
                                    .font(.caption).foregroundStyle(Color.faint).lineLimit(2)
                                }
                            }
                            Spacer(minLength: 0)
                        }.frame(minHeight: 44)
                    }.buttonStyle(Tactile()).accessibilityIdentifier("incident.first")
                    if let s = alternative {
                        Button {
                            library.open(e.device, s)
                        } label: {
                            HStack(spacing: 4) {
                                Text(L("打开 ") + s.label).lineLimit(1)
                                Image(systemName: "arrow.up.right").font(.caption.bold())
                            }
                            .font(.subheadline.bold()).foregroundStyle(Color.apricot)
                            .padding(.vertical, 9).padding(.horizontal, 11).background(
                                Color.apricot.opacity(0.12), in: Capsule()
                            )
                            .frame(minHeight: 44)
                        }.buttonStyle(Tactile()).accessibilityIdentifier("incident.alternative")
                    }
                }.padding(.horizontal, 13).padding(.vertical, 12)
                    .panelCard(20, tint: Color(hex: 0x241F21))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(
                            Color.apricot.opacity(0.16)))
                if alerts.count > 1 {
                    Button(L("查看全部 {0} 个异常入口", alerts.count)) { library.showDevices("异常") }
                        .frame(minHeight: 44).font(.subheadline).accessibilityIdentifier("health.异常")
                }
            }
            if summary.held + summary.waiting > 0 {
                Button {
                    library.showDevices("待检测")
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "clock.badge.questionmark")
                        Text(
                            [
                                summary.held > 0 ? L("{0} 个入口缺少路径", summary.held) : "",
                                summary.waiting > 0 ? L("{0} 个入口待检测", summary.waiting) : "",
                            ].filter { !$0.isEmpty }.joined(separator: " · ")
                        )
                        .font(.subheadline).lineLimit(2)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }.foregroundStyle(Color.faint).padding(.horizontal, 16).frame(minHeight: 50).panelCard(17)
                }.buttonStyle(Tactile()).accessibilityIdentifier("health.待检测")
            }
        }
    }
}

struct FavoriteCard: View {
    @Environment(Library.self) var library
    let item: Device
    var body: some View {
        let route = item.inTail
        let d = item
        ZStack(alignment: .topTrailing) {
            DeviceLink(id: d.id) {
                VStack(alignment: .leading, spacing: 0) {
                    StateText(device: d, detailed: true).lineLimit(1).minimumScaleFactor(0.75)
                        .padding(.trailing, 23).padding(.top, 15)
                    Miniature(kind: d.hardware, size: 86).frame(maxWidth: .infinity).padding(.vertical, 1)
                    Text(d.name).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                    HStack(spacing: 5) {
                        if route { MeshMark(size: 13) } else { Image(systemName: "wifi").font(.caption2) }
                        Text(d.group).lineLimit(1)
                        Text("·")
                        Text(d.pathLabel).lineLimit(1).minimumScaleFactor(0.65)
                    }.font(.caption).foregroundStyle(Color.faint).padding(.top, 4)
                }.padding(.horizontal, 14).padding(.bottom, 15)
                    .background(
                        RadialGradient(
                            colors: [d.hardware.color.opacity(0.18), .clear], center: .center, startRadius: 3,
                            endRadius: 115)
                    )
                    .panelCard(23)
            }.buttonStyle(Tactile()).accessibilityIdentifier("card." + d.name)
            Button {
                library.open(d)
            } label: {
                Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .semibold)).frame(
                    width: 29, height: 29
                )
                .background(.white.opacity(0.085), in: Circle()).frame(width: 44, height: 44)
            }.buttonStyle(Tactile()).padding(2).accessibilityLabel(L("打开{0}的{1}", d.name, d.primary.label))
        }.contextMenu { DeviceMenu(item: d) }
    }
}

struct DeviceMenu: View {
    @Environment(Library.self) var library
    let item: Device
    var body: some View {
        ForEach(item.services) { service in
            Button {
                library.open(item, service)
            } label: {
                Label(service.label, systemImage: service.kind.symbol)
            }
        }
        Divider()
        Button {
            library.copy(item.address)
        } label: {
            Label(L("复制地址"), systemImage: "doc.on.doc")
        }
        if !library.demo {
            Button {
                library.toggleFavorite(item)
            } label: {
                Label(item.favorite ? L("移出常用") : L("加入常用"), systemImage: item.favorite ? "star.slash" : "star")
            }
            Button {
                library.panel = .edit(item)
            } label: {
                Label(L("编辑设备"), systemImage: "pencil")
            }
        }
    }
}

struct GroupPicker: View {
    @Environment(Library.self) var library
    var body: some View {
        NavigationStack {
            List {
                Button {
                    library.changeGroup(nil)
                } label: {
                    row(nil)
                }
                ForEach(library.groups, id: \.self) { g in
                    Button {
                        library.changeGroup(g)
                    } label: {
                        row(g)
                    }
                }
            }.navigationTitle(L("查看地点")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("取消")) { library.panel = nil } } }
                .scrollContentBackground(.hidden).pageSurface()
        }.presentationDetents([.medium, .large])
    }
    func row(_ group: String?) -> some View {
        HStack {
            Image(systemName: group == nil ? "square.stack.3d.up" : "folder").foregroundStyle(Color.sea)
            Text(group ?? L("全部地点")).foregroundStyle(.white)
            Spacer()
            Text("\(library.devices.filter { group == nil || $0.group == group }.count)").foregroundStyle(
                Color.faint)
            if library.group == group { Image(systemName: "checkmark").foregroundStyle(Color.sea) }
        }.padding(.vertical, 5)
    }
}

struct Diagram: View {
    let items: [Device]
    @State private var page: Int? = 0
    var body: some View {
        let pages = Device.diagrams(items)
        if pages.count < 2 {
            Hero(items: items, preview: false)
        } else {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(pages.indices, id: \.self) { i in
                            Hero(items: pages[i], preview: false)
                                .containerRelativeFrame(.horizontal).id(i)
                        }
                    }.scrollTargetLayout()
                }.frame(height: 277)
                    .scrollTargetBehavior(.paging).scrollPosition(id: $page)
                HStack(spacing: 5) {
                    if let page, pages.indices.contains(page), let name = pages[page].first?.group {
                        Text(name).font(.caption2.weight(.medium)).lineLimit(1).foregroundStyle(Color.faint)
                            .padding(.trailing, 2)
                    }
                    if pages.count <= 8 {
                        ForEach(pages.indices, id: \.self) { i in
                            Capsule().fill(i == page ? Color.sea : Color.faint.opacity(0.35)).frame(
                                width: i == page ? 17 : 5, height: 5)
                        }
                    } else {
                        Text("\((page ?? 0)+1) / \(pages.count)").font(.caption2.weight(.semibold)).foregroundStyle(
                            Color.faint)
                    }
                }.accessibilityElement(children: .ignore).accessibilityLabel(
                    L("示意图第 {0} 页，共 {1} 页", (page ?? 0) + 1, pages.count)
                )
                .padding(.top, -13).padding(.bottom, 12)
            }.onChange(of: pages.count) { _, _ in page = 0 }
        }
    }
}
