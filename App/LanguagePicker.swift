import SwiftUI

struct LanguagePicker: View {
    @Environment(Library.self) private var library
    var compact = false
    var body: some View {
        Menu {
            ForEach(NetIsleLanguage.allCases) { option in
                Button {
                    library.chooseLanguage(option)
                } label: {
                    if option == library.language {
                        Label(option.title, systemImage: "checkmark")
                    } else {
                        Text(option.title)
                    }
                }
                .accessibilityIdentifier("language." + option.rawValue)
            }
        } label: {
            if compact {
                HStack(spacing: 6) {
                    Image(systemName: "globe")
                    Text(library.language.resolved() == .english ? "EN" : "中文")
                    Image(systemName: "chevron.down").font(.caption2.bold())
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.15)))
                .frame(minHeight: 44)
                .foregroundStyle(.white)
            } else {
                HStack {
                    Label(L("语言"), systemImage: "globe")
                    Spacer()
                    Text(library.language.title).foregroundStyle(Color.faint)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.faint)
                }
            }
        }
        .accessibilityLabel(L("语言"))
        .accessibilityValue(library.language.title)
        .accessibilityIdentifier("isle.language")
    }
}
