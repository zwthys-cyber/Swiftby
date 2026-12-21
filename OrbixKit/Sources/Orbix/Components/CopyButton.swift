import SwiftUI

struct CopyButton: View {
    let textToCopy: String
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = textToCopy
            AppHaptics.success()

            withAnimation { copied = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                withAnimation { copied = false }
            }
        } label: {
            Image(systemName: copied ? "checkmark.circle.fill" : "doc.on.doc")
                .font(.footnote)
                .foregroundStyle(copied ? Color.green : Color.accentColor)
                .padding(4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(copied
            ? String(localized: "已复制", bundle: .module, comment: "Copied")
            : String(localized: "复制", bundle: .module, comment: "Copy"))
    }
}

#if DEBUG
#Preview {
    CopyButton(textToCopy: "abc123def")
}
#endif
