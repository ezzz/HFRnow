@testable import SwiftHFR
import SwiftUI
import Testing

/// #1495: VoiceOver reads the ⓘ of every Réglages row as expanded or collapsed.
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
