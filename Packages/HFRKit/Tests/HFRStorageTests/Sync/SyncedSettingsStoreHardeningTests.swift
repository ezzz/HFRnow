// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import Testing
@testable import HFRStorage

/// What the settings sync does without an Apple ID and with an unreadable device file (#1596, ADR 0013 Amendment 1).
@Suite struct SyncedSettingsStoreHardeningTests {
    private static let synced = "display_sig"
    private static let other = "vos_sujets"

    /// A sign-out that leaves the store's content in place (Apple documents a replacement for an account change only).
    @Test func aSignOutThatKeepsTheStoreContentDoesNotCarryItToTheNextAppleID() {
        let local = InMemorySettingsStore([Self.synced: .string("yes")])
        let cloud = InMemorySyncedKeyValueStore([Self.synced: .string("yes")], identity: "account-1")
        let deviceState = InMemorySmallStorePersistence(SyncDeviceStateDocument(identityRecorded: true, knownIdentity: "account-1"))
        let store = SyncedSettingsStore(local: local, cloud: cloud, deviceState: deviceState)

        let signOut = SyncedStoreChange(reason: .accountChange)
        cloud.receive(signOut, updates: [Self.synced: .string("yes")], identity: .some(nil))
        store.apply(signOut)
        #expect(local.rawValue(forKey: Self.synced) == nil)
        #expect(deviceState.document?.quarantine["account-1"]?.values == [Self.synced: .string("yes")])

        // Another Apple ID signs in with an empty store: it gets nothing of the first one's.
        let signIn = SyncedStoreChange(reason: .accountChange)
        cloud.receive(signIn, identity: .some("account-2"))
        store.apply(signIn)
        #expect(cloud.value(forKey: Self.synced) == nil)
        #expect(local.rawValue(forKey: Self.synced) == nil)
    }

    @Test func writesWhileSignedOutStayInTheMirrorAndMeetTheCloudAtSignIn() {
        let local = InMemorySettingsStore()
        let cloud = InMemorySyncedKeyValueStore(identity: nil)
        let store = SyncedSettingsStore(local: local, cloud: cloud, deviceState: InMemorySmallStorePersistence())
        store.setRawValue(.string("yes"), forKey: Self.synced)
        store.removeValue(forKey: Self.other)
        #expect(local.rawValue(forKey: Self.synced) == .string("yes"))
        #expect(cloud.values.isEmpty)
        store.apply(SyncedStoreChange(reason: .initialSync))
        #expect(cloud.values.isEmpty)

        let signIn = SyncedStoreChange(reason: .accountChange)
        cloud.receive(signIn, identity: .some("account-1"))
        store.apply(signIn)
        #expect(cloud.value(forKey: Self.synced) == .string("yes"))
    }

    @Test func anUnreadableDeviceFileStopsPushesButStillAppliesCloudValues() {
        let persistence = FailingSmallStorePersistence<SyncDeviceStateDocument>()
        persistence.failsToLoad = true
        let local = InMemorySettingsStore([Self.synced: .string("yes")])
        let cloud = InMemorySyncedKeyValueStore([Self.other: .string("1")], identity: "account-2")
        let store = SyncedSettingsStore(local: local, cloud: cloud, deviceState: persistence)
        #expect(store.deviceStateFailure != nil)
        #expect(cloud.value(forKey: Self.synced) == nil)
        #expect(local.rawValue(forKey: Self.other) == .string("1"))
        store.setRawValue(.string("no"), forKey: Self.synced)
        #expect(local.rawValue(forKey: Self.synced) == .string("no"))
        #expect(cloud.value(forKey: Self.synced) == nil)
        cloud.receive(SyncedStoreChange(reason: .serverChange, keys: [Self.other]), updates: [Self.other: .string("2")])
        store.apply(SyncedStoreChange(reason: .serverChange, keys: [Self.other]))
        #expect(local.rawValue(forKey: Self.other) == .string("2"))
    }

    @Test func aNewerDeviceFileStopsPushesToo() {
        let newer = SyncDeviceStateDocument(
            version: SyncDeviceStateDocument.currentVersion + 1, identityRecorded: true, knownIdentity: "account-1"
        )
        let local = InMemorySettingsStore([Self.synced: .string("yes")])
        let cloud = InMemorySyncedKeyValueStore(identity: "account-2")
        let store = SyncedSettingsStore(local: local, cloud: cloud, deviceState: InMemorySmallStorePersistence(newer))
        #expect(store.deviceStateFailure != nil)
        #expect(cloud.values.isEmpty)
        store.setRawValue(.string("no"), forKey: Self.synced)
        #expect(cloud.values.isEmpty)
    }
}
