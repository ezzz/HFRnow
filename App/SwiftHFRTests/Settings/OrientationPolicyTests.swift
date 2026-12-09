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
        #expect(OrientationPolicy.supported(idiom: .phone, store: locked) == .portrait)
        #expect(OrientationPolicy.supported(idiom: .phone, store: InMemorySettingsStore()) == .allButUpsideDown)
        // Legacy: any value but "none" allows rotation.
        let other = InMemorySettingsStore(["landscape_mode": .string("anything")])
        #expect(OrientationPolicy.supported(idiom: .phone, store: other) == .allButUpsideDown)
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

    /// Synchronous on purpose: no other test of the main actor sees the lock.
    @Test func theLockIsACounterThatTheLiveMaskReads() {
        let store = InMemorySettingsStore()
        let before = OrientationPolicy.composerLocks
        OrientationPolicy.lockForComposer()
        OrientationPolicy.lockForComposer()
        #expect(OrientationPolicy.supported(idiom: .phone, store: store, expanded: false) == .portrait)
        OrientationPolicy.unlockForComposer()
        #expect(OrientationPolicy.supported(idiom: .phone, store: store, expanded: false) == .portrait)
        OrientationPolicy.unlockForComposer()
        #expect(OrientationPolicy.composerLocks == before)
        #expect(OrientationPolicy.supported(idiom: .phone, store: store, expanded: false) == .allButUpsideDown)
    }

    @Test func unlockingWithoutALockStaysAtZero() {
        let before = OrientationPolicy.composerLocks
        OrientationPolicy.unlockForComposer()
        #expect(OrientationPolicy.composerLocks == max(before - 1, 0))
        OrientationPolicy.lockForComposer()
        OrientationPolicy.unlockForComposer()
    }
}
