@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// The smiley cells are legacy's (`AnswerView.swift:2619-2631` @ 87fe0d1c, #545): the tertiary background, over the sheet's own; an edge
/// with Increase Contrast.
@MainActor
struct SmileyCellLookTests {
    private func traits(dark: Bool, increased: Bool = false) -> UITraitCollection {
        UITraitCollection {
            $0.userInterfaceStyle = dark ? .dark : .light
            $0.accessibilityContrast = increased ? .high : .normal
        }
    }

    @Test(arguments: [false, true])
    func aCellIsLegacysTertiaryBackground(dark: Bool) {
        let look = SmileyCellLook.resolve(contrast: .standard)
        let fill = look.fill.resolvedColor(with: traits(dark: dark))
        #expect(fill == UIColor.tertiarySystemBackground.resolvedColor(with: traits(dark: dark)))
        #expect(look.edge == nil)
    }

    @Test(arguments: [false, true])
    func increaseContrastDrawsAnOpaqueEdge(dark: Bool) throws {
        let edge = try #require(SmileyCellLook.resolve(contrast: .increased).edge)
        #expect(edge.resolvedColor(with: traits(dark: dark, increased: true)).cgColor.alpha > 0.99)
    }
}
