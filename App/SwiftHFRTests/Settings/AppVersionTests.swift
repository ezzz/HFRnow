@testable import SwiftHFR
import Testing

/// Réglages › À propos › Version, as legacy's `appVersion` (`AppSettingsView.swift:180-184` @ 87fe0d1c).
struct AppVersionTests {
    @Test func versionShowsShortVersionAndBuild() {
        let version = AppVersion(info: ["CFBundleShortVersionString": "1.0", "CFBundleVersion": "42"])
        #expect(version.display == "1.0 (42)")
    }

    @Test func aMissingOrNonTextKeyShowsAQuestionMark() {
        #expect(AppVersion(info: nil).display == "? (?)")
        #expect(AppVersion(info: ["CFBundleShortVersionString": 1, "CFBundleVersion": "7"]).display == "? (7)")
    }
}
