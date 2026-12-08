@testable import SwiftHFR
import SwiftUI
import Testing

/// #1495: VoiceOver reads the ⓘ of every Réglages row as expanded or collapsed.
// Main actor: the row's statics are, and Xcode 26's Swift refuses calling them from a nonisolated test (#1740).
@MainActor
struct SettingsInfoRowAccessibilityTests {
    private typealias Row = SettingsInfoRow<EmptyView, EmptyView>

    @Test func theValueSaysWhetherTheExplanationShows() {
        #expect(Row.accessibilityValue(isExplained: true) == "Développée")
        #expect(Row.accessibilityValue(isExplained: false) == "Réduite")
    }

    @Test func eachExperimentalInfoButtonNamesItsOption() {
        let labels = ExperimentalFeature.allCases.map { ExperimentalFeatureRow.infoLabel(for: $0) }
        #expect(Set(labels).count == labels.count)
        #expect(ExperimentalFeatureRow.infoLabel(for: .mpDarkTopic) == "À propos de « MP multiples → dark topic »")
    }
}
