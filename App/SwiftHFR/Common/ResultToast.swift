import SwiftUI

// Port of HFRswift/Swift/AnswerView.swift (`ToastBanner`, :3445-3460; `presentToast`, :1643-1651) and HFRswift/Swift/MessagesView.swift
// (`PostSuccessToastBanner`, :7524-7545; `showSuccessToast`, :5162-5176) @ 87fe0d1c (#2032), on `hfrToastSurface`
// (`LiquidGlass.swift:74-76`). Differences: under VoiceOver it stays until a tap or « Fermer » (`ConfirmationAutoDismiss`).
/// What a toast says after an action or a send, and whether it is good news.
struct ResultToastState: Equatable, Sendable {
    /// How long it stays (legacy's 1.6 s).
    static let delay: Duration = .milliseconds(1_600)

    let text: String
    let isSuccess: Bool
}

extension ResultToastState {
    /// A sentence of the reader's or a smiley panel's, judged as legacy does (`isError`, `MessagesView.swift:7527-7530`): « erreur » or
    /// « impossible » in it makes it a warning, anything else has the ✓. A failure legacy has no sentence for says so itself
    /// (`isSuccess`).
    init(sentence: String) {
        let lowercased = sentence.lowercased()
        self.init(text: sentence, isSuccess: !lowercased.contains("erreur") && !lowercased.contains("impossible"))
    }
}

/// The app's one toast: legacy's, at the top of the composer, of the reader and of the smiley panels, a glass capsule with its symbol.
struct ResultToast: View {
    let toast: ResultToastState
    /// Hides the toast; reached by a tap and by VoiceOver's « Fermer ».
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: toast.isSuccess ? "checkmark.circle" : "exclamationmark.triangle.fill")
                .foregroundStyle(toast.isSuccess ? Color.primary : Color.orange)
                .accessibilityHidden(true)
            Text(toast.text).foregroundStyle(.primary)
        }
        .font(.headline)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
        .glassShadow(radius: 10)
        .onTapGesture(perform: dismiss)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Fermer", dismiss)
    }
}

extension View {
    /// The toast at the top of the screen while there is one, as legacy moves it in and out.
    func resultToast(_ toast: ResultToastState?, dismiss: @escaping () -> Void) -> some View {
        overlay(alignment: .top) {
            // Animated in here: what is under the toast changes at the same time (a reload, an error row) and must not move with it.
            ZStack {
                if let toast {
                    ResultToast(toast: toast, dismiss: dismiss)
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.9), value: toast)
        }
    }
}
