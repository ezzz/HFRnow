import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing
import UIKit

@MainActor
struct OrientationPolicyTests {
    @Test func anIPadAlwaysRotates() {
        #expect(OrientationPolicy.supported(idiom: .pad, rotationAllowed: true) == .all)
        #expect(OrientationPolicy.supported(idiom: .pad, rotationAllowed: false) == .all)
    }

    @Test func anIPhoneRotatesWithoutUpsideDownUnlessLocked() {
        #expect(OrientationPolicy.supported(idiom: .phone, rotationAllowed: true) == .allButUpsideDown)
        #expect(OrientationPolicy.supported(idiom: .phone, rotationAllowed: false) == .portrait)
    }

    @Test func theMaskFollowsTheStoredSetting() {
        let locked = InMemorySettingsStore(["landscape_mode": .string("none")])
        #expect(OrientationPolicy.supported(idiom: .phone, store: locked, composing: false) == .portrait)
        #expect(OrientationPolicy.supported(idiom: .phone, store: InMemorySettingsStore(), composing: false) == .allButUpsideDown)
        // Legacy: any value but "none" allows rotation.
        let other = InMemorySettingsStore(["landscape_mode": .string("anything")])
        #expect(OrientationPolicy.supported(idiom: .phone, store: other, composing: false) == .allButUpsideDown)
    }

    // #1706, legacy `answerViewLockCount` (`Common.swift:185-210` @ 87fe0d1c).
    @Test func aComposerHoldsARotatingIPhoneInPortrait() {
        #expect(OrientationPolicy.supported(idiom: .phone, rotationAllowed: true, composing: true) == .portrait)
        #expect(OrientationPolicy.supported(idiom: .phone, rotationAllowed: true, composing: false) == .allButUpsideDown)
    }

    @Test func aComposerChangesNothingOnAnIPadOrAnUnfoldedDuo() {
        #expect(OrientationPolicy.supported(idiom: .pad, rotationAllowed: true, composing: true) == .all)
        #expect(OrientationPolicy.supported(idiom: .phone, rotationAllowed: true, expanded: true, composing: true) == .allButUpsideDown)
    }

    @Test func aLockedIPhoneStaysInPortraitWithOrWithoutAComposer() {
        #expect(OrientationPolicy.supported(idiom: .phone, rotationAllowed: false, composing: true) == .portrait)
    }

    /// Synchronous on purpose, and on the counter alone: hosted composer tests hold a lock of their own while they wait, so no
    /// test reads the live mask's default.
    @Test func theLockIsABalancedCounter() {
        let before = OrientationPolicy.composerLocks
        OrientationPolicy.lockForComposer()
        OrientationPolicy.lockForComposer()
        #expect(OrientationPolicy.composerLocks == before + 2)
        // The live mask reads the counter (at least two locks are held here, whatever other tests hold).
        #expect(OrientationPolicy.supported(idiom: .phone, store: InMemorySettingsStore(), expanded: false) == .portrait)
        OrientationPolicy.unlockForComposer()
        OrientationPolicy.unlockForComposer()
        #expect(OrientationPolicy.composerLocks == before)
    }

    @Test func unlockingWithoutALockStaysAtZero() {
        // Take what is held, so the counter is at zero for this synchronous test, then give it back.
        let held = OrientationPolicy.composerLocks
        for _ in 0..<held { OrientationPolicy.unlockForComposer() }
        OrientationPolicy.unlockForComposer()
        #expect(OrientationPolicy.composerLocks == 0)
        for _ in 0..<held { OrientationPolicy.lockForComposer() }
        #expect(OrientationPolicy.composerLocks == held)
    }
}
