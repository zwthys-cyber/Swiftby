import SwiftUI

extension View {
    func toast(isPresented: Binding<Bool>, type: ToastType = .neutral, message: String) -> some View {
        self.overlay(alignment: .top) {
            if isPresented.wrappedValue {
                ToastView(type: type, message: message)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .padding(.top, 60)
                    .zIndex(100)
                    // The modifier owns dismissal: callers only set true.
                    // Without this, isPresented stays true forever and the
                    // next toast never re-appears.
                    .task(id: message) {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        isPresented.wrappedValue = false
                    }
            }
        }
    }
}

