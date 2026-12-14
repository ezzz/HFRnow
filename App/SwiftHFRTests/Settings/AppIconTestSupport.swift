import Foundation
@testable import SwiftHFR

/// A switcher that records what the model applied; shared by the icon tests.
@MainActor
final class FakeIconSwitcher: AlternateIconSwitching {
    struct Refusal: Error {}

    init(current: String? = nil) { alternateIconName = current }
    var supportsAlternateIcons = true
    var fails = false
    var applied: [String?] = []
    var alternateIconName: String?
    var gate: CheckedContinuation<Void, Never>?
    var suspends = false

    func setAlternateIconName(_ name: String?) async throws {
        if suspends { await withCheckedContinuation { gate = $0 } }
        if fails { throw Refusal() }
        applied.append(name)
        alternateIconName = name
    }
}
