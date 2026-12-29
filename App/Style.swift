import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB, red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255, opacity: 1)
    }
    static let ink = Color(hex: 0x090F19)
    static let slate = Color(hex: 0x151E2D)
    static let raised = Color(hex: 0x1D293A)
    static let faint = Color(hex: 0x91A4BA)
    static let sea = Color(hex: 0x62EBD4)
    static let azure = Color(hex: 0x72B9FF)
    static let apricot = Color(hex: 0xFFB476)
    static let lilac = Color(hex: 0xB2A6FF)
    static let edge = Color.white.opacity(0.085)
}
extension Outcome {
    var color: Color { self == .reachable ? .sea : .apricot }
}
extension Hardware {
    var color: Color {
        switch self {
        case .nas, .monitor, .hub: .azure
        case .router, .mac, .other: .sea
        case .tower, .laptop, .server: .lilac
        }
    }
}
extension View {
    func panelCard(_ radius: CGFloat = 23, tint: Color = .slate) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(tint))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.edge, lineWidth: 0.8))
    }
    func pageSurface() -> some View {
        background(Color.ink.ignoresSafeArea())
            .toolbarBackground(Color.ink, for: .navigationBar)
    }
    func navIcon(_ label: String) -> some View {
        font(.system(size: 17, weight: .medium))
            .frame(width: 42, height: 42)
            .background(.white.opacity(0.065), in: Circle())
            .overlay(Circle().strokeBorder(Color.edge))
            .contentShape(Circle())
            .accessibilityLabel(label)
    }
    func fixedNumber() -> some View { fontDesign(.rounded).monospacedDigit() }
}

struct ActionStyle: ButtonStyle {
    var secondary = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(secondary ? Color.white : Color.ink)
            .background(secondary ? Color.raised : .sea, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .opacity(enabled ? (configuration.isPressed ? 0.72 : 1) : 0.38)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}
struct Tactile: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.74 : 1)
            .scaleEffect(configuration.isPressed && !reduce ? 0.964 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
// Each card owns its source namespace. The same device can appear on several tabs.
struct DeviceLink<Content: View>: View {
    let id: UUID
    @ViewBuilder let content: () -> Content
    @Namespace private var source
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        if #available(iOS 18.0, *), !reduce {
            NavigationLink {
                DeviceDetail(id: id).navigationTransition(.zoom(sourceID: id, in: source))
            } label: {
                content().matchedTransitionSource(id: id, in: source)
            }
        } else {
            NavigationLink(value: id) { content() }
        }
    }
}

struct Miniature: View {
    let kind: Hardware
    var size: CGFloat
    var body: some View {
        Image(kind.rawValue).resizable().scaledToFit()
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.34), radius: size * 0.075, y: size * 0.064)
            .accessibilityHidden(true)
    }
}

struct LightDot: View {
    let color: Color
    var size: CGFloat = 7
    var body: some View {
        Circle().fill(color).frame(width: size, height: size)
            .shadow(color: color.opacity(0.57), radius: 4)
            .accessibilityHidden(true)
    }
}

struct StateText: View {
    @Environment(Library.self) private var library
    let device: Device
    var detailed = false
    var body: some View {
        let summary = library.tally([device])
        let result = library.status(device)
        let color = library.tint(device)
        HStack(spacing: 6) {
            if library.checking.contains(device.id) {
                ProgressView().controlSize(.mini)
                Text(L("检测中"))
            } else {
                LightDot(color: color)
                Text(
                    summary.filter == "待检测" && library.last(device) != nil && summary.held == 0
                        ? L("待刷新") : summary.title)
                if detailed, summary.trouble == 0, let ms = result?.ms {
                    Text("\(ms) ms").fixedNumber()
                }
            }
        }.font(.caption.weight(.medium)).foregroundStyle(color)
    }
}

struct SectionLabel<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    init(_ title: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.trailing = trailing()
    }
    var body: some View {
        HStack(alignment: .center) {
            Text(title).font(.title3.bold())
            Spacer()
            trailing.font(.subheadline.weight(.medium)).foregroundStyle(Color.faint)
        }
    }
}

struct Pill: View {
    let title: String
    var color: Color = .sea
    var body: some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(color).lineLimit(1)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(color.opacity(0.105), in: Capsule())
    }
}

struct Brand: View {
    var size: CGFloat = 32
    var body: some View {
        HStack(spacing: size * 0.09) {
            ForEach(0..<3, id: \.self) { n in
                Capsule().fill(
                    LinearGradient(
                        colors: [.white, .sea, .azure], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .frame(width: size * 0.185, height: size * [0.48, 0.94, 0.66][n])
                .offset(y: n == 2 ? size * 0.08 : 0)
            }
        }.rotationEffect(.degrees(35)).frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct Matrix: View {
    var color = Color.sea
    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let center = CGPoint(x: w * 0.5, y: h * 0.53)
            let glow = Path(CGRect(origin: .zero, size: size))
            ctx.fill(
                glow,
                with: .radialGradient(
                    Gradient(colors: [color.opacity(0.14), .azure.opacity(0.061), .clear]), center: center,
                    startRadius: 0, endRadius: w * 0.59))
            for direction: CGFloat in [-1, 1] {
                for n in -16...16 {
                    var line = Path()
                    let base = center.y + CGFloat(n) * 24
                    line.move(to: CGPoint(x: 0, y: base + w * 0.25 * direction))
                    line.addLine(to: CGPoint(x: w, y: base - w * 0.25 * direction))
                    ctx.stroke(line, with: .color(.azure.opacity(0.115)), lineWidth: 0.55)
                }
            }
            for i in -12...12 {
                for j in -12...12 where (i + j).isMultiple(of: 2) {
                    let p = CGPoint(x: center.x + CGFloat(i) * 24, y: center.y + CGFloat(j) * 12)
                    let r: CGFloat = (i - j).isMultiple(of: 6) ? 1.24 : 0.55
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                        with: .color(.azure.opacity(0.4)))
                }
            }
        }
        .mask(
            RadialGradient(
                colors: [.black, .black.opacity(0.94), .clear], center: .center, startRadius: 18, endRadius: 256)
        )
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0), .init(color: .black, location: 0.16),
                    .init(color: .black, location: 0.8), .init(color: .clear, location: 1),
                ], startPoint: .top, endPoint: .bottom)
        )
        .allowsHitTesting(false)
    }
}

// A projected, rounded tile sits underneath each model. The material is tinted by the last check.
struct Pedestal: View {
    let color: Color
    var body: some View {
        GeometryReader { proxy in
            let s = proxy.size.width * 0.76
            ZStack {
                RoundedRectangle(cornerRadius: s * 0.22).fill(color.opacity(0.24)).blur(radius: 15).offset(y: 10)
                RoundedRectangle(cornerRadius: s * 0.2).fill(Color.ink).offset(x: 8, y: 8)
                RoundedRectangle(cornerRadius: s * 0.2).stroke(color.opacity(0.65), lineWidth: 1.5).offset(
                    x: 6, y: 6
                )
                .shadow(color: color, radius: 5)
                RoundedRectangle(cornerRadius: s * 0.2).fill(
                    LinearGradient(colors: [.raised, .slate], startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: s * 0.2).fill(color.opacity(0.12))
                RoundedRectangle(cornerRadius: s * 0.2).stroke(
                    LinearGradient(
                        colors: [color.opacity(0.4), color], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1.35)
            }
            .frame(width: s, height: s).rotationEffect(.degrees(45)).scaleEffect(x: 1, y: 0.5)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }.accessibilityHidden(true)
    }
}

struct HardwareStage: View {
    var kind: Hardware
    var color: Color
    let size: CGFloat
    var body: some View {
        ZStack {
            Pedestal(color: color).frame(width: size * 1.24, height: size).offset(y: size * 0.268)
            Miniature(kind: kind, size: size)
                .offset(y: (kind == .mac || kind == .hub) ? 0 : -size * 0.10)
        }.frame(width: size * 1.24, height: size * 1.22)
    }
}

struct Hero: View {
    let items: [Device]
    let preview: Bool
    @Environment(Library.self) private var library

    private var nodes: [Device] {
        let main = items.first(where: { $0.hardware == .router }) ?? items.first(where: \.favorite) ?? items.first
        return [main].compactMap { $0 }
            + Array(items.filter { $0.id != main?.id }.sorted { $0.favorite && !$1.favorite }.prefix(4))
    }
    private func positions(_ n: Int) -> [CGPoint] {
        switch n {
        case 1: [CGPoint(x: 0.5, y: 0.48)]
        case 2: [CGPoint(x: 0.29, y: 0.40), CGPoint(x: 0.72, y: 0.61)]
        case 3: [CGPoint(x: 0.50, y: 0.30), CGPoint(x: 0.19, y: 0.68), CGPoint(x: 0.81, y: 0.68)]
        case 4:
            [
                CGPoint(x: 0.50, y: 0.24), CGPoint(x: 0.16, y: 0.52), CGPoint(x: 0.84, y: 0.52),
                CGPoint(x: 0.50, y: 0.78),
            ]
        default:
            [
                CGPoint(x: 0.5, y: 0.48), CGPoint(x: 0.185, y: 0.275), CGPoint(x: 0.811, y: 0.275),
                CGPoint(x: 0.185, y: 0.73), CGPoint(x: 0.811, y: 0.73),
            ]
        }
    }
    private func tint(_ d: Device) -> Color {
        if preview { return d.hardware.color }
        let summary = library.tally([d])
        if summary.trouble > 0 { return .apricot }
        guard summary.ok > 0 else { return .faint }
        return d.hardware == .router ? .sea : .azure
    }
    var body: some View {
        let devices = nodes
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let ps = positions(devices.count).map { CGPoint(x: $0.x * w, y: $0.y * h) }
            let colors = devices.map(tint)
            ZStack {
                Matrix()
                Group {
                    Canvas { ctx, size in
                        guard let start = ps.first else { return }
                        for i in ps.indices.dropFirst() {
                            let end = ps[i]
                            let col = colors[i]
                            let active = col != Color.apricot && col != Color.faint
                            var line = Path()
                            line.move(to: start)
                            line.addLine(to: end)
                            ctx.drawLayer { glow in
                                glow.addFilter(.blur(radius: 4))
                                glow.stroke(line, with: .color(col.opacity(0.7)), lineWidth: 3)
                            }
                            ctx.stroke(
                                line, with: .color(col.opacity(0.83)),
                                style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: active ? [] : [3, 6]))
                        }
                    }
                }.allowsHitTesting(false)
                ForEach(Array(devices.enumerated()), id: \.element.id) { i, d in
                    let s =
                        min(w / 401, 1.15)
                        * (devices.count == 1 ? 158 : (i == 0 ? (devices.count == 4 ? 84 : 105) : 71))
                    let p = ps[i]
                    let model = HardwareStage(kind: d.hardware, color: colors[i], size: s)
                    if preview {
                        model.position(x: p.x, y: p.y - s * 0.15)
                    } else {
                        NavigationLink(value: d.id) {
                            ZStack {
                                model
                                HStack(spacing: 5) {
                                    LightDot(color: library.tint(d), size: 5.5)
                                    Text(d.name).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                                        .minimumScaleFactor(0.78)
                                }
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(Color.ink.opacity(0.90), in: Capsule())
                                .overlay(Capsule().strokeBorder(colors[i].opacity(0.32), lineWidth: 0.7))
                                .frame(maxWidth: w * 0.275).offset(y: s * 0.61)
                            }
                        }.buttonStyle(Tactile()).accessibilityLabel(
                            L("{0}，{1}", d.name, library.tally([d]).title)
                        )
                        .position(x: p.x, y: p.y - s * 0.17)
                    }
                }
            }
        }
        .frame(height: items.count == 1 ? 237 : 277)

    }
}
