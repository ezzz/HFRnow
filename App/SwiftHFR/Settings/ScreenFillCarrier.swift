import SwiftUI
import UIKit

/// A clear view behind a screen that sets the screen's container backgrounds (`AppScreenBackground`): they reach the navigation
/// container from there as from the screen, and their structure changes here, never the screen's (#1673).
struct ScreenFillCarrier: View {
    let fill: ThemeAppearance.ScreenFill
    let decorations: String?
    let scheme: ColorScheme

    var body: some View {
        backgrounds.background { ScreenFillRestorer(isSystem: fill == .system) }
    }

    @ViewBuilder private var backgrounds: some View {
        switch fill {
        case let .theme(light, dark):
            let fill = Color(uiColor: ThemeAppearance.dynamic(light: light, dark: dark))
            // A theme's art sits on its background, behind the content (LOT-166: Noël abusé); each column draws its own.
            Color.clear
                .containerBackground(for: .navigation) { ThemeScreenBackdrop(fill: fill, decorations: decorations) }
                .containerBackground(for: .navigationSplitView) { ThemeScreenBackdrop(fill: fill, decorations: decorations) }
        case let .softLight(light, dark):
            // Doux (#1213): one dynamic colour in both appearances, like a theme's, so a flip changes a value, not the structure. This
            // also hides the list and split-view backgrounds in dark, where « Blanc » leaves them to the system (the iPad sidebar
            // keeps no material of its own, as under any theme: device check on #893).
            // The dark side the style leaves to the system is the system's own background, resolved with the trait collection the
            // fill is drawn in (a sheet's or a popover's elevated level keeps its lighter black).
            let fill = Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark ? (dark?.uiColor ?? UIColor.systemBackground.resolvedColor(with: traits)) : light.uiColor
            })
            Color.clear
                .containerBackground(for: .navigation) { fill }
                .containerBackground(for: .navigationSplitView) { fill }
        case let .darkOnly(color):
            let fill = Color(uiColor: color.uiColor)
            let dark = scheme == .dark
            Color.clear
                .containerBackground(for: .navigation) { if dark { fill } else { Rectangle().fill(.background) } }
                // A column of a split view (iPad sidebar, content, detail) has its own container, set the same way.
                .containerBackground(for: .navigationSplitView) { if dark { fill } }
        case .system:
            Color.clear
        }
    }
}

/// Gives the screen's own hosting view its fill back when the screen goes back to the system's (#1673, review r1 of #1675). A
/// container background clears the fill of the screen's hosting view (`backgroundColor` nil, LOT-122); a screen that outlives the
/// change back to Standard keeps it cleared, so a stack showed what is behind it (measured: the whole window, on a stack root and
/// on a pushed screen; a split column and a sheet were fine). The fill restored is the one the screen had when first seen, or,
/// when its container background had already cleared it, the one SwiftUI gives a stack's screen (`stackFill`).
private struct ScreenFillRestorer: UIViewRepresentable {
    let isSystem: Bool

    final class Anchor: UIView {
        var isSystem = true {
            didSet { if isSystem, !oldValue { scheduleRestore() } }
        }
        /// The screen's fill when first seen; `.none` until then.
        private var systemFill: UIColor??

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, systemFill == nil else { return }
            systemFill = .some(screen?.view.backgroundColor)
        }

        /// The screen's view, that of the enclosing stack's controller that holds this anchor (a stack's screen is a hosting view
        /// whose next responder is not its controller, measured, so the controller is found from the stack).
        private var screen: (view: UIView, stack: UINavigationController)? {
            var responder = next
            while let current = responder, !(current is UINavigationController) { responder = current.next }
            guard let stack = responder as? UINavigationController,
                  let view = stack.viewControllers.lazy.compactMap(\.viewIfLoaded).first(where: { isDescendant(of: $0) })
            else { return nil }
            return (view, stack)
        }

        /// After SwiftUI's own update, which clears the fill with the container background gone.
        private func scheduleRestore() {
            Task { @MainActor [weak self] in self?.restore() }
        }

        private func restore() {
            guard isSystem, let screen, screen.view.backgroundColor == nil else { return }
            let seen = systemFill.flatMap(\.self)
            guard let fill = seen ?? Self.stackFill(of: screen.stack) else { return }
            screen.view.backgroundColor = fill
        }

        /// The fill SwiftUI gives a screen of a stack, for a screen first seen with its container background already applied
        /// (measured: `systemBackground` in a window's stack; nil in a sheet's, over the sheet's own glass). Nil, so untouched,
        /// in a split view's column, which keeps its fill through the change (measured), and in a sheet.
        static func stackFill(of stack: UINavigationController) -> UIColor? {
            var top: UIViewController = stack
            while let parent = top.parent {
                if parent is UISplitViewController { return nil }
                top = parent
            }
            return top.presentingViewController == nil ? .systemBackground : nil
        }
    }

    func makeUIView(context: Context) -> Anchor {
        let anchor = Anchor()
        anchor.isUserInteractionEnabled = false
        anchor.isSystem = isSystem
        return anchor
    }

    func updateUIView(_ anchor: Anchor, context: Context) {
        anchor.isSystem = isSystem
    }
}
