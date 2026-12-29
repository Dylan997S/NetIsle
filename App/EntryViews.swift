import SwiftUI

struct PathCard: View {
    @Environment(Library.self) var library
    let d: Device
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !d.vpn.isEmpty {
                Picker(
                    L("使用地址"), selection: Binding(get: { d.useVPN }, set: { library.select(d, alternative: $0) })
                ) {
                    Text(d.ipTitle).tag(false)
                    Text(d.alternateRole == .backup ? L("备用 / VPN") : d.alternateRole.label).tag(true)
                }.pickerStyle(.segmented).accessibilityIdentifier("path.segment")
            }
            HStack(spacing: 9) {
                Button {
                    library.panel = .routes
                } label: {
                    HStack(spacing: 10) {
                        if d.inTail {
                            MeshMark(size: 23)
                        } else {
                            Image(systemName: "wifi").foregroundStyle(Color.sea)
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 4) {
                                Text(d.pathLabel).font(.caption)
                                Image(systemName: "chevron.down").font(.caption2)
                            }.foregroundStyle(Color.faint)
                            Text(d.address).lineLimit(2).font(.system(.subheadline, design: .monospaced))
                                .multilineTextAlignment(.leading)
                        }
                    }
                }.buttonStyle(Tactile()).accessibilityIdentifier("detail.route")
                Spacer(minLength: 0)
                Button {
                    library.copy(d.address)
                } label: {
                    Image(systemName: "doc.on.doc").navIcon(L("复制设备地址"))
                }
            }.padding(.horizontal, 3)
            if let why = library.scope.blocked(d) {
                Text(why).font(.footnote).foregroundStyle(Color.apricot)
                Button(L("选择所在网络")) { library.panel = .routes }.frame(minHeight: 38)
            }
        }.padding(12).panelCard(19)
    }
}

struct EntryRow: View {
    @Environment(Library.self) var library
    let entry: Entry
    @Binding var displayed: UUID?
    @Environment(\.dynamicTypeSize) var size
    var body: some View {
        let d = entry.device
        let s = entry.service
        let result = library.status(d, s)
        let color = result?.outcome.color ?? Color.faint
        HStack(spacing: 6) {
            Button {
                library.open(d, s)
            } label: {
                HStack(spacing: 11) {
                    if !size.isAccessibilitySize {
                        Image(systemName: s.kind.symbol).font(.title3).foregroundStyle(color).frame(
                            width: 40, height: 40
                        )
                        .background(color.opacity(0.09), in: RoundedRectangle(cornerRadius: 13))
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(s.label).font(.headline).lineLimit(2)
                            if s.id == d.primary.id {
                                Text(L("主")).font(.caption2.bold()).foregroundStyle(Color.sea)
                            }
                            if s.pinned == true {
                                Image(systemName: "pin.fill").font(.caption2).foregroundStyle(Color.faint)
                                    .accessibilityLabel(L("已固定"))
                            }
                        }
                        Text(d.resolved(s).subtitle).font(.caption).foregroundStyle(Color.faint).lineLimit(2)
                        if library.checking.contains(d.id) {
                            Text(L("正在检测")).font(.caption).foregroundStyle(Color.sea)
                        } else {
                            HStack(spacing: 5) {
                                LightDot(color: color, size: 5)
                                Text(
                                    result?.ms.map { L("可达 · {0} ms", $0) } ?? result?.outcome.title
                                        ?? (library.last(d, s) == nil ? L("未检测") : L("待刷新")))
                                if let last = library.last(d, s) {
                                    Text(last.date, format: .dateTime.hour().minute().second()).foregroundStyle(
                                        Color.faint)
                                }
                            }.font(.caption.weight(.medium)).foregroundStyle(color)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right").font(.subheadline.bold()).foregroundStyle(Color.faint)
                }.padding(.vertical, 13).multilineTextAlignment(.leading)
            }.buttonStyle(Tactile()).accessibilityIdentifier("service." + s.kind.rawValue)
            Menu {
                Button {
                    library.pin(entry)
                } label: {
                    Label(
                        s.pinned == true ? L("取消固定") : L("固定到首页"),
                        systemImage: s.pinned == true ? "pin.slash" : "pin")
                }
                Button {
                    library.refresh([d], only: s)
                } label: {
                    Label(L("检测此入口"), systemImage: "waveform.path.ecg")
                }.disabled(!library.checking.isEmpty)
                Button {
                    displayed = s.id
                } label: {
                    Label(L("在下方查看历史"), systemImage: "clock")
                }
                Button {
                    library.copy(d.resolved(s).copyTarget(d.address))
                } label: {
                    Label(s.kind == .ssh ? L("复制 SSH 命令") : L("复制连接地址"), systemImage: "doc.on.doc")
                }
                if !library.demo && s.id != d.primary.id {
                    Button {
                        var next = d
                        next.services.removeAll { $0.id == s.id }
                        next.services.insert(s, at: 0)
                        do {
                            try library.save(next)
                            InterfaceSounds.shared.play(.saved)
                            library.message(L("已更换主入口"))
                        } catch { library.notice = Notice(error.localizedDescription) }
                    } label: {
                        Label(L("设为主入口"), systemImage: "star")
                    }
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 46).contentShape(Rectangle())
                    .foregroundStyle(Color.faint)
            }.accessibilityLabel(L("{0}更多操作", s.label))
        }.padding(.leading, 13).padding(.trailing, 3)
    }
}
