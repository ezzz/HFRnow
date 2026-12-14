import HFRStorage
import Observation
import UIKit

/// The system's alternate-icon API, behind a seam so the model is testable without a device.
@MainActor
protocol AlternateIconSwitching {
    /// False where the system refuses alternate icons (`UIApplication.supportsAlternateIcons`).
    var supportsAlternateIcons: Bool { get }
    /// The icon the system shows now: an alternate's name, nil for the primary icon.
    var alternateIconName: String? { get }
    /// Applies the alternate icon `name`, or the primary icon for nil.
    func setAlternateIconName(_ name: String?) async throws
}

/// `UIApplication` as the live switcher.
@MainActor
struct SystemAlternateIconSwitcher: AlternateIconSwitching {
    var supportsAlternateIcons: Bool { UIApplication.shared.supportsAlternateIcons }

    var alternateIconName: String? { UIApplication.shared.alternateIconName }

    func setAlternateIconName(_ name: String?) async throws {
        try await UIApplication.shared.setAlternateIconName(name)
    }
}

/// The icon picker's state (LOT-123): reads the legacy `icon` key, applies a choice through the system, and stores it only once
/// the system accepted it.
@MainActor
@Observable
final class AppIconSettingsModel {
    /// The option the picker shows: the icon the system currently shows (legacy wrote the key before applying, so a refused switch
    /// leaves the store wrong), else the stored value, else the default. A stored value that is no option (an icon a former build
    /// offered) reads as the default and is left in the store. The store is left untouched until a choice succeeds.
    private(set) var selection: AppIconOption
    /// The system's message of the last failed switch (legacy's alert shows it, `AppSettingsView.swift:226-228`), nil otherwise.
    var errorMessage: String?
    /// True while the system applies an icon; further choices are ignored (a second call could be refused and show a false error).
    private(set) var isSwitching = false
    /// False where the system has no alternate icons: the picker is disabled (`AppSettingsView.swift:416`).
    var isAvailable: Bool { switcher.supportsAlternateIcons }

    @ObservationIgnored private let store: any SettingsStore
    @ObservationIgnored private let switcher: any AlternateIconSwitching

    /// Reads the system's current icon, falling back to the choice in `store`.
    init(store: any SettingsStore, switcher: any AlternateIconSwitching = SystemAlternateIconSwitcher()) {
        self.store = store
        self.switcher = switcher
        selection = AppIconOption.current(store: store, switcher: switcher)
    }

    /// Applies `option` unless the system already shows it: the check is against the system's icon name, not `selection`, so
    /// choosing « Défaut » while the system still shows an icon that is no option (a removed one) applies the primary icon. On a
    /// refusal the selection and the store keep their previous value and `errorMessage` is set.
    func select(_ option: AppIconOption) async {
        guard option.alternateIconName != switcher.alternateIconName, isAvailable, !isSwitching else { return }
        isSwitching = true
        defer { isSwitching = false }
        errorMessage = nil
        do {
            try await switcher.setAlternateIconName(option.alternateIconName)
            selection = option
            store.set(option.rawValue, for: SettingKey.appIconName)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension AppIconOption {
    /// The option the system shows now (an alternate's name, nil for the primary icon), else the stored one, else the
    /// default (`defaultOption`). A stored value or a system name that is no option is ignored, never an error.
    @MainActor
    static func current(store: any SettingsStore, switcher: any AlternateIconSwitching) -> AppIconOption {
        let stored = AppIconOption(rawValue: store.value(for: SettingKey.appIconName)) ?? .defaultOption
        guard switcher.supportsAlternateIcons else { return stored }
        let name = switcher.alternateIconName
        return allCases.first { $0.alternateIconName == name } ?? stored
    }
}
