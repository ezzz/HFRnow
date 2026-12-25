import Foundation

// Port of HFRswift/Swift/AppSettingsView.swift (`appVersion`, :180-184) @ 87fe0d1c.
/// The app's version and build, as the Info.plist states them: Réglages › À propos shows `1.0 (42)`, as legacy.
struct AppVersion: Equatable, Sendable {
    let short: String
    let build: String

    /// Reads `CFBundleShortVersionString` and `CFBundleVersion`; a missing, empty or non-text key is `?`.
    init(info: [String: Any]?) {
        short = Self.text(info, "CFBundleShortVersionString")
        build = Self.text(info, "CFBundleVersion")
    }

    private static func text(_ info: [String: Any]?, _ key: String) -> String {
        guard let value = info?[key] as? String, !value.isEmpty else { return "?" }
        return value
    }

    /// The version of the running app.
    static var current: AppVersion { AppVersion(info: Bundle.main.infoDictionary) }

    /// `1.0 (42)`.
    var display: String { "\(short) (\(build))" }
}
