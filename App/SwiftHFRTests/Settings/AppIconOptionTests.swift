import Foundation
@testable import SwiftHFR
import Testing

/// The icon picker is legacy's (`HFRswift/Swift/AppSettingsView.swift:33-86, 411-416` @ 87fe0d1c): eight options, those names, that order.
@MainActor @Suite(.timeLimit(.minutes(5)))
struct AppIconOptionTests {
    @Test func theOptionsAreLegacysEightInLegacysOrderWithLegacysTitles() {
        let rows = AppIconOption.allCases.map { [$0.rawValue, $0.title, $0.alternateIconName ?? "primary"] }
        #expect(rows == [
            ["superblue", "Défaut", "primary"],
            ["classic", "Classique Yellow", "Icon-CLASSIC"],
            ["classic-red", "Classique Red", "Icon-CLASSIC-RED"],
            ["redface", "REDFACE", "Icon-REDFACE"],
            ["redface-blue", "REDFACE Blue", "Icon-REDFACEBLUE"],
            ["beta", "Beta", "Icon-BETA"],
            ["blue", "Blue", "Icon-BLUE"],
            ["white", "White", "Icon-WHITE"]
        ])
    }

    @Test func theDefaultIsLegacysPrimaryIconAndTheOnlyOneWithoutAnAlternateName() {
        #expect(AppIconOption.defaultOption == .superblue)
        #expect(AppIconOption.allCases.filter { $0.alternateIconName == nil } == [.superblue])
    }

    @Test func theBuiltPrimaryIconIsLegacysRedFace3D() {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        #expect(primary?["CFBundleIconName"] as? String == "Icon-RedFace3D")
    }

    @Test func everyAlternateIconNameIsInTheBuiltInfoPlistAndNothingElseIs() {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let built = Set((icons?["CFBundleAlternateIcons"] as? [String: Any])?.keys.map { $0 } ?? [])
        #expect(built == Set(AppIconOption.allCases.compactMap(\.alternateIconName)))
    }
}
