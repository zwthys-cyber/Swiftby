import SwiftUI

enum ToastType {
    case neutral
    case success
    case error

    var color: Color {
        switch self {
        case .neutral: return Color(.secondarySystemBackground)
        case .success: return .green
        case .error: return .red
        }
    }
}

struct ToastView: View {
    let type: ToastType
    let message: String

    @State private var isShowing = false

    private var textColor: Color {
        type == .neutral ? .primary : .white
    }

    var body: some View {
        Text(message)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(textColor)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(
                Capsule()
                    .fill(type.color)
                    .shadow(color: .black.opacity(0.12), radius: 12, x: 0, y: 4)
            )
            .opacity(isShowing ? 1 : 0)
            .scaleEffect(isShowing ? 1 : 0.85)
            .onAppear {
                withAnimation(.easeOut(duration: 0.35)) {
                    isShowing = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                    withAnimation(.easeOut(duration: 0.35)) {
                        isShowing = false
                    }
                }
            }
    }
}

#if DEBUG
#Preview {
    ToastView(type: .success, message: "操作完成")
}
#endif

