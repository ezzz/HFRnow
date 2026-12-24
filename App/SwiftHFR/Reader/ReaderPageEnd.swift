import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (`refreshCurrentPagePreservingScroll` :5051-5058 and `AppHaptics.refreshStarted`,
// Common.swift:108-110) @ 87fe0d1c. Legacy refreshes the reader from its bottom button only: no pull (the pull past the end was
// removed by the parity reset, #1904).

/// The reader's one refresh and the end of the page (#820).
@MainActor
enum ReaderRefresh {
    /// The refresh behind the top bar's button and the end-of-page button: one code path.
    ///
    /// Legacy plays a light impact when a refresh starts and another when it completes, loaded or failed
    /// (`AppHaptics.refreshStarted` / `refreshCompleted`, `MessagesView.swift:5051-5053, 5153-5157` @ 87fe0d1c). A refresh the
    /// model refuses (a composer is open) is silent. `atPageEnd`: the page's end is on screen when the button is tapped (#1700).
    static func run(
        model: TopicReaderModel, controller: ReaderWebController?, atPageEnd: Bool = false,
        haptic: @escaping @MainActor () -> Void = { HapticFeedback.live.impact(.light) }
    ) async {
        let refuses = model.suspendsPageInteractions
        if !refuses { haptic() }
        controller?.resume()
        await model.refresh(atPageEnd: atPageEnd)
        if !refuses { haptic() }
    }

    /// Follows the end of the page `controller` shows into `atPageEnd`. Reports of another document than the model's (a late one)
    /// change nothing.
    static func wirePageEnd(of controller: ReaderWebController, model: TopicReaderModel, atPageEnd: Binding<Bool>) {
        controller.events.pageEnd = { [weak model] atEnd, token in
            guard let model, token == model.document?.token else { return }
            // Legacy animates the bar's change (`.animation(.easeOut(duration: 0.22))`, MessagesView.swift:5789 @ 87fe0d1c).
            withAnimation(.easeOut(duration: 0.22)) { atPageEnd.wrappedValue = atEnd }
        }
    }
}
