import Foundation

// Port of HFRswift/Swift/AppSettingsView.swift (AppIconOption, lines 33-86) @ 87fe0d1c: the same eight options, raw values, titles and
// alternate icon names, in the same order. Difference: the art is the layered `.icon` of each set (`Icon-<name>.icon` in
// `App/SwiftHFR/`, listed in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`), the primary icon being `Icon-RedFace3D` as in legacy
// (`SuperHFRplus.xcodeproj/project.pbxproj:6040`, `ASSETCATALOG_COMPILER_APPICON_NAME`).
/// One choice of the icon picker.
enum AppIconOption: String, CaseIterable, Identifiable, Sendable {
    case superblue
    case classic
    case classicRed = "classic-red"
    case redface
    case redfaceBlue = "redface-blue"
    case beta
    case blue
    case white

    var id: String { rawValue }

    /// The icon of a device with nothing stored, or whose stored value is not an option (`AppSettingsView.swift:99, 223`).
    static let defaultOption: AppIconOption = .superblue

    /// Picker label (`AppSettingsView.swift:45-64`).
    var title: String {
        switch self {
        case .superblue: "Défaut"
        case .classic: "Classique Yellow"
        case .classicRed: "Classique Red"
        case .redface: "REDFACE"
        case .redfaceBlue: "REDFACE Blue"
        case .beta: "Beta"
        case .blue: "Blue"
        case .white: "White"
        }
    }

    /// The name given to `setAlternateIconName`; nil is the primary icon, `Icon-RedFace3D` (`AppSettingsView.swift:66-85`).
    var alternateIconName: String? {
        switch self {
        case .superblue: nil
        case .classic: "Icon-CLASSIC"
        case .classicRed: "Icon-CLASSIC-RED"
        case .redface: "Icon-REDFACE"
        case .redfaceBlue: "Icon-REDFACEBLUE"
        case .beta: "Icon-BETA"
        case .blue: "Icon-BLUE"
        case .white: "Icon-WHITE"
        }
    }
}
