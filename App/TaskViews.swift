import SwiftUI

struct BriefCard: View {
    let entry: Entry
    var showDevice = false
    @Environment(Library.self) private var library
    var body: some View {
        let brief = library.brief(entry)
        let fresh = library.demo || brief?.fresh(library.now) == true
        let tone: Color = !fresh ? .faint : brief?.state == .failed ? .apricot : .sea
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Image(systemName: "square.stack.3d.up.fill").foregroundStyle(entry.device.hardware.color)
                Text(brief?.title ?? L("只读任务")).font(.headline)
                Spacer(minLength: 0)
                if let brief {
                    Text(fresh ? brief.state.label : L("历史快照")).font(.caption.bold()).foregroundStyle(tone)
                }
            }
            if let brief, let number = brief.percent {
                HStack(spacing: 13) {
                    ProgressView(value: Double(number), total: 100).tint(tone)
                    Text("\(number)%").font(.subheadline.bold()).fixedNumber().foregroundStyle(tone)
                }
            }
            if showDevice {
                Text(entry.device.group + " · " + entry.device.name + " · " + entry.service.label).font(
                    .subheadline)
            }
            if let brief {
                HStack(spacing: 6) {
                    Text(library.demo ? L("演示采样") : L("采样"))
                    Text(
                        brief.updatedAt,
                        format: .dateTime.month(.twoDigits).day(.twoDigits).hour().minute().second())
                    if !fresh { Text("· " + brief.state.label) }
                }.font(.caption).foregroundStyle(Color.faint)
            } else {
                Text(L("等待手动读取 · {0}", entry.device.pathLabel)).font(.caption).foregroundStyle(Color.faint)
            }
            HStack(spacing: 17) {
                Button {
                    library.requestBrief(entry)
                } label: {
                    Label(library.reading == entry ? L("读取中") : L("读取摘要"), systemImage: "arrow.clockwise")
                }.disabled(library.reading != nil || library.demo)
                Spacer(minLength: 0)
                Button {
                    library.open(entry.device, entry.service)
                } label: {
                    HStack {
                        Text(L("打开 ") + entry.service.label)
                        Image(systemName: "arrow.up.right")
                    }
                }
            }.font(.subheadline.weight(.medium)).frame(minHeight: 36)
        }.padding(16).panelCard(20)
    }
}
struct TaskList: View {
    @Environment(Library.self) var library
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    ForEach(library.taskEntries) { e in BriefCard(entry: e, showDevice: true) }
                    Text(L("摘要来自选定 HTTPS 入口。只在手动读取时更新，不会执行、暂停或重启任务。超过三分钟会显示为历史快照。"))
                        .font(.footnote).foregroundStyle(Color.faint).lineSpacing(4)
                }.padding(19)
            }.pageSurface().navigationTitle(L("任务摘要")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("完成")) { library.panel = nil } } }
        }.presentationDetents([.large]).presentationDragIndicator(.visible)
    }
}
