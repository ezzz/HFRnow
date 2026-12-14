@testable import SwiftHFR
import SwiftUI
import Testing

// Main actor: the row's statics are, and Xcode 26's Swift refuses calling them from a nonisolated test (#1740).
/// #1495: VoiceOver reads the ⓘ of every Réglages row as expanded or collapsed.
@MainActor
struct SettingsInfoRowAccessibilityTests {
    private typealias Row = SettingsInfoRow<EmptyView, EmptyView>

    @Test func theValueSaysWhetherTheExplanationShows() {
        #expect(Row.accessibilityValue(isExplained: true) == "Développée")
        #expect(Row.accessibilityValue(isExplained: false) == "Réduite")
    }
}
