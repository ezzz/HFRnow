import SwiftUI
import UIKit

/// A clear view behind a screen that sets the screen's container backgrounds (`AppScreenBackground`): they reach the navigation
/// container from there as from the screen, and their structure changes here, never the screen's (#1673).
///
/// Back to the system's fill (#1673, reviews r1 and r2 of #1675): a container background clears the fill of the stack screen's
/// own hosting view (`backgroundColor` nil, LOT-122), and SwiftUI does not give it back when the background goes, so a living
/// screen changed back to Standard showed what is behind it (measured: the whole window, on a stack root, a pushed screen and a
/// root covered during the change). A screen of a window's stack that showed a container background therefore keeps one in
/// Standard: the dynamic `systemBackground`, the fill SwiftUI gives such a screen (measured), so a later flip follows. Set through
/// SwiftUI, it is drawn whenever the screen is, covered ones included, with no UIKit write to time. A collapsed split view is a stack
/// (the iPhone's Catégories, Favoris, Messages: measured, its fill went too). An expanded split view's column and a presented stack
/// (sheet, cover) keep no such background: their fills came back on their own (measured). A screen with no stack,
/// the composer's full-screen cover (`ReaderComposerPresenter.swift:55`), has no container to clear (measured, « cover »).
struct ScreenFillCarrier: View {
    let fill: ThemeAppearance.ScreenFill
    let decorations: String?
    let scheme: ColorScheme
    /// The screen showed a container background (any fill but the system's).
    @State private var showedContainerBackground = false
    /// The screen is in a window's stack: not an expanded split view's column, not a presented stack (`StackPlacementProbe`).
    @State private var inWindowStack = false

    var body: some View {
        backgrounds
            .background { StackPlacementProbe { inWindowStack = $0 } }
            .onChange(of: fill, initial: true) { if fill != .system { showedContainerBackground = true } }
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
            if showedContainerBackground, inWindowStack {
                Color.clear.containerBackground(for: .navigation) { Color(uiColor: .systemBackground) }
            } else {
                // Standard from the start: no container background at all (an empty one clears the stack's fill, LOT-122).
                Color.clear
            }
        }
    }
}

/// Tells where the screen it sits in is: true in a window's stack (a collapsed split view's included: it is one), false in an
/// expanded split view's column, a presented stack, or no stack.
private struct StackPlacementProbe: UIViewRepresentable {
    let report: (Bool) -> Void

    final class Probe: UIView {
        var report: (Bool) -> Void = { _ in }
        /// Whether a placement was reported yet, and which: two flags, not an optional (SwiftLint `discouraged_optional_boolean`).
        private var hasReported = false
        private var reported = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            evaluate()
        }

        /// The navigation controller may not be in the responder chain yet when the view enters the window
        /// (`DockedComposerLeaveGuard`), and a split view collapses or expands with the width: read again on each layout pass.
        override func layoutSubviews() {
            super.layoutSubviews()
            evaluate()
        }

        private func evaluate() {
            guard window != nil else { return }
            let inWindowStack = Self.inWindowStack(from: self)
            guard !hasReported || inWindowStack != reported else { return }
            hasReported = true
            reported = inWindowStack
            // Outside SwiftUI's update of the view that owns the state.
            Task { @MainActor [report] in report(inWindowStack) }
        }

        static func inWindowStack(from view: UIView) -> Bool {
            let stack = sequence(first: view as UIResponder, next: \.next).lazy.compactMap { $0 as? UINavigationController }.first
            guard var top = stack as UIViewController? else { return false }
            while let parent = top.parent {
                // A collapsed split view shows its columns in one stack (measured at a compact width: its fill went too).
                if let split = parent as? UISplitViewController, !split.isCollapsed { return false }
                top = parent
            }
            return top.presentingViewController == nil
        }
    }

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        probe.report = report
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.report = report
    }
}
