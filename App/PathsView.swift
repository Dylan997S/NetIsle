import SwiftUI

struct MeshMark: View {
    var size: CGFloat = 18
    var body: some View {
        Canvas { ctx, dim in
            for i in 0..<9 {
                let d = dim.width / 3.7
                let p = CGPoint(x: dim.width / 3 * CGFloat(i % 3), y: dim.height / 3 * CGFloat(i / 3))
                let c = [3, 4, 5, 7].contains(i) ? Color.white : Color.white.opacity(0.28)
                ctx.fill(Path(ellipseIn: CGRect(origin: p, size: CGSize(width: d, height: d))), with: .color(c))
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct RoutePicker: View {
    @Environment(Library.self) var library
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    HStack(spacing: 12) {
                        MeshMark(size: 30).padding(14).background(
                            Color.raised, in: RoundedRectangle(cornerRadius: 18))
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Tailscale").font(.title2.bold())
                            Text(
                                L(
                                    "{0} / {1} 台已配置跨地点地址", library.devices.filter(\.hasTail).count,
                                    library.devices.count)
                            )
                            .font(.footnote).foregroundStyle(Color.faint)
                        }
                    }
                    NavigationLink {
                        RouteComparison()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "rectangle.split.2x1").foregroundStyle(Color.sea)
                            Text(L("本地与外出地址对照")).font(.subheadline.bold())
                            Spacer()
                            let away = NetworkScope(devices: library.devices, site: "")
                            let n = library.devices.filter { away.blocked($0.at("")) != nil }.count
                            if n > 0 {
                                Text(L("{0} 台待配置", n)).font(.footnote).foregroundStyle(Color.apricot)
                            }
                            Image(systemName: "chevron.right").font(.caption.weight(.bold))
                                .foregroundStyle(Color.faint)
                        }.padding(14).panelCard(16)
                    }.accessibilityIdentifier("network.compare").buttonStyle(Tactile())
                    Text(L("查看地点只筛选设备。选定所在网络后，只有该地点优先使用本地地址。"))
                        .font(.subheadline).foregroundStyle(Color.faint).lineSpacing(3)
                    option("", title: L("外出 · 仅用 Tailscale"), icon: "globe.asia.australia.fill")
                    Text(L("我在这个地点")).font(.headline).padding(.top, 4)
                    ForEach(library.groups, id: \.self) { g in
                        option(g, title: g, icon: g.siteIcon)
                    }
                    Text(L("Tailscale 需先在系统中连接。网屿会按所选地址打开服务，检测失败时不会自动换到其他地点。无可用地址的设备将暂停连接。"))
                        .font(.footnote).lineSpacing(4).foregroundStyle(Color.faint)
                    if library.scope.multi && !library.demo {
                        Text(L("重新启动或在后台停留 3 分钟后，回到外出模式。移动到新网络时，请核对上方选择。"))
                            .font(.footnote).foregroundStyle(Color.faint)
                    }
                    if library.demo { Pill(title: L("演示 · 切换仅影响示例"), color: .lilac) }
                }.padding(.horizontal, 20).padding(.vertical, 14)
            }.pageSurface().navigationTitle(L("连接路径")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("完成")) { library.panel = nil } } }
        }.presentationDragIndicator(.visible)
    }
    private func option(_ site: String, title: String, icon: String) -> some View {
        let selected = library.scope.site == site || (library.scope.site == nil && site == library.groups.first)
        let targets = library.devices.map { $0.at(site) }
        let scope = NetworkScope(devices: targets, site: site)
        let usable = targets.filter { scope.blocked($0) == nil }
        let local = usable.filter { !$0.inTail }.count
        let held = targets.count - usable.count
        return Button {
            library.switchSite(site)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title3).foregroundStyle(selected ? Color.sea : .faint).frame(
                    width: 26)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.headline)
                    Text(
                        (local > 0 ? L("本地 {0}  ·  ", local) : "") + "Tailscale \(usable.count-local)"
                            + (held > 0 ? L("  ·  暂停 {0}", held) : "")
                    )
                    .font(.footnote).foregroundStyle(Color.faint)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.title3)
                    .foregroundStyle(selected ? Color.sea : .faint)
            }.padding(16).panelCard(20, tint: selected ? Color.sea.opacity(0.085) : Color.slate)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(
                        selected ? Color.sea.opacity(0.42) : .clear))
        }.buttonStyle(Tactile()).accessibilityIdentifier("site." + (site.isEmpty ? "away" : site))
    }
}

extension String {
    var siteIcon: String {
        if contains("港湾") || localizedCaseInsensitiveContains("harbor") { return "sailboat.fill" }
        if contains("山屋") || localizedCaseInsensitiveContains("cabin") { return "house.and.flag.fill" }
        if contains("家") || localizedCaseInsensitiveContains("home") { return "house.fill" }
        if contains("仓") || localizedCaseInsensitiveContains("warehouse") { return "shippingbox.fill" }
        if contains("室") || contains("公司") || localizedCaseInsensitiveContains("studio")
            || localizedCaseInsensitiveContains("office")
        {
            return "building.2.fill"
        }
        return "mappin.and.ellipse"
    }
}

private struct RouteComparison: View {
    @Environment(Library.self) private var library

    var body: some View {
        let away = NetworkScope(devices: library.devices, site: "")
        let held = library.devices.filter { away.blocked($0.at("")) != nil }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    MeshMark(size: 24)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("{0} / {1} 台有外出路径", library.devices.count - held.count, library.devices.count))
                            .font(.headline)
                        Text(L("按清单预览主入口，不发起连接。可达性以所选路径的检测结果为准。"))
                            .font(.footnote).foregroundStyle(Color.faint).lineSpacing(3)
                    }
                }.padding(.vertical, 4)
                ForEach(library.groups, id: \.self) { site in
                    Label(site, systemImage: site.siteIcon).font(.headline).padding(.top, 4)
                    ForEach(library.devices.filter { $0.group == site }) { d in
                        let local = d.at(site)
                        let remote = d.at("")
                        let problem = away.blocked(remote)
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                Miniature(kind: d.hardware, size: 40)
                                Text(d.name).font(.headline)
                                Spacer()
                                if !library.demo {
                                    Button(L("编辑")) { library.panel = .edit(d) }.font(.subheadline)
                                        .accessibilityLabel(L("编辑{0}的路径", d.name))
                                }
                            }
                            if NetworkScope(devices: library.devices, site: site).blocked(local) == nil {
                                row(L("在场"), path: local.pathLabel, target: local.target, color: .azure)
                            } else {
                                row(L("在场"), path: L("暂停连接"), target: "", color: .apricot)
                            }
                            if let problem {
                                row(L("外出"), path: L("暂停连接"), target: "", color: .apricot)
                                Text(problem).font(.footnote).foregroundStyle(Color.apricot)
                            } else {
                                row(L("外出"), path: remote.pathLabel, target: remote.target, color: .sea)
                            }
                        }.padding(15).panelCard()
                    }
                }
            }.padding(18)
        }.pageSurface().navigationTitle(L("地址对照")).navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ title: String, path: String, target: String, color: Color) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text(title + " · " + path).foregroundStyle(color).fixedSize()
                Spacer()
                Text(target).monospaced().fixedSize()
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title + " · " + path).foregroundStyle(color)
                Text(target).monospaced().textSelection(.enabled)
            }
        }.font(.footnote)
    }
}

struct Atlas: View {
    @Environment(Library.self) var library
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                Button {
                    library.panel = .routes
                } label: {
                    HStack(spacing: 12) {
                        MeshMark(size: 28)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(library.siteLabel).font(.headline)
                            Text(L("切换当前所在网络")).font(.caption).foregroundStyle(Color.faint)
                        }
                        Spacer()
                        Image(systemName: "arrow.left.arrow.right").foregroundStyle(Color.sea)
                    }.padding(18).panelCard()
                }.buttonStyle(Tactile())
                ForEach(library.groups, id: \.self) { name in
                    let devices = library.devices.filter { $0.group == name }
                    let tally = library.tally(devices)
                    VStack(spacing: 7) {
                        HStack {
                            Label(name, systemImage: name.siteIcon).font(.headline)
                            Spacer()
                            Text(L("{0}/{1} 服务可达", tally.ok, tally.total)).font(.subheadline).foregroundStyle(
                                Color.faint)
                        }.padding(.horizontal, 16).padding(.top, 16)
                        Diagram(items: devices).id(name)
                        ForEach(devices) { d in
                            NavigationLink(value: d.id) {
                                HStack {
                                    LightDot(color: library.tint(d))
                                    Text(d.name).font(.subheadline.bold()).lineLimit(1)
                                    Spacer()
                                    Text(library.scope.blocked(d) == nil ? d.pathLabel : L("待配置")).font(.caption)
                                        .foregroundStyle(Color.faint)
                                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(Color.faint)
                                }.frame(minHeight: 36).padding(.horizontal, 15)
                            }.buttonStyle(Tactile())
                        }
                    }.padding(.bottom, 10).panelCard()
                }
                Text(L("图中按地点聚合设备。连线仅指分组关系。")).font(.footnote).foregroundStyle(Color.faint)
            }.padding(16)
        }.pageSurface().navigationTitle(L("网络地图")).navigationBarTitleDisplayMode(.inline)
    }
}

extension Library {
    func tint(_ d: Device) -> Color {
        let summary = tally([d])
        if summary.trouble > 0 { return .apricot }
        return summary.ok > 0 ? .sea : .faint
    }
}
