// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import Testing
@testable import HFRStorage

/// A nil identity token is reported, not a silent no-sync (#1596).
extension SyncedListsStoreTests {
    @Test func noAppleIDSeenIsReportedAtLaunchAndFollowsSignOutAndSignIn() async {
        let signedOut = await Self.make(identity: nil, owner: nil)
        #expect(await signedOut.sync.noAppleIDSeen)

        let fixture = await Self.make()
        #expect(await fixture.sync.noAppleIDSeen == false)
        await fixture.switchAppleID(to: nil)
        #expect(await fixture.sync.noAppleIDSeen)
        await fixture.switchAppleID(to: "apple-1")
        #expect(await fixture.sync.noAppleIDSeen == false)
    }

    /// With an unreadable device file the sync stops at launch: the flag is set there and not updated afterwards.
    @Test func noAppleIDSeenIsSetAtLaunchEvenWithAnUnreadableDeviceFile() async {
        let failing = FailingSmallStorePersistence<SyncedListsDeviceState>()
        failing.failsToLoad = true
        let fixture = await Self.make(identity: nil, owner: nil)
        let sync = SyncedListsStore(
            cloud: fixture.cloud, pseudoLists: fixture.pseudoLists, superFavorites: fixture.superFavorites,
            smileyFavorites: fixture.smileyFavorites, positions: fixture.positions, deviceState: failing,
            accounts: { ["Alice"] }, sleep: { _ in }
        )
        await sync.start()
        #expect(await sync.deviceStateFailure != nil)
        #expect(await sync.noAppleIDSeen)
    }
}
