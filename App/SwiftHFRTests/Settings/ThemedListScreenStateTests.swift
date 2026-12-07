import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// The appearance a hosted sheet reads, changed by the test.
@MainActor @Observable
private final class AppearanceBox {
    var value: ThemeAppearance
    init(_ value: ThemeAppearance) { self.value = value }
}

/// How many times SwiftUI made the counted view.
@MainActor
private final class MadeCount {
    var value = 0
}

/// A UIKit view SwiftUI makes once per identity.
private struct CountedView: UIViewRepresentable {
    let count: MadeCount
    func makeUIView(context: Context) -> UIView {
        count.value += 1
        return UIView()
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// A counted view under `themedListScreen()`, in the box's appearance.
private struct CountedSheet: View {
    let box: AppearanceBox
    let count: MadeCount
    var body: some View { CountedView(count: count).themedListScreen().environment(\.themeAppearance, box.value) }
}

/// #1673: `themedListScreen()` (the sheets on a plain stack) changes values only, as `appScreenBackground()` does.
@MainActor
@Suite(.serialized)
struct ThemedListScreenStateTests {
    /// A sheet's screen keeps its state when the theme changes from or to Legacy (a season's packing included); on 5e378ff2
    /// `themedListScreen` gave it a new identity at each change.
    @Test func aListScreenKeepsItsStateAcrossLegacyAndATheme() async throws {
        var themed = ThemeAppearance.standard
        themed.themeVariants = try ThemeFixtures.testTheme().variants
        let box = AppearanceBox(.standard)
        let count = MadeCount()
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 300, height: 700)
        window.rootViewController = UIHostingController(rootView: CountedSheet(box: box, count: count))
        window.isHidden = false
        defer { window.isHidden = true }
        #expect(await until { count.value == 1 })
        for appearance in [themed, .standard, themed] {
            box.value = appearance
            try? await Task.sleep(for: .milliseconds(200))
            window.layoutIfNeeded()
        }
        #expect(count.value == 1, "made \(count.value)")
    }
}
