import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #2056: the one explanation of Réglages is a sentence written under its row's title, always there, as legacy
/// (`AppSettingsView.swift:402-409` @ 87fe0d1c). It replaces the ⓘ rows this suite measured (#1495).
@MainActor
@Suite(.serialized)
struct SettingsInfoRowInlineRenderedTests {
    /// The height `view` takes in a row 340 pt wide at `size`.
    private func height(_ view: some View, _ size: DynamicTypeSize) -> CGFloat {
        let host = UIHostingController(rootView: view.dynamicTypeSize(size))
        return host.sizeThatFits(in: CGSize(width: 340, height: CGFloat.greatestFiniteMagnitude)).height
    }

    @Test(arguments: [DynamicTypeSize.large, .accessibility3])
    func theSentenceTakesItsOwnLineUnderTheTitle(size: DynamicTypeSize) {
        let row = DefaultBrowserRow(general: GeneralSettingsModel(store: InMemorySettingsStore()))
        let title = Toggle("Navigateur par défaut", isOn: .constant(false))
        // At least the footnote's line (13 pt at the default size) more than the switch with its title alone.
        #expect(height(row, size) >= height(title, size) + 8, "\(height(row, size)) against \(height(title, size))")
        #expect(height(row, .accessibility3) > height(row, .large))
    }
}
