import SwiftUI

// Port of HFRswift/Swift/AppSettingsView.swift (generalSection, `:402-409`) @ 87fe0d1c (#2056). Differences: none.
/// The « Navigateur par défaut » row of Réglages: the switch, and what off means under its title.
struct DefaultBrowserRow: View {
    @Bindable var general: GeneralSettingsModel

    var body: some View {
        Toggle(isOn: $general.opensLinksInDefaultBrowser) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Navigateur par défaut")
                Text("Désactivé : navigateur intégré").scaledFont(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
